import { QueryClientProvider, type QueryClient } from '@tanstack/react-query';
import { fireEvent, screen, waitFor, within } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { afterEach, describe, expect, it, vi } from 'vitest';
import { getBoard, getShortage } from '@/api/client';
import { count } from '@/api/format';
import { createQueryClient, keys } from '@/api/hooks';
import type { PacksStep, ShortageDetail, ShortagePacks } from '@/api/types';
import fixture from '@/devmock/packs.json';
import { mockApi } from '@/devmock/testing';
import { axeViolations } from '@/test/a11y';
import { renderUi } from '@/test/render';
import { FixBlock } from './FixBlock';
import { dueNowFreed, packsKey } from './packs';
import { PacksLink } from './PacksLink';
import { ordinal } from './packsWords';
import counted from './packs-counts.json';
import * as P from './words';

const episode = 'se-1-PART001-1';
/** The late shipment, 440 packs of candy canes from Cocoa Ridge Chocolatiers, and the 117 packs expected today. */
const LATE = 'd9882c88-e199-4d8b-a7c6-42243814230c';
const TODAY = 'a91f55ee-528e-43a5-9dfc-97b445ea05e6';
/** The order marked on the board in the mock, which the control asks about. */
const MARKED = 'ee05a91c-f442-4a86-847b-0d0cd7c277d9';
const WAIT = { timeout: 5_000 };
const late = fixture.shipments.find((s) => s.packs.shipmentId === LATE)!;

afterEach(() => {
  vi.unstubAllGlobals();
  localStorage.clear();
});

/** The tiles, the link in the slot directly under them (as the shortage view puts it), and the control further down. */
async function show(
  change?: (detail: ShortageDetail) => ShortageDetail,
  prime?: (client: QueryClient, detail: ShortageDetail) => void,
) {
  const mock = mockApi();
  const base = await getShortage(episode);
  const board = await getBoard();
  const detail = change ? change(base) : base;
  const client = createQueryClient();
  client.setQueryData(keys.board('due_now'), { pages: [board], pageParams: [null] });
  prime?.(client, detail);
  const view = renderUi(
    <QueryClientProvider client={client}>
      <FixBlock
        detail={detail}
        worklistUrl={null}
        timeZone="Europe/London"
        decision={<PacksLink detail={detail} />}
      />
    </QueryClientProvider>,
  );
  return { ...view, ...mock, detail };
}

/** The boundary the line says once the control's answer is in, from that answer's own figures, with its link. */
function expected(
  detail: ShortageDetail,
  steps: PacksStep[],
  firstLoss: number,
  opening = "If today's 117 do not arrive: ",
) {
  const due = dueNowFreed(steps)!;
  const b = detail.shortage.figures.blockedOrders;
  expect(due.freed).toBe(b.overdue + b.today);
  return `${opening}${count(due.quantity)} of the late 440 free all ${count(due.freed)} due now, and the ${ordinal(firstLoss)} makes a ready order short. Compare ${count(firstLoss - 1)} and ${count(firstLoss)} packs`;
}
const filled = () => screen.findByTestId('packs-boundary', {}, WAIT);

const packsReads = (calls: { url: string }[]) =>
  calls.filter(
    (c) => new URL(c.url).pathname.endsWith('/packs') && !new URL(c.url).searchParams.has('quantity'),
  );

describe('the link under the tiles to how many packs are enough', () => {
  it("stands from the first paint, then says the control's best fact in the same line, as the other case", async () => {
    const { detail, calls } = await show();
    // At once, before the control's answer: plain words that lead to the control, in the line that will hold the figures.
    const line = screen.getByTestId('packs-link-line');
    expect(screen.getByTestId('packs-link')).toHaveTextContent(
      "If today's 117 do not arrive: how many of the late 440 are enough?",
    );
    // It is the first thing under the tiles.
    expect(
      screen.getByTestId('shortage-result').compareDocumentPosition(line) & Node.DOCUMENT_POSITION_FOLLOWING,
    ).toBeTruthy();
    expect(screen.getByTestId('shortage-result').nextElementSibling).toBe(line);
    await filled();
    expect(screen.getByTestId('packs-link-line')).toBe(line);
    expect(screen.getByTestId('packs-boundary')).toHaveTextContent(
      expected(detail, late.packs.steps as PacksStep[], late.packs.firstLoss!),
    );
    // In ink, not a link: only "Compare 119 and 120 packs" is one.
    expect(screen.getByTestId('packs-boundary').tagName).toBe('DIV');
    expect(screen.getByTestId('packs-boundary').closest('a, button')).toBeNull();
    expect(screen.getByTestId('packs-link')).toHaveTextContent(
      `Compare ${late.packs.firstLoss! - 1} and ${late.packs.firstLoss} packs`,
    );
    // The same read as the control's: asked once for both.
    await screen.findByTestId('packs-fewest', {}, WAIT);
    expect(packsReads(calls)).toHaveLength(1);
    expect(new URL(packsReads(calls)[0].url).searchParams.get('orderId')).toBe(MARKED);
  });

  it('says the figures of the answer under the other reading of the 21st day', async () => {
    const other = counted as unknown as {
      packs: ShortagePacks['packs'];
      order: ShortagePacks['order'];
      at: ShortagePacks['at'][];
    };
    const { detail } = await show(undefined, (client, d) => {
      client.setQueryData(packsKey(episode, d.context.planId, LATE, MARKED, null), {
        context: d.context,
        packs: other.packs,
        order: other.order,
        at: other.at.find((a) => a.quantity === other.order!.fewest)!,
      } satisfies ShortagePacks);
    });
    await filled();
    expect(screen.getByTestId('packs-boundary')).toHaveTextContent(
      expected(detail, other.packs.steps, other.packs.firstLoss!),
    );
  });

  it('brings the control to the last quantity before the first loss, the first loss focused, when pressed', async () => {
    const user = userEvent.setup();
    const scrolled: Element[] = [];
    const before = Element.prototype.scrollIntoView;
    Element.prototype.scrollIntoView = function (this: Element) {
      scrolled.push(this);
    };
    try {
      await show();
      await filled();
      const first = late.packs.firstLoss!;
      const slider = screen.getByRole('slider', { name: /^Packs of candy canes received from / });
      // Moved elsewhere first: the link brings it back.
      fireEvent.change(slider, { target: { value: '30' } });
      expect(slider).toHaveValue('30');
      const link = screen.getByRole('button', { name: `Compare ${first - 1} and ${first} packs` });
      await user.click(link);
      expect(slider).toHaveValue(String(first - 1));
      const loss = screen.getByTestId('packs-stop-loss');
      expect(loss).toHaveFocus();
      expect(loss).toHaveAccessibleName(`${first}: the first that makes a ready order short`);
      expect(scrolled).toContain(screen.getByTestId('packs-heading'));
      // One Enter shows the first loss.
      await user.keyboard('{Enter}');
      expect(slider).toHaveValue(String(first));
      // By keys too: Tab reaches the link, and Enter does the same.
      link.focus();
      await user.keyboard('{Enter}');
      expect(slider).toHaveValue(String(first - 1));
      expect(loss).toHaveFocus();
    } finally {
      Element.prototype.scrollIntoView = before;
    }
  });

  it('sets its figures in weight 600 and draws no sentence where the answer has no first loss', async () => {
    await show();
    await filled();
    const figures = [...screen.getByTestId('packs-boundary').querySelectorAll('[data-figure]')];
    const due = dueNowFreed(late.packs.steps as PacksStep[])!;
    expect(figures.map((f) => f.textContent)).toEqual([
      count(due.quantity),
      count(due.freed),
      ordinal(late.packs.firstLoss!),
    ]);
    for (const f of figures) expect(f).toHaveStyle({ fontWeight: '600' });
  });

  it('draws no line once the answer has no first loss, never an empty one', async () => {
    await show(undefined, (client, d) => {
      client.setQueryData(packsKey(episode, d.context.planId, LATE, MARKED, null), {
        context: d.context,
        packs: { ...(late.packs as unknown as ShortagePacks['packs']), firstLoss: null },
        order: late.order as unknown as ShortagePacks['order'],
        at: late.at.find((a) => a.quantity === late.order!.fewest) as unknown as ShortagePacks['at'],
      } satisfies ShortagePacks);
    });
    await screen.findByTestId('packs-fewest', {}, WAIT);
    expect(screen.queryByTestId('packs-link-line')).not.toBeInTheDocument();
    expect(screen.queryByTestId('packs-boundary')).not.toBeInTheDocument();
  });

  it('draws nothing, never an empty line, while the control shows a shipment that costs no ready order', async () => {
    const user = userEvent.setup();
    const { detail } = await show();
    expect(screen.getByTestId('packs-link-line')).toBeInTheDocument();
    const today = detail.evidence.inbound.find((s) => s.shipmentId === TODAY)!;
    expect(today.whatItFrees.ordersLost).toBe(0);
    await user.click(screen.getByRole('button', { name: P.shipmentChip(today, detail) }));
    await waitFor(() => expect(screen.queryByTestId('packs-link-line')).not.toBeInTheDocument());
    expect(screen.getByTestId('packs')).toBeInTheDocument();
  });

  it('draws nothing where the late shipment would cost no ready order', async () => {
    await show((d) => ({
      ...d,
      evidence: {
        ...d.evidence,
        inbound: d.evidence.inbound.map((s) =>
          s.shipmentId === LATE ? { ...s, whatItFrees: { ...s.whatItFrees, ordersLost: 0 } } : s,
        ),
      },
    }));
    await screen.findByTestId('packs-fewest', {}, WAIT);
    expect(screen.queryByTestId('packs-link-line')).not.toBeInTheDocument();
  });

  it('says the boundary with no case where the rules lead with that same late shipment', async () => {
    const { detail } = await show((d) => ({
      ...d,
      evidence: { ...d.evidence, rulesPick: 'chase_supplier' },
    }));
    expect(screen.getByTestId('packs-link')).toHaveTextContent('How many of the late 440 are enough?');
    await filled();
    expect(screen.getByTestId('packs-boundary')).toHaveTextContent(
      expected(detail, late.packs.steps as PacksStep[], late.packs.firstLoss!, ''),
    );
  });

  it('has no axe violation', async () => {
    const { container } = await show();
    await filled();
    expect(within(container).getByTestId('packs-link-line')).toBeInTheDocument();
    expect(await axeViolations(container)).toEqual([]);
  });
});
