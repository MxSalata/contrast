import type { Contrast, Swatch } from './theme';

/**
 * The order states' colours, one meaning each and the same everywhere on the page: ready is good, short needs
 * attention, "stock expires too soon" cannot be packed and no receipt of today changes it (its own colour, not
 * the alarm's), released is done. The question colour belongs to "Why not?" alone, and to the mark on the sentence that
 * tells the reader to press it. The brand's orange stays the colour of what the reader can press or is led to; the red
 * of an alarm stays for a failure.
 *
 * A colour never stands alone: every state keeps its icon and its word. Each swatch is a tinted pill (text, fill and
 * edge); the question's is a solid button.
 *
 * Contrast (WCAG 1.4.3 and 1.4.11), which states.test.ts holds the palette to: the text and the icon reach 4.5:1 on the
 * pill's own fill and on every surface a state's word sits on without a pill (the card, the page, a striped, hovered or
 * selected row); the edge, a mark, reaches 3:1 on those surfaces; the question's fill reaches 3:1 on them. Colour vision
 * (OKLab distance x 100 under protanopia and deuteranopia at full severity, as the category palette is measured in
 * theme.ts), measured for the text and for the fill apart: every two texts stay 4.5 or more apart (the closest, ready
 * and short, 5.2 in light and 4.9 in dark), and the fill of ready and of short stays 6 or more from every other fill (the
 * closest 7.0 in light, ready and short). The pale fills of "stock expires too soon" and released read alike in
 * light (2.3 apart): those two are told apart by their words, their icons and their text colours (15.9 apart).
 */
export type StateKey = 'ready' | 'short' | 'no_lasting_stock' | 'released' | 'question';

export const STATE_PALETTE: Record<StateKey, { light: Swatch; dark: Swatch }> = {
  ready: {
    light: { fg: '#0b5e36', bg: '#a8dabc', bd: '#26844f' },
    dark: { fg: '#9ff0c4', bg: '#0b3a26', bd: '#3fa673' },
  },
  short: {
    light: { fg: '#6e3d00', bg: '#ffe3a3', bd: '#9c6410' },
    dark: { fg: '#ffe09c', bg: '#664508', bd: '#c99536' },
  },
  no_lasting_stock: {
    light: { fg: '#353b42', bg: '#e3e6ea', bd: '#6f7781' },
    dark: { fg: '#e6e9ed', bg: '#474c53', bd: '#9aa1aa' },
  },
  released: {
    light: { fg: '#1d5aa0', bg: '#dcecfc', bd: '#3a74b9' },
    dark: { fg: '#b8d8ff', bg: '#173c6b', bd: '#5b93d6' },
  },
  question: {
    light: { fg: '#ffffff', bg: '#6741d9', bd: '#6741d9' },
    dark: { fg: '#1a0f3d', bg: '#b197fc', bd: '#b197fc' },
  },
};

/** The surfaces a state's word or mark sits on without a pill of its own, per scheme. */
export const STATE_SURFACES = {
  // The card, the page, white, a striped row, a hovered row and the selected row of the light board (the mark's
  // orange at one tenth over the card).
  light: ['#f9fafb', '#ebeef2', '#ffffff', '#f1f3f5', '#e9ecef', '#f9eee4'],
  // The card (dark-7), the page (dark-9), dark-8, dark-6, a hovered row (dark-5) and the selected row's tint over the
  // card.
  dark: ['#1f2630', '#11161c', '#181e26', '#2a323d', '#363f4c', '#41362f'],
} as const;

/**
 * How much of a pill's fill shows behind a figure that counts a state (`-tint`): faint, so the figure keeps its own
 * colour and the fill only marks it. states.test.ts holds the state's text and the page's ink at 4.5:1 on the tint over
 * every surface.
 */
export const STATE_TINT = 0.45;

/** A colour `#rrggbb` at the alpha given, as `rgba(r, g, b, a)`. */
function withAlpha(hex: string, alpha: number): string {
  const [r, g, b] = [1, 3, 5].map((i) => parseInt(hex.slice(i, i + 2), 16));
  return `rgba(${r}, ${g}, ${b}, ${alpha})`;
}

/**
 * The state palette as CSS variables, per scheme: `--kit-state-<key>-fg`, `-bg` and `-bd` for a pill, `-text` for
 * the state's word or icon where it stands on the surface without a pill, and `-tint`, the pill's fill at
 * `STATE_TINT`, behind a figure that counts the state. Under high contrast a tinted pill turns solid,
 * white on the light scheme's text colour, as the category palette does; the question stays solid, and a bare word keeps
 * its scheme's colour (the question's mark its fill), which reads at 4.5:1 on high contrast's white and black too. The
 * tint is transparent there: the figures stand on the card as they are.
 */
export function stateTokens(contrast: Contrast, scheme: 'light' | 'dark'): Record<string, string> {
  return Object.fromEntries(
    Object.entries(STATE_PALETTE).flatMap(([key, p]) => {
      const s =
        contrast === 'high' && key !== 'question'
          ? { fg: '#ffffff', bg: p.light.fg, bd: p.light.fg }
          : p[scheme];
      const stem = `--kit-state-${key}`;
      return [
        [`${stem}-fg`, s.fg],
        [`${stem}-bg`, s.bg],
        [`${stem}-bd`, s.bd],
        [`${stem}-text`, key === 'question' ? p[scheme].bg : p[scheme].fg],
        [`${stem}-tint`, contrast === 'high' ? 'transparent' : withAlpha(p[scheme].bg, STATE_TINT)],
      ];
    }),
  );
}
