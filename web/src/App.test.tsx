import { configure, getConfig, screen, waitFor, within } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { afterAll, afterEach, beforeAll, describe, expect, it, vi } from 'vitest';
import { receiptReference } from '@/devmock/receipts';
import { tourKey } from '@/kit/tour';
import { TOUR_FROM_NOTE, TOUR_SEE, tourRecord } from '@/panels/shortage/receiptWords';
import { setRecordedReceipt } from '@/panels/shortage/receiptStore';
import { endReturn } from '@/routes';
import { renderPage } from '@/test/app';
import { standsBy } from '@/test/tourTable';
import { HEADLINE_TARGET, RECEIPT_STEP, RECEIPT_TARGET, TOUR_ROUTE } from '@/tour';

// A row's "Why not?": its name is the visible words, then the store and its place in the queue.
const WHY_NOT_NAMED = /^Why not\? /;

/** How long a step of the judges' route may take to answer on a busy machine; a quiet one never reaches it. */
const WAIT = 20_000;
// Every find and wait in this file that names no time of its own waits as long as a step of the judges' route, and each test
// has room for several such waits.
const before = getConfig().asyncUtilTimeout;
beforeAll(() => configure({ asyncUtilTimeout: WAIT }));
afterAll(() => configure({ asyncUtilTimeout: before }));
vi.setConfig({ testTimeout: 90_000 });

afterEach(() => {
  // A press of Back to the board in one test does not carry its focus into the next.
  endReturn();
  vi.unstubAllGlobals();
  window.location.hash = '';
  localStorage.clear();
});

const region = (name: string) => screen.getByRole('region', { name });

describe('the plain page', () => {
  it('opens on the shortage, the board and the release controls, in its own words', async () => {
    renderPage();
    expect(screen.getByRole('heading', { level: 1, name: 'Contrast' })).toBeInTheDocument();
    // The header's plain line: a demonstration on sample data, which nothing pressed takes to a real warehouse and
    // Reset puts back; the limits wait behind "Limits".
    expect(
      await screen.findByText(
        // The line is drawn sentence by sentence: the paragraph as a whole reads this.
        (_, element) =>
          element?.tagName === 'P' &&
          element.textContent ===
            'Demonstration on sample data. Nothing you press reaches a real warehouse. Reset puts it all back.',
        {},
        { timeout: 20_000 },
      ),
    ).toBeInTheDocument();
    expect(screen.getByRole('button', { name: 'Limits' })).toBeInTheDocument();
    // The line opens on what the rules recommend doing first, in place of "Decision needed.": the 117 packs expected
    // today, which clear every order due now.
    const line = await screen.findByTestId('shortage-line-se-1-PART001-1');
    const action = "Ask the dock about today's 117 packs of candy canes. They clear all 3 orders due now.";
    await waitFor(() => expect(line).toHaveTextContent(action));
    const link = within(region('Shortages')).getByRole('link', { name: 'See the shortage' });
    expect(link).toHaveAttribute('href', '#/shortages/se-1-PART001-1');
    expect(link).toHaveAccessibleDescription(action);
    // The card keeps its name for a screen reader, from a heading that is not drawn: the headline opens the card.
    const cardName = within(region('Shortages')).getByRole('heading', { level: 2, name: 'Shortages' });
    expect(cardName).toHaveClass('app-hidden');
    expect(cardName.closest('.app-region-head')).toBeNull();
    expect(await screen.findByTestId('board-summary')).toHaveTextContent(
      '504 open orders: 173 ready, 139 short, 192 whose stock expires too soon, 0 released.',
    );
    const tabs = within(region('Orders')).getByRole('tablist', { name: 'Board tabs' });
    // Each tab is named by the words and the count it shows.
    const names = ['Due now 97', 'Next 7 days 84', 'Later 323', 'Released 0'];
    within(tabs)
      .getAllByRole('tab')
      .forEach((t, i) => expect(t).toHaveAccessibleName(names[i]));
    const table = await within(region('Orders')).findByRole('table', { name: 'Orders' });
    const lakeview = within(table).getByTestId('order-row-93');
    expect(lakeview).toHaveTextContent('Lakeview Supermarket');
    expect(lakeview).toHaveTextContent('Short');
    expect(lakeview).toHaveTextContent('Candy Canes (12 ct) · taken by earlier orders');
    expect(lakeview).toHaveTextContent('See the shortage');
    // The ready orders from queue 1 are one fold on the first screen; the first after the run-out line is a row.
    expect(within(table).getByTestId('order-row-90')).toHaveTextContent('Release today');
    expect(
      within(region('Release')).getByRole('button', { name: "Review today's release (94 orders)" }),
    ).toBeEnabled();
    // One way to release on a first look: the second button waits until a ready order is ticked.
    expect(
      within(region('Release')).queryByRole('button', { name: /^Review only the ticked order/ }),
    ).toBeNull();
    expect(
      await within(region('Release')).findByText(
        'No release yet. To release only some orders, tick them first.',
      ),
    ).toBeInTheDocument();
  });

  it('shows the shortage in the drawn order and records a decision as the product would', async () => {
    const user = userEvent.setup();
    const { calls } = renderPage('#/shortages/se-1-PART001-1');
    const panel = await screen.findByRole('region', { name: 'Evidence · issue' });
    expect(
      await within(panel).findByRole('heading', {
        level: 3,
        name: 'Candy canes: short. 3 orders due now blocked.',
      }),
    ).toBeInTheDocument();
    expect(await within(panel).findByTestId('proposal-source')).toHaveTextContent('Ranked by rules');
    expect(panel).not.toHaveTextContent('no AI key set');
    const headings = within(panel)
      .getAllByRole('heading', { level: 3 })
      .map((h) => h.textContent);
    // The title with its state and the options are the view's headings; the rest stands under four closed ones.
    expect(headings).toEqual([
      'Candy canes: short. 3 orders due now blocked.',
      "Options the rules produce, kept in Supply Chain Orchestrator's issue analysis",
    ]);
    expect(
      [...panel.querySelectorAll('details.sh-fold > summary')].map((summary) => summary.textContent),
    ).toEqual([
      'Stock on hand and incoming deliveries',
      'Every undelivered shipment of candy canes (10)',
      'The shortage in figures',
      'How the options were ranked',
    ]);
    const figures = within(panel).getByRole('table', { name: 'Orders it blocks' });
    expect(figures).toHaveTextContent('Today or overdue3');
    expect(figures).toHaveTextContent('Main Street Market, Lakeview Supermarket, Riverbend Pharmacy');
    expect(
      within(panel).getByText('532 packs of candy canes short over all blocked orders.'),
    ).toBeInTheDocument();
    const first = within(panel).getByTestId('inbound-d9882c88-e199-4d8b-a7c6-42243814230c');
    expect(first).toHaveTextContent('Cocoa Ridge Chocolatiers440Wed 9 DecTue 8 DecPast its promised date');
    const options = within(panel).getByRole('radiogroup', {
      name: "Options the rules produce, kept in Supply Chain Orchestrator's issue analysis",
    });
    expect(within(options).getByTestId('option-ask_dock')).toHaveTextContent(
      'Ask the dock: Prairie Crunch Snacks, 117 packsExpected today · promised Sun 13 Dec',
    );
    expect(within(options).getByTestId('option-ask_dock')).toHaveTextContent('Recommended by the rules');
    expect(within(options).getByTestId('option-chase_supplier')).toHaveTextContent(
      '2 days late · 67% on time',
    );
    expect(within(panel).getByTestId('supplier-record')).toHaveTextContent(
      "Cocoa Ridge Chocolatiers' record: 185 of 276 on time by the date promised (67.0%), 247 of 276 by the date we asked (89.5%).",
    );
    expect(within(panel).getByText('Rank: A, then B, then C.')).toBeInTheDocument();
    expect(panel).not.toHaveTextContent('If the candy canes are received');
    expect(panel).not.toHaveTextContent(/next version/);
    expect(
      within(panel).getByText('Only the quantities recorded as received here count as stock in this plan.'),
    ).toBeInTheDocument();
    const decide = within(panel).getByRole('group', { name: 'Decide' });
    // Nothing is chosen beforehand, and choosing a card decides nothing.
    expect(within(decide).getByRole('button', { name: 'Decide' })).toBeDisabled();
    await user.click(within(options).getByRole('radio', { name: /Ask the dock/ }));
    expect(calls.some((r) => r.method === 'POST' && r.url.endsWith('/decide'))).toBe(false);
    await user.click(within(decide).getByRole('button', { name: 'Decide: ask the dock' }));
    const area = within(panel).getByTestId('decision-area');
    await waitFor(
      () =>
        expect(area).toHaveTextContent(
          /Decided \d\d:\d\d [A-Z]+: ask the dock about Prairie Crunch Snacks' 117 packs of candy canes, promised Sun 13 Dec, expected Fri 11 Dec\./,
        ),
      { timeout: 8000 },
    );
    // The decision is stated once, then that it is saved, with the product's issue behind Details, then that nobody was
    // contacted.
    expect(within(area).getByTestId('decided-line')).toHaveTextContent(
      /^Decided \d\d:\d\d [A-Z]+: ask the dock about Prairie Crunch Snacks' 117 packs of candy canes, promised Sun 13 Dec, expected Fri 11 Dec\.$/,
    );
    expect(within(area).getByTestId('decided-issue')).toHaveTextContent(
      /^DetailsIssue CONTRAST-D-\w+, closed in Supply Chain Orchestrator$/,
    );
    expect(within(area).getByTestId('next-line')).toHaveTextContent(
      /^Next: ask the dock yourself, then record the receipt when the shipment is in\. The decision sent no message and released no order\.$/,
    );
    expect(within(area).queryByTestId('decided-after')).toBeNull();
    expect(within(area).getByTestId('decided-saved')).toHaveTextContent(
      /^Your decision is saved\. The 3 orders due now stay short at least until packs are recorded \(249 orders wait for candy canes on all dates\)\.$/,
    );
    expect(area).not.toHaveTextContent(/Decision recorded|\(A\)|Asked the dock/);
    expect(within(panel).queryByRole('group', { name: 'Decide' })).toBeNull();
    const post = calls.find((r) => r.method === 'POST' && r.url.endsWith('/decide'))!;
    expect(post.headers.get('X-Contrast-Request')).toBe('1');
    expect(post.headers.get('X-Contrast-Generation')).toBe('1');
    expect(post.headers.get('Idempotency-Key')).toMatch(
      /^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/,
    );
    expect(post.headers.get('X-Correlation-Id')).toMatch(/^c-[0-9a-f]{24}$/);
    expect(await post.json()).toEqual({
      decisionIssueId: 'di-1-PART001-1-r1',
      evidenceRevision: 1,
      optionId: 'ask_dock',
    });
    await user.click(screen.getByRole('link', { name: 'Back to the board' }));
    expect(await screen.findByTestId('shortage-line-se-1-PART001-1')).toHaveTextContent(
      /^Decided \d\d:\d\d [A-Z]+: ask the dock\. Candy canes short: 3 orders due now blocked\.$/,
    );
  });

  it('shows the options greyed while the product analyses, then the Decide buttons', async () => {
    // The mock's clock stands still until the raising state has been read, so a slow machine cannot miss it.
    let clock = Date.now();
    renderPage('#/shortages/se-1-PART001-1', { startState: 'raising', analysisMs: 400, now: () => clock });
    const panel = await screen.findByRole('region', { name: 'Evidence · issue' });
    expect(await within(panel).findByTestId('shortage-state-line')).toHaveTextContent(
      'Candy canes short: 3 due now blocked. Decision needed. Supply Chain Orchestrator is raising the issue.',
    );
    expect(within(panel).getByTestId('option-ask_dock')).toHaveTextContent(
      'Recommended by the rules (proposal coming)',
    );
    expect(within(panel).getByTestId('fix-pick-wait')).toHaveTextContent(/^Waiting$/);
    expect(
      within(within(panel).getByTestId('decision-area')).getByText(
        'Supply Chain Orchestrator is raising the issue.',
      ),
    ).toBeInTheDocument();
    expect(within(panel).queryByRole('group', { name: 'Decide' })).toBeNull();
    clock += 1000;
    expect(
      await within(panel).findByRole('group', { name: 'Decide' }, { timeout: 8000 }),
    ).toBeInTheDocument();
  });

  it('previews and releases the first three orders, then shows the release and the new count', async () => {
    const user = userEvent.setup();
    renderPage();
    // The ready orders from queue 1 are folded on the first screen: they are shown first.
    await user.click(await screen.findByRole('button', { name: 'Show them' }, { timeout: 20_000 }));
    await user.click(await screen.findByTestId('select-order-1'));
    // The Release region's button; the bar of the ticked orders at the board's foot carries the same words.
    expect(
      within(region('Release')).getByRole('button', { name: 'Review only the ticked order (1)' }),
    ).toBeEnabled();
    expect(within(region('Orders')).getByTestId('selection-bar-review')).toHaveAccessibleName(
      'Review only the ticked order (1)',
    );
    await user.click(screen.getByTestId('select-order-1'));
    expect(screen.queryByRole('button', { name: /^Review only the ticked order/ })).toBeNull();
    for (const n of [1, 2, 3]) await user.click(screen.getByTestId(`select-order-${n}`));
    await user.click(
      within(region('Release')).getByRole('button', { name: 'Review only the ticked orders (3)' }),
    );
    const review = await screen.findByTestId('release-preview');
    expect(review).toHaveTextContent('3 orders, 3 baskets; 20 units will be reserved from 12 lots');
    expect(review).toHaveTextContent(/Preview valid for \d\d:\d\d/);
    expect(review).toHaveTextContent(
      'As you release, every order is checked against the stock again; if anything changed, nothing is reserved and this review opens again.',
    );
    expect(review).toHaveTextContent('The preview holds for 15 minutes; after that, review again.');
    expect(review).toHaveTextContent('Nothing is shipped and no production is posted.');
    expect(review).toHaveTextContent('Contrast releases whole orders only.');
    await user.click(within(review).getByRole('button', { name: /^Release these [\d,]+ orders$/ }));
    expect(await screen.findByTestId('release-rel-1-1')).toHaveTextContent(
      '3 orders released, 3 baskets; 20 units reserved from 12 lots.',
    );
    await waitFor(() => expect(screen.getByTestId('board-summary')).toHaveTextContent('170 ready'));
    expect(screen.queryByRole('button', { name: /^Review only the ticked order/ })).toBeNull();
  }, 60_000);

  it('lists what a preview of today leaves out', async () => {
    const user = userEvent.setup();
    renderPage();
    await user.click(await screen.findByRole('button', { name: "Review today's release (94 orders)" }));
    const review = await screen.findByTestId('release-preview');
    expect(review).toHaveTextContent('94 orders, 116 baskets');
    expect(review).toHaveTextContent('Left out:');
    expect(review).toHaveTextContent('93 Lakeview Supermarket (short of candy canes)');
  });

  it("opens a left-out order's Why not? from the review, closing the review first and reserving nothing", async () => {
    const user = userEvent.setup();
    const { api } = renderPage();
    const main = api.reference.orders.find((o) => o.position === 92)!;
    await user.click(await screen.findByRole('button', { name: "Review today's release (94 orders)" }));
    const review = await screen.findByTestId('release-preview');
    const order = within(review).getByRole('button', {
      name: '92 Main Street Market (short of candy canes)',
    });
    expect(order).toHaveAccessibleDescription("Closes this review and opens the order's Why not?");
    await user.click(order);
    await waitFor(() => expect(screen.queryByTestId('release-preview')).toBeNull());
    await waitFor(() => expect(window.location.hash).toBe(`#/orders/${main.id}`));
    await waitFor(() => expect(screen.getByTestId('evidence-heading')).toHaveFocus(), { timeout: 20_000 });
    // The heading takes the focus as the window opens; the order's own answer follows once its evidence is read.
    await waitFor(
      () =>
        expect(within(screen.getByTestId('evidence-panel')).getByTestId('evidence-answer')).toHaveTextContent(
          'Main Street Market',
        ),
      { timeout: 20_000 },
    );
    // The preview was dropped as Discard drops it: nothing is released.
    expect(
      within(region('Release')).getByText('No release yet. To release only some orders, tick them first.'),
    ).toBeInTheDocument();
  });

  it('says the application is starting while it is not ready, and tries again', async () => {
    const user = userEvent.setup();
    renderPage('#/', { notReadyTimes: 1 });
    const starting = await screen.findByTestId('page-starting');
    expect(starting).toHaveAttribute('role', 'status');
    expect(starting).toHaveTextContent(
      'Contrast is starting. The board appears here by itself once it is ready.',
    );
    await user.click(within(starting).getByRole('button', { name: 'Try again' }));
    // After the start answers, the board is read and counted from the reference: give it the time a loaded machine needs.
    expect(await screen.findByTestId('board-summary', {}, { timeout: 8000 })).toBeInTheDocument();
  }, 60_000);

  it('says Contrast is not answering when nothing behind the page answers, with no tour until it does', async () => {
    const user = userEvent.setup();
    renderPage('#/', { noAnswerTimes: 1 });
    const alert = await screen.findByRole('alert');
    expect(
      within(alert).getByText('Contrast is not answering just now: give it a minute and try again.'),
    ).toBeInTheDocument();
    expect(screen.queryByRole('button', { name: 'Take the tour' })).toBeNull();
    await user.click(within(alert).getByRole('button', { name: 'Try again' }));
    expect(await screen.findByTestId('board-summary', {}, { timeout: 8000 })).toBeInTheDocument();
    expect(screen.getByRole('button', { name: 'Take the tour' })).toBeInTheDocument();
  });

  it('keeps the rest of the page when one region cannot be read', async () => {
    renderPage('#/', { failing: ['/board'] });
    const orders = await screen.findByRole('region', { name: 'Orders' });
    const alert = await within(orders).findByRole('alert', {}, { timeout: 8000 });
    expect(alert).toHaveTextContent('The server could not read this part of the plan.');
    expect(within(alert).getByRole('button', { name: 'Try again' })).toBeInTheDocument();
    expect(await screen.findByTestId('shortage-line-se-1-PART001-1')).toBeInTheDocument();
  });

  it('shows the home page for an address it does not know', async () => {
    renderPage('#/nowhere');
    expect(await screen.findByTestId('board-summary')).toBeInTheDocument();
    expect(screen.queryByRole('alert')).toBeNull();
  });

  it('offers the tour from its word-labelled button and starts it, when pressed, at the board', async () => {
    const user = userEvent.setup();
    renderPage();
    await screen.findByTestId('shortage-line-se-1-PART001-1');
    // Offered, not started: nothing of the tour is open until the button is pressed.
    expect(screen.queryByRole('region', { name: 'Tour' })).toBeNull();
    expect(screen.queryByRole('dialog')).toBeNull();
    // The first visit marks the start order on the board, at the board's own address; the tour's first step keeps both.
    await waitFor(() => expect(screen.getByTestId('order-row-93')).toHaveAttribute('aria-selected', 'true'));
    const selected = window.location.hash;
    expect(selected).toBe('#/');
    await user.click(screen.getByRole('button', { name: 'Take the tour' }));
    expect(await screen.findByRole('heading', { name: 'The board' })).toBeInTheDocument();
    expect(window.location.hash).toBe(selected);
    // The card's holder is put just before the queue, inside the Orders region and outside its table, so the row the
    // tour follows stays in the same screen as the card.
    const queue = document.querySelector<HTMLElement>('[data-kit-tour="board-queue"]');
    expect(queue).not.toBeNull();
    await waitFor(() => expect(queue!.previousElementSibling).toHaveClass('kit-tour-host'));
    expect(region('Orders')).toContainElement(queue);
    expect(queue!.previousElementSibling!.closest('table')).toBeNull();
  });

  it('gives each home region its own cell of the grid, so a tour card put before one stays beside it', async () => {
    renderPage();
    await screen.findByTestId('board-summary');
    for (const name of ['Shortages', 'Orders', 'Release']) {
      const cell = region(name).parentElement;
      expect(cell).not.toHaveClass('app-home');
      expect(cell?.parentElement).toHaveClass('app-home');
      expect(cell?.children).toHaveLength(1);
    }
  });

  it('puts Release between Shortages and Orders in the page, so the keyboard meets them as the screen shows them', async () => {
    renderPage();
    await screen.findByTestId('board-summary');
    const names = screen
      .getAllByRole('region')
      .map((r) => r.getAttribute('aria-labelledby'))
      .map((id) => document.getElementById(id ?? '')?.textContent)
      .filter((name) => name === 'Shortages' || name === 'Release' || name === 'Orders');
    expect(names).toEqual(['Shortages', 'Release', 'Orders']);
  });
});

describe('the board and the evidence panel together', () => {
  const SELECTED = 'contrast.board.selectedOrder';
  const evidence = () => screen.getByTestId('evidence-panel');

  it('opens the panel with Lakeview Supermarket\'s answer when "Why not?" is pressed on its row', async () => {
    // A later visit: a selection is stored and the address names no order, so nothing is selected on load.
    localStorage.setItem(SELECTED, 'an-earlier-order');
    const user = userEvent.setup();
    const { api } = renderPage();
    const ref = api.reference;
    const lakeview = ref.orders.find((o) => o.id === ref.demonstration.orderId)!;
    const orders = await screen.findByRole('region', { name: 'Orders' });
    const table = await within(orders).findByRole('table', { name: 'Orders' });
    const row = await within(table).findByTestId(`order-row-${lakeview.position}`);
    expect(row).toHaveTextContent('Lakeview Supermarket');
    expect(screen.queryByTestId('evidence-panel')).toBeNull();
    expect(screen.getByTestId('evidence-none')).toHaveTextContent(
      "Press Why not? on an order that is not ready, or a store's name, to see why it can or cannot be packed today.",
    );

    await user.click(within(row).getByRole('button', { name: WHY_NOT_NAMED }));
    expect(window.location.hash).toBe(`#/orders/${lakeview.id}`);
    expect(row).toHaveAttribute('aria-selected', 'true');
    await waitFor(() => expect(screen.getByTestId('evidence-heading')).toHaveTextContent('Why not?'));
    expect(screen.queryByTestId('evidence-none')).toBeNull();
    expect(within(evidence()).getByTestId('evidence-answer')).toHaveTextContent(
      'Lakeview Supermarket: short by 4 packs of candy canes',
    );
    // The order's place among the board's open orders, under the title; the first line names its place and the board's
    // run-out position.
    const summary = (await screen.findByTestId('board-summary')).textContent ?? '';
    const openOrders = /^(\d+) open orders/.exec(summary)![1];
    expect(within(evidence()).getByTestId('evidence-scope')).toHaveTextContent(
      `Queue ${lakeview.position} of ${openOrders}`,
    );
    expect(await screen.findByTestId('evidence-first-line')).toHaveTextContent(
      `left at position ${lakeview.position}: earlier orders took all `,
    );
    expect(screen.getByTestId('evidence-first-line')).toHaveTextContent(
      `usable packs by position ${ref.caneRunOut.runOutPosition}.`,
    );
    expect(screen.getByTestId('order-fact-boundary')).toBeInTheDocument();

    // "Lots passed over" opens its view in the same place and gives it an address of its own.
    await user.click(screen.getByTestId('open-lots'));
    expect(window.location.hash).toBe(`#/orders/${lakeview.id}/lots`);
    expect(await screen.findByTestId('lots-passed-over')).toBeInTheDocument();
  });

  it("returns from the shortage to the board's own address, the order shown before still marked and its window closed", async () => {
    const user = userEvent.setup();
    const { api } = renderPage();
    const ref = api.reference;
    const lakeview = ref.orders.find((o) => o.id === ref.demonstration.orderId)!;
    const table = await within(await screen.findByRole('region', { name: 'Orders' })).findByRole('table', {
      name: 'Orders',
    });
    const row = await within(table).findByTestId(`order-row-${lakeview.position}`);
    await user.click(within(row).getByRole('button', { name: WHY_NOT_NAMED }));
    await user.click(await screen.findByTestId('open-lots'));
    expect(await screen.findByTestId('lots-passed-over')).toBeInTheDocument();
    // The board reads the shortage in the background for the line under it; that read has ended before the view opens.
    await waitFor(
      () =>
        expect(screen.getByTestId('shortage-trade-se-1-PART001-1')).not.toHaveAttribute(
          'data-state',
          'waiting',
        ),
      { timeout: 20_000 },
    );
    await user.click(within(region('Shortages')).getByRole('link', { name: 'See the shortage' }));
    // The view is drawn whole at once from the answer the board already read, so the first look waits for that work.
    const back = await screen.findByRole('link', { name: /Back to the board/ }, { timeout: 20_000 });
    // The window does not come back with the board, so the address names the board alone.
    expect(back).toHaveAttribute('href', '#/');
    await user.click(back);
    await waitFor(() => expect(window.location.hash).toBe('#/'));
    // Going to another view closed the explanation.
    expect(screen.queryByTestId('lots-passed-over')).toBeNull();
    // The focus lands on what a person does next, today's release to review, not at the top of the page.
    await waitFor(() => expect(screen.getByTestId('review-today')).toHaveFocus(), { timeout: 20_000 });
    const again = await within(await screen.findByRole('region', { name: 'Orders' })).findByRole('table', {
      name: 'Orders',
    });
    expect(again).not.toBe(table);
    expect(await within(again).findByTestId(`order-row-${lakeview.position}`)).toHaveAttribute(
      'aria-selected',
      'true',
    );
  }, 60_000);

  // Where things stand on a 1024 by 768 window after a receipt, as a browser lays them out: the header ends at 166, the
  // release's button is on the screen, and the order's panel is far below the board.
  const placed = (panelTop: number) => (el: Element) => {
    const at = (top: number, height: number) => ({
      top,
      bottom: top + height,
      left: 0,
      right: 600,
      width: 600,
      height,
    });
    const id = (el as HTMLElement).dataset?.testid;
    const box = el.classList.contains('app-header')
      ? at(0, 166)
      : id === 'evidence-heading'
        ? at(panelTop, 22)
        : id === 'review-today'
          ? at(615, 36)
          : id === 'board-heading'
            ? at(838, 23)
            : at(0, 0);
    return box as DOMRect;
  };

  const backFromShortage = async (panelTop: number) => {
    const user = userEvent.setup();
    renderPage();
    await user.click(await screen.findByRole('link', { name: 'Lakeview Supermarket' }));
    await screen.findByTestId('evidence-heading');
    const link = await within(region('Shortages')).findByRole('link', { name: 'See the shortage' });
    await user.click(link);
    const back = await screen.findByRole('link', { name: /Back to the board/ });
    const rects = vi.spyOn(Element.prototype, 'getBoundingClientRect').mockImplementation(function (
      this: Element,
    ) {
      return placed(panelTop)(this);
    });
    vi.stubGlobal('innerHeight', 768);
    await user.click(back);
    await screen.findByTestId('review-today');
    // Going to another view closed the explanation: it is not drawn on coming back.
    expect(screen.queryByTestId('evidence-heading')).toBeNull();
    return rects;
  };

  it("puts the focus on today's release to review, with the page's focus mark, when the order's panel is out of sight", async () => {
    const rects = await backFromShortage(1355);
    const review = screen.getByTestId('review-today');
    await waitFor(() => expect(review).toHaveFocus());
    expect(review).toHaveTextContent(/^Review today's release \(\d+ orders\)$/);
    expect(review).toHaveAttribute('data-focus-mark', 'true');
    rects.mockRestore();
  }, 60_000);

  it("puts the focus on today's release to review also where the order's panel heading is on the screen", async () => {
    const rects = await backFromShortage(646);
    await waitFor(() => expect(screen.getByTestId('review-today')).toHaveFocus());
    // Still there once the page has been still for a while, and the panel's heading never took it on the way.
    await new Promise((done) => setTimeout(done, 600));
    expect(screen.getByTestId('review-today')).toHaveFocus();
    expect(screen.getByTestId('review-today')).toHaveAttribute('data-focus-mark', 'true');
    rects.mockRestore();
    // The mark goes with the focus.
    screen.getByTestId('board-heading').focus();
    expect(screen.getByTestId('review-today')).not.toHaveAttribute('data-focus-mark');
  }, 60_000);

  it("puts the focus on the board's heading, with no ring, when no order is ready to release", async () => {
    const user = userEvent.setup();
    renderPage('#/', { startState: 'decided', startReleased: true });
    await screen.findByTestId('todays-release-approved');
    await user.click(await within(region('Shortages')).findByRole('link', { name: 'See the shortage' }));
    await user.click(await screen.findByRole('link', { name: /Back to the board/ }));
    const heading = await screen.findByTestId('board-heading');
    await waitFor(() => expect(heading).toHaveFocus());
    // A heading takes the focus for a screen reader's sake: it is not a control, so it carries no focus mark.
    expect(heading).toHaveAttribute('tabindex', '-1');
    expect(heading).not.toHaveAttribute('data-focus-mark');
    expect(screen.queryByTestId('review-today')).toBeNull();
  }, 60_000);

  it("puts the focus where the shortage view's Back puts it after the packing list's Back too", async () => {
    const user = userEvent.setup();
    renderPage('#/', { startState: 'decided', startReleased: true });
    await screen.findByTestId('todays-release-approved');
    await user.click(await within(region('Release')).findByRole('link', { name: 'Packing list' }));
    // Back is pressed once the list is drawn: the link drawn while it loads is replaced by another.
    await screen.findByTestId('packing-state', {}, { timeout: 20_000 });
    await user.click(screen.getByTestId('packing-back'));
    const heading = await screen.findByTestId('board-heading');
    await waitFor(() => expect(heading).toHaveFocus());
    expect(heading).not.toHaveAttribute('data-focus-mark');
  }, 60_000);

  it('heads a ready order\'s panel "Evidence · selected order"', async () => {
    localStorage.setItem(SELECTED, 'an-earlier-order');
    const user = userEvent.setup();
    const { api } = renderPage();
    // A ready order on the first screen: the first after the run-out line (those before it are folded).
    const ready = api.reference.orders
      .filter((o) => o.state === 'ready' && o.position > api.reference.caneRunOut.runOutPosition)
      .sort((a, b) => a.position - b.position)[0];
    const orders = await screen.findByRole('region', { name: 'Orders' });
    const table = await within(orders).findByRole('table', { name: 'Orders' });
    const row = await within(table).findByTestId(`order-row-${ready.position}`);
    await user.click(within(row).getByRole('link', { name: ready.customerName }));
    expect(window.location.hash).toBe(`#/orders/${ready.id}`);
    await waitFor(() =>
      expect(screen.getByTestId('evidence-heading')).toHaveTextContent('Evidence · selected order'),
    );
    expect(within(row).queryByRole('button', { name: WHY_NOT_NAMED })).toBeNull();
  });

  it('marks the start order on a first visit without scrolling the page or naming it in the address, and folds the ready orders from queue 1 above it', async () => {
    const { api } = renderPage();
    const scroll = vi.spyOn(window, 'scrollTo');
    const previousScroll = Element.prototype.scrollIntoView;
    const intoView = vi.fn();
    Element.prototype.scrollIntoView = intoView;
    const start = api.reference.orders.find((o) => o.id === api.reference.demonstration.orderId)!;
    await waitFor(() =>
      expect(screen.getByTestId(`order-row-${start.position}`)).toHaveAttribute('aria-selected', 'true'),
    );
    expect(window.location.hash).toBe('#/');
    expect(screen.queryByRole('dialog')).toBeNull();
    expect(scroll).not.toHaveBeenCalled();
    expect(intoView).not.toHaveBeenCalled();
    expect(screen.getByTestId(`fold-1-${api.reference.caneRunOut.runOutPosition}`)).toBeVisible();
    for (const position of [1, 2, 3]) expect(screen.queryByTestId(`order-row-${position}`)).toBeNull();
    scroll.mockRestore();
    Element.prototype.scrollIntoView = previousScroll;
  });

  it('comes back from the shortage view with no window, whether one was open or not', async () => {
    const user = userEvent.setup();
    renderPage();
    // The board's own address: the start order a first visit marks is not named in it.
    const start = '#/';
    await waitFor(() => expect(screen.getByTestId('order-row-93')).toHaveAttribute('aria-selected', 'true'));
    expect(window.location.hash).toBe(start);
    await user.click(await within(region('Shortages')).findByRole('link', { name: 'See the shortage' }));
    await user.click(await screen.findByRole('link', { name: /Back to the board/ }));
    await waitFor(() => expect(window.location.hash).toBe(start));
    // The address changes before the board is drawn again: the window, if any, is drawn with the board.
    await within(await screen.findByRole('region', { name: 'Orders' })).findByRole('table', {
      name: 'Orders',
    });
    expect(screen.queryByRole('dialog')).toBeNull();

    await user.click(screen.getByRole('link', { name: 'Lakeview Supermarket' }));
    await screen.findByRole('dialog', { name: /^Lakeview Supermarket · / });
    await user.click(await within(region('Shortages')).findByRole('link', { name: 'See the shortage' }));
    await user.click(await screen.findByRole('link', { name: /Back to the board/ }));
    await waitFor(() => expect(window.location.hash).toBe(start));
    await within(await screen.findByRole('region', { name: 'Orders' })).findByRole('table', {
      name: 'Orders',
    });
    // Going to another view closed the explanation.
    expect(screen.queryByRole('dialog')).toBeNull();
  }, 60_000);

  it('comes back from the packing list to the order it left, with no window, whether one was open or not', async () => {
    const user = userEvent.setup();
    renderPage();
    // The board's own address: the start order a first visit marks is not named in it.
    const start = '#/';
    await waitFor(() => expect(screen.getByTestId('order-row-93')).toHaveAttribute('aria-selected', 'true'));
    expect(window.location.hash).toBe(start);
    await user.click(
      await within(region('Release')).findByRole('button', { name: /^Review today's release/ }),
    );
    const review = await screen.findByRole('dialog', { name: 'Release review' });
    await user.click(within(review).getByRole('button', { name: /^Release these [\d,]+ orders$/ }));
    await within(region('Release')).findByTestId('release-rel-1-1');
    await waitFor(() => expect(screen.queryByRole('dialog', { name: 'Release review' })).toBeNull());
    await user.click(within(region('Release')).getByRole('link', { name: 'Packing list' }));
    await user.click(await screen.findByTestId('packing-back'));
    await waitFor(() => expect(window.location.hash).toBe(start));
    await within(await screen.findByRole('region', { name: 'Orders' })).findByRole('table', {
      name: 'Orders',
    });
    expect(screen.queryByRole('dialog')).toBeNull();

    await user.click(screen.getByRole('link', { name: 'Lakeview Supermarket' }));
    await screen.findByRole('dialog', { name: /^Lakeview Supermarket · / });
    await user.click(await within(region('Release')).findByRole('link', { name: 'Packing list' }));
    await user.click(await screen.findByTestId('packing-back'));
    await waitFor(() => expect(window.location.hash).toBe(start));
    await within(await screen.findByRole('region', { name: 'Orders' })).findByRole('table', {
      name: 'Orders',
    });
    // Going to another view closed the explanation.
    expect(screen.queryByRole('dialog')).toBeNull();
  });

  it('answers "Why not?" on the order the panel already shows: the focus goes to its heading and the panel is marked', async () => {
    const user = userEvent.setup();
    const { api } = renderPage();
    const lakeview = api.reference.orders.find((o) => o.id === api.reference.demonstration.orderId)!;
    await user.click(await screen.findByRole('link', { name: 'Lakeview Supermarket' }));
    await waitFor(() => expect(screen.getByTestId('evidence-heading')).toHaveTextContent('Why not?'), {
      timeout: 20_000,
    });
    expect(window.location.hash).toBe(`#/orders/${lakeview.id}`);
    const table = await within(region('Orders')).findByRole('table', { name: 'Orders' });
    const row = within(table).getByTestId(`order-row-${lakeview.position}`);
    const cell = screen.getByTestId('evidence-cell');
    expect(cell).not.toHaveClass('app-evidence-answer');
    // Before any press the live region is there and empty, so its first words are announced.
    const note = screen.getByTestId('evidence-answer-note');
    expect(note).toHaveAttribute('role', 'status');
    expect(note).toHaveTextContent(/^$/);
    // The mark lasts a moment only, which a loaded runner can outlast between the press and the next line: every change
    // of the cell's class is recorded, so the test sees the mark put on however long the press takes.
    let marked = false;
    const marks = new MutationObserver(() => {
      if (cell.classList.contains('app-evidence-answer')) marked = true;
    });
    marks.observe(cell, { attributes: true, attributeFilter: ['class'] });
    await user.click(within(row).getByRole('button', { name: WHY_NOT_NAMED }));
    expect(document.activeElement).toBe(screen.getByTestId('evidence-heading'));
    await waitFor(() => expect(marked).toBe(true));
    expect(window.location.hash).toBe(`#/orders/${lakeview.id}`);
    await waitFor(() => expect(note).toHaveTextContent(/^Here is why it cannot be packed today\.$/));
    // Pressed again, it answers again: the words are taken down for a moment and put up again, to be announced again.
    // The window is minimised first, as the board behind the open window cannot be reached.
    await user.click(screen.getByRole('button', { name: 'Minimise' }));
    // The tab takes the focus a frame after Minimise; the row's control is focused only once it has.
    await waitFor(() => expect(screen.getByRole('button', { name: /^Restore Why not\?/ })).toHaveFocus());
    const said: string[] = [];
    const watch = new MutationObserver(() => said.push(note.textContent ?? ''));
    watch.observe(note, { childList: true, characterData: true, subtree: true });
    within(row).getByRole('button', { name: WHY_NOT_NAMED }).focus();
    marked = false;
    await user.keyboard('{Enter}');
    expect(document.activeElement).toBe(screen.getByTestId('evidence-heading'));
    await waitFor(() => expect(marked).toBe(true));
    await waitFor(() => expect(said.at(-1)).toBe('Here is why it cannot be packed today.'));
    watch.disconnect();
    expect(said).toContain('');
    // The mark is for a moment only.
    await waitFor(() => expect(cell).not.toHaveClass('app-evidence-answer'), { timeout: 5_000 });
    marks.disconnect();
  }, 60_000);

  it('shows the answer of another order when "Why not?" is pressed on its row, without marking the panel', async () => {
    const user = userEvent.setup();
    const { api } = renderPage();
    await user.click(await screen.findByRole('link', { name: 'Lakeview Supermarket' }));
    await waitFor(() => expect(screen.getByTestId('evidence-heading')).toHaveTextContent('Why not?'), {
      timeout: 20_000,
    });
    const other = api
      .rows()
      .find((r) => r.state === 'short' && r.orderId !== api.reference.demonstration.orderId)!;
    const table = await within(region('Orders')).findByRole('table', { name: 'Orders' });
    await user.click(
      within(within(table).getByTestId(`order-row-${other.position}`)).getByRole('button', {
        name: WHY_NOT_NAMED,
      }),
    );
    await waitFor(() => expect(window.location.hash).toBe(`#/orders/${other.orderId}`));
    expect(screen.getAllByRole('dialog')).toHaveLength(1);
    // Another order's answer is the change itself: no words are put up beside its heading.
    expect(screen.getByTestId('evidence-answer-note')).toHaveTextContent(/^$/);
    expect(screen.getByTestId('evidence-cell')).not.toHaveClass('app-evidence-answer');
  }, 60_000);

  // jsdom has no layout: the screen's width, the page header's foot and the pressed row's place are given here as a
  // browser would measure them, with the row far below the screen.
  const pressWhyNotOnAnother = async (wide: boolean, byStoreName = false) => {
    vi.stubGlobal('innerWidth', wide ? 1280 : 899);
    const user = userEvent.setup();
    const { api } = renderPage();
    await user.click(await screen.findByRole('link', { name: 'Lakeview Supermarket' }));
    await waitFor(() => expect(screen.getByTestId('evidence-heading')).toHaveTextContent('Why not?'), {
      timeout: 20_000,
    });
    const other = api
      .rows()
      .find((r) => r.state === 'short' && r.orderId !== api.reference.demonstration.orderId)!;
    const table = await within(region('Orders')).findByRole('table', { name: 'Orders' });
    const tr = within(table).getByTestId(`order-row-${other.position}`);
    const header = vi
      .spyOn(document.querySelector<HTMLElement>('.app-header')!, 'getBoundingClientRect')
      .mockReturnValue({ top: 0, bottom: 86, height: 86 } as DOMRect);
    const place = vi.spyOn(tr, 'getBoundingClientRect').mockReturnValue({
      top: 2_000,
      bottom: 2_036,
      left: 0,
      right: 900,
      width: 900,
      height: 36,
    } as DOMRect);
    const scroll = vi.spyOn(window, 'scrollTo').mockImplementation(() => {});
    const row = within(tr);
    const button = byStoreName
      ? row.getByRole('link', { name: other.customerName })
      : row.getByRole('button', { name: WHY_NOT_NAMED });
    await user.click(button);
    await waitFor(() => expect(window.location.hash).toBe(`#/orders/${other.orderId}`));
    await waitFor(() => expect(scroll).toHaveBeenCalled());
    const result = { scroll: scroll.mock.calls.slice(), button };
    for (const spy of [header, place, scroll]) spy.mockRestore();
    return result;
  };

  it('opens the window and focuses its heading when another order is pressed on a narrow screen', async () => {
    const { scroll } = await pressWhyNotOnAnother(false);
    expect(scroll).toEqual([[{ top: 2_000 - (86 + 8), behavior: 'smooth' }]]);
    expect(screen.getByRole('dialog')).toContainElement(screen.getByTestId('evidence-heading'));
    expect(document.activeElement).toBe(screen.getByTestId('evidence-heading'));
  }, 60_000);

  it("opens the window when a store's name is pressed on a narrow screen", async () => {
    const { scroll } = await pressWhyNotOnAnother(false, true);
    expect(scroll).toEqual([[{ top: 2_000 - (86 + 8), behavior: 'smooth' }]]);
    expect(screen.getByRole('dialog')).toContainElement(screen.getByTestId('evidence-heading'));
    expect(document.activeElement).toBe(screen.getByTestId('evidence-heading'));
    // A store's name shows the panel; it puts up none of the words "Why not?" says of an answer.
    expect(screen.getByTestId('evidence-answer-note')).toHaveTextContent(/^$/);
  }, 60_000);

  it('opens the window and focuses its heading when another order is pressed on a wide screen', async () => {
    const { scroll } = await pressWhyNotOnAnother(true);
    expect(scroll).toEqual([[{ top: 2_000 - (86 + 120), behavior: 'smooth' }]]);
    expect(document.activeElement).toBe(screen.getByTestId('evidence-heading'));
  }, 60_000);
});

describe('the tour on a workspace where the work is done', () => {
  it('says on its first card that a decision is already made, read from the workspace', async () => {
    const user = userEvent.setup();
    renderPage('#/', { startState: 'decided' });
    await waitFor(() => expect(screen.getByTestId(/^shortage-line-/)).toHaveTextContent('Decided'), {
      timeout: 20_000,
    });
    await user.click(screen.getByRole('button', { name: 'Take the tour' }));
    const card = await screen.findByRole('region', { name: 'Tour' }, { timeout: 20_000 });
    expect(await within(card).findByRole('heading', { name: 'The board' })).toBeInTheDocument();
    expect(card).toHaveTextContent(
      'A decision is already made here, so this tour shows what is on the page now, from the board to the last release.',
    );
    expect(card).not.toHaveTextContent('Start here');
  }, 60_000);
});

describe("the tour's seventh step on the shortage view", () => {
  it("stands by the receipt's confirmation once one is recorded there, with its words for a recorded receipt", async () => {
    setRecordedReceipt(null);
    localStorage.setItem(
      tourKey(),
      JSON.stringify({ version: 1, route: TOUR_ROUTE, at: RECEIPT_STEP, completed: [], dismissed: false }),
    );
    const user = userEvent.setup();
    renderPage('#/shortages/se-1-PART001-1');
    const shipment = receiptReference().shipments.a91f55ee.id;
    const record = await screen.findByTestId(`record-receipt-${shipment}`);
    // Left at the seventh step: the header's button says so.
    await user.click(screen.getByRole('button', { name: 'Resume at step 7' }));
    const card = () => screen.findByRole('region', { name: 'Tour' });
    // The bubble's ringed section.
    const before = async () => standsBy(await card());
    // Until a receipt is recorded the card stands by the shipments, whose rows each offer "Record receipt".
    await waitFor(async () => expect(await before()).toContainElement(record));

    await user.click(record);
    const dialog = await screen.findByRole('dialog');
    // In the form the card stands at its top, above the form and inside the dialog, and names the next presses there
    // in the buttons' own words, the first of them with the halo.
    const inForm = () => within(dialog).getByRole('region', { name: 'Tour' });
    await waitFor(() => expect(inForm()).toHaveTextContent(TOUR_FROM_NOTE));
    await waitFor(() =>
      expect(within(dialog).getByTestId('receipt-read-note')).toHaveAttribute('data-kit-tour-try'),
    );
    await user.selectOptions(within(dialog).getByLabelText('Expiry date: day'), '31');
    await user.selectOptions(within(dialog).getByLabelText('Expiry date: month'), 'Dec');
    await user.selectOptions(within(dialog).getByLabelText('Expiry date: year'), '2028');
    await waitFor(() => expect(inForm()).toHaveTextContent(TOUR_SEE));
    await user.click(within(dialog).getByTestId('receipt-see'));
    await within(dialog).findByTestId('receipt-record');
    await waitFor(() => expect(inForm()).toHaveTextContent(tourRecord('Record receipt')));
    await user.click(await within(dialog).findByTestId('receipt-record'));
    const done = await screen.findByTestId('receipt-recorded');

    // Then by the confirmation at the view's top, so its words after the receipt are read with it. The board's orders
    // line is not on this view, so the card gives no counts and does not say the page is planning again: it says the
    // receipt is recorded and names the way back, the confirmation's own "Back to the board", which carries the halo.
    await waitFor(async () => {
      expect(await before()).toBe(done);
      expect(await card()).toHaveTextContent(
        'The receipt is recorded and counts as stock in this plan. Press Back to the board: its orders line and release box show what changed.',
      );
    });
    await waitFor(() =>
      expect(within(done).getByTestId('receipt-back-to-board')).toHaveAttribute('data-kit-tour-try'),
    );
    expect(await card()).not.toHaveTextContent('Planning again');
    expect(document.querySelectorAll(`[data-kit-tour="${RECEIPT_TARGET}"]`)).toHaveLength(1);
  });

  it("leaves the focus on the tour's card after Back to the board, as the card itself places it, with no mark of the page's", async () => {
    setRecordedReceipt(null);
    localStorage.setItem(
      tourKey(),
      JSON.stringify({ version: 1, route: TOUR_ROUTE, at: RECEIPT_STEP, completed: [], dismissed: false }),
    );
    const user = userEvent.setup();
    renderPage('#/shortages/se-1-PART001-1', { startState: 'decided', startReleased: true });
    const shipment = receiptReference().shipments.a91f55ee.id;
    const record = await screen.findByTestId(`record-receipt-${shipment}`);
    // Left at the seventh step: the header's button says so.
    await user.click(screen.getByRole('button', { name: 'Resume at step 7' }));
    await screen.findByRole('region', { name: 'Tour' });
    await user.click(record);
    const dialog = await screen.findByRole('dialog');
    await user.selectOptions(within(dialog).getByLabelText('Expiry date: day'), '31');
    await user.selectOptions(within(dialog).getByLabelText('Expiry date: month'), 'Dec');
    await user.selectOptions(within(dialog).getByLabelText('Expiry date: year'), '2028');
    await user.click(within(dialog).getByTestId('receipt-see'));
    await user.click(await within(dialog).findByTestId('receipt-record'));
    await screen.findByTestId('receipt-recorded');
    await user.click(screen.getByRole('link', { name: 'Back to the board' }));
    // Orders are ready to release, yet the tour's card keeps the focus. Its title is not given the page's focus mark,
    // which would draw a box around it after a click as on no other card: it shows its own ring to a keyboard user.
    await screen.findByTestId('review-today');
    await waitFor(
      () => {
        const title = screen
          .getByRole('region', { name: 'Tour' })
          .querySelector<HTMLElement>('.kit-tour-title');
        expect(title).toHaveFocus();
        expect(title).not.toHaveAttribute('data-focus-mark');
      },
      { timeout: 5000 },
    );
    expect(screen.getByTestId('review-today')).not.toHaveFocus();

    // The last orders released with the tour open: the new release's Packing list takes the focus, then the card is
    // placed again by the orders' line and its title holds the focus, again with no mark of the page's.
    const took: string[] = [];
    const watch = (e: FocusEvent) =>
      took.push(e.target instanceof HTMLElement ? (e.target.dataset.testid ?? e.target.className) : '');
    document.addEventListener('focusin', watch);
    await user.click(screen.getByTestId('review-today'));
    await user.click(await screen.findByTestId('release-approve', {}, { timeout: 10_000 }));
    await waitFor(
      () => {
        expect(took.some((t) => /^release-.+-packing-list$/.test(t))).toBe(true);
        const title = screen
          .getByRole('region', { name: 'Tour' })
          .querySelector<HTMLElement>('.kit-tour-title');
        expect(title).toHaveFocus();
        expect(title).toHaveTextContent('Record the 117 packs and release the last 3');
        expect(title).not.toHaveAttribute('data-focus-mark');
      },
      { timeout: 20_000 },
    );
    document.removeEventListener('focusin', watch);
    // At the route's end the card stands above the board's headline, the line it speaks of.
    await waitFor(() =>
      expect(standsBy(screen.getByRole('region', { name: 'Tour' }))).toHaveAttribute(
        'data-kit-tour',
        HEADLINE_TARGET,
      ),
    );
  }, 60_000);
});
