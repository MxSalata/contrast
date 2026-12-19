import { test, expect, type Locator, type Page } from '@playwright/test';
import { mkdirSync, writeFileSync } from 'node:fs';
import { join } from 'node:path';
import { candyCanesEpisode } from './shortages';

// Every hint on the page appears and goes without a fade: it is opaque from the first frame it is drawn in until it is
// gone, so it is never caught half see-through over the cards. Two hints are read, the page's own one ("Ranked by
// rules" in the shortage view) and a tooltip of the header's own (the shelf-life chip), at 1280 by 800, in light and dark,
// in Chromium here and in Firefox and WebKit by their projects. A watcher in the page, put in before the pointer moves,
// reads each tooltip as it is inserted and on the next six frames, and again on every frame after the pointer leaves:
// the tooltip and every element above it to the body are at opacity 1, its background has no transparency, and nothing
// on it is animating.

const pagePath = process.env.CONTRAST_PAGE_PATH || '/contrast/';

interface Sample {
  phase: 'inserted' | 'frame' | 'leaving';
  opacities: string[];
  background: string;
  animations: number;
}

/** The watcher: every tooltip inserted into the page is read at once and on the next six frames. */
async function watchTooltips(page: Page) {
  await page.evaluate(() => {
    const w = window as unknown as { hintSamples: Sample[]; hintLeaving: () => void };
    w.hintSamples = [];
    const sample = (el: HTMLElement, phase: Sample['phase']) => {
      const opacities: string[] = [];
      for (let x: HTMLElement | null = el; x && x !== document.documentElement; x = x.parentElement)
        opacities.push(getComputedStyle(x).opacity);
      w.hintSamples.push({
        phase,
        opacities,
        background: getComputedStyle(el).backgroundColor,
        animations: el.getAnimations({ subtree: true }).length,
      });
    };
    const follow = (el: HTMLElement) => {
      sample(el, 'inserted');
      let n = 0;
      const tick = () => {
        if (!el.isConnected) return;
        sample(el, 'frame');
        if (++n < 6) requestAnimationFrame(tick);
      };
      requestAnimationFrame(tick);
    };
    new MutationObserver((records) => {
      for (const r of records)
        for (const node of r.addedNodes) {
          if (!(node instanceof HTMLElement)) continue;
          const tip = node.matches('[role="tooltip"]') ? node : node.querySelector<HTMLElement>('[role="tooltip"]');
          if (tip) follow(tip);
        }
    }).observe(document.body, { childList: true, subtree: true });
    // After the pointer leaves: every frame while the tooltip is still drawn.
    w.hintLeaving = () => {
      const tip = document.querySelector<HTMLElement>('[role="tooltip"]');
      if (!tip) return;
      const tick = () => {
        if (!tip.isConnected) return;
        sample(tip, 'leaving');
        requestAnimationFrame(tick);
      };
      tick();
    };
  });
}

/** An alpha below 1 in a computed colour: "rgba(0, 0, 0, 0.5)", "rgb(0 0 0 / 50%)". */
function alphaOf(colour: string): number {
  const values = colour.replace(/^[a-z]+\(|\)$/g, '').split(/[\s,/]+/).filter(Boolean);
  if (values.length < 4) return 1;
  const a = values[3];
  return a.endsWith('%') ? Number(a.slice(0, -1)) / 100 : Number(a);
}

/** Hovers the element, waits for its hint, leaves it, and returns what the watcher read. */
async function readHint(page: Page, target: Locator, out: string, name: string): Promise<Sample[]> {
  await page.mouse.move(5, 790);
  await page.evaluate(() => ((window as unknown as { hintSamples: Sample[] }).hintSamples = []));
  await target.hover();
  const tip = page.getByRole('tooltip');
  await expect(tip).toBeVisible();
  // The frames after the insertion are read by the page itself; this waits only until all six are in.
  await expect
    .poll(() => page.evaluate(() => (window as unknown as { hintSamples: Sample[] }).hintSamples.length))
    .toBeGreaterThanOrEqual(7);
  await page.screenshot({ path: join(out, `hint-${name}.png`) });
  await page.evaluate(() => (window as unknown as { hintLeaving: () => void }).hintLeaving());
  await page.mouse.move(5, 790);
  await expect(tip).toBeHidden();
  const samples = await page.evaluate(() => (window as unknown as { hintSamples: Sample[] }).hintSamples);
  writeFileSync(join(out, `hint-${name}.json`), `${JSON.stringify(samples, null, 1)}\n`);
  return samples;
}

function expectOpaque(samples: Sample[], what: string) {
  expect(samples.filter((s) => s.phase === 'inserted').length, `${what}: the tooltip was seen as it was inserted`).toBeGreaterThan(0);
  expect(samples.filter((s) => s.phase === 'frame').length, `${what}: the frames after it`).toBeGreaterThanOrEqual(6);
  for (const s of samples) {
    expect(s.opacities.filter((o) => o !== '1'), `${what}, ${s.phase}: opacity of the tooltip and above it`).toEqual([]);
    expect(alphaOf(s.background), `${what}, ${s.phase}: the background ${s.background}`).toBe(1);
    expect(s.animations, `${what}, ${s.phase}: animations running`).toBe(0);
  }
}

for (const scheme of ['light', 'dark'] as const) {
  test(`hints opaque from their first frame, ${scheme}`, async ({ page }, testInfo) => {
    test.skip(testInfo.project.name === 'phone', 'A hint opens on hover; the desktop projects read it.');
    // The page's start and the product's analysis of the shortage (at most 120 seconds) fit inside four minutes.
    test.setTimeout(240_000);
    const out = join(testInfo.project.outputDir, scheme);
    mkdirSync(out, { recursive: true });
    await page.setViewportSize({ width: 1280, height: 800 });
    await page.emulateMedia({ colorScheme: scheme });
    await page.goto(pagePath);
    await expect(page.locator('html')).toHaveAttribute('data-mantine-color-scheme', scheme, { timeout: 30_000 });
    await watchTooltips(page);

    // A tooltip of the header's own: the shelf-life chip's sentence.
    const chip = page.getByTestId('header-last-day-open');
    await expect(chip).toBeVisible({ timeout: 60_000 });
    expectOpaque(await readHint(page, chip, out, 'header'), `the header's chip, ${scheme}`);

    // The page's own hint: "Ranked by rules" beside the options, once the product has analysed the shortage.
    const episodeId = await candyCanesEpisode(page.request);
    const shortages = page.getByRole('region', { name: 'Shortages' });
    await shortages.getByTestId(`shortage-${episodeId}`).getByRole('link', { name: 'See the shortage' }).click();
    const source = page.getByTestId('proposal-source');
    await expect(source).toHaveText('Ranked by rules', { timeout: 130_000 });
    await source.scrollIntoViewIfNeeded();
    expectOpaque(await readHint(page, source, out, 'ranked'), `"Ranked by rules", ${scheme}`);
  });
}
