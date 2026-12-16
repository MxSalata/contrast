/**
 * Identity hues: which thing something is (a navigation section, a team member, a mode, a category), never how it
 * stands, which is the five status tones' work (tone.ts). They are the validated --kit-hue-* tokens of
 * styles/hues.css, drawn only as graphics (icons, avatars, dots, edges, bars) beside words in the text colour; gray is
 * "none in particular". Teal never colours a badge, where it would read as green.
 *
 * Three pairs fail the separation check and must never be neighbours: indigo with violet, pink with teal, and cyan
 * with teal (NEVER_NEIGHBOURS; hues.test.ts checks every ordered assignment built with `assignHues`). Grape is not
 * an identity hue: its token (--kit-hue-grape) marks a control set among identity-coloured items.
 */
export type Hue = 'cyan' | 'indigo' | 'pink' | 'violet' | 'teal' | 'gray';

/** Every hue, in the order the navigation takes them: no two neighbours here fail the separation check. */
export const HUE_ORDER: readonly Hue[] = ['cyan', 'indigo', 'pink', 'violet', 'teal', 'gray'];

/** The pairs that fail the separation check: never side by side. */
export const NEVER_NEIGHBOURS: readonly (readonly [Hue, Hue])[] = [
  ['indigo', 'violet'],
  ['pink', 'teal'],
  ['cyan', 'teal'],
];

/** The CSS value of a hue: its token, which turns to the text colour under high contrast. */
export const hueVar = (hue: Hue) => `var(--kit-hue-${hue})`;

/** Whether two hues may sit side by side. */
export const mayNeighbour = (a: Hue, b: Hue) =>
  a === 'gray' ||
  b === 'gray' ||
  (a !== b && !NEVER_NEIGHBOURS.some(([x, y]) => (x === a && y === b) || (x === b && y === a)));

/**
 * Hues for an ordered list of things (navigation sections, members), in HUE_ORDER, never cycled: past the fifth,
 * every further item is gray, so no colour means two things. A fixed map (`{ reports: 'cyan', ... }`) is fine too,
 * as long as `mayNeighbour` holds for each pair of neighbours.
 */
export function assignHues<K extends string>(keys: readonly K[]): Record<K, Hue> {
  const colours = HUE_ORDER.filter((h) => h !== 'gray');
  return Object.fromEntries(keys.map((k, i) => [k, colours[i] ?? 'gray'])) as Record<K, Hue>;
}
