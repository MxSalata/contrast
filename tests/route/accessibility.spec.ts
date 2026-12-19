import AxeBuilder from '@axe-core/playwright';
import { expect, test, type Browser, type BrowserContextOptions, type Locator, type Page } from '@playwright/test';
import { randomUUID } from 'node:crypto';
import { existsSync, readFileSync } from 'node:fs';
import { join } from 'node:path';

// What a reader who cannot or will not use the page as drawn by default meets on a real start, in Chromium, Firefox and
// WebKit and on a phone. The colour scheme's switch beside "Limits": it follows the device until a side is pressed, keeps
// that side on this device before the page's script has run, is one tab stop with a visible ring, keeps the header's
// second line on one row from 900 px, and the API page opens in the side chosen. The device's request for more contrast:
// the early script answers it before the page's script runs, black or white text, the chosen side filled, and the
// automated contrast check reporting nothing on the first screen's header, headline and first rows. And a release made by
// the keyboard alone, from a tick to the packing list, with the review left by Escape first, nothing reserved.

const pagePath = process.env.CONTRAST_PAGE_PATH || '/contrast/';
const referenceDir = process.env.CONTRAST_REFERENCE_DIR || join(__dirname, '..', 'reference');
const KEY = 'mantine-color-scheme-value';
const DESK = { width: 1280, height: 800 };
const isPhone = (name: string) => /phone/.test(name);

const scheme = (page: Page) => page.getByRole('radiogroup', { name: 'Colour scheme' });
const side = (page: Page, name: 'Light' | 'Dark') => scheme(page).getByRole('radio', { name, exact: true });

/** The page's own script is held back until `release` is called, so what the early script alone did can be read. */
async function holdTheBundle(page: Page): Promise<() => void> {
  let release!: () => void;
  const gate = new Promise<void>((done) => (release = done));
  await page.route('**/assets/*.js', async (route) => {
    await gate;
    await route.continue().catch(() => {});
  });
  return release;
}

/** The root's attributes as the early script left them, read before the page's own script has run. */
async function beforeTheBundle(page: Page, path = pagePath) {
  const release = await holdTheBundle(page);
  await page.goto(path, { waitUntil: 'commit' });
  await page.waitForFunction(() => document.documentElement.hasAttribute('data-kit-contrast'));
  const early = await page.evaluate(() => ({
    scheme: document.documentElement.getAttribute('data-mantine-color-scheme'),
    contrast: document.documentElement.getAttribute('data-kit-contrast'),
    // The boot screen is still the whole page: the page's script has not drawn anything.
    boot: !!document.querySelector('#root > .boot'),
  }));
  release();
  return early;
}

/** The page drawn, with the switch on the header's second line (opened by "More" where the header is folded). */
async function openPage(page: Page) {
  await page.goto(pagePath);
  await expect(page.getByTestId('header-reset')).toBeAttached({ timeout: 60_000 });
  const more = page.getByTestId('header-more');
  if (await more.isVisible()) await more.click();
  await expect(scheme(page)).toBeVisible({ timeout: 30_000 });
}

/** The contrast ratio of two colours as the browser computes them, each turned into sRGB by drawing it. */
async function contrastOf(page: Page, a: string, b: string): Promise<number> {
  return page.evaluate(
    ([x, y]) => {
      const canvas = document.createElement('canvas');
      canvas.width = canvas.height = 1;
      const ctx = canvas.getContext('2d', { willReadFrequently: true })!;
      const lum = (colour: string) => {
        ctx.clearRect(0, 0, 1, 1);
        ctx.fillStyle = '#000';
        ctx.fillStyle = colour;
        ctx.fillRect(0, 0, 1, 1);
        const [r, g, bl] = [...ctx.getImageData(0, 0, 1, 1).data].map((v) => {
          const c = v / 255;
          return c <= 0.03928 ? c / 12.92 : ((c + 0.055) / 1.055) ** 2.4;
        });
        return 0.2126 * r + 0.7152 * g + 0.0722 * bl;
      };
      const [l1, l2] = [lum(x), lum(y)].sort((p, q) => q - p);
      return (l1 + 0.05) / (l2 + 0.05);
    },
    [a, b],
  );
}

async function inContext<T>(browser: Browser, options: BrowserContextOptions, run: (page: Page) => Promise<T>): Promise<T> {
  const context = await browser.newContext(options);
  try {
    return await run(await context.newPage());
  } finally {
    await context.close();
  }
}

/** The options a context of this project is made with, its device's size and kind kept. */
const projectOptions = (use: BrowserContextOptions, extra: BrowserContextOptions): BrowserContextOptions => ({
  viewport: use.viewport,
  userAgent: use.userAgent,
  deviceScaleFactor: use.deviceScaleFactor,
  isMobile: use.isMobile,
  hasTouch: use.hasTouch,
  ...extra,
});

test('follows a dark device until Light is pressed, and keeps Light before the page has run', async ({ browser, baseURL }, testInfo) => {
  test.setTimeout(150_000);
  await inContext(browser, projectOptions(testInfo.project.use, { baseURL, colorScheme: 'dark' }), async (page) => {
    await openPage(page);
    await expect(side(page, 'Dark')).toHaveAttribute('aria-checked', 'true');
    await expect(side(page, 'Light')).toHaveAttribute('aria-checked', 'false');
    await expect(page.locator('html')).toHaveAttribute('data-mantine-color-scheme', 'dark');
    expect(await page.evaluate((key) => localStorage.getItem(key), KEY), 'nothing kept before a press').toBeNull();

    await side(page, 'Light').click();
    await expect(page.locator('html')).toHaveAttribute('data-mantine-color-scheme', 'light');
    await expect(side(page, 'Light')).toHaveAttribute('aria-checked', 'true');
    expect(await page.evaluate((key) => localStorage.getItem(key), KEY)).toBe('light');
    const bodyLight = await page.evaluate(() => getComputedStyle(document.body).backgroundColor);

    // Opened again on the dark device, the page is light before its own script has run.
    const early = await beforeTheBundle(page);
    expect(early.boot, "read before the page's script ran").toBe(true);
    expect(early.scheme, 'the kept side, applied by the early script').toBe('light');
    await expect(scheme(page).or(page.getByTestId('header-more'))).toBeVisible({ timeout: 60_000 });
    await expect(page.locator('html')).toHaveAttribute('data-mantine-color-scheme', 'light');
    expect(await page.evaluate(() => getComputedStyle(document.body).backgroundColor)).toBe(bodyLight);
  });
});

test('is one tab stop after "Limits", chosen by the arrows, with a ring that stands out on the grey line', async ({ browser, baseURL }, testInfo) => {
  test.skip(isPhone(testInfo.project.name), 'The keyboard is checked at desktop width.');
  test.setTimeout(150_000);
  for (const colorScheme of ['light', 'dark'] as const) {
    await inContext(browser, projectOptions(testInfo.project.use, { baseURL, colorScheme }), async (page) => {
      await openPage(page);
      const chosen = side(page, colorScheme === 'light' ? 'Light' : 'Dark');
      await page.getByTestId('header-limits-control').focus();
      await page.keyboard.press('Tab');
      await expect(chosen, `Tab from Limits lands on the chosen side (${colorScheme})`).toBeFocused();
      const ring = await chosen.evaluate((el) => {
        const css = getComputedStyle(el);
        return {
          style: css.outlineStyle,
          width: parseFloat(css.outlineWidth),
          colour: css.outlineColor,
          bar: getComputedStyle(document.querySelector('[data-testid="header-limits"]')!).backgroundColor,
        };
      });
      expect(ring.style, `the ring is drawn (${colorScheme})`).toBe('solid');
      expect(ring.width, `the ring is at least 2 px (${colorScheme})`).toBeGreaterThanOrEqual(2);
      const ratio = await contrastOf(page, ring.colour, ring.bar);
      testInfo.annotations.push({ type: `ring, ${colorScheme}`, description: `${ring.colour} on ${ring.bar}: ${ratio.toFixed(2)}:1` });
      expect(ratio, `the ring against the grey line (${colorScheme})`).toBeGreaterThanOrEqual(3);

      // From Light, the right arrow chooses Dark and takes the focus there; the left arrow comes back.
      if (colorScheme === 'light') {
        await page.keyboard.press('ArrowRight');
        await expect(side(page, 'Dark')).toBeFocused();
        await expect(side(page, 'Dark')).toHaveAttribute('aria-checked', 'true');
        await expect(page.locator('html')).toHaveAttribute('data-mantine-color-scheme', 'dark');
        await expect(side(page, 'Light')).toHaveAttribute('tabindex', '-1');
        await page.keyboard.press('ArrowLeft');
        await expect(side(page, 'Light')).toBeFocused();
        await expect(page.locator('html')).toHaveAttribute('data-mantine-color-scheme', 'light');
      }
      // The next Tab leaves the group for the workspace's own line.
      await page.keyboard.press('Tab');
      await expect(scheme(page).getByRole('radio').filter({ has: page.locator(':focus') })).toHaveCount(0);
      expect(await page.evaluate(() => document.activeElement?.closest('[role="radiogroup"]') === null)).toBe(true);
    });
  }
});

test("keeps the header's second line on one row with the switch on it, icons only below 1,100 px", async ({ page }, testInfo) => {
  test.skip(isPhone(testInfo.project.name), 'The one-row second line is checked at desktop widths.');
  test.setTimeout(150_000);
  for (const width of [900, 1060, 1099, 1100, 1280, 1366]) {
    await page.setViewportSize({ width, height: 800 });
    await page.goto(pagePath);
    await expect(page.getByTestId('header-reset')).toBeVisible({ timeout: 60_000 });
    await expect(page.getByTestId('header-how')).toBeVisible();
    await expect(scheme(page)).toBeVisible();
    const row = await page.evaluate(async () => {
      await new Promise((done) => requestAnimationFrame(() => requestAnimationFrame(done)));
      const line = document.querySelector('[data-testid="header-practice"]')!;
      const sentences = [...line.querySelectorAll<HTMLElement>('[data-sentence]')].filter(
        (el) => getComputedStyle(el).visibility !== 'hidden',
      );
      const boxes = [
        ...sentences,
        document.querySelector('[data-testid="header-limits-control"]')!,
        document.querySelector('[data-testid="header-scheme"]')!,
        ...document.querySelectorAll('.header-workspace > *'),
      ]
        .map((el) => ({ name: el.getAttribute('data-testid') ?? el.textContent ?? '', box: el.getBoundingClientRect() }))
        .filter((drawn) => drawn.box.width > 0);
      const top = Math.max(...boxes.map((drawn) => drawn.box.top));
      const bottom = Math.min(...boxes.map((drawn) => drawn.box.bottom));
      const bar = document.querySelector('[data-testid="header-limits"]')!.getBoundingClientRect();
      const limits = document.querySelector('[data-testid="header-limits-control"]')!.getBoundingClientRect();
      const group = document.querySelector('[data-testid="header-scheme"]')!.getBoundingClientRect();
      return {
        names: boxes.map((drawn) => drawn.name),
        shared: bottom - top,
        height: bar.height,
        right: Math.max(...boxes.map((drawn) => drawn.box.right)) - bar.right,
        sideways: document.documentElement.scrollWidth - window.innerWidth,
        words: [...document.querySelectorAll<HTMLElement>('.header-scheme-word')].map((w) => w.getBoundingClientRect().width),
        sameHeight: Math.abs(group.height - limits.height),
        afterLimits: group.left >= limits.right,
        widths: boxes.map((drawn) => `${drawn.name.slice(0, 24)} ${Math.round(drawn.box.width)}@${Math.round(drawn.box.top)}`),
        room: bar.width,
      };
    });
    testInfo.annotations.push({ type: `second line at ${width} px`, description: JSON.stringify(row) });
    for (const name of ['header-limits-control', 'header-scheme', 'header-reset', 'header-how', 'header-api'])
      expect(row.names, `${name} on the second line at ${width} px`).toContain(name);
    expect(row.shared, `everything on the second line on one row at ${width} px`).toBeGreaterThan(8);
    expect(row.height, `the second line is one row high at ${width} px`).toBeLessThan(44);
    expect(row.right, `nothing of the row past its right end at ${width} px`).toBeLessThanOrEqual(0);
    expect(row.sideways, `no sideways scroll of the page at ${width} px`).toBeLessThanOrEqual(0);
    expect(row.afterLimits, `the switch after Limits at ${width} px`).toBe(true);
    expect(row.sameHeight, `the switch as tall as Limits at ${width} px`).toBeLessThanOrEqual(1);
    for (const w of row.words)
      if (width >= 1100) expect(w, `the words shown at ${width} px`).toBeGreaterThan(20);
      else expect(w, `icons only at ${width} px`).toBeLessThanOrEqual(1);
  }
});

test('opens the API page in the side chosen', async ({ page }, testInfo) => {
  test.skip(isPhone(testInfo.project.name), 'Checked once, at desktop width.');
  test.setTimeout(120_000);
  await openPage(page);
  await side(page, 'Dark').click();
  await expect(page.locator('html')).toHaveAttribute('data-mantine-color-scheme', 'dark');
  await page.goto(`${pagePath}api/v1/docs/`);
  await expect(page.locator('html')).toHaveAttribute('data-mantine-color-scheme', 'dark', { timeout: 30_000 });
});

test('passes the automated accessibility check on the header in both schemes', async ({ browser, baseURL }, testInfo) => {
  test.skip(isPhone(testInfo.project.name), 'The header is checked at desktop width.');
  test.setTimeout(150_000);
  for (const colorScheme of ['light', 'dark'] as const) {
    await inContext(browser, projectOptions(testInfo.project.use, { baseURL, colorScheme }), async (page) => {
      await openPage(page);
      const axe = await new AxeBuilder({ page })
        .include('header.app-header')
        .withRules(['color-contrast', 'aria-allowed-role', 'aria-required-children', 'label-content-name-mismatch'])
        .analyze();
      expect(
        axe.violations.map((v) => `${v.id}: ${v.nodes.map((n) => n.target.join(' ')).join(' | ')}`),
        `axe on the header (${colorScheme})`,
      ).toEqual([]);
    });
  }
});

test('gives each side a finger’s height on a phone, behind More, and the folded header stays short', async ({ page }, testInfo) => {
  test.skip(!isPhone(testInfo.project.name), 'The phone only.');
  test.setTimeout(120_000);
  await page.goto(pagePath);
  const more = page.getByTestId('header-more');
  await expect(more).toBeVisible({ timeout: 60_000 });
  await expect(scheme(page)).toBeHidden();
  const folded = await page.locator('header.app-header').evaluate((h) => h.getBoundingClientRect().height);
  expect(folded, "the folded header's height").toBeLessThanOrEqual(120);
  await more.click();
  await expect(scheme(page)).toBeVisible();
  for (const name of ['Light', 'Dark'] as const) {
    const box = await side(page, name).boundingBox();
    expect(box!.height, `${name} is a finger high`).toBeGreaterThanOrEqual(44);
    await expect(side(page, name)).toContainText(name);
  }
  expect(await page.evaluate(() => document.documentElement.scrollWidth - window.innerWidth)).toBeLessThanOrEqual(0);
});

test("answers the device's request for more contrast before the page has run, and the check finds nothing", async ({ browser, baseURL }, testInfo) => {
  test.setTimeout(240_000);
  for (const colorScheme of ['light', 'dark'] as const) {
    await inContext(browser, projectOptions(testInfo.project.use, { baseURL, colorScheme, contrast: 'more' }), async (page) => {
      await page.goto(`${pagePath}favicon.svg`);
      const emulated = await page.evaluate(() => matchMedia('(prefers-contrast: more)').matches);
      testInfo.annotations.push({ type: `contrast: more, ${colorScheme}`, description: emulated ? 'emulated' : 'not emulated by this engine' });
      test.skip(!emulated, `${testInfo.project.name}: this engine does not emulate prefers-contrast, so the check was not run`);

      const early = await beforeTheBundle(page);
      expect(early.boot, "read before the page's script ran").toBe(true);
      expect(early.contrast, 'the early script answers the request').toBe('high');
      await openPage(page);
      await expect(page.locator('html')).toHaveAttribute('data-kit-contrast', 'high');
      const look = await page.evaluate(() => {
        const chosen = document.querySelector('[data-testid="header-scheme"] [aria-checked="true"]')!;
        return {
          text: getComputedStyle(document.body).color,
          chosenFill: getComputedStyle(chosen).backgroundColor,
          otherFill: getComputedStyle(document.querySelector('[data-testid="header-scheme"] [aria-checked="false"]')!).backgroundColor,
        };
      });
      expect(look.text, `the text is ${colorScheme === 'light' ? 'black' : 'white'}`).toBe(
        colorScheme === 'light' ? 'rgb(0, 0, 0)' : 'rgb(255, 255, 255)',
      );
      expect(look.chosenFill, 'the chosen side is filled with the text colour').toBe(look.text);
      expect(look.otherFill).not.toBe(look.text);
      // The switch's hint says so, on keyboard focus.
      await page.getByTestId('header-limits-control').focus();
      await page.keyboard.press('Tab');
      await expect(side(page, colorScheme === 'light' ? 'Light' : 'Dark')).toBeFocused();
      await expect(page.getByRole('tooltip')).toContainText('Higher contrast is on, as this device asks.');
      await page.keyboard.press('Escape');
      await expect(page.getByRole('tooltip')).toBeHidden();

      await expect(page.getByTestId('headline')).toBeVisible({ timeout: 60_000 });
      await expect(page.locator('tr[data-testid^="order-row-"]').first()).toBeVisible({ timeout: 60_000 });
      const axe = await new AxeBuilder({ page })
        .include('header.app-header')
        .include('[data-testid="headline"]')
        .include('table[aria-label="Orders"] tbody tr[data-testid^="order-row-"]')
        .withRules(['color-contrast'])
        .analyze();
      expect(
        axe.violations.map((v) => `${v.id}: ${v.nodes.map((n) => n.target.join(' ')).join(' | ')}`),
        `colour contrast under more contrast (${colorScheme})`,
      ).toEqual([]);
      // The line where an ingredient runs out keeps its contrast on its band.
      const runOut = await new AxeBuilder({ page })
        .include('table[aria-label="Orders"] tbody tr.board-run-out')
        .withRules(['color-contrast'])
        .analyze();
      expect(
        runOut.violations.map((v) => `${v.id}: ${v.nodes.map((n) => n.target.join(' ')).join(' | ')}`),
        `colour contrast of the run-out line under more contrast (${colorScheme})`,
      ).toEqual([]);
      // The table's other lines (the folded run of ready orders) are read and reported.
      const lines = await new AxeBuilder({ page })
        .include('table[aria-label="Orders"] tbody tr:not([data-testid^="order-row-"]):not(.board-run-out)')
        .withRules(['color-contrast'])
        .analyze();
      testInfo.annotations.push({
        type: `colour contrast of the table's other lines, more contrast, ${colorScheme}`,
        description: JSON.stringify(
          lines.violations.flatMap((v) => v.nodes.map((n) => `${n.target.join(' ')}: ${n.any.map((c) => c.message).join(' ')}`)),
        ),
      });
    });
  }
  // Without the request, normal contrast.
  await inContext(browser, projectOptions(testInfo.project.use, { baseURL, contrast: 'no-preference' }), async (page) => {
    const early = await beforeTheBundle(page);
    expect(early.contrast).toBe('normal');
  });
});

test('keeps the chosen side told apart under forced colours', async ({ browser, baseURL }, testInfo) => {
  test.skip(testInfo.project.name !== 'desktop', 'Forced colours are emulated in Chromium only.');
  test.setTimeout(120_000);
  await inContext(browser, { baseURL, viewport: DESK, forcedColors: 'active' }, async (page) => {
    await openPage(page);
    expect(await page.evaluate(() => matchMedia('(forced-colors: active)').matches)).toBe(true);
    const fills = await page.evaluate(() =>
      ['true', 'false'].map(
        (c) => getComputedStyle(document.querySelector(`[data-testid="header-scheme"] [aria-checked="${c}"]`)!).backgroundColor,
      ),
    );
    expect(fills[0], 'the chosen side has a fill of its own').not.toBe(fills[1]);
  });
});

// ---- A release by the keyboard alone ----

/** The first ready order on the board, by its queue position, read from the reference calculation's outputs. */
function firstReadyPosition(): number {
  const file = join(referenceDir, 'board.json');
  if (!existsSync(file)) throw new Error(`The reference file ${file} is missing: the route tests read their figures from it.`);
  const orders = JSON.parse(readFileSync(file, 'utf8')).orders as { position: number; state: string }[];
  return Math.min(...orders.filter((o) => o.state === 'ready').map((o) => o.position));
}

async function resetWorkspace(page: Page) {
  const api = (route: string) => `${pagePath}api/v1${route}`;
  const now = await page.request.get(api('/workspace'));
  expect(now.status(), 'GET /workspace answers 200').toBe(200);
  const generation = (await now.json()).context.generation as number;
  const reset = await page.request.post(api('/workspace/reset'), {
    headers: { 'X-Contrast-Request': '1', 'X-Contrast-Generation': String(generation), 'Idempotency-Key': randomUUID() },
    data: {},
  });
  expect(reset.status(), 'the reset answers 200').toBe(200);
}

async function releasedOrders(page: Page): Promise<number> {
  const board = await page.request.get(`${pagePath}api/v1/board`);
  expect(board.status()).toBe(200);
  return (await board.json()).summary.byState.released.orders;
}

/** The focused element is the one expected, whole on the screen, and draws a ring at least 2 px wide. */
async function focusedAndRinged(page: Page, el: Locator, what: string) {
  await expect(el, `${what} has the focus`).toBeFocused({ timeout: 15_000 });
  await expect(el, `${what} is on the screen`).toBeInViewport();
  const ring = await el.evaluate((node) => {
    const css = getComputedStyle(node);
    return { style: css.outlineStyle, width: parseFloat(css.outlineWidth), shadow: css.boxShadow };
  });
  expect(ring.style !== 'none' && ring.width >= 2, `${what} draws the focus ring (${JSON.stringify(ring)})`).toBe(true);
}

/** The review has opened and taken the focus, as a reader at the keyboard waits for it to. */
async function focusInside(dialog: Locator) {
  await expect
    .poll(() => dialog.evaluate((node) => node.contains(document.activeElement)), { timeout: 15_000 })
    .toBe(true);
}

/** Presses Tab until the element has the focus, at most `most` times. */
async function tabTo(page: Page, el: Locator, most: number) {
  for (let i = 0; i < most && !(await el.evaluate((node) => node === document.activeElement)); i += 1) await page.keyboard.press('Tab');
}

test('releases an order by the keyboard alone, from a tick to the packing list, after leaving the review once', async ({ page }, testInfo) => {
  test.skip(isPhone(testInfo.project.name), "The bar's phone form is the selection bar's own test.");
  test.setTimeout(300_000);
  await resetWorkspace(page);
  try {
    const position = firstReadyPosition();
    await page.goto(pagePath);
    await expect(page.getByTestId('headline')).toBeVisible({ timeout: 120_000 });
    const orders = page.getByRole('region', { name: 'Orders' });
    const box = page.getByTestId(`select-order-${position}`);
    if (!(await box.isVisible())) {
      // The run of ready orders is folded: its button, by the keyboard.
      const fold = orders.locator('.board-fold button').first();
      await fold.focus();
      await page.keyboard.press('Enter');
    }
    await expect(box).toBeVisible({ timeout: 30_000 });
    expect(await releasedOrders(page), 'nothing released at the start').toBe(0);

    // The review left by Escape, then Clear: nothing is reserved, nothing stays ticked.
    await box.focus();
    await focusedAndRinged(page, box, 'the tick box');
    await page.keyboard.press('Space');
    await expect(box).toBeChecked();
    const bar = page.getByTestId('selection-bar');
    const review = bar.getByTestId('selection-bar-review');
    await expect(review).toBeVisible();
    await orders.getByRole('table', { name: 'Orders' }).evaluate((table) => {
      const all = [...table.querySelectorAll<HTMLElement>('a[href], button:not([disabled]), input:not([disabled])')];
      all.at(-1)!.focus();
    });
    await tabTo(page, review, 10);
    await focusedAndRinged(page, review, "the bar's review button");
    await page.keyboard.press('Enter');
    const dialog = page.getByTestId('release-preview');
    const approve = dialog.getByTestId('release-approve');
    await expect(approve).toBeVisible({ timeout: 60_000 });
    await focusInside(dialog);
    await page.keyboard.press('Escape');
    await expect(dialog).toBeHidden({ timeout: 15_000 });
    expect(await releasedOrders(page), 'Escape reserves nothing').toBe(0);
    await focusedAndRinged(page, review, "the bar's review button, again after Escape");
    // Clear stands just before the review button in the bar.
    const clear = bar.getByTestId('selection-bar-clear');
    await page.keyboard.press('Shift+Tab');
    await focusedAndRinged(page, clear, 'Clear');
    await page.keyboard.press('Enter');
    await expect(bar).toHaveCount(0);
    await expect(box).not.toBeChecked();
    expect(await releasedOrders(page), 'Clear reserves nothing').toBe(0);

    // The release itself: tick, the review, the release, the packing list.
    await box.focus();
    await page.keyboard.press('Space');
    await expect(box).toBeChecked();
    await orders.getByRole('table', { name: 'Orders' }).evaluate((table) => {
      const all = [...table.querySelectorAll<HTMLElement>('a[href], button:not([disabled]), input:not([disabled])')];
      all.at(-1)!.focus();
    });
    await tabTo(page, review, 10);
    await focusedAndRinged(page, review, "the bar's review button");
    await page.keyboard.press('Enter');
    await expect(approve).toBeEnabled({ timeout: 60_000 });
    await focusInside(dialog);
    await tabTo(page, approve, 30);
    await focusedAndRinged(page, approve, 'the release button');
    await page.keyboard.press('Enter');
    await expect(dialog).toBeHidden({ timeout: 60_000 });
    const packing = page.locator('[data-kit-tour="release"] [data-testid$="-packing-list"]').first();
    await expect(packing).toBeVisible({ timeout: 60_000 });
    await expect.poll(() => releasedOrders(page), { timeout: 30_000 }).toBe(1);
    await expect(page.getByTestId('released-banner')).toBeVisible({ timeout: 30_000 });
    await focusedAndRinged(page, packing, "the release's packing list link");
    await page.keyboard.press('Enter');
    await expect(page.getByTestId('packing-list')).toBeVisible({ timeout: 30_000 });
  } finally {
    await resetWorkspace(page);
  }
});
