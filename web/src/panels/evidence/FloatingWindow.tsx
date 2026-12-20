import {
  useEffect,
  useId,
  useLayoutEffect,
  useRef,
  useState,
  type KeyboardEvent as KeyPress,
  type PointerEvent as PointerPress,
  type ReactNode,
} from 'react';
import { createPortal } from 'react-dom';
import { WHY_NOT_STEP } from '@/tour';
import { useTour, TourDock } from '@/kit/tour';
import { Hint } from '@/kit/components/Hint';
import { WindowClose } from '@/kit/components/WindowClose';
import { ActionIcon } from '@mantine/core';
import {
  IconAppWindow,
  IconArrowsDiagonal2,
  IconArrowsMove,
  IconChevronDown,
  IconMinus,
  IconX,
} from '@tabler/icons-react';
import type { BoardRow } from '@/api/types';
import { useOrderEvidence } from '@/api/hooks';
import * as W from './words';
import './window.css';

type Point = { x: number; y: number };
/** The window's place and size in the browser's window, in CSS pixels. */
export type Box = { x: number; y: number; w: number; h: number };

/** The room the window always keeps from each side of the browser's window. */
export const EDGE = 16;
/** The room it keeps when it opens, and the least size it opens at where the browser's window allows it. */
const OPEN_EDGE = 40;
export const OPEN_SIZE = { w: 1120, h: 820 };
/** On a larger screen it opens over most of the browser's window: this share of its width and of its height. */
const OPEN_SHARE = { w: 0.8, h: 0.85 };
/** The smallest the reader can make it, or the room there is where the browser's window is smaller. */
export const MIN_SIZE = { w: 480, h: 320 };
/** How far one arrow key moves or resizes it, and with Shift held. */
const STEP = 16;
const BIG_STEP = 64;
/** How long after the last arrow key the new size is said to a screen reader. */
const SAY_AFTER_MS = 600;
/** How long the title bar says which order the window showed before, once another order takes its place. */
export const REPLACED_MS = 6000;
/**
 * Beside the tour's second card, from 64em: the window opens at the right with its left edge here, and the card, a
 * bubble 340 px wide, stands 12 px to its left, so neither covers the other.
 */
export const TOUR_WINDOW_LEFT = 392;
export const TOUR_BUBBLE = { w: 340, gap: 12 };
/** The narrowest window (CSS pixels) that holds the window and the tour's card side by side: 64em. */
export const TOUR_SIDE_BY_SIDE = 1024;

/** Where the window stands while the tour's second card is beside it, in a browser's window `view` wide. */
export function tourWindowLeft(view: number, tourWidth: number): number {
  return view >= TOUR_SIDE_BY_SIDE ? Math.min(TOUR_WINDOW_LEFT, view - MIN_SIZE.w - 8) : view - tourWidth - 8;
}

/** One rule for opening, moving and resizing: inside the browser's window less EDGE a side, never under the least size. */
export function keepInside(box: Box, view: Point): Box {
  const room = { w: Math.max(0, view.x - 2 * EDGE), h: Math.max(0, view.y - 2 * EDGE) };
  const w = Math.round(Math.min(room.w, Math.max(Math.min(MIN_SIZE.w, room.w), box.w)));
  const h = Math.round(Math.min(room.h, Math.max(Math.min(MIN_SIZE.h, room.h), box.h)));
  return {
    x: Math.round(Math.min(view.x - EDGE - w, Math.max(EDGE, box.x))),
    y: Math.round(Math.min(view.y - EDGE - h, Math.max(EDGE, box.y))),
    w,
    h,
  };
}

/** Where the window opens: centred and over most of the screen, never nearer than OPEN_EDGE to a side. */
export function openingBox(view: Point): Box {
  const w = Math.min(view.x - 2 * OPEN_EDGE, Math.max(OPEN_SIZE.w, OPEN_SHARE.w * view.x));
  const h = Math.min(view.y - 2 * OPEN_EDGE, Math.max(OPEN_SIZE.h, OPEN_SHARE.h * view.y));
  return keepInside({ x: (view.x - w) / 2, y: (view.y - h) / 2, w, h }, view);
}

/** A new size from the grip at the bottom right corner: the top left corner stays where it is while there is room. */
export function resized(box: Box, w: number, h: number, view: Point): Box {
  return keepInside(
    {
      ...box,
      w: Math.min(w, view.x - EDGE - box.x),
      h: Math.min(h, view.y - EDGE - box.y),
    },
    view,
  );
}

// The place and size the reader gave the window, kept while the page is open, for every order it then shows.
let kept: Box | null = null;
/** Forgets that place and size, as a page opened anew does. */
export function forgetWindowPlace() {
  kept = null;
}

/** Whether an element is wholly inside the part of a scrolled box that is in sight. */
export function wholeIn(el: Element, box: Element): boolean {
  const at = el.getBoundingClientRect();
  const shown = box.getBoundingClientRect();
  return at.top >= shown.top && at.bottom <= shown.bottom;
}

/** Brings an element of a scrolled box into sight inside the box's own scroll, if it lies above or below it. */
function showIn(el: Element, box: HTMLElement) {
  if (!box.contains(el)) return;
  const shown = box.getBoundingClientRect();
  const at = el.getBoundingClientRect();
  if (at.top < shown.top) box.scrollTop -= shown.top - at.top;
  else if (at.bottom > shown.bottom) box.scrollTop += Math.min(at.top - shown.top, at.bottom - shown.bottom);
}

/** The controls a press of Tab moves between inside the window. */
const FOCUSABLE =
  'a[href], button:not([disabled]), input:not([disabled]), select:not([disabled]), textarea:not([disabled]), [tabindex]:not([tabindex="-1"])';

export function FloatingWindow({
  orderId,
  row,
  request,
  revealRow,
  children,
  onClose,
}: {
  orderId: string;
  row: BoardRow | null;
  request: number;
  revealRow(row: HTMLElement): void;
  children: ReactNode;
  onClose(): void;
}) {
  const touring = useTour((s) => s.phase === 'step' && s.progress.at === WHY_NOT_STEP);
  const root = useRef<HTMLDivElement>(null);
  const dialog = useRef<HTMLDivElement>(null);
  const handle = useRef<HTMLButtonElement>(null);
  const restore = useRef<HTMLButtonElement>(null);
  // The title bar's Minimise, where the focus goes on restoring when the heading is scrolled out of sight.
  const minimiser = useRef<HTMLButtonElement>(null);
  const content = useRef<HTMLDivElement>(null);
  // How far the content was scrolled as the window was minimised, for the order it showed: given back on restoring.
  // (A box that is not drawn loses its scroll in some browsers, so it is kept here rather than in the box.)
  const scrolled = useRef<{ orderId: string; top: number } | null>(null);
  // Set while the window is being restored: the restore itself puts the focus in sight, once the scroll is back.
  const restoring = useRef(false);
  // The window's close, for the listener on the whole document that outlives a render.
  const closeRef = useRef<() => void>(() => undefined);
  const origin = useRef<HTMLElement | null>(null);
  // Set as the window closes, so the focus it gives back to the page is not taken back into it.
  const leaving = useRef(false);
  // Where the focus goes back to: the row's control that opened the window, or the board's heading once that row has
  // gone (another tab, the calendar or a release took it off), never the page's body.
  const backTo = () =>
    origin.current?.isConnected
      ? origin.current
      : document.querySelector<HTMLElement>('[data-testid="board-heading"]');
  const drag = useRef<Point | null>(null);
  const resizing = useRef<{ x: number; y: number; box: Box } | null>(null);
  // The element holding the pointer while the window is moved or resized, and that pointer.
  const captured = useRef<{ el: Element; pointerId: number } | null>(null);
  const sayTimer = useRef<ReturnType<typeof setTimeout> | undefined>(undefined);
  const [size, setSize] = useState({ x: window.innerWidth, y: window.innerHeight });
  const [placed, setPlaced] = useState<Box | null>(kept);
  const [said, setSaid] = useState('');
  // In the tour the window and the card start below the page header, which is taller where its lines wrap.
  const [tourTop, setTourTop] = useState(120);
  const [small, setSmall] = useState(false);
  const nameId = useId();
  const evidence = useOrderEvidence(orderId);
  const facts = row ?? evidence.data?.order;
  const name = facts ? W.windowName(facts) : W.LOADING_EVIDENCE;
  const sheet = size.x < 900;
  // Where the tour draws its card as a bar at the foot of the screen (its own breakpoint, 48em).
  const phone = size.x < 768;
  // A true modal dialog over a faded page, except on a phone (a sheet) and beside the tour's card, where the page
  // stays usable; minimised, it is a tab and the page is the reader's again.
  const modal = !touring && !sheet && !small;
  const box = placed ? keepInside(placed, size) : openingBox(size);
  // The latest place and size, for the moves and the words said after the keys stop.
  const latest = useRef(box);
  useLayoutEffect(() => {
    latest.current = box;
  });
  const tourWidth = Math.min(Math.max(360, size.x - 420), size.x - 16);
  const tourLeft = tourWindowLeft(size.x, tourWidth);
  // From 64em the tour's card is a bubble just left of the window; narrower, it keeps the left column it had.
  const sideBySide = size.x >= TOUR_SIDE_BY_SIDE;
  // A ready or released order's answer is short: until the reader gives the window a size, it is only as tall as its
  // answer, with no empty frame under it.
  const fits = !placed && !!facts && (facts.state === 'ready' || facts.state === 'released');

  const give = (next: Box) => {
    kept = next;
    setPlaced(next);
  };
  // While a ready order's window is only as tall as its answer, a move or a resize starts from the height it is drawn
  // at, not from the most it may take, so the empty frame under the answer does not come back.
  const drawn = (from: Box): Box => {
    const h = fits ? root.current?.getBoundingClientRect().height : 0;
    return h ? { ...from, h: Math.round(h) } : from;
  };
  const move = (p: Point) => give(keepInside({ ...drawn(latest.current), x: p.x, y: p.y }, size));
  const say = () => {
    clearTimeout(sayTimer.current);
    sayTimer.current = setTimeout(
      () => setSaid(W.windowSize(latest.current.w, latest.current.h)),
      SAY_AFTER_MS,
    );
  };
  useEffect(() => () => clearTimeout(sayTimer.current), []);

  // The browser's window changes size or zoom: the window is brought back inside it.
  useLayoutEffect(() => {
    const resize = () => setSize({ x: window.innerWidth, y: window.innerHeight });
    window.addEventListener('resize', resize);
    return () => window.removeEventListener('resize', resize);
  }, []);
  const tab = facts ? W.restoreOrder(facts) : W.LOADING_EVIDENCE;
  // The order the window last showed by name, so that once another order takes its place the title bar can say which.
  const [shown, setShown] = useState<{ orderId: string; tab: string } | null>(null);
  const [replaced, setReplaced] = useState<{ tab: string } | null>(null);
  const [selection, setSelection] = useState({ orderId, request, touring });
  // A press opens the window a moment before the address moves to the pressed order, so it may first hold the order
  // selected before. The first change of order after it opens, with no new press, is that press landing: the order it
  // opened on was only passed through, not shown, and nothing was replaced.
  const [opening, setOpening] = useState(request > 0);
  if (selection.orderId !== orderId || selection.request !== request || selection.touring !== touring) {
    const passedThrough = opening && selection.request === request;
    if (selection.orderId !== orderId && shown?.orderId === selection.orderId && !passedThrough)
      setReplaced({ tab: shown.tab });
    setOpening(false);
    setSelection({ orderId, request, touring });
    setSmall(false);
  }
  if (facts && (shown?.orderId !== orderId || shown.tab !== tab)) setShown({ orderId, tab });
  useEffect(() => {
    if (!replaced) return;
    const t = setTimeout(() => setReplaced(null), REPLACED_MS);
    return () => clearTimeout(t);
  }, [replaced]);
  useLayoutEffect(() => {
    const findRow = () =>
      Array.from(document.querySelectorAll<HTMLElement>('[data-order-id]')).find(
        (el) => el.dataset.orderId === orderId,
      );
    let drawn = false;
    const place = () => {
      setTourTop(
        Math.max(120, (document.querySelector('.app-header')?.getBoundingClientRect().bottom ?? 0) + 8),
      );
      const row = findRow();
      drawn = !!row;
      // Another tab, the calendar or a release can take the row off the board.
      if (!row) {
        // Nothing to go back to on the board: closing puts the focus on the board's heading instead.
        origin.current = null;
        return;
      }
      origin.current =
        row.querySelector<HTMLElement>('[data-testid^="why-not-"]') ?? row.querySelector<HTMLElement>('a');
      // The row is brought into view behind the window, so it is in sight once the window is minimised or closed.
      if (!touring) revealRow(row);
    };
    // The board is watched while the window is open, for the row to be drawn, taken off and drawn again.
    const observer = new MutationObserver(() => {
      if (!drawn || !findRow()) place();
    });
    observer.observe(document.body, { childList: true, subtree: true });
    const frame = requestAnimationFrame(place);
    window.addEventListener('scroll', place, { passive: true });
    return () => {
      window.removeEventListener('scroll', place);
      cancelAnimationFrame(frame);
      observer.disconnect();
    };
  }, [orderId, request, size, revealRow, touring]);
  // The focus goes inside the window as it opens for an order, and whenever it becomes the modal dialog again (the tour
  // left while it was open).
  useLayoutEffect(() => {
    if (!request && !modal) return;
    if (small || restoring.current) return;
    const target =
      root.current?.querySelector<HTMLElement>('[data-testid="evidence-heading"]') ?? dialog.current;
    if (target && !root.current?.contains(document.activeElement)) target.focus({ preventScroll: true });
    else if (request) target?.focus({ preventScroll: true });
  }, [orderId, request, modal, small]);
  // While the window is the modal dialog, everything else on the page is inert: no press, focus or reading reaches it.
  // A layout effect, so that when a link inside the window opens another view, the page stops being inert before
  // that view puts the focus on its heading (it does so as it is drawn), and the focus is not lost to the page's body.
  useLayoutEffect(() => {
    if (!modal) return;
    const frame = root.current;
    const made: Element[] = [];
    for (const el of Array.from(document.body.children)) {
      if (el.hasAttribute('data-evidence-layer') || el.hasAttribute('inert') || el.tagName === 'SCRIPT')
        continue;
      el.setAttribute('inert', '');
      made.push(el);
    }
    // Focus sent to the page behind (a browser refuses it there; a script may not) comes back into the window.
    const pullBack = (event: FocusEvent) => {
      const to = event.target as Node | null;
      if (leaving.current || !to || !made.some((el) => el.contains(to))) return;
      (root.current?.querySelector<HTMLElement>('[data-testid="evidence-heading"]') ?? dialog.current)?.focus(
        {
          preventScroll: true,
        },
      );
    };
    document.addEventListener('focusin', pullBack);
    return () => {
      document.removeEventListener('focusin', pullBack);
      made.forEach((el) => el.removeAttribute('inert'));
      // Closing goes to the board's address, and the window leaves once the page has followed it, which can be
      // a frame or more after the close: until then the page is inert and refuses the focus. So the focus goes back
      // here too, the moment the page can take it, unless the reader has already put it somewhere on the page.
      if (!leaving.current) return;
      const at = document.activeElement;
      if (!at || at === document.body || at === document.documentElement || frame?.contains(at))
        backTo()?.focus({ preventScroll: true });
    };
  }, [modal]);
  // When what the window shows changes (Lots passed over, Back to the order, another ingredient's lots), the control
  // that held the focus may be taken away with it. The focus then goes to the window's heading, or to the window
  // itself, never to the page's body, so Escape and Tab go on working inside the window, whatever its content.
  useLayoutEffect(() => {
    const frame = root.current;
    if (!frame || small) return;
    const inside = (el: Element | null) => !!el && frame.contains(el);
    let held: Element | null = inside(document.activeElement) ? document.activeElement : null;
    const lost = (el: Element) =>
      !el.isConnected ||
      !!el.closest('[hidden]') ||
      (el as HTMLButtonElement).disabled === true ||
      !inside(el);
    const nowhere = () =>
      !document.activeElement ||
      document.activeElement === document.body ||
      document.activeElement === document.documentElement;
    const onFocusIn = (event: FocusEvent) => {
      held = inside(event.target as Element) ? (event.target as Element) : null;
    };
    // The focus left the window for nothing (a press on an empty part of the page beside a sheet): the window lets
    // it go. Taken away with its control, it is kept, and given back below.
    const onFocusOut = (event: FocusEvent) => {
      const from = event.target as Element;
      if (event.relatedTarget || !inside(from)) return;
      queueMicrotask(() => {
        if (held === from && !lost(from)) held = null;
      });
    };
    const keep = () => {
      if (!held || !lost(held) || !nowhere()) return;
      held = null;
      const target = frame.querySelector<HTMLElement>('[data-testid="evidence-heading"]') ?? dialog.current;
      target?.focus({ preventScroll: true });
      if (target && content.current) showIn(target, content.current);
    };
    const observer = new MutationObserver(keep);
    observer.observe(frame, {
      childList: true,
      subtree: true,
      attributes: true,
      attributeFilter: ['hidden', 'disabled'],
    });
    document.addEventListener('focusin', onFocusIn);
    frame.addEventListener('focusout', onFocusOut);
    return () => {
      observer.disconnect();
      document.removeEventListener('focusin', onFocusIn);
      frame.removeEventListener('focusout', onFocusOut);
    };
  }, [small]);
  // Escape closes the modal window even while the focus is nowhere (on the page's body behind it).
  useEffect(() => {
    if (!modal) return;
    const onKey = (event: KeyboardEvent) => {
      if (event.key !== 'Escape' || event.defaultPrevented) return;
      const at = document.activeElement;
      if (at && at !== document.body && at !== document.documentElement) return;
      event.preventDefault();
      closeRef.current();
    };
    document.addEventListener('keydown', onKey);
    return () => document.removeEventListener('keydown', onKey);
  }, [modal]);
  // On restoring, the content is scrolled where the reader left it.
  useLayoutEffect(() => {
    const kept = scrolled.current;
    if (small || !kept || !content.current) return;
    scrolled.current = null;
    if (kept.orderId === orderId) content.current.scrollTop = kept.top;
  }, [small, orderId]);
  // While it is a tab, the page keeps room under its foot so the tab never has to stay over the last rows.
  useEffect(() => {
    if (!small) return;
    document.documentElement.classList.add('evidence-tab-shown');
    return () => document.documentElement.classList.remove('evidence-tab-shown');
  }, [small]);
  useLayoutEffect(() => {
    const switchFocus = (event: KeyboardEvent) => {
      if (event.key !== 'F6' || modal || !document.activeElement?.closest('.app-board')) return;
      event.preventDefault();
      if (small) restore.current?.focus();
      else (handle.current ?? root.current?.querySelector<HTMLElement>('button'))?.focus();
    };
    document.addEventListener('keydown', switchFocus);
    return () => document.removeEventListener('keydown', switchFocus);
  }, [small, modal]);
  const close = () => {
    const back = backTo();
    leaving.current = true;
    onClose();
    // The page behind is made usable again before the focus goes back to it.
    requestAnimationFrame(() => back?.focus({ preventScroll: true }));
    back?.focus({ preventScroll: true });
  };
  useLayoutEffect(() => {
    closeRef.current = close;
  });
  const minimise = () => {
    if (content.current) scrolled.current = { orderId, top: content.current.scrollTop };
    setSmall(true);
    requestAnimationFrame(() => restore.current?.focus());
  };
  // Restored, the window is where the reader left it, scrolled as it was; the focus goes to its heading where the
  // heading is in sight, and otherwise to its Minimise, at the top of the window, never to something out of view.
  const bringBack = () => {
    restoring.current = true;
    setSmall(false);
    requestAnimationFrame(() => {
      restoring.current = false;
      const heading = root.current?.querySelector<HTMLElement>('[data-testid="evidence-heading"]');
      const target =
        heading && content.current && wholeIn(heading, content.current)
          ? heading
          : (minimiser.current ??
            handle.current ??
            root.current?.querySelector<HTMLElement>('.evidence-window-head button'));
      target?.focus({ preventScroll: true });
    });
  };
  // Tab from the window's last control goes to its first, and Shift+Tab from its first to its last, while it is the
  // modal dialog.
  const keepFocusInside = (event: KeyPress) => {
    const items = Array.from(dialog.current?.querySelectorAll<HTMLElement>(FOCUSABLE) ?? []).filter(
      (el) => !el.closest('[hidden]'),
    );
    if (!items.length) return;
    const first = items[0];
    const last = items[items.length - 1];
    const now = document.activeElement;
    if (event.shiftKey && (now === first || now === dialog.current)) {
      event.preventDefault();
      last.focus();
    } else if (!event.shiftKey && now === last) {
      event.preventDefault();
      first.focus();
    }
  };
  const capture = (el: Element, pointerId: number) => {
    el.setPointerCapture?.(pointerId);
    captured.current = { el, pointerId };
  };
  const endDrag = () => {
    if (!drag.current) return;
    drag.current = null;
    captured.current = null;
    document.documentElement.classList.remove('evidence-dragging');
  };
  const endResize = () => {
    if (!resizing.current) return;
    resizing.current = null;
    captured.current = null;
    document.documentElement.classList.remove('evidence-dragging');
    say();
  };
  // A move or a resize under way when the window closes, is minimised or stops being the modal dialog (its grip and
  // move control are then gone, and with them the events that would end it) ends here: nothing is left holding the
  // pointer, and the page's text can be selected again.
  useEffect(
    () => () => {
      if (!drag.current && !resizing.current) return;
      drag.current = null;
      resizing.current = null;
      const held = captured.current;
      captured.current = null;
      try {
        if (held?.el.hasPointerCapture?.(held.pointerId)) held.el.releasePointerCapture(held.pointerId);
      } catch {
        // The element has already left the page, and its capture with it.
      }
      document.documentElement.classList.remove('evidence-dragging');
    },
    [modal, small, sheet],
  );
  // The window is moved by its title bar as well as by its move control, wherever it is not a button.
  const movable = !small && !sheet && !touring;
  const startDrag = (event: PointerPress<HTMLElement>, el: Element) => {
    event.preventDefault();
    drag.current = { x: event.clientX - box.x, y: event.clientY - box.y };
    capture(el, event.pointerId);
    document.documentElement.classList.add('evidence-dragging');
  };
  const onTitleBar = (event: PointerPress<HTMLElement>) => !(event.target as Element).closest('button');
  const style = small
    ? undefined
    : sheet
      ? undefined
      : touring
        ? {
            left: tourLeft,
            width: size.x - tourLeft - 8,
            top: tourTop,
            height: size.y - tourTop - 16,
          }
        : fits
          ? { left: box.x, top: box.y, width: box.w, maxHeight: box.h }
          : { left: box.x, top: box.y, width: box.w, height: box.h };
  return createPortal(
    <>
      {modal && (
        // The faded page: a press on it does nothing, and the focus stays where it is.
        <div
          className="evidence-scrim"
          data-evidence-layer=""
          data-testid="evidence-scrim"
          aria-hidden
          onMouseDown={(event) => event.preventDefault()}
        />
      )}
      <div
        ref={root}
        data-evidence-layer=""
        className={`evidence-window${sheet ? ' evidence-sheet' : ''}${small ? ' evidence-minimised' : ''}${modal ? ' evidence-modal' : ''}`}
        style={style}
        onKeyDownCapture={(event) => {
          // On the window's own controls (the title bar and the grip) Escape closes the window at the first press:
          // their tooltips would otherwise take it first, and only the second press would close the window.
          // Beside the tour's card it minimises, as Escape does anywhere in the window then.
          if (event.key !== 'Escape' || small) return;
          const from = event.target as Element;
          if (!from.closest('.evidence-window-head, .evidence-grip')) return;
          event.stopPropagation();
          if (touring) minimise();
          else close();
        }}
        onKeyDown={(event) => {
          // Escape on the tour's card is the card's own: it ends the tour, and the window stays open.
          if (event.key === 'Escape' && !(event.target as Element).closest('[data-kit-tour-card]')) {
            event.stopPropagation();
            // A minimised window stays minimised: only its own Close takes it away. Beside the tour's card, Escape
            // minimises, so the card keeps its place in the window.
            if (small) return;
            if (touring) minimise();
            else close();
          }
          if (event.key === 'Tab' && modal) keepFocusInside(event);
          if (!small && event.altKey && event.key.toLowerCase() === 'm') {
            event.preventDefault();
            minimise();
          }
          if (event.key === 'F6' && !modal) {
            event.preventDefault();
            event.stopPropagation();
            backTo()?.focus();
          }
        }}
      >
        {small && (
          <div className="evidence-tab" data-testid="evidence-tab">
            <button ref={restore} type="button" className="evidence-restore" onClick={bringBack}>
              <IconAppWindow size={20} aria-hidden className="evidence-restore-icon" />
              <span className="evidence-restore-words">
                <span className="evidence-restore-what">{W.restoreWhat(facts?.state)}</span>{' '}
                <span className="evidence-restore-order">{tab}</span>
              </span>
            </button>
            <button type="button" className="evidence-tab-close" aria-label={W.WINDOW_CLOSE} onClick={close}>
              <IconX size={16} aria-hidden />
            </button>
          </div>
        )}
        <div
          ref={dialog}
          role={small ? undefined : 'dialog'}
          aria-modal={small ? undefined : modal ? 'true' : 'false'}
          aria-labelledby={small ? undefined : nameId}
          tabIndex={small ? undefined : -1}
          className="evidence-dialog"
        >
          {touring && (
            <div
              className="evidence-tour"
              style={
                sheet
                  ? undefined
                  : {
                      top: tourTop,
                      maxHeight: `calc(100dvh - ${tourTop + 16}px)`,
                      ...(sideBySide
                        ? {
                            left: tourLeft - TOUR_BUBBLE.gap - TOUR_BUBBLE.w,
                            width: TOUR_BUBBLE.w,
                            overflow: 'visible',
                          }
                        : null),
                    }
              }
            >
              {small && <p>{W.WINDOW_MINIMISED}</p>}
              {/* Beside the window the whole card; over a sheet the short bar. On a phone the tour draws its own bar
                  at the foot of the screen, and the sheet stands above it. */}
              {phone ? null : <TourDock form={sheet ? 'bar' : 'card'} />}
            </div>
          )}

          <div
            className={`evidence-window-head${movable ? ' evidence-window-head-movable' : ''}`}
            hidden={small}
            data-testid="evidence-title-bar"
            onPointerDown={(event) => {
              if (!movable || event.button !== 0 || !onTitleBar(event)) return;
              startDrag(event, event.currentTarget);
            }}
            onPointerMove={(event) => {
              if (drag.current && onTitleBar(event))
                move({ x: event.clientX - drag.current.x, y: event.clientY - drag.current.y });
            }}
            onPointerUp={(event) => {
              if (onTitleBar(event)) endDrag();
            }}
            onPointerCancel={(event) => {
              if (onTitleBar(event)) endDrag();
            }}
            onLostPointerCapture={(event) => {
              if (onTitleBar(event)) endDrag();
            }}
          >
            <span className="evidence-window-name" id={nameId}>
              {facts ? (
                <>
                  <span className="evidence-window-store">{facts.customerName}</span>
                  <span className="evidence-window-place">{name.slice(facts.customerName.length)}</span>
                </>
              ) : (
                name
              )}
            </span>
            <span role="status" className="evidence-replaced" data-testid="evidence-replaced">
              {replaced ? W.replacedOrder(replaced.tab) : ''}
            </span>
            {sheet ? (
              <ActionIcon variant="default" ref={minimiser} aria-label={W.WINDOW_MINIMISE} onClick={minimise}>
                <IconChevronDown size={18} aria-hidden />
              </ActionIcon>
            ) : (
              <Hint label={W.WINDOW_MOVE_HINT}>
                <ActionIcon
                  variant="default"
                  ref={handle}
                  className="evidence-move"
                  aria-label={W.WINDOW_MOVE}
                  onPointerDown={(event) => {
                    if (event.button !== 0) return;
                    startDrag(event, event.currentTarget);
                  }}
                  onPointerMove={(event) => {
                    if (drag.current)
                      move({ x: event.clientX - drag.current.x, y: event.clientY - drag.current.y });
                  }}
                  onPointerUp={() => endDrag()}
                  onPointerCancel={() => endDrag()}
                  onLostPointerCapture={() => endDrag()}
                  onKeyDown={(event) => {
                    if (!event.altKey || !event.key.startsWith('Arrow')) return;
                    event.preventDefault();
                    const step = event.shiftKey ? BIG_STEP : STEP;
                    move({
                      x: box.x + (event.key === 'ArrowRight' ? step : event.key === 'ArrowLeft' ? -step : 0),
                      y: box.y + (event.key === 'ArrowDown' ? step : event.key === 'ArrowUp' ? -step : 0),
                    });
                  }}
                >
                  <IconArrowsMove size={18} aria-hidden />
                </ActionIcon>
              </Hint>
            )}
            {!sheet && (
              <Hint label={W.WINDOW_MINIMISE_HINT}>
                <ActionIcon
                  variant="default"
                  ref={minimiser}
                  onClick={minimise}
                  aria-label={W.WINDOW_MINIMISE}
                >
                  <IconMinus size={18} aria-hidden />
                </ActionIcon>
              </Hint>
            )}
            <Hint label={W.WINDOW_CLOSE} describes={false}>
              <WindowClose onClick={close} label={W.WINDOW_CLOSE} className="evidence-close" />
            </Hint>
          </div>
          <div ref={content} className="evidence-window-content" hidden={small}>
            {children}
          </div>
          {modal && (
            <Hint label={W.WINDOW_RESIZE_HINT}>
              <button
                type="button"
                className="evidence-grip"
                aria-label={W.WINDOW_RESIZE}
                data-testid="evidence-grip"
                onPointerDown={(event) => {
                  if (event.button !== 0) return;
                  // No text is selected while the size changes, and the drag goes on outside the grip.
                  event.preventDefault();
                  resizing.current = { x: event.clientX, y: event.clientY, box: drawn(box) };
                  capture(event.currentTarget, event.pointerId);
                  document.documentElement.classList.add('evidence-dragging');
                }}
                onPointerMove={(event) => {
                  const start = resizing.current;
                  if (!start) return;
                  give(
                    resized(
                      start.box,
                      start.box.w + event.clientX - start.x,
                      start.box.h + event.clientY - start.y,
                      size,
                    ),
                  );
                }}
                onPointerUp={() => endResize()}
                onPointerCancel={() => endResize()}
                onLostPointerCapture={() => endResize()}
                onKeyDown={(event) => {
                  if (event.altKey || !event.key.startsWith('Arrow')) return;
                  event.preventDefault();
                  const step = event.shiftKey ? BIG_STEP : STEP;
                  const dw = event.key === 'ArrowRight' ? step : event.key === 'ArrowLeft' ? -step : 0;
                  const dh = event.key === 'ArrowDown' ? step : event.key === 'ArrowUp' ? -step : 0;
                  const from = drawn(box);
                  give(resized(from, from.w + dw, from.h + dh, size));
                  say();
                }}
              >
                <IconArrowsDiagonal2 size={14} aria-hidden />
              </button>
            </Hint>
          )}
          <span role="status" className="evidence-said">
            {said}
          </span>
        </div>
      </div>
    </>,
    document.body,
  );
}
