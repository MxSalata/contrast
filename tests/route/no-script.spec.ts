import { test, expect, type Browser, type TestInfo } from '@playwright/test';

// With JavaScript turned off the page cannot draw the board: instead of the loading screen waiting for ever, it says
// that Contrast needs JavaScript and how to turn it on, in the loading screen's own type, at 4.5:1 or more against its
// background in the light scheme and the dark one. The page is the built one the stack serves.

const pagePath = process.env.CONTRAST_PAGE_PATH || '/contrast/';
const NEEDS_SCRIPT = 'Contrast needs JavaScript. Turn it on for this site, then reload the page.';

/** The contrast ratio of two colours given as rgb() or rgba() strings (WCAG 2's relative luminance). */
function ratio(a: string, b: string): number {
  const lum = (c: string) => {
    const [r, g, bl] = (c.match(/[\d.]+/g) ?? []).slice(0, 3).map((v) => {
      const s = Number(v) / 255;
      return s <= 0.03928 ? s / 12.92 : ((s + 0.055) / 1.055) ** 2.4;
    });
    return 0.2126 * r + 0.7152 * g + 0.0722 * bl;
  };
  const [hi, lo] = [lum(a), lum(b)].sort((x, y) => y - x);
  return (hi + 0.05) / (lo + 0.05);
}

/** Opens the page with JavaScript off in the colour scheme given and reads the sentence, its place, type and contrast. */
async function readsTheSentence(colorScheme: 'light' | 'dark', browser: Browser, baseURL: string | undefined, testInfo: TestInfo) {
  test.skip(testInfo.project.name === 'phone', 'The sentence is the same at every size: the desktop run reads it.');
  const context = await browser.newContext({
    baseURL,
    javaScriptEnabled: false,
    colorScheme,
    viewport: { width: 1280, height: 800 },
  });
  try {
    const page = await context.newPage();
    await page.goto(pagePath);
    const line = page.getByText(NEEDS_SCRIPT, { exact: true });
    await expect(line).toBeVisible();
    await expect(page.getByText('Loading the plan')).toBeHidden();
    // The line stands in the screen's middle, in the loading screen's type and colours.
    const look = await line.evaluate((el) => {
      const screen = el.closest('.boot')!;
      const s = getComputedStyle(screen);
      const r = el.getBoundingClientRect();
      return { color: s.color, background: s.backgroundColor, size: s.fontSize, mid: r.top + r.height / 2 };
    });
    expect(look.size).toBe('14px');
    expect(Math.abs(look.mid - 400), 'the line in the middle of the screen').toBeLessThanOrEqual(40);
    expect(ratio(look.color, look.background), `contrast of the line (${look.color} on ${look.background})`).toBeGreaterThanOrEqual(4.5);
    // The dark scheme's screen is dark, and the light one's light.
    const bg = ratio(look.background, 'rgb(0, 0, 0)');
    if (colorScheme === 'dark') expect(bg).toBeLessThan(3);
    else expect(bg).toBeGreaterThan(10);
    await page.screenshot({ path: testInfo.outputPath(`no-script-${colorScheme}.png`) });
  } finally {
    await context.close();
  }
}

test('with JavaScript off the page says it needs JavaScript (light)', async ({ browser, baseURL }, testInfo) => {
  await readsTheSentence('light', browser, baseURL, testInfo);
});

test('with JavaScript off the page says it needs JavaScript (dark)', async ({ browser, baseURL }, testInfo) => {
  await readsTheSentence('dark', browser, baseURL, testInfo);
});
