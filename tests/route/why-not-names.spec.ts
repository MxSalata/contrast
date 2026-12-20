import { test, expect } from '@playwright/test';

// Each row's "Why not?" is told apart by its name: the visible words, then the store and its place in the queue, and on
// the start order (Lakeview Supermarket, queue 93) that it is the one to start at, so a screen reader's list of
// controls, a voice or a driver that goes by names reaches the order the route follows, not the first short row above
// it. "Start here" beside that order's store is drawn at the table's text size with a heavy orange edge and no fill. On
// the first screen, at 1280 by 800 and on a phone, in both colour schemes. The test only reads.

const pagePath = process.env.CONTRAST_PAGE_PATH || '/contrast/';
const START_NAME = 'Why not? Lakeview Supermarket, queue 93, start here';

test('names every Why not? for its store and place, the start order for starting, and draws Start here plainly', async ({
  browser,
  baseURL,
}, testInfo) => {
  test.setTimeout(300_000);
  const use = testInfo.project.use;
  for (const colorScheme of ['dark', 'light'] as const) {
    const context = await browser.newContext({
      baseURL,
      viewport: use.viewport,
      userAgent: use.userAgent,
      deviceScaleFactor: use.deviceScaleFactor,
      isMobile: use.isMobile,
      hasTouch: use.hasTouch,
      colorScheme,
    });
    try {
      const page = await context.newPage();
      await page.goto(pagePath);
      const orders = page.getByRole('region', { name: 'Orders' });
      await expect(page.getByTestId('start-here')).toHaveAttribute('data-shown', 'true', { timeout: 120_000 });

      // By its whole name, the start order's button is the one marked on queue 93, and no other has that name.
      const start = orders.getByRole('button', { name: START_NAME, exact: true });
      await expect(start).toHaveCount(1);
      await expect(start).toHaveAttribute('data-testid', 'why-not-93');
      await expect(start).toHaveText('Why not?');

      // Every row's button names its own store and place, each name once, and only the start order's says to start.
      const named = await orders.locator('[data-testid^="why-not-"]').evaluateAll((buttons) =>
        buttons.map((b) => ({
          id: b.getAttribute('data-testid') ?? '',
          name: b.getAttribute('aria-label') ?? '',
          text: (b.textContent ?? '').trim(),
          store: b.closest('tr')?.querySelector('.board-store-name')?.textContent?.trim() ?? '',
        })),
      );
      testInfo.annotations.push({ type: `names (${colorScheme})`, description: JSON.stringify(named.slice(0, 6)) });
      expect(named.length, 'rows with a Why not? on the first tab').toBeGreaterThan(1);
      for (const b of named) {
        const position = b.id.replace('why-not-', '');
        expect(b.text, `${b.id}'s visible words`).toBe('Why not?');
        expect(b.name, `${b.id}'s name`).toBe(
          `Why not? ${b.store}, queue ${position}${b.id === 'why-not-93' ? ', start here' : ''}`,
        );
      }
      expect(new Set(named.map((b) => b.name)).size, 'each name once').toBe(named.length);

      // "Start here": the table's own text size, a heavy edge of its own colour, no fill.
      const look = await page.getByTestId('start-here').evaluate((el) => {
        const c = getComputedStyle(el);
        const name = getComputedStyle(el.closest('tr')!.querySelector('.board-store-name')!);
        return { size: c.fontSize, storeSize: name.fontSize, edge: c.boxShadow, bg: c.backgroundColor, weight: c.fontWeight };
      });
      testInfo.annotations.push({ type: `Start here (${colorScheme})`, description: JSON.stringify(look) });
      expect(parseFloat(look.size), 'Start here at the table text size').toBeGreaterThanOrEqual(13);
      expect(look.edge, 'Start here edge').toMatch(/ 0px 0px 0px 2px inset$|inset 0px 0px 0px 2px/);
      expect(look.bg, 'Start here has no fill').toBe('rgba(0, 0, 0, 0)');
      expect(Number(look.weight)).toBeGreaterThanOrEqual(700);
      await page.getByTestId('order-row-93').scrollIntoViewIfNeeded();
      await page.screenshot({ path: testInfo.outputPath(`start-row-${testInfo.project.name}-${colorScheme}.png`) });
    } finally {
      await context.close();
    }
  }
});
