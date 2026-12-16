// When each answer the page holds was asked for. Every read is counted as it is sent, and every press and answer of
// the reader's own actions on the same count, so the page can tell an answer asked for before an action from one
// asked for after it, whatever order the answers arrive in.
import { replaceEqualDeep } from '@tanstack/react-query';

let count = 0;

/** The next moment on the page's one count of reads sent and actions pressed or answered. */
export const tick = (): number => (count += 1);

/** The latest moment on the count: every read sent from now on is asked for after it. */
export const lastTick = (): number => count;

const stamps = new WeakMap<object, number>();

/** Notes that this answer was asked for at `at`; a copy made by hand carries the moment of the oldest read in it. */
export function stamp<T>(answer: T, at: number): T {
  if (answer !== null && typeof answer === 'object') stamps.set(answer, at);
  return answer;
}

/**
 * When one part of an answer was asked for: the part's own moment where a copy gave it a newer one (one release's
 * standing taken from a newer read), else the whole answer's.
 */
export function askedOfPart(whole: unknown, part: unknown): number {
  const own = part !== null && typeof part === 'object' ? stamps.get(part) : undefined;
  return own ?? askedOf(whole);
}

/**
 * When the answer held was asked for; 0 for one the page cannot place (set by hand), which counts as the oldest. A board
 * read of several pages was asked for when its first page was: a later page is never older than it.
 */
export function askedOf(data: unknown): number {
  if (data === null || typeof data !== 'object') return 0;
  const own = stamps.get(data);
  if (own !== undefined) return own;
  const pages = (data as { pages?: unknown }).pages;
  if (Array.isArray(pages) && pages.length > 0) return Math.min(...pages.map((p) => askedOf(p)));
  return 0;
}

/**
 * The store's structural sharing, keeping the moment: an answer equal to the one held keeps the held object, which then
 * carries the newer answer's moment, since a newer read has confirmed it.
 */
export function shareKeepingAsked(old: unknown, next: unknown): unknown {
  const shared = replaceEqualDeep(old, next);
  carry(shared, next);
  return shared;
}

function carry(shared: unknown, next: unknown): void {
  if (shared === next || shared === null || typeof shared !== 'object') return;
  const at = stamps.get(next as object);
  // A part the newer answer gives no moment of its own takes the whole answer's again.
  if (at !== undefined) stamps.set(shared, at);
  else stamps.delete(shared);
  // The parts a copy may give their own moment: a board's pages, a list's items, an envelope's release.
  for (const field of ['pages', 'items'] as const) {
    const a = (shared as Record<string, unknown>)[field];
    const b = (next as Record<string, unknown>)[field];
    if (Array.isArray(a) && Array.isArray(b)) a.forEach((part, i) => carry(part, b[i]));
  }
  carry((shared as { release?: unknown }).release, (next as { release?: unknown }).release);
}
