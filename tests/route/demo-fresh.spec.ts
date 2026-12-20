import { test, expect, type APIRequestContext, type Browser, type BrowserContext, type Page, type TestInfo } from '@playwright/test';

// A returning visitor on the demo whose workspace is gone: the demo was restarted or refreshed (which drops every visit),
// or the visit went unused for 24 hours, and the browser still holds the old visit's cookie. The cookie is given a
// token that names no visitor, as after a restart that dropped them all. Opening the page then lands on the board with
// one quiet line that can be dismissed, with no press; an open tab that meets the gone visit does the same. Only where
// a fresh workspace cannot be made does the notice stand, in its true words with the refusal's own sentence, and its
// Start again works on a phone. Each visitor is a browser of its own, sent from an address of its own
// (X-Forwarded-For, as the demo's edge writes it). Skipped unless the start is a demo start.

const pagePath = process.env.CONTRAST_PAGE_PATH || '/contrast/';
const START = /\/api\/v1\/workspace$/;
const LINE = 'Your earlier demo workspace was no longer here, so this is a fresh one. Nothing from before is kept.';
const GONE =
  'This demo workspace is no longer here: each one lasts 24 hours at most, and a clean restart of the demo ends them all. Nothing you did is kept.';
const HOURLY = 'Too many new visits came from your address in the last hour; wait an hour and try again.';
const OLD_WORDS = 'has expired after 24 hours';

let visitorNumber = 0;
const nextAddress = () => `198.51.100.${(((process.pid * 11) % 150) + 40 + ++visitorNumber) % 250 + 1}`;

async function demoMode(request: APIRequestContext): Promise<boolean> {
  const r = await request.get(`${pagePath}api/v1/health/ready`);
  const body = (await r.json().catch(() => null)) as { checks?: { id: string; mode?: { demo?: boolean } }[] } | null;
  return body?.checks?.find((c) => c.id === 'mode')?.mode?.demo === true;
}

async function visitor(browser: Browser, width: number, height: number) {
  const phone = width < 600;
  const context = await browser.newContext({
    viewport: { width, height },
    isMobile: phone,
    hasTouch: phone,
    extraHTTPHeaders: { 'X-Forwarded-For': nextAddress() },
  });
  return { context, page: await context.newPage() };
}

/** The visit's cookie, given a token that names no visitor, as the browser holds it after a restart dropped the visit. */
async function goneVisit(context: BrowserContext): Promise<string> {
  const cookie = (await context.cookies()).find((c) => c.name === 'contrast_visitor');
  expect(cookie, "the visitor's cookie contrast_visitor").toBeTruthy();
  // The one cookie is replaced, as the browser holds it: for this host only, on the same path, never beside it.
  await context.clearCookies({ name: 'contrast_visitor' });
  const { name, path, httpOnly, secure, sameSite, expires } = cookie!;
  await context.addCookies([
    { name, value: 'f'.repeat(cookie!.value.length), url: new URL(path, pageOrigin(context)).href, httpOnly, secure, sameSite, expires },
  ]);
  expect((await context.cookies()).filter((c) => c.name === 'contrast_visitor')).toHaveLength(1);
  return cookie!.value;
}

/** The origin the page is served from, which the cookie belongs to. */
const pageOrigin = (context: BrowserContext) => new URL(context.pages()[0].url()).origin;

const visitorCookie = async (context: BrowserContext) =>
  (await context.cookies()).find((c) => c.name === 'contrast_visitor')?.value ?? null;

/** The board, read for the first time on this visit. */
async function board(page: Page) {
  await page.goto(pagePath);
  await expect(page.getByTestId('board-summary')).toBeVisible({ timeout: 60_000 });
}

/** Counts the starts (POST /workspace) the page sends from now on. */
function countStarts(page: Page) {
  const sent: string[] = [];
  page.on('request', (r) => {
    if (r.method() === 'POST' && START.test(new URL(r.url()).pathname)) sent.push(r.url());
  });
  return sent;
}

/** A read of the board's that the page sends when a tab is pressed. */
async function pressReleasedTab(page: Page) {
  await page.getByRole('region', { name: 'Orders' }).getByRole('tab', { name: /^Released\b/ }).click();
}

function skipUnlessDemo(isDemo: boolean, testInfo: TestInfo) {
  test.skip(!isDemo, 'A demo start only: a local install has no visits.');
  test.skip(testInfo.project.name === 'phone', 'Each size is set by the test itself.');
}

const SIZES = [
  { label: 'desk', width: 1280, height: 800 },
  { label: 'phone', width: 390, height: 844 },
] as const;

for (const size of SIZES)
  test(`a stale cookie at the page's address lands on the board with the quiet line, no press, ${size.label}`, async ({ browser, request }, testInfo) => {
    skipUnlessDemo(await demoMode(request), testInfo);
    test.setTimeout(180_000);
    const { context, page } = await visitor(browser, size.width, size.height);
    try {
      await board(page);
      await expect(page.getByTestId('fresh-workspace')).toHaveCount(0);
      const before = await goneVisit(context);
      const starts = countStarts(page);
      await page.goto('about:blank');
      await page.goto(pagePath);
      const line = page.getByTestId('fresh-workspace');
      await expect(line).toHaveText(LINE, { timeout: 60_000 });
      await expect(page.getByTestId('board-summary')).toBeVisible({ timeout: 60_000 });
      await expect(page.getByTestId('fresh-workspace-status')).toHaveAttribute('role', 'status');
      await expect(page.getByTestId('workspace-expired')).toHaveCount(0);
      await expect(page.locator('body')).not.toContainText(OLD_WORDS);
      // One start, answered with a new visit and its own cookie.
      expect(starts).toHaveLength(1);
      const after = await visitorCookie(context);
      expect(after).not.toBeNull();
      expect(after).not.toBe(before);
      await page.screenshot({ path: testInfo.outputPath(`fresh-on-load-${size.label}.png`) });
      await line.getByRole('button', { name: 'Dismiss' }).click();
      await expect(line).toHaveCount(0);
      await expect(page.getByTestId('board-summary')).toBeVisible();
    } finally {
      await context.close();
    }
  });

test('an open tab that meets its gone visit starts a fresh one by itself and returns to the board', async ({ browser, request }, testInfo) => {
  skipUnlessDemo(await demoMode(request), testInfo);
  test.setTimeout(180_000);
  const { context, page } = await visitor(browser, 1280, 800);
  try {
    await board(page);
    await goneVisit(context);
    const starts = countStarts(page);
    await pressReleasedTab(page);
    await expect(page.getByTestId('fresh-workspace')).toHaveText(LINE, { timeout: 60_000 });
    await expect(page.getByTestId('board-summary')).toBeVisible({ timeout: 60_000 });
    await expect(page.getByTestId('workspace-expired')).toHaveCount(0);
    expect(starts).toHaveLength(1);
    await page.screenshot({ path: testInfo.outputPath('fresh-open-tab-desk.png') });
  } finally {
    await context.close();
  }
});

test('where a fresh workspace cannot be made the notice says so in true words, and Start again works on a phone', async ({ browser, request }, testInfo) => {
  skipUnlessDemo(await demoMode(request), testInfo);
  test.setTimeout(180_000);
  const { context, page } = await visitor(browser, 390, 844);
  try {
    await board(page);
    await goneVisit(context);
    // The fresh start is refused once as the demo refuses an address over its hourly limit of new visits.
    let refused = 0;
    await page.route(START, (route) => {
      if (route.request().method() !== 'POST' || refused > 0) return route.continue();
      refused += 1;
      return route.fulfill({
        status: 429,
        contentType: 'application/json',
        headers: { 'Retry-After': '3600' },
        body: JSON.stringify({
          code: 'quota_exceeded',
          message: HOURLY,
          correlationId: 'c-000000000000000000000000',
          details: { limit: 'new_visitors', value: 20 },
        }),
      });
    });
    await pressReleasedTab(page);
    const notice = page.getByTestId('workspace-expired');
    await expect(notice).toBeVisible({ timeout: 60_000 });
    await expect(notice).toContainText(GONE);
    await expect(page.getByTestId('start-again-error')).toHaveText(HOURLY);
    await expect(page.locator('body')).not.toContainText(OLD_WORDS);
    const again = notice.getByRole('button', { name: 'Start again' });
    await expect(again).toBeInViewport();
    await page.screenshot({ path: testInfo.outputPath('gone-refused-phone.png') });
    await again.tap();
    await expect(page.getByTestId('board-summary')).toBeVisible({ timeout: 60_000 });
    await expect(page.getByTestId('fresh-workspace')).toHaveText(LINE);
    await expect(notice).toHaveCount(0);
    expect(refused).toBe(1);
    await page.screenshot({ path: testInfo.outputPath('gone-start-again-phone.png') });
  } finally {
    await context.close();
  }
});
