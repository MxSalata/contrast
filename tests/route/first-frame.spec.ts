import { test, expect, type Browser, type BrowserContext, type Page, type Route, type TestInfo } from '@playwright/test';
import { FRAME, TRY_AGAIN } from './page-words';

// The first five minutes, before the board: from the first paint the page draws the home page's cards, so its Release
// and Orders cards stand where the board's own first frame then puts them (within 2 px), while the first card says the
// workspace is being opened, in a colour that reads at 4.5:1 or more. When nothing answers, or the start is refused,
// the alert and its "Try again" stand in that first card with the other cards drawn around it; "Try again", reached
// by Tab and pressed by Enter, brings the board once Contrast answers. A start that answers "not ready" shows the
// starting form in the same card. In Chromium the refused start is walked once more in forced colours and with less
// motion, where the alert keeps its border. Run at 1280 by 800 and 390 by 844, light and dark, in Chromium, Firefox and
// WebKit (projects of playwright.config.ts); the page's answers are held or refused in the browser alone, so the spec
// changes nothing on the fixture.

const pagePath = process.env.CONTRAST_PAGE_PATH || '/contrast/';
const START = /\/api\/v1\/workspace$/;
const BOARD = /\/api\/v1\/board(\?|$)/;
const SIZES = [
  { label: 'desk', width: 1280, height: 800 },
  { label: 'phone', width: 390, height: 844 },
] as const;
const SCHEMES = ['light', 'dark'] as const;

/** The sizes are set by each test; the phone project would only repeat them. */
const once = (testInfo: TestInfo) => test.skip(testInfo.project.name === 'phone', 'Each size is set by the test itself.');

/** A gate for the answers of one path: the requests wait until it is opened. */
function hold() {
  let open!: () => void;
  const opened = new Promise<void>((done) => {
    open = done;
  });
  return {
    open,
    handler: async (route: Route) => {
      await opened;
      await route.continue().catch(() => undefined);
    },
  };
}

type Box = { top: number; left: number; width: number };
/** The Release and Orders cards' boxes, measured from the top of the page's main area. */
async function cards(page: Page): Promise<Record<'release' | 'orders', Box>> {
  return page.evaluate(() => {
    const main = document.querySelector('main')!.getBoundingClientRect().top;
    const box = (area: string) => {
      const b = document.querySelector(`.${area} > *`)!.getBoundingClientRect();
      return { top: b.top - main, left: b.left, width: b.width };
    };
    return { release: box('app-release'), orders: box('app-orders') };
  });
}

/** The contrast of an element's text against the card it stands on. */
async function textContrast(page: Page, selector: string): Promise<number> {
  return page.evaluate((sel) => {
    const el = document.querySelector(sel)!;
    let back: Element | null = el;
    let bg = 'rgba(0, 0, 0, 0)';
    while (back && /rgba\(.*, 0\)$|transparent/.test(bg)) {
      bg = getComputedStyle(back).backgroundColor;
      back = back.parentElement;
    }
    const canvas = document.createElement('canvas');
    canvas.width = 1;
    canvas.height = 1;
    const ctx = canvas.getContext('2d', { willReadFrequently: true })!;
    const rgb = (c: string) => {
      ctx.clearRect(0, 0, 1, 1);
      ctx.fillStyle = '#000';
      ctx.fillStyle = c;
      ctx.fillRect(0, 0, 1, 1);
      return [...ctx.getImageData(0, 0, 1, 1).data].slice(0, 3);
    };
    const lum = (c: number[]) =>
      0.2126 * lin(c[0]) + 0.7152 * lin(c[1]) + 0.0722 * lin(c[2]);
    function lin(v: number) {
      const c = v / 255;
      return c <= 0.03928 ? c / 12.92 : ((c + 0.055) / 1.055) ** 2.4;
    }
    const [x, y] = [lum(rgb(getComputedStyle(el).color)), lum(rgb(bg))].sort((m, n) => n - m);
    return (x + 0.05) / (y + 0.05);
  }, selector);
}

/** Presses Tab until "Try again" has the focus (WebKit reaches buttons with Alt+Tab, as Safari does by default). */
async function tabToTryAgain(page: Page, browserName: string) {
  const again = page.getByTestId('page-frame').getByRole('button', { name: TRY_AGAIN });
  await expect(again).toBeVisible();
  const focused = () => page.evaluate((words) => {
    const b = document.activeElement;
    return !!b && b.tagName === 'BUTTON' && b.textContent === words && !!b.closest('[data-testid="page-frame"]');
  }, TRY_AGAIN);
  for (const key of browserName === 'webkit' ? ['Tab', 'Alt+Tab'] : ['Tab']) {
    await page.evaluate(() => (document.activeElement as HTMLElement | null)?.blur());
    for (let i = 0; i < 40; i++) {
      await page.keyboard.press(key);
      if (await focused()) return again;
    }
  }
  throw new Error('Tab never reached "Try again".');
}

async function opened(browser: Browser, width: number, height: number, colorScheme: 'light' | 'dark') {
  const context = await browser.newContext({ viewport: { width, height }, colorScheme });
  return { context, page: await context.newPage() };
}

async function shot(page: Page, testInfo: TestInfo, name: string) {
  await page.screenshot({ path: testInfo.outputPath(`${name}.png`) });
}

for (const size of SIZES)
  for (const scheme of SCHEMES)
    test(`the frame's cards stand where the board's first frame puts them, ${size.label} ${scheme}`, async ({ browser }, testInfo) => {
      once(testInfo);
      test.setTimeout(120_000);
      let context: BrowserContext | null = null;
      try {
        const o = await opened(browser, size.width, size.height, scheme);
        context = o.context;
        const page = o.page;
        const start = hold();
        const board = hold();
        await page.route(START, start.handler);
        await page.route(BOARD, board.handler);
        await page.goto(pagePath);
        const frame = page.getByTestId('page-frame');
        await expect(frame).toBeVisible();
        await expect(frame.locator('.app-orders')).toBeVisible();
        // No lone loading line on a blank page: the board's cards are drawn and the first one says what is happening.
        await expect(page.getByText('Loading the plan')).toHaveCount(0);
        await expect(frame.getByText(FRAME.opening)).toBeVisible();
        expect(await textContrast(page, '[data-testid="page-frame-opening"] .board-reading'), 'the line at 4.5:1').toBeGreaterThanOrEqual(4.5);
        const before = await cards(page);
        await shot(page, testInfo, `frame-${size.label}-${scheme}`);
        // The workspace answers; the board's own first frame takes the same places.
        start.open();
        await expect(page.getByTestId('board-reading')).toBeVisible();
        await expect(frame).toHaveCount(0);
        // Measured once the Release card has drawn the line under its button, as the home page's first frame settles.
        await expect(page.locator('.app-release').getByTestId('release-hint').or(page.locator('.app-release .release-line')).first()).toBeVisible();
        const after = await cards(page);
        for (const card of ['release', 'orders'] as const)
          for (const side of ['top', 'left', 'width'] as const)
            expect(Math.abs(after[card][side] - before[card][side]), `${card} ${side}: ${before[card][side]} then ${after[card][side]}`).toBeLessThanOrEqual(2);
        board.open();
        await expect(page.getByTestId('board-summary')).toBeVisible({ timeout: 60_000 });
      } finally {
        await context?.close();
      }
    });

for (const size of SIZES)
  test(`a refused start says so inside the frame, and Try again brings the board, ${size.label}`, async ({ browser, browserName }, testInfo) => {
    once(testInfo);
    test.setTimeout(240_000);
    for (const scheme of SCHEMES) {
      const { context, page } = await opened(browser, size.width, size.height, scheme);
      try {
        await page.route(START, (route) => route.abort('connectionrefused'));
        await page.goto(pagePath);
        const card = page.getByTestId('page-frame').locator('.app-shortages');
        const alert = card.getByRole('alert');
        await expect(alert).toBeVisible({ timeout: 5_000 });
        await expect(alert).toContainText(FRAME.noAnswer);
        await expect(alert.getByRole('button', { name: TRY_AGAIN })).toBeVisible();
        await expect(page.getByTestId('page-frame').locator('.app-orders')).toBeVisible();
        await shot(page, testInfo, `refused-${size.label}-${scheme}`);
        // Contrast answers again only once the keyboard is on Try again, so the press, not the page's own asking, brings the board.
        await tabToTryAgain(page, browserName);
        await page.unroute(START);
        await page.keyboard.press('Enter');
        await expect(page.getByTestId('board-summary')).toBeVisible({ timeout: 60_000 });
      } finally {
        await context.close();
      }
    }
  });

test('a start that is not ready yet shows the starting form inside the frame', async ({ browser }, testInfo) => {
  once(testInfo);
  test.setTimeout(120_000);
  const { context, page } = await opened(browser, 1280, 800, 'light');
  try {
    // Both the read and the start of the workspace answer as an instance does before it is ready.
    await page.route(START, (route) =>
      route.fulfill({
        status: 503,
        contentType: 'application/json',
        body: JSON.stringify({ code: 'not_ready', message: 'The application is not ready.', correlationId: 'c-frame', details: {} }),
      }),
    );
    await page.goto(pagePath);
    const starting = page.getByTestId('page-frame').locator('.app-shortages').getByTestId('page-starting');
    await expect(starting).toBeVisible();
    await expect(starting).toContainText(FRAME.starting);
    await expect(page.getByTestId('page-frame').locator('.app-orders')).toBeVisible();
    await shot(page, testInfo, 'starting-desk-light');
    await page.unroute(START);
    await starting.getByRole('button', { name: TRY_AGAIN }).click();
    await expect(page.getByTestId('board-summary')).toBeVisible({ timeout: 60_000 });
  } finally {
    await context.close();
  }
});

test('in forced colours with less motion the alert keeps its border, and Tab and Enter on Try again bring the board', async ({ browser, browserName }, testInfo) => {
  once(testInfo);
  test.skip(browserName !== 'chromium', 'Chromium is the engine that emulates forced colours.');
  test.setTimeout(120_000);
  const { context, page } = await opened(browser, 1280, 800, 'light');
  try {
    await page.emulateMedia({ forcedColors: 'active', reducedMotion: 'reduce' });
    await page.route(START, (route) => route.abort('connectionrefused'));
    await page.goto(pagePath);
    const alert = page.getByTestId('page-frame').locator('.app-shortages').getByRole('alert');
    await expect(alert).toBeVisible({ timeout: 5_000 });
    expect(await alert.evaluate((a) => getComputedStyle(a).borderTopStyle)).not.toBe('none');
    await shot(page, testInfo, 'refused-forced-colours');
    await tabToTryAgain(page, browserName);
    await page.unroute(START);
    await page.keyboard.press('Enter');
    await expect(page.getByTestId('board-summary')).toBeVisible({ timeout: 60_000 });
  } finally {
    await context.close();
  }
});
