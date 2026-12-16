import { readFileSync } from 'node:fs';
import { DEFAULT_THEME } from '@mantine/core';
import { describe, expect, it } from 'vitest';
import brand from '@/brand/brand.json';
import { VEIL, veiledContrast } from './veil';

const css = readFileSync(`${process.cwd()}/src/kit/tour/tour.css`, 'utf8');

/** The alpha tour.css gives --kit-tour-veil under a selector. */
function cssAlpha(selector: string): number {
  const at = css.indexOf(`${selector} {\n  --kit-tour-veil`);
  expect(at, `${selector} sets --kit-tour-veil`).toBeGreaterThanOrEqual(0);
  return Number(/rgb\(0 0 0 \/ ([0-9.]+)\)/.exec(css.slice(at))![1]);
}

describe('the reveal overlay veil', () => {
  it('is drawn with the figures veil.ts holds', () => {
    expect(cssAlpha(':root')).toBe(VEIL.light);
    expect(cssAlpha(":root[data-mantine-color-scheme='dark']")).toBe(VEIL.dark);
  });

  it('keeps body and muted text at 4.5:1 or more under it, on cards and on the page tone', () => {
    // The system layer's light text (black, muted gray-7) on its card (#f9fafb) and the brand's page tone
    const gray7 = DEFAULT_THEME.colors.gray[7];
    for (const bg of ['#f9fafb', brand.pageLight])
      for (const fg of ['#000000', gray7])
        expect(veiledContrast(fg, bg, VEIL.light)).toBeGreaterThanOrEqual(4.5);
    // Dark: text dark-0 and muted dark-1 on the body (dark-7) and the page (dark-8), from the brand's dark scale
    const [d0, d1, , , , , , d7, d8] = brand.surfaceDark;
    for (const bg of [d7, d8])
      for (const fg of [d0, d1]) expect(veiledContrast(fg, bg, VEIL.dark)).toBeGreaterThanOrEqual(4.5);
  });

  it('is far stronger than fading the content, which fell below 4.5:1', () => {
    // Opacity 0.35 on muted text over the card: the colour mixes 35% toward the background
    const mix = (fg: string, bg: string, a: number) =>
      '#' +
      [1, 3, 5]
        .map((i) =>
          Math.round(parseInt(fg.slice(i, i + 2), 16) * a + parseInt(bg.slice(i, i + 2), 16) * (1 - a)),
        )
        .map((v) => v.toString(16).padStart(2, '0'))
        .join('');
    const faded = mix(DEFAULT_THEME.colors.gray[7], '#f9fafb', 0.35);
    expect(veiledContrast(faded, '#f9fafb', 0)).toBeLessThan(4.5);
  });

  it('is not drawn in high contrast or forced colours, and the tour stops moving under reduced motion', () => {
    expect(css).toMatch(/:root\[data-kit-contrast='high'\] \.kit-tour-overlay \{\s*display: none;/);
    expect(css).toMatch(/@media \(forced-colors: active\)[\s\S]*\.kit-tour-overlay \{\s*display: none;/);
    expect(css).toMatch(/@media \(prefers-reduced-motion: reduce\)[\s\S]*animation: none;/);
  });
});
