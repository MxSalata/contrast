import { APP_SLUG } from '../config';
import { initialProgress, isProgress, type TourProgress } from './controller';
import type { Tour } from './types';

/**
 * The tour's progress on this device, in localStorage under one namespaced key derived from APP_SLUG. Storage can be
 * missing or refuse (a private window, blocked site data): then the progress lives in memory for the visit. A stored
 * value this version cannot read starts the tour afresh.
 */

/** The storage key of a tour: `<slug>:tour:<name>:v1`. An app with one tour keeps the default name. */
export const tourKey = (name = 'main') => `${APP_SLUG}:tour:${name}:v1`;

/** How long Explore on my own keeps the welcome closed: one visit, taken as 12 hours. */
export const WELCOME_SNOOZE_MS = 12 * 60 * 60 * 1000;

/**
 * The localStorage entry that keeps a tour's welcome closed, as Explore on my own does: [key, value]. Browser tests
 * that start past the welcome write it before the page's first script, so an app
 * that opens its welcome by itself does not cover the page a spec opens; the specs that test the welcome open it.
 */
export const welcomeSnoozeEntry = (key: string = tourKey(), now: number = Date.now()) =>
  [`${key}:snoozed-at`, String(now)] as const;

export interface TourStorage {
  readonly key: string;
  /** Where the welcome's snooze is kept: `<key>:snoozed-at`. */
  readonly snoozeKey: string;
  load(tour: Tour): TourProgress;
  save(progress: TourProgress): void;
  /** Sign-out: the copy in memory goes; what the device stored stays, like the appearance settings. */
  forget(): void;
  /**
   * Explore on my own, or the welcome closed by Escape or its close button: the welcome stays closed for 12 hours from
   * that choice, so a reload or a second tab does not bring it back; a later visit is welcomed again. Storage that
   * refuses keeps it for the page.
   */
  snoozeWelcome(now?: number): void;
  welcomeSnoozed(now?: number): boolean;
}

export function createTourStorage(key: string = tourKey()): TourStorage {
  const [snoozeKey] = welcomeSnoozeEntry(key);
  let memory: TourProgress | null = null;
  let snoozedAt: number | null = null;
  return {
    key,
    snoozeKey,
    load(tour) {
      try {
        const raw = window.localStorage.getItem(key);
        if (raw !== null) {
          const value: unknown = JSON.parse(raw);
          if (isProgress(tour, value)) return value;
        }
      } catch {
        // Unreadable storage or a damaged value: fall back to what this visit kept
      }
      return memory && isProgress(tour, memory) ? memory : initialProgress(tour);
    },
    save(progress) {
      memory = progress;
      try {
        window.localStorage.setItem(key, JSON.stringify(progress));
      } catch {
        // Storage refused: the copy in memory lasts for the visit
      }
    },
    forget() {
      memory = null;
      snoozedAt = null;
    },
    snoozeWelcome(now = Date.now()) {
      snoozedAt = now;
      try {
        window.localStorage.setItem(snoozeKey, String(now));
      } catch {
        // Storage refused: the page keeps it
      }
    },
    welcomeSnoozed(now = Date.now()) {
      let at: number | null;
      try {
        const raw = window.localStorage.getItem(snoozeKey);
        at = raw === null ? null : Number(raw);
      } catch {
        // Unreadable storage: what this page kept
        at = snoozedAt;
      }
      return at !== null && Number.isFinite(at) && now >= at && now - at < WELCOME_SNOOZE_MS;
    },
  };
}
