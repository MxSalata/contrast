import { test, expect, type APIRequestContext, type Page, type TestInfo } from '@playwright/test';
import { randomUUID } from 'node:crypto';
import { TASK_ANSWERS } from './page-words';

// The "Contest tasks" card states its answers on a real instance, through the real gateway, in Chromium, Firefox and
// WebKit. The row "Next lot to use" names the lot GET /lots/next names first for one unit of the workspace's example
// ingredient (links.lotApiExample) on the planning date, "Lot" and its first eight characters over its expiry, with
// the ingredient's name under the row's name; every figure is read from the call here, never typed. The row is as high
// as the humidity row, each of its lines is one line and nothing in it is cut; the lot is in the text colour and the
// name in the dimmed one, light and dark. Pressing the row opens the view on the same lot. After today's release, once
// the board has read again, the row names the lot the call names then. The humidity row says "issue open" (or "issue
// closed") under its name exactly when the weather status holds the spell's issue and the row shows its hours. It
// reads, except the one test that releases the orders due now from a reset of the workspace, and resets it after.

const pagePath = process.env.CONTRAST_PAGE_PATH || '/contrast/';
const api = (route: string) => `${pagePath}api/v1${route}`;
const isPhone = (info: TestInfo) => info.project.name === 'phone';

type Lot = { lotId: string; expiry: string } | null;

/** The example ingredient the workspace names for the next lot, and the call's own answer for one unit of it. */
async function theCall(request: APIRequestContext): Promise<{ part: string; partName: string; lot: Lot }> {
  let out: { part: string; partName: string; lot: Lot } | null = null;
  await expect(async () => {
    const workspace = await request.get(api('/workspace'));
    expect(workspace.status(), 'GET /workspace').toBe(200);
    const example = (await workspace.json()).links.lotApiExample as string;
    const part = new URL(example, 'http://x').searchParams.get('part');
    expect(part, 'links.lotApiExample names an ingredient').toBeTruthy();
    const answer = await request.get(api(`/lots/next?part=${encodeURIComponent(part!)}&quantity=1`));
    expect(answer.status(), 'GET /lots/next').toBe(200);
    const body = await answer.json();
    out = { part: part!, partName: body.partName, lot: body.lot ? { lotId: body.lot.lotId, expiry: body.lot.expiry } : null };
  }).toPass({ timeout: 120_000 });
  return out!;
}

/** The words the row draws for that answer: its number, its words, and the text a reader of the figure gets. */
function rowWords(lot: Lot) {
  if (!lot) return { number: TASK_ANSWERS.noLot, words: TASK_ANSWERS.mayStillShip, figure: `${TASK_ANSWERS.noLot} ${TASK_ANSWERS.mayStillShip}` };
  const number = TASK_ANSWERS.lotNamed(lot.lotId);
  const words = TASK_ANSWERS.expiresOn(lot.expiry);
  return { number, words, figure: `${number}, ${words}` };
}

const row = (page: Page, id: string) => page.getByTestId(`contest-task-${id}`);
const figure = (page: Page) => row(page, 'next-lot').getByTestId('contest-task-next-lot-figure');

/** The page open and the board's figures read, so the card's rows hold their answers. */
async function openCard(page: Page) {
  await page.goto(pagePath);
  await expect(row(page, 'next-lot')).toBeVisible({ timeout: 180_000 });
  await expect(row(page, 'suppliers').getByTestId('contest-task-suppliers-figure')).toContainText('%', { timeout: 180_000 });
}

/** (a) The row's words and its note equal the call's answer. */
async function holdsTheCall(page: Page, request: APIRequestContext, label: string) {
  const call = await theCall(request);
  const want = rowWords(call.lot);
  await expect(figure(page), `${label}: the lot and its expiry`).toHaveText(want.figure, { timeout: 60_000 });
  await expect(figure(page).locator('.app-task-num'), `${label}: the lot`).toHaveText(want.number);
  await expect(figure(page).locator('.app-task-unit'), `${label}: its expiry`).toHaveText(want.words);
  await expect(row(page, 'next-lot').getByTestId('contest-task-next-lot-note'), `${label}: the ingredient`).toHaveText(call.partName);
  return { call, want };
}

/** (b) and (d): the heights, the lines, nothing cut, and the colours of the row. */
async function drawnAsDesigned(page: Page, label: string) {
  const m = await page.evaluate(() => {
    const q = (s: string) => document.querySelector(s) as HTMLElement | null;
    const lot = q('[data-testid="contest-task-next-lot"]')!;
    const humidity = q('[data-testid="contest-task-humidity"]')!;
    const lines = ['.app-task-name', '[data-testid="contest-task-next-lot-note"]', '.app-task-num', '.app-task-unit'].map((s) => {
      const el = lot.querySelector(s) as HTMLElement;
      const style = getComputedStyle(el);
      return { s, height: el.getBoundingClientRect().height, lineHeight: parseFloat(style.lineHeight), cut: el.scrollHeight > el.clientHeight + 1 || el.scrollWidth > el.clientWidth + 1 };
    });
    const probe = document.createElement('span');
    probe.style.color = 'var(--mantine-color-dimmed)';
    lot.appendChild(probe);
    const dimmed = getComputedStyle(probe).color;
    probe.remove();
    const probeText = document.createElement('span');
    probeText.style.color = 'var(--mantine-color-text)';
    lot.appendChild(probeText);
    const text = getComputedStyle(probeText).color;
    probeText.remove();
    return {
      lotHeight: lot.getBoundingClientRect().height,
      humidityHeight: humidity.getBoundingClientRect().height,
      lines,
      num: getComputedStyle(lot.querySelector('.app-task-num')!).color,
      note: getComputedStyle(lot.querySelector('[data-testid="contest-task-next-lot-note"]')!).color,
      text,
      body: getComputedStyle(document.body).color,
      dimmed,
    };
  });
  expect(Math.abs(m.lotHeight - m.humidityHeight), `${label}: the next lot's row as high as the humidity row`).toBeLessThanOrEqual(1);
  for (const line of m.lines) {
    expect(line.height, `${label}: ${line.s} is one line`).toBeLessThanOrEqual(line.lineHeight + 1);
    expect(line.cut, `${label}: ${line.s} is not cut`).toBe(false);
  }
  expect(m.num, `${label}: the lot in the text colour`).toBe(m.text);
  expect(m.num, `${label}: the lot in the body's text colour`).toBe(m.body);
  expect(m.note, `${label}: the ingredient in the dimmed colour`).toBe(m.dimmed);
}

const SCHEMES = ['light', 'dark'] as const;

for (const colorScheme of SCHEMES) {
  test(`the next lot's row names the call's lot, at the desktop's size, ${colorScheme}`, async ({ browser, baseURL }, testInfo) => {
    test.skip(isPhone(testInfo), 'The phone has its own test.');
    test.setTimeout(300_000);
    const context = await browser.newContext({ baseURL, viewport: { width: 1280, height: 800 }, deviceScaleFactor: 2, colorScheme });
    const page = await context.newPage();
    try {
      await openCard(page);
      const label = `1280 by 800, ${colorScheme}`;
      const { want } = await holdsTheCall(page, page.request, label);
      await drawnAsDesigned(page, label);
      // The first screen's rule holds: the start row is whole above the fold.
      const start = (await page.getByTestId('order-row-93').boundingBox())!;
      expect(start.y, `${label}: the start row's top on the screen`).toBeGreaterThanOrEqual(0);
      expect(start.y + start.height, `${label}: the start row whole above the fold`).toBeLessThanOrEqual(800);
      await page.getByTestId('contest-tasks').screenshot({ path: testInfo.outputPath(`card-${colorScheme}.png`) });
      await page.screenshot({ path: testInfo.outputPath(`first-screen-${colorScheme}.png`) });
      // (c) The row opens the view on the same lot.
      await row(page, 'next-lot').click();
      const view = page.getByRole('dialog', { name: 'Next lot to use' });
      await expect(view.getByTestId('next-lot-heading')).toBeVisible({ timeout: 30_000 });
      if (want.figure.startsWith('Lot ')) {
        const lot = want.number.slice('Lot '.length);
        await expect(view.getByTestId('next-lot-line').first()).toHaveText(new RegExp(`^Use lot ${lot} next: ${want.words}`), { timeout: 60_000 });
      } else {
        await expect(view.getByTestId('next-lot-line').first()).toHaveText(/^No lot may still ship/, { timeout: 60_000 });
      }
      await page.screenshot({ path: testInfo.outputPath(`view-${colorScheme}.png`) });
    } finally {
      await context.close();
    }
  });
}

test("the next lot's row on a phone, at 412 and 360 wide", async ({ page }, testInfo) => {
  test.skip(!isPhone(testInfo), "The phone's sizes.");
  test.setTimeout(300_000);
  for (const size of [{ width: 412, height: 915 }, { width: 360, height: 800 }]) {
    await page.setViewportSize(size);
    await openCard(page);
    const label = `${size.width} by ${size.height}`;
    await holdsTheCall(page, page.request, label);
    await row(page, 'next-lot').scrollIntoViewIfNeeded();
    await drawnAsDesigned(page, label);
    const box = (await row(page, 'next-lot').boundingBox())!;
    expect(box.height, `${label}: the row is at least 44 px high under a touch`).toBeGreaterThanOrEqual(44);
    await page.getByTestId('contest-tasks').screenshot({ path: testInfo.outputPath(`card-phone-${size.width}.png`) });
  }
});

test('the humidity row names the spell\'s issue exactly when the status holds one beside the hours', async ({ page }, testInfo) => {
  test.setTimeout(240_000);
  await openCard(page);
  const note = row(page, 'humidity').getByTestId('contest-task-humidity-note');
  await expect
    .poll(
      async () => {
        const answer = await page.request.get(api('/weather/status'));
        if (answer.status() !== 200) return 'no status';
        const status = await answer.json();
        const hours = (await row(page, 'humidity').locator('.app-task-num').count()) === 1;
        const issue = status.humidityIssue as { status: string } | null;
        const want = issue && hours ? (issue.status === 'closed' ? TASK_ANSWERS.issueClosed : TASK_ANSWERS.issueOpen) : null;
        const shown = (await note.count()) ? await note.textContent() : null;
        return shown === want ? 'agrees' : `shown ${shown}, wanted ${want}`;
      },
      { message: "the humidity row's note agrees with the weather status", timeout: 90_000 },
    )
    .toBe('agrees');
  if (!isPhone(testInfo)) await page.getByTestId('contest-tasks').screenshot({ path: testInfo.outputPath('card-humidity.png') });
});

test('after today\'s release, once the board has read again, the row names the lot the call names then', async ({ page }, testInfo) => {
  test.skip(testInfo.project.name !== 'desktop', 'Once, in Chromium: it releases and resets.');
  test.setTimeout(420_000);
  const post = async (route: string, data: unknown, keyed = false) => {
    const now = await page.request.get(api('/workspace'));
    const generation = (await now.json()).context.generation as number;
    const headers: Record<string, string> = { 'X-Contrast-Request': '1', 'X-Contrast-Generation': String(generation) };
    if (keyed) headers['Idempotency-Key'] = randomUUID();
    const answer = await page.request.post(api(route), { headers, data });
    expect(answer.status(), `POST ${route}`).toBeLessThan(300);
  };
  await post('/workspace/reset', {}, true);
  try {
    await openCard(page);
    const before = await holdsTheCall(page, page.request, 'before the release');
    await page.getByTestId('contest-tasks').screenshot({ path: testInfo.outputPath('card-before-release.png') });
    await page.getByRole('region', { name: 'Release' }).getByRole('button', { name: /^Review today's release/ }).click();
    const review = page.getByRole('dialog', { name: 'Release review' });
    await review.getByRole('button', { name: /^Release these [\d,]+ orders$/ }).click({ timeout: 60_000 });
    await expect(review).toBeHidden({ timeout: 60_000 });
    // While the plan is made again the row shows no lot and never the words it shows where the board gives none.
    const held = row(page, 'next-lot');
    await expect(held).not.toContainText('first to expire that may still ship');
    if ((await figure(page).count()) === 0) await page.getByTestId('contest-tasks').screenshot({ path: testInfo.outputPath('card-held.png') });
    // Once the board reads again: the call's answer now.
    await expect
      .poll(async () => {
        const call = await theCall(page.request);
        const shown = (await figure(page).count()) ? await figure(page).textContent() : null;
        return shown === rowWords(call.lot).figure ? 'agrees' : `shown ${shown}, call ${rowWords(call.lot).figure}`;
      }, { message: 'the row after the release', timeout: 180_000 })
      .toBe('agrees');
    await expect(held).not.toContainText('first to expire that may still ship');
    await page.getByTestId('contest-tasks').screenshot({ path: testInfo.outputPath('card-after-release.png') });
    testInfo.annotations.push({ type: 'lots', description: `before ${before.want.figure}; after ${await figure(page).textContent()}` });
  } finally {
    await post('/workspace/reset', {}, true);
  }
});
