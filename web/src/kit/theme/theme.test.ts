import { DEFAULT_THEME } from '@mantine/core';
import { describe, expect, it } from 'vitest';
import { BRAND } from '@/brand/brand';
import {
  CATEGORY_PALETTE,
  categoryVariables,
  FOCUS_RING,
  focusRingTokens,
  isCategoryKey,
  themeFor,
  theme,
  type Swatch,
} from './theme';

/**
 * The theme's promises (theme.ts). For the brand: the primary's dark shades carry white text and read on the light
 * surfaces, and its light shades read on the dark ones. For the category palette: text and icon at 4.5:1 (WCAG 1.4.3)
 * on the pill's own fill, or, for an outline, on every surface it can sit on; under high contrast every tinted pill
 * solid; and the swatches told apart under protanopia and deuteranopia, by the simulation of Machado, Oliveira and
 * Fernandes (2009) at full severity, the distance measured in OKLab over the text and the fill.
 *
 * When the brand changes (brand.json), these must still pass, and the identity hues' separation from the new
 * primary must be rechecked by hand.
 */

/** The surfaces a badge can sit on: the card, the page, a hovered row, and the darkest Pastel hovers; black and white. */
const SURFACES = {
  light: [
    '#ffffff',
    '#f9fafb',
    '#ebeef2',
    '#f1f3f5',
    '#e9ecef',
    '#faf8fe',
    '#f0ecf9',
    '#ddf2e6',
    '#f7edc9',
    '#e1effa',
  ],
  // The brand's dark surfaces (dark-5 to dark-9, the page) and black
  dark: [...BRAND.surfaceDark.slice(5, 10), '#000000'],
};

const rgb = (hex: string) => [1, 3, 5].map((i) => parseInt(hex.slice(i, i + 2), 16) / 255);
const linear = (c: number) => (c <= 0.04045 ? c / 12.92 : ((c + 0.055) / 1.055) ** 2.4);
const luminance = (hex: string) => {
  const [r, g, b] = rgb(hex).map(linear);
  return 0.2126 * r + 0.7152 * g + 0.0722 * b;
};
const contrast = (a: string, b: string) => {
  const [hi, lo] = [luminance(a), luminance(b)].sort((x, y) => y - x);
  return (hi + 0.05) / (lo + 0.05);
};

type Matrix = number[][];
const PROTAN: Matrix = [
  [0.152286, 1.052583, -0.204868],
  [0.114503, 0.786281, 0.099216],
  [-0.003882, -0.048116, 1.051998],
];
const DEUTAN: Matrix = [
  [0.367322, 0.860646, -0.227968],
  [0.280085, 0.672501, 0.047413],
  [-0.01182, 0.04294, 0.968881],
];
const apply = (m: Matrix, v: number[]) => m.map((row) => row.reduce((sum, x, i) => sum + x * v[i], 0));
const clamp = (v: number[]) => v.map((x) => Math.min(1, Math.max(0, x)));
const OKLAB_M1: Matrix = [
  [0.4122214708, 0.5363325363, 0.0514459929],
  [0.2119034982, 0.6806995451, 0.1073969566],
  [0.0883024619, 0.2817188376, 0.6299787005],
];
const OKLAB_M2: Matrix = [
  [0.2104542553, 0.793617785, -0.0040720468],
  [1.9779984951, -2.428592205, 0.4505937099],
  [0.0259040371, 0.7827717662, -0.808675766],
];
const oklab = (lin: number[]) => apply(OKLAB_M2, apply(OKLAB_M1, clamp(lin)).map(Math.cbrt));
const seen = (hex: string, vision: Matrix | null) => {
  const lin = rgb(hex).map(linear);
  return oklab(vision ? apply(vision, lin) : lin);
};
/** The distance between two badges as a kind of vision sees them: text and fill together, x 100. */
function apart(a: Swatch, b: Swatch, card: string, vision: Matrix | null): number {
  const fill = (s: Swatch) => (s.bg === 'transparent' ? card : s.bg);
  const d = (x: string, y: string) =>
    seen(x, vision).reduce((sum, v, i) => sum + (v - seen(y, vision)[i]) ** 2, 0);
  return Math.sqrt(d(a.fg, b.fg) + d(fill(a), fill(b))) * 100;
}

const names = Object.keys(CATEGORY_PALETTE);
const pairs = names.flatMap((a, i) => names.slice(i + 1).map((b) => [a, b] as const));

describe('the brand colours', () => {
  const p = BRAND.primary;
  const d = BRAND.surfaceDark;
  it('has ten shades of each scale', () => {
    expect(p).toHaveLength(10);
    expect(d).toHaveLength(10);
  });

  it('carries white text on shades 7 to 9 and reads on the light card and page from shade 7', () => {
    for (const i of [7, 8, 9]) {
      expect(contrast('#ffffff', p[i]), `white on primary ${i}`).toBeGreaterThanOrEqual(4.5);
      for (const surface of ['#ffffff', '#f9fafb', BRAND.pageLight])
        expect(contrast(p[i], surface), `primary ${i} on ${surface}`).toBeGreaterThanOrEqual(4.5);
    }
  });

  it('reads on the dark surfaces from shade 3 (text) and keeps dimmed text legible', () => {
    for (const surface of [d[5], d[6], d[7], d[8]])
      expect(contrast(p[3], surface), `primary 3 on ${surface}`).toBeGreaterThanOrEqual(4.5);
    expect(contrast(d[1], d[7]), 'dimmed text on the dark body').toBeGreaterThanOrEqual(4.5);
    expect(contrast(d[2], d[7]), 'icons on the dark body').toBeGreaterThanOrEqual(3);
  });

  it('feeds the theme the brand scale as its primary', () => {
    expect(theme.primaryColor).toBe('brand');
    expect(theme.colors?.brand?.[7]).toBe(p[7]);
  });
});

describe('the contrast modes', () => {
  it('turns light badges solid and light alerts outlined under high contrast, and leaves normal alone', () => {
    expect(themeFor('normal')).toBe(theme);
    const high = themeFor('high');
    expect(high.components?.Badge?.defaultProps).toMatchObject({ variant: 'filled' });
    expect(high.components?.Alert?.defaultProps).toMatchObject({ variant: 'outline' });
    expect(high.components?.Table).toEqual(theme.components?.Table);
  });
});

describe('hints', () => {
  it('appear and go without a fade, in both contrast modes, keeping the rest before they open', () => {
    for (const t of [theme, themeFor('high')]) {
      expect(t.components?.Tooltip?.defaultProps).toMatchObject({ openDelay: 300 });
      expect((t.components?.Tooltip?.defaultProps as { transitionProps?: unknown }).transitionProps).toEqual({
        duration: 0,
      });
    }
  });
});

describe('the category palette', () => {
  it('knows its keys and no other', () => {
    expect(names.every(isCategoryKey)).toBe(true);
    expect(isCategoryKey('something_else')).toBe(false);
  });

  for (const scheme of ['light', 'dark'] as const)
    it(`reads at 4.5:1 or more in ${scheme}, on its fill or on every surface an outline can sit on`, () => {
      for (const [name, p] of Object.entries(CATEGORY_PALETTE)) {
        const s = p[scheme];
        const against = s.bg === 'transparent' ? SURFACES[scheme] : [s.bg];
        for (const surface of against)
          expect(contrast(s.fg, surface), `${name} on ${surface}`).toBeGreaterThanOrEqual(4.5);
      }
    });

  it('turns a tinted pill solid under high contrast, white on the light text colour, and keeps the other looks', () => {
    const vars = categoryVariables('high')(DEFAULT_THEME);
    for (const [name, p] of Object.entries(CATEGORY_PALETTE)) {
      const stem = `--kit-category-${name}`;
      for (const scheme of ['light', 'dark'] as const) {
        const set = vars[scheme] as Record<string, string>;
        const got = { fg: set[`${stem}-fg`], bg: set[`${stem}-bg`], bd: set[`${stem}-bd`] };
        if (p.look === 'tint') {
          expect(got).toEqual({ fg: '#ffffff', bg: p.light.fg, bd: p.light.fg });
          expect(contrast('#ffffff', p.light.fg), name).toBeGreaterThanOrEqual(4.5);
        } else expect(got).toEqual(p[scheme]);
      }
    }
    const normal = categoryVariables('normal')(DEFAULT_THEME);
    expect((normal.light as Record<string, string>)['--kit-category-blue-bg']).toBe(
      CATEGORY_PALETTE.blue.light.bg,
    );
    expect((normal.dark as Record<string, string>)['--kit-category-vermilion-bg']).toBe('transparent');
    expect(normal.variables).toEqual({});
  });

  for (const scheme of ['light', 'dark'] as const)
    it(`keeps the swatches apart for protanopia and deuteranopia in ${scheme}`, () => {
      const card = scheme === 'light' ? '#f9fafb' : BRAND.surfaceDark[7];
      for (const [a, b] of pairs) {
        const pa = CATEGORY_PALETTE[a as keyof typeof CATEGORY_PALETTE];
        const pb = CATEGORY_PALETTE[b as keyof typeof CATEGORY_PALETTE];
        const worst = Math.min(
          apart(pa[scheme], pb[scheme], card, PROTAN),
          apart(pa[scheme], pb[scheme], card, DEUTAN),
        );
        // Two swatches of the same look differ by colour alone, so they stand further apart; a tinted pill beside an
        // outline differs in shape as well
        expect(worst, `${a} and ${b}`).toBeGreaterThanOrEqual(pa.look === pb.look ? 9 : 6);
      }
    });
});

describe('the focus ring', () => {
  const hex = (v: number[]) =>
    `#${v
      .map((x) =>
        Math.round(x * 255)
          .toString(16)
          .padStart(2, '0'),
      )
      .join('')}`;
  /** A colour laid over a surface at a share of its strength: Mantine's light tints, as the window's title bar has. */
  const over = (colour: string, surface: string, share: number) =>
    hex(rgb(colour).map((c, i) => c * share + rgb(surface)[i] * (1 - share)));
  const p = BRAND.primary;
  const d = BRAND.surfaceDark;

  it('keeps 3:1 or more against every light surface it lies on, the brand-tinted title bar included', () => {
    const ring = p[FOCUS_RING.light];
    const surfaces = ['#ffffff', '#f9fafb', BRAND.pageLight, '#f1f3f5', '#e9ecef'];
    for (const shade of [5, 6, 7])
      surfaces.push(over(p[shade], '#ffffff', 0.1), over(p[shade], '#ffffff', 0.15));
    for (const surface of surfaces)
      expect(contrast(ring, surface), `the ring on ${surface}`).toBeGreaterThanOrEqual(3);
  });

  it('keeps 3:1 or more against every dark surface it lies on, the brand-tinted title bar included', () => {
    const ring = p[FOCUS_RING.dark];
    const surfaces = [d[5], d[6], d[7], d[8], d[9]];
    for (const shade of [5, 6, 7]) surfaces.push(over(p[shade], d[7], 0.15), over(p[shade], d[7], 0.2));
    for (const surface of surfaces)
      expect(contrast(ring, surface), `the ring on ${surface}`).toBeGreaterThanOrEqual(3);
  });

  it('was under 3:1 in the colours the page used before, which it replaces', () => {
    // The filled brand shade on the dark body, and the bright brand-6 on white: the rings a keyboard walk measured.
    expect(contrast(p[7], d[7])).toBeLessThan(3);
    expect(contrast(p[6], '#ffffff')).toBeLessThan(3);
  });

  it('is given to the page as variables in both schemes, and as the text colour, wider, under high contrast', () => {
    const normal = categoryVariables('normal')(DEFAULT_THEME);
    const light = normal.light as Record<string, string>;
    const dark = normal.dark as Record<string, string>;
    expect(light['--kit-focus-ring']).toBe(`var(--mantine-color-brand-${FOCUS_RING.light})`);
    expect(dark['--kit-focus-ring']).toBe(`var(--mantine-color-brand-${FOCUS_RING.dark})`);
    expect(light['--kit-focus-ring-width']).toBe(FOCUS_RING.width);
    expect(dark['--kit-focus-ring-width']).toBe(FOCUS_RING.width);
    const high = categoryVariables('high')(DEFAULT_THEME);
    for (const scheme of ['light', 'dark'] as const) {
      const set = high[scheme] as Record<string, string>;
      expect(set['--kit-focus-ring']).toBe('var(--mantine-color-text)');
      expect(set['--kit-focus-ring-width']).toBe(FOCUS_RING.highWidth);
      expect(focusRingTokens('high', scheme)).toEqual({
        '--kit-focus-ring': 'var(--mantine-color-text)',
        '--kit-focus-ring-width': FOCUS_RING.highWidth,
      });
    }
  });
});
