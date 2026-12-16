import { createStore, type StoreApi } from 'zustand/vanilla';
import * as move from './controller';
import type { TourProgress } from './controller';
import type { TourStorage } from './storage';
import type { Tour } from './types';

/**
 * What the tour shows now: nothing, the welcome, a step's card before its section, the chapter picker, or the finish
 * card. Only the progress is stored; the phase is this visit's.
 */
export type TourPhase = 'closed' | 'welcome' | 'step' | 'chapters' | 'finished';

export interface TourState {
  progress: TourProgress;
  phase: TourPhase;
  /** Explore on my own, or the welcome closed: it stays closed for the rest of the visit (storage.ts). */
  snoozed: boolean;
  /** Changes on every step opened, so opening the same step again plays its movements again. */
  openedAt: number;
  /** The step left out because its target never appeared (announced once). */
  skipped: string | null;
  openWelcome(): void;
  notNow(): void;
  dontShowAgain(): void;
  begin(route: string): void;
  next(): void;
  back(): void;
  /** The route again from its first step, wherever the reader stands on it. */
  restart(): void;
  skipChapter(): void;
  /** The step's target did not appear within the wait: on to the next step, saying so. */
  skipMissing(path: string): void;
  /** Escape, Exit tour or the card's close: closes the tour where it is, finishing nothing. */
  exit(): void;
  resume(): void;
  openChapters(): void;
  chooseChapter(id: string): void;
  /** Sign-out: the tour closes and its state in memory is read afresh from the device. */
  reset(): void;
}

export type TourStore = StoreApi<TourState>;

/** One store per mounted tour (TourProvider makes it), so two tours on one page keep apart. */
export function createTourStore(tour: Tour, storage: TourStorage): TourStore {
  return createStore<TourState>()((set, get) => {
    const save = (progress: TourProgress, more: Partial<TourState> = {}) => {
      storage.save(progress);
      // A step moved past the last one ends the tour, on the finish card
      set({
        progress,
        phase: progress.at ? 'step' : 'finished',
        openedAt: Date.now(),
        skipped: null,
        ...more,
      });
    };
    return {
      progress: storage.load(tour),
      phase: 'closed',
      snoozed: storage.welcomeSnoozed(),
      openedAt: 0,
      skipped: null,
      openWelcome: () => set({ phase: 'welcome' }),
      notNow: () => {
        storage.snoozeWelcome();
        set({ phase: 'closed', snoozed: true });
      },
      dontShowAgain: () => {
        const progress = { ...get().progress, dismissed: true };
        storage.save(progress);
        set({ progress, phase: 'closed' });
      },
      begin: (route) => save(move.start(tour, get().progress, route)),
      next: () => save(move.next(tour, get().progress)),
      back: () => save(move.back(tour, get().progress)),
      restart: () => save(move.start(tour, get().progress, get().progress.route)),
      skipChapter: () => save(move.skipChapter(tour, get().progress)),
      skipMissing: (path) => {
        // Only the step still in hand: a reader who moved on meanwhile is not moved again
        if (get().phase !== 'step' || get().progress.at !== path) return;
        save(move.next(tour, get().progress), { skipped: path });
      },
      exit: () => {
        // The welcome closed by Escape or its close button is put off for the visit, as Explore on my own puts it off
        if (get().phase === 'welcome') {
          storage.snoozeWelcome();
          set({ phase: 'closed', snoozed: true });
        } else set({ phase: 'closed' });
      },
      resume: () => {
        if (move.positionOf(tour, get().progress)) set({ phase: 'step', openedAt: Date.now() });
        else set({ phase: 'welcome' });
      },
      openChapters: () => set({ phase: 'chapters' }),
      chooseChapter: (id) => save(move.goToChapter(tour, get().progress, id)),
      reset: () => {
        storage.forget();
        set({
          progress: storage.load(tour),
          phase: 'closed',
          snoozed: storage.welcomeSnoozed(),
          skipped: null,
        });
      },
    };
  });
}
