import { MantineProvider } from '@mantine/core';
import { QueryClientProvider } from '@tanstack/react-query';
import { act, fireEvent, render, screen, waitFor, within } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { afterEach, expect, it, vi } from 'vitest';
import { approveRelease, getBoard, getCalendar, newAction, previewRelease } from '@/api/client';
import { dayMonth, shortDate } from '@/api/format';
import { createQueryClient, planPress } from '@/api/hooks';
import { answerOwnAction, pressOwnAction } from '@/api/ownChange';
import { mockApi } from '@/devmock/testing';
import { BoardPanel } from '@/panels/board/BoardPanel';
import { renderPage } from '@/test/app';
import { CalendarPanel, CalendarView } from './CalendarPanel';
import { readDayOrders, shipmentFit } from './DayMap';
import { states, type CalendarResponse } from './types';
import * as C from './words';
import * as W from '@/api/words';
import { axeViolations } from '@/test/a11y';

afterEach(() => {
  vi.unstubAllGlobals();
  vi.restoreAllMocks();
  localStorage.clear();
});
async function setup() {
  const mock = mockApi();
  const board = await getBoard();
  const data = await getCalendar(board.context.planId);
  return { ...mock, board, data };
}

it('keeps daily and beyond totals equal to the development board tabs and states', async () => {
  const { board, data } = await setup();
  for (const range of data.ranges) {
    const columns = data.days.filter((d) =>
      range.tab === 'due_now' ? d.overdue || d.today : d.dueGroup === range.tab,
    );
    const beyond = range.tab === 'later' && data.beyond ? [data.beyond] : [];
    expect([...columns, ...beyond].reduce((n, d) => n + d.orders - d.counts.released.orders, 0)).toBe(
      board.tabs[range.tab],
    );
  }
  for (const state of states)
    expect(
      [...data.days, ...(data.beyond ? [data.beyond] : [])].reduce((n, d) => n + d.counts[state].orders, 0),
    ).toBe(board.summary.byState[state].orders);
});

it('answers the shipments by day, then by shipment, as the instance does', async () => {
  const { data } = await setup();
  const order = data.shipments.map((s) => `${s.day || '~'} ${s.shipmentId}`);
  expect(order).toEqual([...order].sort((a, b) => a.localeCompare(b)));
});

it('selects days by keyboard, opens the store fold and exposes the same counts in a table', async () => {
  const { data } = await setup();
  const onShow = vi.fn();
  const user = userEvent.setup();
  render(
    <MantineProvider>
      <CalendarView data={data} tab="due_now" part="" onPart={() => {}} onShow={onShow} />
    </MantineProvider>,
  );
  const today = screen.getByRole('button', { name: /Fri 11 Dec: .*today/ });
  today.focus();
  await user.keyboard('{ArrowRight}{Enter}');
  const card = screen.getByRole('region', { name: 'The day you picked' });
  expect(card).toHaveTextContent('Sat 12 Dec');
  await user.click(within(card).getByRole('button'));
  expect(onShow).toHaveBeenCalledWith({ from: '2026-12-12', to: '2026-12-12' });
  today.focus();
  await user.keyboard('{ArrowLeft}{Home}');
  expect(today).toHaveFocus();
  await user.click(screen.getByText('By store'));
  expect(screen.getByText('By store').closest('details')).toHaveAttribute('open');
  const table = screen.getByRole('table', { name: 'Calendar orders and baskets by day' });
  expect(within(table).getAllByRole('row')).toHaveLength(data.days.length + (data.beyond ? 1 : 0) + 1);
  for (const day of data.days) {
    const row = within(table)
      .getAllByRole('row')
      .find((r) => r.textContent?.startsWith(shortDate(day.date)));
    expect(row).toBeDefined();
    expect(
      within(row!)
        .getAllByRole('cell')
        .map((c) => Number(c.textContent)),
    ).toEqual([day.orders, day.baskets, ...states.map((s) => day.counts[s].orders)]);
  }
  const calendar = screen.getByRole('region', { name: 'Order calendar' });
  expect(calendar.querySelectorAll('.calendar-day[tabindex="0"]')).toHaveLength(1);
  expect(
    calendar.querySelectorAll('.calendar-arrivals [tabindex="0"], .calendar-stores [tabindex="0"]'),
  ).toHaveLength(0);
  expect(await axeViolations(screen.getByRole('region', { name: 'Order calendar' }))).toEqual([]);
  expect(document.querySelector('[title]')).toBeNull();
  expect(document.querySelector('.calendar-shipment[data-late="true"]')).not.toBeNull();
});

/**
 * Each day's column stands where the strip has scrolled it (`at`: its place with the strip at its start); a day not
 * named is far to the right. The strip is 1,000 px wide from 20 px. On a phone's width when `phone` is set.
 */
function stripAt(at: Record<string, number>, { phone = false } = {}) {
  if (phone) {
    const real = window.matchMedia;
    vi.spyOn(window, 'matchMedia').mockImplementation((query: string) => ({
      ...real(query),
      matches: query === '(max-width: 36em)',
      media: query,
    }));
  }
  vi.spyOn(Element.prototype, 'getBoundingClientRect').mockImplementation(function (this: Element) {
    const box = (left: number, width: number) =>
      ({ left, right: left + width, top: 0, bottom: 0, width, height: 0, x: left, y: 0 }) as DOMRect;
    if (this.classList.contains('calendar-scroll')) return box(20, 1000);
    if (!this.classList.contains('calendar-column')) return box(0, 40);
    const label = this.querySelector('.calendar-day')?.getAttribute('aria-label') ?? '';
    const day = Object.keys(at).find((d) => label.startsWith(d));
    return box(day ? at[day]! - (this.closest('.calendar-scroll') as HTMLElement).scrollLeft : 2000, 40);
  });
}

function calendarView(data: CalendarResponse, tab: 'due_now' | 'next_7_days' | 'later') {
  return (
    <MantineProvider>
      <CalendarView data={data} tab={tab} part="" onPart={() => {}} onShow={() => {}} />
    </MantineProvider>
  );
}

/** The planning date's column and where it stands against the strip's box. */
function todayInStrip() {
  const button = screen.getByRole('button', { name: /^Fri 11 Dec: .*today/ });
  const column = button.closest('.calendar-column')!;
  const strip = column.closest('.calendar-scroll') as HTMLElement;
  const b = column.getBoundingClientRect();
  const s = strip.getBoundingClientRect();
  return { column, strip, whole: b.left >= s.left && b.right <= s.right, atStart: b.left === s.left };
}

it("opens on a later tab's first day with the planning date whole in view, then scrolls only the strip, never the page", async () => {
  const { data } = await setup();
  const intoView = vi.fn();
  const scrollTo = vi.spyOn(window, 'scrollTo');
  Element.prototype.scrollIntoView = intoView;
  // The planning date at 900 px, the next day (the Next 7 days tab's first) at 940 px.
  const at: Record<string, number> = { 'Fri 11 Dec': 900, 'Sat 12 Dec': 940 };
  stripAt(at);
  try {
    const { rerender } = render(calendarView(data, 'next_7_days'));
    const { column, strip } = todayInStrip();
    expect(column).toHaveAttribute('data-today', 'true');
    expect(column.querySelector('.calendar-mark')).toHaveTextContent('Today');
    // The tab's first day at the start would leave the planning date out of view to the left: it comes to the start.
    expect(strip.scrollLeft).toBe(880);
    expect(todayInStrip().atStart).toBe(true);
    // A new answer for the same tab leaves the strip where it is.
    rerender(calendarView({ ...data }, 'next_7_days'));
    expect(strip.scrollLeft).toBe(880);
    // Another tab chosen with the calendar open brings that tab's first day to the strip's start.
    const later = data.days.find((d) => d.dueGroup === 'later')!;
    at[shortDate(later.date)] = 1300;
    rerender(calendarView(data, 'later'));
    expect(strip.scrollLeft).toBe(1280);
    expect(intoView).not.toHaveBeenCalled();
    expect(scrollTo).not.toHaveBeenCalled();
  } finally {
    delete (Element.prototype as { scrollIntoView?: unknown }).scrollIntoView;
  }
});

it('opens Due now on a computer at its first overdue day, with the planning date whole in view', async () => {
  const { data } = await setup();
  const overdue = data.days.find((d) => d.overdue)!;
  expect(overdue).toBeDefined();
  stripAt({ [shortDate(overdue.date)]: 700, 'Fri 11 Dec': 900 });
  render(calendarView(data, 'due_now'));
  const today = todayInStrip();
  // The overdue days stay in view, and so does Today, further along the strip.
  expect(today.strip.scrollLeft).toBe(680);
  expect(today.whole).toBe(true);
  expect(today.atStart).toBe(false);
});

it("opens Due now on a phone with the planning date at the strip's start, the overdue days a scroll to the left", async () => {
  const { data } = await setup();
  const overdue = data.days.find((d) => d.overdue)!;
  stripAt({ [shortDate(overdue.date)]: 700, 'Fri 11 Dec': 900 }, { phone: true });
  render(calendarView(data, 'due_now'));
  const today = todayInStrip();
  expect(today.strip.scrollLeft).toBe(880);
  expect(today.atStart).toBe(true);
});

it("draws each day's bars to the busiest day's height, the orders beyond the window as figures, and shipments as marks", async () => {
  const { data } = await setup();
  render(
    <MantineProvider>
      <CalendarView data={data} tab="due_now" part="" onPart={() => {}} onShow={() => {}} />
    </MantineProvider>,
  );
  const height = (button: HTMLElement) =>
    Array.from(button.querySelectorAll<HTMLElement>('[data-state]')).reduce(
      (n, s) => n + parseFloat(s.style.height),
      0,
    );
  const busiest = data.days.reduce((a, d) => (d.orders > a.orders ? d : a));
  expect(busiest.orders).toBeLessThan(data.beyond!.orders);
  expect(
    height(screen.getByRole('button', { name: new RegExp(`^${shortDate(busiest.date)}:`) })),
  ).toBeCloseTo(140);
  const beyond = screen.getByRole('button', { name: new RegExp(`^${shortDate(data.beyond!.from)} to `) });
  expect(beyond.querySelector('[data-state]')).toBeNull();
  expect(beyond).toHaveTextContent(`${data.beyond!.orders} orders`);
  const marks = Array.from(document.querySelectorAll('.calendar-arrivals .calendar-shipment'));
  expect(marks.length).toBeGreaterThan(0);
});

it("brings a picked day's card into view", async () => {
  const { data } = await setup();
  const intoView = vi.fn();
  Element.prototype.scrollIntoView = intoView;
  try {
    render(
      <MantineProvider>
        <CalendarView data={data} tab="due_now" part="" onPart={() => {}} onShow={() => {}} />
      </MantineProvider>,
    );
    expect(intoView).not.toHaveBeenCalled();
    await userEvent.setup().click(screen.getByRole('button', { name: /^Thu 17 Dec:/ }));
    const card = screen.getByRole('region', { name: 'The day you picked' });
    expect(intoView).toHaveBeenCalledWith({ block: 'nearest' });
    expect(intoView.mock.contexts.at(-1)).toBe(card);
    // Each shipment is named by what it carries; a tile too small for those words shows its figure of packs.
    const chips = Array.from(card.querySelectorAll('.calendar-shipment'));
    expect(chips.length).toBeGreaterThan(0);
    expect(
      chips.every((c) => /, [\d,]+ packs? of candy canes, /.test(c.getAttribute('aria-label') ?? '')),
    ).toBe(true);
    expect(chips.every((c) => /^[\d,]+( packs? of candy canes)?$/.test(c.textContent ?? ''))).toBe(true);
  } finally {
    delete (Element.prototype as { scrollIntoView?: unknown }).scrollIntoView;
  }
});

it("holds the board's frame in its place until the calendar's answer arrives", async () => {
  const { data } = await setup();
  const client = createQueryClient();
  render(
    <MantineProvider>
      <QueryClientProvider client={client}>
        <CalendarPanel
          planId={data.context.planId}
          tab="due_now"
          onShow={() => {}}
          loading={<div data-testid="frame" />}
        />
      </QueryClientProvider>
    </MantineProvider>,
  );
  expect(screen.getByTestId('frame')).toBeInTheDocument();
  expect(await screen.findByRole('region', { name: 'Order calendar' })).toBeInTheDocument();
  expect(screen.queryByTestId('frame')).toBeNull();
  client.clear();
});

it("opens on the first short ingredient and leaves a store's empty days blank", async () => {
  const { data, calls } = await setup();
  const client = createQueryClient();
  const user = userEvent.setup();
  render(
    <MantineProvider>
      <QueryClientProvider client={client}>
        <CalendarPanel planId={data.context.planId} tab="due_now" onShow={() => {}} />
      </QueryClientProvider>
    </MantineProvider>,
  );
  expect(await screen.findByLabelText('Ingredient')).toHaveValue(data.shortParts[0]!.partId);
  expect(calls.some((r) => new URL(r.url).searchParams.get('part') === data.shortParts[0]!.partId)).toBe(
    true,
  );
  await user.click(screen.getByText('By store'));
  const cells = Array.from(document.querySelectorAll('.calendar-stores td'));
  expect(cells.some((c) => c.textContent === '')).toBe(true);
  expect(cells.some((c) => c.textContent === '0')).toBe(false);
  client.clear();
});

it('reads the ingredient filter and reads again through the own action mechanism', async () => {
  const { data, calls } = await setup();
  const client = createQueryClient();
  render(
    <MantineProvider>
      <QueryClientProvider client={client}>
        <CalendarPanel planId={data.context.planId} tab="due_now" onShow={() => {}} />
      </QueryClientProvider>
    </MantineProvider>,
  );
  fireEvent.change(await screen.findByLabelText('Ingredient'), { target: { value: 'PART001' } });
  await screen.findByText(/orders waiting for Candy Canes/);
  expect(
    screen.getByRole('columnheader', { name: 'Orders waiting for this ingredient' }),
  ).toBeInTheDocument();
  expect(calls.some((r) => new URL(r.url).searchParams.get('part') === 'PART001')).toBe(true);
  await act(async () => {
    const pressed = pressOwnAction(client, planPress());
    answerOwnAction(client, pressed);
    await client.invalidateQueries({ queryKey: ['calendar'] });
  });
  await waitFor(() => expect(screen.getByLabelText('Ingredient')).toBeInTheDocument());
  expect(
    calls.filter(
      (r) => new URL(r.url).pathname.endsWith('/calendar') && new URL(r.url).searchParams.has('part'),
    ).length,
  ).toBeGreaterThan(1);
  client.clear();
});

it('opens the table with every order on the picked day and clears the filter', async () => {
  await setup();
  const client = createQueryClient();
  const user = userEvent.setup();
  render(
    <MantineProvider>
      <QueryClientProvider client={client}>
        <BoardPanel
          selectedOrderId="selected"
          onSelectOrder={() => {}}
          releaseSelection={new Map()}
          onToggleRelease={() => {}}
        />
      </QueryClientProvider>
    </MantineProvider>,
  );
  await user.click(await screen.findByRole('button', { name: 'Calendar' }));
  await user.click(await screen.findByRole('button', { name: /Thu 17 Dec:/ }));
  await user.click(screen.getByRole('button', { name: 'Show these 13 in the table' }));
  await waitFor(() => expect(document.querySelectorAll('tr[data-order-id]')).toHaveLength(13));
  const chip = screen.getByRole('button', { name: 'Due Thu 17 Dec: clear the filter' });
  await user.click(chip);
  expect(screen.queryByRole('button', { name: /clear the filter/ })).toBeNull();
  expect(screen.getByRole('tab', { name: /^Next 7 days\b/ })).toHaveFocus();
  client.clear();
});

it("lists a day's orders in queue order after a release", async () => {
  await setup();
  const preview = await previewRelease({ selection: 'due_now' });
  await approveRelease(preview.previewToken, newAction());
  const client = createQueryClient();
  const user = userEvent.setup();
  render(
    <MantineProvider>
      <QueryClientProvider client={client}>
        <BoardPanel
          selectedOrderId="selected"
          onSelectOrder={() => {}}
          releaseSelection={new Map()}
          onToggleRelease={() => {}}
        />
      </QueryClientProvider>
    </MantineProvider>,
  );
  await user.click(await screen.findByRole('button', { name: 'Calendar' }));
  await user.click(await screen.findByRole('button', { name: /^Fri 11 Dec:/ }));
  await user.click(screen.getByRole('button', { name: /^Show these \d+ in the table$/ }));
  await waitFor(() => expect(document.querySelectorAll('tr[data-order-id]').length).toBeGreaterThan(3));
  const positions = Array.from(document.querySelectorAll('tr[data-order-id]')).map((r) =>
    Number(r.getAttribute('data-testid')?.replace('order-row-', '')),
  );
  expect(new Set(positions).size).toBe(positions.length);
  expect(positions).toEqual([...positions].sort((x, y) => x - y));
  client.clear();
});

it('shows an empty plan without inventing orders', async () => {
  const { data } = await setup();
  const zero = { orders: 0, baskets: 0 };
  const counts = { ...zero, ready: zero, short: zero, no_lasting_stock: zero, released: zero };
  render(
    <MantineProvider>
      <CalendarView
        data={{
          ...data,
          totals: counts,
          days: data.days.map((d) => ({ ...d, ...zero, counts, blockers: [], withPart: null })),
          stores: [],
          beyond: null,
          shipments: [],
          shortParts: [],
        }}
        tab="due_now"
        part=""
        onPart={() => {}}
        onShow={() => {}}
      />
    </MantineProvider>,
  );
  expect(screen.getByText('No open orders in this plan.')).toBeInTheDocument();
  expect(
    screen.getAllByRole('button').every((b) => b.getAttribute('aria-label')?.includes(': 0 orders')),
  ).toBe(true);
});

it("ends a supplier's name with one full stop in a shipment's tooltip, also where the name ends with one", () => {
  expect(
    C.shipmentTileHint('Harvest Hollow Nut Co.', '280 packs of candy canes', 'Wed 16 Dec', 'Tue 8 Dec', null),
  ).toMatch(/^Harvest Hollow Nut Co\. 280 packs of candy canes\. /);
  expect(C.shipmentTileHint('Golden Oven Bakery', '430 packs of candy canes', null, null, null)).toMatch(
    /^Golden Oven Bakery\. 430 packs of candy canes\. /,
  );
  expect(
    C.shipmentHint('Harvest Hollow Nut Co.', [{ partName: 'Candy Canes (12 ct)', quantity: 280 }], null),
  ).toMatch(/^Harvest Hollow Nut Co\. /);
});

it('writes its figures with thousands marked and one order as one order', () => {
  expect(C.stateLine('Short', 1, 1)).toBe('Short: 1 order · 1 basket');
  expect(C.storeHint(1, 'Ready')).toBe('1 order. Ready');
  expect(C.packs(2448)).toBe('2,448 packs');
  expect(C.waitFirst(1, 'Candy Canes (12 ct)')).toBe('1 order waits first for Candy Canes (12 ct)');
  expect(
    C.partLine({ orders: 1, partName: 'Candy Canes (12 ct)', baskets: 1, shipments: 1, packs: 1180 }),
  ).toBe(
    '1 order waiting for Candy Canes (12 ct) · 1 basket · 1 undelivered shipment · 1,180 packs of candy canes',
  );
});

const STATE_IN_NAME = /, (ready|short|stock expires too soon|released)$/;
const basketsIn = (name: string) => Number(/, (\d+) baskets?, /.exec(name)![1]);

it("draws the picked day's orders as tiles sized by baskets, grouped by state, the same orders the table then shows", async () => {
  const { data } = await setup();
  const client = createQueryClient();
  const user = userEvent.setup();
  const onShowOrder = vi.fn();
  render(
    <MantineProvider>
      <QueryClientProvider client={client}>
        <BoardPanel
          selectedOrderId="selected"
          onSelectOrder={() => {}}
          onShowOrder={onShowOrder}
          releaseSelection={new Map()}
          onToggleRelease={() => {}}
        />
      </QueryClientProvider>
    </MantineProvider>,
  );
  const day = data.days.find((d) => d.date === '2026-12-14')!;
  await user.click(await screen.findByRole('button', { name: 'Calendar' }));
  await user.click(await screen.findByRole('button', { name: /^Mon 14 Dec:/ }));
  const card = screen.getByRole('region', { name: 'The day you picked' });
  const map = await within(card).findByRole('group', { name: 'Orders due Mon 14 Dec, by state' });
  const tiles = within(map).getAllByRole('button');
  expect(tiles).toHaveLength(day.orders);
  // Every tile names its store, its baskets and its state; together they hold the day's baskets.
  for (const t of tiles) expect(t.getAttribute('aria-label')).toMatch(STATE_IN_NAME);
  expect(tiles.reduce((n, t) => n + basketsIn(t.getAttribute('aria-label')!), 0)).toBe(day.baskets);
  // Grouped by state, in the board's order, each group with its figures; inside a group the larger come first.
  const groups = states.filter((s) => day.counts[s].orders > 0);
  expect(
    within(map)
      .getAllByRole('group')
      .map((g) => g.getAttribute('aria-label')),
  ).toEqual(groups.map((s) => C.stateLine(W.STATE_WORDS[s], day.counts[s].orders, day.counts[s].baskets)));
  for (const s of groups) {
    const group = within(map).getByRole('group', { name: new RegExp(`^${W.STATE_WORDS[s]}:`) });
    const inGroup = within(group).getAllByRole('button');
    expect(inGroup).toHaveLength(day.counts[s].orders);
    const sizes = inGroup.map((t) => basketsIn(t.getAttribute('aria-label')!));
    expect(sizes).toEqual([...sizes].sort((a, b) => b - a));
    for (const t of inGroup) expect(t).toHaveAttribute('data-state', s);
  }
  expect(within(card).getByText('Tile size: baskets.')).toBeInTheDocument();
  // The map's full alternative is the table: a screen reader is told so with the map.
  expect(map).toHaveAccessibleDescription(
    'Each tile is one order, sized by its baskets. "Show these 13 in the table" lists the same orders with all their details.',
  );
  // The tooltip opens on focus as well as on hover, and says the queue position.
  const first = tiles[0];
  const orderId = first.closest('[data-order-id]')!.getAttribute('data-order-id')!;
  act(() => first.focus());
  const tip = await screen.findByRole('tooltip');
  expect(tip.textContent).toMatch(
    /^.+, queue \d+\. \d+ baskets?\. (Ready|Short|Stock expires too soon|Released)\.$/,
  );
  await user.click(first);
  expect(onShowOrder).toHaveBeenCalledWith(orderId);
  expect(await axeViolations(card)).toEqual([]);
  const shown = tiles.map((t) => t.closest('[data-order-id]')!.getAttribute('data-order-id'));
  await user.click(within(card).getByRole('button', { name: 'Show these 13 in the table' }));
  await waitFor(() => expect(document.querySelectorAll('tr[data-order-id]')).toHaveLength(13));
  expect(
    Array.from(document.querySelectorAll('tr[data-order-id]'))
      .map((r) => r.getAttribute('data-order-id'))
      .sort(),
  ).toEqual([...shown].sort());
  client.clear();
});

it('tells two orders of one store on one day apart by their queue position', async () => {
  const { data } = await setup();
  const client = createQueryClient();
  const user = userEvent.setup();
  render(
    <MantineProvider>
      <QueryClientProvider client={client}>
        <CalendarPanel planId={data.context.planId} tab="due_now" onShow={() => {}} />
      </QueryClientProvider>
    </MantineProvider>,
  );
  // The busiest day and Mon 14 Dec, each with stores of several orders: wherever a store has two orders, both names carry
  // the queue position, and no two names match.
  for (const day of data.days.filter((d) => d.date === '2026-12-10' || d.date === '2026-12-14')) {
    await user.click(await screen.findByRole('button', { name: new RegExp(`^${shortDate(day.date)}:`) }));
    const map = await screen.findByRole('group', { name: `Orders due ${shortDate(day.date)}, by state` });
    const names = within(map)
      .getAllByRole('button')
      .map((t) => t.getAttribute('aria-label')!);
    expect(new Set(names).size).toBe(names.length);
    const stores = names.map((n) => n.split(', ')[0]);
    names.forEach((n, i) =>
      expect(/, queue \d+, /.test(n)).toBe(stores.filter((s) => s === stores[i]).length > 1),
    );
  }
  client.clear();
});

it("puts the state's icon before every group's heading, and in a tile too narrow for words", async () => {
  const { data } = await setup();
  const client = createQueryClient();
  const user = userEvent.setup();
  render(
    <MantineProvider>
      <QueryClientProvider client={client}>
        <CalendarPanel planId={data.context.planId} tab="due_now" onShow={() => {}} />
      </QueryClientProvider>
    </MantineProvider>,
  );
  // Wed 30 Dec has one short order of one basket beside 22 baskets of others: a column too narrow for the state's name.
  const day = data.days.find((d) => d.date === '2026-12-30')!;
  expect(day.counts.short).toEqual({ orders: 1, baskets: 1 });
  expect(day.baskets).toBeGreaterThan(20);
  await user.click(await screen.findByRole('button', { name: /^Wed 30 Dec:/ }));
  const map = await screen.findByRole('group', { name: 'Orders due Wed 30 Dec, by state' });
  const icons = {
    ready: 'circle-check',
    short: 'alert-triangle',
    no_lasting_stock: 'hourglass-low',
    released: 'package',
  };
  const groups = states.filter((s) => day.counts[s].orders > 0);
  for (const s of groups) {
    const group = within(map).getByRole('group', { name: new RegExp(`^${W.STATE_WORDS[s]}:`) });
    const heading = group.querySelector('[data-treemap-heading]')!;
    expect(heading.querySelector('svg')).toHaveClass(`tabler-icon-${icons[s]}`);
    expect(heading.textContent).not.toBe('');
  }
  // The narrow group says "1" after its icon, and its one tile, with no room for words, shows the icon alone.
  const short = within(map).getByRole('group', { name: /^Short:/ });
  expect(short.querySelector('[data-treemap-heading]')!.textContent).toBe('1');
  const tile = within(short).getByRole('button');
  expect(tile).toHaveAttribute('data-fit', 'none');
  expect(tile.querySelector('svg')).toHaveClass('tabler-icon-alert-triangle');
  // A tile with words shows no icon; its group's heading says the state.
  for (const t of within(map).getAllByRole('button'))
    if (t.getAttribute('data-fit') !== 'none') expect(t.querySelector('svg')).toBeNull();
  // The wide group's heading gives its full line.
  const wide = groups.find((s) => s !== 'short')!;
  expect(
    within(map)
      .getByRole('group', { name: new RegExp(`^${W.STATE_WORDS[wide]}:`) })
      .querySelector('[data-treemap-heading]')!.textContent,
  ).toBe(C.stateLine(W.STATE_WORDS[wide], day.counts[wide].orders, day.counts[wide].baskets));
  expect(await axeViolations(map)).toEqual([]);
  client.clear();
});

it("draws one ingredient's shipments as tiles sized by packs, each named with its supplier, promised date and lateness", async () => {
  const { data } = await setup();
  render(
    <MantineProvider>
      <CalendarView data={data} tab="due_now" part="" onPart={() => {}} onShow={() => {}} />
    </MantineProvider>,
  );
  await userEvent.setup().click(screen.getByRole('button', { name: /^Mon 14 Dec:/ }));
  const card = screen.getByRole('region', { name: 'The day you picked' });
  const map = within(card).getByRole('group', { name: C.SHIPMENTS_BY_DAY });
  expect(within(card).getByTestId('day-shipments-map')).toBe(map);
  const tiles = within(map).getAllByRole('img');
  expect(tiles.length).toBeGreaterThan(1);
  for (const t of tiles) {
    const name = t.getAttribute('aria-label')!;
    expect(name).toMatch(
      /^.+, [\d,]+ packs? of candy canes, (promised \w{3} \d+ \w{3}|no promised date)(, past its (promised|expected) date)?$/,
    );
    // A tile shows its words, or where they do not fit its figure of packs: on this day none is left without either.
    const packs = /, ([\d,]+) packs? of candy canes, /.exec(name)![1];
    expect(t.getAttribute('data-fit')).not.toBe('none');
    if (t.getAttribute('data-fit') === 'figure') expect(t.textContent).toBe(packs);
    else expect(t.textContent).toMatch(/^[\d,]+ packs? of candy canes$/);
    // The dashed border is never the only sign: a tile drawn so says it in its name.
    expect(name.includes(', past its ')).toBe(t.getAttribute('data-late') === 'true');
  }
  expect(tiles.some((t) => t.getAttribute('data-late') === 'true')).toBe(true);
  expect(within(card).getByText('Tile size: packs.')).toBeInTheDocument();
  expect(await axeViolations(card)).toEqual([]);
});

it("shows a shipment tile's words where they fit, else its figure of packs, else nothing", () => {
  expect(shipmentFit({ width: 160, height: 20 }, '440')).toBe('both');
  expect(shipmentFit({ width: 56, height: 86 }, '160')).toBe('both');
  expect(shipmentFit({ width: 52, height: 86 }, '151')).toBe('figure');
  expect(shipmentFit({ width: 36, height: 41 }, '117')).toBe('figure');
  expect(shipmentFit({ width: 36, height: 41 }, '1,250')).toBe('none');
  expect(shipmentFit({ width: 26, height: 86 }, '117')).toBe('none');
  expect(shipmentFit({ width: 100, height: 18 }, '117')).toBe('none');
});

it("keeps the shipments of several ingredients as equal cards, under each ingredient's name", async () => {
  const { data } = await setup();
  // A day whose orders wait for two ingredients that one shipment carries both of.
  const both = data.shipments.find((s) => s.day && new Set(s.lines.map((l) => l.partId)).size > 1)!;
  const [a, b] = both.lines;
  const date = data.days.find((d) => d.date >= both.day! && d.orders > 0)!.date;
  const days = data.days.map((d) =>
    d.date === date
      ? {
          ...d,
          blockers: [
            { partId: a.partId, partName: a.partName, orders: 1, baskets: 1 },
            { partId: b.partId, partName: b.partName, orders: 1, baskets: 1 },
          ],
        }
      : d,
  );
  render(
    <MantineProvider>
      <CalendarView data={{ ...data, days }} tab="due_now" part="" onPart={() => {}} onShow={() => {}} />
    </MantineProvider>,
  );
  await userEvent.setup().click(screen.getByRole('button', { name: new RegExp(`^${shortDate(date)}:`) }));
  const card = screen.getByRole('region', { name: 'The day you picked' });
  expect(within(card).queryByTestId('day-shipments-map')).toBeNull();
  const shipments = within(card).getByRole('group', { name: C.SHIPMENTS_BY_DAY });
  for (const line of [a, b]) {
    const group = within(shipments).getByRole('group', { name: line.partName });
    // Each card gives what its shipment carries of that ingredient only, in the calendar's order.
    const expected = data.shipments
      .filter((s) => s.day && s.day <= date && s.lines.some((l) => l.partId === line.partId))
      .map((s) => C.lines(s.lines.filter((l) => l.partId === line.partId)));
    expect(
      within(group)
        .getAllByRole('img')
        .map((c) => c.textContent),
    ).toEqual(expected);
    expect(expected).toContain(C.lines([line]));
  }
  expect(within(card).queryByText('Tile size: packs.')).toBeNull();
  expect(await axeViolations(card)).toEqual([]);
});

it("gives the focus back to the tile when the order's explanation it opened closes", async () => {
  const user = userEvent.setup();
  renderPage();
  await user.click(await screen.findByRole('button', { name: 'Calendar' }));
  await user.click(await screen.findByRole('button', { name: /^Mon 14 Dec:/ }));
  const map = await screen.findByRole('group', { name: 'Orders due Mon 14 Dec, by state' });
  const tile = within(map).getAllByRole('button').at(-1)!;
  const [store] = tile.getAttribute('aria-label')!.split(', ');
  await user.click(tile);
  // The order's explanation, in the large window over the faded page: a modal dialog.
  const dialog = await screen.findByRole('dialog', { name: new RegExp(`^${store} · queue \\d+ · `) });
  expect(dialog).toHaveAttribute('aria-modal', 'true');
  expect(screen.getByTestId('evidence-scrim')).toBeInTheDocument();
  await user.click(within(dialog).getByRole('button', { name: 'Close' }));
  expect(screen.queryByRole('dialog')).toBeNull();
  expect(tile).toHaveFocus();
});

it("writes each day's date on one line under its bar and its count on top of the bar, and those waiting for the ingredient in a ring", async () => {
  const { data } = await setup();
  const part = data.shortParts[0];
  const withPart = await getCalendar(data.context.planId, part.partId);
  const view = (d: typeof data, p: string) => (
    <MantineProvider>
      <CalendarView data={d} tab="due_now" part={p} onPart={() => {}} onShow={() => {}} />
    </MantineProvider>
  );
  const { rerender } = render(view(data, ''));
  const dayButton = (date: string) =>
    screen.getByRole('button', { name: new RegExp(`^${shortDate(date)}:`) });
  for (const d of data.days) {
    const day = dayButton(d.date);
    expect(day.querySelector('.calendar-date')).toHaveTextContent(new RegExp(`^${dayMonth(d.date)}$`));
    // The count is the last of the bar's pieces, so it stands on top of the bar.
    expect(day.querySelector('.calendar-bars > .calendar-count:last-child')).toHaveTextContent(
      new RegExp(`^${d.orders}$`),
    );
    // Nothing else is written in the column: the count and the date, never the date's two words on two lines.
    expect(day.textContent).toBe(`${d.orders}${dayMonth(d.date)}`);
    expect(day.querySelectorAll('.calendar-date')).toHaveLength(1);
    expect(day.querySelector('[data-testid="calendar-waiting"]')).toBeNull();
  }
  // With an ingredient chosen, the orders waiting for it are a ringed figure under the date, and nothing where none do.
  rerender(view(withPart, part.partId));
  const waits = withPart.days.map((d) => d.withPart?.orders ?? 0);
  expect(waits.some((n) => n > 0)).toBe(true);
  expect(waits.some((n) => n === 0)).toBe(true);
  for (const d of withPart.days) {
    const ring = dayButton(d.date).querySelector('[data-testid="calendar-waiting"]')!;
    const n = d.withPart?.orders ?? 0;
    expect(ring.textContent).toBe(n ? String(n) : '');
    expect(dayButton(d.date).textContent).not.toMatch(/waiting/);
  }
  expect(screen.getByText(C.COLUMN_KEY)).toBeInTheDocument();
});

it('draws each mark of the lane above the days in its key, beside its words', async () => {
  const { data } = await setup();
  render(
    <MantineProvider>
      <CalendarView data={data} tab="due_now" part="" onPart={() => {}} onShow={() => {}} />
    </MantineProvider>,
  );
  const key = screen.getByTestId('calendar-mark-key');
  expect(key).toHaveTextContent(
    `${C.MARKS_ABOVE}${C.MARK_SHIPMENT}${C.MARK_SHORT}${C.MARK_LATE}${C.MARK_TAB}`,
  );
  const [plain, short, late] = Array.from(key.querySelectorAll<HTMLElement>('.calendar-shipment'));
  // Drawn as the lane draws its marks: a plain border, the short state's colours, and a dashed border.
  expect(plain.getAttribute('style')).toBeNull();
  expect(plain).not.toHaveAttribute('data-late');
  expect(short.style.borderColor).toBe('var(--kit-state-short-bd)');
  expect(late).toHaveAttribute('data-late', 'true');
  // The lane holds marks of each kind the key names.
  const marks = Array.from(document.querySelectorAll<HTMLElement>('.calendar-arrivals .calendar-shipment'));
  expect(marks.some((m) => m.style.borderColor === 'var(--kit-state-short-bd)')).toBe(true);
  expect(marks.some((m) => m.getAttribute('data-late') === 'true')).toBe(true);
});

it('says "Tap a day" in the place of the keys on a screen with no keyboard to name', async () => {
  const { data } = await setup();
  const view = (
    <MantineProvider>
      <CalendarView data={data} tab="due_now" part="" onPart={() => {}} onShow={() => {}} />
    </MantineProvider>
  );
  const { unmount } = render(view);
  expect(screen.getByText(C.KEYS)).toBeInTheDocument();
  expect(screen.queryByText(C.TAP_A_DAY)).toBeNull();
  unmount();
  const real = window.matchMedia;
  vi.spyOn(window, 'matchMedia').mockImplementation((query: string) => ({
    ...real(query),
    matches: query === '(hover: none) and (pointer: coarse)',
    media: query,
  }));
  render(view);
  expect(await screen.findByText(C.TAP_A_DAY)).toBeInTheDocument();
  expect(screen.queryByText(C.KEYS)).toBeNull();
});

it("lists by name under the map each order whose tile cuts its store's name short or shows no name", async () => {
  const { data } = await setup();
  const client = createQueryClient();
  const user = userEvent.setup();
  const onShowOrder = vi.fn();
  // One store's name is cut short in its tiles on Mon 14 Dec: the page measures each tile's name once it is drawn.
  const rows = await readDayOrders(data.context.planId, data.planningDate, {
    from: '2026-12-14',
    to: '2026-12-14',
  });
  const store = rows[0].customerName;
  Object.defineProperty(HTMLElement.prototype, 'scrollWidth', {
    configurable: true,
    get(this: HTMLElement) {
      return this.classList.contains('calendar-tile-name') && this.textContent === store ? 400 : 0;
    },
  });
  try {
    render(
      <MantineProvider>
        <QueryClientProvider client={client}>
          <CalendarPanel
            planId={data.context.planId}
            tab="due_now"
            onShow={() => {}}
            onShowOrder={onShowOrder}
          />
        </QueryClientProvider>
      </MantineProvider>,
    );
    await user.click(await screen.findByRole('button', { name: /^Mon 14 Dec:/ }));
    const card = screen.getByRole('region', { name: 'The day you picked' });
    const map = await within(card).findByRole('group', { name: 'Orders due Mon 14 Dec, by state' });
    const named = await within(card).findByRole('group', { name: C.NAMED_BELOW });
    const tiles = within(map)
      .getAllByRole('button')
      .filter((t) => t.getAttribute('aria-label')!.startsWith(`${store},`));
    const listed = within(named).getAllByRole('button');
    expect(tiles.length).toBeGreaterThan(0);
    // No tile shows a name cut short: such a tile is marked, and shows its state's icon in place of the name; every
    // other tile keeps its name.
    for (const t of within(map).getAllByRole('button')) {
      const cut = tiles.includes(t);
      expect(t.hasAttribute('data-cut'), t.getAttribute('aria-label')!).toBe(cut);
      if (cut) expect(t.querySelector('svg')).not.toBeNull();
    }
    // Each such order once, with its full name, in the map's order; and nothing else.
    expect(listed.map((b) => b.getAttribute('aria-label'))).toEqual(
      tiles.map((t) => t.getAttribute('aria-label')),
    );
    for (const b of listed)
      expect(b.textContent).toMatch(new RegExp(`^${store}(, queue \\d+)?, \\d+ baskets?$`));
    await user.click(listed[0]);
    expect(onShowOrder).toHaveBeenCalledWith(
      tiles[0].closest('[data-order-id]')!.getAttribute('data-order-id'),
    );
    // A drawn tile keeps the order's mark: its explanation gives the focus back to the tile.
    expect(listed[0].closest('[data-order-id]')).toBeNull();
    expect(await axeViolations(card)).toEqual([]);
  } finally {
    delete (HTMLElement.prototype as { scrollWidth?: number }).scrollWidth;
  }
  // Wed 30 Dec: the short order's tile is too narrow for any words and shows its state's icon; it is listed by name.
  await user.click(screen.getByRole('button', { name: /^Wed 30 Dec:/ }));
  const map = await screen.findByRole('group', { name: 'Orders due Wed 30 Dec, by state' });
  const tile = within(within(map).getByRole('group', { name: /^Short:/ })).getByRole('button');
  expect(tile).toHaveAttribute('data-fit', 'none');
  const named = screen.getByRole('group', { name: C.NAMED_BELOW });
  expect(
    within(named)
      .getAllByRole('button')
      .map((b) => b.getAttribute('aria-label')),
  ).toEqual([tile.getAttribute('aria-label')]);
  client.clear();
});

it('draws no tile too small for its button, and lists that order under the map, where it opens the explanation', async () => {
  const { data } = await setup();
  const client = createQueryClient();
  const user = userEvent.setup();
  const onShowOrder = vi.fn();
  // A map 100 px wide: on Wed 30 Dec the short order of one basket beside 22 others has under 5 px, too little for a button.
  Object.defineProperty(HTMLElement.prototype, 'clientWidth', { configurable: true, get: () => 100 });
  try {
    render(
      <MantineProvider>
        <QueryClientProvider client={client}>
          <CalendarPanel
            planId={data.context.planId}
            tab="due_now"
            onShow={() => {}}
            onShowOrder={onShowOrder}
          />
        </QueryClientProvider>
      </MantineProvider>,
    );
    await user.click(await screen.findByRole('button', { name: /^Wed 30 Dec:/ }));
    const card = screen.getByRole('region', { name: 'The day you picked' });
    const map = await within(card).findByRole('group', { name: 'Orders due Wed 30 Dec, by state' });
    const day = data.days.find((d) => d.date === '2026-12-30')!;
    await waitFor(() => expect(within(map).queryAllByRole('button')).toHaveLength(day.orders - 1));
    // Every tile and heading stays inside the map.
    for (const el of Array.from(
      map.querySelectorAll<HTMLElement>('[data-treemap-tile], [data-treemap-heading]'),
    ))
      expect(parseFloat(el.style.left) + parseFloat(el.style.width)).toBeLessThanOrEqual(100);
    const named = within(card).getByRole('group', { name: C.NAMED_BELOW });
    const short = within(named)
      .getAllByRole('button')
      .find((b) => b.getAttribute('data-state') === 'short')!;
    expect(short.getAttribute('aria-label')).toMatch(/, 1 basket, short$/);
    // Not in the map: the order's mark is on this button, so its explanation gives the focus back here.
    const orderId = short.closest('[data-order-id]')!.getAttribute('data-order-id');
    await user.click(short);
    expect(onShowOrder).toHaveBeenCalledWith(orderId);
    expect(short).toHaveAttribute('data-testid', expect.stringMatching(/^why-not-named-\d+$/));
    expect(await axeViolations(card)).toEqual([]);
  } finally {
    delete (HTMLElement.prototype as { clientWidth?: number }).clientWidth;
  }
  client.clear();
});

/** The board with its Calendar switch, on the development mock; the calendar's heading drawn below or inside the window. */
async function boardWithCalendarAt(top: number) {
  await setup();
  const client = createQueryClient();
  const user = userEvent.setup();
  const scrolled = vi.fn();
  HTMLElement.prototype.scrollIntoView = scrolled;
  const real = HTMLElement.prototype.getBoundingClientRect;
  vi.spyOn(HTMLElement.prototype, 'getBoundingClientRect').mockImplementation(function (this: HTMLElement) {
    if (!this.classList.contains('calendar-heading')) return real.call(this);
    return {
      top,
      bottom: top + 24,
      height: 24,
      left: 16,
      right: 300,
      width: 284,
      x: 16,
      y: top,
      toJSON: () => ({}),
    } as DOMRect;
  });
  render(
    <MantineProvider>
      <QueryClientProvider client={client}>
        <BoardPanel
          selectedOrderId="selected"
          onSelectOrder={() => {}}
          releaseSelection={new Map()}
          onToggleRelease={() => {}}
        />
      </QueryClientProvider>
    </MantineProvider>,
  );
  return { client, user, scrolled };
}

it("brings the calendar's heading into view with the focus when the switch turns it on out of sight, as on a phone", async () => {
  // The calendar drawn 1,600 px down a window 844 px high, as below the board's boxes and tabs on a phone.
  const { client, user, scrolled } = await boardWithCalendarAt(1600);
  await user.click(await screen.findByRole('button', { name: 'Calendar' }));
  const heading = await screen.findByRole('heading', { name: C.CALENDAR_LABEL });
  await waitFor(() => expect(heading).toHaveFocus());
  expect(scrolled).toHaveBeenCalledTimes(1);
  expect(scrolled.mock.contexts[0]).toBe(heading);
  expect(screen.getByRole('region', { name: C.CALENDAR_LABEL })).toContainElement(heading);
  // Another tab chosen with the calendar open draws it again for that tab: nothing moves and the focus stays.
  await user.click(screen.getByRole('tab', { name: /^Next 7 days\b/ }));
  expect(scrolled).toHaveBeenCalledTimes(1);
  expect(screen.getByRole('tab', { name: /^Next 7 days\b/ })).toHaveFocus();
  client.clear();
  delete (HTMLElement.prototype as { scrollIntoView?: unknown }).scrollIntoView;
});

it('leaves the focus on the switch and scrolls nothing when the calendar opens inside the window', async () => {
  const { client, user, scrolled } = await boardWithCalendarAt(300);
  const calendar = await screen.findByRole('button', { name: 'Calendar' });
  await user.click(calendar);
  await screen.findByRole('heading', { name: C.CALENDAR_LABEL });
  expect(scrolled).not.toHaveBeenCalled();
  expect(calendar).toHaveFocus();
  client.clear();
  delete (HTMLElement.prototype as { scrollIntoView?: unknown }).scrollIntoView;
});

it("on a phone's width, brings the calendar's heading into view with the focus even while it is drawn inside the window", async () => {
  // The parts of the page still being read above the calendar can push it down after it is drawn: on a phone's width
  // the press is answered whatever the heading's place at that moment.
  const media = window.matchMedia;
  vi.spyOn(window, 'matchMedia').mockImplementation((query: string) =>
    query === '(max-width: 36em)'
      ? ({ ...media(query), matches: true, media: query } as MediaQueryList)
      : media(query),
  );
  const { client, user, scrolled } = await boardWithCalendarAt(300);
  await user.click(await screen.findByRole('button', { name: 'Calendar' }));
  const heading = await screen.findByRole('heading', { name: C.CALENDAR_LABEL });
  await waitFor(() => expect(heading).toHaveFocus());
  expect(scrolled).toHaveBeenCalledTimes(1);
  client.clear();
  delete (HTMLElement.prototype as { scrollIntoView?: unknown }).scrollIntoView;
});

it("marks the board's tab's days along the top and names their range, while the whole window stays drawn", async () => {
  const { data } = await setup();
  const { rerender } = render(calendarView(data, 'next_7_days'));
  const marked = [...document.querySelectorAll('.calendar-column[data-in-tab="true"]')];
  // The seven days after the planning date, of all the window's columns.
  expect(marked).toHaveLength(7);
  expect(document.querySelectorAll('.calendar-column').length).toBeGreaterThan(7);
  expect(screen.getByTestId('calendar-tab-days')).toHaveTextContent(
    /^Next 7 days: Sat 12 Dec to Fri 18 Dec, marked along the top\.$/,
  );
  // The key names the line beside the other marks above the days, drawn as the columns draw it.
  const keyed = within(screen.getByTestId('calendar-mark-key')).getByTestId('calendar-key-tab');
  expect(keyed).toHaveTextContent(C.MARK_TAB);
  expect(keyed.querySelector('.calendar-key-tab')).not.toBeNull();
  rerender(calendarView(data, 'due_now'));
  const today = screen.getByRole('button', { name: /^Fri 11 Dec: .*today/ }).closest('.calendar-column')!;
  expect(today).toHaveAttribute('data-in-tab', 'true');
  expect(screen.getByTestId('calendar-tab-days')).toHaveTextContent(
    /^Due now: .+ to Fri 11 Dec, marked along the top\.$/,
  );
});
