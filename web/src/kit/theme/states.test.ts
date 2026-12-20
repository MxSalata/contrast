import { DEFAULT_THEME } from '@mantine/core';
import { describe, expect, it } from 'vitest';
import { brandPrimary, brandSurfaceDark } from '@/brand/brand';
import { STATE_PALETTE, STATE_SURFACES, STATE_TINT, stateTokens, type StateKey } from './states';
import { categoryVariables, type Swatch } from './theme';

/**
 * The state palette's promises (states.ts): text and icon at 4.5:1 on the pill and on every surface a bare word sits
 * on, edges and the question's fill at 3:1 on those surfaces, each colour told apart from the others under protanopia
 * and deuteranopia (Machado, Oliveira and Fernandes 2009, full severity, OKLab distance, the text and the fill measured
 * apart), and the tokens the page reads, in both schemes and under high contrast.
 */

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
const TRITAN: Matrix = [
  [1.255528, -0.076749, -0.178779],
  [-0.078411, 0.930809, 0.147602],
  [0.004733, 0.691367, 0.3039],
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
const seen = (hex: string, vision: Matrix) => oklab(apply(vision, rgb(hex).map(linear)));
/** How far apart two colours look under a colour vision, as OKLab distance x 100. */
const distance = (x: string, y: string, vision: Matrix) =>
  Math.sqrt(seen(x, vision).reduce((sum, v, i) => sum + (v - seen(y, vision)[i]) ** 2, 0)) * 100;
/** The closer of the two readings, protanopia and deuteranopia, for one part of two swatches. */
const apart = (a: Swatch, b: Swatch, part: 'fg' | 'bg') =>
  Math.min(distance(a[part], b[part], PROTAN), distance(a[part], b[part], DEUTAN));
/** The closest of the three readings, red-green (protanopia, deuteranopia) and blue-yellow (tritanopia). */
const apartAll = (a: Swatch, b: Swatch, part: keyof Swatch) =>
  Math.min(...[PROTAN, DEUTAN, TRITAN].map((vision) => distance(a[part], b[part], vision)));
const NORMAL: Matrix = [
  [1, 0, 0],
  [0, 1, 0],
  [0, 0, 1],
];
/** A colour's hue in OKLab, in degrees, and its chroma, for normal vision. */
const hue = (hex: string) => {
  const [, a, b] = seen(hex, NORMAL);
  return ((Math.atan2(b, a) * 180) / Math.PI + 360) % 360;
};
const chroma = (hex: string) => Math.hypot(...seen(hex, NORMAL).slice(1));
/** The brand's orange: the solid button's fill (brand 7) and the mark's (brand 6). */
const BRAND_ORANGES = [brandPrimary[7], brandPrimary[6]] as const;
/** The three states of an open order, which the due boxes' bars and the table's pills set side by side. */
const openStates: StateKey[] = ['ready', 'short', 'no_lasting_stock'];

const keys = Object.keys(STATE_PALETTE) as StateKey[];
const pills = keys.filter((k) => k !== 'question');
/** The colour a key shows where it stands on a surface without its pill: the word, the icon, the mark. */
const bare = (k: StateKey, scheme: 'light' | 'dark') =>
  k === 'question' ? STATE_PALETTE[k][scheme].bg : STATE_PALETTE[k][scheme].fg;

describe('the state palette', () => {
  for (const scheme of ['light', 'dark'] as const) {
    it(`reads at 4.5:1 on each pill and on every surface in ${scheme}`, () => {
      for (const k of keys) {
        const s = STATE_PALETTE[k][scheme];
        expect(contrast(s.fg, s.bg), `${k} on its fill`).toBeGreaterThanOrEqual(4.5);
        for (const surface of STATE_SURFACES[scheme])
          expect(contrast(bare(k, scheme), surface), `${k} bare on ${surface}`).toBeGreaterThanOrEqual(
            k === 'question' ? 3 : 4.5,
          );
      }
    });

    it(`draws edges and the question's fill at 3:1 on every surface in ${scheme}`, () => {
      for (const k of keys)
        for (const surface of STATE_SURFACES[scheme])
          expect(
            contrast(STATE_PALETTE[k][scheme].bd, surface),
            `${k} edge on ${surface}`,
          ).toBeGreaterThanOrEqual(3);
    });

    it(`keeps every two texts apart for protanopia and deuteranopia in ${scheme}`, () => {
      for (const [i, a] of keys.entries())
        for (const b of keys.slice(i + 1))
          expect(
            apart(STATE_PALETTE[a][scheme], STATE_PALETTE[b][scheme], 'fg'),
            `${a} and ${b}`,
          ).toBeGreaterThanOrEqual(4.5);
    });

    it(`keeps the fill of ready and of short apart from every other fill for protanopia and deuteranopia in ${scheme}`, () => {
      for (const a of ['ready', 'short'] as const)
        for (const b of keys.filter((k) => k !== a))
          expect(
            apart(STATE_PALETTE[a][scheme], STATE_PALETTE[b][scheme], 'bg'),
            `${a} and ${b}`,
          ).toBeGreaterThanOrEqual(6);
    });

    it(`keeps ready, short and "stock expires too soon" apart for red-green and blue-yellow colour blindness in ${scheme}`, () => {
      for (const [i, a] of openStates.entries())
        for (const b of openStates.slice(i + 1)) {
          const [x, y] = [STATE_PALETTE[a][scheme], STATE_PALETTE[b][scheme]];
          expect(apartAll(x, y, 'fg'), `${a} and ${b}: their words`).toBeGreaterThanOrEqual(4.5);
          expect(apartAll(x, y, 'bg'), `${a} and ${b}: their fills`).toBeGreaterThanOrEqual(6);
          expect(apartAll(x, y, 'bd'), `${a} and ${b}: their edges and bars`).toBeGreaterThanOrEqual(6);
        }
    });

    it(`draws short redder than the brand's orange and "stock expires too soon" in amber, in ${scheme}`, () => {
      const { short, no_lasting_stock: expires, ready } = STATE_PALETTE;
      // In OKLab hue, short's edge leans further to red than the button's orange (brand 7) and the brand's own (brand 6),
      // amber lies past both towards yellow, and ready's green further on.
      for (const orange of BRAND_ORANGES)
        expect(hue(short[scheme].bd), `short's edge redder than ${orange}`).toBeLessThanOrEqual(
          hue(orange) - 6,
        );
      expect(hue(expires[scheme].bd)).toBeGreaterThan(hue(BRAND_ORANGES[1]) + 10);
      expect(hue(ready[scheme].bd)).toBeGreaterThan(hue(expires[scheme].bd) + 40);
      // Neither state's edge is taken for the button's orange: 6 or more apart for normal vision, and short as vivid.
      for (const orange of BRAND_ORANGES)
        for (const k of ['short', 'no_lasting_stock'] as const)
          expect(
            distance(STATE_PALETTE[k][scheme].bd, orange, NORMAL),
            `${k} and ${orange}`,
          ).toBeGreaterThanOrEqual(6);
      expect(chroma(short[scheme].bd)).toBeGreaterThanOrEqual(0.1);
    });
  }

  it('gives the page its tokens through the theme, in both schemes and under high contrast', () => {
    const normal = categoryVariables('normal')(DEFAULT_THEME);
    const light = normal.light as Record<string, string>;
    const dark = normal.dark as Record<string, string>;
    for (const k of keys) {
      for (const part of ['fg', 'bg', 'bd'] as const) {
        expect(light[`--kit-state-${k}-${part}`]).toBe(STATE_PALETTE[k].light[part]);
        expect(dark[`--kit-state-${k}-${part}`]).toBe(STATE_PALETTE[k].dark[part]);
      }
      expect(light[`--kit-state-${k}-text`]).toBe(bare(k, 'light'));
      expect(dark[`--kit-state-${k}-text`]).toBe(bare(k, 'dark'));
    }
    for (const scheme of ['light', 'dark'] as const) {
      const high = stateTokens('high', scheme);
      for (const k of pills) {
        expect(high[`--kit-state-${k}-fg`]).toBe('#ffffff');
        expect(high[`--kit-state-${k}-bg`]).toBe(STATE_PALETTE[k].light.fg);
        expect(contrast('#ffffff', STATE_PALETTE[k].light.fg), k).toBeGreaterThanOrEqual(4.5);
        // A bare word keeps its scheme's colour, which reads on high contrast's white or black.
        expect(
          contrast(high[`--kit-state-${k}-text`], scheme === 'light' ? '#ffffff' : '#000000'),
        ).toBeGreaterThanOrEqual(4.5);
      }
      expect(high['--kit-state-question-bg']).toBe(STATE_PALETTE.question[scheme].bg);
    }
  });
});

describe("the tint behind a state's figures", () => {
  /** A token's colour as sRGB channels from 0 to 1 and its alpha: `rgba(r, g, b, a)` or `#rrggbb`. */
  const parse = (token: string) => {
    const m = /^rgba\((\d+), (\d+), (\d+), ([\d.]+)\)$/.exec(token);
    return m
      ? { c: [m[1], m[2], m[3]].map((v) => Number(v) / 255), a: Number(m[4]) }
      : { c: rgb(token), a: 1 };
  };
  /** The colour `#rrggbb` a token shows over `under`, composited in sRGB as a browser draws it. */
  const over = (token: string, under: string) => {
    const { c, a } = parse(token);
    return (
      '#' +
      c
        .map((v, i) => Math.round((a * v + (1 - a) * rgb(under)[i]) * 255))
        .map((v) => v.toString(16).padStart(2, '0'))
        .join('')
    );
  };
  /** The page's ink: Mantine's black in light, the theme's lightest dark shade in dark. */
  const ink = { light: '#000000', dark: brandSurfaceDark[0] } as const;

  for (const scheme of ['light', 'dark'] as const) {
    it(`keeps each state's text, and the page's ink on ready and released, at 4.5:1 on its tint over every surface in ${scheme}`, () => {
      const tokens = stateTokens('normal', scheme);
      for (const k of pills) {
        const tint = tokens[`--kit-state-${k}-tint`];
        for (const surface of STATE_SURFACES[scheme]) {
          const behind = over(tint, surface);
          expect(
            contrast(bare(k, scheme), behind),
            `${k} on its tint over ${surface}`,
          ).toBeGreaterThanOrEqual(4.5);
          if (k === 'ready' || k === 'released')
            expect(
              contrast(ink[scheme], behind),
              `ink on the ${k} tint over ${surface}`,
            ).toBeGreaterThanOrEqual(4.5);
        }
        // The pill's own fill, at the tint's strength.
        expect(parse(tint).c.map((v) => Math.round(v * 255))).toEqual(
          rgb(STATE_PALETTE[k][scheme].bg).map((v) => Math.round(v * 255)),
        );
        expect(parse(tint).a).toBe(STATE_TINT);
      }
    });

    it(`draws no tint under high contrast in ${scheme}`, () => {
      const high = stateTokens('high', scheme);
      for (const k of keys) expect(high[`--kit-state-${k}-tint`]).toBe('transparent');
    });
  }
});
