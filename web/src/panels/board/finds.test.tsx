import { screen, waitFor, within } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { afterEach, describe, expect, it, vi } from 'vitest';
import * as W from '@/api/words';
import { reference } from '@/devmock/reference';
import { gate } from '@/devmock/testing';
import { renderPage } from '@/test/app';
import { endRowAsked } from '@/routes';
import * as B from './words';

afterEach(() => {
  vi.unstubAllGlobals();
  window.location.hash = '';
  localStorage.clear();
  endRowAsked();
});

const region = () => screen.getByRole('region', { name: 'Orders' });
/** The rows of orders drawn, found without role queries, which are slow over hundreds of rows. */
const orderRows = () => [...region().querySelectorAll<HTMLElement>('tr[data-order-id]')];
const ready = async () => {
  await screen.findByTestId('board-summary', {}, { timeout: 20_000 });
  return region();
};

describe('the due boxes are the tabs they look like', () => {
  it("shows a box's group when it is pressed, and says which box is pressed", async () => {
    renderPage();
    const orders = await ready();
    // The boxes are drawn again once the group's orders are read, so each is found anew.
    const box = (id: string) => within(orders).getByTestId(`due-card-${id}`);
    expect(box('due_now')).toHaveAttribute('aria-pressed', 'true');
    expect(box('later')).toHaveAttribute('aria-pressed', 'false');
    await userEvent.setup().click(box('later'));
    await waitFor(() =>
      expect(
        within(orders).getByRole('tab', { name: new RegExp(`^${W.TAB_WORDS.later}\\b`) }),
      ).toHaveAttribute('aria-selected', 'true'),
    );
    await waitFor(() => expect(box('later')).toHaveAttribute('aria-pressed', 'true'), { timeout: 20_000 });
    expect(box('due_now')).toHaveAttribute('aria-pressed', 'false');
    // Released has no box: with its tab shown, none is pressed.
    await userEvent
      .setup()
      .click(within(orders).getByRole('tab', { name: new RegExp(`^${W.TAB_WORDS.released}\\b`) }));
    await waitFor(
      () => {
        for (const id of ['due_now', 'next_7_days', 'later'])
          expect(box(id)).toHaveAttribute('aria-pressed', 'false');
      },
      { timeout: 20_000 },
    );
  });
});

describe("the board's second line and its plan", () => {
  it('labels the count of every open order "All dates:" and gives the plan at the end of the heading\'s line', async () => {
    renderPage();
    const orders = await ready();
    const line = within(orders).getByTestId('board-all-dates');
    expect(line.textContent?.startsWith(`${B.ALL_DATES} `)).toBe(true);
    expect(line).toHaveTextContent(
      /^All dates: 504 open orders: 173 ready, 139 short, 192 whose stock expires too soon, 0 released\.$/,
    );
    expect(within(line).queryByTestId('board-plan')).toBeNull();
    const plan = within(orders).getByTestId('board-plan');
    expect(plan.closest('.board-head')).toContainElement(within(orders).getByTestId('board-heading'));
  });
});

describe('a tab not read whole', () => {
  it('says how many of its orders are shown and reads the rest in one press', async () => {
    renderPage();
    const orders = await ready();
    const user = userEvent.setup();
    await user.click(within(orders).getByTestId('due-card-later'));
    const later = reference().fridayStates.later;
    const total =
      later.ready.orders + later.short.orders + later.no_lasting_stock.orders + later.released.orders;
    const shownOf = await within(orders).findByTestId('board-shown-of', {}, { timeout: 20_000 });
    expect(shownOf).toHaveTextContent(B.shownOf(100, total));
    await user.click(within(shownOf).getByRole('button', { name: B.showRest(total - 100) }));
    await waitFor(() => expect(within(orders).queryByTestId('board-shown-of')).toBeNull(), {
      timeout: 20_000,
    });
    expect(within(orders).queryByRole('button', { name: /^Show the other/ })).toBeNull();
  }, 40_000);
});

describe('the search and the filter above the table', () => {
  it("finds a store's orders by a few letters of its name, whatever the case, and says how many of the tab it found", async () => {
    renderPage();
    const orders = await ready();
    const user = userEvent.setup();
    // Its visible hint says what it searches, as its name does.
    expect(within(orders).getByRole('searchbox', { name: B.SEARCH_LABEL })).toHaveAttribute(
      'placeholder',
      "Store's name",
    );
    await user.type(within(orders).getByRole('searchbox', { name: B.SEARCH_LABEL }), 'lakeVIEW');
    const line = await within(orders).findByTestId('board-find-line');
    const expected = reference().orders.filter(
      (o) => o.position <= 97 && /lakeview/i.test(o.customerName),
    ).length;
    await waitFor(() => expect(line).toHaveTextContent(B.matching(expected, 97)));
    expect(orderRows()).toHaveLength(expected);
    for (const row of orderRows()) expect(row).toHaveTextContent('Lakeview Supermarket');
    // Clear takes the search and the filter away, and the folded board is back.
    await user.click(within(orders).getByRole('button', { name: B.CLEAR_SEARCH }));
    await waitFor(() => expect(within(orders).queryByTestId('board-find-line')).toBeNull());
    expect(within(orders).getByRole('searchbox', { name: B.SEARCH_LABEL })).toHaveValue('');
  }, 40_000);

  it('keeps the orders of one state, reading every page of the tab first, and says when nothing matches', async () => {
    renderPage();
    const orders = await ready();
    const user = userEvent.setup();
    await user.click(within(orders).getByTestId('due-card-later'));
    await within(orders).findByTestId('board-shown-of', {}, { timeout: 20_000 });
    await user.selectOptions(
      within(orders).getByRole('combobox', { name: B.STATE_FILTER_LABEL }),
      'no_lasting_stock',
    );
    const later = reference().fridayStates.later;
    const total =
      later.ready.orders + later.short.orders + later.no_lasting_stock.orders + later.released.orders;
    const lasting = later.no_lasting_stock.orders;
    const line = await within(orders).findByTestId('board-find-line');
    await waitFor(() => expect(line).toHaveTextContent(B.matching(lasting, total)), { timeout: 20_000 });
    expect(orderRows()).toHaveLength(lasting);
    for (const row of orderRows()) expect(row).toHaveAttribute('data-state', 'no_lasting_stock');
    await user.type(within(orders).getByRole('searchbox', { name: B.SEARCH_LABEL }), 'no such store');
    await waitFor(() => expect(line).toHaveTextContent(B.matching(0, total)));
    expect(orderRows()).toHaveLength(0);
  }, 40_000);

  it('counts against the day picked on the calendar, and names it, while that day is shown', async () => {
    renderPage();
    const orders = await ready();
    const user = userEvent.setup();
    const ref = reference();
    const today = ref.orders.filter((o) => o.committed === ref.planningDate);
    const ofToday = today.filter((o) => /main street/i.test(o.customerName)).length;
    const ofTab = ref.orders.filter((o) => o.position <= 97 && /main street/i.test(o.customerName)).length;
    // The case only says something when the tab holds more of the store's orders than the day does.
    expect(ofToday).toBeGreaterThan(0);
    expect(ofTab).toBeGreaterThan(ofToday);
    await user.click(within(orders).getByRole('button', { name: 'Calendar' }));
    await user.click(
      await within(orders).findByRole('button', { name: /^Fri 11 Dec:/ }, { timeout: 20_000 }),
    );
    await user.click(within(orders).getByRole('button', { name: /^Show these \d+ in the table$/ }));
    await waitFor(() => expect(orderRows()).toHaveLength(today.length), { timeout: 20_000 });
    const search = within(orders).getByRole('searchbox', { name: B.SEARCH_LABEL });
    await user.type(search, 'Main Street');
    const line = await within(orders).findByTestId('board-find-line');
    await waitFor(() => expect(line).toHaveTextContent(B.matchingDay(ofToday, today.length, 'Fri 11 Dec')));
    expect(line).toHaveTextContent(`${ofToday} of the ${today.length} orders due Fri 11 Dec match.`);
    expect(orderRows()).toHaveLength(ofToday);
    // Clearing the box takes the line away, so it is found again once the next search is typed.
    await user.clear(search);
    await user.type(search, 'no such store');
    await waitFor(() =>
      expect(within(orders).getByTestId('board-find-line')).toHaveTextContent(
        `No order of the ${today.length} due Fri 11 Dec matches.`,
      ),
    );
    // With the day cleared, the same search counts against the whole tab again.
    await user.clear(search);
    await user.click(within(orders).getByRole('button', { name: /clear the filter/ }));
    await user.type(within(orders).getByRole('searchbox', { name: B.SEARCH_LABEL }), 'Main Street');
    await waitFor(() =>
      expect(within(orders).getByTestId('board-find-line')).toHaveTextContent(B.matching(ofTab, 97)),
    );
  }, 60_000);
});

describe('an address that names an order the plan does not hold', () => {
  it('says so on the board', async () => {
    renderPage('#/orders/no-such-order');
    const orders = await ready();
    expect(await within(orders).findByTestId('board-not-in-plan', {}, { timeout: 20_000 })).toHaveTextContent(
      B.NOT_IN_PLAN,
    );
  });

  it('says nothing of the kind for an order the plan holds', async () => {
    renderPage();
    const orders = await ready();
    // The first visit marks the start order on the board.
    await waitFor(() => expect(localStorage.getItem('contrast.board.selectedOrder')).not.toBeNull());
    expect(within(orders).queryByTestId('board-not-in-plan')).toBeNull();
  });
});

describe('the calendar while another tab is chosen', () => {
  it("stays drawn while the tab's first read is under way, and after it, rather than being drawn again", async () => {
    // Once the calendar is open, every read of the board waits until the test lets it through.
    const board = gate();
    let hold = false;
    renderPage('#/', { delayMs: (path) => (hold && path === '/board' ? board.closed : 0) });
    const orders = await ready();
    const user = userEvent.setup();
    await user.click(within(orders).getByRole('button', { name: 'Calendar' }));
    const day = await within(orders).findByRole('button', { name: /^Fri 11 Dec:/ }, { timeout: 20_000 });
    hold = true;
    await user.click(within(orders).getByRole('tab', { name: /^Later\b/ }));
    expect(within(orders).getByRole('tab', { selected: true })).toHaveTextContent('Later');
    // While the Later tab is read, the same calendar stands: its day is the element drawn before the choice.
    expect(day.isConnected).toBe(true);
    expect(within(orders).queryByTestId('board-loading')).toBeNull();
    board.open();
    // A moment for the Later tab's answer to be drawn.
    await new Promise((done) => setTimeout(done, 500));
    expect(day.isConnected).toBe(true);
    expect(within(orders).getByRole('button', { name: /^Fri 11 Dec:/ })).toBe(day);
  }, 60_000);
});
