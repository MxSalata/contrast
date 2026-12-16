import { chapterOf, stepAt, type Tour, type TourChapter, type TourStep } from './types';

/**
 * The tour's progress as it is kept on this device: the route, the step in hand (its path, `basics/intro`), the
 * chapters finished and whether the welcome may open by itself. It holds nothing about the app's own data.
 * Every move is a pure function of the tour and the progress.
 */
export interface TourProgress {
  version: 1;
  route: string;
  /** The step in hand, or null before the tour starts and after it ends. */
  at: string | null;
  completed: string[];
  /** The welcome does not open by itself: Don't show again, or the tour was finished. */
  dismissed: boolean;
}

export const PROGRESS_VERSION = 1;

/** Progress before anything happened, on the tour's first route. */
export function initialProgress(tour: Tour): TourProgress {
  return { version: PROGRESS_VERSION, route: tour.routes[0].id, at: null, completed: [], dismissed: false };
}

export interface TourPosition {
  chapter: TourChapter;
  step: TourStep;
  path: string;
  /** 1-based, within the route ("Step 3 of 9" counts the route, not the chapter). */
  n: number;
  m: number;
  first: boolean;
  last: boolean;
}

const routeOf = (tour: Tour, route: string) => tour.order[route] ?? [];

/** The step the progress points at, or undefined when the tour is not under way. */
export function positionOf(tour: Tour, p: TourProgress): TourPosition | undefined {
  const order = routeOf(tour, p.route);
  const i = p.at ? order.indexOf(p.at) : -1;
  const found = stepAt(tour, p.at);
  if (i < 0 || !found) return undefined;
  return { ...found, path: p.at!, n: i + 1, m: order.length, first: i === 0, last: i === order.length - 1 };
}

/** Whether the welcome opens by itself: never started, never dismissed. */
export function welcomeDue(p: TourProgress): boolean {
  return !p.dismissed && p.at === null && p.completed.length === 0;
}

const withCompleted = (completed: string[], id: string) =>
  completed.includes(id) ? completed : [...completed, id];

/** The route from its first step. */
export function start(tour: Tour, p: TourProgress, route: string): TourProgress {
  const first = routeOf(tour, route)[0];
  return first ? { ...p, route, at: first } : p;
}

/** The end of the tour: the chapters finished so far are kept, and the welcome no longer opens by itself. */
function finish(p: TourProgress, completed: string[]): TourProgress {
  return { ...p, at: null, completed, dismissed: true };
}

/** The next step; leaving a chapter's last step on the route finishes the chapter; the last step ends the tour. */
export function next(tour: Tour, p: TourProgress): TourProgress {
  const pos = positionOf(tour, p);
  if (!pos) return p;
  const following = routeOf(tour, p.route)[pos.n];
  const leaving = !following || chapterOf(following) !== pos.chapter.id;
  const completed = leaving ? withCompleted(p.completed, pos.chapter.id) : p.completed;
  if (!following) return finish(p, completed);
  return { ...p, at: following, completed };
}

/** The step before, across chapters; nothing before the first. */
export function back(tour: Tour, p: TourProgress): TourProgress {
  const pos = positionOf(tour, p);
  if (!pos || pos.first) return p;
  return { ...p, at: routeOf(tour, p.route)[pos.n - 2] };
}

/** The first step of the next chapter on the route, leaving this one unfinished; past the last, the end. */
export function skipChapter(tour: Tour, p: TourProgress): TourProgress {
  const pos = positionOf(tour, p);
  if (!pos) return p;
  const after = routeOf(tour, p.route)
    .slice(pos.n)
    .find((path) => chapterOf(path) !== pos.chapter.id);
  return after ? { ...p, at: after } : finish(p, p.completed);
}

/**
 * A chapter picked from the list: on the current route when it has the chapter, otherwise on the first route that
 * does (list the route with every step first, so that is the fallback).
 */
export function goToChapter(tour: Tour, p: TourProgress, id: string): TourProgress {
  const firstOn = (route: string) => routeOf(tour, route).find((path) => chapterOf(path) === id);
  const here = firstOn(p.route);
  if (here) return { ...p, at: here };
  for (const r of tour.routes) {
    const there = firstOn(r.id);
    if (there) return { ...p, route: r.id, at: there };
  }
  return p;
}

/** How many steps a chapter has on a route (on the first route that has it, when this one does not pass it). */
export function stepsIn(tour: Tour, chapterId: string, route: string): number {
  const count = (r: string) => routeOf(tour, r).filter((path) => chapterOf(path) === chapterId).length;
  const n = count(route);
  if (n) return n;
  for (const r of tour.routes) if (count(r.id)) return count(r.id);
  return 0;
}

/** Whether a chapter is on a route. */
export const onRoute = (tour: Tour, chapterId: string, route: string) =>
  routeOf(tour, route).some((path) => chapterOf(path) === chapterId);

/** Whether a stored value is progress this version of the tour can use; anything else starts afresh. */
export function isProgress(tour: Tour, v: unknown): v is TourProgress {
  if (!v || typeof v !== 'object') return false;
  const p = v as Record<string, unknown>;
  return (
    p.version === PROGRESS_VERSION &&
    typeof p.route === 'string' &&
    p.route in tour.order &&
    (p.at === null || (typeof p.at === 'string' && routeOf(tour, p.route).includes(p.at))) &&
    Array.isArray(p.completed) &&
    p.completed.every((c) => typeof c === 'string' && tour.chapters.some((x) => x.id === c)) &&
    typeof p.dismissed === 'boolean'
  );
}
