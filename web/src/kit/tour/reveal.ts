import { VisuallyHidden } from '@mantine/core';
import { useRef, useState } from 'react';

/**
 * Finding and showing a step's section: the element with its `data-kit-tour` attribute, once the page has rendered it,
 * and the heading inside it, which takes focus. Targets are the tour's own fixed names, so they need no escaping.
 */

/** The attribute a section carries for the tour to find it. */
export const TOUR_ATTR = 'data-kit-tour';
/** The attribute a control carries for a step's try-it or chip to point at it. */
export const TOUR_ACTION_ATTR = 'data-kit-tour-action';
/** A sticky bar that stays at the top of the screen under the header: a step's section is scrolled to below it. */
export const STICKY_ATTR = 'data-kit-sticky';
/** The page's own sticky header, when it is not an AppShell's: a step's card is placed below its bottom edge. */
export const HEADER_ATTR = 'data-kit-header';

export const tourSelector = (target: string) => `[${TOUR_ATTR}="${target}"]`;
export const actionSelector = (action: string) => `[${TOUR_ACTION_ATTR}="${action}"]`;

/**
 * How long a step that waits (its words say Next waits for the page) holds its forward button before the button offers
 * "Skip this step", so a read that never ends never holds the reader (TourProvider's `waitAtMostMs`).
 */
export const WAIT_AT_MOST_MS = 15_000;
/** How long a step waits for its section to appear before it is skipped (TourProvider's `targetWaitMs`). */
export const TARGET_WAIT_MS = 10_000;
/** How often the page is looked at while waiting. */
export const TARGET_POLL_MS = 100;

export const isShown = (el: HTMLElement | null): el is HTMLElement =>
  !!el && el.isConnected && (typeof el.checkVisibility !== 'function' || el.checkVisibility());

/** The target once it is on the page and visible; null when it has not appeared within the time. */
export function waitForTarget(target: string, timeoutMs = TARGET_WAIT_MS): Promise<HTMLElement | null> {
  return new Promise((resolve) => {
    const started = Date.now();
    const look = () => {
      const el = document.querySelector<HTMLElement>(tourSelector(target));
      if (isShown(el)) return resolve(el);
      if (Date.now() - started >= timeoutMs) return resolve(null);
      window.setTimeout(look, TARGET_POLL_MS);
    };
    look();
  });
}

/** A heading kept for screen readers only: focus there would show a sighted reader nothing. */
const hidden = (el: Element) => !!el.closest(`.${VisuallyHidden.classes.root}`);

/** The section's heading: the target itself when it is one, else the first visible heading inside it. */
export function headingOf(el: HTMLElement): HTMLElement {
  if (/^H[1-6]$/.test(el.tagName)) return el;
  const headings = el.querySelectorAll<HTMLElement>('h1, h2, h3, h4, h5, h6');
  return Array.from(headings).find((h) => !hidden(h)) ?? el;
}

/** Moves focus to the element, making it focusable from script only (tabIndex -1) when it is not already. */
export function focusFrom(el: HTMLElement): void {
  if (!el.hasAttribute('tabindex') && el.tabIndex < 0) el.tabIndex = -1;
  el.focus({ preventScroll: true });
}

/** The page's own heading, where focus goes when a closing dialog's opener is gone. */
export function pageHeading(): HTMLElement | null {
  return document.querySelector<HTMLElement>('main h1') ?? document.querySelector<HTMLElement>('main');
}

/** The room left between what stays at the top of the screen and what was scrolled to. */
const CLEARANCE_PX = 16;
/** How long the page is watched after a step's card is placed: panels open and late parts arrive in that time. */
const SETTLE_MS = 4000;
const TICK_MS = 50;
/**
 * A page move this soon after the card is placed is the page itself: a chunk arriving resets the scroll just after an
 * instant landing. A reader's move in that time is caught by READER_MOVES.
 */
const PAGE_OWN_MOVE_MS = 1000;

/**
 * Where the free part of the screen starts for this element, measured: under the header, and under a sticky bar
 * (`data-kit-sticky`) whose own container holds the element, which will have stuck by the time the element is up there.
 * A bar further down the page is no cover for what stands above it, and a figure kept in the styles would miss a header
 * that a larger text size has grown.
 */
export function freeTop(el: HTMLElement): number {
  const header =
    document.querySelector(`.mantine-AppShell-header, [${HEADER_ATTR}]`)?.getBoundingClientRect().bottom ?? 0;
  const bar = Array.from(document.querySelectorAll<HTMLElement>(`[${STICKY_ATTR}]`)).find(
    (b) => !b.contains(el) && b.parentElement?.contains(el),
  );
  return header + (bar?.getBoundingClientRect().height ?? 0);
}

/** The tour's own bar at the foot of a phone's screen (TourProvider's PhoneBar). */
export const PHONE_BAR_SELECTOR = '.kit-tour-phone-bar';

/**
 * Where the free part of the screen ends: at the top of the tour's bar on a phone while it holds the card, else at the
 * screen's foot. Measured, as freeTop is.
 */
export function freeBottom(): number {
  const bar = document.querySelector(PHONE_BAR_SELECTOR)?.getBoundingClientRect();
  return bar && bar.height > 0 ? Math.min(window.innerHeight, bar.top) : window.innerHeight;
}

/** How far a step's ring stands outside its section: the outline's offset and width (`[data-kit-tour-active]`, tour.css). */
export const RING_REACH_PX = 4 + 3;
/** How far the notch's arrow nudges down toward the section while the ring pulses (`kit-tour-nudge-down`, tour.css). */
export const NOTCH_NUDGE_PX = 6;
/** The room kept between the notch and the section's ring, with the arrow at the furthest of its nudge. */
export const NOTCH_GAP_PX = 4;

/**
 * Keeps the card's notch off its section: the arrow hangs below the card (`.kit-tour-notch`), and the room a page leaves
 * between the card's host and the section (the host's margin, a flex gap, or a margin collapsed into the section's own)
 * can be less than the arrow's reach, which then crossed the section's ring. Measured on the page, as the host and the
 * section stand: the host's bottom padding makes up what is missing, so the notch stays NOTCH_GAP_PX above the ring
 * even at the furthest of its nudge. The host is measured, not the card, so the card's entrance (a transform) does not
 * count.
 */
export function clearNotch(host: HTMLElement): void {
  host.style.paddingBottom = '';
  const card = host.firstElementChild;
  const notch = host.querySelector('.kit-tour-notch');
  const section = host.nextElementSibling;
  if (!card || !notch || !section) return;
  const reach = notch.getBoundingClientRect().bottom - card.getBoundingClientRect().bottom;
  const room = section.getBoundingClientRect().top - host.getBoundingClientRect().bottom;
  const missing = reach + NOTCH_NUDGE_PX + RING_REACH_PX + NOTCH_GAP_PX - room;
  if (missing > 0) host.style.paddingBottom = `${Math.ceil(missing)}px`;
}

/** A reader's own move ends the watch: the page is theirs from then on. */
const READER_MOVES = ['wheel', 'touchstart', 'pointerdown', 'keydown'] as const;

/**
 * Whether the card's host and the whole section after it already show in the free part of the screen, between what
 * stays at the top and the phone's bar or the screen's foot: then the page is left where it is, and what the reader
 * had in view (the headline over a release just made, say) stays there. A section not yet laid out never counts.
 */
export function showsWhole(host: HTMLElement): boolean {
  const section = host.nextElementSibling?.getBoundingClientRect();
  if (!section?.height) return false;
  return host.getBoundingClientRect().top >= freeTop(host) && section.bottom <= freeBottom();
}

/**
 * Scrolls the page, and only the page, so the element stands just under what stays at the top of the screen, and keeps
 * aiming there while the page settles. A smooth scroll fixes where it stops when it starts, and limits that to the
 * page's height then: the card about to be drawn adds height, a panel opening moves everything below it, and a tab lays
 * out after the address changes. So the aim is measured again on every tick and the scroll sent again when it has
 * moved. It stops at its time limit, when the reader moves, or when something else moves the page once it has settled.
 * `keep` gives the control the card asks the reader to press, when the card is in the phone's bar: the page then also
 * keeps that control clear of the bar. When the card and its whole section already show in the free part of the
 * screen (showsWhole), the page is not moved at all. Returns the function that stops it. `window.scrollTo` cannot
 * shift the page sideways, as `scrollIntoView` can.
 */
export function landOn(el: HTMLElement, reduced: boolean, keep?: () => HTMLElement | null): () => void {
  const started = Date.now();
  let goal: number | null = null;
  let lastY = -1;
  let arrived = false;
  let judged = false;
  const stop = () => {
    window.clearInterval(timer);
    READER_MOVES.forEach((m) => window.removeEventListener(m, stop, true));
  };
  const tick = () => {
    if (!el.isConnected || Date.now() - started > SETTLE_MS) return stop();
    // A card and section already in view need no move: the page stays as the reader had it.
    if (!judged) {
      judged = true;
      if (showsWhole(el)) return stop();
    }
    const y = window.scrollY;
    const end = document.documentElement.scrollHeight - window.innerHeight;
    let aim = y + el.getBoundingClientRect().top - freeTop(el) - CLEARANCE_PX;
    // The control the card asks for would stand under the phone's bar: the page goes on until it shows above the bar,
    // as little further as that takes, and never so far that the control's own top goes under the header.
    const kept = keep?.();
    if (kept?.isConnected) {
      const r = kept.getBoundingClientRect();
      const clear = y + r.bottom + CLEARANCE_PX - freeBottom();
      if (clear > aim) aim = Math.min(clear, y + r.top - freeTop(kept) - CLEARANCE_PX);
    }
    const wanted = Math.max(0, Math.min(aim, end));
    const aimMoved = goal === null || Math.abs(wanted - goal) > 1;
    const off = Math.abs(y - wanted) > 1;
    const movedAway = !aimMoved && arrived && off;
    if (movedAway && Date.now() - started > PAGE_OWN_MOVE_MS) return stop();
    if (aimMoved || movedAway || (off && y === lastY)) {
      goal = wanted;
      arrived = false;
      // A long glide over a page still settling leaves a blank band above the sticky header: more than a screen jumps
      const far = Math.abs(wanted - y) > window.innerHeight;
      window.scrollTo({ top: wanted, behavior: reduced || far ? 'auto' : 'smooth' });
    } else if (!off) arrived = true;
    lastY = y;
  };
  const timer = window.setInterval(tick, TICK_MS);
  READER_MOVES.forEach((m) => window.addEventListener(m, stop, { capture: true, passive: true }));
  tick();
  return stop;
}

/**
 * Brings a control into the free part of the screen, in its middle, when it is not there already: a control already in
 * view stays where it is, and so does the card beside it.
 */
export function bringIntoFreePart(el: HTMLElement, reduced: boolean): void {
  const r = el.getBoundingClientRect();
  const free = freeTop(el);
  if (r.top >= free && r.bottom <= window.innerHeight) return;
  const top = window.scrollY + r.top - (free + window.innerHeight - r.height) / 2;
  window.scrollTo({ top: Math.max(0, top), behavior: reduced ? 'auto' : 'smooth' });
}

/**
 * How much of a card's place must stay on the screen for the card to stand there: below that it is pinned to a corner
 * (StepHost), which keeps its buttons in reach.
 */
export const PIN_AT_PX = 96;

/**
 * Whether a card's place (its host's box) still shows enough of the card on the screen: at least PIN_AT_PX of it
 * below `top` (the free part's top) and above the screen's foot.
 */
export function stillInView(box: { top: number; bottom: number }, top: number): boolean {
  return box.bottom >= top + PIN_AT_PX && box.top <= window.innerHeight - PIN_AT_PX;
}

/** The room a pinned card keeps from the screen's edges (tour.css, `[data-kit-tour-pinned]`). */
export const PIN_EDGE_PX = 16;

/**
 * The corner a pinned card stands in, at the foot of the screen: the right, unless the control the card asks the
 * reader to press would be under it there and not on the left.
 */
export function pinSide(card: HTMLElement, control: Element | null): 'right' | 'left' {
  if (!control) return 'right';
  const k = card.getBoundingClientRect();
  const c = control.getBoundingClientRect();
  const top = window.innerHeight - PIN_EDGE_PX - k.height;
  const under = (left: number) =>
    c.bottom > top && c.top < window.innerHeight - PIN_EDGE_PX && c.right > left && c.left < left + k.width;
  const right = window.innerWidth - PIN_EDGE_PX - k.width;
  return under(right) && !under(PIN_EDGE_PX) ? 'left' : 'right';
}

/**
 * Pins a card to a corner of the screen while its place (the host) is off the screen, above or below, and stands it at
 * its place again once enough of it would show there (stillInView). Pinned, the host keeps the card's height, so
 * nothing under it moves, and says which corner (`data-kit-tour-pinned`, tour.css): the right one unless the control
 * the card asks for (`[data-kit-tour-try]`) is under it there. The card is the same element throughout, so the focus
 * stays in it.
 */
export function pinWhenAway(host: HTMLElement): void {
  const pinned = !!host.dataset.kitTourPinned;
  const box = host.getBoundingClientRect();
  if (!box.height) return;
  if (stillInView(box, freeTop(host))) {
    if (pinned) unpin(host);
    return;
  }
  if (!pinned) host.style.minHeight = `${Math.round(box.height)}px`;
  const card = host.firstElementChild;
  const side =
    card instanceof HTMLElement ? pinSide(card, document.querySelector('[data-kit-tour-try]')) : 'right';
  if (host.dataset.kitTourPinned !== side) host.dataset.kitTourPinned = side;
}

/** Stands a pinned card at its place again. */
export function unpin(host: HTMLElement): void {
  delete host.dataset.kitTourPinned;
  host.style.minHeight = '';
}

/**
 * Brings a control the reader is asked to press above the foot of the free part of the screen (the phone's bar, or
 * the screen's foot), as little as that takes, and never so far that its top goes under the header. A control already
 * clear stays where it is.
 */
export function keepAboveFoot(control: HTMLElement, reduced: boolean): void {
  const r = control.getBoundingClientRect();
  if (!r.height) return;
  const over = r.bottom + CLEARANCE_PX - freeBottom();
  if (over <= 0) return;
  const room = r.top - freeTop(control) - CLEARANCE_PX;
  const by = Math.min(over, Math.max(0, room));
  if (by > 0) window.scrollTo({ top: window.scrollY + by, behavior: reduced ? 'auto' : 'smooth' });
}

/**
 * Brings a control into view up and down inside the boxes that scroll round it (a dialog's form that scrolls alone),
 * and only inside them: the page's own scrolling is the step's landing, not this.
 */
export function showWithin(control: HTMLElement): void {
  for (let box = control.parentElement; box && box !== document.body; box = box.parentElement) {
    if (box.scrollHeight <= box.clientHeight + 1) continue;
    const flow = getComputedStyle(box).overflowY;
    if (flow !== 'auto' && flow !== 'scroll') continue;
    const frame = box.getBoundingClientRect();
    const at = control.getBoundingClientRect();
    if (at.bottom > frame.bottom) box.scrollTop += at.bottom - frame.bottom + 8;
    else if (at.top < frame.top) box.scrollTop -= frame.top - at.top + 8;
  }
}

/**
 * Brings a control into view across the boxes that scroll sideways round it (a wide table on a phone), and only
 * across: the page's own scrolling up and down is the step's landing, not this.
 */
export function showAcross(control: HTMLElement): void {
  for (let box = control.parentElement; box && box !== document.body; box = box.parentElement) {
    if (box.scrollWidth <= box.clientWidth + 1) continue;
    const frame = box.getBoundingClientRect();
    const at = control.getBoundingClientRect();
    if (at.right > frame.right) box.scrollLeft += at.right - frame.right + 8;
    else if (at.left < frame.left) box.scrollLeft -= frame.left - at.left + 8;
  }
}

/**
 * For a menu item that opens a dialog or a card: a menu gives focus back to its button a moment after it closes, by
 * then behind what the item opened, where a keyboard reader would be stranded outside the dialog. So an item passed
 * through `handOver` turns that off for this closing, and puts focus on the button itself first, which is where closing
 * the dialog brings the reader back to. Closing the menu any other way still gives focus back.
 */
export function useMenuHandOver() {
  const [handing, setHanding] = useState(false);
  const button = useRef<HTMLElement | null>(null);
  return {
    menu: {
      returnFocus: !handing,
      onOpen: () => {
        button.current = document.activeElement instanceof HTMLElement ? document.activeElement : null;
        setHanding(false);
      },
    },
    handOver: (open: () => void) => () => {
      setHanding(true);
      button.current?.focus({ preventScroll: true });
      open();
    },
  };
}
