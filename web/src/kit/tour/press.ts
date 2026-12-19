// The press Next makes for the reader: shown first (a pointer travels from Next to the control, then a ripple), then
// the control's own click. Under reduced motion there is no travel: the card says what it is pressing for a moment
// first. PressPointer.tsx draws the pointer; StepHost runs the press.

/** How long the pointer travels from Next to the control. */
export const PRESS_TRAVEL_MS = 450;
/** How long the ripple on the control lasts before the press. */
export const PRESS_RIPPLE_MS = 150;
/** Under reduced motion: how long the card says what it is pressing before the press. */
export const PRESS_CAPTION_MS = 300;

/** Where the press stands: the pointer on its way, the ripple on the control, or the caption under reduced motion. */
export type PressPhase = 'travel' | 'ripple' | 'caption';

/**
 * Shows the press, then makes it: `onPhase` hears each phase as it starts, and `press` is called once at the end
 * (after PRESS_TRAVEL_MS plus PRESS_RIPPLE_MS, or PRESS_CAPTION_MS under reduced motion). The function returned cancels
 * whatever has not happened yet: Escape, Back or a step left meanwhile make no press.
 */
export function schedulePress({
  reduced,
  onPhase,
  press,
}: {
  reduced: boolean;
  onPhase: (phase: PressPhase) => void;
  press: () => void;
}): () => void {
  const timers: number[] = [];
  const at = (ms: number, run: () => void) => timers.push(window.setTimeout(run, ms));
  if (reduced) {
    onPhase('caption');
    at(PRESS_CAPTION_MS, press);
  } else {
    onPhase('travel');
    at(PRESS_TRAVEL_MS, () => onPhase('ripple'));
    at(PRESS_TRAVEL_MS + PRESS_RIPPLE_MS, press);
  }
  return () => timers.forEach((t) => window.clearTimeout(t));
}

/**
 * Whether the tour may press a control for the reader: it is on the page and can be pressed, and it is not one of the
 * controls that write (`writes`, CSS selectors: a decision, a release, a receipt), which only the reader presses.
 */
export function canPress(el: Element | null, writes: readonly string[] = []): el is HTMLElement {
  if (!(el instanceof HTMLElement) || !el.isConnected) return false;
  if (el.matches(':disabled') || el.getAttribute('aria-disabled') === 'true') return false;
  return !writes.some((sel) => el.matches(sel) || !!el.closest(sel));
}

/** True only while the tour itself clicks a control, so the click is not taken for the reader's own press. */
let pressing = false;
export const tourIsPressing = () => pressing;

/** Clicks the control as the tour, unless it writes. Returns whether it was clicked. */
export function pressAsTour(el: Element | null, writes: readonly string[] = []): boolean {
  if (!canPress(el, writes)) return false;
  pressing = true;
  try {
    el.click();
  } finally {
    pressing = false;
  }
  return true;
}
