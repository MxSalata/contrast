import { expect, test, type Locator, type Page, type Response } from '@playwright/test';
import { candyCanesEpisode } from './shortages';

// The last quantity before the first ready order becomes short beside the first that makes one short, in the shortage
// view of a fresh start: a small table under the packs control's figures, named by its caption, with Become ready,
// Become short and Net at each of the two quantities, and one line under it naming the order the first loss makes short.
// "Compare 119 and 120 packs" brings it whole into view with the figures and the first loss's button, at three desk
// sizes, light and dark. Every cell is the route's own answer at the two quantities, and the line names the order nearest
// the front of the queue in the route's own answer at the first loss: nothing is written in, so the spec holds under
// either reading of the shelf life's last day. The table does not change or move while the control does; the line gives
// way to the control's own rows where its quantity makes an order short. A table to a reader of words, with no stop for
// the keys. On a phone it fits the card with no sideways scroll. Projects: desktop and phone in Chromium,
// packs-pair-firefox and packs-pair-webkit (playwright.config.ts).

let episodeId = '';
test.beforeEach(async ({ request }) => {
  episodeId = await candyCanesEpisode(request);
});

type Step = { from: number; to: number; ordersGained: number; ordersLost: number; netOrders: number };
type Answer = { packs: { firstLoss: number; fullQuantity: number; steps: Step[] }; order: { customerName: string } | null };
type Order = { orderId: string; customerName: string; position: number };
type AtAnswer = { at: { quantity: number; lost: { total: number; orders: Order[] } } };
const stepAt = (steps: Step[], n: number) => steps.find((s) => s.from <= n && n <= s.to)!;
const signed = (n: number) => (n > 0 ? `+${n}` : String(n));
const ordinal = (n: number) =>
  `${n}${n % 100 >= 11 && n % 100 <= 13 ? 'th' : n % 10 === 1 ? 'st' : n % 10 === 2 ? 'nd' : n % 10 === 3 ? 'rd' : 'th'}`;
const packsRead = (r: Response, field: string) =>
  new URL(r.url()).pathname.endsWith('/packs') && new URL(r.url()).searchParams.has(field);

/**
 * The view opened from the board's "See the shortage" (on a phone, at its address), with the route's first answer for
 * the control and its answer at the first loss, which the page asks for once the first is in.
 */
async function open(
  page: Page,
  phone: boolean,
): Promise<{ answer: Answer; at: AtAnswer['at']; block: Locator; pair: Locator; slider: Locator }> {
  const first = page.waitForResponse((r) => packsRead(r, 'orderId'), { timeout: 200_000 });
  const atFirst = page.waitForResponse((r) => packsRead(r, 'quantity'), { timeout: 200_000 });
  if (phone) await page.goto(`./#/shortages/${episodeId}`);
  else {
    await page.goto('./');
    const see = page
      .getByRole('region', { name: 'Shortages' })
      .getByTestId(`shortage-${episodeId}`)
      .getByRole('link', { name: 'See the shortage' });
    await expect(see).toBeVisible({ timeout: 60_000 });
    await see.click();
  }
  const answer = (await (await first).json()) as Answer;
  const atResponse = await atFirst;
  expect(new URL(atResponse.url()).searchParams.get('quantity')).toBe(String(answer.packs.firstLoss));
  const at = ((await atResponse.json()) as AtAnswer).at;
  const block = page.getByTestId('packs');
  const pair = block.getByTestId('packs-pair');
  await expect(pair).toBeVisible({ timeout: 150_000 });
  return { answer, at, block, pair, slider: block.locator('input[type="range"]') };
}

/** The table's rows as text, cell by cell. */
const cellsOf = (pair: Locator) =>
  pair.locator('tr').evaluateAll((rows) => rows.map((r) => [...r.querySelectorAll('th, td')].map((c) => c.textContent)));
const topOf = async (l: Locator) => (await l.boundingBox())!.y + (await l.page().evaluate(() => window.scrollY));

test('sets the route\'s two quantities side by side, in view after "Compare"', async ({ page }, testInfo) => {
  test.setTimeout(300_000);
  const phone = testInfo.project.name === 'phone';
  const { answer, at, block, pair, slider } = await open(page, phone);
  const first = answer.packs.firstLoss;

  // (d) A table named by its caption: three column headers, two row headers, nothing in it the keys stop at.
  const caption = await pair.locator('caption').innerText();
  expect(caption).toMatch(new RegExp(`^The first ${first - 1} of the late ${answer.packs.fullQuantity} cost no ready order; the ${ordinal(first)} costs (one|\\d+)\\.$`));
  const table = page.getByRole('table', { name: caption });
  await expect(table).toBeVisible();
  await expect(table.getByRole('columnheader')).toHaveText(['Become ready', 'Become short', 'Net']);
  await expect(table.getByRole('rowheader')).toHaveText([`${first - 1} packs`, `${first} packs`]);
  expect(await table.locator('button, a, input, select, [tabindex]').count()).toBe(0);

  // (b) Each cell is the route's answer at its quantity; the line names the order nearest the front of the queue in
  // the route's answer at the first loss.
  const row = (q: number) => {
    const s = stepAt(answer.packs.steps, q);
    return [`${q} packs`, signed(s.ordersGained), String(s.ordersLost), signed(s.netOrders)];
  };
  expect((await cellsOf(pair)).slice(1)).toEqual([row(first - 1), row(first)]);
  expect(stepAt(answer.packs.steps, first - 1).netOrders).toBe(stepAt(answer.packs.steps, first).netOrders);
  expect(at.quantity).toBe(first);
  const nearest = [...at.lost.orders].sort((a, b) => a.position - b.position)[0]!;
  const line = pair.getByTestId('packs-pair-short');
  await expect(line).toBeVisible({ timeout: 30_000 });
  await expect(line).toContainText(`queue ${nearest.position}`);
  const another = answer.order?.customerName === nearest.customerName;
  await expect(line).toContainText(
    another
      ? `Order${at.lost.total > 1 ? 's' : ''} made short at ${first} packs: another ${nearest.customerName} order, queue ${nearest.position}`
      : `Order${at.lost.total > 1 ? 's' : ''} made short at ${first} packs: ${nearest.customerName}, queue ${nearest.position}`,
  );

  if (phone) {
    // (e) Inside the card, no sideways scroll at 412 and at 360 wide, no figure cell wrapped, nothing clipped.
    for (const width of [412, 360]) {
      await page.setViewportSize({ width, height: 915 });
      await pair.scrollIntoViewIfNeeded();
      const m = await pair.evaluate((p) => {
        const card = p.closest('[data-testid="packs"]')!.getBoundingClientRect();
        const r = p.querySelector('table')!.getBoundingClientRect();
        const cells = [...p.querySelectorAll('tbody td, tbody th')] as HTMLElement[];
        const lineHeight = (e: HTMLElement) => parseFloat(getComputedStyle(e).lineHeight);
        return {
          inside: r.left >= card.left - 0.5 && r.right <= card.right + 0.5,
          overflow: document.documentElement.scrollWidth - window.innerWidth,
          wrapped: cells.filter((c) => c.getBoundingClientRect().height > 2 * lineHeight(c)).map((c) => c.textContent),
          clipped: ([...p.querySelectorAll('caption, th, td, [data-testid="packs-pair-short"]')] as HTMLElement[])
            .filter((e) => e.scrollHeight > e.clientHeight + 1 || e.scrollWidth > e.clientWidth + 1)
            .map((e) => e.textContent),
        };
      });
      expect(m.inside, `the table inside the card at ${width}`).toBe(true);
      expect(m.overflow, `no sideways scroll at ${width}`).toBeLessThanOrEqual(0);
      expect(m.wrapped, `no figure wrapped at ${width}`).toEqual([]);
      expect(m.clipped, `nothing clipped at ${width}`).toEqual([]);
    }
    return;
  }

  // (a) After "Compare", light and dark, at three desk sizes (Chromium; Firefox and WebKit at 1280 by 800): the
  // table, the figures and the first loss's button whole in view, the heading under the page's header.
  const sizes =
    testInfo.project.name === 'desktop'
      ? [
          [1280, 800],
          [1366, 768],
          [1536, 864],
        ]
      : [[1280, 800]];
  const schemes = ['light', 'dark'] as const;
  for (const [width, height] of sizes) {
    for (const scheme of schemes) {
      await page.setViewportSize({ width: width!, height: height! });
      await page.emulateMedia({ colorScheme: scheme });
      await slider.fill('30');
      await page.evaluate(() => window.scrollTo(0, 0));
      const where = `at ${width} by ${height}, ${scheme}`;
      await page
        .getByRole('button', { name: `Compare ${first - 1} and ${first} packs` })
        .first()
        .click();
      const loss = block.getByTestId('packs-stop-loss');
      await expect(loss).toBeFocused();
      await expect(slider).toHaveValue(String(first - 1));
      await expect(pair, `the pair in view ${where}`).toBeInViewport({ ratio: 1 });
      await expect(block.getByTestId('packs-figures'), `the figures in view ${where}`).toBeInViewport({ ratio: 1 });
      await expect(loss, `the first loss in view ${where}`).toBeInViewport({ ratio: 1 });
      await expect(line, `the line in view ${where}`).toBeInViewport({ ratio: 1 });
      const header = await page.evaluate(() => document.querySelector('header')?.getBoundingClientRect().bottom ?? 0);
      expect((await block.getByTestId('packs-heading').boundingBox())!.y, `under the header ${where}`).toBeGreaterThanOrEqual(
        header - 1,
      );
      // The caption on one line at a desk's width.
      const lines = await pair.locator('caption').evaluate((c) =>
        Math.round(c.getBoundingClientRect().height / parseFloat(getComputedStyle(c).lineHeight)),
      );
      expect(lines, `the caption on one line ${where}`).toBe(1);
    }
  }
});

test('stays as it is while the control moves, and gives way to the rows where the control makes an order short', async ({
  page,
}, testInfo) => {
  test.skip(testInfo.project.name === 'phone', 'Moved at a desk size; the phone is measured above.');
  test.setTimeout(300_000);
  const { answer, block, pair, slider } = await open(page, false);
  const first = answer.packs.firstLoss;
  const line = pair.getByTestId('packs-pair-short');
  await expect(line).toBeVisible({ timeout: 30_000 });
  await page.getByRole('button', { name: `Compare ${first - 1} and ${first} packs` }).first().click();
  await expect(slider).toHaveValue(String(first - 1));
  const text = await pair.locator('table').innerText();
  const top = await topOf(pair);
  const numbers = block.getByRole('group', { name: 'Go to a quantity' }).getByRole('button');
  // (c) Each number pressed, and ArrowRight from the last safe quantity: the table's words and its place unchanged.
  const due = Number(await numbers.first().innerText());
  const steps: [string, () => Promise<void>, number][] = [
    [`the mark at ${due}`, () => numbers.first().click(), due],
    [`the mark at ${answer.packs.fullQuantity}`, () => numbers.last().click(), answer.packs.fullQuantity],
    [`the mark at ${first}`, () => block.getByTestId('packs-stop-loss').click(), first],
    [`the mark at ${first - 1}`, () => block.getByTestId('packs-stop-safe').click(), first - 1],
    [
      `ArrowRight from ${first - 1}`,
      async () => {
        await slider.focus();
        await page.keyboard.press('ArrowRight');
      },
      first,
    ],
  ];
  for (const [what, act, q] of steps) {
    await act();
    await expect(slider, what).toHaveValue(String(q));
    await page.waitForTimeout(500);
    expect(await pair.locator('table').innerText(), `the table's words after ${what}`).toBe(text);
    expect(Math.abs((await topOf(pair)) - top), `the table's place after ${what}`).toBeLessThan(1);
    const short = stepAt(answer.packs.steps, q).ordersLost > 0;
    if (short) {
      await expect(line, `no line after ${what}`).toHaveCount(0);
      await expect(block.getByTestId('packs-rows'), `the rows after ${what}`).toBeVisible({ timeout: 30_000 });
    } else await expect(line, `the line after ${what}`).toBeVisible();
  }
});
