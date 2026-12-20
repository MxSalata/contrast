import { test, expect, type Page } from '@playwright/test';
import { randomUUID } from 'node:crypto';

// The link "See a scan refuse a later lot" under the row "Next lot to use" of the "Contest tasks" card, on a real
// instance through the real gateway. From a reset of the workspace, with nothing released, it opens a preview whose
// heading says nothing is released or recorded: the lot GET /lots/next names first for one unit of the workspace's
// example ingredient and the next lot of it that may ship, has free units and expires on a later day, each read from
// the call here and never typed. "Scan the right lot" says that lot is taken; "Scan a later lot" says what the packing
// list's scan bar says, naming both lots and both dates. The preview sends no scan and no change, and the workspace's
// revision and its plan are as they were. Then, after today's release, the link opens the release's packing list with
// its scan bar in the window; the release takes the preview's first lot and not the later one, and a scan of that
// later lot there is refused in the preview's own words. The card keeps four rows on the board.
// The test releases the orders due now from a reset and resets the workspace after.

const pagePath = process.env.CONTRAST_PAGE_PATH || '/contrast/';
const api = (route: string) => `${pagePath}api/v1${route}`;
const HEADING = 'Preview: nothing is released or recorded';
const LINK = 'See a scan refuse a later lot';

type LotView = { lotId: string; expiry: string | null; freeQuantity: number };
type NextLot = { partName: string; lot: LotView | null; candidates: LotView[]; context: { planningDate: string } };

const MONTHS = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
/** "4 Jan 2027": a lot's expiry as the next lot's row and view write it. */
const expiryWords = (e: string) => {
  const [y, m, d] = e.slice(0, 10).split('-').map(Number);
  return `${d} ${MONTHS[m - 1]} ${y}`;
};

/** The workspace's example ingredient, and the call's answer for one unit of it now. */
async function theCall(page: Page): Promise<{ part: string; answer: NextLot }> {
  const workspace = await page.request.get(api('/workspace'));
  expect(workspace.status(), 'GET /workspace').toBe(200);
  const part = new URL((await workspace.json()).links.lotApiExample as string, 'http://x').searchParams.get('part');
  expect(part, 'links.lotApiExample names an ingredient').toBeTruthy();
  const r = await page.request.get(api(`/lots/next?part=${encodeURIComponent(part!)}&quantity=1`));
  expect(r.status(), 'GET /lots/next').toBe(200);
  return { part: part!, answer: (await r.json()) as NextLot };
}

/** The workspace's revision and its plan, as GET /board gives them now. */
async function stateNow(page: Page) {
  const r = await page.request.get(api('/board'));
  expect(r.status(), 'GET /board').toBe(200);
  const b = (await r.json()) as { context: { planId: string; revision: number } };
  return `${b.context.planId} revision ${b.context.revision}`;
}

async function post(page: Page, route: string, data: unknown, keyed = false) {
  const now = await page.request.get(api('/workspace'));
  const generation = (await now.json()).context.generation as number;
  const headers: Record<string, string> = { 'X-Contrast-Request': '1', 'X-Contrast-Generation': String(generation) };
  if (keyed) headers['Idempotency-Key'] = randomUUID();
  const answer = await page.request.post(api(route), { headers, data });
  expect(answer.status(), `POST ${route}`).toBeLessThan(300);
}

test('shows a scan refusing a later lot in one press, from a preview that records nothing, then on the release', async ({
  page,
}, testInfo) => {
  test.setTimeout(480_000);
  await post(page, '/workspace/reset', {}, true);
  try {
    await page.goto(pagePath);
    const tasks = page.getByRole('navigation', { name: 'Contest tasks' });
    const link = page.getByTestId('contest-task-see-scan');
    await expect(link).toHaveText(LINK, { timeout: 180_000 });
    await expect(page.getByTestId('contest-task-suppliers-figure')).toContainText('%', { timeout: 180_000 });
    await expect(tasks.getByRole('listitem'), 'four rows, the link inside the next lot').toHaveCount(4);
    await expect(tasks.getByRole('listitem').nth(1).getByTestId('contest-task-see-scan')).toHaveCount(1);
    const nextRow = await page.getByTestId('contest-task-next-lot').boundingBox();
    const linkBox = await link.boundingBox();
    expect(linkBox!.y, 'the link under the next lot').toBeGreaterThanOrEqual(nextRow!.y + nextRow!.height - 1);
    if (testInfo.project.name === 'desktop')
      await expect(link, 'the link on the first screen').toBeInViewport();

    const changes: string[] = [];
    page.on('request', (r) => {
      const path = new URL(r.url()).pathname;
      if (r.method() !== 'GET' || /\/picks/.test(path)) changes.push(`${r.method()} ${path}`);
    });
    const before = await stateNow(page);
    const { answer } = await theCall(page);
    const use = answer.lot!;
    expect(use, 'a lot of the example ingredient may ship').toBeTruthy();
    const later = answer.candidates.find(
      (l) => l.lotId !== use.lotId && l.freeQuantity > 0 && !!l.expiry && l.expiry.slice(0, 10) > use.expiry!.slice(0, 10),
    );
    expect(later, 'a later lot with free units may ship').toBeTruthy();

    await link.click();
    const dialog = page.getByRole('dialog', { name: HEADING });
    await expect(dialog).toBeVisible();
    await expect(dialog.getByRole('heading', { name: HEADING })).toBeVisible();
    await expect(dialog.getByTestId('scan-preview-use')).toHaveText(
      `Lot to use firstLot ${use.lotId.slice(0, 8)}expires ${expiryWords(use.expiry!)}`,
      { timeout: 60_000 },
    );
    await expect(dialog.getByTestId('scan-preview-later')).toHaveText(
      `A later lotLot ${later!.lotId.slice(0, 8)}expires ${expiryWords(later!.expiry!)}`,
    );
    await expect(dialog).toContainText(answer.partName);
    await dialog.getByRole('button', { name: 'Scan the right lot' }).click();
    await expect(dialog.getByTestId('scan-preview-said')).toHaveText(
      `Taken: lot ${use.lotId.slice(0, 8)} is the lot to use first, so on a packing list this scan picks the next line, in queue order, that takes from it.`,
    );
    await dialog.getByRole('button', { name: 'Scan a later lot' }).click();
    const refusal = dialog.getByTestId('scan-preview-refusal');
    await expect(refusal).toContainText(
      new RegExp(
        `^Not picked\\. Use lot ${use.lotId.slice(0, 8)} first: it expires on .+, before lot ${later!.lotId.slice(0, 8)} \\(.+\\)\\.$`,
      ),
    );
    await expect(refusal).toContainText(String(Number(use.expiry!.slice(8, 10))));
    const previewWords = (await refusal.textContent())!.trim();
    await dialog.screenshot({ path: testInfo.outputPath('preview.png') });
    await page.screenshot({ path: testInfo.outputPath('preview-page.png') });
    expect(changes, 'the preview sent no scan and no change').toEqual([]);
    expect(await stateNow(page), "the workspace's revision and plan").toBe(before);
    await dialog.getByRole('button', { name: 'Close' }).click();
    await expect(dialog).toBeHidden();

    // After today's release the link opens its packing list, at the scan bar.
    if (testInfo.project.name === 'phone') return;
    await page.getByRole('region', { name: 'Release' }).getByRole('button', { name: /^Review today's release/ }).click();
    const review = page.getByRole('dialog', { name: 'Release review' });
    await review.getByRole('button', { name: /^Release these [\d,]+ orders$/ }).click({ timeout: 60_000 });
    await expect(review).toBeHidden({ timeout: 60_000 });
    await expect(link).toHaveAttribute('href', /^#\/releases\/[^/]+\/packing$/, { timeout: 120_000 });
    const releaseId = decodeURIComponent(/#\/releases\/([^/]+)\/packing/.exec((await link.getAttribute('href'))!)![1]);
    await link.click();
    const field = page.getByRole('textbox', { name: 'Scan or type a lot' });
    await expect(field).toBeVisible({ timeout: 60_000 });
    await expect(page.getByTestId('scan-bar'), 'the scan bar in the window').toBeInViewport();
    // The release's own lots of the ingredient: on the supplied data it takes the preview's first lot and not the
    // later one, so the scan bar refuses the later lot in the preview's own words.
    const rel = await (await page.request.get(api(`/releases/${releaseId}`))).json();
    const lots = new Set(
      (rel.release.orders as { picks: { lotId: string }[] }[]).flatMap((o) => o.picks.map((k) => k.lotId)),
    );
    const takesFirstOnly = lots.has(use.lotId) && !lots.has(later!.lotId);
    expect(takesFirstOnly, 'the release takes the first lot, not the later').toBe(true);
    await field.fill(later!.lotId.slice(0, 8));
    await field.press('Enter');
    const said = page.getByTestId('scan-refused');
    await expect(said, "the packing list's refusal is the preview's").toHaveText(previewWords, { timeout: 60_000 });
    await page.screenshot({ path: testInfo.outputPath('packing-refusal.png') });
  } finally {
    await post(page, '/workspace/reset', {}, true);
  }
});
