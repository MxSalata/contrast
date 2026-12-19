import { createContext, useContext, type ReactNode } from 'react';
import { useStore } from 'zustand';
import type { TourState, TourStore } from './store';
import type { Tour } from './types';

/** What the tour's parts read from the provider: the tour, its store, the reader's role and the options. */
export interface TourOptions {
  /** How long a step waits for its `data-kit-tour` target before it is skipped. */
  targetWaitMs: number;
  /** How long a step that waits holds Next before its forward button offers "Skip this step". */
  waitAtMostMs?: number;
  /** Called with a step's `page` as the step opens, for a tour that spans pages. */
  navigate?: (to: string) => void;
  /** The current page, compared with a step's `page`: the step looks for its target only once they match. */
  location?: string;
  /** Draw the reveal overlay's veil over the page outside the card and its section. */
  dim: boolean;
  /** The welcome's title and words. */
  welcomeTitle: string;
  welcomeIntro?: ReactNode;
  /** More buttons on the finish card, after Explore on my own and Choose a chapter. */
  finishActions?: ReactNode;
}

export interface TourContextValue {
  tour: Tour;
  store: TourStore;
  role?: string;
  options: TourOptions;
}

export const TourContext = createContext<TourContextValue | null>(null);

export function useTourContext(): TourContextValue {
  const value = useContext(TourContext);
  if (!value) throw new Error('A tour part was rendered outside TourProvider');
  return value;
}

/** Reads the tour's state: `useTour((s) => s.phase)`. */
export function useTour<T>(selector: (s: TourState) => T): T {
  return useStore(useTourContext().store, selector);
}
