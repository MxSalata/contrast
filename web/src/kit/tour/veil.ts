/**
 * The reveal overlay's veil: a dark wash over the page outside the step's section, drawn by TourOverlay. A veil
 * lowers the contrast of every text it covers, so its strength is chosen so that body text and muted text under it
 * still read at 4.5:1 (WCAG 1.4.3) on cards and on the page tone, in light and dark. Fading the content itself (opacity
 * 0.35) fell to about 2:1 and failed axe; that is why the veil is a wash over the page and never an opacity on content.
 * High contrast and forced colours draw no veil at all. tour.css carries the same figures; veil.test.ts holds the two
 * to one another and recomputes the contrast below.
 */
export const VEIL = {
  /** Black at this alpha over the light scheme. */
  light: 0.25,
  /** Black at this alpha over the dark scheme. */
  dark: 0.2,
} as const;

type Rgb = [number, number, number];

export function hexToRgb(hex: string): Rgb {
  const h = hex.replace('#', '');
  const full = h.length === 3 ? h.replace(/./g, (c) => c + c) : h;
  return [0, 2, 4].map((i) => parseInt(full.slice(i, i + 2), 16)) as Rgb;
}

/** WCAG relative luminance of an sRGB colour. */
export function luminance([r, g, b]: Rgb): number {
  const lin = (c: number) => {
    const s = c / 255;
    return s <= 0.03928 ? s / 12.92 : ((s + 0.055) / 1.055) ** 2.4;
  };
  return 0.2126 * lin(r) + 0.7152 * lin(g) + 0.0722 * lin(b);
}

export function contrast(a: Rgb, b: Rgb): number {
  const [hi, lo] = [luminance(a), luminance(b)].sort((x, y) => y - x);
  return (hi + 0.05) / (lo + 0.05);
}

/** A colour under black at `alpha`, composited as a browser does (in sRGB). */
export const underVeil = (c: Rgb, alpha: number): Rgb => c.map((v) => v * (1 - alpha)) as Rgb;

/** The contrast of a text colour on its background once both are under the veil. */
export function veiledContrast(fg: string, bg: string, alpha: number): number {
  return contrast(underVeil(hexToRgb(fg), alpha), underVeil(hexToRgb(bg), alpha));
}
