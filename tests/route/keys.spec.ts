import { test, expect, type Locator, type Page, type TestInfo } from '@playwright/test';
import { existsSync, readFileSync } from 'node:fs';
import { join } from 'node:path';

// "Why not?" by the keyboard alone, through the real gateway, in every engine the configuration names for this file
// (Chromium, Firefox and WebKit). The window opens on the demonstration order's row with the focus inside it; pressing
// a control that changes what the window shows (Lots passed over, Back to the order) leaves the focus inside the
// window, never on the page's body, and Escape then closes it; the first Escape on a title bar button closes it too;
// minimised and restored, the window keeps the scroll its content had and the focus lands on something in sight;
// "See the shortage" inside the window gives the focus to the shortage view's heading. On a phone the window is a
// sheet that reaches the screen's foot. In both schemes, the Store box, the state filter and the packs number box,
// reached by Tab, draw the page's one focus ring like every other control. It only reads: nothing is decided or
// released here.
//
// The order is found by its queue position, read from the reference calculation's outputs in tests/reference/, never
// written into this file.

const pagePath = process.env.CONTRAST_PAGE_PATH || '/contrast/';
const referenceDir = process.env.CONTRAST_REFERENCE_DIR || join(__dirname, '..', 'reference');

function demonstrationPosition(): number {
  const file = join(referenceDir, 'extras.json');
  if (!existsSync(file)) throw new Error(`The reference file ${file} is missing: the route tests read their figures from it.`);
  return JSON.parse(readFileSync(file, 'utf8')).demonstrationOrder.position;
}

/** Whether the element the focus is on lies inside the "Why not?" window, and is not the page's body. */
const focusInWindow = (page: Page) =>
  page.evaluate(() => {
    const at = document.activeElement;
    return !!at && at !== document.body && !!document.querySelector('.evidence-window')?.contains(at);
  });

/** The board, its demonstration order's "Why not?" focused and pressed with Enter: the window open for it. */
async function openByKeys(page: Page): Promise<{ whyNot: Locator; dialog: Locator }> {
  await page.goto(pagePath);
  const row = page.getByRole('table', { name: 'Orders' }).getByTestId(`order-row-${demonstrationPosition()}`);
  await expect(row).toBeVisible({ timeout: 60_000 });
  const whyNot = row.getByRole('button', { name: 'Why not?' });
  await whyNot.focus();
  await page.keyboard.press('Enter');
  const dialog = page.getByRole('dialog', { name: /^Lakeview Supermarket/ });
  await expect(dialog).toBeVisible({ timeout: 30_000 });
  await expect(dialog.getByTestId('open-lots')).toBeVisible({ timeout: 30_000 });
  await expect.poll(() => focusInWindow(page), { message: 'the focus is inside the window as it opens' }).toBe(true);
  return { whyNot, dialog };
}

/** The window at desktop width: the phone's project checks the sheet instead. */
async function atDesktop(page: Page, project: string) {
  test.skip(project === 'phone', 'The window is checked at desktop width here.');
  await page.setViewportSize({ width: 1280, height: 800 });
}

test('the focus stays inside the window as what it shows changes, and Escape closes it', async ({ page }, testInfo) => {
  test.setTimeout(120_000);
  await atDesktop(page, testInfo.project.name);
  const { whyNot, dialog } = await openByKeys(page);
  await dialog.getByTestId('open-lots').focus();
  await page.keyboard.press('Enter');
  await expect(dialog.getByTestId('lots-passed-over')).toBeVisible();
  await expect.poll(() => focusInWindow(page), { message: 'after Lots passed over' }).toBe(true);
  await page.keyboard.press('Tab');
  expect(await focusInWindow(page), 'Tab stays inside the window').toBe(true);
  await dialog.getByRole('button', { name: /Back to the order/ }).focus();
  await page.keyboard.press('Enter');
  await expect(dialog.getByTestId('open-lots')).toBeVisible();
  await expect.poll(() => focusInWindow(page), { message: 'after Back to the order' }).toBe(true);
  await page.keyboard.press('Escape');
  await expect(dialog).toHaveCount(0);
  await expect(whyNot).toBeFocused();
});

test('the first Escape on a title bar button closes the window', async ({ page }, testInfo) => {
  test.setTimeout(120_000);
  await atDesktop(page, testInfo.project.name);
  const { dialog } = await openByKeys(page);
  // From the heading, Shift+Tab goes back to the title bar's last button, Close, whose tooltip opens on the focus
  // (Firefox stops on the content's scrolled box on the way).
  const close = dialog.getByRole('button', { name: 'Close', exact: true });
  for (let i = 0; i < 3 && !(await close.evaluate((el) => el === document.activeElement)); i += 1)
    await page.keyboard.press('Shift+Tab');
  await expect(close).toBeFocused();
  await expect(page.getByRole('tooltip')).toBeVisible();
  await page.keyboard.press('Escape');
  await expect(dialog).toHaveCount(0);
});

test('minimised and restored, the window keeps its scroll and the focus lands in sight', async ({ page }, testInfo) => {
  test.setTimeout(120_000);
  await atDesktop(page, testInfo.project.name);
  const { dialog } = await openByKeys(page);
  const content = dialog.locator('.evidence-window-content');
  const room = await content.evaluate((el) => el.scrollHeight - el.clientHeight);
  expect(room, 'the content can be scrolled').toBeGreaterThan(200);
  const top = await content.evaluate((el) => {
    el.scrollTop = Math.round((el.scrollHeight - el.clientHeight) / 2);
    return el.scrollTop;
  });
  await page.keyboard.press('Alt+m');
  const restore = page.getByTestId('evidence-tab').getByRole('button', { name: /^Restore/ });
  await expect(restore).toBeFocused();
  await page.keyboard.press('Enter');
  await expect(dialog).toBeVisible();
  await expect.poll(() => content.evaluate((el) => el.scrollTop)).toBe(top);
  await expect.poll(() => focusInWindow(page), { message: 'the focus is inside the window' }).toBe(true);
  const inSight = () => page.evaluate(() => {
    const at = document.activeElement as HTMLElement;
    const r = at.getBoundingClientRect();
    const box = document.querySelector('.evidence-window-content')!.getBoundingClientRect();
    const inContent = document.querySelector('.evidence-window-content')!.contains(at);
    const within = r.top >= 0 && r.bottom <= window.innerHeight && r.width > 0;
    return within && (!inContent || (r.top >= box.top && r.bottom <= box.bottom));
  });
  await expect.poll(inSight, { message: 'the focused element is in sight' }).toBe(true);
});

test('See the shortage inside the window gives the focus to the shortage view', async ({ page }, testInfo) => {
  test.setTimeout(120_000);
  await atDesktop(page, testInfo.project.name);
  const { dialog } = await openByKeys(page);
  await dialog.getByRole('link', { name: 'See the shortage' }).first().focus();
  await page.keyboard.press('Enter');
  const heading = page.getByTestId('shortage-heading');
  await expect(heading).toBeVisible({ timeout: 30_000 });
  await expect(heading).toBeFocused();
});

/**
 * The focused element's outline beside the page's one ring: the theme's colour (read through a probe that takes
 * `--kit-focus-ring`) and width (`--kit-focus-ring-width`), and the outline's contrast with the first colour behind
 * it, the nearest box up the tree that is not transparent.
 */
const ringOf = (control: Locator) =>
  control.evaluate((el) => {
    const css = getComputedStyle(el);
    const probe = document.createElement('span');
    probe.style.color = 'var(--kit-focus-ring)';
    document.body.append(probe);
    const ring = getComputedStyle(probe).color;
    probe.remove();
    const channels = (c: string) => (c.match(/[\d.]+/g) ?? []).map(Number);
    const luminance = (c: string) => {
      const [r, g, b] = channels(c).map((v) => {
        const s = v / 255;
        return s <= 0.03928 ? s / 12.92 : ((s + 0.055) / 1.055) ** 2.4;
      });
      return 0.2126 * r + 0.7152 * g + 0.0722 * b;
    };
    let around = 'rgb(255, 255, 255)';
    for (let at = el.parentElement; at; at = at.parentElement) {
      const bg = getComputedStyle(at).backgroundColor;
      const alpha = channels(bg)[3];
      if (bg !== 'transparent' && alpha !== 0) {
        around = bg;
        break;
      }
    }
    const [hi, lo] = [luminance(css.outlineColor), luminance(around)].sort((a, b) => b - a);
    return {
      focused: el === document.activeElement,
      style: css.outlineStyle,
      width: css.outlineWidth,
      color: css.outlineColor,
      ring,
      themeWidth: getComputedStyle(document.documentElement).getPropertyValue('--kit-focus-ring-width').trim(),
      contrast: Math.round(((hi + 0.05) / (lo + 0.05)) * 100) / 100,
    };
  });

/** Tab, at most `presses` times, until the control has the focus. */
async function tabTo(page: Page, control: Locator, presses: number) {
  for (let i = 0; i < presses && !(await control.evaluate((el) => el === document.activeElement)); i += 1)
    await page.keyboard.press('Tab');
  await expect(control).toBeFocused();
}

/** The focused control draws the page's ring: solid, the theme's colour and width, 3:1 or more against what is behind. */
async function expectRing(control: Locator, what: string) {
  const ring = await ringOf(control);
  expect(ring.focused, `${what} has the focus`).toBe(true);
  expect(ring.style, `${what} draws a solid outline`).toBe('solid');
  expect(ring.width, `${what}'s outline is the theme's width`).toBe(ring.themeWidth);
  expect(ring.color, `${what}'s outline is the theme's ring colour`).toBe(ring.ring);
  expect(ring.contrast, `${what}'s ring against what lies behind it`).toBeGreaterThanOrEqual(3);
}

/** In one scheme: a text box, a list and a number box reached by Tab each draw the page's one ring. */
const ringsInScheme = (scheme: 'light' | 'dark') => async ({ page }: { page: Page }, testInfo: TestInfo) => {
  test.setTimeout(240_000);
  await atDesktop(page, testInfo.project.name);
  await page.emulateMedia({ colorScheme: scheme });
  await page.goto(pagePath);
  const search = page.getByTestId('board-search');
  await expect(search).toBeVisible({ timeout: 60_000 });
  // From the board's chosen tab, Tab reaches the Store box, then the state filter.
  await page.getByRole('tablist', { name: 'Board tabs' }).getByRole('tab', { selected: true }).focus();
  await tabTo(page, search, 4);
  await expectRing(search, 'the Store box');
  const filter = page.getByTestId('board-state-filter');
  await tabTo(page, filter, 3);
  await expectRing(filter, 'the state filter');

  // The first open shortage's view: from the packs slider, Tab reaches the number box.
  const list = (await (await page.request.get(`${pagePath}api/v1/shortages`)).json()) as {
    items: { episodeId: string }[];
  };
  expect(list.items.length, 'a shortage is open').toBeGreaterThan(0);
  await page.goto(`${pagePath}#/shortages/${encodeURIComponent(list.items[0].episodeId)}`);
  const block = page.getByTestId('packs');
  const box = block.getByTestId('packs-box');
  await expect(box).toBeVisible({ timeout: 180_000 });
  await block.getByRole('slider').focus();
  await tabTo(page, box, 4);
  await expectRing(box, 'the packs number box');
};

test("in light, a text box, a list and a number box reached by Tab draw the page's one ring", ringsInScheme('light'));
test("in dark, a text box, a list and a number box reached by Tab draw the page's one ring", ringsInScheme('dark'));

test('on a phone the window is a sheet that reaches the screen foot', async ({ page }, testInfo) => {
  test.skip(testInfo.project.name === 'desktop', 'The sheet is checked at a phone size.');
  test.setTimeout(120_000);
  await page.setViewportSize({ width: 390, height: 844 });
  await page.goto(pagePath);
  const row = page.getByRole('table', { name: 'Orders' }).getByTestId(`order-row-${demonstrationPosition()}`);
  await expect(row).toBeVisible({ timeout: 60_000 });
  await row.getByRole('button', { name: 'Why not?' }).click();
  const sheet = page.locator('.evidence-window.evidence-sheet');
  await expect(sheet).toBeVisible({ timeout: 30_000 });
  const box = await sheet.evaluate((el) => {
    const r = el.getBoundingClientRect();
    return { bottom: r.bottom, left: r.left, right: r.right, height: window.innerHeight, width: window.innerWidth };
  });
  expect(Math.abs(box.bottom - box.height), 'the sheet reaches the foot').toBeLessThanOrEqual(1);
  expect(box.left).toBeLessThanOrEqual(1);
  expect(Math.abs(box.right - box.width)).toBeLessThanOrEqual(1);
});
