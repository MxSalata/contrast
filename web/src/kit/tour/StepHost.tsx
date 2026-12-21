import { usePrefersReducedMotion } from '@/kit/theme';
import { useEffect, useEffectEvent, useLayoutEffect, useRef, useState } from 'react';
import { createPortal } from 'react-dom';
import { useTourContext } from './context';
import type { TourPosition } from './controller';
import { tourCard, tourTarget, useTourDockElement, useTourDockWords } from './dock';
import { Marks } from './Marks';
import { showMark } from './markSpots';
import { useStepMotion } from './motion';
import { boxOf, choosePlace, PLACE_MARGIN_PX, type Side } from './place';
import { canPress, pressAsTour, schedulePress, tourIsPressing, type PressPhase } from './press';
import { PressPointer, type ScreenPoint } from './PressPointer';
import {
  bringIntoFreePart,
  clearNotch,
  focusFrom,
  freeBottom,
  freeTop,
  isShown,
  keepAboveFoot,
  landOn,
  pinWhenAway,
  showAcross,
  showWithin,
  tourSelector,
  unpin,
  waitForTarget,
} from './reveal';
import { TourCard } from './TourCard';
import { TourOverlay } from './TourOverlay';
import { TryItPointer } from './TryItPointer';
import { chapterOf, routeById, stepAt, stepForRole, stepLineOf, waitedOutLine } from './types';

/** A panel opening below its heading moves the page: give it a moment before scrolling. */
const SETTLE_BEFORE_SCROLL_MS = 250;
/** How long the page is given to show a step's section by itself before the tour presses the control that opens it. */
export const OPEN_AFTER_MS = 1500;
/** How long the section a card's words name (`near`) is waited for before the card stands by the step's own target. */
const NEAR_WAIT_MS = 1500;
/** How often the page is looked at for the control a card asks the reader to press. */
const PRESS_LOOK_MS = 200;
/** How often a bubble's place is measured again besides on a scroll or a resize: late parts of the page move it. */
const PLACE_LOOK_MS = 250;
/** The least height a bubble is held to on a short screen: its buttons and a few lines of words. */
const BUBBLE_FLOOR_PX = 160;
/** The room a card in the flow keeps above it (it lands 16 px under the header) and below it, on a short screen. */
const FLOW_ROOM_PX = 16;
/** The edge of the bubble its arrow stands on, for each side of what it names. */
const ARROW_EDGE: Record<Side, Side> = { right: 'left', left: 'right', bottom: 'top', top: 'bottom' };
/** A section that asks a bubble to keep clear of it (the page's own action box), unless it is what the bubble names. */
const KEEP_CLEAR = '[data-kit-tour-keep-clear]';
/**
 * How long, after a press that moves the reader, the tour waits for the page to stand where the next step is before it
 * goes on all the same (the next step then takes the reader there itself).
 */
const MOVE_WAIT_MS = 2000;

/** The middle of an element's box on the screen. */
function middleOf(el: Element): ScreenPoint {
  const r = el.getBoundingClientRect();
  return { x: r.left + r.width / 2, y: r.top + r.height / 2 };
}

/** Next's press on its way: from Next to the control, where it stands, and what it presses ("Why not? on ..."). */
interface Flight {
  from: ScreenPoint;
  to: ScreenPoint;
  phase: PressPhase;
  what: string;
}

/** What a bubble stands beside: the element the step points at inside its target, or the target itself. */
function pointOf(target: HTMLElement, point: { name: string; up?: string } | undefined): HTMLElement {
  if (!point) return target;
  const named =
    target.querySelector<HTMLElement>(tourSelector(point.name)) ??
    document.querySelector<HTMLElement>(tourSelector(point.name));
  const up = named && point.up ? named.closest<HTMLElement>(point.up) : named;
  return up ?? target;
}

/** The container a bubble is drawn in, put first in the body while it shows, so Tab goes from the bubble into the page. */
function bubbleContainer(): HTMLElement | null {
  if (typeof document === 'undefined') return null;
  const el = document.createElement('div');
  el.className = 'kit-tour-bubble';
  el.dataset.kitTourBubble = 'true';
  return el;
}

/** A press the reader made of a control a step asked for, and the dock the panel that press opened offers. */
export interface OpenedByPress {
  /** The selector the pressed control answered, as the step named it. */
  control: string;
  dock: HTMLElement;
}

/** Where a bubble stands and its arrow, or a docked card's arrow alone (no place). */
interface Placed {
  /** `room`: the most height the bubble may take, the free area of the screen less its margins (tour.css). */
  place: { x: number; y: number; side: string; room: number } | null;
  arrow: { side: Side; at: number } | null;
}

/**
 * Opens the step's page (when it names one), waits for its section, and places the card just before it, so it never
 * covers it and the reading and tab order are the card, then the section. A section that has not appeared within
 * `targetWaitMs` is skipped: the tour goes on to the next step and says so. Focus moves to the card's title.
 *
 * A step that names the control that opens its section (`open`) has it pressed when the section does not show by
 * itself. While the card's words name another section (`near`) the card stands above that one. The control the words
 * ask the reader to press (`press`) carries the halo, and `pressed` says that it was pressed while this step was up.
 * `opened` is the panel the reader's last such press opened, on this step or another: its dock may still hold the card
 * when the reader comes back to the step. `bar` is the tour's own dock at the foot of a phone's screen: with no panel's
 * dock, the card is drawn there as a bar.
 */
export function StepHost({
  pos,
  bar = null,
  pressed = false,
  opened = null,
  onPressed,
  came = null,
  onAdvance,
}: {
  pos: TourPosition;
  bar?: HTMLElement | null;
  pressed?: boolean;
  opened?: OpenedByPress | null;
  onPressed?: (control: string) => void;
  /** What the last step's press was, and by whom, for this card's first line. */
  came?: string | null;
  /** Goes on to the next step after a press of the step's control (Next's or the reader's), saying what was pressed. */
  onAdvance?: (came: string) => void;
}) {
  const { tour, store, role, options } = useTourContext();
  // While the card is in a dock whose panel says what comes next there, its words and its press are the panel's, and
  // the step's own second line, which names the press that opened the panel, is left out.
  const offered = useTourDockElement();
  const dockWords = useTourDockWords();
  const own = stepForRole(pos.step, role, options.location);
  const step =
    offered && dockWords
      ? { ...own, say: dockWords.say, press: dockWords.press ?? own.press, next: undefined }
      : own;
  const reduced = usePrefersReducedMotion();
  // The press Next makes for the reader, while it is still to make: not once the card stands in the dock of the panel
  // the press opens (that panel is open), nor while the section that shows it made is on the page.
  const madeByDock = !!offered && !!step.nextPress?.opensDock;
  const nextPress = madeByDock ? undefined : step.nextPress;
  // The step's press is made once the reader made it while this step was up, and also, back on the step, while the card
  // stands in the dock of the panel a press of the step's control opened (Back from the next step with the release's
  // review still open). Another panel's dock says nothing of the press: that panel opened without it.
  const made = pressed || (!!opened && offered === opened.dock && !!step.press?.includes(opened.control));
  const turn = step.turn === true || (step.turn === 'press' && !made);
  const [doneNow, setDoneNow] = useState(false);
  const doneSel = nextPress?.done ?? '';
  useEffect(() => {
    if (!doneSel) return;
    const look = () => setDoneNow(isShown(document.querySelector<HTMLElement>(doneSel)));
    look();
    const timer = window.setInterval(look, PRESS_LOOK_MS);
    return () => window.clearInterval(timer);
  }, [doneSel]);
  const toPress = nextPress && !(doneSel && doneNow) ? nextPress : undefined;
  // A step that waits holds Next for a while only: then its forward button offers "Skip this step", so a read that
  // failed, or an answer that never comes, never holds the reader on the step.
  // Counted afresh each time the step starts to wait.
  const waits = !!step.wait;
  const [waitedOutOn, setWaitedOutOn] = useState<string | null>(null);
  const waitAtMost = options.waitAtMostMs;
  const stepId = pos.step.id;
  useEffect(() => {
    if (!waits || waitAtMost === undefined) return;
    const timer = window.setTimeout(() => setWaitedOutOn(stepId), waitAtMost);
    return () => {
      window.clearTimeout(timer);
      setWaitedOutOn(null);
    };
  }, [waits, waitAtMost, stepId]);
  const waitedOut = waits && waitedOutOn === stepId;
  const [flight, setFlight] = useState<Flight | null>(null);
  // Set once the press is made: the step goes on as soon as the page stands where the next step is.
  const [after, setAfter] = useState<string | null>(null);
  const cancelFlight = useRef<(() => void) | null>(null);
  useEffect(() => () => cancelFlight.current?.(), []);
  const goOnAfter = (cameLine: string) => setAfter((was) => was ?? cameLine);
  const [host, setHost] = useState<HTMLElement | null>(null);
  const [target, setTarget] = useState<HTMLElement | null>(null);
  const titleRef = useRef<HTMLHeadingElement | null>(null);
  // While a covering panel offers its dock (`offered`, above), the card moves into it; on a phone, else, into the
  // tour's own bar
  // Read by the landing on each of its ticks: whether the card is in the phone's bar, where the control it asks for
  // must show above the bar
  const inPhoneBar = useRef(false);
  useEffect(() => {
    inPhoneBar.current = !offered && !!bar;
  }, [offered, bar]);
  // A bubble stands beside what it names and rings it: the point inside the target where the step names one.
  const floating = pos.step.place === 'beside';
  const anchor = target && floating ? pointOf(target, pos.step.point) : target;
  const { ring, trying } = useStepMotion(anchor, step.tryIt?.action, reduced);
  // Read when the card is placed, not a reason to place it again
  const reducedNow = useRef(reduced);
  const tryNow = useRef(step.tryIt?.action);
  useEffect(() => {
    reducedNow.current = reduced;
    tryNow.current = step.tryIt?.action;
  }, [reduced, step.tryIt?.action]);

  // A page the step also stands on is where the person went from its page: opened there, the step stays.
  const standsHere = (location: string | undefined) =>
    location === undefined || location === pos.step.page || !!pos.step.alsoOn?.includes(location);
  // A step on the page the reader is already on leaves the page as it is: a step that follows another on the same page
  // never moves the reader off what the last one showed (the app's way to the page may lead elsewhere, to the first
  // shortage of a list rather than the one the reader has just decided).
  const go = useEffectEvent((to: string) => {
    if (options.location === to) return;
    if (!pos.step.alsoOn?.includes(options.location ?? '')) options.navigate?.(to);
  });
  useEffect(() => {
    if (pos.step.page) go(pos.step.page);
  }, [pos.step.page]);

  // The page learns what the step points at before the step looks for it, so a folded section can open for it
  useEffect(() => {
    tourTarget.set(pos.step.target);
    return () => tourTarget.set(null);
  }, [pos.step.target]);

  // Only once the page is the step's: until then the page before it, with its own sections, is still showing
  const arrived = !pos.step.page || standsHere(options.location);
  const waitMs = options.targetWaitMs;
  // The section the card stands above: the one its words name while they hold, else the step's own.
  const near = step.near;
  const placed = useRef<string | null>(null);
  // Whether, on this visit of the step, its section has shown or the tour has pressed the control that opens it.
  const openShown = useRef(false);
  // Counts the times the page took the card's place away with the section it stood before (a page drawn again once
  // its data arrives): each is a reason to place the card again.
  const [lost, setLost] = useState(0);
  useEffect(() => {
    const want = near ?? pos.step.target;
    if (!arrived || placed.current === want) return;
    placed.current = want;
    let cancelled = false;
    let made: HTMLElement | null = null;
    let watch: MutationObserver | null = null;
    void (async () => {
      let section = near ? await waitForTarget(near, Math.min(NEAR_WAIT_MS, waitMs)) : null;
      if (!section && pos.step.open) {
        // The page usually shows the section itself; when it does not, the tour presses the control that opens it.
        section = await waitForTarget(pos.step.target, Math.min(OPEN_AFTER_MS, waitMs));
        if (!section && !cancelled) {
          const opener = await waitForTarget(pos.step.open, waitMs);
          if (cancelled) return;
          // Pressed at most once per visit of the step, and not once the section has shown: a section the reader
          // closes stays closed, and the card stands by the control that opens it.
          if (openShown.current) section = opener;
          else {
            openShown.current = true;
            opener?.click();
          }
        }
      }
      section ??= await waitForTarget(pos.step.target, waitMs);
      // A step that invites a press sits just above its control, when the role still offers it
      const beside =
        section && tryNow.current && pos.step.nearTry
          ? await waitForTarget(pos.step.nearTry, Math.min(2000, waitMs))
          : null;
      const el = beside ?? section;
      if (cancelled) return;
      if (!el) {
        store.getState().skipMissing(pos.path);
        return;
      }
      if (!reducedNow.current) await new Promise((r) => window.setTimeout(r, SETTLE_BEFORE_SCROLL_MS));
      if (cancelled) return;
      // The page drew the section again while it settled: the card waits for the section as it is now.
      if (!el.isConnected) {
        placed.current = null;
        setLost((n) => n + 1);
        return;
      }
      made = document.createElement('div');
      made.className = pos.step.place === 'beside' ? 'kit-tour-host kit-tour-host-beside' : 'kit-tour-host';
      made.dataset.kitTourHost = 'true';
      if (beside) made.dataset.kitTourNear = 'true';
      el.insertAdjacentElement('beforebegin', made);
      if (section) openShown.current = true;
      setHost(made);
      setTarget(el);
      // The page may draw the section again (its loading line replaced by what it loaded) and take the card's place
      // with the old one: the card is then placed again before the section as it is now, while the step stands here.
      const host = made;
      watch = new MutationObserver(() => {
        if (host.isConnected || cancelled) return;
        watch?.disconnect();
        placed.current = null;
        setLost((n) => n + 1);
      });
      watch.observe(document.body, { childList: true, subtree: true });
    })();
    // Leaving the page ends the step's showing; coming back by hand does not show it again
    return () => {
      cancelled = true;
      watch?.disconnect();
      made?.remove();
      if (!made) placed.current = null;
      setHost(null);
      setTarget(null);
    };
  }, [
    arrived,
    pos.path,
    pos.step.target,
    pos.step.nearTry,
    pos.step.open,
    pos.step.place,
    near,
    waitMs,
    store,
    lost,
  ]);

  // The page is brought to the card once the card is drawn in its host, so the landing measures the card too (and
  // leaves the page alone when the card and its section already show).
  useLayoutEffect(() => {
    if (!host) return;
    if (floating) {
      if (anchor) bringIntoFreePart(anchor, reducedNow.current);
      return;
    }
    return landOn(host, reducedNow.current, () =>
      inPhoneBar.current ? document.querySelector<HTMLElement>('[data-kit-tour-try]') : null,
    );
  }, [host, floating, anchor]);

  // The control the card asks the reader to press carries the halo while it is on the page; a press of it is told. The
  // control Next presses is one of them: the reader's own press of it is the step's press, and the tour goes on.
  // A press the forward button alone makes is neither marked nor taken from the reader.
  const readersPress = toPress && !toPress.forwardOnly ? toPress : undefined;
  const pressKey = [...new Set([...(step.press ?? []), ...(readersPress?.control ?? [])])].join('\n');
  const told = useEffectEvent((control: string, el: Element | null) => {
    // The tour's own click, at the end of Next's press, is not the reader's.
    if (tourIsPressing()) return;
    onPressed?.(control);
    if (readersPress && readersPress.control.includes(control) && el instanceof HTMLElement) {
      cancelFlight.current?.();
      setFlight(null);
      goOnAfter(`You pressed ${readersPress.name}${readersPress.of?.(el) ?? ''}.`);
    }
  });
  useEffect(() => {
    if (!host || !pressKey) return;
    const selectors = pressKey.split('\n');
    let control: HTMLElement | null = null;
    // Whether the control could not be pressed when last looked at (Decide before a card is chosen).
    let off = false;
    // Where the boxes round the control stood scrolled when it was last brought into their view. While the reader has
    // not scrolled them since, it is brought into view again whenever it leaves it: a phone's sheet grows shorter
    // once the tour's bar stands under it, and would leave the control half under its foot.
    let shownAt = '';
    const scrolls = (el: HTMLElement) => {
      const tops: number[] = [];
      for (let box = el.parentElement; box && box !== document.body; box = box.parentElement)
        tops.push(box.scrollTop);
      return tops.join(',');
    };
    const keepWithin = (el: HTMLElement) => {
      showWithin(el);
      shownAt = scrolls(el);
    };
    // The press is told with the selector its control answers, so a step that names the same control knows it again.
    const onClick = (event: Event) => {
      const el = event.currentTarget;
      told(
        el instanceof Element ? (selectors.find((sel) => el.matches(sel)) ?? '') : '',
        el as Element | null,
      );
    };
    const leave = () => {
      if (!control) return;
      control.removeEventListener('click', onClick);
      delete control.dataset.kitTourTry;
      control = null;
    };
    const look = () => {
      const found =
        selectors.map((sel) => document.querySelector<HTMLElement>(sel)).find((el) => isShown(el)) ?? null;
      if (found === control) {
        // The moment it can be pressed (the reader's choice made it so), it is brought clear of the phone's bar or the
        // screen's foot, so the card never covers what it asks for.
        const nowOff = !!control?.matches(':disabled');
        if (control && off && !nowOff) keepAboveFoot(control, reducedNow.current);
        off = nowOff;
        if (control && scrolls(control) === shownAt) keepWithin(control);
        return;
      }
      leave();
      control = found;
      if (!control) return;
      off = control.matches(':disabled');
      control.dataset.kitTourTry = reducedNow.current ? 'rest' : 'true';
      control.addEventListener('click', onClick);
      showAcross(control);
      // In a form that scrolls alone (a dialog's, on a phone), the control is brought into the form's view.
      keepWithin(control);
    };
    look();
    const timer = window.setInterval(look, PRESS_LOOK_MS);
    return () => {
      window.clearInterval(timer);
      leave();
    };
  }, [host, pressKey]);

  // Where the next step stands: the tour goes on once the page is there, so the next step never moves the reader on
  // from where the press took them (the app's own way to a page may lead elsewhere).
  const nextStands = useEffectEvent((location: string | undefined) => {
    const route = store.getState().progress.route;
    const order = tour.order[route] ?? [];
    const following = stepAt(tour, order[order.indexOf(pos.path) + 1]);
    if (!following || !following.step.page || location === undefined) return true;
    return location === following.step.page || !!following.step.alsoOn?.includes(location);
  });
  const advance = useEffectEvent((line: string) => {
    if (onAdvance) onAdvance(line);
    else store.getState().next();
  });
  useEffect(() => {
    if (after === null) return;
    if (nextStands(options.location)) {
      advance(after);
      return;
    }
    const timer = window.setTimeout(() => advance(after), MOVE_WAIT_MS);
    return () => window.clearTimeout(timer);
  }, [after, options.location]);

  // Next with a press to make shows it first, then makes it; with none (or its control not on the page) it goes on.
  const onNext = () => {
    if (flight || after !== null) return;
    const control = toPress
      ? (toPress.control
          .map((sel) => document.querySelector<HTMLElement>(sel))
          .find((el) => isShown(el) && canPress(el, tour.writes)) ?? null)
      : null;
    if (!toPress || !control) {
      store.getState().next();
      return;
    }
    control.scrollIntoView?.({ block: 'nearest', inline: 'nearest' });
    const what = `${toPress.name}${toPress.of?.(control) ?? ''}`;
    const forward = document.querySelector('[data-kit-tour-card] [data-testid="kit-tour-forward"]');
    setFlight({
      from: forward ? middleOf(forward) : middleOf(control),
      to: middleOf(control),
      phase: reduced ? 'caption' : 'travel',
      what,
    });
    cancelFlight.current = schedulePress({
      reduced,
      onPhase: (phase) => setFlight((f) => (f ? { ...f, phase } : f)),
      press: () => {
        cancelFlight.current = null;
        setFlight(null);
        // Where the forward button read "Skip this step", the next card says the step was skipped and the tour made the
        // press, so it never names a Next the reader did not see.
        if (pressAsTour(control, tour.writes))
          goOnAfter(turn || waitedOut ? `Skipped: the tour pressed ${what}.` : `Next pressed ${what}.`);
      },
    });
  };
  // The card's second line: the press Next is making, said under reduced motion; once a waiting step has waited its
  // longest, what its forward button does now, in place of what it waits for; none once the press is made by the
  // opening of its panel; the made press's own words while its section shows.
  const nextLine =
    flight?.phase === 'caption'
      ? `Pressing ${flight.what}.`
      : waitedOut && step.next
        ? waitedOutLine(pos.last)
        : nextPress && !toPress
          ? nextPress.doneNext
          : madeByDock
            ? undefined
            : step.next;

  const dock = offered ?? bar;
  const docked = !!host && !!dock;
  const form = offered ? (offered.dataset.form === 'card' ? 'card' : 'bar') : bar ? 'bar' : 'card';
  // A bubble floats beside what it names unless a panel's dock or the phone's bar holds the card.
  const bubble = floating && !docked;
  const [container] = useState(bubbleContainer);
  const [spot, setSpot] = useState<Placed | null>(null);
  useLayoutEffect(() => {
    if (!host || !bubble || !container) return;
    document.body.insertAdjacentElement('afterbegin', container);
    return () => container.remove();
  }, [host, bubble, container]);
  // What the bubble stands beside carries a mark of it from the start (its ring follows after the card's entrance).
  useLayoutEffect(() => {
    if (!host || !bubble || !anchor) return;
    anchor.setAttribute('data-kit-tour-beside', 'true');
    return () => anchor.removeAttribute('data-kit-tour-beside');
  }, [host, bubble, anchor]);
  // A card in the flow, or pinned to the foot of the screen, is never taller than the screen under the header less the
  // room kept above and below it (tour.css), so its buttons are on the screen with it; measured again as the header
  // wraps or the window changes size.
  useLayoutEffect(() => {
    if (!host) return;
    const set = () => {
      const room = Math.max(BUBBLE_FLOOR_PX, Math.floor(freeBottom() - freeTop(host) - 2 * FLOW_ROOM_PX));
      if (host.style.getPropertyValue('--kit-tour-room') !== `${room}px`)
        host.style.setProperty('--kit-tour-room', `${room}px`);
    };
    set();
    const timer = window.setInterval(set, PLACE_LOOK_MS);
    window.addEventListener('resize', set);
    return () => {
      window.clearInterval(timer);
      window.removeEventListener('resize', set);
      host.style.removeProperty('--kit-tour-room');
    };
  }, [host]);
  // The bubble's place, measured again as the page scrolls (its boxes too), the window changes size, or the page moves
  // under it. A docked card in the form of a whole card (a window's) points at the window's first mark.
  const marksKey = pos.step.marks?.join('\n') ?? '';
  const pointsFromDock = docked && form === 'card' && !!marksKey;
  const measuring = !!host && !!anchor && (bubble || pointsFromDock);
  useLayoutEffect(() => {
    if (!measuring || !anchor) return;
    let frame = 0;
    const same = (a: Placed | null, b: Placed) =>
      !!a &&
      a.place?.x === b.place?.x &&
      a.place?.y === b.place?.y &&
      a.place?.side === b.place?.side &&
      a.place?.room === b.place?.room &&
      a.arrow?.side === b.arrow?.side &&
      Math.abs((a.arrow?.at ?? 0) - (b.arrow?.at ?? 0)) < 1;
    const show = (next: Placed) => setSpot((was) => (same(was, next) ? was : next));
    const measure = () => {
      frame = 0;
      if (!bubble) {
        const card = dock?.querySelector<HTMLElement>('[data-kit-tour-card]');
        const first = document.querySelector<HTMLElement>(tourSelector(marksKey.split('\n')[0]));
        if (!card || !first) return show({ place: null, arrow: null });
        const c = card.getBoundingClientRect();
        const f = first.getBoundingClientRect();
        if (f.left < c.right) return show({ place: null, arrow: null });
        const at = Math.max(20, Math.min(c.height - 20, f.top + f.height / 2 - c.top));
        return show({ place: null, arrow: { side: 'right', at } });
      }
      const card = container?.querySelector<HTMLElement>('[data-kit-tour-card]');
      if (!card || !anchor.isConnected) return;
      const top = freeTop(anchor);
      const view = { x: 0, y: top, w: document.documentElement.clientWidth, h: freeBottom() - top };
      const avoid = Array.from(document.querySelectorAll<HTMLElement>(`${KEEP_CLEAR}, [data-kit-tour-mark]`))
        .filter((el) => !el.contains(anchor) && !anchor.contains(el) && !(target && el.contains(target)))
        .map(boxOf);
      const place = choosePlace(boxOf(anchor), { w: card.offsetWidth, h: card.offsetHeight }, view, avoid);
      // A bubble taller than the free area of the screen is held to it, and its words scroll inside it (tour.css), so
      // its buttons never leave the screen; a floor keeps a few lines of words on a screen with almost no room.
      const room = Math.max(BUBBLE_FLOOR_PX, Math.floor(view.h - 2 * PLACE_MARGIN_PX));
      show({
        place: { x: Math.round(place.x), y: Math.round(place.y), side: place.side, room },
        arrow:
          place.side === 'over' || place.arrow === null
            ? null
            : { side: ARROW_EDGE[place.side], at: place.arrow },
      });
    };
    const soon = () => {
      if (!frame) frame = window.requestAnimationFrame(measure);
    };
    soon();
    const timer = window.setInterval(soon, PLACE_LOOK_MS);
    window.addEventListener('scroll', soon, { capture: true, passive: true });
    window.addEventListener('resize', soon);
    return () => {
      window.cancelAnimationFrame(frame);
      window.clearInterval(timer);
      window.removeEventListener('scroll', soon, { capture: true });
      window.removeEventListener('resize', soon);
    };
  }, [measuring, anchor, target, bubble, container, dock, marksKey]);
  const arrow = measuring ? (spot?.arrow ?? null) : null;
  const at = bubble ? spot?.place : null;
  useEffect(() => {
    if (!host) return;
    tourCard.set(true);
    return () => tourCard.set(false);
  }, [host]);

  // The card stays in reach while the page scrolls: once its place has gone off the screen, above or below, the card is
  // pinned to a corner of the screen (the one clear of the control it asks for) and its place keeps its room, so nothing
  // under it moves; back at its place, it stands there again. The same element moves, so the focus stays in it.
  useLayoutEffect(() => {
    if (!host || docked || floating) return;
    let frame = 0;
    const check = () => {
      frame = 0;
      pinWhenAway(host);
    };
    const soon = () => {
      if (!frame) frame = window.requestAnimationFrame(check);
    };
    check();
    window.addEventListener('scroll', soon, { passive: true });
    window.addEventListener('resize', soon);
    return () => {
      window.cancelAnimationFrame(frame);
      window.removeEventListener('scroll', soon);
      window.removeEventListener('resize', soon);
      unpin(host);
    };
  }, [host, docked, floating]);

  // The notch points at the section without reaching its ring: measured once the card is in its host, and again when
  // the window's size changes the room the page leaves between them
  useLayoutEffect(() => {
    if (!host || docked || floating) return;
    const clear = () => clearNotch(host);
    clear();
    window.addEventListener('resize', clear);
    return () => window.removeEventListener('resize', clear);
  }, [host, docked, floating]);

  useEffect(() => {
    if (!host) return;
    const timer = window.setTimeout(() => {
      if (titleRef.current) focusFrom(titleRef.current);
    }, 0);
    return () => window.clearTimeout(timer);
  }, [host]);

  if (!host) return null;
  const s = store.getState();
  const route = routeById(tour, s.progress.route);
  const line = stepLineOf(route, pos.n, pos.m);
  const card = (
    <TourCard
      pos={pos}
      // The second line names a press still to make: once the step's press is made, it is left out.
      step={{ ...step, next: step.turn === 'press' && made ? undefined : nextLine }}
      overline={line ?? `${route?.overline ?? route?.label ?? 'Tour'}: ${pos.chapter.title}`}
      counted={line !== null}
      ring={ring}
      docked={docked}
      form={docked ? form : 'card'}
      turn={turn}
      chapters={new Set((tour.order[s.progress.route] ?? []).map(chapterOf)).size}
      reduced={reduced}
      titleRef={titleRef}
      arrow={arrow}
      marks={pos.step.marks}
      onMark={(n) => showMark(pos.step.marks ?? [], n, reduced)}
      came={came}
      waiting={waits}
      waitedOut={waitedOut}
      inDialog={!!offered && docked && !!offered.closest('[aria-modal="true"]')}
      pressing={!!flight || after !== null}
      onNext={onNext}
      onBack={() => store.getState().back()}
      onExit={() => store.getState().exit()}
      onRestart={() => store.getState().restart()}
      onSkipChapter={() => store.getState().skipChapter()}
      onChapters={() => store.getState().openChapters()}
    />
  );
  return (
    <>
      {docked && dock
        ? createPortal(card, dock)
        : bubble
          ? container
            ? createPortal(
                // Unseen until first measured, yet focusable, so the focus goes to its title at once.
                <div
                  className="kit-tour-at"
                  data-side={at?.side}
                  style={{
                    left: at?.x ?? 0,
                    top: at?.y ?? 0,
                    opacity: at ? undefined : 0,
                    ['--kit-tour-room' as string]: at ? `${at.room}px` : undefined,
                  }}
                >
                  {card}
                </div>,
                container,
              )
            : null
          : host.isConnected
            ? createPortal(card, host)
            : null}
      {/* Marks only for words that number them: a state's words without "(1)" leave the sections unmarked. */}
      {pos.step.marks?.length && /\(\d\)/.test(step.say) ? <Marks names={pos.step.marks} /> : null}
      {options.dim && !docked && target ? <TourOverlay host={host} target={target} /> : null}
      {trying && !docked ? <TryItPointer control={trying.control} motion={trying.motion} /> : null}
      {flight && flight.phase !== 'caption' ? (
        <PressPointer from={flight.from} to={flight.to} phase={flight.phase} />
      ) : null}
    </>
  );
}
