// Panels and windows stand out from the page behind them, in both schemes: the page's tone and a panel's differ by
// 1.15:1 or more in luminance, and a panel's edge reaches 2:1 or more against the page.
import { readFileSync } from 'node:fs';
import { DEFAULT_THEME } from '@mantine/core';
import { describe, expect, it } from 'vitest';
import { BRAND } from '@/brand/brand';

const colour = readFileSync(`${process.cwd()}/src/kit/theme/styles/colour.css`, 'utf8');

const rgb = (hex: string) => [1, 3, 5].map((i) => parseInt(hex.slice(i, i + 2), 16) / 255);
const linear = (c: number) => (c <= 0.04045 ? c / 12.92 : ((c + 0.055) / 1.055) ** 2.4);
const luminance = (hex: string) => {
  const [r, g, b] = rgb(hex).map(linear);
  return 0.2126 * r + 0.7152 * g + 0.0722 * b;
};
const ratio = (a: string, b: string) => {
  const [hi, lo] = [luminance(a), luminance(b)].sort((x, y) => y - x);
  return (hi + 0.05) / (lo + 0.05);
};

/** The declarations of the block that starts with `selector {`. */
function block(selector: string): string {
  const at = colour.indexOf(`${selector} {`);
  expect(at, `${selector} has a rule`).toBeGreaterThanOrEqual(0);
  return colour.slice(at, colour.indexOf('}', at));
}

const LIGHT = ":root[data-mantine-color-scheme='light']:not([data-kit-contrast='high'])";
const DARK = ":root[data-mantine-color-scheme='dark']";

describe('the page and the panels on it', () => {
  it("gives the page itself the page tone, and a modal window or a drawer the panels' edge", () => {
    expect(block(':root body')).toContain('background-color: var(--kit-page)');
    expect(
      block(":root:not([data-kit-contrast='high']) :is(.mantine-Modal-content, .mantine-Drawer-content)"),
    ).toContain('border: 1px solid var(--kit-panel-edge)');
    expect(colour).toContain(
      ":root[data-mantine-color-scheme='dark'] {\n  --kit-panel-edge: var(--mantine-color-default-border);",
    );
  });

  it('sets white panels on the light page, apart in tone and with an edge seen against it', () => {
    expect(block(LIGHT)).toContain('--mantine-color-body: #ffffff');
    expect(block(`${LIGHT} .mantine-Paper-root`)).toContain('--paper-border-color: var(--kit-panel-edge)');
    expect(colour).toContain(
      ":root[data-mantine-color-scheme='light'] {\n  --kit-panel-edge: var(--mantine-color-dark-2);",
    );
    const page = BRAND.pageLight;
    expect(ratio('#ffffff', page)).toBeGreaterThanOrEqual(1.15);
    expect(ratio(BRAND.surfaceDark[2], page)).toBeGreaterThanOrEqual(2);
    // Dimmed text (gray-7) still reads at 4.5:1 or more on both.
    for (const surface of ['#ffffff', page])
      expect(ratio(DEFAULT_THEME.colors.gray[7], surface)).toBeGreaterThanOrEqual(4.5);
  });

  it('sets dark-7 panels on a dark-9 page, apart in tone, with the default edge (dark-4) seen against it', () => {
    const dark = colour.slice(colour.lastIndexOf(`${DARK} {\n  --kit-page`));
    expect(dark.slice(0, dark.indexOf('}'))).toContain('--kit-page: var(--mantine-color-dark-9)');
    const [panel, page, edge] = [BRAND.surfaceDark[7], BRAND.surfaceDark[9], BRAND.surfaceDark[4]];
    expect(ratio(panel, page)).toBeGreaterThanOrEqual(1.15);
    expect(ratio(edge, page)).toBeGreaterThanOrEqual(2);
    // The dark-8 page it replaces was too close to the panels.
    expect(ratio(panel, BRAND.surfaceDark[8])).toBeLessThan(1.15);
  });
});
