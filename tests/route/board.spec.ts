import { test, expect, type APIRequestContext, type Locator, type Page, type Response } from '@playwright/test';
import { existsSync, mkdirSync, readFileSync } from 'node:fs';
import { join } from 'node:path';
import { FIRST_LINES, FIRST_SCREEN_CONTROLS, SIGN_IN, START_HERE, TASK_ANSWERS, TASK_SECOND_LINE, drawnText, dueCellText, forRole, unitsName, viewerSignInWith } from './page-words';

/**
 * Under the worklist's link on a local install, which gives the worklist's own user: the line that names it, then the
 * control that unfolds its password (the page's words in web/src/signInWords.ts and web/src/contestTasksWords.ts).
 */
const WORKLIST_SIGN_IN =
  "Opens the product's sign-in page: sign in as contrast_worklist, a user limited to the worklist, which lists the open tasks.Show the sign-in";

/** The dashboard row's second line on an installation: what it opens, and that a sign-in page comes first. */
const DASHBOARD_BI = 'IRIS BI, opens a sign-in page';

// The board a judge meets on opening Contrast, through the real gateway. "header": the rules in force, the plain line
// on the practice data and the limits that "Limits" opens (AC-16). "summary": every figure of the summary and the tabs equals the board route's answer for the plan
// revision the screen prints, and that answer holds the reference's Friday figures (AC-17, F1). "start here": a fresh
// browser selects the demonstration order and shows its row with its reason on the first screen, at 1280 by 800, in
// the light and the dark colour scheme (AC-18), with "Start here" beside it until the first decision or release. "after release": the same figures once today's due orders have been
// released (AC-17, F2), with the Released banner's packing words for each release, which say the task is open in the
// product's worklist once the release route reads it open. Every test only reads: nothing is decided or released here.
//
// Every expected figure is read by key from the reference calculation's outputs in tests/reference/, never written
// into this file. The folder is found beside this one, or where CONTRAST_REFERENCE_DIR names it.

const pagePath = process.env.CONTRAST_PAGE_PATH || '/contrast/';
const referenceDir = process.env.CONTRAST_REFERENCE_DIR || join(__dirname, '..', 'reference');

type Counts = { orders: number; baskets: number };
type States = { ready: Counts; short: Counts; no_lasting_stock: Counts; released: Counts };
const stateNames = ['ready', 'short', 'no_lasting_stock', 'released'] as const;

interface Reference {
  board: {
    planningDate: string;
    summary: { V2: { open: number } };
    parts: { part: string; name: string }[];
    orders: { position: number; state: string }[];
  };
  extras: {
    meta: { shelfLifeDays: number };
    caneRunOut: { partId: string; runOutPosition: number; firstShortPosition: number; usableUnits: number };
    fridayStatesByDueGroup: Record<'all' | 'overdue' | 'today' | 'next7Days' | 'later', States>;
    afterReleaseOfDueNow: {
      releasedOrders: number;
      releasedBaskets: number;
      statesByDueGroup: Record<'all' | 'overdue' | 'today' | 'next7Days' | 'later', States>;
    };
    demonstrationOrder: {
      orderId: string;
      position: number;
      customerName: string;
      remainingBaskets: number;
      committed: string;
      state: string;
      primaryBlocker: string;
      blockers: { part: string; cause: string }[];
    };
  };
}

let loaded: Reference | undefined;
function reference(): Reference {
  if (!loaded) {
    const read = (name: string) => {
      const file = join(referenceDir, name);
      if (!existsSync(file)) throw new Error(`The reference file ${file} is missing: the route tests read their figures from it.`);
      return JSON.parse(readFileSync(file, 'utf8'));
    };
    loaded = { board: read('board.json'), extras: read('extras.json') };
  }
  return loaded;
}

// The page's formats: a count with a thousands comma, a calendar date in a cell as "Fri 11 Dec 2026".
const count = (n: number) => n.toLocaleString('en-GB');
function cellDate(isoDate: string): string {
  const [y, m, d] = isoDate.slice(0, 10).split('-').map(Number);
  const day = new Date(Date.UTC(y, m - 1, d));
  const weekday = ['Sun', 'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat'][day.getUTCDay()];
  const month = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'][m - 1];
  return `${weekday} ${d} ${month} ${y}`;
}
const escape = (s: string) => s.replace(/[.*+?^${}()|[\]\\]/g, '\\$&');

// The blocking cause as the board's cell says it after the part's name.
const causeWords: Record<string, string> = {
  taken_by_earlier_orders: 'taken by earlier orders',
  no_free_stock: 'no free stock',
  shelf_life: 'stock expires too soon',
};

// Two due groups of the reference added together, as the board's "Due now" holds overdue and today.
function addStates(a: States, b: States): States {
  const out = {} as States;
  for (const s of stateNames) out[s] = { orders: a[s].orders + b[s].orders, baskets: a[s].baskets + b[s].baskets };
  return out;
}
const total = (s: States) => stateNames.reduce((n, k) => n + s[k].orders, 0);
const pick = (s: States) => Object.fromEntries(stateNames.map((k) => [k, { orders: s[k].orders, baskets: s[k].baskets }]));

// Every install stage is listed by the readiness route, whatever its answer; the board needs the last stage,
// product_loop, done. The fixture has already waited for readiness, so this is a short, bounded check.
async function expectProductLoopDone(request: APIRequestContext) {
  await expect
    .poll(
      async () => {
        const answer = await request.get('api/v1/health/ready').catch(() => null);
        const body = answer ? await answer.json().catch(() => null) : null;
        const stage = body?.stages?.find((s: { stage: string; state: string }) => s.stage === 'product_loop');
        return stage?.state ?? 'not listed';
      },
      { message: 'install stage product_loop is done', timeout: 30_000 },
    )
    .toBe('done');
}

// The board route's first page of one tab, as the page asks for it (no cursor).
// Whether the workspace holds a decision or a release yet, from its shortages and releases as their routes give them.
async function workBegun(request: APIRequestContext): Promise<boolean> {
  const shortages = await request.get('api/v1/shortages');
  expect(shortages.status(), 'the shortages route answers').toBe(200);
  const releases = await request.get('api/v1/releases');
  expect(releases.status(), 'the releases route answers').toBe(200);
  const decided = ((await shortages.json()).items as { state: string; decisionIssue?: { chosen?: unknown } | null }[]).some(
    (s) => s.state === 'action_outstanding' || !!s.decisionIssue?.chosen,
  );
  return decided || ((await releases.json()).items as unknown[]).length > 0;
}

function boardAnswer(page: Page, tab: string): Promise<Response> {
  return page.waitForResponse(
    (r) => {
      const url = new URL(r.url());
      return (
        r.request().method() === 'GET' &&
        url.pathname.endsWith('/api/v1/board') &&
        (url.searchParams.get('tab') ?? 'due_now') === tab &&
        !url.searchParams.get('cursor')
      );
    },
    // The page reads the board once its workspace has started.
    { timeout: 30_000 },
  );
}

// The figures of the summary line, the tabs, the due groups and the release button, each as the screen must show it
// from one board answer, and the plan revision the screen prints.
async function expectScreenMatches(page: Page, body: any) {
  const orders = page.getByRole('region', { name: 'Orders' });
  // The plan's time says whose clock it is, with its time zone's short name, as "Calculated 16:09 warehouse time (EST)";
  // the plan it names is the one of the answer.
  await expect(orders.getByTestId('board-plan')).toHaveText(/^Calculated \d\d:\d\d warehouse time \(\S+\)$/);
  await expect(orders.getByTestId('board-plan')).toHaveAttribute('data-plan', body.context.planId);

  const s = body.summary;
  // The page's headline, the first line of its first card, about the orders due now: ready out of those not released while nothing is released,
  // then the released ones first, out of every order due now.
  const d = s.dueNow;
  const lasting = d.no_lasting_stock.orders > 0 ? `, ${count(d.no_lasting_stock.orders)} whose stock expires too soon` : '';
  const ready = d.ready.orders > 0 ? `, ${count(d.ready.orders)} ready to release` : '';
  const short = d.short.orders === 0 ? 'none short' : `${count(d.short.orders)} short`;
  await expect(page.getByRole('region', { name: 'Shortages' }).getByTestId('board-due-now')).toHaveText(
    d.released.orders === 0
      ? `Due now: ${count(d.ready.orders)} of ${count(d.orders)} orders ready to pack, ${short}${lasting}.`
      : `Due now: ${count(d.released.orders)} of ${count(d.orders)} orders released${ready}, ${short}${lasting}.`,
  );

  await expect(orders.getByTestId('board-summary')).toHaveText(
    `${count(s.openOrders)} open orders: ${count(s.byState.ready.orders)} ready, ${count(s.byState.short.orders)} short, ` +
      `${count(s.byState.no_lasting_stock.orders)} whose stock expires too soon, ${count(s.byState.released.orders)} released.`,
  );

  const tabs = orders.getByRole('tablist', { name: 'Board tabs' });
  const tabNames: [string, string][] = [['Due now', 'due_now'], ['Next 7 days', 'next_7_days'], ['Later', 'later'], ['Released', 'released']];
  for (const [name, key] of tabNames) {
    await expect(tabs.getByRole('tab', { name }), `tab ${name}`).toContainText(count(body.tabs[key]));
  }

  // The summary by due group, one card each: "Due now" (overdue and today together), then the next 7 days and later.
  // A card's figure counts the ready orders out of those still open to release; once some of its orders are released,
  // it leads with them, and its caption says what is still open.
  const groups: [string, States & Counts][] = [
    ['due_now', s.dueNow],
    ...(['next_7_days', 'later'] as const).map((g): [string, States & Counts] => [g, s.dueGroups.find((d: any) => d.group === g)]),
  ];
  for (const [id, g] of groups) {
    if (!g || g.orders === 0) continue;
    const card = orders.getByTestId(`due-card-${id}`);
    const left = g.orders - g.released.orders;
    const headline =
      g.released.orders > 0
        ? `${count(g.released.orders)} released`
        : left === 0
          ? 'No orders left'
          : `${count(g.ready.orders)} of ${count(left)} ready`;
    await expect(card.getByTestId(`due-card-${id}-headline`), `the ${id} card's figure`).toHaveText(headline);
    if (left > 0) await expect(card).toContainText(`${count(g.baskets - g.released.baskets)} open baskets`);
    if (g.released.orders > 0 && left === 0) await expect(card.locator('.board-card-states')).toHaveText('No orders left');
    if (g.released.orders > 0 && g.ready.orders > 0) await expect(card).toContainText(`${count(g.ready.orders)} ready`);
    if (g.short.orders > 0) await expect(card).toContainText(`${count(g.short.orders)} ${g.released.orders > 0 ? 'still short' : 'short'}`);
    if (g.no_lasting_stock.orders > 0) {
      await expect(card).toContainText(`${count(g.no_lasting_stock.orders)} whose stock expires too soon`);
    }
    if (g.released.orders > 0) await expect(card).toContainText(`${count(g.released.orders)} released`);
    // The bar under the figure holds one piece per state the group holds.
    await expect(card.locator('.board-card-bar > span')).toHaveCount(
      [g.released, g.ready, g.short, g.no_lasting_stock].filter((c) => c.orders > 0).length,
    );
  }

  // Every button that offers today's release names the number of orders it would release.
  if (s.todaysRelease.orders > 0) {
    const review = page.getByRole('button', { name: /^Review today's release/ });
    await expect(review.first()).toBeVisible();
    for (const button of await review.all()) await expect(button).toContainText(`(${count(s.todaysRelease.orders)} orders)`);
  }
}

test('header', async ({ page }, testInfo) => {
  test.skip(testInfo.project.name === 'phone', 'The board is checked at desktop width.');
  test.setTimeout(60_000);
  const ref = reference();
  const out = testInfo.project.outputDir;
  mkdirSync(out, { recursive: true });

  await expectProductLoopDone(page.request);
  const answered = page.waitForResponse(
    (r) => r.request().method() === 'GET' && new URL(r.url()).pathname.endsWith('/api/v1/workspace'),
    { timeout: 30_000 },
  );
  await page.goto(pagePath);
  const workspace = await (await answered).json();

  // No Monday switch: the workspace lists the Friday scenario only.
  expect(workspace.scenarios, 'the scenarios the workspace lists').toEqual(['friday']);
  expect(workspace.rules.shelfLifeDays, 'the shelf life in force').toBe(ref.extras.meta.shelfLifeDays);
  expect(workspace.rules.engineVersion, "the engine's version").toBe('1.0.0');

  // The page's own header, the banner that holds "How this was calculated": the drawer that button opens has a header
  // of its own, which is a second banner while it is open.
  const header = page.getByRole('banner').filter({ has: page.getByRole('button', { name: 'How this was calculated' }) });
  await expect(header).toContainText(`Snapshot: ${cellDate(ref.board.planningDate)} (supplied data)`, { timeout: 30_000 });
  await expect(header).toContainText('Priority: committed ship date, then date placed');
  await expect(header).toContainText(`${ref.extras.meta.shelfLifeDays} days, last day does not count`);
  await expect(header).toContainText('Ranked by rules, no language model');
  // One plain line says this is a demonstration on sample data that reaches no real warehouse and that Reset puts it
  // all back; "Limits" opens the three limits, one press away.
  await expect(header.getByTestId('header-practice')).toHaveText(
    'Demonstration on sample data. Nothing you press reaches a real warehouse. Reset puts it all back.',
  );
  await header.getByRole('button', { name: 'Limits' }).click();
  const limits = page.getByTestId('header-limits-list');
  for (const limit of ['Friday snapshot, no weekend events.', 'Ready is not a capacity or delivery promise.', 'Expected shipments are not stock.']) {
    await expect(limits).toContainText(limit);
  }
  await page.keyboard.press('Escape');
  await expect(limits).toBeHidden();
  await header.screenshot({ path: join(out, 'a-16-header.png') });
  // The engine's version is said where the rules are listed in full: "How this was calculated", opened from the header.
  await header.getByRole('button', { name: 'How this was calculated' }).click();
  const drawer = page.getByTestId('calculation-drawer');
  await expect(drawer).toContainText(`Engine ${workspace.rules.engineVersion}`, { timeout: 30_000 });
  await expect(header, 'the header itself does not repeat the version').not.toContainText(`Engine ${workspace.rules.engineVersion}`);
});

test('summary', async ({ page }, testInfo) => {
  test.skip(testInfo.project.name === 'phone', 'The board is checked at desktop width.');
  test.setTimeout(60_000);
  const ref = reference();
  const friday = ref.extras.fridayStatesByDueGroup;

  await expectProductLoopDone(page.request);
  const answered = boardAnswer(page, 'due_now');
  await page.goto(pagePath);
  const answer = await answered;
  expect(answer.status(), 'the board answers 200').toBe(200);
  const body = await answer.json();

  // The board route holds the reference's Friday figures (F1: nothing released).
  expect(body.summary.openOrders, 'open orders').toBe(ref.board.summary.V2.open);
  expect(pick(body.summary.byState), 'orders and baskets by state').toEqual(pick(friday.all));
  const dueNow = addStates(friday.overdue, friday.today);
  expect(pick(body.summary.dueNow), 'due now by state').toEqual(pick(dueNow));
  expect(body.summary.dueNow.orders, 'due now orders').toBe(total(dueNow));
  for (const [group, key] of [['next_7_days', 'next7Days'], ['later', 'later']] as const) {
    const g = body.summary.dueGroups.find((d: { group: string }) => d.group === group);
    expect(pick(g), `${group} by state`).toEqual(pick(friday[key]));
  }
  expect(body.tabs, 'the tab counts').toEqual({
    due_now: total(dueNow),
    next_7_days: total(friday.next7Days),
    later: total(friday.later),
    released: friday.all.released.orders,
  });
  expect(body.summary.todaysRelease, "today's release").toEqual({
    orders: ref.extras.afterReleaseOfDueNow.releasedOrders,
    baskets: ref.extras.afterReleaseOfDueNow.releasedBaskets,
  });

  // And the screen shows that answer's figures, for the plan revision it prints.
  await expectScreenMatches(page, body);
  // Nothing is released or ticked yet: the Release region says how to release only some orders.
  await expect(page.getByRole('region', { name: 'Release' }).getByTestId('release-hint')).toHaveText(
    'No release yet. To release only some orders, tick them first.',
  );
});

test('start here', async ({ browser, baseURL }, testInfo) => {
  test.skip(testInfo.project.name === 'phone', 'The first screen is checked at 1280 by 800.');
  // Two fresh browsers, one per colour scheme, each opening the page and its first reads.
  test.setTimeout(120_000);
  const ref = reference();
  const demo = ref.extras.demonstrationOrder;
  const out = testInfo.project.outputDir;
  mkdirSync(out, { recursive: true });
  const blocker = demo.blockers.find((b) => b.part === demo.primaryBlocker)!;
  const partName = ref.board.parts.find((p) => p.part === demo.primaryBlocker)!.name;
  const reason = `${partName} · ${causeWords[blocker.cause]}`;
  // The run-out line and the ready orders around it, by queue position.
  const runOut = ref.extras.caneRunOut;
  const readyBetween = (first: number, last: number) =>
    ref.board.orders
      .filter((o) => o.state === 'ready' && o.position >= first && o.position <= last)
      .map((o) => o.position)
      .sort((a, b) => a - b);
  // The Due now tab holds the order the tour starts from, so the ready run folds from queue position 1.
  const foldedBeforeLine = readyBetween(1, runOut.runOutPosition).length;
  const readyAfterLine = readyBetween(runOut.runOutPosition + 1, runOut.firstShortPosition - 1);
  // A fold hides four rows or more, so three ready rows or fewer after the line stay rows.
  expect(foldedBeforeLine, 'ready orders folded before the run-out line').toBeGreaterThanOrEqual(4);
  expect(readyAfterLine.length, 'ready orders between the run-out line and the first short order').toBeLessThanOrEqual(3);

  for (const colorScheme of ['light', 'dark'] as const) {
    // A fresh browser profile: nothing stored, so this is a first visit.
    const context = await browser.newContext({ baseURL, viewport: { width: 1280, height: 800 }, colorScheme });
    try {
      const page = await context.newPage();
      await expectProductLoopDone(page.request);
      const answered = page.waitForResponse(
        (r) => r.request().method() === 'GET' && new URL(r.url()).pathname.endsWith('/api/v1/workspace'),
        { timeout: 30_000 },
      );
      await page.goto(pagePath);
      const workspace = await (await answered).json();
      expect(workspace.startOrderId, 'the order to start at').toBe(demo.orderId);
      await expect(page.locator('html'), `the ${colorScheme} colour scheme`).toHaveAttribute('data-mantine-color-scheme', colorScheme);

      const orders = page.getByRole('table', { name: 'Orders' });
      const row = orders.getByTestId(`order-row-${demo.position}`);
      await expect(row, 'the start order is selected').toHaveAttribute('aria-selected', 'true', { timeout: 30_000 });
      // "Start here" marks the order until the workspace holds a decision (a shortage whose action is outstanding, or a
      // decision issue with a choice) or a release; after that it is not drawn.
      if (await workBegun(page.request)) await expect(row.getByTestId('start-here')).toHaveCount(0);
      else await expect(row.getByTestId('start-here')).toHaveText(START_HERE);
      await expect(row.getByRole('cell', { name: String(demo.position), exact: true })).toBeVisible();
      await expect(row).toContainText(demo.customerName);
      await expect(row.getByRole('cell', { name: String(demo.remainingBaskets), exact: true })).toBeVisible();
      expect(await row.getByTestId(`due-${demo.position}`).evaluate(drawnText)).toBe(dueCellText(demo.committed, ref.board.planningDate, false));
      await expect(row).toContainText('Short');
      await expect(row).toContainText('See the shortage');

      // On the first screen, without scrolling by hand: the row and its reason.
      await expect(row).toBeInViewport();
      await expect(row.getByRole('cell', { name: reason })).toBeInViewport();

      // The folded board: the run of ready rows from queue position 1 up to the run-out position is one row that names
      // its positions, the run-out line follows it directly, and the few ready rows after the line are ordinary rows.
      for (const position of [1, 2, 3]) await expect(orders.getByTestId(`order-row-${position}`)).toHaveCount(0);
      const lineId = `run-out-${runOut.partId}`;
      await expect(orders.getByTestId(lineId)).toBeVisible();
      // The line says where the part's usable units run out, how many there were, in packs where the ingredient's name
      // gives a count, and what that means for the rows under it.
      const units = unitsName(ref.board.parts.find((p) => p.part === runOut.partId)!.name);
      await expect(orders.getByTestId(lineId)).toHaveText(
        new RegExp(
          `^\\S.* run out at position ${runOut.runOutPosition}: the ${count(runOut.usableUnits)} usable ${escape(units)} are taken\\. ` +
            'Later orders that need them are short\\.$',
        ),
      );
      const rowIds = await orders.getByRole('row').evaluateAll((rows) => rows.map((r) => r.getAttribute('data-testid') ?? ''));
      const isFold = (id: string) => /^fold-\d+-\d+$/.test(id);
      const line = rowIds.indexOf(lineId);
      const firstOrder = rowIds.findIndex((id) => id.startsWith('order-row-') || isFold(id));
      expect(line, 'the run-out line comes after the first row of orders').toBeGreaterThan(firstOrder);
      expect(rowIds.slice(firstOrder, line), 'one fold row before the run-out line').toHaveLength(1);
      expect(rowIds[firstOrder], `the first row of orders is the fold of queue 1 to ${runOut.runOutPosition}`).toBe(
        `fold-1-${runOut.runOutPosition}`,
      );
      const fold = orders.getByTestId(rowIds[firstOrder]);
      await expect(fold).toContainText(
        `Positions 1 to ${count(runOut.runOutPosition)}: ${count(foldedBeforeLine)} ready orders`,
      );
      await expect(fold.getByRole('button', { name: 'Show them' })).toBeVisible();
      const afterLine = rowIds.slice(line + 1, line + 1 + readyAfterLine.length + 1);
      expect(afterLine, 'after the run-out line: its ready rows as rows, then the first short order').toEqual([
        ...readyAfterLine.map((position) => `order-row-${position}`),
        `order-row-${runOut.firstShortPosition}`,
      ]);
      for (const position of readyAfterLine) await expect(orders.getByTestId(`order-row-${position}`)).toContainText('Ready');
      expect(
        rowIds.slice(line + 1, rowIds.indexOf(`order-row-${demo.position}`)).filter(isFold),
        'no fold between the run-out line and the start order',
      ).toEqual([]);

      await page.screenshot({ path: join(out, `a-18-start-here-${colorScheme}.png`) });
    } finally {
      await context.close();
    }
  }
});

test('after release', async ({ page }, testInfo) => {
  test.skip(testInfo.project.name === 'phone', 'The board is checked at desktop width.');
  test.setTimeout(60_000);
  const ref = reference();
  const after = ref.extras.afterReleaseOfDueNow;
  const states = after.statesByDueGroup;

  // F2 holds the hand-off worker after its one pass, so the readiness route reports it as long as the fixture stands;
  // the fixture has already waited for every install stage and every other check. This test reads the board after the
  // release and asserts nothing about the worker.
  const answered = boardAnswer(page, 'due_now');
  await page.goto(pagePath);
  const answer = await answered;
  expect(answer.status(), 'the board answers 200').toBe(200);
  const body = await answer.json();

  // F2: today's due orders released; the board route holds the reference's figures after that release.
  expect(pick(body.summary.byState), 'orders and baskets by state').toEqual(pick(states.all));
  expect(body.summary.byState.released, 'released').toEqual({ orders: after.releasedOrders, baskets: after.releasedBaskets });
  const dueNow = addStates(states.overdue, states.today);
  expect(pick(body.summary.dueNow), 'due now by state').toEqual(pick(dueNow));
  expect(body.tabs.released, 'the Released tab').toBe(after.releasedOrders);
  expect(body.summary.todaysRelease.orders, 'nothing left to release today').toBe(0);

  await expectScreenMatches(page, body);
  await expect(page.getByText("Today's orders are released")).toBeVisible();

  // The Released tab: its rows from the board route, and the banner with each standing release, where its packing task
  // stands in Supply Chain Orchestrator, and once, the sentence that says what releasing did.
  const released = boardAnswer(page, 'released');
  await page.getByRole('tablist', { name: 'Board tabs' }).getByRole('tab', { name: 'Released' }).click();
  const releasedBody = await (await released).json();
  expect(releasedBody.page.total, 'released orders listed').toBe(after.releasedOrders);
  expect(releasedBody.context.planId, 'one plan on the board').toBe(body.context.planId);
  const banner = page.getByTestId('released-banner');
  // The sentence leads its line; on a local install whose reservations are mirrored the link to the product's reserved
  // lots follows it on the same line.
  await expect(
    banner.getByText(
      /^(Releasing held the stock for these orders|Each release held the stock for its orders) on their lots and gave them one packing list\. Nothing is shipped and no production is posted\.( See the reserved lots in Supply Chain Orchestrator now.*)?$/,
    ),
  ).toBeVisible();
  const lines = banner.locator('[data-testid^="released-line-"]');
  await expect(lines.first()).toBeVisible();
  // Each released row's next step is its release's packing list; where the packing task stands is the banner's to
  // say, once, never repeated on every row.
  const releasedRows = page.getByRole('table', { name: 'Orders' }).locator('[data-testid^="order-row-"]');
  await expect(releasedRows.first()).toBeVisible();
  await expect(releasedRows.first().getByRole('link', { name: 'Packing list', exact: true })).toHaveAttribute(
    'href',
    /#\/releases\/[^/]+\/packing$/,
  );
  await expect(releasedRows.filter({ hasText: /packing task pending|Creating the packing task/ })).toHaveCount(0);
  for (const line of await lines.all()) {
    await expect(line).toContainText(/^Release \S+: [\d,]+ orders released, [\d,]+ baskets; [\d,]+ units reserved from [\d,]+ lots?\./);
  }
  // Being created, then open in the product's worklist under the product's own task id; the worklist's words are a
  // link, said to open a new tab, where the workspace gives its address, and are followed by the role that holds the
  // task once the release route gives the product's own task.
  const packing = banner.locator('[data-testid^="released-packing-"]:not([data-testid^="released-packing-list-"])');
  // Every standing release says where its packing task stands, so a banner that drops those words fails here.
  await expect(packing, 'the packing words, one for each release line').toHaveCount(await lines.count());
  for (const words of await packing.all()) {
    await expect(words).toHaveText(
      new RegExp(
        `^(Creating the packing task in Supply Chain Orchestrator\\.|Packing task \\S+ is open in Supply Chain Orchestrator's worklist` +
          `( \\(opens a new tab\\))?(, for [^.]+)?\\.(\\s?${escape(WORKLIST_SIGN_IN)})?|Packing task open( \\(task \\S+\\))?\\.|Packing started \\d\\d:\\d\\d \\S+\\.)$`,
      ),
    );
    // A worklist that is a link is followed by the line that says the product's page asks for its own sign-in.
    if ((await words.getByTestId('released-worklist').count()) === 1) {
      await expect(words.getByTestId('released-worklist-sign-in')).toHaveText(WORKLIST_SIGN_IN);
    } else {
      await expect(words.getByTestId('released-worklist-sign-in')).toHaveCount(0);
    }
    const releaseId = ((await words.getAttribute('data-testid')) ?? '').replace(/^released-packing-/, '');
    const answer = await page.request.get(`api/v1/releases/${encodeURIComponent(releaseId)}`);
    expect(answer.status(), `the release route answers for ${releaseId}`).toBe(200);
    const task = (await answer.json()).release.packingTask;
    // Once the release route reads the task open with the product's own task id, the banner leaves "Creating the
    // packing task" for the product's task open in its worklist. On the table packing route the task is open with no
    // product task, and the banner rightly says only that it is open.
    if (task?.state === 'open' && task.workflowTaskId) {
      await expect(words, `the packing task of ${releaseId} open in the product's worklist`).toHaveText(
        /is open in Supply Chain Orchestrator's worklist/,
        { timeout: 30_000 },
      );
    }
    if (task?.state === 'open' && task.workflowTask?.role && /is open in/.test((await words.textContent()) ?? '')) {
      await expect(words, `the role that holds the packing task of ${releaseId}`).toHaveText(
        new RegExp(`worklist( \\(opens a new tab\\))?${escape(forRole(task.workflowTask.role))}\\.(\\s?${escape(WORKLIST_SIGN_IN)})?$`),
        { timeout: 30_000 },
      );
    }
  }
});

// The cards under the board and the supplier list they open. "strip": every figure of the cards equals the reference's
// Friday figures and the board route's answer, each with its formula and the time it was calculated (AC-43).
// "suppliers": the list "Late deliveries by supplier", opened from its card, holds the reference's suppliers in the
// order of the share late against the promised date, each row's shipments past the promised date and not yet delivered
// as the board route counts them, with the line on the product's own figures in view (AC-73, AC-40).
// Both only read.

interface Percent { numerator: number; denominator: number; tenths: number | null }
interface SupplierLate { rank: number | null; supplierId: string | null; supplierName: string; delivered: number; lateCommitted: Percent; lateRequested: Percent; inTransit: number; overdueShipments: number }
interface Figure {
  id: 'supplier_on_time' | 'stock_inside_window' | 'orders_past_committed' | 'humidity';
  label: string;
  numerator: number | null;
  denominator: number | null;
  tenths: number | null;
  value: number | null;
  formulaId: string;
  formula: string;
  calculatedAt: string;
  secondary: { numerator: number; denominator: number; tenths: number | null } | null;
  bySupplier: { dateRange: [string, string]; rows: SupplierLate[]; all: SupplierLate; allLateInTen: number } | null;
  lots?: number | null;
  lotsExpireBy?: string | null;
  product?: { value: number | null } | null;
}

interface StripReference {
  board: {
    suppliers: { supplierId: string; supplier: string; delivered: number; onTimeVsRequested: number; onTimeVsCommitted: number }[];
    suppliersDateRange: [string, string];
  };
  extras: {
    fridayStrip: {
      supplier_on_time: { formulaId: string; numerator: number; denominator: number; secondNumerator: number; percentVsRequested: string; percentVsCommitted: string };
      stock_inside_window: { formulaId: string; value: number; lots: number; to: string };
      orders_past_committed: { formulaId: string; value: number };
    };
    demonstrationOrder: { orderId: string; position: number };
  };
}
const stripReference = () => reference() as unknown as StripReference;

const monthNames = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
// "31 Dec", a day and month as the cards print them.
const dayMonth = (isoDate: string) => `${Number(isoDate.slice(8, 10))} ${monthNames[Number(isoDate.slice(5, 7)) - 1]}`;
// A moment as HH:MM on a 24-hour clock in the warehouse's time zone.
const clock = (instant: string, timeZone: string) =>
  new Intl.DateTimeFormat('en-GB', { hour: '2-digit', minute: '2-digit', hourCycle: 'h23', timeZone }).format(new Date(instant));
// The short name of the time zone at that moment ("EST"), which the page writes after each of its times.
const zone = (instant: string, timeZone: string) =>
  new Intl.DateTimeFormat('en-US', { timeZone, timeZoneName: 'short' }).formatToParts(new Date(instant)).find((p) => p.type === 'timeZoneName')?.value ?? timeZone;
// A percentage given in tenths, with one decimal: 828 as "82.8%".
const tenthsPercent = (tenths: number | null) => (tenths === null ? 'no data' : `${(tenths / 10).toFixed(1)}%`);
// The share late out of ten, as "4 in 10 late".
const lateInTen = (late: number, delivered: number) => Math.round((10 * late) / delivered);

// The board's first answer and the workspace's, as the page reads them on opening.
// A side panel's Close is at least 44 px high once its dialog has finished opening: the height is read again until it
// holds, and rounded to the whole pixel, since an opening dialog is drawn a fraction of a pixel smaller.
async function expectCloseAtLeast44(close: Locator) {
  await expect
    .poll(async () => Math.round((await close.boundingBox())?.height ?? 0), { message: 'Close at least 44 px high' })
    .toBeGreaterThanOrEqual(44);
}

async function openBoard(page: Page) {
  const board = boardAnswer(page, 'due_now');
  const workspace = page.waitForResponse(
    (r) => r.request().method() === 'GET' && new URL(r.url()).pathname.endsWith('/api/v1/workspace'),
    { timeout: 30_000 },
  );
  await page.goto(pagePath);
  const boardBody = await (await board).json();
  const workspaceBody = await (await workspace).json();
  const figure = (id: Figure['id']) => {
    const f = (boardBody.figures as Figure[]).find((x) => x.id === id);
    expect(f, `the board route's figure ${id}`).toBeTruthy();
    return f!;
  };
  return { board: boardBody, workspace: workspaceBody, figure };
}

test('strip', async ({ page }, testInfo) => {
  test.skip(testInfo.project.name === 'phone', 'The cards are checked at desktop width.');
  test.setTimeout(60_000);
  const ref = stripReference();
  const friday = ref.extras.fridayStrip;
  const out = testInfo.project.outputDir;
  mkdirSync(out, { recursive: true });

  await expectProductLoopDone(page.request);
  const { workspace, figure } = await openBoard(page);
  const timeZone: string = workspace.rules.timeZone;

  // The board route holds the reference's Friday figures.
  const suppliers = figure('supplier_on_time');
  expect(
    { formulaId: suppliers.formulaId, numerator: suppliers.numerator, denominator: suppliers.denominator, second: suppliers.secondary?.numerator },
    'suppliers on time',
  ).toEqual({ formulaId: friday.supplier_on_time.formulaId, numerator: friday.supplier_on_time.numerator, denominator: friday.supplier_on_time.denominator, second: friday.supplier_on_time.secondNumerator });
  expect(tenthsPercent(suppliers.tenths), 'against the date we asked').toBe(`${friday.supplier_on_time.percentVsRequested}%`);
  expect(tenthsPercent(suppliers.secondary!.tenths), 'against the promised date').toBe(`${friday.supplier_on_time.percentVsCommitted}%`);
  const stock = figure('stock_inside_window');
  expect({ formulaId: stock.formulaId, value: stock.value, lots: stock.lots, lotsExpireBy: stock.lotsExpireBy }, 'stock too close to expiry').toEqual({
    formulaId: friday.stock_inside_window.formulaId,
    value: friday.stock_inside_window.value,
    lots: friday.stock_inside_window.lots,
    lotsExpireBy: friday.stock_inside_window.to,
  });
  const pastDate = figure('orders_past_committed');
  expect({ formulaId: pastDate.formulaId, value: pastDate.value }, 'orders past their ship date').toEqual(friday.orders_past_committed);

  // And the cards show those figures.
  const strip = page.getByRole('region', { name: 'Figures' });
  await expect(strip).toBeVisible({ timeout: 30_000 });
  const supplierTile = strip.getByRole('group', { name: 'Suppliers on time' });
  await expect(supplierTile).toContainText(`${count(suppliers.denominator!)} deliveries`);
  await expect(supplierTile.getByTestId('tile-supplier_on_time-committed')).toContainText(
    `${tenthsPercent(suppliers.secondary!.tenths)} by the promised date (${count(suppliers.secondary!.numerator)})`,
  );
  await expect(supplierTile.getByTestId('tile-supplier_on_time-requested')).toContainText(
    `${tenthsPercent(suppliers.tenths)} by the date we asked (${count(suppliers.numerator!)})`,
  );
  const late = suppliers.denominator! - suppliers.secondary!.numerator;
  const lateNote = supplierTile.getByTestId('tile-supplier_on_time-late-in-ten');
  await expect(lateNote).toHaveText(`${lateInTen(late, suppliers.denominator!)} in 10 arrived late`);
  await expect(lateNote).toHaveAccessibleDescription(
    `${lateInTen(late, suppliers.denominator!)} in 10 late against the promised date`,
  );
  await expect(supplierTile.getByRole('link', { name: 'Late deliveries by supplier' })).toHaveAttribute('href', '#/suppliers');

  const stockTile = strip.getByRole('group', { name: 'Stock too close to expiry to ship' });
  await expect(stockTile).toContainText(`${count(stock.value!)} units`);
  await expect(stockTile.getByTestId('tile-stock_inside_window-lots')).toContainText(
    `${count(stock.lots!)} lots expire by ${dayMonth(stock.lotsExpireBy!)}`,
  );
  await expect(strip.getByRole('group', { name: 'Orders past their ship date' })).toContainText(count(pastDate.value!));
  await expect(strip.getByRole('group', { name: 'Humidity' })).toBeVisible();

  // Each card says how its figure is calculated: the formula, its id and the time.
  for (const f of [suppliers, stock, pastDate]) {
    const button = strip.getByRole('button', { name: `How ${f.label} is calculated` });
    await button.focus();
    await expect(strip.getByTestId(`tile-${f.id}-formula-text`).or(page.getByTestId(`tile-${f.id}-formula-text`)).first()).toContainText(
      `Formula ${f.formulaId}, calculated ${clock(f.calculatedAt, timeZone)} ${zone(f.calculatedAt, timeZone)}.`,
    );
    await page.keyboard.press('Escape');
  }
  await strip.screenshot({ path: join(out, 'a-43-strip.png') });
});

test('suppliers', async ({ page }, testInfo) => {
  test.skip(testInfo.project.name === 'phone', 'The list is checked at desktop width.');
  test.setTimeout(60_000);
  const ref = stripReference();
  const out = testInfo.project.outputDir;
  mkdirSync(out, { recursive: true });

  await expectProductLoopDone(page.request);
  const { figure } = await openBoard(page);
  const list = figure('supplier_on_time').bySupplier;
  expect(list, 'the list on the figure supplier_on_time').not.toBeNull();

  // The suppliers of the reference with a delivered shipment, most often late against the promised date first (the
  // share compared as an exact fraction), ties by supplier id.
  const lateShare = (s: { delivered: number; onTimeVsCommitted: number }) => [s.delivered - s.onTimeVsCommitted, s.delivered] as const;
  const expected = ref.board.suppliers
    .filter((s) => s.supplierId !== 'ALL' && s.delivered > 0)
    .sort((a, b) => {
      const [la, da] = lateShare(a);
      const [lb, db] = lateShare(b);
      return lb * da - la * db || a.supplierId.localeCompare(b.supplierId);
    });
  const all = ref.board.suppliers.find((s) => s.supplierId === 'ALL')!;
  expect(list!.dateRange, 'the delivered period').toEqual(ref.board.suppliersDateRange);
  expect(
    list!.rows.map((r) => [r.rank, r.supplierId, r.delivered, r.lateCommitted.numerator, r.lateRequested.numerator]),
    'the rows, in rank order',
  ).toEqual(expected.map((s, i) => [i + 1, s.supplierId, s.delivered, s.delivered - s.onTimeVsCommitted, s.delivered - s.onTimeVsRequested]));
  expect([list!.all.delivered, list!.all.lateCommitted.numerator, list!.all.lateRequested.numerator], 'all suppliers').toEqual([
    all.delivered,
    all.delivered - all.onTimeVsCommitted,
    all.delivered - all.onTimeVsRequested,
  ]);
  expect(list!.allLateInTen, 'all suppliers, late in ten').toBe(lateInTen(all.delivered - all.onTimeVsCommitted, all.delivered));

  // Opened from its card, the list shows those rows.
  const opener = page.getByRole('region', { name: 'Figures' }).getByRole('link', { name: 'Late deliveries by supplier' });
  await opener.click();
  await expect(page).toHaveURL(/#\/suppliers$/);
  const dialog = page.getByRole('dialog', { name: 'Late deliveries by supplier' });
  await expect(dialog).toBeVisible();
  await expect(dialog.getByTestId('supplier-list-subtitle')).toContainText(
    `The ${expected.length} suppliers, ranked by the share of deliveries late against the date the supplier promised, most often late first.`,
  );
  await expect(dialog.getByTestId('supplier-list-subtitle')).toContainText(
    `from ${cellDate(ref.board.suppliersDateRange[0])} to ${cellDate(ref.board.suppliersDateRange[1])}`,
  );
  const table = dialog.getByRole('table', { name: 'Late deliveries by supplier' });
  for (const heading of ['Rank', 'Supplier', 'Delivered', 'Late against the promised date', 'Late against the date we asked for', 'Overdue, not yet delivered']) {
    await expect(table.getByRole('columnheader', { name: heading, exact: true })).toBeVisible();
  }
  const rowIds = await table.getByRole('row').evaluateAll((rows) => rows.map((r) => r.getAttribute('data-testid') ?? '').filter((id) => id.startsWith('supplier-row-')));
  expect(rowIds, 'the rows on screen, in rank order, then all suppliers').toEqual([...list!.rows.map((r) => `supplier-row-${r.supplierId}`), 'supplier-row-all']);
  for (const r of [...list!.rows, list!.all]) {
    const row = table.getByTestId(r.supplierId === null ? 'supplier-row-all' : `supplier-row-${r.supplierId}`);
    await expect(row).toContainText(r.supplierName);
    await expect(row.getByRole('cell', { name: count(r.delivered), exact: true })).toBeVisible();
    await expect(row).toContainText(`${count(r.lateCommitted.numerator)} (${tenthsPercent(r.lateCommitted.tenths)})`);
    await expect(row).toContainText(`${count(r.lateRequested.numerator)} (${tenthsPercent(r.lateRequested.tenths)})`);
    // The last column: the board route's own count of this row's shipments past the promised date, still on the way.
    const overdue = r.supplierId === null ? 'supplier-row-all-overdue' : `supplier-overdue-${r.supplierId}`;
    await expect(table.getByTestId(overdue), `${r.supplierName}: overdue, not yet delivered`).toHaveText(count(r.overdueShipments));
  }
  await expect(table.getByTestId('supplier-row-all-late-in-ten')).toHaveText(`${list!.allLateInTen} in 10 late`);
  const meaning = dialog.getByTestId('supplier-list-meanings').locator('dt').first();
  await expect(meaning).toHaveText('Late against the promised date');
  await expect(meaning.locator('xpath=following-sibling::dd[1]')).toHaveText(
    'delivered after the date the supplier promised to deliver.',
  );
  await expect(dialog.getByTestId('supplier-list-foot')).toContainText('Each delivery is judged against the two dates on its own record.');
  // Each figure column's heading sits over its figures, the All suppliers row's too: a single figure (rank, delivered,
  // overdue) centred under its heading, a late count with its bar starting where its heading starts.
  const aligned = await table.evaluate((t) => {
    const box = (node: Node) => {
      const range = document.createRange();
      range.selectNodeContents(node);
      return range.getBoundingClientRect();
    };
    const heads = [...t.querySelectorAll('thead th')].map(box);
    const out: string[] = [];
    for (const tr of t.querySelectorAll('tbody tr')) {
      [...tr.querySelectorAll('td')].forEach((td, i) => {
        const name = `${tr.getAttribute('data-testid')} column ${i + 1}`;
        const head = heads[i];
        if (td.classList.contains('sl-num')) {
          const r = box(td);
          if (r.width > 0 && Math.abs(r.left + r.width / 2 - (head.left + head.width / 2)) > 1.5)
            out.push(`${name}: not centred under its heading`);
        } else if (td.classList.contains('sl-fig')) {
          const figure = td.querySelector('.sl-late-figure')!.getBoundingClientRect();
          if (Math.abs(figure.left - head.left) > 1.5) out.push(`${name}: does not start with its heading`);
        }
      });
    }
    return out;
  });
  expect(aligned, 'figures out of line with their headings').toEqual([]);
  await dialog.screenshot({ path: join(out, 'a-73-suppliers.png') });

  // The product's own two figures, beside ours, only where the board's figure carries both of them; else no line.
  const product = dialog.getByTestId('supplier-list-product');
  const onTime = figure('supplier_on_time') as { product?: unknown; secondary?: { product?: unknown } | null };
  if (onTime.product && onTime.secondary?.product) {
    await product.scrollIntoViewIfNeeded();
    await expect(product).toBeInViewport();
    await expect(product).toContainText('Supply Chain Orchestrator');
    await page.screenshot({ path: join(out, 'a-40-supplier-on-time-product.png') });
  } else {
    await expect(product).toHaveCount(0);
  }

  // Each supplier's name opens its record in the same window: the row's figures, then the shipments behind them, which
  // add up to the row pressed. "Back to the ranking" returns to the name, and Escape closes the window.
  const row = list!.rows[0];
  const answered = page.waitForResponse((r) => r.url().endsWith(`/suppliers/${row.supplierId}/deliveries`));
  await table.getByRole('button', { name: `${row.supplierName}: its deliveries`, exact: true }).click();
  const record = (await (await answered).json()) as {
    supplier: typeof row;
    overdue: { shipmentId: string; daysOverdue: number }[];
    deliveries: { shipmentId: string; delivered: string; daysLateRequested: number; daysLateCommitted: number }[];
    deliveriesTotal: number;
  };
  expect(record.supplier, "the record's supplier is the row pressed").toEqual(row);
  expect(
    [
      record.deliveriesTotal,
      record.deliveries.filter((s) => s.daysLateCommitted > 0).length,
      record.deliveries.filter((s) => s.daysLateRequested > 0).length,
      record.overdue.length,
    ],
    "the record's totals: delivered, late against each date, overdue",
  ).toEqual([row.delivered, row.lateCommitted.numerator, row.lateRequested.numerator, row.overdueShipments]);
  await expect(dialog.getByTestId('supplier-record-heading')).toHaveText(row.supplierName);
  await expect(dialog.getByTestId('supplier-record-heading')).toBeFocused();
  await expect(dialog.getByTestId('supplier-record-delivered')).toHaveText(count(row.delivered));
  await expect(dialog.getByTestId('supplier-record-late-promised')).toHaveText(
    `${count(row.lateCommitted.numerator)} (${tenthsPercent(row.lateCommitted.tenths)})`,
  );
  await expect(dialog.getByTestId('supplier-record-late-asked')).toHaveText(
    `${count(row.lateRequested.numerator)} (${tenthsPercent(row.lateRequested.tenths)})`,
  );
  await expect(dialog.getByTestId('supplier-record-overdue')).toHaveText(count(row.overdueShipments));
  const deliveredRows = dialog.getByRole('table', { name: 'Deliveries, newest first' }).locator('tbody tr');
  await expect(deliveredRows, 'one row per delivery listed').toHaveCount(record.deliveries.length);
  await expect(dialog.locator('tbody td[data-label="Against the promised date"][data-late="true"]')).toHaveCount(
    row.lateCommitted.numerator,
  );
  await expect(dialog.locator('tbody td[data-label="Against the date we asked for"][data-late="true"]')).toHaveCount(
    row.lateRequested.numerator,
  );
  await expect(dialog.getByRole('table', { name: 'Overdue, not yet delivered' }).locator('tbody tr')).toHaveCount(row.overdueShipments);
  const longest = record.overdue[0];
  await expect(dialog.getByTestId(`supplier-record-overdue-${longest.shipmentId}`)).toContainText(
    `${longest.daysOverdue} ${longest.daysOverdue === 1 ? 'day' : 'days'}`,
  );
  await expect(deliveredRows.first()).toHaveAttribute('data-testid', `supplier-record-delivery-${record.deliveries[0].shipmentId}`);
  await expect(deliveredRows.first()).toContainText(cellDate(record.deliveries[0].delivered));
  await dialog.screenshot({ path: join(out, 'a-73-supplier-record.png') });
  // The record ends on its own foot: the ranking's foot is not drawn under it.
  await expect(dialog.getByTestId('supplier-list-foot')).toHaveCount(0);
  await dialog.getByTestId('supplier-record-foot').scrollIntoViewIfNeeded();
  await expect(dialog.getByTestId('supplier-record-foot')).toBeInViewport();
  await page.screenshot({ path: join(out, 'a-73-supplier-record-end.png') });
  await dialog.getByTestId('supplier-record-back').click();
  await expect(dialog.getByTestId('supplier-record')).toHaveCount(0);
  await expect(table.getByTestId(`supplier-open-${row.supplierId}`)).toBeFocused();
  await page.keyboard.press('Enter');
  await expect(dialog.getByTestId('supplier-record-heading')).toBeFocused();
  await page.keyboard.press('Escape');
  await expect(dialog).toHaveCount(0);
  await expect(opener).toBeFocused();

  // Opened again, the window shows the ranking; "Close" goes back to the board's address.
  await opener.click();
  await expect(dialog.getByTestId('supplier-list-first-line')).toBeVisible();
  await dialog.getByRole('button', { name: 'Close' }).click();
  await expect(dialog).toHaveCount(0);
  await expect(opener).toBeFocused();
});

// The block "Contest tasks" in the right-hand column at 1280 by 800: Lakeview Supermarket's row and the block are both on
// the first screen, the block always holds its four rows, each row carries the contest's own name for its task, and each
// opens what answers it: the list of late deliveries by supplier, the next lot's own view, the humidity alerts over the
// board and the dashboard. A row with nothing to open yet (no readings, or no dashboard on this instance yet) is no link
// and says so in its second line, as the workspace's answer stands. Only reads.
test('contest tasks', async ({ page }, testInfo) => {
  test.skip(testInfo.project.name === 'phone', 'The block is checked at 1280 by 800.');
  test.setTimeout(180_000);
  const ref = stripReference();
  const demo = ref.extras.demonstrationOrder;
  const runOut = reference().extras.caneRunOut;
  await page.setViewportSize({ width: 1280, height: 800 });

  await expectProductLoopDone(page.request);
  const { workspace, figure } = await openBoard(page);
  expect(workspace.startOrderId, 'the order to start at').toBe(demo.orderId);
  const list = figure('supplier_on_time').bySupplier;
  expect(list, 'the list on the figure supplier_on_time').not.toBeNull();

  const row = page.getByRole('table', { name: 'Orders' }).getByTestId(`order-row-${demo.position}`);
  const tasks = page.getByRole('navigation', { name: 'Contest tasks' });
  const task = (id: 'suppliers' | 'next-lot' | 'humidity' | 'dashboard') => tasks.getByTestId(`contest-task-${id}`);
  const firstScreen = async (after: string) => {
    await expect(row, `Lakeview Supermarket's row on the first screen ${after}`).toBeInViewport({ timeout: 30_000 });
    await expect(tasks, `the block on the first screen ${after}`).toBeInViewport();
  };
  const backToBoard = async () => {
    await page.goto(pagePath);
    await firstScreen('back on the board');
  };
  await firstScreen('on opening');

  // The four rows are always there, in the contest's order. A row is a link where its task has something to open; a row
  // with nothing to open yet is plain text whose second line says why, as the answers the page reads stand: the
  // humidity row while the workspace gives no readings, the dashboard's row while an installation gives no dashboard
  // address, or on the demo when the page carries no picture of it.
  const ids = ['suppliers', 'next-lot', 'humidity', 'dashboard'] as const;
  const rows = tasks.getByRole('listitem');
  await expect(rows, 'four rows').toHaveCount(4);
  for (const [i, id] of ids.entries()) await expect(rows.nth(i).getByTestId(`contest-task-${id}`), `row ${i + 1}`).toHaveCount(1);
  const asLink = (id: (typeof ids)[number]) => tasks.getByRole('link').and(task(id));
  const second = (id: (typeof ids)[number]) => task(id).getByTestId(`contest-task-${id}-figure`);
  const readWorkspace = async () => {
    const answer = await page.request.get('api/v1/workspace');
    expect(answer.status(), 'the workspace route answers').toBe(200);
    return answer.json();
  };

  // Humidity alerts: a link with the readings' figure once the workspace gives readings, else "no readings yet". The
  // page reads an installation's workspace again while it has none, so the row is held to the answer of the moment.
  const humidityRow = async () => {
    let shown = '';
    await expect
      .poll(
        async () => {
          const w = await readWorkspace();
          const none = !w.humidity || w.humidity.freshness === 'none';
          const linked = (await asLink('humidity').count()) === 1;
          shown = (await second('humidity').allTextContents()).join('').trim();
          if (none) return !linked && shown === TASK_SECOND_LINE.noReadingsYet;
          return linked && shown !== '' && shown !== TASK_SECOND_LINE.noReadingsYet;
        },
        { message: "the humidity row's second line agrees with the workspace's readings", timeout: 45_000 },
      )
      .toBe(true);
    return shown !== TASK_SECOND_LINE.noReadingsYet;
  };

  // Dashboard: a link to the product's dashboard where the workspace gives its address ("IRIS BI, opens a sign-in
  // page", held here: the row says before the press that a sign-in page comes first); on the demo the
  // picture where the page carries it ("IRIS BI, picture"), else plain words saying it is not in the demo; on an
  // installation without the address yet, plain "ready in a minute".
  const dashboardRow = async (): Promise<string | null> => {
    let address: string | null = null;
    await expect
      .poll(
        async () => {
          const w = await readWorkspace();
          address = w.links.biDashboard ?? null;
          const linked = (await asLink('dashboard').count()) === 1;
          const shown = (await second('dashboard').allTextContents()).join('').trim();
          // Where the workspace gives the dashboard's read-only sign-in, it is folded under the row until "Show the
          // sign-in" is pressed.
          const given = (w as { dashboardSignIn?: { userName: string; password: string } }).dashboardSignIn;
          const toggle = tasks.getByRole('button', { name: FIRST_SCREEN_CONTROLS.showSignIn });
          if (given && (await toggle.count()) === 1) await toggle.click();
          // The product's dashboard asks for its own sign-in: the line under the row says which account.
          const signIn = (await tasks.getByTestId('contest-task-dashboard-sign-in').allTextContents()).join('').trim();
          // Where the workspace gives the dashboard's read-only sign-in, the line names the user and keeps the password
          // hidden until Show; otherwise it says where the password is found.
          const lineHolds = given
            ? signIn.startsWith(viewerSignInWith(given.userName)) && !signIn.includes(given.password)
            : signIn === SIGN_IN.viewer;
          // Where the workspace names the read-only user, the row's second line names it too.
          if (address) return linked && shown === (given ? FIRST_LINES.dashboardSignInAs(given.userName) : DASHBOARD_BI) && lineHolds;
          if (signIn !== '') return false;
          if (w.mode === 'demo')
            return linked ? shown === TASK_SECOND_LINE.dashboardPicture : shown === TASK_SECOND_LINE.dashboardOnAnInstall;
          return !linked && shown === TASK_SECOND_LINE.dashboardBeingBuilt;
        },
        { message: "the dashboard row's second line agrees with the workspace", timeout: 45_000 },
      )
      .toBe(true);
    return address;
  };

  // Each row: the task's name, then one figure or what the task answers; the suppliers' second line is empty until the
  // board's figure arrives, then the figure.
  await expect(asLink('suppliers')).toHaveCount(1);
  await expect(asLink('next-lot')).toHaveCount(1);
  await expect(task('suppliers')).toContainText('Late deliveries by supplier');
  await expect(task('suppliers').getByTestId('contest-task-suppliers-figure')).toHaveText(
    `${tenthsPercent(list!.all.lateCommitted.tenths)} late against the promised date`,
  );
  await expect(task('next-lot')).toContainText('Next lot to use');
  await expect(task('next-lot').getByTestId('contest-task-next-lot-figure')).toHaveText(await nextLotFigure(page.request, workspace));
  await expect(task('humidity')).toContainText('Humidity alerts');
  await expect(task('dashboard')).toContainText('Dashboard');
  const withReadings = await humidityRow();
  await dashboardRow();

  // Late deliveries by supplier: the list over the board, its heading focused, its first line from the all-suppliers row.
  await task('suppliers').click();
  await expect(page).toHaveURL(/#\/suppliers$/);
  const suppliers = page.getByRole('dialog', { name: 'Late deliveries by supplier' });
  await expect(suppliers).toBeVisible();
  await expect(suppliers.getByTestId('supplier-list-heading')).toBeFocused();
  const worst = list!.rows[0];
  await expect(suppliers.getByTestId('supplier-list-first-line')).toHaveText(
    `${tenthsPercent(list!.all.lateCommitted.tenths)} of deliveries arrived after the supplier's promised date.` +
      (!worst
        ? ''
        : worst.lateRequested.tenths === null
          ? ` Most often late: ${worst.supplierName}, ${tenthsPercent(worst.lateCommitted.tenths)}.`
          : ` Most often late: ${worst.supplierName}, ${tenthsPercent(worst.lateCommitted.tenths)} after the date it promised, ` +
            `${tenthsPercent(worst.lateRequested.tenths)} after the date we asked for.`),
  );
  // Its one Close is at the top, in the title bar, before its first line; its last line names where the figures come from.
  const suppliersClose = suppliers.getByRole('button', { name: 'Close' });
  const closeBox = (await suppliersClose.boundingBox())!;
  expect(closeBox.y, 'Close above the first line').toBeLessThan((await suppliers.getByTestId('supplier-list-first-line').boundingBox())!.y);
  await expectCloseAtLeast44(suppliersClose);
  await expect(suppliers.getByTestId('supplier-list-sources')).toContainText(
    'two Business KPIs, ContrastSupplierOnTimeCommitted and ContrastSupplierOnTimeRequested, on its cube SupplyShipmentCube.',
  );
  await suppliersClose.click();
  await expect(suppliers).toHaveCount(0);
  await backToBoard();

  // Next lot to use: its own view over the board, its heading focused, opened on the workspace's own next-lot example
  // (gingerbread cookies, which no open shortage names), one unit on the planning date.
  await task('next-lot').click();
  await expect(page).toHaveURL(/#\/next-lot(\?.*)?$/);
  const nextLot = page.getByRole('dialog', { name: 'Next lot to use' });
  await expect(nextLot).toBeVisible({ timeout: 30_000 });
  await expect(nextLot.getByTestId('next-lot-heading')).toBeFocused();
  const request = nextLot.getByTestId('next-lot-request');
  await expect(request).toHaveText(new RegExp(`^.+ · 1 unit · ship ${escape(cellDate(reference().board.planningDate))}$`), { timeout: 30_000 });
  const shortName = reference().board.parts.find((p) => p.part === runOut.partId)!.name;
  await expect(request, 'not an ingredient an open shortage names').not.toContainText(shortName);
  await expect(nextLot.getByTestId('next-lot-line')).toBeVisible();
  const nextLotClose = nextLot.getByRole('button', { name: 'Close' });
  expect((await nextLotClose.boundingBox())!.y, 'Close above the answer').toBeLessThan((await request.boundingBox())!.y);
  await expectCloseAtLeast44(nextLotClose);
  await nextLotClose.click();
  await expect(nextLot).toHaveCount(0);

  // For the short ingredient, the view says how its free units agree with the board's run-out line.
  await page.goto(`${pagePath}#/next-lot?part=${encodeURIComponent(runOut.partId)}&quantity=1`);
  await expect(nextLot.getByTestId('next-lot-request')).toContainText(shortName, { timeout: 30_000 });
  await expect(nextLot.getByTestId('next-lot-free-means')).toHaveText(
    new RegExp(
      `^Free means not reserved by a release\\. Today's plan uses all ${count(runOut.usableUnits)} usable .+ ` +
        `by queue position ${count(runOut.runOutPosition)}; later orders that need them are short\\.$`,
    ),
  );
  await backToBoard();

  // Humidity alerts, where the row opens it: the dialog over the board, its heading focused, its first line the readings
  // in one sentence.
  if (withReadings) {
    await task('humidity').click();
    await expect(page).toHaveURL(/#\/humidity$/);
    const humidity = page.getByRole('dialog', { name: 'Humidity alerts' });
    await expect(humidity).toBeVisible({ timeout: 30_000 });
    await expect(humidity.getByTestId('humidity-heading')).toBeFocused();
    await expect(humidity.getByTestId('humidity-first-line')).toContainText(/^(Humidity alert|No humidity alert): /, { timeout: 30_000 });
    const humidityClose = humidity.getByRole('button', { name: 'Close' });
    expect((await humidityClose.boundingBox())!.y, 'Close above the first line').toBeLessThan(
      (await humidity.getByTestId('humidity-first-line').boundingBox())!.y,
    );
    await expectCloseAtLeast44(humidityClose);
    await humidityClose.click();
    await expect(humidity).toHaveCount(0);
    await backToBoard();
  }

  // Dashboard, where the row opens it: on an installation the product's dashboard in a new tab; on the demo the picture,
  // which says it is one. The row is read again first, as the workspace stands now.
  const biDashboard = await dashboardRow();
  if (biDashboard) {
    const [tab] = await Promise.all([page.context().waitForEvent('page'), task('dashboard').click()]);
    await tab.waitForLoadState('domcontentloaded');
    expect(new URL(tab.url()).pathname, 'the dashboard opened in a new tab').toBe(new URL(biDashboard, page.url()).pathname);
    await tab.close();
  } else if ((await asLink('dashboard').count()) === 1) {
    await task('dashboard').click();
    await expect(page).toHaveURL(/#\/dashboard$/);
    const picture = page.getByRole('dialog', { name: 'Picture of the IRIS BI dashboard' });
    await expect(picture).toBeVisible();
    await expect(picture).toContainText('Picture of the dashboard; install to open it');
  }
});

// The board's spreadsheet tools, on a first start: a due box is the tab it looks like (pressed, it shows its group and
// says so); a tab not read whole says how much of it is shown and reads the rest in one press; the search finds a store's
// orders and the state filter keeps one state, each counting what it finds of the tab's orders. It only reads.
test('finds', async ({ page }, testInfo) => {
  test.skip(testInfo.project.name === 'phone', 'The board is checked at desktop width.');
  test.setTimeout(90_000);
  const ref = reference();
  await expectProductLoopDone(page.request);
  const answered = boardAnswer(page, 'due_now');
  await page.goto(pagePath);
  const body = await (await answered).json();
  const orders = page.getByRole('region', { name: 'Orders' });
  const tabs = orders.getByRole('tablist', { name: 'Board tabs' });

  // The Later box: pressed, it shows the Later tab, and it alone is marked as pressed.
  await orders.getByTestId('due-card-later').click();
  await expect(tabs.getByRole('tab', { name: 'Later' })).toHaveAttribute('aria-selected', 'true');
  await expect(orders.getByTestId('due-card-later')).toHaveAttribute('aria-pressed', 'true');
  await expect(orders.getByTestId('due-card-due_now')).toHaveAttribute('aria-pressed', 'false');

  // Not read whole, the tab says so, and one press reads the rest.
  const later = body.tabs.later as number;
  const shownOf = orders.getByTestId('board-shown-of');
  await expect(shownOf).toContainText(new RegExp(`^Showing [\\d,]+ of ${escape(count(later))} orders\\.`));
  await shownOf.getByRole('button', { name: /^Show the other [\d,]+$/ }).click();
  await expect(shownOf).toHaveCount(0, { timeout: 30_000 });

  // The state filter: only the orders whose stock expires too soon, as many as the reference counts in Later.
  const lasting = ref.extras.fridayStatesByDueGroup.later.no_lasting_stock.orders;
  await orders.getByRole('combobox', { name: 'Show orders in state' }).selectOption('no_lasting_stock');
  await expect(orders.getByTestId('board-find-line')).toHaveText(`${count(lasting)} of ${count(later)} orders match.`, { timeout: 30_000 });
  const rows = orders.getByRole('table', { name: 'Orders' }).locator('tr[data-order-id]');
  await expect(rows).toHaveCount(lasting);

  // The search by store's name, on the due now tab: every row it keeps is that store's.
  await orders.getByRole('button', { name: 'Clear the search' }).click();
  await orders.getByTestId('due-card-due_now').click();
  await orders.getByRole('searchbox', { name: "Search by store's name" }).fill('Lakeview');
  await expect(orders.getByTestId('board-find-line')).toHaveText(/^[\d,]+ of [\d,]+ orders match\.$/, { timeout: 30_000 });
  const found = await rows.count();
  expect(found, 'orders of Lakeview Supermarket due now').toBeGreaterThan(0);
  for (const row of await rows.all()) await expect(row).toContainText('Lakeview Supermarket');
});

/**
 * The next lot's row as the page draws it from the board's answer: the lot GET /lots/next names first for one unit of
 * the workspace's example ingredient (links.lotApiExample), "Lot" and its first eight characters, then its expiry;
 * "No lot" where none may ship; the row's words where the workspace names no example.
 */
async function nextLotFigure(request: APIRequestContext, workspace: { links: { lotApiExample: string } }): Promise<string> {
  const part = new URL(workspace.links.lotApiExample || 'http://x/', 'http://x').searchParams.get('part');
  if (!part) return TASK_SECOND_LINE.nextLot;
  const answer = await request.get(`api/v1/lots/next?part=${encodeURIComponent(part)}&quantity=1`);
  expect(answer.status(), 'GET /lots/next for the example ingredient answers').toBe(200);
  const lot = (await answer.json()).lot as { lotId: string; expiry: string } | null;
  return lot
    ? `${TASK_ANSWERS.lotNamed(lot.lotId)}, ${TASK_ANSWERS.expiresOn(lot.expiry)}`
    : `${TASK_ANSWERS.noLot} ${TASK_ANSWERS.mayStillShip}`;
}
