import { expect, test, type Page, type Request } from '@playwright/test';

// "What if this order went first?" in the "Why not?" panel of a fresh start. Lakeview Supermarket's order (queue 93) is
// short only because earlier orders took its candy canes: the button stands under the sentence that says why, and its
// answer names the order that becomes ready and the order that pays, read here from the route's own answer, with
// gained, lost and net together and "Nothing is recorded.". Hilltop General Store's order (queue 308) has no lasting
// stock: no button, and the sentence that going first would not help is there before any press. Snowcap Outfitters'
// order (queue 98) ships the day after the planning date and keeps that date for the shelf-life check. Every request a
// look makes is a read, and the plan and the workspace's revision are as they were. The words are the page's own,
// held here.

const LAKEVIEW = 'ee05a91c-f442-4a86-847b-0d0cd7c277d9';
const HILLTOP = '3f33fc5b-b8ea-40ab-a868-42bc5e026fba';
const SNOWCAP = '0832d2ad-0f72-459f-932e-6c301bafbc00';
const BUTTON = 'What if this order went first?';
const NOT_HELPED =
  'Going first would not help: even at the front of the queue, not enough of the honey roasted cashews in stock lasts long enough for its ship date.';
// The page's limit for an effect, in milliseconds: the engine's own limit of one second.
const EFFECT_LIMIT_MS = 1_000;

interface LookOrder {
  customerName: string;
  position: number;
  dueGroup: string;
  remainingBaskets: number;
}
interface Look {
  context: { planId: string; revision: number };
  order: LookOrder & { stateFirst: string; keepsShipDate: boolean };
  ordersGained: number;
  ordersLost: number;
  basketsGained: number;
  basketsLost: number;
  lost: { total: number; orders: LookOrder[] };
  recorded: boolean;
}

const baskets = (n: number) => `${n} ${n === 1 ? 'basket' : 'baskets'}`;

/** The plan id and the workspace's revision as GET /board gives them now. */
async function planNow(page: Page) {
  const r = await page.request.get('api/v1/board');
  expect(r.status()).toBe(200);
  const b = (await r.json()) as { context: { planId: string; revision: number } };
  return `${b.context.planId} ${b.context.revision}`;
}

function changesOf(page: Page) {
  const changes: Request[] = [];
  page.on('request', (r) => {
    if (r.method() !== 'GET' && !new URL(r.url()).pathname.endsWith('/workspace')) changes.push(r);
  });
  return changes;
}

const looksOf = (page: Page) => {
  const asked: string[] = [];
  page.on('request', (r) => {
    if (/\/orders\/[^/]+\/first$/.test(new URL(r.url()).pathname)) asked.push(r.url());
  });
  return asked;
};

test('names who becomes ready and who pays, within the limit for an effect, recording nothing', async ({ page }) => {
  test.setTimeout(120_000);
  const changes = changesOf(page);
  const asked = looksOf(page);
  await page.goto(`./#/orders/${LAKEVIEW}`);
  const why = page.getByTestId('evidence-first-line');
  await expect(why).toBeVisible({ timeout: 60_000 });
  const button = page.getByTestId('order-first-button');
  await expect(button).toHaveText(BUTTON);
  await expect(button).toBeVisible();
  // Under the sentence that says why.
  const [whyBox, buttonBox] = [await why.boundingBox(), await button.boundingBox()];
  expect(buttonBox!.y).toBeGreaterThan(whyBox!.y + whyBox!.height - 1);
  expect(asked).toEqual([]);
  const before = await planNow(page);

  const answered = page.waitForResponse((r) => /\/orders\/[^/]+\/first$/.test(new URL(r.url()).pathname));
  const t0 = Date.now();
  await button.click();
  const response = await answered;
  const ms = Date.now() - t0;
  test.info().annotations.push({ type: 'look-ms', description: String(ms) });
  expect(response.status()).toBe(200);
  expect(ms).toBeLessThan(EFFECT_LIMIT_MS);
  const look = (await response.json()) as Look;
  expect(look.recorded).toBe(false);
  expect(look.order.stateFirst).toBe('ready');
  expect(look.ordersLost).toBeGreaterThan(0);

  const result = page.getByTestId('order-first-result');
  await expect(result.getByTestId('order-first-line')).toHaveText(
    `At the front of the queue, Lakeview Supermarket's order could be packed: ${baskets(look.order.remainingBaskets)}.`,
  );
  // Who pays: the count, then each order as a row of the packs control's shape, with the tag "Becomes short".
  const payer = look.lost.orders[0];
  const pays = result.getByTestId('order-first-lost');
  await expect(pays).toContainText(
    look.lost.total === 1 ? '1 ready order would become short:' : `${look.lost.total} ready orders would become short:`,
  );
  await expect(pays.getByTestId(`order-first-lost-${payer.position}`)).toHaveText(
    new RegExp(`^${payer.customerName}, queue ${payer.position}, due \\w{3} \\d+ \\w{3}, Becomes short, (lacks .+, )?${baskets(payer.remainingBaskets)}$`),
  );
  await expect(result.getByTestId('order-first-net')).toHaveCSS('font-weight', '600');
  await expect(result.getByTestId('order-first-balance')).toContainText(
    `Gained ${look.ordersGained} ${look.ordersGained === 1 ? 'order' : 'orders'} (${baskets(look.basketsGained)}), lost ${look.ordersLost} ${look.ordersLost === 1 ? 'order' : 'orders'} (${baskets(look.basketsLost)}). Net:`,
  );
  await expect(result.getByTestId('order-first-balance')).toContainText('Nothing is recorded.');
  await expect(result).not.toContainText('keeps its ship date');
  await expect(result.getByTestId('order-first-rules')).toContainText(
    'This order first, then committed ship date, then date placed. Shelf life: 21 days, last day',
  );
  // The block is whole inside the panel's window.
  const panel = await page.getByTestId('evidence-panel').boundingBox();
  const box = await page.getByTestId('order-first').boundingBox();
  expect(box!.x).toBeGreaterThanOrEqual(panel!.x - 0.5);
  expect(box!.x + box!.width).toBeLessThanOrEqual(panel!.x + panel!.width + 0.5);

  expect(changes.map((r) => `${r.method()} ${r.url()}`)).toEqual([]);
  expect(await planNow(page)).toBe(before);
});

test('says before any press that going first would not help an order whose stock does not last', async ({ page }) => {
  const asked = looksOf(page);
  await page.goto(`./#/orders/${HILLTOP}`);
  await expect(page.getByTestId('evidence-first-line')).toBeVisible({ timeout: 60_000 });
  await expect(page.getByTestId('order-first-not-helped')).toHaveText(NOT_HELPED);
  await expect(page.getByTestId('order-first-button')).toHaveCount(0);
  expect(asked).toEqual([]);
});

test('says an order due after the planning date keeps its ship date for the shelf-life check', async ({ page }) => {
  await page.goto(`./#/orders/${SNOWCAP}`);
  await expect(page.getByTestId('evidence-first-line')).toBeVisible({ timeout: 60_000 });
  await page.getByTestId('order-first-button').click();
  const line = page.getByTestId('order-first-line');
  await expect(line).toContainText(
    "At the front of the queue, Snowcap Outfitters' order could be packed: 1 basket. It keeps its ship date of Sat 12 Dec for the shelf-life check.",
  );
});
