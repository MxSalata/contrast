import { test, expect, devices, type APIRequestContext, type Browser, type BrowserContext, type Locator, type Page, type TestInfo } from '@playwright/test';
import { existsSync, mkdirSync, readFileSync } from 'node:fs';
import { join } from 'node:path';
import { BOARD_ACTION, BOARD_TAIL, FIRST_LINES, OPEN_TO_ANALYSE, cellDate, shortDate, unitsName } from './page-words';

// The demo's first screen for a new visitor, on a demo start whose CONTRAST_MAX_ANALYSES_AHEAD is 1 or more: the
// practice workspace is made with its shortage's analysis already started, so the candy canes' line never asks the
// visitor to open the shortage. Within 20 seconds of the page's address it leads with the act the rules recommend, and
// the line under it weighs both deliveries, in the same words and figures as the base workspace of the same start (the
// first screen of a local install). The same after a reset, for two visitors arriving at once, in the order window's
// first line, and on phones, where the line's change does not move the button under it by more than a line.
// Each visitor is a browser of its own, sent from an address of its own (X-Forwarded-For, as the demo's edge writes it).
// The tests run one after another, in one worker (playwright.config.ts): each visitor keeps an open issue while the start
// lasts, and visitors arriving in parallel would meet the room kept for analyses asked on the page. Skipped unless the
// start is a demo start that starts analyses ahead (the runner's CONTRAST_MAX_ANALYSES_AHEAD, or the fixture's
// visitors.json).

const pagePath = process.env.CONTRAST_PAGE_PATH || '/contrast/';
const ACT_WITHIN = 20_000;
const CANDY_CANES = 'PART001';
const LINE = `[data-testid^="shortage-line-se-"][data-testid*="-${CANDY_CANES}-"]`;
const TRADE = `[data-testid^="shortage-trade-se-"][data-testid*="-${CANDY_CANES}-"]`;
const PHONES = [320, 360, 390, 430];

// Whether this start starts analyses ahead.
function ahead(): number {
  const own = Number(process.env.CONTRAST_MAX_ANALYSES_AHEAD || 0);
  if (own > 0) return own;
  const file = process.env.CONTRAST_FIXTURE_VISITORS;
  if (!file || !existsSync(file)) return 0;
  return Number(JSON.parse(readFileSync(file, 'utf8')).analysesAhead || 0);
}

// A documentation address of its own for each visitor this run makes.
let visitorNumber = 0;
const nextAddress = () => `198.51.100.${(((process.pid * 7) % 150) + 60 + ++visitorNumber) % 250 + 1}`;

const count = (n: number) => n.toLocaleString('en-GB');
const escape = (s: string) => s.replace(/[.*+?^${}()|[\]\\]/g, '\\$&');

// ---- The board's two lines, from a shortage answer. Copied from first-screen.spec.ts (actFirstForms, tradeLine and
// what they use), which holds the same words for the base workspace's first screen.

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

interface ShortageItem {
  state: 'decision_required' | 'action_outstanding' | 'resolved';
  figures: { blockedOrders: { overdue: number; today: number; total: number } };
  decisionIssue: { state: string; chosen: unknown } | null;
  actionOutstanding: { optionId: string } | null;
}

interface Detail {
  context: { planningDate: string };
  shortage: ShortageItem & {
    episodeId: string;
    partId: string;
    partName: string;
    decisionIssue: { state: string; chosen: unknown; options: Option[] } | null;
  };
  evidence: { rulesPick: string | null; inbound: Inbound[] };
}

function leadOf(d: Detail): { option: Option; decided: boolean; ship: Inbound | null } | null {
  const options = d.shortage.decisionIssue?.options ?? [];
  const decided = d.shortage.actionOutstanding ? options.find((o) => o.optionId === d.shortage.actionOutstanding!.optionId) : undefined;
  const option = decided ?? options.find((o) => o.optionId === d.evidence.rulesPick);
  if (!option) return null;
  return { option, decided: !!decided, ship: d.evidence.inbound.find((x) => x.shipmentId === option.shipmentId) ?? null };
}

const quantityOf = (d: Detail, ship: Inbound) =>
  ship.lines.filter((l) => l.partId === d.shortage.partId).reduce((n, l) => n + l.quantity, 0);

function sentenceDate(value: string, planningDate: string): string {
  const day = (v: string) => Date.UTC(+v.slice(0, 4), +v.slice(5, 7) - 1, +v.slice(8, 10)) / 86_400_000;
  const p = day(planningDate);
  const monday = p - ((p + 3) % 7);
  const v = day(value);
  return v >= monday && v <= monday + 6 ? shortDate(value) : cellDate(value);
}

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

function firstSentence(s: ShortageItem): string {
  const b = s.figures.blockedOrders;
  const due = b.overdue + b.today;
  return due === 0
    ? `Candy canes short: ${count(b.total)} orders blocked.`
    : `Candy canes short: ${count(due)} ${due === 1 ? 'order' : 'orders'} due now blocked.`;
}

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

const effectOf = (ship: Inbound | null | undefined) => {
  const e = ship?.whatItFrees;
  return e && e.computed && e.ordersGained !== null && e.ordersLost !== null ? { gained: e.ordersGained, lost: e.ordersLost } : null;
};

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

// ---- The base workspace of the same start, as the shared read-only view gives it to a visitor (?scenario=base, read
// with the visitor's cookie: the demo answers no request that carries none).

let base: Detail | null = null;

async function baseDetail(request: APIRequestContext): Promise<Detail> {
  if (base) return base;
  let detail: Detail | null = null;
  await expect
    .poll(
      async () => {
        const list = await request.get('api/v1/shortages?scenario=base');
        if (list.status() !== 200) return `the base's shortages answer ${list.status()}`;
        const item = ((await list.json()).items as { episodeId: string; partId: string }[]).find((s) => s.partId === CANDY_CANES);
        if (!item) return 'no candy canes shortage in the base';
        const answer = await request.get(`api/v1/shortages/${item.episodeId}?scenario=base`);
        if (answer.status() !== 200) return `the base's shortage answers ${answer.status()}`;
        detail = (await answer.json()) as Detail;
        return detail.shortage.decisionIssue?.state ?? 'no issue';
      },
      { message: "the base workspace's candy canes awaiting a decision", timeout: 180_000, intervals: [2_000] },
    )
    .toBe('awaiting_decision');
  base = detail!;
  return base;
}

// ---- A visitor.

interface Visit {
  context: BrowserContext;
  page: Page;
  line: Locator;
  trade: Locator;
  started: number;
}

async function newVisitor(browser: Browser, baseURL: string | undefined, size?: { width: number; height: number }, device?: object): Promise<Visit> {
  const context = await browser.newContext({
    ...(device ?? {}),
    baseURL,
    ...(size ? { viewport: size } : {}),
    extraHTTPHeaders: { 'X-Forwarded-For': nextAddress() },
  });
  const page = await context.newPage();
  const shortages = page.getByRole('region', { name: 'Shortages' });
  return { context, page, line: shortages.locator(LINE).first(), trade: shortages.locator(TRADE).first(), started: Date.now() };
}

// Opens the page and reads the candy canes' line every 500 ms from its first text until it leads with the act, or the
// bound passes: the texts it read, the times to the headline and to the act, and whether it ever read "Open to analyse.".
async function openUntilAct(v: Visit, go = true): Promise<{ texts: string[]; headlineMs: number | null; actMs: number | null; openToAnalyse: boolean }> {
  v.started = Date.now();
  if (go) expect((await v.page.goto(pagePath))?.status(), 'the page answers 200').toBe(200);
  await expect(v.line).toContainText('Candy canes short: ', { timeout: ACT_WITHIN });
  const headlineMs = Date.now() - v.started;
  const texts: string[] = [];
  let actMs: number | null = null;
  let openToAnalyse = false;
  while (Date.now() - v.started <= ACT_WITHIN) {
    const text = ((await v.line.textContent().catch(() => '')) ?? '').trim();
    if (text && texts[texts.length - 1] !== text) texts.push(text);
    if (text.includes(OPEN_TO_ANALYSE)) openToAnalyse = true;
    if ((await v.line.getAttribute('data-act').catch(() => null)) === 'first') {
      actMs = Date.now() - v.started;
      break;
    }
    await v.page.waitForTimeout(500);
  }
  return { texts, headlineMs, actMs, openToAnalyse };
}

// The visitor's candy canes' shortage as its page reads it.
async function visitorDetail(page: Page): Promise<Detail> {
  const list = await page.request.get('api/v1/shortages');
  const item = ((await list.json()).items as { episodeId: string; partId: string }[]).find((s) => s.partId === CANDY_CANES);
  expect(item, "the visitor's candy canes shortage").toBeTruthy();
  return (await (await page.request.get(`api/v1/shortages/${item!.episodeId}`)).json()) as Detail;
}

// (a) for one visitor: never "Open to analyse.", the act within the bound in the base's act-first words, and the grey
// line in the base's two-delivery words.
async function expectActLikeBase(v: Visit, testInfo: TestInfo, label: string, go = true) {
  const seen = await openUntilAct(v, go);
  const b = await baseDetail(v.page.request);
  testInfo.annotations.push({ type: `${label}: the line's texts`, description: seen.texts.join(' | ') });
  testInfo.annotations.push({ type: `${label}: ms to the headline, to the act`, description: `${seen.headlineMs}, ${seen.actMs}` });
  expect(seen.openToAnalyse, `${label}: the line never reads "${OPEN_TO_ANALYSE}"`).toBe(false);
  expect(seen.actMs, `${label}: the line leads with the act within ${ACT_WITHIN / 1000} s`).not.toBeNull();
  const forms = actFirstForms(b);
  expect(forms, "the base's line leads with an act").not.toBeNull();
  const text = ((await v.line.textContent()) ?? '').trim();
  expect(forms, `${label}: the act in the base's words`).toContain(text);
  testInfo.annotations.push({ type: `${label}: the act's form`, description: text === forms![0] ? 'the longest' : 'a shorter one' });
  const words = tradeLine(b);
  expect(words, "the base's line under the shortage").not.toBeNull();
  await expect
    .poll(async () => ((await v.trade.textContent()) ?? '').trim(), { message: `${label}: the line under it in the base's words`, timeout: 10_000 })
    .toMatch(new RegExp(`^(${words!.map(escape).join('|')})$`));
  testInfo.annotations.push({ type: `${label}: the line under it`, description: ((await v.trade.textContent()) ?? '').trim() });
}

// (b) what the first screen reads of the visitor's answer equals the base's.
async function expectAnswerLikeBase(v: Visit, label: string) {
  const b = await baseDetail(v.page.request);
  const d = await visitorDetail(v.page);
  const reads = (x: Detail) => ({
    blockedOrders: x.shortage.figures.blockedOrders,
    issueState: x.shortage.decisionIssue?.state,
    rulesPick: x.evidence.rulesPick,
    options: (x.shortage.decisionIssue?.options ?? []).map((o) => ({ optionId: o.optionId, legal: o.legal, shipmentId: o.shipmentId })),
    inbound: x.evidence.inbound.map((s) => ({
      shipmentId: s.shipmentId,
      computed: s.whatItFrees.computed,
      ordersGained: s.whatItFrees.ordersGained,
      ordersLost: s.whatItFrees.ordersLost,
      gainedDueNow: s.whatItFrees.gainedDueNow ?? null,
    })),
  });
  expect(d.shortage.decisionIssue?.state, `${label}: the visitor's issue awaits a decision`).toBe('awaiting_decision');
  expect(reads(d), `${label}: what the first screen reads equals the base's`).toEqual(reads(b));
}

async function picture(v: Visit, testInfo: TestInfo, name: string) {
  const dir = join(testInfo.project.outputDir, 'pictures');
  mkdirSync(dir, { recursive: true });
  await v.page.screenshot({ path: join(dir, `${name}.png`) });
}

test.beforeEach(async ({ browserName, baseURL }, testInfo) => {
  test.skip(ahead() < 1, 'This start does not start analyses ahead (CONTRAST_MAX_ANALYSES_AHEAD is 0 or unset).');
  // The demo's cookie is Secure. Chromium and Firefox keep it from http://localhost; WebKit keeps it only over https,
  // which the demo's edge serves, so on a start reached over plain http a WebKit visitor has no workspace.
  test.skip(browserName === 'webkit' && !!baseURL?.startsWith('http:'), "WebKit keeps the demo's Secure cookie only over https.");
  testInfo.setTimeout(240_000);
});

test('a new visitor meets the act the rules recommend, in the base workspace\'s words', async ({ browser, baseURL }, testInfo) => {
  test.skip(testInfo.project.name === 'phone', 'The phones have their own test.');
  const v = await newVisitor(browser, baseURL);
  try {
    const workspace = v.page.waitForResponse((r) => r.request().method() === 'POST' && new URL(r.url()).pathname.endsWith('/api/v1/workspace'));
    await expectActLikeBase(v, testInfo, 'a new visitor');
    const made = await workspace;
    expect(made.status(), 'POST /workspace made the visitor').toBe(201);
    expect((await made.json()).context.kind, "a visitor's workspace, so a demo start").toBe('visitor');
    await expectAnswerLikeBase(v, 'a new visitor');
    if (testInfo.project.name === 'desktop') {
      await picture(v, testInfo, 'act-1280-light');
      await v.page.emulateMedia({ colorScheme: 'dark' });
      await picture(v, testInfo, 'act-1280-dark');
      await v.page.emulateMedia({ colorScheme: 'light', contrast: 'more' });
      await picture(v, testInfo, 'act-1280-more-contrast');
    }
  } finally {
    await v.context.close();
  }
});

test('"Why not?" on the starting order opens with the act the rules recommend', async ({ browser, baseURL }, testInfo) => {
  test.skip(testInfo.project.name !== 'desktop', 'Checked once, at desktop width in Chromium.');
  const v = await newVisitor(browser, baseURL);
  try {
    await v.page.goto(pagePath);
    await expect(v.line).toContainText('Candy canes short: ', { timeout: ACT_WITHIN });
    const b = await baseDetail(v.page.request);
    const lead = leadOf(b);
    expect(lead?.ship, "the base's recommended shipment").toBeTruthy();
    const workspace = await (await v.page.request.get('api/v1/workspace')).json();
    const row = v.page.locator(`tr[data-order-id="${workspace.startOrderId}"]`);
    const start = row.getByRole('button', { name: 'Start here', exact: true });
    await expect(start).toBeVisible({ timeout: 60_000 });
    await start.click();
    await expect(v.page.locator('.evidence-window')).toBeVisible({ timeout: 30_000 });
    const question = v.page.getByTestId('evidence-action-question');
    await expect(question).toBeVisible({ timeout: ACT_WITHIN });
    await expect(question).toContainText(` ${count(quantityOf(b, lead!.ship!))} packs of candy canes`);
    testInfo.annotations.push({ type: "the window's first line", description: ((await question.textContent()) ?? '').trim() });
  } finally {
    await v.context.close();
  }
});

test('after Reset this workspace, the new workspace leads with the act again', async ({ browser, baseURL }, testInfo) => {
  test.skip(testInfo.project.name !== 'desktop', 'Checked once, at desktop width in Chromium.');
  const v = await newVisitor(browser, baseURL);
  try {
    await expectActLikeBase(v, testInfo, 'before the reset');
    const more = v.page.getByTestId('header-more');
    if (await more.isVisible().catch(() => false)) await more.click();
    await v.page.locator('header.app-header').getByRole('button', { name: 'Reset this workspace' }).click();
    const dialog = v.page.getByRole('dialog', { name: 'Reset this workspace?' });
    const answered = v.page.waitForResponse((r) => r.request().method() === 'POST' && new URL(r.url()).pathname.endsWith('/api/v1/workspace/reset'), { timeout: 90_000 });
    await dialog.getByRole('button', { name: 'Reset this workspace' }).click();
    expect((await answered).status(), 'the reset answers 200').toBe(200);
    await picture(v, testInfo, 'reset-answered-1280-light');
    await expectActLikeBase(v, testInfo, 'after the reset', false);
    await picture(v, testInfo, 'reset-act-1280-light');
    await expectAnswerLikeBase(v, 'after the reset');
    expect((await visitorDetail(v.page)).shortage.episodeId, "the new generation's shortage").toMatch(/^se-2-/);
  } finally {
    await v.context.close();
  }
});

test('two visitors arriving a second apart both meet the act', async ({ browser, baseURL }, testInfo) => {
  test.skip(testInfo.project.name !== 'desktop', 'Checked once, at desktop width in Chromium.');
  const one = await newVisitor(browser, baseURL);
  const two = await newVisitor(browser, baseURL);
  try {
    const first = expectActLikeBase(one, testInfo, 'the first of two');
    await one.page.waitForTimeout(1_000);
    const second = expectActLikeBase(two, testInfo, 'the second of two');
    await Promise.all([first, second]);
    await expectAnswerLikeBase(one, 'the first of two');
    await expectAnswerLikeBase(two, 'the second of two');
  } finally {
    await one.context.close();
    await two.context.close();
  }
});

// On a phone the line takes its fewest-lines form: the act leads it where it fits, else the line keeps its own words, as
// on a local install at that width. The card's height is measured at the line's first text and at the
// act, and the button under the line, "See the shortage", moves by no more than one line of the card.
test('on phones the analysis ends within the bound and the button under the line stays within a line', async ({ browser, baseURL }, testInfo) => {
  test.skip(testInfo.project.name !== 'desktop' && testInfo.project.name !== 'phone', 'Phones in Chromium.');
  const sizes: { label: string; size?: { width: number; height: number } }[] =
    testInfo.project.name === 'phone' ? [{ label: 'Pixel 7' }] : PHONES.map((w) => ({ label: `${w} wide`, size: { width: w, height: 844 } }));
  for (const { label, size } of sizes) {
    const v = await newVisitor(browser, baseURL, size, size ? { isMobile: true, hasTouch: true, deviceScaleFactor: 2 } : devices['Pixel 7']);
    try {
      v.started = Date.now();
      await v.page.goto(pagePath);
      await expect(v.line).toContainText('Candy canes short: ', { timeout: ACT_WITHIN });
      // The Shortages card around the line, its "See the shortage" button and the line's height, read at one moment.
      const measure = () =>
        v.page.evaluate((sel) => {
          const line = document.querySelector(sel);
          const card = line?.closest('[role="region"], section') ?? null;
          const button =
            [...document.querySelectorAll('button, a, [role="button"]')].find((b) => (b.textContent ?? '').replace(/\s+/g, ' ').includes('See the shortage')) ?? null;
          return {
            card: card ? card.getBoundingClientRect().height : null,
            button: button ? button.getBoundingClientRect().top : null,
            lineHeight: line ? parseFloat(getComputedStyle(line).lineHeight) || 20 : 20,
          };
        }, LINE);
      const before = await measure();
      // The analysis ends within the bound and the line settles in the form that takes the fewest lines at that width,
      // as on a local install: the act named in it where it is shown (data-action "shown"), else the line's own words
      // ("none"). Never "Open to analyse.", and never still checking or analysing once the bound has passed.
      const b = await baseDetail(v.page.request);
      const act = actionOf(b);
      const settled = async () => {
        const form = await v.line.getAttribute('data-action');
        const text = ((await v.line.textContent()) ?? '').trim();
        const pending = [BOARD_TAIL.raising, BOARD_TAIL.analysing].some((t) => text.endsWith(t)) || text.endsWith('...');
        return form === 'shown' || (form === 'none' && !pending) ? form : `waiting: ${text}`;
      };
      await expect
        .poll(settled, { message: `${label}: the line settles within the bound`, timeout: Math.max(1_000, ACT_WITHIN - (Date.now() - v.started)) })
        .toMatch(/^(shown|none)$/);
      const form = await v.line.getAttribute('data-action');
      const words = ((await v.line.textContent()) ?? '').trim();
      expect(words.includes(OPEN_TO_ANALYSE), `${label}: never "${OPEN_TO_ANALYSE}"`).toBe(false);
      expect((await visitorDetail(v.page)).shortage.decisionIssue?.state, `${label}: the analysis has ended`).toBe('awaiting_decision');
      if (form === 'shown') expect(words, `${label}: the line names the base's act`).toContain(act!.replace(/\.$/, ''));
      testInfo.annotations.push({ type: `${label}: the line's form and words`, description: `${form}: ${((await v.line.textContent()) ?? '').trim()}` });
      const after = await measure();
      const moved = before.button !== null && after.button !== null ? after.button - before.button : null;
      testInfo.annotations.push({
        type: `${label}: the card's height at its first text and at the act, and the move of "See the shortage"`,
        description: `${before.card ?? '?'} px, ${after.card ?? '?'} px; ${moved === null ? 'no button' : `${moved.toFixed(1)} px`} (a line ${before.lineHeight} px)`,
      });
      const wide = await v.page.evaluate(() => document.documentElement.scrollWidth - document.documentElement.clientWidth);
      expect(wide, `${label}: the page does not scroll sideways`).toBeLessThanOrEqual(0);
      if (moved !== null) expect(Math.abs(moved), `${label}: the button moves by no more than one line`).toBeLessThanOrEqual(before.lineHeight + 1);
      if (size && (size.width === 320 || size.width === 390)) {
        await picture(v, testInfo, `act-${size.width}-light`);
        await v.page.emulateMedia({ colorScheme: 'dark' });
        await picture(v, testInfo, `act-${size.width}-dark`);
      }
    } finally {
      await v.context.close();
    }
  }
});
