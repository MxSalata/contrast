import { Modal, VisuallyHidden } from '@mantine/core';
import { useMediaQuery } from '@mantine/hooks';
import { usePrefersReducedMotion } from '@/kit/theme';
import { useEffect, useLayoutEffect, useMemo, useRef, useState, type ReactNode } from 'react';
import { TourContext, useTour, useTourContext, type TourContextValue } from './context';
import { positionOf, welcomeDue, type TourPosition } from './controller';
import { tourDock, useTourDockElement } from './dock';
import { focusFrom, pageHeading, TARGET_WAIT_MS, WAIT_AT_MOST_MS } from './reveal';
import { StepHost } from './StepHost';
import { createTourStorage, tourKey } from './storage';
import { createTourStore, type TourPhase } from './store';
import { Chapters, Finish, Welcome } from './TourDialogs';
import { routeById, stepAt, stepForRole, stepLineOf, type Tour } from './types';
import './tour.css';

export interface TourProviderProps {
  /** The tour, from `defineTour`. */
  tour: Tour;
  /** The reader's role: a step's `forRole[role]` words replace its own. */
  role?: string;
  /** Where the progress is kept on the device; default `tourKey()`, which derives from APP_SLUG. */
  storageKey?: string;
  /** How long a step waits for its section before it is skipped. Default 10 s. */
  targetWaitMs?: number;
  /** How long a step that waits holds Next before its forward button offers "Skip this step". Default 15 s. */
  waitAtMostMs?: number;
  /** The welcome dialog's title. */
  welcomeTitle: string;
  /** The welcome's words: what the app does, in a sentence or two. */
  welcomeIntro?: ReactNode;
  /** Opens the welcome by itself on a first visit (not once started, dismissed or put off). Default true. */
  autoWelcome?: boolean;
  /** Starts this route at once on mount (an address that asks for the tour), with no welcome in the way. */
  start?: string;
  /** Draws the reveal overlay's veil round each step. Default false. */
  dim?: boolean;
  /** Called with a step's `page`, for a tour that spans pages (a router's navigate). */
  navigate?: (to: string) => void;
  /** The current page, for a tour that spans pages (a router's pathname plus search). */
  location?: string;
  /** More buttons on the finish card. */
  finishActions?: ReactNode;
  children?: ReactNode;
}

/**
 * The tour for a part of the app: give it the chapters (a `Tour`), the reader's role and the storage key, and render
 * the app inside it. It draws the welcome, each step's card before its section, the chapter picker and the finish
 * card, and announces each step politely. `TourMenu` (anywhere inside) starts, resumes and restarts it. One store per
 * provider: the tour and the storage key are read once, on mount.
 */
export function TourProvider({
  tour,
  role,
  storageKey,
  targetWaitMs = TARGET_WAIT_MS,
  waitAtMostMs = WAIT_AT_MOST_MS,
  welcomeTitle,
  welcomeIntro,
  autoWelcome = true,
  start,
  dim = false,
  navigate,
  location,
  finishActions,
  children,
}: TourProviderProps) {
  const [store] = useState(() => createTourStore(tour, createTourStorage(storageKey ?? tourKey())));
  const value = useMemo<TourContextValue>(
    () => ({
      tour,
      store,
      role,
      options: {
        targetWaitMs,
        waitAtMostMs,
        navigate,
        location,
        dim,
        welcomeTitle,
        welcomeIntro,
        finishActions,
      },
    }),
    [
      tour,
      store,
      role,
      targetWaitMs,
      waitAtMostMs,
      navigate,
      location,
      dim,
      welcomeTitle,
      welcomeIntro,
      finishActions,
    ],
  );
  return (
    <TourContext.Provider value={value}>
      {children}
      <TourLayer autoWelcome={autoWelcome} start={start} />
    </TourContext.Provider>
  );
}

const sentence = (s: string) => s.charAt(0).toLowerCase() + s.slice(1);

/** One polite announcement per step change, short: the step, never the page's content. */
function useAnnouncement(
  phase: TourPhase,
  pos: TourPosition | undefined,
  skipped: string | null,
  came: string | null,
) {
  const { tour, role, store } = useTourContext();
  const [message, setMessage] = useState('');
  // What the last step's press was is said first, when the card says it.
  const key = pos ? `${pos.path}\n${came ?? ''}` : '';
  const [before, setBefore] = useState({ phase, key });
  if (before.phase !== phase || before.key !== key) {
    setBefore({ phase, key });
    const missed = skipped ? stepAt(tour, skipped) : undefined;
    const skippedNote = missed
      ? `${stepForRole(missed.step, role).title} is not on the page, so it was skipped. `
      : '';
    const line = pos ? stepLineOf(routeById(tour, store.getState().progress.route), pos.n, pos.m) : null;
    if (phase === 'step' && pos)
      setMessage(
        `${skippedNote}${came ? `${came} ` : ''}${line ?? `Step ${pos.n} of ${pos.m}, ${sentence(pos.chapter.title)}`}. ${stepForRole(pos.step, role).title}.`,
      );
    else if (phase === 'finished') setMessage(`${skippedNote}That is the tour.`);
    else if (phase === 'closed' && before.phase === 'step')
      setMessage('The tour is closed. The Tour menu resumes it.');
  }
  return message;
}

/** The property the page reads the height of the tour's bar from, and the attribute that says the bar is up. */
export const BAR_HEIGHT = '--kit-tour-bar-h';
export const BAR_ATTR = 'data-kit-tour-bar';

/**
 * The tour's own dock on a phone: a bar fixed at the foot of the screen, where the step's card is drawn small, so the
 * section it is about shows in the room above it. The page learns the bar's height (`--kit-tour-bar-h`) and keeps that
 * much room at its foot, so its last section can still be scrolled clear of the bar.
 */
function PhoneBar({ onElement }: { onElement(el: HTMLElement | null): void }) {
  const ref = useRef<HTMLDivElement | null>(null);
  useLayoutEffect(() => {
    const el = ref.current;
    if (!el) return;
    onElement(el);
    const root = document.documentElement;
    const tell = () =>
      root.style.setProperty(BAR_HEIGHT, `${Math.ceil(el.getBoundingClientRect().height)}px`);
    root.setAttribute(BAR_ATTR, 'true');
    tell();
    const watch = typeof ResizeObserver === 'undefined' ? null : new ResizeObserver(tell);
    watch?.observe(el);
    return () => {
      watch?.disconnect();
      root.removeAttribute(BAR_ATTR);
      root.style.removeProperty(BAR_HEIGHT);
      onElement(null);
    };
  }, [onElement]);
  return <div ref={ref} className="kit-tour-phone-bar" data-testid="kit-tour-phone-bar" />;
}

/** A press of a control a step asked for, and the dock of the panel it opened once one is offered. */
interface LastPress {
  path: string;
  control: string;
  before: HTMLElement | null;
  dock: HTMLElement | null;
}

function TourLayer({ autoWelcome, start }: { autoWelcome: boolean; start?: string }) {
  const { tour, store, options } = useTourContext();
  const phase = useTour((s) => s.phase);
  const progress = useTour((s) => s.progress);
  const openedAt = useTour((s) => s.openedAt);
  const skipped = useTour((s) => s.skipped);
  const phone = useMediaQuery('(max-width: 47.99em)', false);
  const reduced = usePrefersReducedMotion();
  const pos = positionOf(tour, progress);
  // What the last step's press was ("Next pressed ...", "You pressed ..."), for the step it led to. It goes once the
  // reader stands on another step.
  const [came, setCame] = useState<{ path: string; text: string } | null>(null);
  const cameHere = came && phase === 'step' && came.path === pos?.path ? came.text : null;
  const [cameAt, setCameAt] = useState(pos?.path);
  if (cameAt !== pos?.path) {
    setCameAt(pos?.path);
    if (came && came.path !== pos?.path) setCame(null);
  }
  const message = useAnnouncement(phase, pos, skipped, cameHere);
  const [bar, setBar] = useState<HTMLElement | null>(null);
  // The step whose asked-for control the reader pressed: it holds while that step is the one in hand.
  const [pressedAt, setPressedAt] = useState<string | null>(null);
  if (pressedAt !== null && pressedAt !== pos?.path) setPressedAt(null);
  // The reader's last press of an asked-for control: the step it was made on, the control as that step named it, the
  // dock offered at that moment, and the next dock offered while that step is still in hand, which is the one the panel
  // the press opened offers. It outlasts the step, so a reader who comes back to a step that asks for the same control,
  // with that panel still open, is not asked for the press again.
  const offered = useTourDockElement();
  const [lastPress, setLastPress] = useState<LastPress | null>(null);
  if (lastPress && !lastPress.dock && offered && offered !== lastPress.before && lastPress.path === pos?.path)
    setLastPress({ ...lastPress, dock: offered });

  // On mount: the route an address asked for, or on a first visit the welcome by itself
  const begun = useRef(false);
  useEffect(() => {
    if (begun.current) return;
    begun.current = true;
    const s = store.getState();
    if (s.phase !== 'closed') return;
    if (start && start in tour.order) s.begin(start);
    else if (autoWelcome && !s.snoozed && welcomeDue(s.progress)) s.openWelcome();
  }, [store, tour, start, autoWelcome]);

  // Focus goes back where the reader was when a dialog or the tour closes
  const opener = useRef<HTMLElement | null>(null);
  const previous = useRef(phase);
  useEffect(() => {
    const was = previous.current;
    previous.current = phase;
    if (phase !== 'closed' && was === 'closed')
      opener.current = document.activeElement instanceof HTMLElement ? document.activeElement : null;
    if (phase === 'closed' && was !== 'closed') {
      const back = opener.current?.isConnected ? opener.current : pageHeading();
      opener.current = null;
      if (back) window.setTimeout(() => focusFrom(back), 0);
    }
  }, [phase]);

  const exit = () => store.getState().exit();
  const modal = {
    onClose: exit,
    // Focus goes back by hand: where the reader was, or into the step's card
    returnFocus: false,
    // Closing is at once: no half-faded layer for a screenshot or a first click to meet
    transitionProps: reduced ? { duration: 0 } : { exitDuration: 0 },
    closeButtonProps: { 'aria-label': 'Exit tour' },
    fullScreen: phone,
    centered: true,
  };
  return (
    <>
      <VisuallyHidden aria-live="polite" data-kit-tour-announcer>
        {message}
      </VisuallyHidden>
      <Modal {...modal} size="xl" opened={phase === 'welcome'} title={options.welcomeTitle}>
        {phase === 'welcome' ? <Welcome /> : null}
      </Modal>
      <Modal {...modal} size="lg" opened={phase === 'chapters'} title="Choose a chapter">
        {phase === 'chapters' ? <Chapters /> : null}
      </Modal>
      {/* Keyed by the step and the moment it opened: opening it again plays its movements again */}
      {phase === 'step' && pos ? (
        <StepHost
          key={`${pos.path}:${openedAt}`}
          pos={pos}
          bar={phone ? bar : null}
          pressed={pressedAt === pos.path}
          opened={lastPress?.dock ? { control: lastPress.control, dock: lastPress.dock } : null}
          onPressed={(control) => {
            setPressedAt(pos.path);
            setLastPress({ path: pos.path, control, before: tourDock.get(), dock: null });
          }}
          came={cameHere}
          onAdvance={(text) => {
            const order = tour.order[progress.route] ?? [];
            const following = order[order.indexOf(pos.path) + 1];
            if (following) setCame({ path: following, text });
            store.getState().next();
          }}
        />
      ) : null}
      {phase === 'step' && pos && phone ? <PhoneBar onElement={setBar} /> : null}
      {phase === 'finished' ? <Finish /> : null}
    </>
  );
}
