import { randomUUID } from 'node:crypto';
import { test, expect, type Page } from '@playwright/test';

// The packing list on a phone, through the real gateway: nothing of it scrolls sideways. Each pick is a card in its
// order, the ingredient over its lot with the quantity and the box to tick beside them, all inside the screen, and the
// quantity is the release's own; the totals are one list, every ingredient once and the total last. The scan bar's
// field and its three buttons are inside the screen and are what a tap at their middle reaches. Printed from the same
// phone, the sheet is the one a desktop prints: the orders and the totals are tables with their heads, two
// ingredients a row, and no column name is drawn beside a figure. On a desktop the orders stay a table and draw no
// such names. On a start that already holds a release it reads that release and changes nothing; on a start with none
// it releases today's orders due now, as the page's Release region does, and at its end puts the workspace back to its
// first start.

const pagePath = process.env.CONTRAST_PAGE_PATH || '/contrast/';
const api = (route: string) => `${pagePath}api/v1${route}`;

type Pick = { partId: string; lotId: string; quantity: number };
type Order = { position: number; orderId: string; picks: Pick[] };

async function holdsARelease(page: Page) {
  const answer = await page.request.get(api('/releases'));
  expect(answer.status(), 'GET /releases answers 200').toBe(200);
  return ((await answer.json()).items as { state: string }[]).some((release) => release.state === 'released');
}

async function releaseDueNow(page: Page) {
  const preview = await page.request.post(api('/releases/preview'), {
    headers: { 'X-Contrast-Request': '1' },
    data: { selection: 'due_now' },
  });
  expect(preview.status(), 'the preview of the release').toBe(200);
  const approved = await page.request.post(api('/releases'), {
    headers: { 'X-Contrast-Request': '1', 'Idempotency-Key': randomUUID() },
    data: { previewToken: (await preview.json()).previewToken },
  });
  expect(approved.status(), 'the release is approved').toBe(201);
}

async function resetTheWorkspace(page: Page) {
  const now = await page.request.get(api('/workspace'));
  expect(now.status(), 'GET /workspace answers 200').toBe(200);
  const generation = (await now.json()).context.generation as number;
  const reset = await page.request.post(api('/workspace/reset'), {
    headers: { 'X-Contrast-Request': '1', 'X-Contrast-Generation': String(generation), 'Idempotency-Key': randomUUID() },
    data: {},
  });
  expect(reset.status(), 'the reset answers 200').toBe(200);
}

/** The packing list of the first standing release, opened from the board as a person opens it. */
async function openList(page: Page): Promise<{ releaseId: string; orders: Order[]; parts: string[] }> {
  const link = page.locator('[data-kit-tour="release"] [data-testid$="-packing-list"]').first();
  await expect(link, 'the release with its packing list').toBeVisible({ timeout: 60_000 });
  await link.click();
  await expect(page.getByTestId('packing-list')).toBeVisible({ timeout: 60_000 });
  await expect(page.getByTestId('packing-footer')).toBeAttached({ timeout: 60_000 });
  const releaseId = decodeURIComponent(/#\/releases\/([^/]+)\/packing/.exec(page.url())![1]);
  const answer = await (await page.request.get(api(`/releases/${encodeURIComponent(releaseId)}`))).json();
  const orders = [...(answer.release.orders as Order[])].sort((a, b) => a.position - b.position);
  const parts = (answer.release.perPart as { partId: string }[]).map((p) => p.partId);
  return { releaseId, orders, parts };
}

/** Each cell of a pick's row: where it stands on the screen, its text and the name drawn before it. */
async function cellsOf(page: Page, testId: string) {
  const row = page.getByTestId(testId);
  await row.scrollIntoViewIfNeeded();
  return row.evaluate((tr) => {
    const box = (selector: string) => {
      const el = tr.querySelector(selector) as HTMLElement;
      const r = el.getBoundingClientRect();
      const named = getComputedStyle(el, '::before').content;
      return { left: r.left, right: r.right, top: r.top, bottom: r.bottom, text: el.textContent ?? '', named };
    };
    return {
      width: window.innerWidth,
      part: box('.packing-part-cell'),
      lot: box('.packing-lot-cell'),
      qty: box('.packing-qty-cell'),
      picked: box('.packing-picked-cell'),
      tick: box('.packing-tick'),
    };
  });
}

test('on a phone each pick shows its quantity and its box on screen, and the print is the desktop sheet', async ({
  page,
}, testInfo) => {
  test.skip(!/phone/.test(testInfo.project.name), 'The phone’s layout is measured at a phone’s width.');
  test.setTimeout(240_000);
  await page.goto(pagePath);
  await expect(page.getByTestId('board-summary')).toBeVisible({ timeout: 120_000 });
  const made = !(await holdsARelease(page));
  try {
    if (made) {
      await releaseDueNow(page);
      await page.reload();
      await expect(page.getByTestId('board-summary')).toBeVisible({ timeout: 120_000 });
    }
    const { orders, parts } = await openList(page);
    const list = page.getByTestId('packing-list');

    // Nothing scrolls sideways: no line says so, and the page is no wider than the screen.
    await expect(list.getByTestId('scroll-cue')).toHaveCount(0);
    expect(await page.evaluate(() => document.documentElement.scrollWidth - window.innerWidth)).toBeLessThanOrEqual(0);

    // The totals: one list, every ingredient once in the release's order, then the total; the printed table is not
    // drawn on the screen.
    const one = page.getByTestId('packing-parts-one');
    await expect(one).toBeVisible();
    await expect(page.getByTestId('packing-parts')).toBeHidden();
    const order = await one.locator('tbody tr th').evaluateAll((ths) => ths.map((th) => th.getAttribute('data-testid')));
    expect(order).toEqual([...parts.map((id) => `packing-part-${id}`), 'packing-parts-total']);
    const totalsWide = await one.evaluate((t) => t.getBoundingClientRect().right <= window.innerWidth);
    expect(totalsWide, 'the totals inside the screen').toBe(true);

    // The first order's picks and the last order's last pick: the ingredient over its lot, the quantity and the box
    // beside them on the same lines, all inside the screen, and the quantity the release's own.
    const last = orders.at(-1)!;
    const lines = [
      ...orders[0].picks.slice(0, 3).map((k, i) => ({ id: `packing-pick-${orders[0].position}-${i}`, k })),
      { id: `packing-pick-${last.position}-${last.picks.length - 1}`, k: last.picks.at(-1)! },
    ];
    for (const { id, k } of lines) {
      const c = await cellsOf(page, id);
      for (const name of ['part', 'lot', 'qty', 'picked', 'tick'] as const) {
        expect(c[name].left, `${id}: the ${name} from the screen's left edge`).toBeGreaterThanOrEqual(0);
        expect(c[name].right, `${id}: the ${name} inside the screen's right edge`).toBeLessThanOrEqual(c.width);
      }
      expect(c.lot.top, `${id}: the lot under the ingredient`).toBeGreaterThanOrEqual(c.part.bottom - 1);
      expect(c.qty.left, `${id}: the quantity right of the ingredient`).toBeGreaterThanOrEqual(c.part.right - 1);
      expect(c.picked.left, `${id}: the box right of the quantity`).toBeGreaterThanOrEqual(c.qty.right - 1);
      expect(c.qty.top, `${id}: the quantity beside the ingredient, not under it`).toBeLessThan(c.lot.bottom);
      expect(c.tick.top, `${id}: the box beside the ingredient, not under it`).toBeLessThan(c.lot.bottom);
      expect(c.qty.text, `${id}: the quantity, the release's own`).toBe(String(k.quantity));
      expect(c.lot.text, `${id}: the lot's first eight characters`).toBe(k.lotId.slice(0, 8));
      // Each drawn beside its column's name.
      expect(c.lot.named).toContain('Lot');
      expect(c.qty.named).toContain('Qty');
      expect(c.picked.named).toContain('Picked');
      expect(c.part.named).toBe('none');
    }

    // The scan bar: the field and its three buttons inside the screen, each the thing a tap at its middle reaches.
    await page.evaluate(() => window.scrollTo(0, 0));
    const bar = page.getByTestId('scan-bar');
    await bar.evaluate((b) => b.scrollIntoView({ block: 'center' }));
    const reach = await bar.evaluate((b) =>
      [...b.querySelectorAll<HTMLElement>('input, button')].map((el) => {
        const r = el.getBoundingClientRect();
        const hit = document.elementFromPoint(r.left + r.width / 2, r.top + r.height / 2);
        return {
          name: el.getAttribute('aria-label') ?? el.textContent ?? '',
          inside: r.left >= 0 && r.right <= window.innerWidth && r.top >= 0 && r.bottom <= window.innerHeight,
          reached: !!hit && (hit === el || el.contains(hit)),
        };
      }),
    );
    expect(reach.length, 'the field and its three buttons').toBeGreaterThanOrEqual(4);
    for (const r of reach) expect({ ...r, name: r.name.trim() }).toEqual({ name: r.name.trim(), inside: true, reached: true });

    // Printed from the phone: the sheet's tables as on a desktop, two ingredients a row, the column names in the heads
    // and none drawn beside a figure.
    await page.emulateMedia({ media: 'print' });
    const paper = await page.evaluate(() => {
      const shown = (selector: string) => {
        const el = document.querySelector(selector) as HTMLElement;
        return getComputedStyle(el).display;
      };
      const cell = document.querySelector('.packing-orders .packing-qty-cell')!;
      return {
        orders: shown('[data-testid="packing-orders"]'),
        ordersHead: shown('[data-testid="packing-orders"] thead'),
        row: shown('[data-testid="packing-orders"] tbody tr:not(.packing-order-head)'),
        twoAside: shown('.packing-parts-two'),
        oneAside: shown('.packing-parts-one'),
        partsHeads: document.querySelectorAll('[data-testid="packing-parts"] thead th').length,
        drawnName: getComputedStyle(cell, '::before').content,
      };
    });
    expect(paper).toEqual({
      orders: 'table',
      ordersHead: 'table-header-group',
      row: 'table-row',
      twoAside: 'block',
      oneAside: 'none',
      partsHeads: 6,
      drawnName: 'none',
    });
    await page.emulateMedia({ media: 'screen' });
    await page.screenshot({ path: testInfo.outputPath('packing-phone.png') });
  } finally {
    if (made) await resetTheWorkspace(page);
  }
});

test('on a desktop the orders stay a table with their heads and no column name beside a figure', async ({
  page,
}, testInfo) => {
  test.skip(testInfo.project.name !== 'desktop', 'The desktop table is measured at 1280 by 800.');
  test.setTimeout(240_000);
  await page.goto(pagePath);
  await expect(page.getByTestId('board-summary')).toBeVisible({ timeout: 120_000 });
  const made = !(await holdsARelease(page));
  try {
    if (made) {
      await releaseDueNow(page);
      await page.reload();
      await expect(page.getByTestId('board-summary')).toBeVisible({ timeout: 120_000 });
    }
    await openList(page);
    const screenSheet = await page.evaluate(() => {
      const cell = document.querySelector('.packing-orders .packing-qty-cell')!;
      return {
        orders: getComputedStyle(document.querySelector('[data-testid="packing-orders"]')!).display,
        head: getComputedStyle(document.querySelector('[data-testid="packing-orders"] thead')!).display,
        parts: getComputedStyle(document.querySelector('[data-testid="packing-parts"]')!).display,
        one: document.querySelectorAll('[data-testid="packing-parts-one"]').length,
        drawnName: getComputedStyle(cell, '::before').content,
      };
    });
    expect(screenSheet).toEqual({ orders: 'table', head: 'table-header-group', parts: 'table', one: 0, drawnName: 'none' });
  } finally {
    if (made) await resetTheWorkspace(page);
  }
});

test("on a phone a try button's explanation stands under it, clear of the field and Pick", async ({
  page,
}, testInfo) => {
  test.skip(!/phone/.test(testInfo.project.name), 'The phone’s layout is measured at a phone’s width.');
  test.setTimeout(240_000);
  await page.goto(pagePath);
  await expect(page.getByTestId('board-summary')).toBeVisible({ timeout: 120_000 });
  const made = !(await holdsARelease(page));
  try {
    if (made) {
      await releaseDueNow(page);
      await page.reload();
      await expect(page.getByTestId('board-summary')).toBeVisible({ timeout: 120_000 });
    }
    await openList(page);
    await page.evaluate(() => window.scrollTo(0, 0));
    const tryNext = page.getByTestId('scan-try-next');
    await expect(tryNext).toBeVisible({ timeout: 30_000 });
    // A pointer resting on it opens the explanation: under the button, over neither the field nor Pick.
    await tryNext.hover();
    const tip = page.getByRole('tooltip');
    await expect(tip).toBeVisible({ timeout: 5_000 });
    const box = async (l: ReturnType<Page['locator']>) => (await l.boundingBox())!;
    const [t, b, field, pick] = await Promise.all([
      box(tip),
      box(tryNext),
      box(page.getByTestId('scan-field')),
      box(page.getByRole('button', { name: 'Pick', exact: true })),
    ]);
    const overlaps = (a: typeof t, c: typeof t) =>
      a.x < c.x + c.width && c.x < a.x + a.width && a.y < c.y + c.height && c.y < a.y + a.height;
    expect(t.y, 'the explanation under its button').toBeGreaterThanOrEqual(b.y + b.height - 1);
    expect(overlaps(t, field), 'the explanation clear of the field').toBe(false);
    expect(overlaps(t, pick), 'the explanation clear of Pick').toBe(false);
    expect(t.x, 'the explanation inside the screen').toBeGreaterThanOrEqual(0);
    expect(t.x + t.width, 'the explanation inside the screen').toBeLessThanOrEqual(page.viewportSize()!.width);
    await page.screenshot({ path: testInfo.outputPath('try-hint-phone.png') });
  } finally {
    if (made) await resetTheWorkspace(page);
  }
});
