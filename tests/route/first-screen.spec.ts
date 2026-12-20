import { test, expect, type APIRequestContext, type Browser, type Locator, type Page, type Request, type TestInfo } from '@playwright/test';
import {
  BOARD_ACTION,
  BOARD_TAIL,
  FIRST_LINES,
  OPEN_TO_ANALYSE,
  PAGE_SENTENCES,
  TRY_AGAIN,
  TWO_DELIVERIES,
  boardDecidedPattern,
  cellDate,
  shortDate,
  unitsName,
} from './page-words';
import { candyCanesEpisode } from './shortages';

// The first screen a judge meets, on either install route, through the real gateway. The page's own files must all load
// from the page's own address with nothing fetched from anywhere else; the candy-cane shortage line, which says what is
// short, must be on the first screen; the regions must come in the page's order of Shortages, Release, Orders; the
// order rows and one short order's reason must be on the page; and the block "Contest tasks" must show its four rows on
// the first screen. A redirect the page follows counts as the answer it ends in. Requests to any other address are
// refused here and listed, so a page that needs the outside network fails this check instead of passing on a connected
// machine. Under the shortage line, a second line weighs the shortage's deliveries: where two have their effect
// worked out, the one the rules recommend first and then the late one, each with what it would make ready, the ready
// orders it would cost and the net; else the one shipment in the same form. Its figures are taken from the shortage
// answer the page read, and it is one line at 1280 wide; above the table, ready and the queue are defined on one line. The
// shortage's first line is followed from the state the page opens in (on a first start, the issue being raised, then
// analysed) until it settles (awaiting a decision, failed or decided): in every state it shows, it reads the page's own
// words for that state, with the action the rules put first where it would say "Decision needed.", and stays on one
// line at 1280 wide. From the first paint of the board's frame until those lines settle the table does not move, and
// both lines are one line, at 1280 by 800, 1366 by 768 and 1536 by 864; on a phone the Release region's button stays on
// the first screen. The order the page highlights is whole on the first screen with its "Why not?" at 1280 by
// 800, 1366 by 768 and 1536 by 864, and the facts of the header's rules line keep their places when the tour's button
// loses its mark. At those three sizes the board's table also fits its box with no line about scrolling sideways, and
// the header's rules keep two rows once the Workflow entry shows its count, its word beside it. The header keeps its
// height from its first paint (and at 1920 by 1080), "Start here" opens its order's window, and the page makes no
// call before the headline shows that it did not make before. The spec runs in Chromium, Firefox and WebKit (projects
// of playwright.config.ts). It changes nothing on the fixture.

// The page's address on the install route under test. The Docker route serves the page at /contrast/; the run that
// checks the IPM route sets CONTRAST_PAGE_PATH=/contrast/index.html, the page's address on that route.
const pagePath = process.env.CONTRAST_PAGE_PATH || '/contrast/';

// The candy canes' shortage, read from the shortages route before each test (./shortages.ts says why).
let episodeId = '';
const CANDY_CANES = 'PART001';

test.beforeEach(async ({ request }) => {
  episodeId = await candyCanesEpisode(request);
});

const regionOrder = ['Shortages', 'Release', 'Orders'];
// The block "Contest tasks": its rows in the contest's order, each with the contest's own name for its task.
const contestTasks: [string, string][] = [
  ['suppliers', 'Late deliveries by supplier'],
  ['next-lot', 'Next lot to use'],
  ['humidity', 'Humidity alerts'],
  ['dashboard', 'Dashboard'],
];
const count = (n: number) => n.toLocaleString('en-GB');

interface Inbound {
  shipmentId: string;
  pastCommitted: boolean;
  eta: string;
  lines: { partId: string; quantity: number }[];
  whatItFrees: {
    computed: boolean;
    ordersGained: number | null;
    ordersLost: number | null;
    gainedDueNow?: number | null;
    lostOrders?: { orders: { dueGroup: string }[]; more: number } | null;
  };
}

interface Option {
  optionId: string;
  legal: boolean;
  shipmentId: string | null;
  sentence: string;
}

// The shortage route's answer, as far as the board's two lines read it.
interface Detail {
  context: { planningDate: string };
  shortage: ShortageItem & {
    partId: string;
    partName: string;
    decisionIssue: { state: string; chosen: unknown; options: Option[] } | null;
  };
  evidence: { rulesPick: string | null; inbound: Inbound[] };
}

// The option the board leads with and its shipment: the decision in force, else the rules' pick.
function leadOf(d: Detail): { option: Option; decided: boolean; ship: Inbound | null } | null {
  const options = d.shortage.decisionIssue?.options ?? [];
  const decided = d.shortage.actionOutstanding ? options.find((o) => o.optionId === d.shortage.actionOutstanding!.optionId) : undefined;
  const option = decided ?? options.find((o) => o.optionId === d.evidence.rulesPick);
  if (!option) return null;
  return { option, decided: !!decided, ship: d.evidence.inbound.find((x) => x.shipmentId === option.shipmentId) ?? null };
}

const quantityOf = (d: Detail, ship: Inbound) =>
  ship.lines.filter((l) => l.partId === d.shortage.partId).reduce((n, l) => n + l.quantity, 0);

// A date inside a sentence: no year within the planning date's week (Monday to Sunday), else with it.
function sentenceDate(value: string, planningDate: string): string {
  const day = (v: string) => Date.UTC(+v.slice(0, 4), +v.slice(5, 7) - 1, +v.slice(8, 10)) / 86_400_000;
  const p = day(planningDate);
  const monday = p - ((p + 3) % 7);
  const v = day(value);
  return v >= monday && v <= monday + 6 ? shortDate(value) : cellDate(value);
}

// The action the board's line names in place of "Decision needed.", worked out from the answer as the page does: only
// while the shortage waits for a decision and the rules' pick can be chosen; null otherwise.
function actionOf(d: Detail): string | null {
  const issue = d.shortage.decisionIssue;
  if (d.shortage.state !== 'decision_required' || !issue || issue.state === 'decided' || issue.state === 'deciding') return null;
  const lead = leadOf(d);
  if (!lead || lead.decided || !lead.option.legal) return null;
  if (lead.option.optionId === 'hold_review' || !lead.ship) return lead.option.sentence;
  const n = quantityOf(d, lead.ship);
  const what = `${count(n)} ${n === 1 && unitsName(d.shortage.partName) === 'packs' ? 'pack' : unitsName(d.shortage.partName)}`;
  const day = d.context.planningDate;
  const name = lead.ship.pastCommitted
    ? BOARD_ACTION.late(what)
    : lead.ship.eta.slice(0, 10) === day
      ? BOARD_ACTION.today(what)
      : `the ${what} expected ${sentenceDate(lead.ship.eta, day)}`;
  return lead.option.optionId === 'chase_supplier' ? BOARD_ACTION.chaseSupplierAbout(name) : BOARD_ACTION.askDockAbout(name);
}

// The line opens on the act: the action with its ingredient ("Ask the dock about today's 117 packs of candy canes."),
// then, where the act's shipment makes every order due now that the shortage blocks ready and none of them short, "They
// clear all 3 orders due now."; else the action alone, then the orders blocked. These words are the page's own, held
// here. Null where the line names no action.
const partWords = (d: Detail) => d.shortage.partName.replace(/\s*\([^)]*\)\s*$/, '').toLowerCase();
function actFirstForms(d: Detail): string[] | null {
  const action = actionOf(d);
  if (!action) return null;
  const lead = leadOf(d)!;
  const ship = lead.option.optionId === 'hold_review' ? null : lead.ship;
  const forms: string[] = [];
  if (ship) {
    const b = d.shortage.figures.blockedOrders;
    const due = b.overdue + b.today;
    const e = ship.whatItFrees;
    const lostDueNow =
      e.ordersLost === 0 ? 0 : e.lostOrders && e.lostOrders.more === 0 ? e.lostOrders.orders.filter((o) => o.dueGroup === 'overdue' || o.dueGroup === 'today').length : null;
    if (e.computed && due > 0 && (e.gainedDueNow ?? -1) >= due && lostDueNow === 0) {
      const named = action.replace(/\.$/, ` of ${partWords(d)}.`);
      const single = quantityOf(d, ship) === 1;
      forms.push(`${named} ${single ? 'It clears' : 'They clear'} ${due === 1 ? 'the order due now' : `all ${count(due)} orders due now`}.`);
    }
  }
  forms.push(`${action} ${firstSentence(d.shortage)}`);
  return forms;
}

const signed = (n: number) => (n > 0 ? `+${count(n)}` : n < 0 ? `-${count(-n)}` : '0');
const effectOf = (ship: Inbound | null | undefined) => {
  const e = ship?.whatItFrees;
  return e && e.computed && e.ordersGained !== null && e.ordersLost !== null ? { gained: e.ordersGained, lost: e.ordersLost } : null;
};

// The second line under a shortage on the board, from the shortage answer, in its two forms of words (the longer first):
// what each delivery frees and the ready orders it loses, with no net. Where two deliveries have their effect worked
// out, the one the board leads with (the rules' pick, or the decision in force), then the shipment the view weighs first
// (the first past its promised date, else the first expected); else that one shipment alone; none where no shipment is
// expected or its effect was not worked out. At a desk's width the page shows one of these two forms, on one line.
function tradeLine(d: Detail): string[] | null {
  const inbound = d.evidence.inbound;
  const ship = inbound.find((x) => x.pastCommitted) ?? inbound[0];
  if (!ship) return null;
  const lead = leadOf(d);
  const name = (x: Inbound, units: boolean) => {
    const n = quantityOf(d, x);
    const what = units ? `${count(n)} ${n === 1 && unitsName(d.shortage.partName) === 'packs' ? 'pack' : unitsName(d.shortage.partName)}` : count(n);
    if (x.pastCommitted) return FIRST_LINES.late(what);
    if (x.eta.slice(0, 10) === d.context.planningDate) return FIRST_LINES.today(what);
    return FIRST_LINES.expected(what, sentenceDate(x.eta, d.context.planningDate));
  };
  const sentence = (x: Inbound, e: { gained: number; lost: number }, o: { units: boolean; noun: boolean; short: boolean }) =>
    `${name(x, o.units)} ${FIRST_LINES.frees(quantityOf(d, x), e.gained, o.noun)}, ${FIRST_LINES.lost(e.lost, o.short)}.`;
  const a = effectOf(lead?.ship);
  const b = effectOf(ship);
  if (lead?.ship && a && b && lead.ship.shipmentId !== ship.shipmentId)
    return [false, true].map(
      (short) =>
        `${sentence(lead.ship!, a, { units: !short, noun: true, short })} ${sentence(ship, b, { units: false, noun: false, short })}`,
    );
  return b
    ? [sentence(ship, b, { units: true, noun: true, short: false }), sentence(ship, b, { units: false, noun: true, short: true })]
    : null;
}

const escape = (s: string) => s.replace(/[.*+?^${}()|[\]\\]/g, '\\$&');

interface ShortageItem {
  state: 'decision_required' | 'action_outstanding' | 'resolved';
  figures: { blockedOrders: { overdue: number; today: number; total: number } };
  decisionIssue: { state: string; chosen: unknown } | null;
  actionOutstanding: { optionId: string } | null;
}

// The first sentence of the shortage's line: the orders due now that it blocks, or all it blocks when none is due now.
function firstSentence(s: ShortageItem): string {
  const b = s.figures.blockedOrders;
  const due = b.overdue + b.today;
  return due === 0
    ? `Candy canes short: ${count(b.total)} orders blocked.`
    : `Candy canes short: ${count(due)} ${due === 1 ? 'order' : 'orders'} due now blocked.`;
}

// The shortage's whole first line on the board in the state the shortage route gives, with the tail the page keeps
// short for that state; null for a resolved shortage, whose line is not checked here. Where the line would say
// "Decision needed.", it names the action the rules put first instead, worked out from the same answer.
function boardLine(d: Detail): RegExp | null {
  const s = d.shortage;
  const first = escape(firstSentence(s));
  const is = (tail: string) => new RegExp(`^${first} ${escape(tail)}$`);
  if (s.state === 'resolved') return null;
  // A decision the product has not confirmed reads as kept, not decided, though its action is outstanding.
  // A decision in force is the act: it opens the line, the orders blocked after it.
  if (s.state === 'action_outstanding' && s.decisionIssue?.state !== 'failed') {
    return s.actionOutstanding
      ? new RegExp(`^${boardDecidedPattern(s.actionOutstanding.optionId)} ${first}$`)
      : is(BOARD_TAIL.stillShort);
  }
  switch (s.decisionIssue?.state) {
    case 'raising':
      return is(BOARD_TAIL.raising);
    case 'analysing':
      return is(BOARD_TAIL.analysing);
    case 'failed':
      return is(s.decisionIssue.chosen ? BOARD_TAIL.choiceKept : BOARD_TAIL.failed);
    case undefined: {
      const dueNow = s.figures.blockedOrders.overdue + s.figures.blockedOrders.today > 0;
      return is(`${dueNow ? BOARD_TAIL.decisionNeeded : BOARD_TAIL.decideLater} ${OPEN_TO_ANALYSE}`);
    }
    default: {
      const forms = actFirstForms(d);
      const blocksDueNow = s.figures.blockedOrders.overdue + s.figures.blockedOrders.today > 0;
      return forms
        ? new RegExp(`^(${forms.map(escape).join('|')})$`)
        : is(blocksDueNow ? BOARD_TAIL.decisionNeeded : BOARD_TAIL.decideLater);
    }
  }
}

// Every form the line may take while the shortage is open, whatever state the page last read: the orders blocked, then
// a tail of its own or nothing while the action is on its way; or the act first (an action or a decision in force),
// then what its shipment clears or the orders blocked.
const blockedSentence = 'Candy canes short: [\\d,]+ (orders? due now|orders) blocked\\.';
const actPattern = [
  `${escape(BOARD_ACTION.askDockAbout('X')).replace('X', '.+')}`,
  `${escape(BOARD_ACTION.chaseSupplierAbout('X')).replace('X', '.+')}`,
  'Hold .+\\.',
].join('|');
const anyOpenLine = new RegExp(
  `^(${blockedSentence}( (${[
    ...Object.values(BOARD_TAIL).map(escape),
    escape(FIRST_LINES.readingAction),
    escape(`${BOARD_TAIL.decisionNeeded} ${OPEN_TO_ANALYSE}`),
    escape(`${BOARD_TAIL.decideLater} ${OPEN_TO_ANALYSE}`),
  ].join('|')}))?|(${actPattern}) ((They clear|It clears) (all [\\d,]+ orders|the order) due now\\.|${blockedSentence})|${boardDecidedPattern()} ${blockedSentence})$`,
);

// The number of lines the shortage's first line takes on the screen.
const linesOf = (line: Locator) =>
  line.evaluate((el) => new Set(Array.from(el.getClientRects(), (r) => Math.round(r.top))).size);

// The number of lines a block's text takes on the screen.
const textLines = (box: Locator) =>
  box.evaluate((el) => {
    const range = document.createRange();
    range.selectNodeContents(el);
    return new Set(Array.from(range.getClientRects(), (r) => Math.round(r.top))).size;
  });

// Follows the shortage's first line on the board until the issue is past being raised and analysed. Each time the line
// is read it must be one of the open forms and on one line (what it was otherwise is kept and fails the check at the
// end, so a passing moment is not missed); the follow ends when the line equals the form of the state the shortage route
// gives at that moment and that state is a settled one. A failed analysis or a kept choice shows "Try again" beside the
// line. Returns the issue states seen on the page, in order.
async function followBoardLine(page: Page, line: Locator): Promise<string[]> {
  const seen: string[] = [];
  const wrong: string[] = [];
  await expect
    .poll(
      async () => {
        const answer = await page.request.get(`api/v1/shortages/${episodeId}`);
        expect(answer.status(), 'the shortage route answers').toBe(200);
        const d: Detail = await answer.json();
        const s = d.shortage;
        const text = ((await line.textContent()) ?? '').trim();
        const form = boardLine(d);
        if (!form) return 'resolved';
        if (!anyOpenLine.test(text)) wrong.push(`not an open form: "${text}"`);
        const lines = await linesOf(line);
        if (lines !== 1) wrong.push(`on ${lines} lines: "${text}"`);
        if (!form.test(text)) return `waiting: the page shows "${text}"`;
        const state = s.state === 'action_outstanding' ? 'decided' : (s.decisionIssue?.state ?? 'not raised');
        if (seen[seen.length - 1] !== state) seen.push(state);
        return state === 'raising' || state === 'analysing' ? `still ${state}` : 'settled';
      },
      { message: "the shortage's line on the board, followed until its issue settles", timeout: 200_000, intervals: [1_000] },
    )
    .toMatch(/^(settled|resolved)$/);
  expect(wrong, "the shortage's line on the board as it was read").toEqual([]);
  if (seen.at(-1) === 'failed') {
    await expect(page.getByTestId(`shortage-${episodeId}`).getByRole('button', { name: TRY_AGAIN })).toBeVisible();
  }
  return seen;
}

// Every install stage is listed by the readiness route, whatever its answer; the first screen is checked only once the
// last stage, product_loop, is done. The fixture has already waited for readiness, so this is a short, bounded check.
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

test('first screen', async ({ page, baseURL }, testInfo) => {
  test.skip(testInfo.project.name === 'phone', 'The first screen is checked at desktop width.');
  // Opening the page and its first reads take seconds; on a first start the analysis of the shortage's issue may take
  // up to two minutes more, which the line is followed through.
  test.setTimeout(300_000);
  expect(baseURL, 'the page address is configured').toBeTruthy();
  const origin = new URL(baseURL as string).origin;

  await expectProductLoopDone(page.request);

  const outside: string[] = [];
  await page.context().route(
    (url) => url.origin !== origin,
    (route) => {
      outside.push(route.request().url());
      return route.abort();
    },
  );
  // The page's own files: the document and everything it loads, other than the application's data calls.
  const files: { url: string; status: number; request: Request }[] = [];
  page.on('response', (r) => {
    const kind = r.request().resourceType();
    if (kind !== 'fetch' && kind !== 'xhr' && new URL(r.url()).origin === origin) {
      files.push({ url: r.url(), status: r.status(), request: r.request() });
    }
  });

  // The answers the page reads for the line under the shortage: the board's first page and the shortage itself.
  const boardRead = page.waitForResponse(
    (r) => {
      const url = new URL(r.url());
      return (
        r.request().method() === 'GET' &&
        url.pathname.endsWith('/api/v1/board') &&
        (url.searchParams.get('tab') ?? 'due_now') === 'due_now' &&
        !url.searchParams.get('cursor')
      );
    },
    { timeout: 30_000 },
  );
  const shortageRead = page.waitForResponse(
    (r) => r.request().method() === 'GET' && new URL(r.url()).pathname.endsWith(`/api/v1/shortages/${episodeId}`),
    { timeout: 30_000 },
  );

  const pageAnswer = await page.goto(pagePath);
  expect(pageAnswer?.status(), 'the page itself answers 200').toBe(200);

  // The shortage line names the part that is short, which is why the orders behind it are not ready, and it is on the
  // first screen without any scrolling. The list shows once the page has started its workspace and read the shortages.
  const shortageLine = page.getByRole('region', { name: 'Shortages' }).getByTestId(`shortage-line-${episodeId}`);
  await expect(shortageLine).toContainText('Candy canes short: ', { timeout: 30_000 });
  await expect(shortageLine).toBeInViewport();

  // In each state it shows, the line reads the page's words for that state, on one line, until the issue settles.
  const seen = await followBoardLine(page, shortageLine);
  testInfo.annotations.push({ type: 'board line states', description: seen.join(', ') || 'resolved' });
  await expect(shortageLine).toBeInViewport();

  // Under it, the trade the shortage's shipment offers, from the answers the page read, also on the first screen.
  await boardRead;
  await shortageRead;
  const trade = page.getByRole('region', { name: 'Shortages' }).getByTestId(`shortage-trade-${episodeId}`);
  // The page reads the shortage again where its first answer is older than the settled line, so the figures are
  // those of the shortage as it stands once the line has settled.
  const shortage: Detail = await (await page.request.get(`api/v1/shortages/${episodeId}`)).json();
  const words = tradeLine(shortage);
  if (shortage.shortage.state === 'resolved') {
    // A resolved shortage weighs no shipment.
    await expect(trade).toHaveCount(0);
  } else if (words) {
    await expect
      .poll(async () => ((await trade.textContent()) ?? '').trim(), { message: 'the line under the shortage in words', timeout: 30_000 })
      .toMatch(new RegExp(`^(${words.map(escape).join('|')})$`));
    testInfo.annotations.push({ type: 'the line under the shortage', description: ((await trade.textContent()) ?? '').trim() });
    // The cost, where there is one, is drawn apart from its verb on, in the short state's colour.
    if (/ lose /.test((await trade.textContent()) ?? '')) {
      const lost = trade.getByTestId('shortage-trade-lost');
      await expect(lost).toHaveAttribute('data-state', 'short');
      await expect(lost).toHaveText(/^lose [\d,]+ ready( orders?)?$/);
    }
    await expect(trade).toBeInViewport();
    expect(await textLines(trade), 'the line under the shortage on one line').toBe(1);
  } else {
    await expect(trade).toHaveText('');
  }

  // Above the table, what ready means and how the queue is ordered, on one line.
  await expect(page.getByTestId('board-definitions')).toHaveText(
    'Ready: at its turn, every ingredient is on the shelf in lots that may still ship. Queue: committed ship date first, then date placed.',
  );

  // The regions come in the page's order of Shortages, Release, Orders, so the keyboard reaches them in the order the
  // screen shows them.
  const headings = (await page.getByRole('heading', { level: 2 }).allTextContents()).map((h) => h.trim());
  expect(headings.filter((h) => regionOrder.includes(h)), "the regions in the page's order").toEqual(regionOrder);

  const orders = page.getByRole('table', { name: 'Orders' });
  const rows = orders.getByRole('row').filter({ has: page.getByRole('cell') });
  // The rows show once the page has read the board.
  await expect(rows.first()).toBeVisible({ timeout: 30_000 });

  // One short order gives its reason in its own row. This is checked on the page, not on the first screen: the board
  // lists the ready orders at the head of the queue first, so the first short row is further down. Once the board folds
  // those leading ready rows away on its first screen, this row is checked to be in view as well.
  const shortWithReason = rows
    .filter({ has: page.getByRole('cell', { name: 'Short', exact: true }) })
    .filter({ has: page.getByRole('cell', { name: 'Candy Canes (12 ct) · taken by earlier orders' }) });
  await expect(shortWithReason.first()).toBeVisible();

  // The block "Contest tasks" in the right-hand column, on the first screen beside the board: its four rows, each with
  // the contest's own name for its task, in the contest's order.
  const tasks = page.getByRole('navigation', { name: 'Contest tasks' });
  await expect(tasks, 'the block "Contest tasks" on the first screen').toBeInViewport();
  const taskRows = tasks.getByRole('listitem');
  await expect(taskRows, 'the rows of "Contest tasks"').toHaveCount(contestTasks.length);
  for (const [i, [id, name]] of contestTasks.entries()) {
    await expect(taskRows.nth(i).getByTestId(`contest-task-${id}`), `row ${i + 1} of "Contest tasks"`).toContainText(name);
  }

  expect(outside, 'requests to any other address').toEqual([]);
  expect(files.some((f) => f.status === 200 && new URL(f.url).pathname.endsWith('.js')), 'a script of the page loaded').toBe(true);
  // A redirect the browser followed is not an answer of its own: the gateway sends /contrast/ on to
  // /contrast/index.html with a 302. It counts as the answer it ends in, which must be 200 like any other file.
  const answers = await Promise.all(
    files.map(async (f) => {
      if (f.status < 300 || f.status > 399 || !f.request.redirectedTo()) return { url: f.url, status: f.status };
      let last = f.request;
      while (last.redirectedTo()) last = last.redirectedTo() as Request;
      const end = await last.response();
      return { url: `${f.url} -> ${last.url()}`, status: end?.status() ?? 0 };
    }),
  );
  expect(answers.filter((f) => f.status !== 200), 'files of the page that did not answer 200').toEqual([]);

  // The words these specs hold for the page are the page's own: each is in the page's script as served.
  const scripts = files.filter((f) => f.status === 200 && new URL(f.url).pathname.endsWith('.js'));
  const source = (await Promise.all(scripts.map(async (f) => (await page.request.get(f.url)).text()))).join('\n');
  expect(PAGE_SENTENCES.filter((w) => !source.includes(w)), "the specs' words missing from the page's script").toEqual([]);
});

// The board folds the ready orders at the head of the queue on its first screen, so an order that is not ready shows
// there with its reason at 1280 by 800, without scrolling by hand. A short row says "Short", a row with no lasting
// stock says so, and its Blocking ingredient cell gives the part and the cause.
test('a not ready order in view', async ({ page }, testInfo) => {
  test.skip(testInfo.project.name === 'phone', 'The first screen is checked at desktop width.');
  // Opening the page and its first reads take seconds; one minute leaves room on a slow machine.
  test.setTimeout(60_000);
  expect(page.viewportSize(), 'the screen size').toEqual({ width: 1280, height: 800 });

  await expectProductLoopDone(page.request);
  await page.goto(pagePath);

  const orders = page.getByRole('table', { name: 'Orders' });
  const rows = orders.getByRole('row').filter({ has: page.getByRole('cell') });
  await expect(rows.first()).toBeVisible({ timeout: 30_000 });

  const because = / · (taken by earlier orders|no free stock|stock expires too soon)/;
  const notReady = rows
    .filter({ has: page.getByRole('cell', { name: /^(Short|Stock expires too soon)\b/ }) })
    .filter({ has: page.getByRole('cell', { name: because }) });
  await expect(notReady.first()).toBeVisible();

  // Some such row, and its reason cell, lie wholly inside the 1280 by 800 screen as the page first draws it.
  const inView = (box: { x: number; y: number; width: number; height: number } | null) =>
    !!box && box.width > 0 && box.height > 0 && box.x >= 0 && box.y >= 0 && box.x + box.width <= 1280 && box.y + box.height <= 800;
  await expect
    .poll(
      async () => {
        for (const row of await notReady.all()) {
          if (inView(await row.boundingBox()) && inView(await row.getByRole('cell', { name: because }).first().boundingBox())) return true;
        }
        return false;
      },
      { message: 'an order that is not ready, with its reason, is on the first screen', timeout: 30_000 },
    )
    .toBe(true);
});

test('keeps the second tour card beside the order window', async ({ page }) => {
  await page.setViewportSize({ width: 1280, height: 900 });
  await page.goto(pagePath);
  await expect(page.getByTestId('board-summary')).toBeVisible();
  await page.getByRole('button', { name: 'Take the tour' }).click();
  const card = page.getByRole('region', { name: 'Tour', exact: true });
  await card.getByRole('button', { name: 'Next', exact: true }).click();
  const window = page.locator('.evidence-window');
  await expect(window).toBeVisible();
  await expect.poll(async () => {
    const a = await card.boundingBox();
    const b = await window.boundingBox();
    return !!a && !!b && (a.x + a.width <= b.x || b.x + b.width <= a.x || a.y + a.height <= b.y || b.y + b.height <= a.y);
  }).toBe(true);
});

// Each tour card's title takes the focus when the card is placed. After a click it shows no ring, on every card alike;
// after a key it shows the ring, so a keyboard user sees where the focus is. Each way runs in a browser of its own, so
// the tour starts afresh.
test("shows the ring around the tour card's title after a key and not after a click", async ({ browser, baseURL }, testInfo) => {
  test.skip(testInfo.project.name === 'phone', 'The keyboard is checked at a desktop width.');
  test.setTimeout(120_000);
  for (const by of ['click', 'key'] as const) {
    const context = await browser.newContext({ baseURL, viewport: { width: 1280, height: 800 } });
    const page = await context.newPage();
    await page.goto(pagePath);
    await expect(page.getByTestId('board-summary')).toBeVisible({ timeout: 30_000 });
    const press = async (control: Locator) => {
      if (by === 'click') return control.click();
      await control.focus();
      await page.keyboard.press('Enter');
    };
    const card = page.getByRole('region', { name: 'Tour', exact: true });
    const title = card.locator('.kit-tour-title');
    const ring = () =>
      title.evaluate((t) => (document.activeElement === t ? getComputedStyle(t).outlineStyle : 'not focused'));
    const expected = by === 'click' ? 'none' : 'solid';
    await press(page.getByRole('button', { name: 'Take the tour' }));
    await expect(title).toHaveText('The board');
    await expect.poll(ring, { message: `the first card's title after a ${by}` }).toBe(expected);
    await press(card.getByRole('button', { name: 'Next', exact: true }));
    await expect(title).toHaveText("What Lakeview Supermarket's order needs");
    await expect.poll(ring, { message: `the second card's title after a ${by}` }).toBe(expected);
    await context.close();
  }
});

test('opens the board at its top with the starting order selected and no window', async ({ page }) => {
  await page.setViewportSize({ width: 1280, height: 900 });
  await page.goto(pagePath);
  // The starting order is marked on the board; the address stays the board's own, as nothing but the board is shown.
  await expect(page.locator('tr[aria-selected="true"]').getByTestId('start-here')).toHaveCount(1, { timeout: 30_000 });
  expect(new URL(page.url()).hash).toMatch(/^(#\/?)?$/);
  await expect(page.locator('.evidence-window')).toHaveCount(0);
  expect(await page.evaluate(() => window.scrollY)).toBe(0);
  // The tab holds the starting order, so the ready orders from queue 1 are one fold at the table's top.
  await expect(page.locator('[data-testid^="fold-1-"]')).toBeInViewport();
  await expect(page.getByTestId('start-here')).toBeInViewport();
});

// The order the page highlights on a first visit (the one "Start here" marks, Lakeview Supermarket's on the Friday
// data), with its "Why not?", lies wholly inside the first screen as the page first draws it: at 1280 by 800, and on
// the laptops most judges use, 1366 by 768 and 1536 by 864 (a 1920 by 1080 screen at Windows' usual 125%).
test("keeps the highlighted order and its Why not? whole on the first screen at 1280, 1366 and 1536 wide", async ({
  browser,
  baseURL,
  request,
}, testInfo) => {
  test.skip(testInfo.project.name === 'phone', 'The first screen is checked at desktop widths.');
  test.setTimeout(120_000);
  await expectProductLoopDone(request);
  for (const [width, height] of [
    [1280, 800],
    [1366, 768],
    [1536, 864],
  ]) {
    const context = await browser.newContext({ baseURL, viewport: { width, height } });
    const page = await context.newPage();
    const workspace = await (await page.request.get('api/v1/workspace')).json();
    await page.goto(pagePath);
    const row = page.locator(`tr[data-order-id="${workspace.startOrderId}"]`);
    const why = row.getByRole('button', { name: 'Why not?' });
    await expect(why).toBeVisible({ timeout: 30_000 });
    const inView = (box: { x: number; y: number; width: number; height: number } | null) =>
      !!box && box.width > 0 && box.y >= 0 && box.x >= 0 && box.x + box.width <= width && box.y + box.height <= height;
    await expect
      .poll(async () => inView(await row.boundingBox()) && inView(await why.boundingBox()), {
        message: `the highlighted order's row and its Why not? whole at ${width} by ${height}`,
        timeout: 15_000,
      })
      .toBe(true);
    await context.close();
  }
});

// The header does not rearrange itself when the tour's button changes size: on a first visit the button has "Hide"
// beside it; once the tour starts it goes, and every fact of the rules line stays where it was.
test("keeps the header's facts in place when the tour's button loses its mark", async ({ browser, baseURL }, testInfo) => {
  test.skip(testInfo.project.name === 'phone', 'The header is checked at desktop widths.');
  test.setTimeout(120_000);
  for (const [width, height] of [
    [1280, 800],
    [1366, 768],
    [1536, 864],
  ]) {
    const context = await browser.newContext({ baseURL, viewport: { width, height } });
    const page = await context.newPage();
    await page.goto(pagePath);
    const facts = page.getByTestId('header-rules').locator('.header-rule');
    await expect(facts.first()).toBeVisible({ timeout: 30_000 });
    await expect(page.getByTestId('header-tour-dismiss')).toBeVisible();
    const places = () =>
      facts.evaluateAll((all) =>
        all.map((c) => {
          const b = c.getBoundingClientRect();
          return [Math.round(b.left), Math.round(b.top)];
        }),
      );
    const before = await places();
    await page.getByRole('button', { name: 'Take the tour' }).click();
    await expect(page.getByTestId('header-tour-dismiss')).toHaveCount(0);
    expect(await places(), `every fact where it was at ${width} wide`).toEqual(before);
    await context.close();
  }
});

// The board's table fits its box on the first screen in every engine: at 1280 by 800, 1366 by 768 and 1536 by 864 no
// line says "Scroll sideways for every column." above it and its box draws no edge for more to the side. An engine may
// lay the table out a few pixels wider than Chromium does (Firefox: 2 to 3 px, the last cell's padding); the table runs
// past its box by no more than 4 px, and then its box clips them rather than scroll by them.
test("keeps the board's table in its box with no line about scrolling sideways, at 1280, 1366 and 1536 wide", async ({
  browser,
  baseURL,
}, testInfo) => {
  test.skip(testInfo.project.name === 'phone', 'The first screen is checked at desktop widths.');
  test.setTimeout(120_000);
  for (const [width, height] of [
    [1280, 800],
    [1366, 768],
    [1536, 864],
  ]) {
    const context = await browser.newContext({ baseURL, viewport: { width, height } });
    const page = await context.newPage();
    await page.goto(pagePath);
    const orders = page.getByRole('region', { name: 'Orders' });
    await expect(orders.getByRole('row').filter({ has: page.getByRole('cell') }).first()).toBeVisible({
      timeout: 30_000,
    });
    const box = orders.locator('.app-scroll').first();
    // The box is measured again after the rows have settled, as the page measures it.
    await expect
      .poll(async () => (await orders.getByTestId('scroll-cue').count()) === 0 && (await box.getAttribute('data-wider')) === null, {
        message: `no line about scrolling sideways, and no edge, at ${width} by ${height}`,
        timeout: 10_000,
      })
      .toBe(true);
    const fit = await box.evaluate((el) => ({ over: el.scrollWidth - el.clientWidth, overflowX: getComputedStyle(el).overflowX }));
    expect(fit.over, `the table runs past its box by an engine's few pixels at most at ${width} by ${height}`).toBeLessThanOrEqual(4);
    if (fit.over > 0) expect(fit.overflowX, `the box does not scroll by those pixels at ${width} by ${height}`).toBe('clip');
    // The table's heading row stands above its first row, as the page first draws it.
    const head = await box.evaluate((el) => {
      const thead = el.querySelector('thead')?.getBoundingClientRect();
      const first = el.querySelector('tbody tr')?.getBoundingClientRect();
      return thead && first ? first.top - thead.bottom : null;
    });
    expect(head, `the heading row above the first row at ${width} by ${height}`).not.toBeNull();
    expect(head as number, `the heading row above the first row at ${width} by ${height}`).toBeGreaterThanOrEqual(-1);
    await context.close();
  }
});

// The header's line of rules in force keeps two rows at most at 1280 by 800, 1366 by 768 and 1536 by 864 in every
// engine, also once the Workflow entry shows its count and, at 1280, its word: on a first start the product opens a
// decision task on the shortage once its analysis has run, and the count of it widens the entry. Each further row
// would push the first screen down.
test("keeps the header's rules on two rows at 1280, 1366 and 1536 wide, with the Workflow count and word shown", async ({
  browser,
  baseURL,
  request,
}, testInfo) => {
  test.skip(testInfo.project.name === 'phone', 'The header is checked at desktop widths.');
  test.setTimeout(240_000);
  await expectProductLoopDone(request);
  // The product's decision task on the shortage, which the Workflow entry counts.
  await expect
    .poll(
      async () => {
        const answer = await request.get('api/v1/tasks');
        if (answer.status() !== 200) return false;
        const body = (await answer.json()) as { items: { kind: string; readOnly?: boolean }[] };
        return body.items.some((t) => t.kind !== 'inspection' && !t.readOnly);
      },
      { message: 'a task the Workflow entry counts', timeout: 180_000 },
    )
    .toBe(true);
  for (const [width, height] of [
    [1280, 800],
    [1366, 768],
    [1536, 864],
  ]) {
    const context = await browser.newContext({ baseURL, viewport: { width, height } });
    const page = await context.newPage();
    await page.goto(pagePath);
    await expect(page.getByTestId('workflow-entry').getByTestId('workflow-count')).toBeVisible({ timeout: 60_000 });
    const facts = page.getByTestId('header-rules').locator('.header-rule');
    await expect(facts.first()).toBeVisible();
    const rows = await facts.evaluateAll((all) => new Set(all.map((c) => Math.round(c.getBoundingClientRect().top))).size);
    expect(rows, `the rules' rows at ${width} by ${height}`).toBeLessThanOrEqual(2);
    // The word says what the count is of: it stands beside the count, as wide as its letters.
    const word = await page
      .getByTestId('workflow-entry')
      .locator('.tasks-entry-word')
      .evaluate((w) => w.getBoundingClientRect().width);
    expect(word, `the word "Workflow" beside its count at ${width} by ${height}`).toBeGreaterThan(20);
    await context.close();
  }
});

// The board's table does not move under the first card from the moment it is first drawn (its frame, while the board
// is read) until the shortage's lines have settled: the headline's place, the shortage's two lines and the room of the
// line of all dates and the due boxes are kept from the first paint. At 1280 by 800, 1366 by 768 and 1536 by 864 the shortage's line and the line under it are one
// line each and the highlighted order's row is whole on the screen; on a phone (390 by 844) the Release region's
// button stays on the first screen under the longer lines.
test("keeps the board's table still from its first paint, with the shortage's two lines on one line each and Release on a phone's first screen", async ({
  browser,
  baseURL,
  request,
}, testInfo) => {
  test.skip(testInfo.project.name === 'phone', 'The phone size is checked here in each engine, from the desktop projects.');
  test.setTimeout(300_000);
  await expectProductLoopDone(request);
  const workspace = await (await request.get('api/v1/workspace')).json();
  for (const [width, height] of [
    [1280, 800],
    [1366, 768],
    [1536, 864],
    [390, 844],
  ]) {
    const phone = width < 600;
    const context = await browser.newContext({ baseURL, viewport: { width, height } });
    const page = await context.newPage();
    // Every place the table's top takes under the top of the first card, from its first paint, frame by frame. The
    // header above the cards is not measured: its chips come with the workspace's answer, before the board's.
    await page.addInitScript(() => {
      const tops: number[] = [];
      (window as unknown as { boardTops: number[] }).boardTops = tops;
      const tick = () => {
        const table = document.querySelector('.app-orders table');
        const card = document.querySelector('.app-shortages');
        if (table && card) {
          const top = Math.round(table.getBoundingClientRect().top - card.getBoundingClientRect().top);
          if (tops[tops.length - 1] !== top) tops.push(top);
        }
        requestAnimationFrame(tick);
      };
      requestAnimationFrame(tick);
    });
    await page.goto(pagePath);
    const shortages = page.getByRole('region', { name: 'Shortages' });
    const line = shortages.getByTestId(`shortage-line-${episodeId}`);
    const trade = shortages.getByTestId(`shortage-trade-${episodeId}`);
    const row = page.locator(`tr[data-order-id="${workspace.startOrderId}"]`);
    await expect(row).toBeVisible({ timeout: 30_000 });
    // Settled: the line's action (or its own words) is in, the issue is past being raised and analysed, and the line
    // under it has its figures.
    await expect
      .poll(
        async () => {
          const d: Detail = await (await page.request.get(`api/v1/shortages/${episodeId}`)).json();
          const issue = d.shortage.decisionIssue?.state;
          if (d.shortage.state === 'resolved') return 'settled';
          if (issue === 'raising' || issue === 'analysing') return `issue ${issue}`;
          if ((await line.getAttribute('data-action')) === 'waiting') return 'line waiting';
          if ((await trade.getAttribute('data-state')) === 'waiting') return 'trade waiting';
          return 'settled';
        },
        { message: `the shortage's lines settled at ${width} by ${height}`, timeout: 200_000, intervals: [1_000] },
      )
      .toBe('settled');
    await page.waitForTimeout(500);
    const tops = await page.evaluate(() => (window as unknown as { boardTops: number[] }).boardTops);
    if (phone) {
      testInfo.annotations.push({ type: `table tops at ${width} by ${height}`, description: tops.join(', ') });
      const release = page.getByRole('region', { name: 'Release' });
      const button = release.getByRole('button').first();
      const box = await ((await button.count()) ? button : release.getByRole('heading').first()).boundingBox();
      expect(box, `the Release region's first control at ${width} by ${height}`).not.toBeNull();
      expect(box!.y + box!.height, `the Release region's first control on the first screen at ${width} by ${height}`).toBeLessThanOrEqual(height);
    } else {
      // Within a pixel: WebKit lays the board's heading line half a pixel taller once the plan's line stands in it.
      expect(Math.max(...tops) - Math.min(...tops), `the table's top under the first card from its first paint at ${width} by ${height}: ${tops.join(', ')}`).toBeLessThanOrEqual(1);
      expect(await linesOf(line), `the shortage's line on one line at ${width} by ${height}`).toBe(1);
      if ((await trade.getAttribute('data-state')) === 'shown')
        expect(await textLines(trade), `the line under it on one line at ${width} by ${height}`).toBe(1);
      const box = await row.boundingBox();
      expect(box!.y + box!.height, `the highlighted order's row whole at ${width} by ${height}`).toBeLessThanOrEqual(height);
    }
    await context.close();
  }
});

// The header is as tall at its first paint as once the workspace has answered, so nothing under it moves when the rules
// line arrives: its height is read every frame from the first paint until the rules, the reset and the tour's button
// are drawn, at 1280 by 800, 1366 by 768, 1536 by 864 and 1920 by 1080, and it keeps within 1.5 px of its final height.
test("keeps the header's height from its first paint to the workspace's answer, at 1280, 1366, 1536 and 1920 wide", async ({
  browser,
  baseURL,
}, testInfo) => {
  test.skip(testInfo.project.name === 'phone', 'The header is checked at desktop widths.');
  test.setTimeout(180_000);
  for (const [width, height] of [
    [1280, 800],
    [1366, 768],
    [1536, 864],
    [1920, 1080],
  ]) {
    const context = await browser.newContext({ baseURL, viewport: { width, height } });
    const page = await context.newPage();
    await page.addInitScript(() => {
      const heights: number[] = [];
      (window as unknown as { headerHeights: number[] }).headerHeights = heights;
      const tick = () => {
        const header = document.querySelector('header.app-header');
        if (header) {
          const h = Math.round(header.getBoundingClientRect().height * 10) / 10;
          if (heights[heights.length - 1] !== h) heights.push(h);
        }
        requestAnimationFrame(tick);
      };
      requestAnimationFrame(tick);
    });
    await page.goto(pagePath);
    const header = page.locator('header.app-header');
    await expect(header.getByTestId('header-rules').locator('.header-rule').first()).toBeVisible({ timeout: 60_000 });
    await expect(header.getByRole('button', { name: 'Reset this workspace' })).toBeVisible();
    await expect(header.getByTestId('header-tour')).toBeVisible();
    await page.waitForTimeout(1_000);
    const heights = await page.evaluate(() => (window as unknown as { headerHeights: number[] }).headerHeights);
    const last = heights[heights.length - 1];
    expect(
      Math.max(...heights.map((h) => Math.abs(h - last))),
      `the header's height from its first paint at ${width} by ${height}: ${heights.join(', ')}`,
    ).toBeLessThanOrEqual(1.5);
    await context.close();
  }
});

// "Start here" on the order the tour follows is a button: pressed, it opens that order's window, as its "Why not?" does.
test('opens the starting order\'s window from "Start here"', async ({ page }, testInfo) => {
  test.skip(testInfo.project.name === 'phone', 'The first screen is checked at desktop width.');
  test.setTimeout(90_000);
  await page.goto(pagePath);
  const workspace = await (await page.request.get('api/v1/workspace')).json();
  const row = page.locator(`tr[data-order-id="${workspace.startOrderId}"]`);
  const start = row.getByRole('button', { name: 'Start here', exact: true });
  await expect(start).toBeVisible({ timeout: 60_000 });
  await expect(page.locator('.evidence-window')).toHaveCount(0);
  await start.click();
  await expect(page.locator('.evidence-window')).toBeVisible({ timeout: 30_000 });
  await expect(row).toHaveAttribute('aria-selected', 'true');
});

// The calls the page makes on a fresh load before the headline has its figures, as sorted (method, path) pairs with
// no query and an id in a path written {id}: none outside the list the page has always made there, so nothing added to
// the page slows its first screen. A call made again is listed once. Read inside the page, where each call is made,
// until the headline first holds a figure.
const FIRST_SCREEN_CALLS = [
  'GET /api/v1/audit',
  'GET /api/v1/board',
  'GET /api/v1/releases',
  'GET /api/v1/shortages',
  'GET /api/v1/shortages/{id}',
  'GET /api/v1/tasks',
  'GET /api/v1/weather/status',
  'GET /api/v1/workspace',
  'POST /api/v1/workspace',
];

test('makes no new call before the headline shows', async ({ browser, baseURL }, testInfo) => {
  test.skip(testInfo.project.name === 'phone', 'The first screen is checked at desktop width.');
  test.setTimeout(90_000);
  const context = await browser.newContext({ baseURL, viewport: { width: 1280, height: 800 } });
  const page = await context.newPage();
  await page.addInitScript(() => {
    const calls: string[] = [];
    const state = { calls, open: true };
    (window as unknown as { firstCalls: typeof state }).firstCalls = state;
    const path = (url: string) => {
      const p = new URL(url, location.href).pathname;
      const at = p.indexOf('/api/');
      return (at < 0 ? p : p.slice(at))
        .split('/')
        .map((part, i) => (i > 3 && /\d/.test(part) ? '{id}' : part))
        .join('/');
    };
    const own = window.fetch.bind(window);
    window.fetch = (input: RequestInfo | URL, init?: RequestInit) => {
      if (state.open) {
        const method = (init?.method ?? (input instanceof Request ? input.method : 'GET')).toUpperCase();
        const url = input instanceof Request ? input.url : String(input);
        calls.push(`${method} ${path(url)}`);
      }
      return own(input, init);
    };
    const send = XMLHttpRequest.prototype.open;
    XMLHttpRequest.prototype.open = function (this: XMLHttpRequest, method: string, url: string | URL, ...rest: unknown[]) {
      if (state.open) calls.push(`${method.toUpperCase()} ${path(String(url))}`);
      return (send as (...a: unknown[]) => void).call(this, method, url, ...rest);
    };
    // The list closes as the headline first holds a figure: a mutation is seen before the effects of the same render
    // make their calls.
    new MutationObserver(() => {
      const headline = document.querySelector('[data-testid="headline"]');
      if (state.open && headline && /\d/.test(headline.textContent ?? '')) state.open = false;
    }).observe(document, { childList: true, subtree: true, characterData: true });
  });
  await page.goto(pagePath);
  await expect(page.getByTestId('headline')).toContainText(/\d/, { timeout: 60_000 });
  const calls = await page.evaluate(() => (window as unknown as { firstCalls: { calls: string[] } }).firstCalls.calls);
  const pairs = [...new Set(calls)].sort();
  testInfo.annotations.push({ type: 'calls before the headline', description: pairs.join(' | ') });
  expect(
    pairs.filter((call) => !FIRST_SCREEN_CALLS.includes(call)),
    `calls before the headline that the page did not make before: ${calls.join(', ')}`,
  ).toEqual([]);
  await context.close();
});

// The page areas of real laptops (a 1366 by 768 screen less the taskbar, tabs and address bar is about 650 high; 1280 by
// 800 about 690): on a tab that holds the order the tour starts from, the ready orders from queue 1 to the run-out line
// are one fold, "Positions 1 to 89: 89 ready orders", its count that of the board's answer, so the "Start here" row is
// whole on the first screen with the page at its top. Measured once the shortage's lines have settled, never while the
// line waits for its action.
async function startRowAtPageAreas(browser: Browser, baseURL: string | undefined, label: string, testInfo: TestInfo) {
  for (const [width, height] of [
    [1366, 650],
    [1280, 690],
  ]) {
    const context = await browser.newContext({ baseURL, viewport: { width, height } });
    try {
      const page = await context.newPage();
      const workspace = await (await page.request.get('api/v1/workspace')).json();
      const board = await (await page.request.get('api/v1/board?tab=due_now')).json();
      const items: { position: number; state: string; orderId: string }[] = board.items;
      expect(items.some((o) => o.orderId === workspace.startOrderId), 'the starting order on the Due now tab').toBe(true);
      const runOut = (board.runOut ?? []).find((r: { partId: string }) => r.partId === CANDY_CANES)?.position as number;
      let ready = 0;
      while (ready < items.length && items[ready].state === 'ready' && items[ready].position <= runOut) ready += 1;
      await page.goto(pagePath);
      const shortages = page.getByRole('region', { name: 'Shortages' });
      const line = shortages.locator('[data-testid^="shortage-line-"][data-action]').first();
      const trade = shortages.locator('[data-testid^="shortage-trade-"]').first();
      const row = page.locator(`tr[data-order-id="${workspace.startOrderId}"]`);
      await expect(row.getByTestId('start-here')).toBeVisible({ timeout: 60_000 });
      await expect
        .poll(
          async () =>
            (await line.getAttribute('data-action')) !== 'waiting' &&
            (await trade.getAttribute('data-state')) !== 'waiting' &&
            !/Checking\.|Analysing\./.test((await line.textContent()) ?? ''),
          { message: `the shortage's lines settled at ${width} by ${height} (${label})`, timeout: 240_000, intervals: [1_000] },
        )
        .toBe(true);
      await page.waitForTimeout(500);
      const fold = page.locator(`[data-testid="fold-1-${runOut}"]`);
      await expect(fold, `the fold of queue 1 to ${runOut} at ${width} by ${height} (${label})`).toContainText(
        FIRST_LINES.foldRange(1, runOut, ready),
      );
      const box = await row.boundingBox();
      const scrolled = await page.evaluate(() => window.scrollY);
      testInfo.annotations.push({
        type: `the Start here row at ${width} by ${height} (${label})`,
        description: `bottom ${box ? Math.round((box.y + box.height) * 10) / 10 : 'none'}; scrollY ${scrolled}; fold ${ready} rows`,
      });
      expect(scrolled, `the page at its top at ${width} by ${height} (${label})`).toBe(0);
      expect(box!.y + box!.height, `the Start here row whole at ${width} by ${height} (${label})`).toBeLessThanOrEqual(height);
      await page.screenshot({ path: testInfo.outputPath(`page-area-${width}x${height}-${label}.png`) });
    } finally {
      await context.close();
    }
  }
}

test('keeps the Start here row whole at the page areas of real laptops, with the ready orders from queue 1 in one fold', async ({
  browser,
  baseURL,
  request,
}, testInfo) => {
  test.skip(testInfo.project.name === 'phone', 'Page areas of laptops are checked from the desktop projects.');
  test.setTimeout(600_000);
  await expectProductLoopDone(request);
  await startRowAtPageAreas(browser, baseURL, 'fresh', testInfo);
});

// With type a good deal wider than the tests' own (a fixed letter-spacing set by the test, never whatever fonts the machine
// has), the line under the shortage takes its shorter words and both lines stay on one line at 1280 by 800.
test('keeps both lines of the shortage on one line with wider type, the line under it in its shorter words', async ({
  browser,
  baseURL,
  request,
}, testInfo) => {
  test.skip(testInfo.project.name === 'phone', 'The first screen is checked at desktop width.');
  test.setTimeout(300_000);
  await expectProductLoopDone(request);
  const context = await browser.newContext({ baseURL, viewport: { width: 1280, height: 800 } });
  try {
    const page = await context.newPage();
    await page.addInitScript(() => {
      const wide = () => {
        const style = document.createElement('style');
        style.textContent = '.app-shortage-lines, .app-shortage-lines * { letter-spacing: 1.5px !important; }';
        document.head.appendChild(style);
      };
      if (document.head) wide();
      else document.addEventListener('DOMContentLoaded', wide);
    });
    await page.goto(pagePath);
    const shortages = page.getByRole('region', { name: 'Shortages' });
    const line = shortages.getByTestId(`shortage-line-${episodeId}`);
    const trade = shortages.getByTestId(`shortage-trade-${episodeId}`);
    await expect
      .poll(
        async () =>
          (await line.getAttribute('data-action')) !== 'waiting' && (await trade.getAttribute('data-state')) === 'shown',
        { message: "the shortage's lines settled with wider type", timeout: 240_000, intervals: [1_000] },
      )
      .toBe(true);
    await page.waitForTimeout(500);
    const d: Detail = await (await page.request.get(`api/v1/shortages/${episodeId}`)).json();
    const words = tradeLine(d)!;
    const shown = ((await trade.textContent()) ?? '').trim();
    testInfo.annotations.push({ type: 'with wider type', description: `${shown} | ${(await line.textContent())?.trim()}` });
    expect(shown, 'the line under the shortage in its shorter words').toBe(words[1]);
    expect(await textLines(trade), 'the line under the shortage on one line with wider type').toBe(1);
    expect(await linesOf(line), "the shortage's line on one line with wider type").toBe(1);
    await page.screenshot({ path: testInfo.outputPath('wide-type-1280x800.png') });
  } finally {
    await context.close();
  }
});

// Colour spent once on the first screen: the header's Workflow entry, humidity chip and tour button take the quiet
// outline "Limits" has (no fill, the same edge), but for the humidity chip while the damp spell awaits a decision,
// which takes the humidity panel's amber; "Start here" is an outlined tag, and "See the shortage" is the one element
// inside the window filled with the primary orange, at 1280 by 800 in both colour schemes.
test('spends the solid orange once on the first screen, with the header quiet and Start here outlined', async ({
  browser,
  baseURL,
  request,
}, testInfo) => {
  test.skip(testInfo.project.name === 'phone', 'The first screen is checked at desktop width.');
  test.setTimeout(240_000);
  await expectProductLoopDone(request);
  for (const colorScheme of ['dark', 'light'] as const) {
    const context = await browser.newContext({ baseURL, viewport: { width: 1280, height: 800 }, colorScheme });
    try {
      const page = await context.newPage();
      await page.goto(pagePath);
      const see = page.getByRole('region', { name: 'Shortages' }).getByTestId('shortage-list-link');
      await expect(see).toBeVisible({ timeout: 60_000 });
      await expect(page.getByTestId('start-here')).toBeVisible({ timeout: 60_000 });
      await expect(page.getByTestId('workflow-entry')).toBeVisible({ timeout: 60_000 });
      await expect(page.getByTestId('header-tour')).toBeVisible();
      const look = await page.evaluate(() => {
        const css = (el: Element | null) => (el ? getComputedStyle(el) : null);
        const limits = css(document.querySelector('[data-testid="header-limits-control"]'));
        const controls = ['[data-testid="workflow-entry"]', '[data-testid="humidity-chip"]', '[data-testid="header-tour"]'].map((q) => {
          const el = document.querySelector(q);
          const c = css(el);
          return { q, found: !!c, bg: c?.backgroundColor, edge: c?.borderTopColor, attention: el?.getAttribute('data-attention') === 'true' };
        });
        // The damp spell's amber, as the humidity panel draws it: the fill and edge a chip awaiting a decision takes.
        const probe = document.body.appendChild(document.createElement('span'));
        probe.style.background = 'var(--hum-warn-fill)';
        probe.style.border = '1px solid var(--hum-warn-edge)';
        const amber = { bg: getComputedStyle(probe).backgroundColor, edge: getComputedStyle(probe).borderTopColor };
        probe.remove();
        const start = css(document.querySelector('[data-testid="start-here"]'));
        const fill = css(document.querySelector('[data-testid="shortage-list-link"]'))!.backgroundColor;
        const filled = Array.from(document.querySelectorAll('body *')).filter((el) => {
          const r = el.getBoundingClientRect();
          if (r.width === 0 || r.height === 0 || r.bottom <= 0 || r.top >= innerHeight || r.right <= 0 || r.left >= innerWidth) return false;
          const c = getComputedStyle(el);
          return c.visibility !== 'hidden' && c.backgroundColor === fill;
        });
        return {
          limitsEdge: limits?.borderTopColor,
          controls,
          amber,
          startBg: start?.backgroundColor,
          filled: filled.map((el) => el.getAttribute('data-testid') || el.className.toString().slice(0, 60)),
        };
      });
      testInfo.annotations.push({ type: `colour on the first screen, ${colorScheme}`, description: JSON.stringify(look) });
      for (const c of look.controls) {
        expect(c.found, `${c.q} on the first screen (${colorScheme})`).toBe(true);
        if (c.attention) {
          // The humidity chip while the damp spell awaits a decision: the panel's amber, never the primary orange.
          expect(c.q, 'the one control that calls for attention').toBe('[data-testid="humidity-chip"]');
          expect(c.bg, `${c.q} takes the damp spell's amber fill (${colorScheme})`).toBe(look.amber.bg);
          expect(c.edge, `${c.q} takes the damp spell's amber edge (${colorScheme})`).toBe(look.amber.edge);
          continue;
        }
        expect(c.bg, `${c.q} has no fill (${colorScheme})`).toBe('rgba(0, 0, 0, 0)');
        expect(c.edge, `${c.q} has the edge of Limits (${colorScheme})`).toBe(look.limitsEdge);
      }
      expect(look.startBg, `Start here has no fill (${colorScheme})`).toBe('rgba(0, 0, 0, 0)');
      expect(look.filled, `the elements filled with the primary orange inside the window (${colorScheme})`).toEqual(['shortage-list-link']);
    } finally {
      await context.close();
    }
  }
});

// After a reset from the header the page reads only the new workspace: nothing it asks for names the ended workspace's
// shortage, so from the press until the headline and the new shortage's line under it are back, no answer is 400 or
// more and no console error is logged. A phone (390 by 844) opened as the new workspace's shortage is checked again
// keeps the board's table still from the moment the shortage's line is drawn while that line goes from "Checking." to
// the action the rules put first. In the desktop, Firefox and WebKit projects.
test('after a reset from the header, reads only the new workspace and keeps the board still on a phone', async ({
  page,
  browser,
  baseURL,
}, testInfo) => {
  test.skip(testInfo.project.name === 'phone', 'The phone size is checked here in each engine, from the desktop projects.');
  test.setTimeout(480_000);
  await expectProductLoopDone(page.request);
  const before = episodeId;
  await page.goto(pagePath);
  const headline = page.getByTestId('headline');
  await expect(headline).toHaveText(/^Due now/, { timeout: 60_000 });
  // The ended workspace's shortage is read and held, as on any visit, before the reset.
  await expect(page.getByTestId(`shortage-trade-${before}`)).toHaveAttribute('data-state', /^(shown|none)$/, {
    timeout: 200_000,
  });

  const refused: string[] = [];
  const errors: string[] = [];
  const watch = (p: Page, where: string) => {
    p.on('response', (r) => {
      if (r.status() >= 400) refused.push(`${where}: ${r.request().method()} ${new URL(r.url()).pathname} answered ${r.status()}`);
    });
    p.on('console', (m) => {
      if (m.type() === 'error') errors.push(`${where}: ${m.text()}`);
    });
  };
  const header = page.locator('header.app-header');
  const more = page.getByTestId('header-more');
  if (await more.isVisible().catch(() => false)) await more.click();
  await header.getByRole('button', { name: 'Reset this workspace' }).click();
  const dialog = page.getByRole('dialog', { name: 'Reset this workspace?' });
  watch(page, 'the page that reset');
  await dialog.getByRole('button', { name: 'Reset this workspace' }).click();
  await expect(dialog).toBeHidden({ timeout: 90_000 });

  // A phone opened now meets the new workspace's shortage as it is checked again.
  const phone = await browser.newContext({ baseURL, viewport: { width: 390, height: 844 } });
  const small = await phone.newPage();
  watch(small, 'a phone opened after it');
  await small.addInitScript(() => {
    const tops: number[] = [];
    const lines: string[] = [];
    Object.assign(window, { boardTops: tops, boardLines: lines });
    const tick = () => {
      const table = document.querySelector('.app-orders table');
      const card = document.querySelector('.app-shortages');
      const line = document.querySelector('[data-testid^="shortage-line-"]');
      // From the moment the shortage's line is drawn: what comes before it is the board's own first paint.
      if (table && card && line) {
        const top = Math.round(table.getBoundingClientRect().top - card.getBoundingClientRect().top);
        if (tops[tops.length - 1] !== top) tops.push(top);
      }
      const text = line?.textContent ?? '';
      if (text && lines[lines.length - 1] !== text) lines.push(text);
      requestAnimationFrame(tick);
    };
    requestAnimationFrame(tick);
  });
  await small.goto(pagePath);

  // The new workspace's shortage has an id of its own: the checks below never read the ended one's.
  let after = before;
  await expect
    .poll(async () => (after = await candyCanesEpisode(page.request)), {
      message: "the candy canes' shortage of the new workspace",
      timeout: 200_000,
      intervals: [1_000],
    })
    .not.toBe(before);
  testInfo.annotations.push({ type: "the candy canes' shortage", description: `${before} before the reset, ${after} after it` });
  await expect(headline).toHaveText(/^Due now/, { timeout: 120_000 });
  for (const p of [page, small]) {
    const shortage = p.getByRole('region', { name: 'Shortages' });
    const line = shortage.getByTestId(`shortage-line-${after}`);
    const trade = shortage.getByTestId(`shortage-trade-${after}`);
    await expect
      .poll(
        async () => {
          const d: Detail = await (await p.request.get(`api/v1/shortages/${after}`)).json();
          const issue = d.shortage.decisionIssue?.state;
          if (d.shortage.state === 'resolved') return 'settled';
          if (issue === 'raising' || issue === 'analysing') return `issue ${issue}`;
          if ((await line.getAttribute('data-action')) === 'waiting') return 'line waiting';
          if ((await trade.getAttribute('data-state')) === 'waiting') return 'trade waiting';
          return 'settled';
        },
        { message: "the new workspace's shortage lines settled", timeout: 240_000, intervals: [1_000] },
      )
      .toBe('settled');
  }
  await page.waitForTimeout(2_000);
  const { tops, lines } = await small.evaluate(() => {
    const w = window as unknown as { boardTops: number[]; boardLines: string[] };
    return { tops: w.boardTops, lines: w.boardLines };
  });
  testInfo.annotations.push({ type: "the phone's shortage line, in order", description: lines.join(' | ') });
  await phone.close();
  expect(refused, 'answers of 400 or more after the reset').toEqual([]);
  expect(errors, 'console errors after the reset').toEqual([]);
  expect(Math.max(...tops) - Math.min(...tops), `the table's top under the first card on a phone after the reset: ${tops.join(', ')}`).toBeLessThanOrEqual(1);
});

// After that reset, at the same page areas: the new workspace's board folds the same way and the row stays whole.
test('keeps the Start here row whole at the page areas of real laptops after a reset', async ({ browser, baseURL, request }, testInfo) => {
  test.skip(testInfo.project.name === 'phone', 'Page areas of laptops are checked from the desktop projects.');
  test.setTimeout(600_000);
  await expectProductLoopDone(request);
  await startRowAtPageAreas(browser, baseURL, 'after-reset', testInfo);
});

// The first screen's hierarchy: the act leads the shortage's line, the card's name is for a screen reader alone, the
// line under it is a darker grey with its cost heavier, the headline holds the only large number, and "Why not?" is a
// tint on every row but the starting order's.

// Opens the first screen at a size and waits until the shortage's two lines have settled (never while the line waits
// for its action or the issue is still checked or analysed).
async function settledFirstScreen(browser: Browser, baseURL: string | undefined, width: number, height: number, colorScheme: 'light' | 'dark' = 'light') {
  const context = await browser.newContext({ baseURL, viewport: { width, height }, colorScheme });
  const page = await context.newPage();
  await page.goto(pagePath);
  const shortages = page.getByRole('region', { name: 'Shortages' });
  const line = shortages.getByTestId(`shortage-line-${episodeId}`);
  const trade = shortages.getByTestId(`shortage-trade-${episodeId}`);
  await expect
    .poll(
      async () => {
        const d: Detail = await (await page.request.get(`api/v1/shortages/${episodeId}`)).json();
        const issue = d.shortage.decisionIssue?.state;
        if (d.shortage.state === 'resolved') return 'resolved';
        if (issue === 'raising' || issue === 'analysing') return `issue ${issue}`;
        if (!(await line.count()) || (await line.getAttribute('data-action')) === 'waiting') return 'line waiting';
        if ((await trade.getAttribute('data-state')) === 'waiting') return 'trade waiting';
        return 'settled';
      },
      { message: `the shortage's lines settled at ${width} by ${height}`, timeout: 240_000, intervals: [1_000] },
    )
    .toMatch(/^(settled|resolved)$/);
  await page.waitForTimeout(500);
  return { context, page, shortages, line, trade };
}

// The drawn width of an element's words, and of the same words in weight 400 in the same face and size beside it.
const drawnAndRegular = (el: Locator) =>
  el.evaluate((node) => {
    const copy = node.cloneNode(true) as HTMLElement;
    copy.removeAttribute('data-testid');
    copy.style.cssText += ';font-weight:400;position:absolute;visibility:hidden;white-space:nowrap';
    node.parentElement!.appendChild(copy);
    const regular = copy.getBoundingClientRect().width;
    copy.remove();
    return { drawn: node.getBoundingClientRect().width, regular, weight: getComputedStyle(node).fontWeight };
  });

test("opens the shortage's line on the act, drawn heavier than the same words in the regular weight, on one line at 1280, 1366 and 1536", async ({
  browser,
  baseURL,
  request,
}, testInfo) => {
  test.skip(testInfo.project.name === 'phone', 'The first screen is checked at desktop widths.');
  test.setTimeout(400_000);
  await expectProductLoopDone(request);
  for (const [width, height] of [
    [1280, 800],
    [1366, 768],
    [1536, 864],
  ]) {
    const { context, page, line } = await settledFirstScreen(browser, baseURL, width, height);
    try {
      const d: Detail = await (await page.request.get(`api/v1/shortages/${episodeId}`)).json();
      const forms = actFirstForms(d);
      if (d.shortage.state === 'resolved' || !forms) {
        testInfo.annotations.push({ type: `no act at ${width} by ${height}`, description: `${d.shortage.state}, ${d.shortage.decisionIssue?.state}` });
        continue;
      }
      const text = ((await line.textContent()) ?? '').trim();
      testInfo.annotations.push({ type: `the shortage's line at ${width} by ${height}`, description: text });
      await expect(line).toHaveAttribute('data-act', 'first');
      expect(forms, `the line is one of the forms that open on the act at ${width} by ${height}`).toContain(text);
      expect(await linesOf(line), `the shortage's line on one line at ${width} by ${height}`).toBe(1);
      // The act is the first thing in the line, and it is drawn wider than the same words in weight 400: a weight that
      // is only computed, and drawn as the regular cut, does not pass.
      const act = line.getByTestId(`board-line-action-${episodeId}`);
      expect(await line.evaluate((el) => el.firstElementChild?.getAttribute('data-testid')), 'the act opens the line').toBe(`board-line-action-${episodeId}`);
      expect(text.startsWith(((await act.textContent()) ?? '').trim()), 'the line starts with the act').toBe(true);
      const w = await drawnAndRegular(act);
      testInfo.annotations.push({ type: `the act's width at ${width} by ${height}`, description: JSON.stringify(w) });
      expect(w.weight, 'the act in weight 700').toBe('700');
      expect(w.drawn, `the act drawn wider than in the regular weight at ${width} by ${height}`).toBeGreaterThan(w.regular + 2);
      // Where the longest form (with what the shipment clears) would keep to one line, it is the one shown.
      if (forms.length > 1) {
        const fits = await line.evaluate((el, longest) => {
          const box = el.closest('.app-shortage-line') as HTMLElement;
          const probe = document.createElement('span');
          probe.style.cssText = 'position:absolute;visibility:hidden;white-space:nowrap';
          const strong = document.createElement('span');
          strong.className = 'app-act';
          strong.textContent = longest.act;
          probe.append(strong, ` ${longest.rest}`);
          box.appendChild(probe);
          const width = probe.getBoundingClientRect().width;
          probe.remove();
          const css = getComputedStyle(box);
          return width <= box.clientWidth - parseFloat(css.paddingLeft) - parseFloat(css.paddingRight);
        }, { act: forms[0].slice(0, forms[0].indexOf('. ') + 1), rest: forms[0].slice(forms[0].indexOf('. ') + 2) });
        if (fits) expect(text, `the longest form, which keeps to one line, at ${width} by ${height}`).toBe(forms[0]);
        else expect(text, `the shorter form, where the longest would wrap, at ${width} by ${height}`).toBe(forms[1]);
      }
      await page.screenshot({ path: testInfo.outputPath(`act-first-${width}x${height}.png`) });
    } finally {
      await context.close();
    }
  }
});

test("keeps the Shortages card's name for a screen reader alone, with the headline first in the card", async ({ browser, baseURL, request }, testInfo) => {
  test.skip(testInfo.project.name === 'phone', 'The first screen is checked at desktop width.');
  test.setTimeout(300_000);
  await expectProductLoopDone(request);
  const { context, page, shortages } = await settledFirstScreen(browser, baseURL, 1366, 768);
  try {
    // The region keeps its name, from its heading, which takes no room and shows nothing.
    await expect(shortages).toHaveCount(1);
    const heading = shortages.getByRole('heading', { level: 2, name: 'Shortages' });
    await expect(heading).toHaveCount(1);
    const look = await page.evaluate(() => {
      const section = document.querySelector('.app-shortages section') as HTMLElement;
      const h2 = section.querySelector('h2') as HTMLElement;
      const headline = section.querySelector('[data-testid="headline"]') as HTMLElement;
      const s = section.getBoundingClientRect();
      const h = h2.getBoundingClientRect();
      return {
        heading: { width: h.width, height: h.height },
        headlineFromTop: headline.getBoundingClientRect().top - s.top,
        padding: parseFloat(getComputedStyle(section).paddingTop) + parseFloat(getComputedStyle(section).borderTopWidth),
      };
    });
    testInfo.annotations.push({ type: "the card's name and its headline", description: JSON.stringify(look) });
    expect(look.heading.width * look.heading.height, 'the heading draws nothing').toBeLessThanOrEqual(1);
    expect(look.headlineFromTop, 'the headline at the top of the card, under its padding alone').toBeLessThanOrEqual(look.padding + 1);
  } finally {
    await context.close();
  }
});

// A colour as red, green and blue from 0 to 255, however the engine writes it (rgb(), color(srgb ...), a mix): drawn on
// a canvas and read back.
async function rgbOf(page: Page, colours: string[]): Promise<[number, number, number][]> {
  return page.evaluate((list) => {
    const canvas = document.createElement('canvas');
    canvas.width = 1;
    canvas.height = 1;
    const ctx = canvas.getContext('2d', { willReadFrequently: true })!;
    return list.map((c) => {
      ctx.clearRect(0, 0, 1, 1);
      ctx.fillStyle = '#000';
      ctx.fillStyle = c;
      ctx.fillRect(0, 0, 1, 1);
      const [r, g, b] = ctx.getImageData(0, 0, 1, 1).data;
      return [r, g, b] as [number, number, number];
    });
  }, colours);
}
const luminance = ([r, g, b]: [number, number, number]) => {
  const lin = (v: number) => {
    const c = v / 255;
    return c <= 0.03928 ? c / 12.92 : ((c + 0.055) / 1.055) ** 2.4;
  };
  return 0.2126 * lin(r) + 0.7152 * lin(g) + 0.0722 * lin(b);
};
const contrast = (a: [number, number, number], b: [number, number, number]) => {
  const [x, y] = [luminance(a), luminance(b)].sort((m, n) => n - m);
  return (x + 0.05) / (y + 0.05);
};

test('draws the line under the shortage in a darker grey than the dimmed text, with its cost in weight 700 in the short colour', async ({
  browser,
  baseURL,
  request,
}, testInfo) => {
  test.skip(testInfo.project.name === 'phone', 'The first screen is checked at desktop width.');
  test.setTimeout(400_000);
  await expectProductLoopDone(request);
  for (const colorScheme of ['light', 'dark'] as const) {
    const { context, page, trade } = await settledFirstScreen(browser, baseURL, 1280, 800, colorScheme);
    try {
      if ((await trade.count()) === 0 || (await trade.getAttribute('data-state')) !== 'shown') {
        testInfo.annotations.push({ type: `no line under the shortage (${colorScheme})`, description: 'nothing weighed' });
        continue;
      }
      const css = await trade.evaluate((el) => {
        let card: Element | null = el;
        while (card && getComputedStyle(card).backgroundColor.replace(/\s/g, '') === 'rgba(0,0,0,0)') card = card.parentElement;
        const probe = document.createElement('span');
        probe.style.color = 'var(--mantine-color-dimmed)';
        el.appendChild(probe);
        const dimmed = getComputedStyle(probe).color;
        probe.style.color = 'var(--kit-state-short-text)';
        const short = getComputedStyle(probe).color;
        probe.remove();
        return { trade: getComputedStyle(el).color, card: getComputedStyle(card ?? document.body).backgroundColor, ink: getComputedStyle(document.body).color, dimmed, short };
      });
      const [tradeRgb, cardRgb, inkRgb, dimmedRgb] = await rgbOf(page, [css.trade, css.card, css.ink, css.dimmed]);
      const figures = { trade: contrast(tradeRgb, cardRgb), dimmed: contrast(dimmedRgb, cardRgb), ink: contrast(inkRgb, cardRgb) };
      testInfo.annotations.push({ type: `the line under the shortage's grey (${colorScheme})`, description: JSON.stringify({ css, figures }) });
      expect(figures.trade, `the grey line at 7:1 on the card (${colorScheme})`).toBeGreaterThanOrEqual(7);
      expect(figures.trade, `the grey line further from the card than the dimmed text (${colorScheme})`).toBeGreaterThan(figures.dimmed + 0.3);
      expect(figures.trade, `the grey line still lighter than the body's ink (${colorScheme})`).toBeLessThan(figures.ink - 0.3);
      const lost = trade.getByTestId('shortage-trade-lost');
      if (await lost.count()) {
        await expect(lost).toHaveText(/^lose [\d,]+ ready( orders?)?$/);
        const [lostRgb, shortRgb] = await rgbOf(page, [await lost.evaluate((el) => getComputedStyle(el).color), css.short]);
        expect(lostRgb, `the cost in the short state's colour (${colorScheme})`).toEqual(shortRgb);
        const w = await drawnAndRegular(lost);
        testInfo.annotations.push({ type: `the cost's width (${colorScheme})`, description: JSON.stringify(w) });
        expect(w.weight, 'the cost in weight 700').toBe('700');
        expect(w.drawn, `the cost drawn wider than in the regular weight (${colorScheme})`).toBeGreaterThan(w.regular + 1);
      }
    } finally {
      await context.close();
    }
  }
});

test('gives the headline the only large number on the first screen: the date boxes one step down, the right column at body size', async ({
  browser,
  baseURL,
  request,
}, testInfo) => {
  test.skip(testInfo.project.name === 'phone', 'The first screen is checked at desktop widths.');
  test.setTimeout(300_000);
  await expectProductLoopDone(request);
  for (const [width, height] of [
    [1280, 800],
    [1536, 864],
  ]) {
    const { context, page } = await settledFirstScreen(browser, baseURL, width, height);
    try {
      await expect(page.getByTestId('contest-task-suppliers-figure')).toBeVisible({ timeout: 60_000 });
      const look = await page.evaluate(() => {
        const px = (el: Element) => parseFloat(getComputedStyle(el).fontSize);
        const headline = document.querySelector('[data-testid="headline"]')!;
        const headlineNums = Array.from(headline.querySelectorAll('.headline-num')).map(px);
        const boxes = Array.from(document.querySelectorAll('[data-testid^="due-card-"][data-testid$="-headline"]')).map((box) =>
          Array.from(box.querySelectorAll('.board-card-num')).map((n) => ({ text: n.textContent, size: px(n), weight: getComputedStyle(n).fontWeight })),
        );
        const tasks = Array.from(document.querySelectorAll('.app-task-num')).map((n) => ({ text: n.textContent, size: px(n) }));
        // Every number drawn in the window outside the headline, with its size.
        const others = Array.from(document.querySelectorAll('body *'))
          .filter((el) => {
            const r = el.getBoundingClientRect();
            const own = Array.from(el.childNodes).some((c) => c.nodeType === 3 && /\d/.test(c.textContent ?? ''));
            return own && r.width > 0 && r.bottom > 0 && r.top < innerHeight && !headline.contains(el);
          })
          .map((el) => ({ text: (el.textContent ?? '').trim().slice(0, 24), size: px(el) }));
        return { headlineNums, boxes, tasks, body: px(document.body), largestOther: Math.max(...others.map((o) => o.size)), others: others.filter((o) => o.size > 16) };
      });
      testInfo.annotations.push({ type: `the first screen's numbers at ${width} by ${height}`, description: JSON.stringify(look) });
      expect(look.boxes.length, 'three date boxes').toBe(3);
      for (const nums of look.boxes) {
        expect(nums.length, 'each box: its figure and the count it is out of').toBe(2);
        expect(nums[0].size, `the box's figure about 20 px (${nums[0].text})`).toBeGreaterThanOrEqual(19);
        expect(nums[0].size, `the box's figure about 20 px (${nums[0].text})`).toBeLessThanOrEqual(21);
        expect(Number(nums[0].weight), "the box's figure heavier").toBeGreaterThanOrEqual(700);
        expect(nums[1].weight, `"of ${nums[1].text}" in the regular weight`).toBe('400');
      }
      expect(look.tasks.length, "the right column's figures").toBeGreaterThanOrEqual(2);
      for (const t of look.tasks) expect(t.size, `"${t.text}" at the body's size`).toBe(look.body);
      expect(Math.min(...look.headlineNums), "the headline's numbers larger than every other number in view").toBeGreaterThan(look.largestOther + 4);
    } finally {
      await context.close();
    }
  }
});

test('draws "Why not?" the same on every row, the starting order\'s too, as a light tint of its colour, in both schemes', async ({
  browser,
  baseURL,
  request,
}, testInfo) => {
  test.skip(testInfo.project.name === 'phone', 'The first screen is checked at desktop width.');
  test.setTimeout(300_000);
  await expectProductLoopDone(request);
  for (const colorScheme of ['light', 'dark'] as const) {
    const { context, page } = await settledFirstScreen(browser, baseURL, 1280, 800, colorScheme);
    try {
      const workspace = await (await page.request.get('api/v1/workspace')).json();
      const buttons = page.locator('tr[data-order-id] .board-why-not');
      await expect(buttons.first()).toBeVisible({ timeout: 60_000 });
      const raw = await buttons.evaluateAll((list, start) => {
        const probe = document.createElement('span');
        probe.style.color = 'var(--kit-state-question-bg)';
        document.body.appendChild(probe);
        const question = getComputedStyle(probe).color;
        probe.remove();
        return {
          question,
          rows: list.map((b) => {
            const c = getComputedStyle(b);
            return { start: b.closest('tr')!.getAttribute('data-order-id') === start, bg: c.backgroundColor, color: c.color, edge: c.borderTopColor, ring: c.boxShadow };
          }),
        };
      }, workspace.startOrderId as string);
      testInfo.annotations.push({ type: `"Why not?" on the first screen (${colorScheme})`, description: JSON.stringify(raw) });
      const starts = raw.rows.filter((r) => r.start);
      const others = raw.rows.filter((r) => !r.start);
      expect(starts.length, 'the starting order has its "Why not?"').toBe(1);
      expect(others.length, 'other rows have their "Why not?"').toBeGreaterThan(0);
      // "Start here" alone marks the row to press first: its "Why not?" wears the same tint, words, edge and no ring, as the rest.
      for (const r of others) {
        expect([r.bg, r.color, r.edge, r.ring], `the starting order's "Why not?" drawn as the others (${colorScheme})`).toEqual([starts[0].bg, starts[0].color, starts[0].edge, starts[0].ring]);
      }
      const [question] = await rgbOf(page, [raw.question]);
      for (const r of raw.rows) {
        expect(r.bg.replace(/\s/g, ''), `a tint, not an outline with no fill (${colorScheme})`).not.toBe('rgba(0,0,0,0)');
        const [bg, ink, edge] = await rgbOf(page, [r.bg, r.color, r.edge]);
        // A light tint: much nearer the page than the question's solid colour, in the question's hue (its blue above its green).
        expect(Math.abs(luminance(bg) - luminance(question)), `the tint far from the solid colour (${colorScheme})`).toBeGreaterThan(0.15);
        expect(bg[2], `the tint in the question's hue (${colorScheme})`).toBeGreaterThan(bg[1]);
        // Its words and edge in one darker shade of the same hue, readable on the tint.
        expect(ink, `the words and the edge in the same shade (${colorScheme})`).toEqual(edge);
        expect(ink[2], `the words in the question's hue (${colorScheme})`).toBeGreaterThan(ink[1]);
        expect(contrast(ink, bg), `the words at 4.5:1 on the tint (${colorScheme})`).toBeGreaterThanOrEqual(4.5);
      }
    } finally {
      await context.close();
    }
  }
});
