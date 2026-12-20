import { expect, test, type Page } from '@playwright/test';
import { candyCanesEpisode } from './shortages';

// The strip over the slider of "How many packs are enough?", in the shortage view of a fresh start: for every quantity
// of the late delivery, how many orders that are ready now become short, as a bar over each run that makes some short.
// Every bar is the count the route's own answer gives at each quantity it covers, and every quantity with some short is
// under a bar. The strip stands directly over the slider's groove, as wide as the slider, at most 16 px high with its
// margin. The few quantities from the last before the first loss to where the losses never stop are magnified clear of
// the track, under the name Magnified, a cell each, filled exactly where the answer has some short. A press on the
// strip moves the slider to the quantity under it and the marker follows; a press on a magnified cell moves it to that
// cell's quantity. A reader of words hears the strip as one sentence naming the last quantity before the first loss.
// Where the control rests on the last quantity before the first loss, and on the first loss, one sentence says that the
// total has not changed, only where the answer's two nets are equal and the orders made ready differ. Every figure is
// read from the route's answer, so the spec holds under either reading of the shelf life's last day. Projects: desktop
// and phone.

let episodeId = '';
test.beforeEach(async ({ request }) => {
  episodeId = await candyCanesEpisode(request);
});

type Step = { from: number; to: number; ordersGained: number; ordersLost: number; netOrders: number };
type Answer = {
  packs: { fullQuantity: number; firstLoss: number | null; lossAtEveryQuantityFrom: number | null; steps: Step[] };
};
const stepAt = (steps: Step[], n: number) => steps.find((s) => s.from <= n && n <= s.to)!;

async function open(page: Page) {
  const first = page.waitForResponse(
    (r) => new URL(r.url()).pathname.endsWith('/packs') && new URL(r.url()).searchParams.has('orderId'),
    { timeout: 150_000 },
  );
  await page.goto(`./#/shortages/${episodeId}`);
  const answer = (await (await first).json()) as Answer;
  const block = page.getByTestId('packs');
  await expect(block.getByTestId('packs-track')).toBeVisible({ timeout: 150_000 });
  return { answer, block, slider: block.locator('input[type="range"]'), strip: block.getByTestId('packs-strip') };
}

test('draws over the slider what every quantity costs in ready orders, from the answer', async ({ page }) => {
  test.setTimeout(240_000);
  const { answer, block, slider, strip } = await open(page);
  const { steps, fullQuantity: full, firstLoss, lossAtEveryQuantityFrom: every } = answer.packs;
  expect(firstLoss, 'the late delivery makes some ready order short').not.toBeNull();
  const first = firstLoss!;

  // (a) Every bar is the answer's count at each quantity it covers, and every quantity with some short has a bar.
  const bars = await strip
    .locator('.pk-strip-bar')
    .evaluateAll((els) => els.map((e) => [Number(e.getAttribute('data-from')), Number(e.getAttribute('data-to')), Number(e.getAttribute('data-lost'))]));
  const covered = new Map<number, number>();
  for (const [from, to, lost] of bars) for (let q = from!; q <= to!; q += 1) covered.set(q, lost!);
  for (let q = 0; q <= full; q += 1) expect(covered.get(q) ?? 0, `ready orders short at ${q}`).toBe(stepAt(steps, q).ordersLost);

  // (b) Directly over the groove, as wide as the slider, at most 16 px with its margin, under the numbers. Its key, a
  // line under the track, says what the bars count; on a desk it stands below the first screen of a fresh shortage view,
  // so it adds no height to what that screen shows.
  const key = block.getByTestId('packs-strip-key');
  await expect(key).toHaveText('Bars: ready orders made short at each quantity');
  if (test.info().project.name === 'desktop') {
    const top = await key.evaluate((e) => e.getBoundingClientRect().top + window.scrollY);
    expect(top, 'the key is below the first screen').toBeGreaterThanOrEqual(page.viewportSize()!.height);
  }
  await strip.scrollIntoViewIfNeeded();
  const sb = (await strip.boundingBox())!;
  const groove = (await block.locator('.pk-groove').boundingBox())!;
  const range = (await slider.boundingBox())!;
  expect(sb.height + 2).toBeLessThanOrEqual(16);
  expect(Math.abs(groove.y - (sb.y + sb.height))).toBeLessThanOrEqual(2.5);
  expect(Math.abs(sb.x - range.x)).toBeLessThan(1);
  expect(Math.abs(sb.width - range.width)).toBeLessThan(1);
  const numbers = await block.locator('.pk-num').evaluateAll((els) => els.map((e) => e.getBoundingClientRect().bottom));
  for (const bottom of numbers) expect(bottom).toBeLessThanOrEqual(sb.y + 0.5);
  const kb = (await key.boundingBox())!;
  expect(kb.y).toBeGreaterThanOrEqual(groove.y + groove.height);
  expect(kb.height, 'the key is one line').toBeLessThanOrEqual(20);

  // (c) The magnified few: from the last quantity before the first loss to where the losses never stop, named as a
  // magnified view and standing clear of the track: over the strip, never on it, in the numbers' row after the first
  // loss's number where there is room and in a row of their own at the track's right end where there is not (a phone).
  // The numbers of the last quantity before the first loss and of the first loss stand at least 4 px apart.
  const inset = block.getByTestId('packs-inset');
  const pair = await block
    .locator('.pk-num[data-testid="packs-stop-safe"], .pk-num[data-testid="packs-stop-loss"]')
    .evaluateAll((els) => els.map((e) => e.getBoundingClientRect()).map((r) => ({ left: r.left, right: r.right })));
  if (pair.length === 2) expect(pair[1]!.left - pair[0]!.right, 'room between 119 and 120').toBeGreaterThanOrEqual(4);
  // They are magnified where at most eight quantities span them.
  const magnified =
    every !== null &&
    every > first &&
    every - first + 2 <= 8 &&
    steps.some((s) => s.ordersLost === 0 && s.to >= first && s.from < every);
  if (!magnified) await expect(inset).toHaveCount(0);
  else {
    await expect(inset).toBeVisible();
    await expect(inset).toContainText(/^Magnified/);
    const ib = (await inset.boundingBox())!;
    expect(ib.y + ib.height, 'over the strip, not on it').toBeLessThanOrEqual(sb.y + 0.5);
    expect(ib.x + ib.width).toBeLessThanOrEqual(sb.x + sb.width + 0.5);
    if (pair.length === 2 && (await inset.getAttribute('data-at')) === 'numbers')
      expect(ib.x, 'after the first loss\'s number').toBeGreaterThanOrEqual(pair[1]!.right);
    else expect(Math.abs(ib.x + ib.width - (sb.x + sb.width)), 'at the track\'s right end').toBeLessThanOrEqual(1);
    const cells = await inset
      .locator('.pk-inset-cell')
      .evaluateAll((els) => els.map((e) => [Number((e as HTMLElement).dataset.cell), (e as HTMLElement).dataset.short === 'true']));
    expect(cells).toEqual(
      Array.from({ length: every - first + 2 }, (_, i) => first - 1 + i).map((q) => [q, stepAt(steps, q).ordersLost > 0]),
    );
  }

  // (d) A reader of words hears the strip as one sentence, from the last quantity before the first loss.
  await expect(strip.getByTestId('packs-strip-words')).toHaveText(new RegExp(`^No ready order becomes short up to ${first - 1} packs; `));
  await expect(strip.getByTestId('packs-strip-bars')).toHaveAttribute('aria-hidden', 'true');

  // (e) Presses on the strip move the slider to the quantity under the press; the marker follows.
  for (const q of [Math.round(full / 2), full]) {
    const x = sb.x + 10 + (q / full) * (sb.width - 20);
    await page.mouse.click(x, sb.y + sb.height - 2);
    await expect.poll(async () => Math.abs(Number(await slider.inputValue()) - q)).toBeLessThanOrEqual(1);
    const marker = (await strip.getByTestId('packs-strip-marker').boundingBox())!;
    expect(Math.abs(marker.x + marker.width / 2 - x)).toBeLessThanOrEqual(2);
  }
  if ((await inset.count()) === 1) {
    const none = stepAt(steps, first + 1).ordersLost === 0 ? first + 1 : first + 2;
    await inset.locator(`.pk-inset-cell[data-cell="${none}"]`).click();
    await expect(slider).toHaveValue(String(none));
    await expect(block.getByTestId('packs-point')).toHaveCount(0);
  }

  // (f) The point of the pair at the last quantity before the first loss and at the first loss, only where it is true.
  const before = stepAt(steps, first - 1);
  const after = stepAt(steps, first);
  await block.getByTestId('packs-stop-loss').click();
  if (before.netOrders === after.netOrders && before.ordersGained !== after.ordersGained) {
    await expect(block.getByTestId('packs-point')).toHaveText(
      new RegExp(
        `^At ${first - 1} packs ${before.ordersGained} orders? becomes? ready and .* short; at ${first}, ${after.ordersGained} becomes? ready and .* short\\. The total has not changed\\. Which orders you can pack has\\.$`,
      ),
    );
    // It takes the place of the sentence at the stop, which would say the same in other words.
    await expect(block.getByTestId('packs-said')).toHaveCount(0);
  } else {
    await expect(block.getByTestId('packs-said')).toHaveText(new RegExp(`^At ${first} `));
    await expect(block.getByTestId('packs-point')).toHaveCount(0);
  }
});
