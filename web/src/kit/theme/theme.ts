import { createTheme, rem, type CSSVariablesResolver, type MantineThemeOverride } from '@mantine/core';
import { brandPrimary, brandSurfaceDark } from '@/brand/brand';
import { stateTokens } from './states';

/**
 * The Mantine theme: the system layer's type scale, radius and component defaults, with the brand's colours
 * (src/brand/brand.json) as the primary `brand` scale and the dark surfaces. The brand primary must keep these
 * promises, which theme.test.ts holds it to: shades 7 to 9 carry white text at 4.5:1 or more and read at 4.5:1 on the
 * light card and page; shades 3 and 4 read at 4.5:1 on the dark surfaces (styles pick, per role, the shade that does).
 */
export const themeBase: MantineThemeOverride = {
  colors: { brand: brandPrimary, dark: brandSurfaceDark },
  primaryColor: 'brand',
  primaryShade: { light: 7, dark: 5 },
  defaultRadius: 'md',
  // System stacks, which is what actually renders: nothing is web-loaded.
  fontFamily:
    'ui-sans-serif, system-ui, -apple-system, "Segoe UI", Roboto, "Helvetica Neue", Arial, sans-serif',
  fontFamilyMonospace: 'ui-monospace, Menlo, Consolas, "Liberation Mono", monospace',
  // One type scale for every page: headings take their size from their level, so no Title
  // sets its own fz; body prose is md, table cells and secondary text sm.
  headings: {
    fontWeight: '650',
    sizes: {
      h1: { fontSize: rem(30), lineHeight: '1.2' },
      h2: { fontSize: rem(20), lineHeight: '1.3' },
      h3: { fontSize: rem(17), lineHeight: '1.35' },
      h4: { fontSize: rem(15), lineHeight: '1.4' },
    },
  },
  fontSizes: { xs: rem(12), sm: rem(14), md: rem(15), lg: rem(17), xl: rem(20) },
  lineHeights: { xs: '1.4', sm: '1.45', md: '1.55', lg: '1.45', xl: '1.3' },
  components: {
    Table: { defaultProps: { highlightOnHover: true, verticalSpacing: 'xs', fz: 'sm' } },
    // Cards sit on the page tone (--kit-page) with a hairline shadow.
    Paper: { defaultProps: { withBorder: true, radius: 'md', shadow: 'xs' } },
    Card: { defaultProps: { withBorder: true, radius: 'md', shadow: 'xs' } },
    Badge: { defaultProps: { variant: 'light' } },
    // A hint appears and goes at once, opaque from its first frame: the rest before it opens and the moment before it
    // closes stay, but no fade, so it is never caught half see-through over the cards.
    Tooltip: { defaultProps: { withArrow: true, openDelay: 300, transitionProps: { duration: 0 } } },
    // Forms live in modals; a stray click outside must not discard a half-filled one (Escape still closes).
    Modal: { defaultProps: { closeOnClickOutside: false, closeButtonProps: { 'aria-label': 'Close' } } },
    // Mantine's close button has no accessible name of its own; every drawer gets one here.
    Drawer: { defaultProps: { closeButtonProps: { 'aria-label': 'Close' } } },
    // Without the focusable placeholder Mantine puts first in a menu, which a menu may not contain
    // (axe: aria-required-children); an opened menu focuses its first item, as the pattern has it.
    Menu: { defaultProps: { withInitialFocusPlaceholder: false } },
  },
};

export const theme = createTheme(themeBase);

export type Contrast = 'normal' | 'high';

/**
 * The events of a tooltip that carries a hint on an element made focusable for it: it opens on hover, on keyboard
 * focus and on a tap, so the keyboard and a touch screen reach the hint too (WCAG 2.1.1 and 1.4.13). Pass it as
 * `events` to such a tooltip. It is not the default for every tooltip: in jsdom every focus counts as a visible one,
 * so a page test that clicks a control inside a tooltip would open it.
 */
export const HINT_EVENTS = { hover: true, focus: true, touch: true };

/**
 * Under high contrast the low-opacity `light` variant of badges and alerts is replaced by solid and outlined ones at
 * the theme level, so no call site needs a change; explicit `variant` props still win.
 */
export function themeFor(contrast: Contrast) {
  if (contrast === 'normal') return theme;
  return createTheme({
    ...themeBase,
    components: {
      ...themeBase.components,
      Badge: { defaultProps: { variant: 'filled' } },
      Alert: { defaultProps: { variant: 'outline' } },
      Tooltip: { defaultProps: { withArrow: true, openDelay: 300, transitionProps: { duration: 0 } } },
    },
  });
}

/**
 * The category palette: one colour per kind of decision or category, a family of its own beside the five status
 * tones and the identity hues. Its colour says which category, never whether it went well. Every badge keeps its icon
 * and its word; the colour is a third cue, never the only one. A project maps its own categories onto these swatches
 * (for example `{ retry: 'blue', merge: 'teal', escalate: 'vermilion-solid' }`).
 *
 * Each swatch has a look, which survives without colour: a tinted pill, an outline on the surface, or a solid pill
 * (keep solid for the one category a person must act on).
 *
 * Contrast (WCAG 1.4.3): the text and icon on the pill's own fill reach 5.3:1 or more in light and 7.1:1 in dark; an
 * outline's text reaches 4.5:1 on every surface it sits on. The fills are opaque, so a hovered or Pastel row cannot
 * lower them. Under high contrast every tinted pill turns solid: white on the light scheme's text colour.
 *
 * Colour vision: theme.test.ts measures each pair under protanopia and deuteranopia (Machado 2009, full severity,
 * OKLab distance x 100 over text and fill): 9 or more for two pills of the same look, 6 for different looks.
 */
export interface Swatch {
  /** The text and the icon. */
  fg: string;
  /** The fill: `transparent` for an outline. */
  bg: string;
  /** The edge. */
  bd: string;
}

export type SwatchLook = 'tint' | 'outline' | 'solid';

export type CategoryKey = 'blue' | 'teal' | 'amber' | 'slate' | 'vermilion' | 'vermilion-solid' | 'gray';

export const CATEGORY_PALETTE: Record<CategoryKey, { look: SwatchLook; light: Swatch; dark: Swatch }> = {
  blue: {
    look: 'tint',
    light: { fg: '#1d5aa0', bg: '#dcecfc', bd: '#7fa9dc' },
    dark: { fg: '#b8d8ff', bg: '#173c6b', bd: '#4f86c9' },
  },
  teal: {
    look: 'tint',
    light: { fg: '#0f6b5c', bg: '#d3f1e7', bd: '#6fb5a3' },
    dark: { fg: '#9cf4d6', bg: '#083a2c', bd: '#3a9474' },
  },
  amber: {
    look: 'tint',
    light: { fg: '#7a4600', bg: '#fde9c4', bd: '#d2a052' },
    dark: { fg: '#f7d28f', bg: '#4a340a', bd: '#a57c2c' },
  },
  vermilion: {
    look: 'outline',
    light: { fg: '#a63c0e', bg: 'transparent', bd: '#a63c0e' },
    dark: { fg: '#f5a47e', bg: 'transparent', bd: '#f5a47e' },
  },
  'vermilion-solid': {
    look: 'solid',
    light: { fg: '#ffffff', bg: '#a63c0e', bd: '#a63c0e' },
    dark: { fg: '#2b1103', bg: '#f08a58', bd: '#f08a58' },
  },
  slate: {
    look: 'tint',
    light: { fg: '#373d44', bg: '#e0e4e8', bd: '#9aa2ab' },
    dark: { fg: '#e6e9ed', bg: '#474c53', bd: '#8a9099' },
  },
  gray: {
    look: 'outline',
    light: { fg: '#495057', bg: 'transparent', bd: '#495057' },
    dark: { fg: '#ced4da', bg: 'transparent', bd: '#ced4da' },
  },
};

/** Whether the palette has this key (an unknown category stays a neutral outline). */
export const isCategoryKey = (k: string): k is CategoryKey => Object.hasOwn(CATEGORY_PALETTE, k);

/** Under high contrast a tinted pill turns solid, white on the light scheme's text colour; the other looks stay. */
function highContrast(p: (typeof CATEGORY_PALETTE)[CategoryKey], scheme: 'light' | 'dark'): Swatch {
  if (p.look !== 'tint') return p[scheme];
  return { fg: '#ffffff', bg: p.light.fg, bd: p.light.fg };
}

/**
 * The page's one focus ring: the shade of the brand scale it is drawn in, per scheme, and its width. Light takes the
 * links' shade and dark the shade the dark surfaces read in, so the ring keeps 3:1 or more against every surface it
 * lies on in both (theme.test.ts measures it); under high contrast it is the text colour, wider. app.css draws it over
 * every control's own ring as --kit-focus-ring and --kit-focus-ring-width.
 */
export const FOCUS_RING = { light: 8, dark: 3, width: '2px', highWidth: '3px' } as const;

/** The focus ring's variables for one scheme and contrast. */
export function focusRingTokens(contrast: Contrast, scheme: 'light' | 'dark'): Record<string, string> {
  if (contrast === 'high')
    return {
      '--kit-focus-ring': 'var(--mantine-color-text)',
      '--kit-focus-ring-width': FOCUS_RING.highWidth,
    };
  return {
    '--kit-focus-ring': `var(--mantine-color-brand-${FOCUS_RING[scheme]})`,
    '--kit-focus-ring-width': FOCUS_RING.width,
  };
}

/**
 * The palettes as CSS variables, per colour scheme, for MantineProvider's `cssVariablesResolver`:
 * `--kit-category-<key>-fg`, `-bg` and `-bd`, the order states' `--kit-state-<key>-*` (states.ts) and the focus ring's
 * `--kit-focus-ring` and `--kit-focus-ring-width`. App.tsx passes the variant for the contrast in use.
 */
export function categoryVariables(contrast: Contrast): CSSVariablesResolver {
  const tokens = (scheme: 'light' | 'dark') =>
    Object.fromEntries(
      Object.entries(CATEGORY_PALETTE).flatMap(([k, p]) => {
        const s = contrast === 'high' ? highContrast(p, scheme) : p[scheme];
        const stem = `--kit-category-${k}`;
        return [
          [`${stem}-fg`, s.fg],
          [`${stem}-bg`, s.bg],
          [`${stem}-bd`, s.bd],
        ];
      }),
    );
  return () => ({
    variables: {},
    light: { ...tokens('light'), ...stateTokens(contrast, 'light'), ...focusRingTokens(contrast, 'light') },
    dark: { ...tokens('dark'), ...stateTokens(contrast, 'dark'), ...focusRingTokens(contrast, 'dark') },
  });
}
