import { useSyncExternalStore } from 'react';

/**
 * The tour's shared cells, for parts of the app that must know about the tour without importing it: a side panel
 * that covers the page (a help sheet, an assistant drawer) asks whether a step card is on the page, offers a dock the
 * card moves into while the panel is open (`TourDock`), and a page that folds a section away can open it while the
 * tour points at it. This module imports no tour code, so a page can read it and carry none of the tour.
 */

function cell<T>(initial: T) {
  let value = initial;
  const listeners = new Set<() => void>();
  return {
    get: (): T => value,
    set(next: T) {
      if (next === value) return;
      value = next;
      listeners.forEach((l) => l());
    },
    subscribe(listener: () => void) {
      listeners.add(listener);
      return () => {
        listeners.delete(listener);
      };
    },
  };
}

/** Whether a tour step's card is on the page now. */
export const tourCard = cell(false);

/** The dock an open panel offers the card, or null. */
export const tourDock = cell<HTMLElement | null>(null);

/**
 * What the card says and asks while it is in the dock, when the panel that offers it knows better than the step's own
 * words: a form's next press, say. Null leaves the step's words as they are.
 */
export interface DockWords {
  say: string;
  /** The control the words ask for, as CSS selectors tried in order; the first on the page carries the halo. */
  press?: string[];
}
export const tourDockWords = cell<DockWords | null>(null);

/** The section the open step points at (its `data-kit-tour` name), from the step's start until it ends. */
export const tourTarget = cell<string | null>(null);

export const useTourCardShown = () => useSyncExternalStore(tourCard.subscribe, tourCard.get, () => false);
export const useTourDockElement = () => useSyncExternalStore(tourDock.subscribe, tourDock.get, () => null);
export const useTourDockWords = () =>
  useSyncExternalStore(tourDockWords.subscribe, tourDockWords.get, () => null);
export const useTourTarget = () => useSyncExternalStore(tourTarget.subscribe, tourTarget.get, () => null);
