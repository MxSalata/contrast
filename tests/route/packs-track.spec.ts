import { expect, test, type Locator, type Page } from '@playwright/test';
import { candyCanesEpisode } from './shortages';

// How many packs are enough, drawn as a track, in the shortage view of a fresh start: a thin stem behind the slider at
// each quantity it marks (the fewest that free the orders due now, the last before a ready order becomes short, the
// first that makes one short, and the whole shipment), the quantities over it as buttons, and their captions under it,
// or a legend under it where they do not fit side by side (a phone). Each stem stands where the browser's own slider
// puts that quantity: a press at a stem leaves the control within one pack of it, in Chromium, Firefox and WebKit. No
// two numbers and no two captions overlap, and each stays inside the slider's width; the figures follow right under
// them. Each number goes to its quantity, and the figures read the route's own answer there. The keys reach the
// sentence's "Go to" button, the marks in order, then the slider; "Compare 119 and 120 packs" leaves the first loss's
// button focused, one Enter away. Under forced colours the slider still moves by keys. Every figure is read from the
// route's answer, so the spec holds under either reading of the shelf life's last day. Projects: desktop and phone in
// Chromium, packs-track-firefox and packs-track-webkit (playwright.config.ts).

let episodeId = '';
test.beforeEach(async ({ request }) => {
  episodeId = await candyCanesEpisode(request);
});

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
type Answer = {
  packs: { fullQuantity: number; firstLoss: number; steps: Step[] };
  order: { fewest: number };
};
const stepAt = (steps: Step[], n: number) => steps.find((s) => s.from <= n && n <= s.to)!;
const signed = (n: number) => (n > 0 ? `+${n}` : String(n));
const baskets = (n: number, sign = false) => `${sign ? signed(n) : n} ${Math.abs(n) === 1 ? 'basket' : 'baskets'}`;

/** The view opened on the candy canes' shortage, with the route's first answer for the control. */
async function open(page: Page): Promise<{ answer: Answer; block: Locator; slider: Locator; quantities: number[] }> {
  const first = page.waitForResponse(
    (r) => new URL(r.url()).pathname.endsWith('/packs') && new URL(r.url()).searchParams.has('orderId'),
    { timeout: 150_000 },
  );
  await page.goto(`./#/shortages/${episodeId}`);
  const answer = (await (await first).json()) as Answer;
  const block = page.getByTestId('packs');
  await expect(block.getByTestId('packs-track')).toBeVisible({ timeout: 150_000 });
  const { steps, firstLoss, fullQuantity } = answer.packs;
  const most = Math.max(...steps.map((s) => s.gainedDueNow));
  const due = steps.find((s) => s.gainedDueNow === most)!.from;
  return {
    answer,
    block,
    slider: block.locator('input[type="range"]'),
    quantities: [due, firstLoss - 1, firstLoss, fullQuantity],
  };
}

type Box = { x: number; y: number; width: number; height: number };
const boxes = async (l: Locator): Promise<Box[]> =>
  l.evaluateAll((els) =>
    els.map((e) => {
      const r = e.getBoundingClientRect();
      return { x: r.x, y: r.y, width: r.width, height: r.height };
    }),
  );
/** Whether boxes overlap side by side, sorted by their left edge. */
const overlapping = (list: Box[]) =>
  [...list]
    .sort((a, b) => a.x - b.x)
    .some((b, i, all) => i > 0 && b.x < all[i - 1]!.x + all[i - 1]!.width - 0.5);

test('draws its marks over the slider, each where the browser puts its quantity', async ({ page }, testInfo) => {
  test.setTimeout(240_000);
  const phone = testInfo.project.name === 'phone';
  const { answer, block, slider, quantities } = await open(page);
  const track = block.getByTestId('packs-track');
  // (a) Numbers over the track with captions under it at a desk's width; the captions folded into a legend on a phone.
  await expect(track).toHaveAttribute('data-mode', phone ? 'legend' : 'positioned');
  const numbers = block.getByRole('group', { name: 'Go to a quantity' }).getByRole('button');
  await expect(numbers).toHaveText(quantities.map(String));
  await slider.scrollIntoViewIfNeeded();

  // (c) No two numbers and no two captions overlap; each inside the slider's width; each number at least 24 by 24,
  // 28 by 28 on a phone.
  const range = (await slider.boundingBox())!;
  const inside = (b: Box) => b.x >= range.x - 0.5 && b.x + b.width <= range.x + range.width + 0.5;
  const numberBoxes = await boxes(numbers);
  expect(overlapping(numberBoxes), 'two numbers overlap').toBe(false);
  expect(numberBoxes.filter((b) => !inside(b)), 'numbers outside the slider').toEqual([]);
  const least = phone ? 28 : 24;
  expect(numberBoxes.filter((b) => b.width < least - 0.5 || b.height < least - 0.5), 'numbers too small').toEqual([]);
  const under = phone ? block.getByTestId('packs-legend') : block.getByTestId('packs-captions');
  if (!phone) {
    const captionBoxes = await boxes(under.locator('.pk-caption'));
    expect(captionBoxes).toHaveLength(3);
    expect(overlapping(captionBoxes), 'two captions overlap').toBe(false);
    expect(captionBoxes.filter((b) => !inside(b)), 'captions outside the slider').toEqual([]);
  } else {
    // The legend's lines, hidden from a reader of words as the captions are (the buttons carry the words).
    await expect(under).toHaveAttribute('aria-hidden', 'true');
    await expect(under.locator('li')).toHaveCount(3);
  }
  await expect(block.getByTestId(phone ? 'packs-captions' : 'packs-legend')).toHaveCount(0);

  // (d) The figures right under the captions, or the legend, or the strip's key where it is drawn below them: at most
  // 16 px between the lowest of these and the figures.
  const figures = (await block.getByTestId('packs-figures').boundingBox())!;
  const marksAbove = [(await under.boundingBox())!];
  const key = block.getByTestId('packs-strip-key');
  if ((await key.count()) > 0) marksAbove.push((await key.boundingBox())!);
  const lowest = Math.max(...marksAbove.map((b) => b.y + b.height));
  const room = figures.y - lowest;
  expect(room, 'the room between the marks and the figures').toBeGreaterThanOrEqual(0);
  expect(room, 'the room between the marks and the figures').toBeLessThanOrEqual(16);

  // (b) The browser's own slider puts each quantity at its stem: a press on the slider at the stem's centre leaves the
  // control within one pack of every quantity the stem marks.
  const stems = block.locator('.pk-stem');
  const marks = (await stems.evaluateAll((els) => els.map((e) => e.getAttribute('data-quantities') ?? ''))).map((q) =>
    q.split(' ').map(Number),
  );
  expect(marks.flat()).toEqual(quantities);
  for (const [i, qs] of marks.entries()) {
    await slider.scrollIntoViewIfNeeded();
    const stem = (await stems.nth(i).boundingBox())!;
    const r = (await slider.boundingBox())!;
    await page.mouse.click(stem.x + stem.width / 2, r.y + r.height / 2);
    const value = Number(await slider.inputValue());
    for (const q of qs) expect(Math.abs(value - q), `a press at the stem of ${q} gives ${value}`).toBeLessThanOrEqual(1);
  }

  // (e) Each number goes to its quantity, and the figures read the route's answer there.
  const box = block.getByRole('textbox', { name: `Packs received, from 0 to ${answer.packs.fullQuantity}` });
  for (const [i, q] of quantities.entries()) {
    await numbers.nth(i).click();
    await expect(box).toHaveValue(String(q));
    await expect(numbers.nth(i)).toHaveAttribute('aria-pressed', 'true');
    const s = stepAt(answer.packs.steps, q);
    const tiles = block.getByTestId('packs-figures');
    await expect(tiles).toContainText(`Become ready${signed(s.ordersGained)}${baskets(s.basketsGained, true)}`);
    await expect(tiles).toContainText(`Become short${s.ordersLost}${baskets(s.basketsLost)}`);
    await expect(tiles).toContainText(`Net${signed(s.netOrders)}${baskets(s.netBaskets, true)}`);
  }
});

test('is reached by keys in the order drawn, and lands "Compare" on the first loss', async ({ page }) => {
  test.setTimeout(240_000);
  const { answer, block, slider, quantities } = await open(page);
  const numbers = block.getByRole('group', { name: 'Go to a quantity' }).getByRole('button');
  // (f) Tab from the sentence's button reaches the marks in order of quantity, then the slider.
  const go = block.getByTestId('packs-stop-fewest');
  await expect(go).toHaveText(`Go to ${answer.order.fewest} packs`);
  await go.focus();
  for (const [i, q] of quantities.entries()) {
    await page.keyboard.press('Tab');
    await expect(numbers.nth(i), `the mark at ${q} after ${i + 1} Tab`).toBeFocused();
  }
  await page.keyboard.press('Tab');
  await expect(slider).toBeFocused();
  // "Compare 119 and 120 packs", the control moved elsewhere first: the first loss's button focused and in view, and
  // one Enter shows the ready orders it makes short.
  await block.getByRole('textbox', { name: `Packs received, from 0 to ${answer.packs.fullQuantity}` }).fill('30');
  await page.evaluate(() => window.scrollTo(0, 0));
  const first = answer.packs.firstLoss;
  await page
    .getByRole('button', { name: `Compare ${first - 1} and ${first} packs` })
    .first()
    .click();
  const loss = block.getByTestId('packs-stop-loss');
  await expect(loss).toBeFocused();
  await expect(loss).toBeInViewport({ ratio: 1 });
  await expect(slider).toHaveValue(String(first - 1));
  await page.keyboard.press('Enter');
  await expect(slider).toHaveValue(String(first));
  const s = stepAt(answer.packs.steps, first);
  await expect(block.getByTestId('packs-figures')).toContainText(`Become short${s.ordersLost}`);
});

test('still moves by keys under forced colours', async ({ page }) => {
  test.setTimeout(240_000);
  await page.emulateMedia({ forcedColors: 'active' });
  const { slider, quantities } = await open(page);
  // (g) The system's own slider, moved by the keys as before.
  await slider.focus();
  await expect(slider).toHaveValue(String(quantities[1]));
  await page.keyboard.press('ArrowRight');
  await expect(slider).toHaveValue(String(quantities[2]));
  await page.keyboard.press('Home');
  await expect(slider).toHaveValue('0');
  await page.keyboard.press('End');
  await expect(slider).toHaveValue(String(quantities[3]));
});
