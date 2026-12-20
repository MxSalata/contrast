import { expect, test, type Page, type Request } from '@playwright/test';
import { candyCanesEpisode } from './shortages';

// How many packs are enough, in the shortage view of a fresh start: the control names its shipment under its heading,
// opens with the sentence that answers it (the fewest that free the orders due now, and the last quantity before the
// first ready order becomes short), then the fewest packs of the late shipment that free Lakeview Supermarket's order at
// queue 93 and why that is more than it is short by, and the control on the last quantity before the first loss. It
// moves by the keyboard and by its number box, with a name and a value a screen reader reads, its figures stay in view
// while it is moved by keys, and its figures (the ready orders made short as a count) and rows follow it. Its four
// stops, each naming the late shipment, go to a quantity with one press, and at a stop it says what that quantity frees
// and costs. How its losses run is said in plain sight; its small print waits behind "How this is counted". The view
// keeps one bar of gains and losses for the shipment, the picture's. Exploring it records nothing: every request it makes is a read, every read
// answers, and the console stays quiet. The words are the page's own, held here; every figure is read from the
// route's own answer, so the spec holds under either reading of the shelf life's last day. It runs in Chromium, Firefox
// and WebKit (playwright.config.ts).

// The candy canes' shortage, read from the shortages route before each test (./shortages.ts says why).
let episodeId = '';
let SHORTAGE = '';
test.beforeEach(async ({ request }) => {
  episodeId = await candyCanesEpisode(request);
  SHORTAGE = `api/v1/shortages/${episodeId}`;
});
const NAME = 'Packs of candy canes received from Cocoa Ridge Chocolatiers';
const STORE = 'Lakeview Supermarket';
/** A name read from an answer, made safe to stand inside a pattern as itself. */
const escape = (s: string) => s.replace(/[.*+?^${}()|[\]\\]/g, '\\$&');

// One bar of gains and losses for the shipment in the whole view, the picture's for the whole shipment, and none in
// the control, wherever the control is.
async function oneBar(page: Page) {
  await expect(page.locator('.sh-balance')).toHaveCount(1);
  await expect(page.getByTestId('packs').locator('.sh-balance')).toHaveCount(0);
}

type Step = {
  from: number;
  to: number;
  ordersGained: number;
  gainedDueNow: number;
  ordersLost: number;
  netOrders: number;
  basketsGained: number;
  basketsLost: number;
  netBaskets: number;
};
type Lost = {
  orderId: string;
  position: number;
  customerName: string;
  committedShipDate: string;
  remainingBaskets: number;
  shortOf: { partName: string; takenBy: { total: number } }[];
};
type At = {
  quantity: number;
  gained: { orders: { orderId: string; position: number; customerName: string }[] };
  lost: { orders: Lost[] };
};
type Answer = {
  packs: {
    shipmentId: string;
    fullQuantity: number;
    firstLoss: number;
    lossAtEveryQuantityFrom: number | null;
    steps: Step[];
  };
  order: { orderId: string; fewest: number; position: number; readyFrom: number | null };
  at: At;
};
type Row = { orderId: string; customerName: string; primaryBlocker: { partId: string; shortfall: number } | null };
const stepAt = (steps: Step[], n: number) => steps.find((s) => s.from <= n && n <= s.to)!;
/** "120th", "121st": a quantity as the place of its last pack. */
const ordinal = (n: number) =>
  `${n}${n % 100 >= 11 && n % 100 <= 13 ? 'th' : n % 10 === 1 ? 'st' : n % 10 === 2 ? 'nd' : n % 10 === 3 ? 'rd' : 'th'}`;
const NOTE = 'Exploring quantities records nothing and does not split a delivery.';

test('opens with the answer to its heading, follows the keyboard and its number box, and records nothing', async ({
  page,
}) => {
  // The first answer may wait for the instance's own work on the plan, which takes some seconds.
  test.setTimeout(240_000);
  const changes: Request[] = [];
  const failed: string[] = [];
  const consoleErrors: string[] = [];
  page.on('request', (r) => {
    if (r.method() !== 'GET' && !new URL(r.url()).pathname.endsWith('/workspace')) changes.push(r);
  });
  page.on('response', (r) => {
    if (r.status() >= 400) failed.push(`${r.status()} ${r.url()}`);
  });
  page.on('console', (m) => {
    if (m.type() === 'error') consoleErrors.push(m.text());
  });
  // The route's own first answer, with the marked order: every figure below is read from it.
  const first = page.waitForResponse(
    (r) => new URL(r.url()).pathname.endsWith('/packs') && new URL(r.url()).searchParams.has('orderId'),
    { timeout: 150_000 },
  );
  // The orders at the first loss: the page reads them as the view opens, to name the order made short under the
  // figures, and the rows below come from the same answer.
  const atLoss = page.waitForResponse(
    (r) => new URL(r.url()).pathname.endsWith('/packs') && new URL(r.url()).searchParams.has('quantity'),
    { timeout: 150_000 },
  );
  await page.goto(`./#/shortages/${episodeId}`);
  const answer = (await (await first).json()) as Answer;
  const detail = (await (await page.request.get(SHORTAGE)).json()) as {
    shortage: { partId: string; figures: { blockedOrders: { overdue: number; today: number } } };
    evidence: { blockedOrdersByGroup: Record<string, Row[]> };
  };
  const { packs, order } = answer;
  const fewest = order.fewest;
  const full = packs.fullQuantity;
  const block = page.getByTestId('packs');
  await expect(block.getByTestId('packs-fewest')).toBeVisible({ timeout: 150_000 });

  // The heading, with the shipment it asks about under it.
  await expect(block.getByRole('heading', { name: 'How many packs are enough?' })).toBeVisible();
  await expect(block.getByTestId('packs-shipment')).toHaveText(
    `Of the late ${full} packs of candy canes from Cocoa Ridge Chocolatiers`,
  );
  // The sentence that answers it.
  const most = Math.max(...packs.steps.map((s) => s.gainedDueNow));
  const dueFrom = packs.steps.find((s) => s.gainedDueNow === most)!.from;
  const blocked = detail.shortage.figures.blockedOrders.overdue + detail.shortage.figures.blockedOrders.today;
  expect(most).toBe(blocked);
  await expect(block.getByTestId('packs-opening')).toHaveText(
    `${dueFrom} packs free all ${blocked} orders due now, and up to ${packs.firstLoss - 1} packs no ready order becomes short.`,
  );
  // The fewest for the order marked, joined to what it is short by and to the orders ahead that take the first packs.
  const rows = Object.values(detail.evidence.blockedOrdersByGroup).flat();
  const short = rows.find((r) => r.orderId === order.orderId)!.primaryBlocker!.shortfall;
  const ahead = answer.at.gained.orders.filter((g) => g.position < order.position);
  expect(ahead.length).toBe(1);
  await expect(block.getByTestId('packs-fewest')).toHaveText(
    `${fewest} packs are the fewest that free ${STORE}, queue ${order.position}. It is short by ${short} packs; the first ${fewest - short} go to ${ahead[0].customerName}, queue ${ahead[0].position}, which is ahead of it in the queue.`,
  );

  const slider = block.getByRole('slider', { name: NAME });
  const box = block.getByRole('textbox', { name: `Packs received, from 0 to ${full}` });
  // It opens on the last quantity before the first ready order becomes short.
  const opening = packs.firstLoss - 1;
  const at0 = stepAt(packs.steps, opening);
  expect(at0.ordersLost).toBe(0);
  await expect(slider).toHaveValue(String(opening));
  await expect(box).toHaveValue(String(opening));
  await expect(block.getByTestId('packs-value')).toHaveText(`of ${full} packs`);
  await expect(slider).toHaveAttribute(
    'aria-valuetext',
    `${opening} packs: ${at0.ordersGained} ${at0.ordersGained === 1 ? 'order becomes' : 'orders become'} ready, none become short, net +${at0.netOrders} ${at0.netOrders === 1 ? 'order' : 'orders'}; the last before a ready order becomes short`,
  );
  await expect(block.getByTestId('packs-stop-safe')).toHaveAttribute('aria-pressed', 'true');
  await expect(block.getByTestId('packs-figures')).toContainText('Become short00 baskets');
  await expect(block.getByTestId('packs-note')).toHaveText(NOTE);
  // One look in every engine: the slider is drawn by the page, not by the browser.
  const look = await slider.evaluate((el) => {
    const cs = getComputedStyle(el);
    return { appearance: cs.appearance || cs.getPropertyValue('-webkit-appearance'), fill: el.style.getPropertyValue('--pk-fill') };
  });
  expect(look).toEqual({ appearance: 'none', fill: `${(opening / full) * 100}%` });

  // What the reader can do with it, above the track.
  await expect(block.getByTestId('packs-how')).toContainText('Drag, press + or -, type, or press a mark.');
  await expect(block.getByTestId('packs-how-enter')).toBeHidden();
  // How the losses run, in plain sight: where they start, the quantities above that cost nothing again, as the figures
  // of every quantity show them, and where they never stop.
  const losses = block.getByTestId('packs-losses');
  await expect(losses).toBeVisible();
  await expect(losses).toContainText(`At ${packs.firstLoss} packs the first ready order becomes short`);
  const end = packs.lossAtEveryQuantityFrom ?? packs.fullQuantity + 1;
  const again = packs.steps.filter((r) => r.ordersLost === 0 && r.from > packs.firstLoss && r.to < end);
  if (again.length > 0 && again.length <= 3)
    for (const r of again) await expect(losses).toContainText(`${r.from}`);
  if (packs.lossAtEveryQuantityFrom !== null)
    await expect(losses).toContainText(
      `from ${packs.lossAtEveryQuantityFrom} packs on at least one is short at every quantity.`,
    );
  // The small print, behind "How this is counted".
  const counted = block.getByRole('button', { name: 'How this is counted' });
  await expect(block.getByTestId('packs-basis')).toHaveCount(0);
  await counted.click();
  await expect(block.getByTestId('packs-basis')).toContainText('if received, assuming they keep long enough for every order');
  await expect(block.getByTestId('packs-basis')).toContainText('; recording the receipt asks their expiry date.');
  await counted.click();

  // Reached by the keyboard, the page at its top: Tab from the button before it lands on the control, and its figures
  // are in view with it, while it is moved by keys too.
  await page.evaluate(() => window.scrollTo(0, 0));
  await block.locator('input[type="range"]').evaluate((el) => {
    const before = document.createElement('button');
    before.textContent = 'before';
    before.dataset.probe = '1';
    // Right before the slider: the marks on its track come before it in the order of the keys.
    el.before(before);
    before.focus();
  });
  await page.keyboard.press('Tab');
  await expect(slider).toBeFocused();
  await page.locator('[data-probe="1"]').evaluate((el) => el.remove());
  expect(await slider.evaluate((el) => el.matches(':focus-visible'))).toBe(true);
  const inView = async () => {
    const box = await block.getByTestId('packs-figures').boundingBox();
    const height = page.viewportSize()!.height;
    return !!box && box.y >= 0 && box.y + box.height <= height;
  };
  await expect.poll(inView).toBe(true);

  await page.keyboard.press('ArrowLeft');
  await expect(slider).toHaveValue(String(opening - 1));
  await expect(box).toHaveValue(String(opening - 1));
  await page.keyboard.press('PageDown');
  await expect(slider).toHaveValue(String(opening - 11));
  await expect.poll(inView).toBe(true);
  await page.keyboard.press('Home');
  await expect(slider).toHaveValue('0');
  await expect(slider).toHaveAttribute(
    'aria-valuetext',
    '0 packs: 0 orders become ready, none become short, net 0 orders.',
  );
  await oneBar(page);

  // The first quantity that costs a ready order, typed in the number box: its figures, and its row naming the earlier
  // orders that take what it needs; another order of the store named is said to be another, the one named still freed.
  await box.fill(String(packs.firstLoss));
  await expect(slider).toHaveValue(String(packs.firstLoss));
  const s = stepAt(packs.steps, packs.firstLoss);
  await expect(block.getByTestId('packs-figures')).toContainText(`Become ready+${s.ordersGained}`);
  await expect(block.getByTestId('packs-figures')).toContainText(
    `Become short${s.ordersLost}${s.basketsLost} ${s.basketsLost === 1 ? 'basket' : 'baskets'}`,
  );
  await expect(block.getByTestId('packs-figures')).not.toContainText('-');
  await expect(block.getByTestId('packs-figures')).toContainText(`Net+${s.netOrders}`);
  const lossAnswer = (await (await atLoss).json()) as Answer;
  expect(lossAnswer.at.quantity).toBe(packs.firstLoss);
  const lost = lossAnswer.at.lost.orders[0];
  const row = block.getByTestId(`packs-lost-${lost.position}`);
  const another = lost.customerName === STORE && lost.orderId !== order.orderId;
  // The row of one shape: store (another order of the store named is said to be another), queue, the day it is due,
  // the tag "Becomes short" with its icon, the ingredient it lacks and its baskets, then "Why?".
  const ingredient = lost.shortOf[0].partName.replace(/\s*\([^)]*\)\s*$/, '');
  const [y, m, d] = lost.committedShipDate.slice(0, 10).split('-').map(Number);
  const day = new Date(Date.UTC(y, m - 1, d))
    .toLocaleDateString('en-GB', { weekday: 'short', day: 'numeric', month: 'short', timeZone: 'UTC' })
    .replace(',', '');
  const store = another ? `Another ${STORE} order` : lost.customerName;
  await expect(row).toHaveText(
    new RegExp(
      `^${store}, queue ${lost.position}, due ${day}, Becomes short, lacks ${ingredient}, ${lost.remainingBaskets} baskets?\\. Why\\?$`,
      'i',
    ),
    { timeout: 30_000 },
  );
  await expect(row.locator('.pk-tag svg')).toHaveCount(1);
  // The reason it becomes short, said once above the rows.
  await expect(block.getByTestId('packs-reason')).toHaveText(
    new RegExp(`made ready by this receipt, takes? the ${ingredient} (this order needs|these orders need)\\.$`, 'i'),
  );
  if (another)
    await expect(block.getByTestId('packs-still-freed')).toHaveText(
      `${STORE}, queue ${order.position}, is still freed at ${packs.firstLoss} packs.`,
    );

  // The minus and plus beside the box.
  await block.getByRole('button', { name: '1 pack more' }).click();
  await expect(slider).toHaveValue(String(packs.firstLoss + 1));
  await block.getByRole('button', { name: '1 pack fewer' }).click();
  await expect(slider).toHaveValue(String(packs.firstLoss));

  // The full shipment: gained, lost and net.
  await slider.focus();
  await page.keyboard.press('End');
  await expect(slider).toHaveValue(String(full));
  const w = stepAt(packs.steps, full);
  await expect(slider).toHaveAttribute(
    'aria-valuetext',
    `${full} packs: ${w.ordersGained} orders become ready, ${w.ordersLost} ready orders become short, net +${w.netOrders} orders; all of the late ${full}`,
  );
  await expect(block.getByTestId('packs-figures')).toContainText(
    `Become ready+${w.ordersGained}+${w.basketsGained} baskets${w.gainedDueNow > 0 ? ` · ${w.gainedDueNow} due now` : ''}`,
  );
  await expect(block.getByTestId('packs-figures')).toContainText(`Become short${w.ordersLost}${w.basketsLost} baskets`);
  await expect(block.getByTestId('packs-figures')).toContainText(`Net+${w.netOrders}+${w.netBaskets} baskets`);
  await oneBar(page);
  await expect(block.getByTestId('packs-rows')).toBeVisible({ timeout: 30_000 });
  await block.getByRole('button', { name: 'Why?' }).first().click();
  await expect(block.getByTestId('packs-rows')).toContainText(
    'Orders ahead of it in the queue that this receipt makes ready now take the ',
  );

  // The four stops on the track, each a button showing its quantity and named for what it is, the late shipment it is
  // a quantity of beside it, the first loss beside the last quantity before it; at each, once the control rests, one
  // sentence says what that quantity frees and costs. The fewest for the order marked is the button that ends the
  // sentence about it.
  const safe = packs.firstLoss - 1;
  const stops = block.getByRole('group', { name: 'Go to a quantity' }).getByRole('button');
  await expect(stops).toHaveText([dueFrom, safe, packs.firstLoss, full].map(String));
  const names = [
    `${dueFrom} of the late ${full}: the fewest that free all ${blocked} orders due now`,
    `${safe} of the late ${full}: the last before a ready order becomes short`,
    `${packs.firstLoss}: the first that makes a ready order short`,
    `${full}: all of the late ${full}`,
  ];
  for (const [i, name] of names.entries()) await expect(stops.nth(i)).toHaveAccessibleName(name);
  await expect(block.getByTestId('packs-stop-fewest')).toHaveText(`Go to ${fewest} packs`);
  const said = block.getByTestId('packs-said');
  const at = stepAt(packs.steps, safe);
  const next = stepAt(packs.steps, safe + 1);
  await block.getByTestId('packs-stop-safe').click();
  await expect(slider).toHaveValue(String(safe));
  await expect(block.getByTestId('packs-stop-safe')).toHaveAttribute('aria-pressed', 'true');
  // At the last quantity before the first loss one sentence explains it: the point of the pair where the two make the
  // same net and different orders ready, else the sentence at the stop.
  if (at.netOrders === next.netOrders && at.ordersGained !== next.ordersGained) {
    await expect(block.getByTestId('packs-point')).toHaveText(
      new RegExp(
        `^At ${safe} packs ${at.ordersGained} orders become ready and none short; at ${safe + 1}, ${next.ordersGained} become ready and .* short\\. The total has not changed\\. Which orders you can pack has\\.$`,
      ),
    );
    await expect(said).toHaveCount(0);
  } else {
    await expect(said).toHaveText(
      `At ${safe} packs, ${at.ordersGained} orders become ready, ${at.gainedDueNow} of them due now, and no ready order becomes short; 1 pack more makes ${next.ordersLost === 1 ? 'a ready order' : `${next.ordersLost} ready orders`} short.`,
    );
  }
  // Moved off the stops, past the first loss, nothing is said, while it moves or once it rests.
  await slider.focus();
  await page.keyboard.press('ArrowRight');
  await page.keyboard.press('ArrowRight');
  await expect(slider).toHaveValue(String(safe + 2));
  await expect(said).toHaveCount(0);
  await block.getByTestId('packs-stop-whole').click();
  await expect(slider).toHaveValue(String(full));
  await expect(said).toHaveText(
    `All ${full} packs: ${w.ordersGained} orders become ready, ${w.gainedDueNow} of them due now, and ${w.ordersLost} ready orders become short, net +${w.netOrders} orders.`,
  );
  await oneBar(page);
  await block.getByTestId('packs-stop-fewest').click();
  await expect(slider).toHaveValue(String(fewest));
  await expect(block.getByTestId('packs-stop-fewest')).toBeFocused();
  await expect(said).toContainText(`At ${fewest} packs, `);

  expect(changes.map((r) => `${r.method()} ${r.url()}`)).toEqual([]);
  expect(failed).toEqual([]);
  expect(consoleErrors).toEqual([]);
});

// Under the tiles at the top of the view, one line says the boundary of the shipment the control shows: its line
// stands from the first paint as plain words that lead to the control, then, from the control's own answer (one read
// for both) and without moving what is under it, "8 of the late 440 free all 3 due now, and the 120th makes a ready
// order short." in ink with its figures in weight 600, as the other case beside the shipment the rules lead with, on one
// line at a desk's width. Its link "Compare 119 and 120 packs", by mouse or by keys, brings the control under the
// page's header at the last quantity before the first loss, whatever it was moved to, with the focus on the stop at
// the first loss, so one Enter shows the first ready order made short. Every figure is read from the route's answer.
test('says the boundary under the tiles, and its link lands on 119 with 120 one Enter away', async ({ page }, testInfo) => {
  test.setTimeout(240_000);
  const consoleErrors: string[] = [];
  const firstReads: string[] = [];
  page.on('console', (m) => {
    if (m.type() === 'error') consoleErrors.push(m.text());
  });
  page.on('request', (r) => {
    const u = new URL(r.url());
    if (u.pathname.endsWith('/packs') && !u.searchParams.has('quantity')) firstReads.push(r.url());
  });
  const first = page.waitForResponse(
    (r) => new URL(r.url()).pathname.endsWith('/packs') && new URL(r.url()).searchParams.has('orderId'),
    { timeout: 150_000 },
  );
  await page.goto(`./#/shortages/${episodeId}`);
  const line = page.getByTestId('packs-link-line');
  await expect(line).toBeVisible({ timeout: 60_000 });
  // Seen before its figures are in: plain words that lead to the control, and where the options stand then. Whether
  // the figures are in is read in the same step as the words, and as where the options stand, so that an answer
  // landing between two reads is never taken for the other state.
  const optionsTop = async () => (await page.getByTestId('option-cards').boundingBox())?.y ?? null;
  const early = await line.evaluate((el) => ({
    filled: !!el.querySelector('[data-testid="packs-boundary"]'),
    words: (el.textContent ?? '').replace(/\s+/g, ' ').trim(),
  }));
  let before: number | null = null;
  if (!early.filled) {
    expect(early.words).toMatch(/^(If .+ (do|does) not arrive: how|How) many of the late \d+ are enough\?$/);
    await expect(page.getByTestId('option-cards')).toBeVisible({ timeout: 60_000 });
    const then = await page.evaluate(() => ({
      filled: !!document.querySelector('[data-testid="packs-boundary"]'),
      top: document.querySelector('[data-testid="option-cards"]')?.getBoundingClientRect().y ?? null,
    }));
    if (!then.filled) before = then.top;
  }
  const answer = (await (await first).json()) as Answer;
  const detail = (await (await page.request.get(SHORTAGE)).json()) as {
    shortage: { figures: { blockedOrders: { overdue: number; today: number } } };
  };
  const { packs } = answer;
  const most = Math.max(...packs.steps.map((s) => s.gainedDueNow));
  const dueFrom = packs.steps.find((s) => s.gainedDueNow === most)!.from;
  const blocked = detail.shortage.figures.blockedOrders.overdue + detail.shortage.figures.blockedOrders.today;
  expect(most).toBe(blocked);
  expect(dueFrom).toBeLessThan(packs.firstLoss);
  const boundary = page.getByTestId('packs-boundary');
  await expect(boundary).toBeVisible({ timeout: 60_000 });
  const linkWords = `Compare ${packs.firstLoss - 1} and ${packs.firstLoss} packs`;
  await expect(boundary).toHaveText(
    new RegExp(
      `^(If .+ (do|does) not arrive: )?${dueFrom} of the late ${packs.fullQuantity} free all ${blocked} due now, and the ${ordinal(packs.firstLoss)} makes a ready order short\\. ${linkWords}$`,
    ),
  );
  // In ink, its figures in weight 600; only "Compare ..." is a link.
  const look = await boundary.evaluate((p) => ({
    color: getComputedStyle(p).color,
    body: getComputedStyle(document.body).color,
    figures: [...p.querySelectorAll('[data-figure]')].map((f) => [f.textContent, getComputedStyle(f).fontWeight]),
  }));
  expect(look.color).toBe(look.body);
  expect(look.figures).toEqual([
    [String(dueFrom), '600'],
    [String(blocked), '600'],
    [ordinal(packs.firstLoss), '600'],
  ]);
  const link = page.getByRole('button', { name: linkWords });
  await expect(link).toHaveCount(1);
  // Filling in its figures moved nothing under it (Firefox may report the same place a few hundred-thousandths of a
  // pixel apart).
  if (before !== null) expect(await optionsTop()).toBeCloseTo(before, 2);
  // The first thing under the tiles, on one line at a desk's width, the options at most 80 px under the tiles.
  const m = await page.evaluate(() => {
    const box = (s: string) => document.querySelector(s)!.getBoundingClientRect();
    const p = document.querySelector('[data-testid="packs-boundary"]')!;
    return {
      first: document.querySelector('[data-testid="shortage-result"]')!.nextElementSibling?.firstElementChild?.getAttribute('data-testid'),
      lines: Math.round(p.getBoundingClientRect().height / parseFloat(getComputedStyle(p).lineHeight)),
      gap: box('[data-testid="option-cards"]').top - box('[data-testid="shortage-result"]').bottom,
    };
  });
  expect(m.first).toBe('packs-link-line');
  if (testInfo.project.name !== 'phone') {
    expect(m.lines, 'the boundary on one line').toBe(1);
    expect(m.gap, 'the options at most 80 px under the tiles').toBeLessThanOrEqual(80);
  }
  // One read of the control's answer for the line and the control both.
  const block = page.getByTestId('packs');
  await expect(block.getByTestId('packs-fewest')).toBeVisible({ timeout: 60_000 });
  expect(firstReads).toHaveLength(1);

  // By mouse, the control moved elsewhere first: it comes to the last quantity before the first loss, under the page's
  // header, the stop at the first loss focused and in view; one Enter shows the first ready order made short.
  const slider = block.getByRole('slider', { name: NAME });
  const loss = block.getByTestId('packs-stop-loss');
  const inView = async (el: typeof loss) => {
    const b = await el.boundingBox();
    return !!b && b.y >= 0 && b.y + b.height <= page.viewportSize()!.height;
  };
  await block.getByRole('textbox', { name: `Packs received, from 0 to ${packs.fullQuantity}` }).fill('30');
  await expect(slider).toHaveValue('30');
  await page.evaluate(() => window.scrollTo(0, 0));
  await link.click();
  await expect(slider).toHaveValue(String(packs.firstLoss - 1));
  await expect(loss).toBeFocused();
  await expect.poll(() => inView(loss)).toBe(true);
  await expect.poll(() => inView(page.getByTestId('packs-heading'))).toBe(true);
  await expect(block.getByTestId('packs-figures')).toContainText('Become short00 baskets');
  // The line above the track says what the reader can do, and what Enter gives from the mark that has the focus.
  await expect(block.getByTestId('packs-how')).toContainText('Drag, press + or -, type, or press a mark.');
  await expect(block.getByTestId('packs-how-enter')).toBeVisible();
  await expect(block.getByTestId('packs-how-enter')).toHaveText(`Enter gives ${packs.firstLoss}.`);
  await page.keyboard.press('Enter');
  await expect(slider).toHaveValue(String(packs.firstLoss));
  await expect(block.getByTestId('packs-how-enter')).toBeHidden();
  const s = stepAt(packs.steps, packs.firstLoss);
  await expect(block.getByTestId('packs-figures')).toContainText(`Become short${s.ordersLost}`);
  await expect(block.getByTestId('packs-rows').getByRole('listitem')).toHaveCount(s.ordersLost, { timeout: 60_000 });
  // By keys: Tab from the control before it reaches the link, and Enter does the same.
  await page.evaluate(() => window.scrollTo(0, 0));
  await link.evaluate((el) => {
    const probe = document.createElement('button');
    probe.textContent = 'before';
    probe.dataset.probe = '1';
    el.before(probe);
    probe.focus();
  });
  await page.keyboard.press('Tab');
  await expect(link).toBeFocused();
  await page.locator('[data-probe="1"]').evaluate((el) => el.remove());
  await page.keyboard.press('Enter');
  await expect(slider).toHaveValue(String(packs.firstLoss - 1));
  await expect(loss).toBeFocused();
  await expect.poll(() => inView(loss)).toBe(true);
  expect(consoleErrors).toEqual([]);
});

// From the board: "See the shortage" opens the view with the control on the last quantity before the first loss, with
// no ready order made short there.
test('opens from the board on the last quantity before the first loss', async ({ page }) => {
  test.setTimeout(240_000);
  const first = page.waitForResponse(
    (r) => new URL(r.url()).pathname.endsWith('/packs') && new URL(r.url()).searchParams.has('orderId'),
    { timeout: 200_000 },
  );
  await page.goto('./');
  await page.getByRole('link', { name: 'See the shortage' }).or(page.getByRole('button', { name: 'See the shortage' })).first().click({ timeout: 90_000 });
  const answer = (await (await first).json()) as Answer;
  const block = page.getByTestId('packs');
  await expect(block.getByRole('slider', { name: NAME })).toHaveValue(String(answer.packs.firstLoss - 1), { timeout: 60_000 });
  expect(stepAt(answer.packs.steps, answer.packs.firstLoss - 1).ordersLost).toBe(0);
  await expect(block.getByTestId('packs-figures')).toContainText('Become short00 baskets');
  await expect(block.getByTestId('packs-stop-safe')).toHaveAttribute('aria-pressed', 'true');
});

// Why this order?, under the late shipment's count and the order named there, in the table of a fresh start: the order
// is named before any press, with nothing read for it; pressed, it opens that real order that receiving the whole
// shipment would make short, the first of the shortage's own list, as before and after: "Now",
// ready, with what it needs and what is left at its turn as its evidence gives them; "With all 440 packs received",
// short, with what it misses and what is left at its turn; then the orders the shipment makes ready that take it first,
// both as the packs answer at the full quantity gives them; its two reads start on the press. Then the stop at the first loss finds one ready order made
// short. Every figure is read from the route's own answers, so the test holds under either reading of the 21st day.
test('shows one ready order the late shipment makes short, and the first loss at its stop', async ({ page }) => {
  test.setTimeout(240_000);
  const consoleErrors: string[] = [];
  const failed: string[] = [];
  const reads: string[] = [];
  page.on('console', (m) => {
    if (m.type() === 'error') consoleErrors.push(m.text());
  });
  page.on('response', (r) => {
    if (r.status() >= 400) failed.push(`${r.status()} ${r.url()}`);
  });
  page.on('request', (r) => {
    const u = new URL(r.url());
    if (u.pathname.endsWith('/evidence') || u.searchParams.has('quantity')) reads.push(`${u.pathname}${u.search}`);
  });
  const first = page.waitForResponse(
    (r) => new URL(r.url()).pathname.endsWith('/packs') && new URL(r.url()).searchParams.has('orderId'),
    { timeout: 150_000 },
  );
  await page.goto(`./#/shortages/${episodeId}`);
  const answer = (await (await first).json()) as Answer;
  type Ship = {
    shipmentId: string;
    lines: { partId: string; quantity: number }[];
    whatItFrees: {
      ordersLost: number;
      lostOrders: {
        orders: { orderId: string; position: number; customerName: string; shortOf: { partId: string; partName: string }[] }[];
      };
    };
  };
  const detail = (await (await page.request.get(SHORTAGE)).json()) as {
    shortage: { partId: string };
    evidence: { inbound: Ship[] };
  };
  const late = detail.evidence.inbound.find((s) => s.shipmentId === answer.packs.shipmentId)!;
  const one = late.whatItFrees.lostOrders.orders[0];
  const part = one.shortOf[0];
  const full = answer.packs.fullQuantity;
  await expect(page.getByTestId('packs-fewest')).toBeVisible({ timeout: 150_000 });
  expect(reads.filter((r) => r.includes(one.orderId) || r.endsWith(`quantity=${full}`))).toEqual([]);

  // Before any press the order is named under the count, from the shortage's own answer, and nothing is read for it.
  await expect(page.getByTestId('result-all-dates-one')).toHaveText(
    new RegExp(`^${escape(one.customerName)} · ships \\w{3} \\d{1,2} Dec · short of gingerbread cookies$`),
  );
  expect(reads.filter((r) => r.includes(one.orderId) || r.endsWith(`quantity=${full}`))).toEqual([]);
  const button = page.getByTestId('result-all-dates-show-one');
  await expect(button).toHaveText('Why this order?');
  await button.click();
  await expect(button).toHaveAttribute('aria-expanded', 'true');
  const panel = page.getByTestId('show-one');
  await expect(panel.getByTestId('show-one-order')).toContainText(`${one.customerName} · queue ${one.position} · due `);
  expect(late.whatItFrees.lostOrders.orders.map((o) => o.customerName)).toContain(one.customerName);
  // Before: as the order's evidence gives it.
  const evidence = (await (await page.request.get(`api/v1/orders/${one.orderId}/evidence`)).json()) as {
    parts: { partId: string; needed: number; availableAtTurn: number }[];
  };
  const needs = evidence.parts.find((p) => p.partId === part.partId)!;
  const left = needs.availableAtTurn === 0 ? 'None are' : `${needs.availableAtTurn} (is|are)`;
  await expect(panel.getByTestId('show-one-now')).toContainText('NowReady');
  await expect(panel.getByTestId('show-one-before')).toHaveText(
    new RegExp(`^Needs ${needs.needed} packs? of gingerbread cookies\\. ${left} left at its turn\\.$`),
    { timeout: 60_000 },
  );
  // After: as the packs answer at the full quantity gives it.
  const at = (await (
    await page.request.get(`${SHORTAGE}/packs?shipmentId=${answer.packs.shipmentId}&quantity=${full}`, { timeout: 120_000 })
  ).json()) as { at: { lost: { orders: { orderId: string; shortOf: { partId: string; needed: number; availableAtTurn: number; shortfall: number; takenBy: { total: number; orders: { customerName: string; position: number }[] } }[] }[] } } };
  const lacking = at.at.lost.orders.find((o) => o.orderId === one.orderId)!.shortOf.find((p) => p.partId === part.partId)!;
  const taken = lacking.takenBy;
  expect(lacking.shortfall, 'what it misses is what it needs less what is left at its turn').toBe(lacking.needed - lacking.availableAtTurn);
  expect(lacking.shortfall).toBeGreaterThanOrEqual(1);
  await expect(panel.getByTestId('show-one-with-all')).toContainText(`With all ${full} packs receivedShort`);
  const leftAfter = lacking.availableAtTurn === 0 ? 'None are' : `${lacking.availableAtTurn} ${lacking.availableAtTurn === 1 ? 'is' : 'are'}`;
  await expect(panel.getByTestId('show-one-after')).toHaveText(
    `Missing ${lacking.shortfall} ${lacking.shortfall === 1 ? 'pack' : 'packs'} of gingerbread cookies. ${leftAfter} left at its turn.`,
    { timeout: 120_000 },
  );
  await expect(panel.getByTestId('show-one-takers')).toHaveText(
    `${taken.total} orders the packs make ready come earlier in the queue and take the gingerbread cookies first, the nearest ${taken.orders[0].customerName} (queue ${taken.orders[0].position}).`,
  );
  await expect(panel).toHaveAttribute('aria-busy', 'false');
  await expect(panel.getByTestId('show-one-why')).toContainText(
    `These ${late.whatItFrees.ordersLost} were ready: the packs make orders earlier in the queue ready, and those take the gingerbread cookies first. Counted over all `,
  );
  expect(reads.filter((r) => r.includes(one.orderId))).toHaveLength(1);
  // At its end, beside "Show on the board": "Compare 119 and 120 packs", which lands on the control at the last
  // quantity before the first loss, the stop at the first loss focused, one Enter from it.
  const compare = panel.getByRole('button', { name: `Compare ${answer.packs.firstLoss - 1} and ${answer.packs.firstLoss} packs` });
  await expect(compare).toBeVisible();
  const slider = page.getByTestId('packs').getByRole('slider', { name: NAME });
  await page.getByTestId('packs').getByTestId('packs-stop-whole').click();
  await expect(slider).toHaveValue(String(full));
  await compare.click();
  await expect(slider).toHaveValue(String(answer.packs.firstLoss - 1));
  await expect(page.getByTestId('packs-stop-loss')).toBeFocused();
  await expect(page.getByTestId('packs-stop-loss')).toBeInViewport();
  await page.keyboard.press('Enter');
  await expect(slider).toHaveValue(String(answer.packs.firstLoss));
  await page.evaluate(() => window.scrollTo(0, 0));
  // Pressed again, it closes.
  await button.click();
  await expect(panel).toHaveCount(0);

  // The stop at the first loss: one ready order made short.
  const block = page.getByTestId('packs');
  await block.getByTestId('packs-stop-loss').click();
  await expect(block.getByRole('slider', { name: NAME })).toHaveValue(String(answer.packs.firstLoss));
  const lost = stepAt(answer.packs.steps, answer.packs.firstLoss).ordersLost;
  expect(lost).toBe(1);
  await expect(block.getByTestId('packs-rows').getByRole('listitem')).toHaveCount(lost, { timeout: 60_000 });
  // The sentence under the pair: the point of the pair where the two make the same net, else the sentence at the stop.
  const safeStep = stepAt(answer.packs.steps, answer.packs.firstLoss - 1);
  const lossStep = stepAt(answer.packs.steps, answer.packs.firstLoss);
  if (safeStep.netOrders === lossStep.netOrders && safeStep.ordersGained !== lossStep.ordersGained) {
    await expect(block.getByTestId('packs-point')).toContainText(`; at ${answer.packs.firstLoss}, `);
    await expect(block.getByTestId('packs-said')).toHaveCount(0);
  } else await expect(block.getByTestId('packs-said')).toContainText(`At ${answer.packs.firstLoss} packs, `);
  expect(failed).toEqual([]);
  expect(consoleErrors).toEqual([]);
});
