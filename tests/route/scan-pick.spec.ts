import { randomUUID } from 'node:crypto';
import { test, expect, type APIRequestContext, type Page } from '@playwright/test';

// Scan to pick on the packing list, on a start with the release of the orders due now, through the real gateway: the
// first line's lot typed and Enter ticks that line, its order's heading and the bar's count; a later lot of an
// ingredient the release takes is refused with the release's own lot to use first; the pick is still there after a
// reload. The line picked has its Picked cell in the window, below the header and the bar (on a phone after a tap on
// Pick), the lot whose first line is farthest down the list too; on a desktop the bar stays right under the header
// while the list scrolls. The two buttons beside the field try a scan as a scanner sends it: the next lot due is
// picked and its message in the production is named beside it, and a later lot the list names is refused, with the
// bar no taller than after the pick. Every lot and figure is read from
// the release's answers, never typed here. The test undoes its picks at the end; the reset's test, in the desktop
// project only, releases the orders due now again after it.
// The lot codes print as a page of their own after the sheet, A4 and Letter, and a code read into the field picks.

const pagePath = process.env.CONTRAST_PAGE_PATH || '/contrast/';
const api = `${pagePath.replace(/\/$/, '')}/api/v1`;
const FIELD = 'Scan or type a lot';

type Pick = { partId: string; lotId: string; quantity: number; expiry: string };
type Order = { position: number; orderId: string; customerName: string; picks: Pick[] };

async function openList(page: Page): Promise<string> {
  await page.goto(pagePath);
  await expect(page.getByTestId('board-summary')).toBeVisible({ timeout: 120_000 });
  const link = page.locator('[data-kit-tour="release"] [data-testid$="-packing-list"]').first();
  await expect(link, 'a release with its packing list: this test needs a start with a release').toBeVisible({
    timeout: 60_000,
  });
  await link.click();
  await expect(page.getByRole('textbox', { name: FIELD })).toBeVisible({ timeout: 60_000 });
  return decodeURIComponent(/#\/releases\/([^/]+)\/packing/.exec(page.url())![1]);
}

const change = (request: APIRequestContext, path: string, data: object) =>
  request.post(`${api}${path}`, {
    data,
    headers: { 'X-Contrast-Request': '1', 'Idempotency-Key': randomUUID(), 'Content-Type': 'application/json' },
  });

async function undoAll(request: APIRequestContext, releaseId: string) {
  const list = await (await request.get(`${api}/releases/${releaseId}/picks`)).json();
  for (const p of list.picks as { pickId: string; state: string }[])
    if (p.state === 'picked') expect((await change(request, `/releases/${releaseId}/picks/${p.pickId}/undo`, {})).status()).toBe(200);
}

async function ordersOf(request: APIRequestContext, releaseId: string): Promise<Order[]> {
  const answer = await (await request.get(`${api}/releases/${releaseId}`)).json();
  return [...(answer.release.orders as Order[])].sort((a, b) => a.position - b.position);
}

/** A free lot that may ship, of an ingredient the release takes, outside it, expiring after the release's own lot. */
async function laterLot(request: APIRequestContext, orders: Order[]) {
  const all = orders.flatMap((o) => o.picks);
  const inRelease = new Set(all.map((k) => k.lotId));
  for (const partId of [...new Set(all.map((k) => k.partId))]) {
    const own = all.filter((k) => k.partId === partId).sort((a, b) => a.expiry.localeCompare(b.expiry))[0];
    const answer = await (await request.get(`${api}/parts/${partId}/next-lot`)).json();
    const later = (answer.candidates as { lotId: string; freeQuantity: number; expiry: string | null }[]).find(
      (l) => !inRelease.has(l.lotId) && l.freeQuantity > 0 && (l.expiry ?? '').slice(0, 10) > own.expiry.slice(0, 10),
    );
    if (later) return { lot: later.lotId, own: own.lotId };
  }
  return null;
}

/**
 * Where a Picked cell stands once it has been brought into view: below the header and the bar, above the window's foot,
 * and inside the box the orders' table scrolls sideways in.
 */
async function standing(page: Page, cell: ReturnType<Page['locator']>) {
  await expect
    .poll(
      () =>
        cell.evaluate((el) => {
          const r = el.getBoundingClientRect();
          const header = document.querySelector('.app-header')!.getBoundingClientRect().bottom;
          const bar = document.querySelector('[data-testid="scan-bar"]')!.getBoundingClientRect().bottom;
          let box = el.parentElement;
          while (box && !(box.scrollWidth > box.clientWidth && getComputedStyle(box).overflowX !== 'visible'))
            box = box.parentElement;
          const side = box ? box.getBoundingClientRect() : { left: 0, right: window.innerWidth };
          return {
            belowBars: r.top >= Math.max(header, bar),
            aboveFoot: r.bottom <= window.innerHeight,
            inside: r.left >= Math.max(0, side.left) && r.right <= Math.min(window.innerWidth, side.right),
          };
        }),
      { timeout: 10_000 },
    )
    .toEqual({ belowBars: true, aboveFoot: true, inside: true });
}

/** The lot whose first line in queue order is the farthest down the list, with that line's place. */
function farthestLot(orders: Order[]) {
  const first = new Map<string, { position: number; index: number; at: number }>();
  let at = 0;
  for (const o of orders)
    o.picks.forEach((k, index) => {
      at += 1;
      if (!first.has(k.lotId)) first.set(k.lotId, { position: o.position, index, at });
    });
  const [lotId, where] = [...first].sort((a, b) => b[1].at - a[1].at)[0];
  return { lotId, ...where };
}

test('a typed lot picks its first line, a later lot is refused with the lot to use first, and the pick stays after a reload', async ({
  page,
}, testInfo) => {
  test.setTimeout(300_000);
  const releaseId = await openList(page);
  await undoAll(page.request, releaseId);
  await page.reload();
  const field = page.getByRole('textbox', { name: FIELD });
  await expect(field).toBeVisible({ timeout: 60_000 });
  const orders = await ordersOf(page.request, releaseId);
  const lines = (await (await page.request.get(`${api}/releases/${releaseId}/picks`)).json()).lines as number;
  const count = page.getByTestId('scan-count');
  await expect(count).toHaveText(`0 of ${lines} lines picked`);

  const first = orders[0];
  const lot = first.picks[0].lotId.slice(0, 8);
  const phone = /phone/.test(testInfo.project.name);
  await field.fill(lot);
  if (phone) await page.getByTestId('scan-pick').tap();
  else await field.press('Enter');
  const row = page.getByTestId(`packing-pick-${first.position}-0`);
  await expect(row.getByRole('img', { name: /^Picked at / })).toBeVisible({ timeout: 30_000 });
  await expect(page.getByTestId(`packing-order-${first.position}`).getByTestId('order-progress')).toHaveText(
    new RegExp(`^(1 of ${first.picks.length} picked|All 1 picked)$`),
  );
  await expect(count).toHaveText(`1 of ${lines} lines picked`);
  await expect(page.getByTestId('scan-said')).toContainText(`Picked ${first.picks[0].quantity} from lot ${lot}`);
  // The line's Picked cell, with its tick, is in the window: below the header and the bar, above the window's foot,
  // and inside the box the orders' table scrolls sideways in (on a phone, after a tap that closes the keyboard).
  await standing(page, row.locator('[data-pick-line]'));
  if (!phone) {
    await expect(field).toBeFocused();
    await expect(field).toHaveValue('');
  }
  // The same for the lot whose first line is farthest down the list: brought from the top of the page, its line is
  // in view only when it is scrolled to after the sentence above it is drawn.
  const far = farthestLot(orders);
  await page.evaluate(() => window.scrollTo(0, 0));
  await field.fill(far.lotId);
  if (phone) await page.getByTestId('scan-pick').tap();
  else await field.press('Enter');
  const farRow = page.getByTestId(`packing-pick-${far.position}-${far.index}`);
  await expect(farRow.getByRole('img', { name: /^Picked at / })).toBeVisible({ timeout: 30_000 });
  await expect(count).toHaveText(`2 of ${lines} lines picked`);
  await standing(page, farRow.locator('[data-pick-line]'));

  const later = await laterLot(page.request, orders);
  expect(later, 'a free lot outside the release that expires after a lot the release takes').not.toBeNull();
  await field.fill(later!.lot.slice(0, 8));
  await field.press('Enter');
  await expect(page.getByTestId('scan-refused')).toContainText(`Not picked. Use lot ${later!.own.slice(0, 8)} first`, {
    timeout: 30_000,
  });
  await expect(count).toHaveText(`2 of ${lines} lines picked`);

  await page.reload();
  await expect(page.getByTestId(`packing-pick-${first.position}-0`).getByRole('img', { name: /^Picked at / })).toBeVisible({
    timeout: 60_000,
  });

  if (!phone) {
    // The bar stays right under the header while the list scrolls to its last order.
    await page.getByTestId(`packing-order-${orders.at(-1)!.position}`).scrollIntoViewIfNeeded();
    const gap = await page.evaluate(() => {
      const header = document.querySelector('.app-header')!.getBoundingClientRect();
      const bar = document.querySelector('[data-testid="scan-bar"]')!.getBoundingClientRect();
      return { bar: bar.top, header: header.bottom, scrolled: window.scrollY };
    });
    expect(gap.scrolled).toBeGreaterThan(0);
    expect(Math.abs(gap.bar - gap.header)).toBeLessThanOrEqual(1);
  }
  await undoAll(page.request, releaseId);
});

test('the two buttons try a scan without a scanner: the next lot due is picked and names its message, a later lot is refused', async ({
  page,
}, testInfo) => {
  test.setTimeout(300_000);
  const releaseId = await openList(page);
  await undoAll(page.request, releaseId);
  await page.reload();
  await expect(page.getByRole('textbox', { name: FIELD })).toBeVisible({ timeout: 60_000 });
  const orders = await ordersOf(page.request, releaseId);
  const list = await (await page.request.get(`${api}/releases/${releaseId}/picks`)).json();
  const first = orders[0];
  const k = first.picks[0];
  const phone = /phone/.test(testInfo.project.name);
  const bar = page.getByTestId('scan-bar');
  const height = () => bar.evaluate((el) => el.getBoundingClientRect().height);

  // The next lot due: the first line of the first order, sent as a scanner sends its printed code.
  const next = page.getByTestId('scan-try-next');
  await expect(next).toHaveText(`Next lot due ${k.lotId.slice(0, 8)}`, { timeout: 30_000 });
  const sent = page.waitForRequest((r) => r.method() === 'POST' && r.url().endsWith(`/releases/${releaseId}/picks`));
  await next.click();
  expect((await sent).postDataJSON()).toEqual({ code: `${releaseId} ${k.partId} ${k.lotId}`, source: 'page' });
  const row = page.getByTestId(`packing-pick-${first.position}-0`);
  await expect(row.getByRole('img', { name: /^Picked at / })).toBeVisible({ timeout: 30_000 });
  const said = page.getByTestId('scan-said');
  await expect(said).toContainText(`Picked ${k.quantity} from lot ${k.lotId.slice(0, 8)}`);
  await expect(page.getByTestId('scan-count')).toHaveText(`1 of ${list.lines} lines picked`);
  // Beside the pick, its message in the product's production; on a local install linked to the product's trace of it.
  const trace = said.getByTestId('scan-trace');
  await expect(trace).toHaveText(/^Message \d+$/);
  const session = Number((await trace.textContent())!.replace('Message ', ''));
  const mode = (await (await page.request.get(`${api}/workspace`)).json()).mode;
  if (mode !== 'demo')
    expect(await trace.getAttribute('href')).toMatch(new RegExp(`/EnsPortal\\.VisualTrace\\.zen\\?SESSIONID=${session}&`));
  else expect(await trace.getAttribute('href')).toBeNull();
  // Undo and the message are drawn whole beside the sentence, which wraps instead where the line is narrow (a phone).
  for (const [name, el] of [
    ['Undo', said.getByTestId('scan-undo')],
    ['the message', trace],
  ] as const) {
    const box = await el.evaluate((e) => {
      const label = e.querySelector('.mantine-Button-label') ?? e;
      return { width: e.getBoundingClientRect().width, inner: label.scrollWidth, shown: label.clientWidth };
    });
    expect(box.inner, `${name} is drawn whole: ${JSON.stringify(box)}`).toBeLessThanOrEqual(box.shown + 1);
    expect(box.inner, `${name} is drawn whole: ${JSON.stringify(box)}`).toBeLessThanOrEqual(box.width + 1);
  }
  await standing(page, row.locator('[data-pick-line]'));
  const picked = await height();

  // A later lot the instance names: refused with the release's own lot to use first; nothing is picked.
  const later = page.getByTestId('scan-try-later');
  const tried = list.tryRefused.find((t: { reason: string }) => t.reason === 'earlier_lot_first');
  expect(tried, 'the list names a later lot to try').toBeTruthy();
  await expect(later).toHaveText(`A later lot ${tried.lotId.slice(0, 8)}`);
  await later.click();
  await expect(page.getByTestId('scan-refused')).toContainText('Not picked. Use lot ', { timeout: 30_000 });
  await expect(page.getByTestId('scan-count')).toHaveText(`1 of ${list.lines} lines picked`);
  await expect(page.getByTestId('pick-mark')).toHaveCount(1);
  // The refusal keeps to one slim line: the bar is no taller than after the pick, and at a desktop's size it keeps
  // to its field and one line of answer.
  const refusedHeight = await height();
  expect(refusedHeight).toBeLessThanOrEqual(picked + 1);
  if (!phone) expect(refusedHeight).toBeLessThanOrEqual(112);
  await undoAll(page.request, releaseId);
});

/** How many pages a PDF has: its page objects, as the browser writes them. */
const pagesOf = (pdf: Buffer) => (pdf.toString('latin1').match(/\/Type\s*\/Page(?![s\w])/g) ?? []).length;

test('the lot codes print as one page more after the sheet, and a code read into the field picks its lot', async ({
  page,
}, testInfo) => {
  test.skip(testInfo.project.name !== 'desktop', 'The print is made by Chromium, at the desktop size.');
  test.setTimeout(300_000);
  const releaseId = await openList(page);
  await undoAll(page.request, releaseId);
  await page.reload();
  await expect(page.getByRole('textbox', { name: FIELD })).toBeVisible({ timeout: 60_000 });
  const orders = await ordersOf(page.request, releaseId);
  const lots = new Set(orders.flatMap((o) => o.picks.map((k) => k.lotId)));
  const section = page.getByTestId('lot-codes');
  await expect(section.getByTestId('lot-qr')).toHaveCount(
    lots.size + (await (await page.request.get(`${api}/releases/${releaseId}/picks`)).json()).tryRefused.length,
    { timeout: 30_000 },
  );
  // On paper the codes begin a page of their own: the page count alone cannot tell this from codes run on after the sheet.
  await page.emulateMedia({ media: 'print' });
  expect(await section.evaluate((e) => getComputedStyle(e).breakBefore)).toBe('page');
  await page.emulateMedia({ media: null });
  for (const format of ['A4', 'Letter'] as const) {
    const withCodes = pagesOf(await page.pdf({ format, printBackground: true }));
    await page.addStyleTag({ content: '.packing-codes { display: none !important; }' });
    const without = pagesOf(await page.pdf({ format, printBackground: true }));
    expect(withCodes, `the ${format} print: the codes take one page of their own`).toBe(without + 1);
    await page.reload();
    await expect(section.getByTestId('lot-qr').first()).toBeAttached({ timeout: 60_000 });
  }
  // On screen the codes are folded until opened; the first is the lot of the first line, and its code picks that line.
  const toggle = page.getByTestId('lot-codes-toggle');
  await expect(toggle).toHaveAttribute('aria-expanded', 'false');
  await expect(section.getByTestId('lot-qr').first()).toBeHidden();
  await toggle.click();
  const first = section.getByTestId('lot-code').first();
  await expect(first).toBeVisible();
  // Brought into view, the codes' heading stops below the scan bar; every code of a row ends on the same line.
  await toggle.evaluate((el) => el.scrollIntoView({ block: 'start' }));
  const placed = await page.evaluate(() => {
    const bar = parseFloat(getComputedStyle(document.documentElement).getPropertyValue('--packing-scan-now')) || 0;
    const header = parseFloat(getComputedStyle(document.documentElement).getPropertyValue('--app-header-now')) || 0;
    const toggleTop = document.querySelector('[data-testid="lot-codes-toggle"]')!.getBoundingClientRect().top;
    const rows = new Map<number, Set<number>>();
    for (const li of document.querySelectorAll('.packing-codes-grid li')) {
      const top = Math.round(li.getBoundingClientRect().top);
      const note = Math.round(li.querySelector('.packing-code-note')!.getBoundingClientRect().top);
      rows.set(top, (rows.get(top) ?? new Set<number>()).add(note));
    }
    return { clear: toggleTop - (header + bar), uneven: [...rows.values()].filter((notes) => notes.size > 1).length };
  });
  expect(placed.clear, 'the codes heading below the scan bar').toBeGreaterThanOrEqual(0);
  expect(placed.uneven, 'rows of codes whose last lines differ').toBe(0);
  const k = orders[0].picks[0];
  expect(await first.getAttribute('data-code')).toBe(`${releaseId} ${k.partId} ${k.lotId}`);
  const field = page.getByRole('textbox', { name: FIELD });
  await field.fill((await first.getAttribute('data-code'))!);
  await field.press('Enter');
  await expect(page.getByTestId('scan-said')).toContainText(`Picked ${k.quantity} from lot ${k.lotId.slice(0, 8)}`, {
    timeout: 30_000,
  });
  await undoAll(page.request, releaseId);
});

test('after Reset this workspace the release of the orders due now holds no pick', async ({ page }, testInfo) => {
  test.skip(testInfo.project.name !== 'desktop', 'The reset changes the start: once, at the desktop size.');
  test.setTimeout(300_000);
  const releaseId = await openList(page);
  const orders = await ordersOf(page.request, releaseId);
  expect((await change(page.request, `/releases/${releaseId}/picks`, { code: orders[0].picks[0].lotId })).status()).toBe(200);
  expect((await change(page.request, '/workspace/reset', {})).status()).toBe(200);
  // The orders due now are released again, so the start keeps a release for what runs after.
  const preview = await (await change(page.request, '/releases/preview', { selection: 'due_now' })).json();
  const made = await (await change(page.request, '/releases', { previewToken: preview.previewToken })).json();
  const again = made.release.releaseId as string;
  expect(again).not.toBe(releaseId);
  const list = await (await page.request.get(`${api}/releases/${again}/picks`)).json();
  expect(list.picked).toBe(0);
  expect(list.picks).toEqual([]);
  await page.goto(`${pagePath}#/releases/${again}/packing`);
  await expect(page.getByTestId('scan-count')).toHaveText(`0 of ${list.lines} lines picked`, { timeout: 60_000 });
  await expect(page.getByTestId('pick-mark')).toHaveCount(0);
});
