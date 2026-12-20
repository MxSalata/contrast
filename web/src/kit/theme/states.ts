import type { Contrast, Swatch } from './theme';

/**
 * The order states' colours, one meaning each and the same everywhere on the page, so that how bad a state is reads
 * at a glance: ready is good (green), short is the most urgent (a red-leaning vermilion, the strongest warm colour on
 * the page), "stock expires too soon" needs attention but no receipt of today changes it (amber), released is done
 * (blue). The question colour belongs to "Why not?" alone, and to the mark on the sentence that tells the reader to
 * press it. The brand's orange stays the colour of what the reader can press or is led to: short's vermilion leans
 * further to red and is darker in light (#a32411 beside the button's #b8400b) and a pale coral in dark, so the solid
 * orange button stays the one thing that looks pressable. The red of an alarm stays for a failure.
 *
 * A colour never stands alone: every state keeps its icon and its word. Each swatch is a tinted pill (text, fill and
 * edge); the question's is a solid button.
 *
 * Contrast (WCAG 1.4.3 and 1.4.11), which states.test.ts holds the palette to: the text and the icon reach 4.5:1 on the
 * pill's own fill and on every surface a state's word sits on without a pill (the card, the page, a striped, hovered or
 * selected row); the edge, a mark and the colour of the due boxes' bars, reaches 3:1 on those surfaces; the question's
 * fill reaches 3:1 on them. Colour vision (OKLab distance x 100 at full severity, Machado 2009, as the category palette
 * is measured in theme.ts), measured for the text, the fill and the edge apart: every two texts stay 4.5 or more apart
 * under protanopia and deuteranopia, and the fill of ready and of short 6 or more from every other fill. Ready, short
 * and "stock expires too soon", the three states of an open order, are also measured under tritanopia: their texts stay
 * 4.5 or more apart (the closest, ready and expires too soon in dark, 4.9 for protanopia), their fills and their edges 6
 * or more (the closest fills, ready and short in dark, 6.2 for protanopia; the closest edges, ready and expires too soon
 * in light, 6.7 for deuteranopia).
 */
export type StateKey = 'ready' | 'short' | 'no_lasting_stock' | 'released' | 'question';

export const STATE_PALETTE: Record<StateKey, { light: Swatch; dark: Swatch }> = {
  ready: {
    light: { fg: '#0b5e36', bg: '#a8dabc', bd: '#26844f' },
    dark: { fg: '#9ff0c4', bg: '#0b3a26', bd: '#3fa673' },
  },
  short: {
    light: { fg: '#68140a', bg: '#ffaa8c', bd: '#a32411' },
    dark: { fg: '#ffab99', bg: '#6e0a04', bd: '#ffa594' },
  },
  no_lasting_stock: {
    light: { fg: '#6e3d00', bg: '#ffe3a3', bd: '#9c6410' },
    dark: { fg: '#ffe09c', bg: '#664508', bd: '#c99536' },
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
