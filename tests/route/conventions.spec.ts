import { test, expect, type Locator, type Page } from '@playwright/test';

// One look per thing across the page, through the real gateway at desktop width. Every window and drawer closes by the
// same control: an outlined button with a cross and the word "Close", at least 44 px high, in its title bar. A link that
// stands alone (the header's "How this was calculated" and "API", the right column's lines that open a view) is drawn in
// the link colour with no line under it at rest and a line under the pointer. The API page uses the board's own orange.
// It only reads: the release review is opened and closed, which reserves nothing.

const pagePath = process.env.CONTRAST_PAGE_PATH || '/contrast/';

test.beforeEach(({}, testInfo) => {
  test.skip(testInfo.project.name !== 'desktop', 'The conventions are checked once, at desktop width.');
});

async function boardReady(page: Page) {
  await page.goto(pagePath);
  await expect(page.getByTestId('headline')).toBeVisible({ timeout: 120_000 });
}

/** The window's Close is the page's one close control: its class, its words, a cross before them, its height. */
async function oneClose(where: Locator, what: string): Promise<Locator> {
  const close = where.getByRole('button', { name: 'Close', exact: true });
  await expect(close, `${what} has one Close`).toHaveCount(1, { timeout: 30_000 });
  await expect(close, `${what}'s Close is the page's close control`).toHaveClass(/\bkit-close\b/);
  await expect(close, `${what}'s Close shows its word`).toHaveText('Close');
  // Its own laid-out height, which a window's opening scale does not shrink while it plays.
  const look = await close.evaluate((el) => {
    const css = getComputedStyle(el);
    return { icons: el.querySelectorAll('svg').length, border: css.borderTopStyle, height: (el as HTMLElement).offsetHeight };
  });
  expect(look.icons, `${what}'s Close has its cross`).toBe(1);
  expect(look.border, `${what}'s Close is outlined`).toBe('solid');
  expect(look.height, `${what}'s Close is at least 44 px high`).toBeGreaterThanOrEqual(44);
  return close;
}

test('every window and drawer closes by the same control', async ({ page }) => {
  test.setTimeout(240_000);
  await boardReady(page);

  // The "Why not?" window: its Close in the title bar beside Move and Minimise, its explanation shown on the focus.
  const whyNot = page.getByRole('table', { name: 'Orders' }).getByRole('button', { name: 'Why not?' }).first();
  await whyNot.click();
  const window = page.locator('.evidence-window');
  await expect(window).toBeVisible({ timeout: 30_000 });
  const windowClose = await oneClose(window, 'The "Why not?" window');
  // Reached from the keyboard (back to Minimise, then forward again), it opens its explanation.
  await windowClose.focus();
  await page.keyboard.press('Shift+Tab');
  await page.keyboard.press('Tab');
  await expect(windowClose).toBeFocused();
  // Its own explanation, by name: Minimise's, met on the way back, may still be fading out beside it.
  await expect(page.getByRole('tooltip', { name: 'Close', exact: true })).toBeVisible();
  await windowClose.click();
  await expect(window).toHaveCount(0);

  // The views over the board, each opened by its own address.
  for (const [hash, name] of [
    ['#/suppliers', 'Late deliveries by supplier'],
    ['#/next-lot', 'Next lot to use'],
    ['#/humidity', 'Humidity alerts'],
  ] as const) {
    await page.goto(`${pagePath}${hash}`);
    const dialog = page.getByRole('dialog', { name });
    await expect(dialog).toBeVisible({ timeout: 30_000 });
    await (await oneClose(dialog, name)).click();
    await expect(dialog).toHaveCount(0);
  }

  // The drawers: how the board was calculated, what the product holds, the next working day.
  await boardReady(page);
  await page.getByRole('button', { name: 'How this was calculated' }).click();
  const calculation = page.getByRole('dialog', { name: 'How this was calculated' });
  await expect(calculation).toBeVisible({ timeout: 30_000 });
  await (await oneClose(calculation, 'How this was calculated')).click();
  await expect(calculation).toHaveCount(0);

  await page.getByTestId('product-held-open').click();
  const held = page.getByTestId('product-held');
  await expect(held).toBeVisible({ timeout: 30_000 });
  await (await oneClose(held, 'What the product holds')).click();
  await expect(page.getByTestId('product-held-intro')).toHaveCount(0);

  const dayLink = page.getByTestId('day-ahead-open');
  await dayLink.scrollIntoViewIfNeeded();
  await dayLink.click();
  const day = page.getByTestId('day-ahead');
  await expect(day.getByRole('heading').first()).toBeVisible({ timeout: 60_000 });
  await (await oneClose(day, 'The next working day')).click();
  await expect(day).toHaveCount(0);

  // The release review: a Close at the head's right end leaves it, and nothing is reserved.
  const before = (await (await page.request.get(`${pagePath}api/v1/board`)).json()).summary.byState.released.orders;
  const orders = page.getByRole('region', { name: 'Orders' });
  const box = orders.locator('[data-testid^="select-order-"]').first();
  if (!(await box.isVisible())) await orders.locator('.board-fold button').first().click();
  await expect(box).toBeVisible({ timeout: 30_000 });
  await box.check();
  await page.getByTestId('selection-bar').getByTestId('selection-bar-review').click();
  const review = page.getByTestId('release-preview');
  await expect(review.getByTestId('release-approve')).toBeVisible({ timeout: 60_000 });
  await (await oneClose(review, 'The release review')).click();
  await expect(review).toBeHidden({ timeout: 15_000 });
  const after = (await (await page.request.get(`${pagePath}api/v1/board`)).json()).summary.byState.released.orders;
  expect(after, 'closing the review reserves nothing').toBe(before);
});

/** The element's colour and line, at rest and under the pointer. */
async function restAndHover(page: Page, link: Locator, words: Locator = link) {
  await page.mouse.move(0, 0);
  const read = () =>
    words.evaluate((el) => {
      const css = getComputedStyle(el);
      return { colour: css.color, line: css.textDecorationLine };
    });
  const rest = await read();
  await link.hover();
  const hover = await read();
  return { rest, hover };
}

test('a link that stands alone has one look: the link colour, a line under the pointer and none at rest', async ({ page }) => {
  test.setTimeout(120_000);
  await boardReady(page);
  const how = page.getByRole('button', { name: 'How this was calculated' });
  const linkColour = await how.evaluate((el) => getComputedStyle(el).color);
  const links: [string, Locator, Locator][] = [
    ['How this was calculated', how, how],
    ['API', page.getByTestId('header-api'), page.getByTestId('header-api')],
    ['the product line', page.getByTestId('product-held-open'), page.locator('.ph-line-name').first()],
    ['the next day line', page.getByTestId('day-ahead-open'), page.locator('.da-line-name').first()],
  ];
  for (const [what, link, words] of links) {
    await link.scrollIntoViewIfNeeded();
    const { rest, hover } = await restAndHover(page, link, words);
    expect(rest.colour, `${what} is drawn in the link colour`).toBe(linkColour);
    expect(rest.line, `${what} has no line under it at rest`).toBe('none');
    expect(hover.line, `${what} is underlined under the pointer`).toBe('underline');
  }
});

test("the API page uses the board's own orange in the dark and the light scheme", async ({ browser, baseURL }) => {
  test.setTimeout(240_000);
  for (const scheme of ['dark', 'light'] as const) {
    const context = await browser.newContext({ baseURL, viewport: { width: 1280, height: 800 }, colorScheme: scheme });
    await context.addInitScript((s) => localStorage.setItem('mantine-color-scheme-value', s), scheme);
    const page = await context.newPage();
    await boardReady(page);
    const board = await page.evaluate(() => {
      const probe = document.createElement('span');
      probe.style.background = 'var(--mantine-primary-color-filled)';
      document.body.append(probe);
      const fill = getComputedStyle(probe).backgroundColor;
      probe.remove();
      return { fill, link: getComputedStyle(document.querySelector('.header-how')!).color };
    });
    await page.goto(`${pagePath}api/v1/docs/`);
    const send = page.getByTestId('send').first();
    await expect(send).toBeVisible({ timeout: 60_000 });
    const api = await page.evaluate(() => {
      const probe = document.createElement('a');
      probe.href = '#';
      probe.textContent = 'a link';
      document.body.append(probe);
      const link = getComputedStyle(probe).color;
      probe.remove();
      return { fill: getComputedStyle(document.querySelector('[data-testid="send"]')!).backgroundColor, link };
    });
    expect(api.fill, "the API page's Send is filled with the board's orange").toBe(board.fill);
    expect(api.link, "the API page's links are the board's link colour").toBe(board.link);
    await context.close();
  }
});
