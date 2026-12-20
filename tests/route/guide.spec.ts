import { expect, test, type Page } from '@playwright/test';
import { mkdirSync } from 'node:fs';
import { join } from 'node:path';
import { candyCanesEpisode } from './shortages';

// Guidance looks like guidance and data like data, on a real start at 1280 by 800 in dark and light. The right
// column's sentence on how to open "Why not?" is a guide note: a "Guide" label, a tint of the guide's blue, a thin
// solid edge and a 3 px leading rule in a stronger blue, while Release beside it keeps its grey edged card. "Start here" keeps no fill and takes the guide's blue, and the
// packs control's how-to line in the shortage view sits on the same tint, led by the information mark. A picture of
// each view is kept under the run's output.

const pagePath = process.env.CONTRAST_PAGE_PATH || '/contrast/';
const GUIDE = 'Guide';
const TIP =
  "Press Why not? on an order that is not ready, or a store's name, to see why it can or cannot be packed today.";

const transparent = 'rgba(0, 0, 0, 0)';

async function boardLook(page: Page) {
  return page.evaluate(() => {
    const css = (q: string) => {
      const el = document.querySelector(q);
      return el ? getComputedStyle(el) : null;
    };
    const note = css('.app-evidence > .app-guide')!;
    const label = css('.app-evidence > .app-guide .app-guide-label')!;
    const release = css('[data-kit-tour="release"]') ?? css('.app-release');
    const start = css('[data-testid="start-here"]')!;
    return {
      noteBg: note.backgroundColor,
      noteEdge: note.borderTopWidth,
      noteEdgeStyle: note.borderTopStyle,
      noteEdgeInk: note.borderTopColor,
      noteLead: note.borderLeftWidth,
      noteLeadStyle: note.borderLeftStyle,
      noteLeadInk: note.borderLeftColor,
      labelInk: label.color,
      releaseEdge: release?.borderTopWidth ?? null,
      releaseBg: release?.backgroundColor ?? null,
      startBg: start.backgroundColor,
      startInk: start.color,
    };
  });
}

test('guidance is drawn apart from the data on the board and in the shortage view', async ({ browser, request }, testInfo) => {
  test.skip(testInfo.project.name === 'phone', 'Checked at desktop width.');
  test.setTimeout(240_000);
  const out = join(testInfo.project.outputDir, 'guide');
  mkdirSync(out, { recursive: true });
  const episodeId = await candyCanesEpisode(request);
  const baseURL = testInfo.project.use.baseURL;
  for (const colorScheme of ['dark', 'light'] as const) {
    const context = await browser.newContext({ baseURL, viewport: { width: 1280, height: 800 }, colorScheme });
    try {
      const page = await context.newPage();
      await page.goto(pagePath);
      // The note keeps its place while the first visit selects the order the tour follows, so it is found by its class.
      const note = page.locator('.app-evidence > .app-guide');
      await expect(note).toBeVisible({ timeout: 90_000 });
      await expect(page.getByTestId('start-here')).toBeVisible({ timeout: 90_000 });
      await expect(note.locator('.app-guide-label')).toHaveText(GUIDE);
      await expect(note.locator(':scope > .mantine-Text-root')).toHaveText(TIP);
      const look = await boardLook(page);
      testInfo.annotations.push({ type: `board, ${colorScheme}`, description: JSON.stringify(look) });
      expect(look.noteBg, `the guide note is tinted (${colorScheme})`).not.toBe(transparent);
      expect([look.noteEdgeStyle, look.noteEdge], `the guide note has a thin solid edge (${colorScheme})`).toEqual([
        'solid',
        '1px',
      ]);
      expect([look.noteLeadStyle, look.noteLead], `the guide note is led by a 3 px rule (${colorScheme})`).toEqual([
        'solid',
        '3px',
      ]);
      expect(look.noteLeadInk, `the leading rule is stronger than the edge (${colorScheme})`).not.toBe(look.noteEdgeInk);
      expect(look.releaseBg, `Release is found on the board (${colorScheme})`).not.toBeNull();
      expect(look.releaseBg, `Release keeps a surface other than the guide's (${colorScheme})`).not.toBe(look.noteBg);
      expect(look.startBg, `Start here has no fill (${colorScheme})`).toBe(transparent);
      expect(look.startInk, `Start here takes the guide's colour (${colorScheme})`).toBe(look.labelInk);
      await page.screenshot({ path: join(out, `board-${colorScheme}.png`) });

      await page.goto(`${pagePath}#/shortages/${episodeId}`);
      const how = page.getByTestId('packs').getByTestId('packs-how');
      await expect(how).toBeVisible({ timeout: 150_000 });
      await expect(how).toContainText('Drag, press + or -, type, or press a mark.');
      const line = await how.evaluate((el) => ({
        bg: getComputedStyle(el).backgroundColor,
        mark: getComputedStyle(el, '::before').backgroundColor,
        maskSet: getComputedStyle(el, '::before').getPropertyValue('mask-image') !== 'none',
      }));
      testInfo.annotations.push({ type: `packs how-to line, ${colorScheme}`, description: JSON.stringify(line) });
      expect(line.bg, `the how-to line is on the guide's tint (${colorScheme})`).toBe(look.noteBg);
      expect(line.mark, `its mark is in the guide's colour (${colorScheme})`).toBe(look.labelInk);
      expect(line.maskSet, `its mark is the information mark (${colorScheme})`).toBe(true);
      await how.scrollIntoViewIfNeeded();
      await page.screenshot({ path: join(out, `packs-${colorScheme}.png`) });
    } finally {
      await context.close();
    }
  }
});
