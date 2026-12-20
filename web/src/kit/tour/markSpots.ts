// The numbered marks of a step: where each stands beside its section, and the press of a mark's number in the card's
// words. Marks.tsx draws them.
import { tourSelector } from './reveal';

/** A mark's size, and how far it stands out over its section's top left corner. */
export const MARK_PX = 20;
const MARK_OUT_PX = 8;
/** The tour's bar at the foot of a phone's screen (TourProvider's PhoneBar), which holds the card and its buttons. */
const PHONE_BAR = '.kit-tour-phone-bar';

/** The sections a step numbers, as the page carries them now: the first element of each name, or none. */
export function markedElements(names: readonly string[]): (HTMLElement | null)[] {
  return names.map((name) => document.querySelector<HTMLElement>(tourSelector(name)));
}

/**
 * The nearest box that scrolls an element up and down by itself (a window's content), or null for the page. A box that
 * scrolls only sideways (a wide table's) is passed over, though the browser counts it as scrolling both ways.
 */
function scrollBoxOf(el: HTMLElement): HTMLElement | null {
  for (let p = el.parentElement; p && p !== document.body; p = p.parentElement) {
    const style = getComputedStyle(p);
    const o = style.overflowY;
    if (o !== 'auto' && o !== 'scroll') continue;
    const sideways = style.overflowX === 'auto' || style.overflowX === 'scroll';
    if (sideways && p.scrollHeight <= p.clientHeight) continue;
    return p;
  }
  return null;
}

/** How far inside the edge of the box that scrolls a section its mark stands while the section is out of view. */
const AWAY_IN_PX = 6;
/** How far inside the left edge of that box such a mark stands. */
const AWAY_SIDE_PX = 2;

/** Where a mark stands, and, while its section is further down its box, the way to it. */
export interface MarkSpot {
  x: number;
  y: number;
  away?: 'down';
}

/**
 * Where a section's mark stands: a table's column head is marked just before its words (a head set right has them at
 * its far side), any other section over its top left corner. While that place is below the box that scrolls the
 * section (a window's content), the mark stands just inside that box's foot, at its left edge, pointing down to
 * it, so it is never off the screen; above the box, none, so it never floats over a window's title bar. None while it would meet the
 * tour's bar on a phone or stand below it, so a mark never stands over the card's buttons there nor off the screen's foot.
 */
export function spotOf(el: HTMLElement): MarkSpot | null {
  const box = el.getBoundingClientRect();
  // A section not drawn (a table's head hidden in a phone's layout) has no mark.
  if (typeof el.checkVisibility === 'function' && !el.checkVisibility()) return null;
  let x = box.left - MARK_OUT_PX;
  let y = box.top - MARK_OUT_PX;
  const range = getComputedStyle(el).display === 'table-cell' ? document.createRange() : null;
  if (range && typeof range.getBoundingClientRect === 'function') {
    range.selectNodeContents(el);
    const words = range.getBoundingClientRect();
    if (words.width > 0) {
      x = words.left - MARK_PX - 4;
      y = words.top + (words.height - MARK_PX) / 2;
    }
  }
  let away: MarkSpot['away'];
  const scroller = scrollBoxOf(el);
  if (scroller) {
    const s = scroller.getBoundingClientRect();
    // A box shorter than a mark and its way shows no mark.
    if (s.height < MARK_PX * 2 + AWAY_IN_PX * 2) return null;
    // Above its box, a section has no mark (a phone's sheet, whose own layout puts some heads there): only the way
    // down is shown, to a section further down the window.
    if (y + MARK_PX / 2 < s.top) return null;
    if (y + MARK_PX / 2 > s.bottom) {
      away = 'down';
      y = s.bottom - MARK_PX - AWAY_IN_PX - 10;
      // In the box's own left padding, so it never stands over the first words of the row at the box's foot.
      x = Math.min(x, s.left + AWAY_SIDE_PX);
    }
  }
  // A bar that is not drawn (a printed page) has an empty box, and meets nothing.
  const bar = document.querySelector<HTMLElement>(PHONE_BAR)?.getBoundingClientRect();
  const onBar =
    !!bar &&
    bar.width > 0 &&
    bar.height > 0 &&
    x < bar.right &&
    x + MARK_PX > bar.left &&
    y + MARK_PX > bar.top;
  if (onBar) return null;
  return away ? { x: Math.round(x), y: Math.round(y), away } : { x: Math.round(x), y: Math.round(y) };
}

/**
 * Brings a step's numbered section into view, inside whatever box scrolls it (a dialog's content), as little as that
 * takes, and pulses its mark once (not under reduced motion).
 */
export function showMark(names: readonly string[], n: number, reduced: boolean): void {
  const el = markedElements(names)[n - 1];
  if (!el) return;
  el.scrollIntoView({ block: 'nearest', inline: 'nearest', behavior: reduced ? 'auto' : 'smooth' });
  const mark = document.querySelector<HTMLElement>(`[data-kit-tour-mark="${n}"]`);
  if (!mark || reduced) return;
  mark.removeAttribute('data-pulse');
  // Read once so the pulse starts again when the same number is pressed twice.
  void mark.offsetWidth;
  mark.dataset.pulse = 'true';
}
