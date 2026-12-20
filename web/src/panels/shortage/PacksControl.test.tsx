import { QueryClientProvider } from '@tanstack/react-query';
import { act, fireEvent, screen, waitFor, within } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { afterEach, describe, expect, it, vi } from 'vitest';
import {
  boundReads,
  getBoard,
  getShortage,
  getShortagePacks,
  PACKS_ANSWER_MS,
  READ_ANSWER_MS,
} from '@/api/client';
import { shortDate } from '@/api/format';
import { createQueryClient, keys } from '@/api/hooks';
import type { PacksStep, ShortageDetail, ShortagePacks } from '@/api/types';
import type { QueryClient } from '@tanstack/react-query';
import { mockApi } from '@/devmock/testing';
import { axeViolations } from '@/test/a11y';
import { renderUi } from '@/test/render';
import { FixBlock } from './FixBlock';
import { dueNowFreed, openingQuantity, PACKS_BUSY_TRIES, packsKey, packsStops, stepAt } from './packs';
import { PACKS_ROWS_SHOWN } from './PacksControl';
import * as P from './words';
import fixture from '@/devmock/packs.json';
import counted from './packs-counts.json';

const episode = 'se-1-PART001-1';
/** The late shipment, 440 packs of candy canes from Cocoa Ridge Chocolatiers, and the 117 packs expected today. */
const LATE = 'd9882c88-e199-4d8b-a7c6-42243814230c';
const TODAY = 'a91f55ee-528e-43a5-9dfc-97b445ea05e6';
const WAIT = { timeout: 5_000 };
const late = fixture.shipments.find((s) => s.packs.shipmentId === LATE)!;
const lateSteps = late.packs.steps as PacksStep[];
const early = fixture.shipments.find((s) => s.packs.shipmentId === TODAY)!;
/** The order marked on the board in the mock, which the control asks about. */
const MARKED = 'ee05a91c-f442-4a86-847b-0d0cd7c277d9';

afterEach(() => {
  vi.unstubAllGlobals();
  localStorage.clear();
});

async function show(
  change?: (detail: ShortageDetail) => void,
  prime?: (client: QueryClient, detail: ShortageDetail) => Promise<void>,
  drawn = 'packs-fewest',
) {
  const mock = mockApi();
  const detail = await getShortage(episode);
  const board = await getBoard();
  change?.(detail);
  const client = createQueryClient();
  client.setQueryData(keys.board('due_now'), { pages: [board], pageParams: [null] });
  await prime?.(client, detail);
  const view = renderUi(
    <QueryClientProvider client={client}>
      <FixBlock detail={detail} worklistUrl={null} timeZone="Europe/London" />
    </QueryClientProvider>,
  );
  const packs = await screen.findByTestId(drawn, {}, WAIT);
  return { ...view, ...mock, detail, block: packs.closest<HTMLElement>('[data-testid="packs"]')! };
}

const slider = () =>
  screen.getByRole('slider', { name: P.packsControlName('Candy Canes (12 ct)', 'Cocoa Ridge Chocolatiers') });
const figures = () => screen.getByTestId('packs-figures');
const box = () => screen.getByRole('textbox', { name: /^Packs received, from 0 to \d+$/ });

describe('how many packs are enough', () => {
  it('opens on the last quantity before the first loss, with gained, lost and net at that quantity', async () => {
    const user = userEvent.setup();
    const { block, detail } = await show();
    // The heading names the shipment it asks about.
    expect(within(block).getByRole('heading', { level: 4 })).toHaveTextContent(
      /^How many packs are enough\?Of the late 440 packs of candy canes from Cocoa Ridge Chocolatiers$/,
    );
    // It opens with the sentence that answers the heading: the fewest that free every order due now, and the last
    // quantity before the first ready order becomes short.
    const due = dueNowFreed(lateSteps)!;
    const blocked = detail.shortage.figures.blockedOrders;
    expect(due.freed).toBe(blocked.overdue + blocked.today);
    expect(screen.getByTestId('packs-opening')).toHaveTextContent(
      `${due.quantity} packs free all ${due.freed} orders due now, and up to ${late.packs.firstLoss! - 1} packs no ready order becomes short.`,
    );
    // The fewest for the order marked, joined to what it is short by: the order ahead of it takes the first packs.
    expect(screen.getByTestId('packs-fewest')).toHaveTextContent(
      /^6 packs are the fewest that free Lakeview Supermarket, queue 93\. It is short by 4 packs; the first 2 go to Main Street Market, queue 92, which is ahead of it in the queue\.$/,
    );
    // The control opens on the last quantity before the first ready order becomes short, from the answer.
    const safe = late.packs.firstLoss! - 1;
    const s = stepAt(lateSteps, safe)!;
    expect(s.ordersLost).toBe(0);
    expect(slider()).toHaveValue(String(safe));
    expect(slider()).toHaveAttribute('min', '0');
    expect(slider()).toHaveAttribute('max', '440');
    expect(slider()).toHaveAttribute(
      'aria-valuetext',
      `${safe} packs: ${s.ordersGained} orders become ready, none become short, net +${s.netOrders} orders; the last before a ready order becomes short`,
    );
    expect(box()).toHaveValue(String(safe));
    expect(screen.getByTestId('packs-value')).toHaveTextContent(/^of 440 packs$/);
    // Three figures, each under its own name, never a net alone.
    expect(
      within(figures())
        .getAllByRole('term')
        .map((t) => t.textContent),
    ).toEqual(['Become ready', 'Become short', 'Net']);
    expect(
      within(figures())
        .getAllByRole('definition')
        .map((d) => d.textContent),
    ).toEqual([
      `+${s.ordersGained}+${s.basketsGained} baskets · ${s.gainedDueNow} due now`,
      '00 baskets',
      `+${s.netOrders}+${s.netBaskets} baskets`,
    ]);
    expect(figures()).toHaveAccessibleName(`At ${safe} packs`);
    // Nothing is recorded by exploring it, and no delivery is split; the control says so to a reader of words too.
    expect(screen.getByTestId('packs-note')).toHaveTextContent(
      /^Exploring quantities records nothing and does not split a delivery\.$/,
    );
    expect(slider()).toHaveAccessibleDescription(
      'Exploring quantities records nothing and does not split a delivery.',
    );
    // What the reader can do with the control, above it; nothing about Enter while no mark has the focus.
    expect(screen.getByTestId('packs-how')).toHaveTextContent(
      /^Drag, press \+ or -, type, or press a mark\. /,
    );
    expect(screen.getByTestId('packs-how-enter')).toHaveAttribute('data-shown', 'false');
    expect(screen.getByTestId('packs-how-enter')).toHaveAttribute('aria-hidden', 'true');
    // Where the first ready order is lost, the quantities above it that cost nothing again, and where it never stops,
    // as the figures of every quantity show it: in plain sight, never behind "How this is counted".
    expect(screen.getByTestId('packs-losses')).toHaveTextContent(
      /^At 120 packs the first ready order becomes short; at 122 and 123 packs none is short again, and from 124 packs on at least one is short at every quantity\.$/,
    );
    expect(screen.getByTestId('packs-losses')).toBeVisible();
    // The small print waits behind "How this is counted".
    const counted = within(block).getByRole('button', { name: 'How this is counted' });
    expect(counted).toHaveAttribute('aria-expanded', 'false');
    expect(screen.queryByTestId('packs-basis')).not.toBeInTheDocument();
    expect(screen.queryByTestId('packs-counted-once')).not.toBeInTheDocument();
    await user.click(counted);
    expect(counted).toHaveAttribute('aria-expanded', 'true');
    expect(within(screen.getByTestId('packs-counted-text')).queryByTestId('packs-losses')).toBeNull();
    expect(screen.getByTestId('packs-basis')).toHaveTextContent(
      "Each figure is what that many packs would change if received, assuming they keep long enough for every order, the shipment's other ingredients received in full; recording the receipt asks their expiry date.",
    );
    // The ten shipments on their way, each weighed alone and never together: each order counted once.
    expect(screen.getByTestId('packs-counted-once')).toHaveTextContent(
      `Weighed one at a time, never together, the ${late.packs.eachAlone.shipments} shipments of candy canes on their way could make ${late.packs.eachAlone.ordersGained} different orders ready and ${late.packs.eachAlone.ordersLost} different ready orders short.`,
    );
    await user.click(counted);
    expect(screen.queryByTestId('packs-basis')).not.toBeInTheDocument();
    expect(screen.getByTestId('packs-losses')).toBeVisible();
  });

  it('counts the orders ahead instead of naming them where their own shortfalls are not all known', async () => {
    // Main Street Market's row left out of the shortage's rows: what goes ahead is still said, as a number.
    await show((detail) => {
      for (const rows of Object.values(detail.evidence.blockedOrdersByGroup))
        rows.splice(0, rows.length, ...rows.filter((r) => r.customerName !== 'Main Street Market'));
    });
    expect(screen.getByTestId('packs-ahead')).toHaveTextContent(
      /^It is short by 4 packs; the first 2 go to orders ahead of it in the queue\.$/,
    );
  });

  it('says nothing of the orders ahead where the fewest is what the order is short by', async () => {
    await show((detail) => {
      for (const rows of Object.values(detail.evidence.blockedOrdersByGroup))
        for (const r of rows)
          if (r.customerName === 'Lakeview Supermarket' && r.primaryBlocker) r.primaryBlocker.shortfall = 6;
    });
    expect(screen.getByTestId('packs-fewest')).toHaveTextContent(
      /^6 packs are the fewest that free Lakeview Supermarket, queue 93\.$/,
    );
    expect(screen.queryByTestId('packs-ahead')).not.toBeInTheDocument();
  });

  it('is moved by the keyboard, one, ten, none or all at a time, and the figures follow it', async () => {
    const user = userEvent.setup();
    await show();
    const o = late.packs.firstLoss! - 1;
    slider().focus();
    await user.keyboard('{ArrowRight}');
    expect(slider()).toHaveValue(String(o + 1));
    await user.keyboard('{ArrowLeft}{ArrowLeft}');
    expect(slider()).toHaveValue(String(o - 1));
    await user.keyboard('{PageUp}');
    expect(slider()).toHaveValue(String(o + 9));
    await user.keyboard('{PageDown}{PageDown}');
    expect(slider()).toHaveValue(String(o - 11));
    await user.keyboard('{Home}');
    expect(slider()).toHaveValue('0');
    // A receipt of none frees nothing, and says so.
    expect(slider()).toHaveAttribute(
      'aria-valuetext',
      '0 packs: 0 orders become ready, none become short, net 0 orders.',
    );
    await user.keyboard('{End}');
    expect(slider()).toHaveValue('440');
    // The figures of the whole shipment, as the development data's answer gives them.
    const all = late.at.find((a) => a.quantity === 440)!;
    expect(slider()).toHaveAttribute(
      'aria-valuetext',
      `440 packs: ${all.ordersGained} orders become ready, ${all.ordersLost} ready orders become short, net +${all.netOrders} orders; all of the late 440`,
    );
    expect(
      within(figures())
        .getAllByRole('definition')
        .map((d) => d.textContent),
    ).toEqual([
      `+${all.ordersGained}+${all.basketsGained} baskets · ${all.gainedDueNow} due now`,
      `${all.ordersLost}${all.basketsLost} baskets`,
      `+${all.netOrders}+${all.netBaskets} baskets`,
    ]);
    await user.keyboard('{Home}');
    expect(slider()).toHaveValue('0');
  });

  it('has a number box with a pack fewer and a pack more beside the slider, each moving the other', async () => {
    const user = userEvent.setup();
    await show();
    expect(box()).toHaveAccessibleName('Packs received, from 0 to 440');
    const o = late.packs.firstLoss! - 1;
    await user.click(screen.getByRole('button', { name: '1 pack more' }));
    expect(slider()).toHaveValue(String(o + 1));
    expect(box()).toHaveValue(String(o + 1));
    await user.click(screen.getByRole('button', { name: '1 pack fewer' }));
    await user.click(screen.getByRole('button', { name: '1 pack fewer' }));
    expect(slider()).toHaveValue(String(o - 1));
    expect(box()).toHaveValue(String(o - 1));
    // A quantity typed in the box moves the slider and the figures with it.
    await user.clear(box());
    await user.type(box(), '121');
    expect(slider()).toHaveValue('121');
    expect(figures()).toHaveAccessibleName('At 121 packs');
    // The slider moved, the box follows.
    fireEvent.change(slider(), { target: { value: '117' } });
    expect(box()).toHaveValue('117');
    // Never past the shipment, never under none.
    await user.clear(box());
    await user.type(box(), '999');
    expect(Number((slider() as HTMLInputElement).value)).toBeLessThanOrEqual(440);
    fireEvent.change(slider(), { target: { value: '0' } });
    await user.click(screen.getByRole('button', { name: '1 pack fewer' }));
    expect(slider()).toHaveValue('0');
    fireEvent.change(slider(), { target: { value: '440' } });
    await user.click(screen.getByRole('button', { name: '1 pack more' }));
    expect(slider()).toHaveValue('440');
    // The buttons keep the focus, so a reader by keys can press one again.
    expect(screen.getByRole('button', { name: '1 pack more' })).toHaveFocus();
  });

  it('has four stops a reader can press on its track, each naming its quantity and the late shipment', async () => {
    const user = userEvent.setup();
    const { block, detail } = await show();
    const fewest = late.order!.fewest;
    const loss = late.packs.firstLoss!;
    const safe = loss - 1;
    const whole = late.packs.fullQuantity;
    const due = dueNowFreed(lateSteps)!;
    const blocked = detail.shortage.figures.blockedOrders;
    expect(due.freed).toBe(blocked.overdue + blocked.today);
    const stops = within(block).getByRole('group', { name: P.PACKS_STOPS_NAME });
    // Each stop shows its quantity and is named for what it is, its number first, the late shipment beside it.
    const buttons = within(stops).getAllByRole('button');
    expect(buttons.map((b) => b.textContent)).toEqual([due.quantity, safe, loss, whole].map(String));
    expect(buttons.map((b) => b.getAttribute('aria-label'))).toEqual([
      `${due.quantity} of the late ${whole}: the fewest that free all ${due.freed} orders due now`,
      `${safe} of the late ${whole}: the last before a ready order becomes short`,
      `${loss}: the first that makes a ready order short`,
      `${whole}: all of the late ${whole}`,
    ]);
    const stop = (kind: string) => screen.getByTestId(`packs-stop-${kind}`);
    // The track stands directly above the figures it leads to.
    expect(stops.closest('.pk-control')!.nextElementSibling).toBe(figures());
    // It opens on the stop before the first loss, pressed.
    expect(stop('safe')).toHaveAttribute('aria-pressed', 'true');
    expect(stop('due')).toHaveAttribute('aria-pressed', 'false');
    // The fewest for the order marked is not on the track: the sentence about it ends on the button that goes there.
    expect(stop('fewest')).toHaveTextContent(`Go to ${fewest} packs`);
    expect(within(stops).queryByTestId('packs-stop-fewest')).toBeNull();
    for (const [kind, n] of [
      ['due', due.quantity],
      ['loss', loss],
      ['whole', whole],
      ['safe', safe],
    ] as const) {
      await user.click(stop(kind));
      expect(slider()).toHaveValue(String(n));
      expect(stop(kind)).toHaveAttribute('aria-pressed', 'true');
      // A stop is a button that keeps the focus, so the next one is a Tab away.
      expect(stop(kind)).toHaveFocus();
    }
    await user.click(stop('fewest'));
    expect(slider()).toHaveValue(String(fewest));
    expect(buttons.filter((b) => b.getAttribute('aria-pressed') === 'true')).toEqual([]);
  });

  it('says at a stop what that quantity frees and costs, once the control rests there and never while it moves', async () => {
    const user = userEvent.setup();
    await show();
    const said = () => screen.queryByTestId('packs-said');
    const safe = late.packs.firstLoss! - 1;
    const at = (n: number) => stepAt(lateSteps, n)!;
    // The opening stop, the last before the first loss, once the control has rested on it: the point of the pair
    // explains it, in place of the sentence at the stop, so the two never say the same twice.
    expect(await screen.findByTestId('packs-point', {}, WAIT)).toHaveTextContent(
      `At ${safe} packs ${at(safe).ordersGained} orders become ready and none short; at ${safe + 1}, ${at(safe + 1).ordersGained} become ready and one short. The total has not changed. Which orders you can pack has.`,
    );
    expect(said()).toBeNull();
    await user.click(screen.getByTestId('packs-stop-fewest'));
    // Just pressed: the control has not rested yet, so nothing is said.
    expect(said()).toBeNull();
    expect(await screen.findByTestId('packs-said', {}, WAIT)).toHaveTextContent(
      P.packsSaid(late.order!.fewest, 'Candy Canes (12 ct)', at(late.order!.fewest), {
        whole: false,
        next: at(late.order!.fewest + 1),
      }),
    );
    // Moved off the stops, two packs past the last safe one: nothing is said there, neither while it moves nor once it
    // rests.
    fireEvent.change(slider(), { target: { value: String(safe + 2) } });
    expect(said()).toBeNull();
    await act(() => new Promise((done) => setTimeout(done, 400)));
    expect(said()).toBeNull();
    await user.click(screen.getByTestId('packs-stop-whole'));
    const w = at(late.packs.fullQuantity);
    expect(await screen.findByTestId('packs-said', {}, WAIT)).toHaveTextContent(
      `All ${late.packs.fullQuantity} packs: ${w.ordersGained} orders become ready, ${w.gainedDueNow} of them due now, and ${w.ordersLost} ready orders become short, net +${w.netOrders} orders.`,
    );
  });

  it("shows one bar of gains and losses for the shipment, the picture's, wherever the control is", async () => {
    const { container, block } = await show();
    const bars = () => container.querySelectorAll('.sh-balance');
    for (const n of ['6', '0', '120', '440']) {
      fireEvent.change(slider(), { target: { value: n } });
      expect(bars()).toHaveLength(1);
      expect(block.querySelector('.sh-balance')).toBeNull();
    }
  });

  it('lists each ready order it makes short as a row of one shape, their shared reason said once above them', async () => {
    const user = userEvent.setup();
    await show();
    const lostAt = (n: number) => late.at.find((a) => a.quantity === n)!.lost.orders;
    const first = late.packs.firstLoss!;
    fireEvent.change(slider(), { target: { value: String(first) } });
    const rows = await screen.findByTestId('packs-rows', {}, WAIT);
    expect(rows).toHaveAccessibleName(`Ready orders made short at ${first} packs`);
    const [lost] = lostAt(first);
    const taker = lost.shortOf[0].takenBy;
    const row = within(rows).getByTestId(`packs-lost-${lost.position}`);
    // At the first loss the development data's answer, a default start's, makes one order of another store short. The
    // row: store, queue, due date, the tag, what it lacks and its baskets, then Why?.
    expect(row).toHaveTextContent(
      new RegExp(
        `^Evergreen Grocers, queue ${lost.position}, due \\w{3} \\d+ \\w{3}, Becomes short, lacks gingerbread cookies, 1 basket\\. Why\\?$`,
      ),
    );
    expect(row).toHaveTextContent(`due ${shortDate(lost.committedShipDate)}`);
    // The order named is said to be still freed only where another of its store's orders is made short.
    expect(lost.customerName).not.toBe('Lakeview Supermarket');
    expect(screen.queryByTestId('packs-still-freed')).not.toBeInTheDocument();
    // The tag is words with an icon, never the colour alone.
    const tag = within(row).getByText('Becomes short').closest('.pk-tag')!;
    expect(tag.querySelector('svg')).not.toBeNull();
    // The one order's reason is said once, above the rows, and not again in the row.
    expect(screen.getByTestId('packs-reason')).toHaveTextContent(
      `Earlier orders at queue ${taker.orders[0].position}, ${taker.orders[1].position} and ${taker.total - 2} more, made ready by this receipt, take the gingerbread cookies this order needs.`,
    );
    expect(row).not.toHaveTextContent('earlier orders');
    const why = within(row).getByRole('button', { name: 'Why?' });
    expect(why).toHaveAttribute('aria-expanded', 'false');
    await user.click(why);
    expect(why).toHaveAttribute('aria-expanded', 'true');
    expect(row).toHaveTextContent(
      'Orders ahead of it in the queue that this receipt makes ready now take the gingerbread cookies it needed, nearest first: Snowcap Outfitters (queue 195), Main Street Market (queue 194), Riverbend Pharmacy (queue 192), Lakeview Supermarket (queue 190), Main Street Market (queue 189), and 31 more.',
    );
    // At 122 packs none is short, so no row; at the full shipment every order it makes short, three of them first.
    fireEvent.change(slider(), { target: { value: '122' } });
    expect(screen.queryByTestId('packs-rows')).not.toBeInTheDocument();
    expect(screen.queryByTestId('packs-reason')).not.toBeInTheDocument();
    const full = late.packs.fullQuantity;
    fireEvent.change(slider(), { target: { value: String(full) } });
    const all = await screen.findByTestId('packs-rows', {}, WAIT);
    const at440 = late.at.find((a) => a.quantity === 440)!.lost.orders;
    const shared = at440[0].shortOf[0].takenBy;
    expect(within(all).getAllByRole('listitem')).toHaveLength(PACKS_ROWS_SHOWN);
    expect(screen.getByTestId('packs-reason')).toHaveTextContent(
      `Earlier orders at queue ${shared.orders[0].position}, ${shared.orders[1].position} and ${shared.total - 2} more, made ready by this receipt, take the gingerbread cookies these orders need.`,
    );
    expect(within(all).getAllByRole('listitem')[0]).toHaveTextContent(
      new RegExp(
        `^${at440[0].customerName}, queue ${at440[0].position}, due ${shortDate(at440[0].committedShipDate)}, Becomes short, lacks gingerbread cookies, ${at440[0].remainingBaskets} baskets?\\. Why\\?$`,
      ),
    );
    await user.click(screen.getByRole('button', { name: 'Show the other 6' }));
    expect(within(screen.getByTestId('packs-rows')).getAllByRole('listitem')).toHaveLength(9);
    expect(screen.getByRole('button', { name: 'Show fewer' })).toHaveAttribute('aria-expanded', 'true');
    // The nine are all listed, so none is said to be left out; every row has the tag.
    expect(late.at.find((a) => a.quantity === full)!.lost.total).toBe(9);
    expect(screen.queryByTestId('packs-unlisted')).not.toBeInTheDocument();
    expect(within(screen.getByTestId('packs-rows')).getAllByText('Becomes short')).toHaveLength(9);
    // Lakeview Supermarket's other order among them is said to be another; the other stores' orders are not.
    const own = at440.find((o) => o.customerName === 'Lakeview Supermarket')!;
    expect(screen.getByTestId(`packs-lost-${own.position}`)).toHaveTextContent(
      `Another Lakeview Supermarket order, queue ${own.position}, due ${shortDate(own.committedShipDate)}, Becomes short`,
    );
    const other = at440.find((o) => o.customerName !== 'Lakeview Supermarket')!;
    expect(screen.getByTestId(`packs-lost-${other.position}`)).toHaveTextContent(
      new RegExp(`^${other.customerName}, queue ${other.position}, due `),
    );
    expect(screen.getByTestId('packs-still-freed')).toHaveTextContent(
      `Lakeview Supermarket, queue 93, is still freed at ${full} packs.`,
    );
  });

  it('keeps on its own row the reason of an order whose reason differs from the one the others share', async () => {
    const whole = late.packs.fullQuantity;
    await show(undefined, async (client, d) => {
      const answer = await getShortagePacks(episode, { shipmentId: LATE, quantity: whole });
      const [first, ...rest] = answer.at.lost.orders;
      const part = first.shortOf[0];
      const odd = {
        ...first,
        shortOf: [
          {
            ...part,
            takenBy: {
              total: 1,
              more: 0,
              orders: [{ orderId: 'x-1', position: 12, customerName: 'Main Street Market' }],
            },
          },
        ],
      };
      const primed: ShortagePacks = {
        ...answer,
        order: { ...late.order!, fewest: whole, readyFrom: whole },
        at: { ...answer.at, lost: { ...answer.at.lost, orders: [odd, ...rest] } },
      };
      client.setQueryData(packsKey(episode, d.context.planId, LATE, MARKED, null), primed);
    });
    // The control opens before the first loss: the whole shipment, whose orders the answer holds, is one press away.
    fireEvent.click(await screen.findByTestId('packs-stop-whole', {}, WAIT));
    const rows = await screen.findByTestId('packs-rows', {}, WAIT);
    const items = within(rows).getAllByRole('listitem');
    // The others share one reason, said above; the odd one says its own on its row.
    expect(screen.getByTestId('packs-reason')).toHaveTextContent(
      /^Earlier orders at queue \d+, \d+ and \d+ more, made ready by this receipt, take the gingerbread cookies these orders need\.$/,
    );
    expect(items[0]).toHaveTextContent(
      /lacks gingerbread cookies, \d+ baskets?, the earlier order at queue 12 takes its gingerbread cookies\. Why\?$/,
    );
    expect(items[1]).not.toHaveTextContent('takes its');
    expect(items[1]).not.toHaveTextContent('take its');
  });

  it('says an order of the store named is another order, and the order named still freed, under either reading', async () => {
    // Every order made short at the full shipment, of whatever store, made an order of Lakeview Supermarket's: what the
    // rows say holds whichever orders the reading of the shelf life's last day makes short.
    const whole = late.packs.fullQuantity;
    await show(undefined, async (client, d) => {
      const answer = await getShortagePacks(episode, { shipmentId: LATE, quantity: whole });
      const orders = answer.at.lost.orders.map((o) => ({ ...o, customerName: 'Lakeview Supermarket' }));
      const primed: ShortagePacks = {
        ...answer,
        order: { ...late.order!, fewest: whole },
        at: { ...answer.at, lost: { ...answer.at.lost, orders } },
      };
      client.setQueryData(packsKey(episode, d.context.planId, LATE, MARKED, null), primed);
    });
    // The control opens before the first loss: the whole shipment, whose orders the answer holds, is one press away.
    fireEvent.click(await screen.findByTestId('packs-stop-whole', {}, WAIT));
    const rows = await screen.findByTestId('packs-rows', {}, WAIT);
    for (const item of within(rows).getAllByRole('listitem'))
      expect(item).toHaveTextContent(
        /^Another Lakeview Supermarket order, queue \d+, due \w{3} \d+ \w{3}, Becomes short, /,
      );
    expect(screen.getByTestId('packs-still-freed')).toHaveTextContent(
      `Lakeview Supermarket, queue 93, is still freed at ${whole} packs.`,
    );
  });

  it('counts on "Show the other N" only the orders its list holds, and names the rest as a number', async () => {
    const user = userEvent.setup();
    const whole = late.packs.fullQuantity;
    // An answer whose list of orders made short is cut at 50 of 62, as the route cuts a longer list.
    await show(undefined, async (client, detail) => {
      const answer = await getShortagePacks(episode, { shipmentId: LATE, quantity: whole });
      const one = answer.at.lost.orders[0];
      const orders = Array.from({ length: 50 }, (_, i) => ({
        ...one,
        orderId: `${one.orderId}-${i}`,
        position: one.position + i,
      }));
      const primed: ShortagePacks = {
        ...answer,
        order: { ...late.order!, fewest: whole, readyFrom: whole },
        at: { ...answer.at, lost: { total: 62, orders, more: 12 } },
      };
      client.setQueryData(packsKey(episode, detail.context.planId, LATE, MARKED, null), primed);
    });
    fireEvent.click(await screen.findByTestId('packs-stop-whole', {}, WAIT));
    const rows = await screen.findByTestId('packs-rows', {}, WAIT);
    expect(within(rows).getAllByRole('listitem')).toHaveLength(PACKS_ROWS_SHOWN);
    expect(screen.queryByTestId('packs-unlisted')).not.toBeInTheDocument();
    await user.click(screen.getByRole('button', { name: `Show the other ${50 - PACKS_ROWS_SHOWN}` }));
    expect(within(screen.getByTestId('packs-rows')).getAllByRole('listitem')).toHaveLength(50);
    expect(screen.getByTestId('packs-unlisted')).toHaveTextContent('12 more are not listed here.');
  });

  it('asks for the orders only where the figures say some are short, once the control rests, and records nothing', async () => {
    const { calls } = await show();
    const packsCalls = () => calls.filter((c) => new URL(c.url).pathname.endsWith('/packs'));
    // On opening: the answer for the order marked, then the orders made short at the first loss, which the line under
    // the figures names.
    await waitFor(() => expect(packsCalls()).toHaveLength(2), WAIT);
    expect(new URL(packsCalls()[0].url).searchParams.get('orderId')).toBe(
      'ee05a91c-f442-4a86-847b-0d0cd7c277d9',
    );
    expect(new URL(packsCalls()[1].url).searchParams.get('quantity')).toBe(String(late.packs.firstLoss));
    // Quantities with no order made short ask for nothing.
    for (const n of [7, 30, 119, 122]) fireEvent.change(slider(), { target: { value: String(n) } });
    await act(() => new Promise((done) => setTimeout(done, 400)));
    expect(packsCalls()).toHaveLength(2);
    // The first loss's rows come from the read made on opening.
    fireEvent.change(slider(), { target: { value: '120' } });
    await screen.findByTestId('packs-rows', {}, WAIT);
    await act(() => new Promise((done) => setTimeout(done, 400)));
    expect(packsCalls()).toHaveLength(2);
    // Another quantity that makes one short is asked for once, at that quantity.
    fireEvent.change(slider(), { target: { value: '121' } });
    await waitFor(() => expect(packsCalls()).toHaveLength(3), WAIT);
    expect(new URL(packsCalls()[2].url).searchParams.get('quantity')).toBe('121');
    await act(() => new Promise((done) => setTimeout(done, 400)));
    expect(packsCalls()).toHaveLength(3);
    // Only reads: moving it changes nothing anywhere.
    expect(
      calls.filter((c) => c.method !== 'GET' && new URL(c.url).pathname !== '/contrast/api/v1/workspace'),
    ).toEqual([]);
  });

  it('follows the shipment picked above, opening on its own answer', async () => {
    const user = userEvent.setup();
    const { detail } = await show();
    const today = detail.evidence.inbound.find((s) => s.shipmentId === TODAY)!;
    await user.click(screen.getByRole('button', { name: P.shipmentChip(today, detail) }));
    await waitFor(() =>
      expect(
        screen.getByRole('slider', { name: P.packsControlName('Candy Canes (12 ct)', today.supplierName) }),
      ).toHaveAttribute('max', '117'),
    );
    expect(screen.getByTestId('packs-shipment')).toHaveTextContent(
      /^Of the 117 packs of candy canes from Prairie Crunch Snacks$/,
    );
    expect(screen.getByTestId('packs-fewest')).toHaveTextContent(
      /^6 packs are the fewest that free Lakeview Supermarket, queue 93\. It is short by 4 packs; /,
    );
    const due = dueNowFreed(early.packs.steps as PacksStep[])!;
    expect(screen.getByTestId('packs-opening')).toHaveTextContent(
      `${due.quantity} packs free all ${due.freed} orders due now, and no quantity makes a ready order short.`,
    );
    expect(box()).toHaveValue('6');
    expect(screen.getByTestId('packs-value')).toHaveTextContent(/^of 117 packs$/);
    // No quantity costs a ready order, so the whole shipment is the last stop, and it says so when pressed.
    expect(
      within(screen.getByRole('group', { name: P.PACKS_STOPS_NAME }))
        .getAllByRole('button')
        .map((b) => b.getAttribute('aria-label')),
    ).toEqual([
      `${due.quantity} of today's ${early.packs.fullQuantity}: the fewest that free all ${due.freed} orders due now`,
      `${early.packs.fullQuantity}: all of today's ${early.packs.fullQuantity}`,
    ]);
    await user.click(screen.getByTestId('packs-stop-whole'));
    const w = stepAt(early.packs.steps as PacksStep[], early.packs.fullQuantity)!;
    expect(await screen.findByTestId('packs-said', {}, WAIT)).toHaveTextContent(
      `All ${early.packs.fullQuantity} packs: ${w.ordersGained} orders become ready, ${w.gainedDueNow} of them due now, and no ready order becomes short.`,
    );
  });

  it('says while it works every quantity out, and when it could not', async () => {
    const user = userEvent.setup();
    const { detail } = await show();
    // The mock holds no answer for the third shipment listed: it says it could not be worked out, with Try again.
    const other = detail.evidence.inbound.find((s) => s.shipmentId !== LATE && s.shipmentId !== TODAY)!;
    await user.click(screen.getByRole('button', { name: P.shipmentChip(other, detail) }));
    expect(await screen.findByTestId('packs-not-read', {}, WAIT)).toHaveTextContent(
      'What each quantity would change could not be worked out.Try again',
    );
  });

  it("waits for the first answer under a new plan after the reader's own action longer than other reads, then gives it up", async () => {
    vi.useFakeTimers();
    try {
      const signals: (AbortSignal | null | undefined)[] = [];
      // A server still working every quantity out: the request ends only when the page gives it up.
      vi.stubGlobal('fetch', (_input: string, init: RequestInit) => {
        signals.push(init.signal);
        return new Promise<Response>((_, fail) =>
          init.signal?.addEventListener('abort', () => fail(new DOMException('gave up', 'AbortError'))),
        );
      });
      // After a decision and a release every read is given up after its wait; the release makes a new plan, so the
      // packs are worked out again, which took 14 to 18 s on a fresh start and up to 53 s on a busy machine; the
      // wait is more than twice the longest, for a slower one.
      boundReads();
      const read = getShortagePacks(episode, { shipmentId: LATE, orderId: 'o-93' });
      const outcome = expect(read).rejects.toMatchObject({ status: 0, code: 'no_answer' });
      await vi.advanceTimersByTimeAsync(READ_ANSWER_MS + 10_000);
      expect(signals[0]?.aborted).toBe(false);
      expect(PACKS_ANSWER_MS).toBeGreaterThanOrEqual(120_000);
      await vi.advanceTimersByTimeAsync(PACKS_ANSWER_MS - READ_ANSWER_MS - 10_001);
      expect(signals[0]?.aborted).toBe(false);
      await vi.advanceTimersByTimeAsync(1);
      await outcome;
    } finally {
      boundReads(false);
      vi.useRealTimers();
    }
  });

  it('reads again at once where the plan moved while the packs were worked out, and never shows it as a failure', async () => {
    const answers: number[] = [];
    await show(undefined, async () => {
      // The mock in place, the first read of the packs is answered that the plan changed meanwhile.
      const mock = globalThis.fetch;
      let first = true;
      vi.stubGlobal('fetch', async (input: RequestInfo | URL, init?: RequestInit) => {
        const url = new URL(String(input instanceof Request ? input.url : input), 'http://localhost');
        if (url.pathname.endsWith('/packs') && first) {
          first = false;
          answers.push(409);
          return new Response(
            JSON.stringify({
              code: 'plan_changed',
              message: 'The board changed; reload it.',
              details: { currentPlanId: 'pl-1-2' },
              correlationId: 'c-0000000000000000000000aa',
            }),
            { status: 409, headers: { 'Content-Type': 'application/json' } },
          );
        }
        // The control's own read; the orders at the first loss are read after its answer is in.
        if (url.pathname.endsWith('/packs') && !url.searchParams.has('quantity')) answers.push(200);
        return mock(input, init);
      });
    });
    expect(answers).toEqual([409, 200]);
    expect(screen.queryByTestId('packs-not-read')).not.toBeInTheDocument();
    expect(slider()).toHaveValue(String(late.packs.firstLoss! - 1));
  });

  it('asks again, for up to a minute, while another shipment of the workspace is being worked out', async () => {
    const answers: number[] = [];
    await show(undefined, async () => {
      const mock = globalThis.fetch;
      let busy = 2;
      vi.stubGlobal('fetch', async (input: RequestInfo | URL, init?: RequestInit) => {
        const url = new URL(String(input instanceof Request ? input.url : input), 'http://localhost');
        if (url.pathname.endsWith('/packs') && busy > 0) {
          busy -= 1;
          answers.push(503);
          return new Response(
            JSON.stringify({
              code: 'workspace_busy',
              message: 'The workspace is busy; try again.',
              correlationId: 'c-0000000000000000000000ab',
            }),
            { status: 503, headers: { 'Content-Type': 'application/json', 'Retry-After': '1' } },
          );
        }
        // The control's own read; the orders at the first loss are read after its answer is in.
        if (url.pathname.endsWith('/packs') && !url.searchParams.has('quantity')) answers.push(200);
        return mock(input, init);
      });
    });
    expect(answers).toEqual([503, 503, 200]);
    expect(PACKS_BUSY_TRIES).toBeGreaterThanOrEqual(6);
  });

  it('keeps its figures in view while it is moved by keys, the figures right under the stops', async () => {
    const user = userEvent.setup();
    const seen: Element[] = [];
    const scroll = vi.fn(function (this: Element) {
      seen.push(this);
    });
    Element.prototype.scrollIntoView = scroll as unknown as Element['scrollIntoView'];
    try {
      await show();
      // The slider's stops stand on its track, and its figures come right under it.
      const control = slider().closest('.pk-control')!;
      expect(control).toContainElement(screen.getByRole('group', { name: P.PACKS_STOPS_NAME }));
      expect(control.nextElementSibling).toBe(figures());
      slider().focus();
      await waitFor(() => expect(seen).toContain(figures()));
      expect(scroll).toHaveBeenLastCalledWith({ block: 'nearest' });
      seen.length = 0;
      await user.keyboard('{PageUp}');
      await waitFor(() => expect(seen).toContain(figures()));
      // The number box too.
      seen.length = 0;
      box().focus();
      await waitFor(() => expect(seen).toContain(figures()));
    } finally {
      delete (Element.prototype as Partial<Element>).scrollIntoView;
    }
  });

  it('draws its slider with its own look, filled up to the quantity chosen', async () => {
    await show();
    expect(slider()).toHaveClass('pk-range');
    expect(slider().style.getPropertyValue('--pk-fill')).toBe(
      `${((late.packs.firstLoss! - 1) / 440) * 100}%`,
    );
    fireEvent.change(slider(), { target: { value: '440' } });
    expect(slider().style.getPropertyValue('--pk-fill')).toBe('100%');
    fireEvent.change(slider(), { target: { value: '0' } });
    expect(slider().style.getPropertyValue('--pk-fill')).toBe('0%');
  });

  it('has no axe violation, with the orders made short listed and one "Why?" open', async () => {
    const user = userEvent.setup();
    const { block } = await show();
    fireEvent.change(slider(), { target: { value: '440' } });
    await screen.findByTestId('packs-rows', {}, WAIT);
    await user.click(within(block).getAllByRole('button', { name: 'Why?' })[0]);
    expect(await axeViolations(block)).toEqual([]);
  });
});

describe("how many packs are enough, under the other reading of the shelf life's last day", () => {
  // What a real start answered for the late shipment with CONTRAST_SHELF_LIFE_LAST_DAY=counts: the answer for the
  // marked order and the orders at 120, 121 and 440 packs, its lists cut to their first orders.
  const other = counted as unknown as {
    packs: ShortagePacks['packs'];
    order: ShortagePacks['order'];
    at: ShortagePacks['at'][];
  };
  const atOf = (n: number) => other.at.find((a) => a.quantity === n)!;

  async function showOther() {
    return show(undefined, async (client, detail) => {
      const answer = (n: number | null): ShortagePacks => ({
        context: detail.context,
        packs: other.packs,
        order: n === null ? other.order : null,
        at: atOf(n ?? other.order!.fewest!),
      });
      client.setQueryData(packsKey(episode, detail.context.planId, LATE, MARKED, null), answer(null));
      for (const n of [120, 121, 440])
        client.setQueryData(packsKey(episode, detail.context.planId, LATE, null, n), answer(n));
    });
  }

  it('opens with the same sentences, worked out from its own answer', async () => {
    await showOther();
    const due = dueNowFreed(other.packs.steps)!;
    expect(screen.getByTestId('packs-opening')).toHaveTextContent(
      `${due.quantity} packs free all ${due.freed} orders due now, and up to ${other.packs.firstLoss! - 1} packs no ready order becomes short.`,
    );
    expect(screen.getByTestId('packs-fewest')).toHaveTextContent(
      /^6 packs are the fewest that free Lakeview Supermarket, queue 93\. It is short by 4 packs; the first 2 go to Main Street Market, queue 92, which is ahead of it in the queue\.$/,
    );
    expect(screen.getByTestId('packs-losses')).toHaveTextContent(
      P.packsLosses({
        firstLoss: other.packs.firstLoss,
        every: other.packs.lossAtEveryQuantityFrom,
        steps: other.packs.steps,
        full: other.packs.fullQuantity,
        partName: 'Candy Canes (12 ct)',
      }),
    );
  });

  it("says another order of Lakeview Supermarket's only where the order made short is one", async () => {
    await showOther();
    // At 121 packs the order made short is another of Lakeview Supermarket's orders: said to be another, with its own
    // day, and the order named is said to be still freed there.
    fireEvent.change(slider(), { target: { value: '121' } });
    const lost121 = atOf(121).lost.orders[0];
    expect(lost121.customerName).toBe('Lakeview Supermarket');
    const rows = await screen.findByTestId('packs-rows', {}, WAIT);
    expect(within(rows).getByTestId(`packs-lost-${lost121.position}`)).toHaveTextContent(
      new RegExp(
        `^Another Lakeview Supermarket order, queue ${lost121.position}, due ${shortDate(lost121.committedShipDate)}, Becomes short, `,
      ),
    );
    expect(screen.getByTestId('packs-still-freed')).toHaveTextContent(
      'Lakeview Supermarket, queue 93, is still freed at 121 packs.',
    );
    // At 440 the first order made short is another store's: named by its store, never "another order"; one of Lakeview
    // Supermarket's other orders among the rest is said to be another, and the one named is still freed.
    fireEvent.change(slider(), { target: { value: '440' } });
    const [first] = atOf(440).lost.orders;
    expect(first.customerName).not.toBe('Lakeview Supermarket');
    await waitFor(() =>
      expect(screen.getByTestId('packs-still-freed')).toHaveTextContent(
        'Lakeview Supermarket, queue 93, is still freed at 440 packs.',
      ),
    );
    expect(screen.getByTestId(`packs-lost-${first.position}`)).toHaveTextContent(
      new RegExp(
        `^${first.customerName}, queue ${first.position}, due ${shortDate(first.committedShipDate)}, Becomes short, `,
      ),
    );
    const own = atOf(440).lost.orders.find((o) => o.customerName === 'Lakeview Supermarket')!;
    await userEvent.setup().click(screen.getByRole('button', { name: /^Show the other / }));
    expect(screen.getByTestId(`packs-lost-${own.position}`)).toHaveTextContent(
      new RegExp(
        `^Another Lakeview Supermarket order, queue ${own.position}, due ${shortDate(own.committedShipDate)}, Becomes short, `,
      ),
    );
  });

  it('says an order of the store marked on the board is another, where the answer names no order to free', async () => {
    // Once a receipt has freed the marked order, the answer gives it no fewest and no name: the store is read from the
    // marked order's own evidence.
    await show(
      undefined,
      async (client, detail) => {
        const answer = (n: number | null): ShortagePacks => ({
          context: detail.context,
          packs: other.packs,
          order:
            n === null
              ? ({
                  ...other.order!,
                  fewest: null,
                  customerName: null,
                  position: null,
                } as unknown as ShortagePacks['order'])
              : null,
          at: atOf(n ?? 440),
        });
        client.setQueryData(packsKey(episode, detail.context.planId, LATE, MARKED, null), answer(null));
        for (const n of [120, 121, 440])
          client.setQueryData(packsKey(episode, detail.context.planId, LATE, null, n), answer(n));
      },
      'packs-opening',
    );
    expect(screen.queryByTestId('packs-fewest')).not.toBeInTheDocument();
    fireEvent.change(slider(), { target: { value: '440' } });
    const own = atOf(440).lost.orders.find((o) => o.customerName === 'Lakeview Supermarket')!;
    await screen.findByTestId('packs-rows', {}, WAIT);
    await userEvent.setup().click(screen.getByRole('button', { name: /^Show the other / }));
    await waitFor(
      () =>
        expect(screen.getByTestId(`packs-lost-${own.position}`)).toHaveTextContent(
          new RegExp(
            `^Another Lakeview Supermarket order, queue ${own.position}, due ${shortDate(own.committedShipDate)}, Becomes short, `,
          ),
        ),
      WAIT,
    );
    // No order is named as freed, so no line says the marked one is still freed.
    expect(screen.queryByTestId('packs-still-freed')).not.toBeInTheDocument();
  });
});

describe('the words of how many packs are enough', () => {
  it('says where the losses start, stop and start again, as the figures show', () => {
    const run = (from: number, to: number, ordersLost: number) => ({ from, to, ordersLost });
    const t = (firstLoss: number | null, every: number | null, steps = [run(0, 440, 0)], full = 440) =>
      P.packsLosses({ firstLoss, every, steps, full, partName: 'Candy Canes (12 ct)' });
    expect(t(null, null)).toBe('No quantity of the 440 packs of candy canes makes a ready order short.');
    expect(t(120, 120)).toBe(
      'At 120 packs the first ready order becomes short, and from there on at least one is short at every quantity.',
    );
    expect(t(120, null)).toBe(
      'At 120 packs the first ready order becomes short; all 440 packs make none short.',
    );
    expect(t(1, 1)).toBe(
      'At 1 pack the first ready order becomes short, and from there on at least one is short at every quantity.',
    );
    // The late shipment's own runs: none short at 122 and 123, then one or more from 124.
    expect(t(120, 124, lateSteps)).toBe(
      'At 120 packs the first ready order becomes short; at 122 and 123 packs none is short again, and from 124 packs on at least one is short at every quantity.',
    );
    const gaps = [
      run(0, 9, 0),
      run(10, 10, 1),
      run(11, 11, 0),
      run(12, 12, 1),
      run(13, 20, 0),
      run(21, 21, 1),
    ];
    expect(t(10, 21, gaps)).toBe(
      'At 10 packs the first ready order becomes short; at 11 and 13 to 20 packs none is short again, and from 21 packs on at least one is short at every quantity.',
    );
    const more = [
      ...gaps.slice(0, 5),
      run(21, 21, 1),
      run(22, 22, 0),
      run(23, 23, 1),
      run(24, 24, 0),
      run(25, 30, 1),
    ];
    expect(t(10, 25, more)).toBe(
      'At 10 packs the first ready order becomes short; some larger quantities make none short again, and from 25 packs on at least one is short at every quantity.',
    );
    expect(t(10, null, [run(0, 9, 0), run(10, 10, 1), run(11, 440, 0)])).toBe(
      'At 10 packs the first ready order becomes short; at 11 to 440 packs none is short again; all 440 packs make none short.',
    );
  });

  it('opens with the fewest that free the orders due now and the last quantity before a loss, under either reading', () => {
    const opening = (
      dueNow: { quantity: number; freed: number; blocked: number } | null,
      firstLoss: number | null,
    ) => P.packsOpening({ dueNow, firstLoss, full: 440, partName: 'Candy Canes (12 ct)' });
    expect(opening({ quantity: 8, freed: 3, blocked: 3 }, 120)).toBe(
      '8 packs free all 3 orders due now, and up to 119 packs no ready order becomes short.',
    );
    expect(opening({ quantity: 4, freed: 2, blocked: 2 }, null)).toBe(
      '4 packs free both orders due now, and no quantity makes a ready order short.',
    );
    expect(opening({ quantity: 1, freed: 1, blocked: 1 }, 1)).toBe(
      '1 pack frees the order due now, though at 1 pack the first ready order already becomes short.',
    );
    expect(opening({ quantity: 30, freed: 2, blocked: 5 }, 31)).toBe(
      '30 packs free 2 of the 5 orders due now, and up to 30 packs no ready order becomes short.',
    );
    expect(opening({ quantity: 30, freed: 1, blocked: 0 }, 50)).toBe(
      '30 packs free 1 order due now, and up to 49 packs no ready order becomes short.',
    );
    expect(opening(null, 120)).toBe('Up to 119 packs no ready order becomes short.');
    expect(opening(null, 1)).toBe('At 1 pack a ready order already becomes short.');
    expect(opening(null, null)).toBe(
      'No quantity of the 440 packs of candy canes makes a ready order short.',
    );
    // Once no order due now is short (a receipt has freed them), the sentence first says so.
    const none = (firstLoss: number | null) =>
      P.packsOpening({ dueNow: null, firstLoss, full: 440, partName: 'Candy Canes (12 ct)', shortDueNow: 0 });
    expect(none(3)).toBe(
      'No order due now is short of candy canes; up to 2 packs no ready order becomes short.',
    );
    expect(none(1)).toBe(
      'No order due now is short of candy canes; at 1 pack a ready order already becomes short.',
    );
    expect(none(null)).toBe(
      'No order due now is short of candy canes; no quantity of the 440 packs of candy canes makes a ready order short.',
    );
    expect(
      P.packsOpening({
        dueNow: null,
        firstLoss: 3,
        full: 440,
        partName: 'Candy Canes (12 ct)',
        shortDueNow: 2,
      }),
    ).toBe('Up to 2 packs no ready order becomes short.');
    // The figures it says are read from the answer, so the sentence holds under either reading of the shelf life's last
    // day: the fewest that free the orders due now and the first loss are the steps' own.
    const due = dueNowFreed(lateSteps)!;
    expect(stepAt(lateSteps, due.quantity)!.gainedDueNow).toBe(due.freed);
    expect(stepAt(lateSteps, due.quantity - 1)!.gainedDueNow).toBeLessThan(due.freed);
  });

  it('says why the fewest is more than the order is short by, naming the orders ahead only when they add up', () => {
    const a = (short: number, ahead: number, orders: { customerName: string; position: number }[]) =>
      P.packsAhead({ short, ahead, orders, partName: 'Candy Canes (12 ct)' });
    expect(a(4, 2, [{ customerName: 'Main Street Market', position: 92 }])).toBe(
      'It is short by 4 packs; the first 2 go to Main Street Market, queue 92, which is ahead of it in the queue.',
    );
    expect(
      a(1, 5, [
        { customerName: 'Corner Pantry', position: 88 },
        { customerName: 'Main Street Market', position: 92 },
      ]),
    ).toBe(
      'It is short by 1 pack; the first 5 go to Corner Pantry, queue 88, and Main Street Market, queue 92, which are ahead of it in the queue.',
    );
    expect(a(4, 7, [])).toBe('It is short by 4 packs; the first 7 go to orders ahead of it in the queue.');
    expect(P.packsHeadingOf(117, 'Candy Canes (12 ct)', 'Prairie Crunch Snacks')).toBe(
      'Of the 117 packs of candy canes from Prairie Crunch Snacks',
    );
    // A shipment past the date it was promised for is said to be late, where the control names it.
    expect(P.packsHeadingOf(440, 'Candy Canes (12 ct)', 'Cocoa Ridge Chocolatiers', true)).toBe(
      'Of the late 440 packs of candy canes from Cocoa Ridge Chocolatiers',
    );
  });

  it('says so when no quantity frees an order, and names one or two earlier orders in full', () => {
    expect(P.packsFreeNothing(60, 'Candy Canes (12 ct)')).toBe(
      'No quantity of the 60 packs of candy canes makes an order ready.',
    );
    const order = { customerName: 'Giftly Online', position: 120 };
    const taken = (positions: number[]) => ({
      total: positions.length,
      more: 0,
      orders: positions.map((position) => ({ position, customerName: 'Corner Pantry' })),
    });
    expect(P.packsLostRow(order, [{ partName: 'Gingerbread Cookies (10 ct)', takenBy: taken([97]) }])).toBe(
      'Giftly Online, queue 120, can no longer be packed: this receipt frees the earlier order at queue 97, which uses the gingerbread cookies it needs.',
    );
    expect(
      P.packsLostRow(order, [{ partName: 'Gingerbread Cookies (10 ct)', takenBy: taken([99, 97]) }]),
    ).toBe(
      'Giftly Online, queue 120, can no longer be packed: this receipt frees the earlier orders at queue 99 and queue 97, which use the gingerbread cookies it needs.',
    );
    expect(P.packsLostRow(order, [{ partName: 'Gingerbread Cookies (10 ct)', takenBy: taken([]) }])).toBe(
      'Giftly Online, queue 120, can no longer be packed: it is short of gingerbread cookies.',
    );
    // Another order of the store the control names: said to be another, with the day it is due, its year only outside
    // the week of the planning date.
    const ginger = [{ partName: 'Gingerbread Cookies (10 ct)', takenBy: taken([97]) }];
    expect(P.packsLostRow(order, ginger, { due: '2027-01-05', planningDate: '2026-12-11' })).toBe(
      'Another order of Giftly Online, queue 120, due Tue 5 Jan 2027, can no longer be packed: this receipt frees the earlier order at queue 97, which uses the gingerbread cookies it needs.',
    );
    expect(P.packsLostRow(order, ginger, { due: '2026-12-12', planningDate: '2026-12-11' })).toMatch(
      /^Another order of Giftly Online, queue 120, due Sat 12 Dec, can no longer be packed: /,
    );
    expect(P.packsStillFreed('Giftly Online', 93, 1, 'Candy Canes (12 ct)')).toBe(
      'Giftly Online, queue 93, is still freed at 1 pack.',
    );
    // The answer to "Why?": five of the orders ahead by name, nearest first, and the rest as a number.
    expect(P.packsWhy('Gingerbread Cookies (10 ct)', taken([97, 95, 90, 88, 80, 71]))).toBe(
      'Orders ahead of it in the queue that this receipt makes ready now take the gingerbread cookies it needed, nearest first: Corner Pantry (queue 97), Corner Pantry (queue 95), Corner Pantry (queue 90), Corner Pantry (queue 88), Corner Pantry (queue 80), and 1 more.',
    );
    expect(P.packsWhy('Gingerbread Cookies (10 ct)', taken([97]))).toBe(
      'Orders ahead of it in the queue that this receipt makes ready now take the gingerbread cookies it needed, nearest first: Corner Pantry (queue 97).',
    );
  });

  it('says what a quantity frees and costs, with what one more costs where the losses begin', () => {
    const s = (ordersGained: number, gainedDueNow: number, ordersLost: number) => ({
      ordersGained,
      gainedDueNow,
      ordersLost,
      netOrders: ordersGained - ordersLost,
    });
    const said = (n: number, x: ReturnType<typeof s>, whole = false, next: number | null = null) =>
      P.packsSaid(n, 'Candy Canes (12 ct)', x, { whole, next: next === null ? null : { ordersLost: next } });
    expect(said(6, s(2, 2, 0))).toBe(
      'At 6 packs, 2 orders become ready, both due now, and no ready order becomes short.',
    );
    expect(said(1, s(1, 1, 0))).toBe(
      'At 1 pack, 1 order becomes ready, due now, and no ready order becomes short.',
    );
    expect(said(9, s(4, 4, 0), false, 0)).toBe(
      'At 9 packs, 4 orders become ready, all 4 due now, and no ready order becomes short.',
    );
    expect(said(119, s(58, 3, 0), false, 1)).toBe(
      'At 119 packs, 58 orders become ready, 3 of them due now, and no ready order becomes short; 1 pack more makes a ready order short.',
    );
    expect(said(50, s(20, 0, 0), false, 2)).toBe(
      'At 50 packs, 20 orders become ready, and no ready order becomes short; 1 pack more makes 2 ready orders short.',
    );
    expect(said(300, s(90, 3, 4), false, 5)).toBe(
      'At 300 packs, 90 orders become ready, 3 of them due now, and 4 ready orders become short, net +86 orders.',
    );
    expect(said(440, s(113, 3, 10), true)).toBe(
      'All 440 packs: 113 orders become ready, 3 of them due now, and 10 ready orders become short, net +103 orders.',
    );
    expect(said(60, s(0, 0, 1), true)).toBe(
      'All 60 packs: no order becomes ready, and 1 ready order becomes short, net -1 order.',
    );
    expect(P.packsUnlisted(1)).toBe('1 more is not listed here.');
  });

  it('puts each stop once, in order of quantity, and leaves out a stop no quantity reaches', () => {
    const answer = (fewest: number | null, firstLoss: number | null, full = 440) =>
      ({
        packs: { fullQuantity: full, firstLoss },
        order: fewest === null ? null : { customerName: 'Lakeview Supermarket', fewest },
      }) as unknown as ShortagePacks;
    const stops = (a: ShortagePacks) => packsStops(a).map((x) => `${x.kind} ${x.quantity}`);
    // The last quantity before the first loss and the first loss itself stand side by side.
    expect(stops(answer(6, 120))).toEqual(['fewest 6', 'safe 119', 'loss 120', 'whole 440']);
    expect(stops(answer(200, 120))).toEqual(['safe 119', 'loss 120', 'fewest 200', 'whole 440']);
    // No ready order is ever made short: the whole shipment is the last quantity that costs none.
    expect(stops(answer(6, null, 117))).toEqual(['fewest 6', 'whole 117']);
    // The fewest is the last quantity before a loss: one stop, the order's, then the loss.
    expect(stops(answer(119, 120))).toEqual(['fewest 119', 'loss 120', 'whole 440']);
    // A loss from the first pack: no quantity before it frees anything without cost.
    expect(stops(answer(6, 1))).toEqual(['loss 1', 'fewest 6', 'whole 440']);
    // The first loss at the whole shipment: one stop, the whole shipment's.
    expect(stops(answer(6, 440))).toEqual(['fewest 6', 'safe 439', 'whole 440']);
    // No order named, or none freed by any quantity.
    expect(stops(answer(null, 120))).toEqual(['safe 119', 'loss 120', 'whole 440']);
    expect(stops(answer(440, 120))).toEqual(['safe 119', 'loss 120', 'whole 440']);
  });

  it('reads the figures of any quantity from the runs of equal figures', () => {
    // The last run, as the answer at the full shipment gives its figures.
    const all = late.at.find((a) => a.quantity === 440)!;
    expect(stepAt(lateSteps, 440)).toMatchObject({
      from: 229,
      to: 440,
      ordersGained: all.ordersGained,
      ordersLost: all.ordersLost,
    });
    expect(stepAt(lateSteps, 0)).toMatchObject({ ordersGained: 0, ordersLost: 0 });
    expect(stepAt(lateSteps, 441)).toBeNull();
  });
});

describe('the control at the boundary: where it opens, the cost as a count', () => {
  const counts = counted as unknown as {
    packs: ShortagePacks['packs'];
    order: ShortagePacks['order'];
    at: ShortagePacks['at'][];
  };
  /** The control on the answer of a start that counts the shelf life's last day. */
  const primeCounts = async (client: QueryClient, detail: ShortageDetail) => {
    client.setQueryData(packsKey(episode, detail.context.planId, LATE, MARKED, null), {
      context: detail.context,
      packs: counts.packs,
      order: counts.order,
      at: counts.at.find((a) => a.quantity === counts.order!.fewest)!,
    } satisfies ShortagePacks);
  };

  it('opens on the quantity before the first loss under either reading, its stop pressed', async () => {
    for (const [answer, prime] of [
      [late.packs, undefined],
      [counts.packs, primeCounts],
    ] as const) {
      const view = await show(undefined, prime);
      const safe = answer.firstLoss! - 1;
      expect(slider()).toHaveValue(String(safe));
      expect(screen.getByTestId('packs-stop-safe')).toHaveAttribute('aria-pressed', 'true');
      expect(figures()).toHaveAccessibleName(`At ${safe} packs`);
      view.unmount();
    }
  });

  it('opens on the fewest for the order named where no quantity costs a ready order, else on the whole shipment', () => {
    const base = { context: {}, at: {} } as unknown as ShortagePacks;
    const packs = (firstLoss: number | null) =>
      ({ ...late.packs, firstLoss }) as unknown as ShortagePacks['packs'];
    const order = late.order as unknown as ShortagePacks['order'];
    expect(openingQuantity({ ...base, packs: packs(120), order })).toBe(119);
    expect(openingQuantity({ ...base, packs: packs(null), order })).toBe(late.order!.fewest);
    expect(openingQuantity({ ...base, packs: packs(1), order })).toBe(late.order!.fewest);
    expect(openingQuantity({ ...base, packs: packs(null), order: null })).toBe(440);
  });

  it('says what Enter gives while a mark has the focus, and nothing of Enter once the control is there', async () => {
    const user = userEvent.setup();
    await show();
    const enter = () => screen.getByTestId('packs-how-enter');
    const said = (n: number | null) => {
      expect(enter()).toHaveAttribute('data-shown', String(n !== null));
      expect(enter()).toHaveAttribute('aria-hidden', String(n === null));
      if (n !== null) expect(enter()).toHaveTextContent(`Enter gives ${n}.`);
    };
    const safe = late.packs.firstLoss! - 1;
    expect(slider()).toHaveValue(String(safe));
    expect(screen.getByTestId('packs-how')).toHaveTextContent(
      /^Drag, press \+ or -, type, or press a mark\. /,
    );
    said(null);
    // The first loss's mark takes the focus, as "Compare 119 and 120 packs" gives it: Enter there gives 120.
    act(() => screen.getByTestId('packs-stop-loss').focus());
    said(late.packs.firstLoss!);
    await user.keyboard('{Enter}');
    expect(slider()).toHaveValue(String(late.packs.firstLoss));
    // On the quantity of the mark that has the focus, Enter gives nothing new, so nothing is said of it.
    said(null);
    // Another mark with the focus names its own quantity; the slider with the focus names none.
    act(() => screen.getByTestId('packs-stop-safe').focus());
    said(safe);
    act(() => slider().focus());
    said(null);
  });

  it('counts the ready orders the first loss makes short with no minus sign, under either reading', async () => {
    const user = userEvent.setup();
    for (const [answer, prime] of [
      [late.packs, undefined],
      [counts.packs, primeCounts],
    ] as const) {
      const view = await show(undefined, prime);
      await user.click(screen.getByTestId('packs-stop-loss'));
      const s = stepAt(answer.steps as PacksStep[], answer.firstLoss!)!;
      expect(s.ordersLost).toBeGreaterThan(0);
      const lost = within(figures()).getAllByRole('definition')[1].textContent;
      expect(lost).toBe(`${s.ordersLost}${s.basketsLost} ${s.basketsLost === 1 ? 'basket' : 'baskets'}`);
      expect(lost).not.toMatch(/[-−]/);
      view.unmount();
    }
  });
});

describe('the control drawn as a track', () => {
  const counts = counted as unknown as {
    packs: ShortagePacks['packs'];
    order: ShortagePacks['order'];
    at: ShortagePacks['at'][];
  };
  /** The control on the answer of a start that counts the shelf life's last day. */
  const primeCounts = async (client: QueryClient, detail: ShortageDetail) => {
    client.setQueryData(packsKey(episode, detail.context.planId, LATE, MARKED, null), {
      context: detail.context,
      packs: counts.packs,
      order: counts.order,
      at: counts.at.find((a) => a.quantity === counts.order!.fewest)!,
    } satisfies ShortagePacks);
  };
  const READINGS = [
    ['too soon', late.packs as unknown as ShortagePacks['packs'], undefined],
    ['counts', counts.packs, primeCounts],
  ] as const;
  const group = () => screen.getByRole('group', { name: P.PACKS_STOPS_NAME });

  it.each(READINGS)(
    'marks four quantities, each a button showing its number, in order (%s)',
    async (_, packs, prime) => {
      const { detail } = await show(undefined, prime);
      const due = dueNowFreed(packs.steps)!;
      const first = packs.firstLoss!;
      const quantities = [due.quantity, first - 1, first, packs.fullQuantity];
      const buttons = within(group()).getAllByRole('button');
      expect(buttons.map((b) => b.textContent)).toEqual(quantities.map(String));
      expect([...quantities].sort((a, b) => a - b)).toEqual(quantities);
      // Each name starts with the number it shows.
      buttons.forEach((b, i) => expect(b).toHaveAccessibleName(new RegExp(`^${quantities[i]}( of|:)`)));
      // It opens on the last quantity before the first loss, that button pressed.
      expect(buttons.map((b) => b.getAttribute('aria-pressed'))).toEqual(['false', 'true', 'false', 'false']);
      expect(slider().getAttribute('aria-valuetext')).toMatch(
        /; the last before a ready order becomes short$/,
      );
      // The captions, hidden from a reader of words (the buttons carry the words), with the answer's figures.
      const captions = screen.getByTestId('packs-captions');
      expect(captions).toHaveAttribute('aria-hidden', 'true');
      const blocked = detail.shortage.figures.blockedOrders;
      expect(due.freed).toBe(blocked.overdue + blocked.today);
      const lost = stepAt(packs.steps, first)!.ordersLost;
      expect([...captions.querySelectorAll('.pk-caption')].map((c) => c.textContent)).toEqual([
        `All ${due.freed} due now ready`,
        lost === 1 ? 'First to make a ready order short' : `First to make ${lost} ready orders short`,
        'The whole delivery',
      ]);
      // A stem behind the slider at each marked quantity, hidden from a reader of words too.
      const stems = screen.getByTestId('packs-track').querySelector('.pk-stems')!;
      expect(stems).toHaveAttribute('aria-hidden', 'true');
      expect([...stems.querySelectorAll('.pk-stem')].map((s) => s.getAttribute('data-quantities'))).toEqual(
        quantities.map(String),
      );
      expect(screen.getByTestId('packs-track')).toHaveAttribute('data-mode', 'positioned');
      expect(screen.queryByTestId('packs-legend')).toBeNull();
    },
  );

  it.each(READINGS)(
    'goes to the fewest for the order marked from the sentence about it (%s)',
    async (_, __, prime) => {
      const user = userEvent.setup();
      await show(undefined, prime);
      const order = (prime ? counts.order : late.order)!;
      const go = screen.getByRole('button', { name: `Go to ${order.fewest} packs` });
      expect(group()).not.toContainElement(go);
      await user.click(go);
      expect(box()).toHaveValue(String(order.fewest));
      expect(go).toHaveFocus();
      expect(slider().getAttribute('aria-valuetext')).toMatch(/; the fewest that free Lakeview Supermarket$/);
      expect(within(group()).queryAllByRole('button', { pressed: true })).toEqual([]);
    },
  );

  it('marks only the fewest that free the orders due now and the whole on today’s 117, with no loss caption', async () => {
    const user = userEvent.setup();
    const { detail } = await show();
    const today = detail.evidence.inbound.find((s) => s.shipmentId === TODAY)!;
    await user.click(screen.getByRole('button', { name: P.shipmentChip(today, detail) }));
    const control = screen.getByRole('slider', {
      name: P.packsControlName('Candy Canes (12 ct)', today.supplierName),
    });
    await waitFor(() => expect(control).toHaveAttribute('max', '117'), WAIT);
    const due = dueNowFreed(early.packs.steps as PacksStep[])!;
    expect(
      within(group())
        .getAllByRole('button')
        .map((b) => b.textContent),
    ).toEqual([String(due.quantity), String(early.packs.fullQuantity)]);
    expect(
      [...screen.getByTestId('packs-captions').querySelectorAll('.pk-caption')].map((c) => c.textContent),
    ).toEqual([`All ${due.freed} due now ready`, 'The whole delivery']);
  });
});

describe('the strip of what every quantity costs, over the slider', () => {
  const strip = () => screen.getByTestId('packs-strip');

  it('draws over the slider a bar per run of quantities that costs ready orders, told in words to a reader of words', async () => {
    await show();
    expect(screen.getByTestId('packs-strip-words')).toHaveTextContent(
      /^No ready order becomes short up to 119 packs; one at 120 and 121; none at 122 and 123; at least one from 124 on, and 9 at all 440 packs\.$/,
    );
    // The drawing itself is hidden from a reader of words, who hears the sentence instead.
    const bars = screen.getByTestId('packs-strip-bars');
    expect(bars).toHaveAttribute('aria-hidden', 'true');
    // Its key, under the track, says what the bars count; hidden from a reader of words in the same way.
    const key = screen.getByTestId('packs-strip-key');
    expect(key).toHaveTextContent(/^Bars: ready orders made short at each quantity$/);
    expect(key).toHaveAttribute('aria-hidden', 'true');
    // Every bar is a run of the answer's quantities that makes some ready orders short, with the count it draws.
    const drawn = [...bars.querySelectorAll('rect')].map((r) => ({
      from: Number(r.getAttribute('data-from')),
      to: Number(r.getAttribute('data-to')),
      lost: Number(r.getAttribute('data-lost')),
    }));
    expect(drawn[0]).toEqual({ from: 120, to: 121, lost: 1 });
    expect(drawn[1]!.from).toBe(124);
    for (const b of drawn)
      for (let q = b.from; q <= b.to; q += 1)
        expect(stepAt(lateSteps, q)!.ordersLost, `at ${q}`).toBe(b.lost);
    expect(drawn[drawn.length - 1]).toMatchObject({ to: 440, lost: 9 });
    // It stands directly over the groove, inside the track, before the slider.
    const groove = slider().closest('.pk-groove')!;
    expect(strip().nextElementSibling).toBe(groove);
    expect(strip().closest('.pk-control')).toHaveAttribute('data-strip', 'true');
  });

  it('magnifies 119 to 124, filled where a ready order becomes short, and a press there moves the control', async () => {
    await show();
    const inset = screen.getByTestId('packs-inset');
    expect(inset).toHaveAttribute('aria-hidden', 'true');
    // Named as a magnified view, and clear of the strip it magnifies a stretch of.
    expect(inset).toHaveTextContent(/^Magnified119/);
    expect(strip().contains(inset)).toBe(false);
    const cells = [...inset.querySelectorAll<HTMLElement>('.pk-inset-cell')];
    expect(cells.map((c) => [c.dataset.cell, c.dataset.short ?? ''])).toEqual([
      ['119', ''],
      ['120', 'true'],
      ['121', 'true'],
      ['122', ''],
      ['123', ''],
      ['124', 'true'],
    ]);
    expect(inset.querySelectorAll('.pk-inset-label')[0]).toHaveTextContent(/^119$/);
    expect(inset.querySelectorAll('.pk-inset-label')[1]).toHaveTextContent(/^124$/);
    // The control opens on 119: its cell is the one marked as here.
    expect(cells[0]).toHaveAttribute('data-here', 'true');
    fireEvent.click(cells[3]!);
    expect(slider()).toHaveValue('122');
    expect(box()).toHaveValue('122');
    expect(inset.querySelector('[data-here]')).toHaveAttribute('data-cell', '122');
    expect(within(figures()).getAllByRole('definition')[1]).toHaveTextContent(/^00 baskets$/);
    // A press on either end's figure moves it to that figure.
    fireEvent.click(inset.querySelectorAll('.pk-inset-label')[1]!);
    expect(slider()).toHaveValue('124');
    fireEvent.click(inset.querySelectorAll('.pk-inset-label')[0]!);
    expect(slider()).toHaveValue('119');
  });

  it('has a marker that follows the slider', async () => {
    await show();
    const marker = screen.getByTestId('packs-strip-marker');
    expect(marker).toHaveAttribute('aria-hidden', 'true');
    const stem = (q: number) => document.querySelector<HTMLElement>(`.pk-stem[data-quantities="${q}"]`)!;
    expect(marker.style.left).not.toBe('');
    expect(marker.style.left).toBe(stem(119).style.left);
    fireEvent.change(slider(), { target: { value: '440' } });
    expect(marker.style.left).toBe(stem(440).style.left);
  });

  it('is not drawn on a delivery no quantity of which makes a ready order short', async () => {
    const user = userEvent.setup();
    const { detail } = await show();
    const today = detail.evidence.inbound.find((s) => s.shipmentId === TODAY)!;
    await user.click(screen.getByRole('button', { name: P.shipmentChip(today, detail) }));
    const control = screen.getByRole('slider', {
      name: P.packsControlName('Candy Canes (12 ct)', today.supplierName),
    });
    await waitFor(() => expect(control).toHaveAttribute('max', '117'), WAIT);
    expect(screen.queryByTestId('packs-strip')).toBeNull();
    expect(screen.queryByTestId('packs-strip-key')).toBeNull();
    expect(control.closest('.pk-control')).not.toHaveAttribute('data-strip');
  });

  it('says at 119 and at 120, once the control rests, that the total has not changed but which orders can be packed has', async () => {
    const user = userEvent.setup();
    await show();
    const point =
      'At 119 packs 58 orders become ready and none short; at 120, 59 become ready and one short. The total has not changed. Which orders you can pack has.';
    expect(await screen.findByTestId('packs-point', {}, WAIT)).toHaveTextContent(point);
    expect(screen.queryByTestId('packs-said')).toBeNull();
    await user.click(screen.getByTestId('packs-stop-loss'));
    await waitFor(() => expect(screen.getByTestId('packs-point')).toHaveTextContent(point), WAIT);
    // It takes the place of the sentence at the stop, at 119 and at 120 alike.
    expect(screen.queryByTestId('packs-said')).toBeNull();
    // Elsewhere, even at a mark, it is not said, and the sentence at the stop is.
    await user.click(screen.getByTestId('packs-stop-whole'));
    await screen.findByTestId('packs-said', {}, WAIT);
    expect(screen.queryByTestId('packs-point')).toBeNull();
  });

  it('has no axe violation with the strip drawn', async () => {
    const { container } = await show();
    expect(await axeViolations(container)).toEqual([]);
  });
});
