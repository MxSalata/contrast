// What this browser remembers of its demo visit, and the one quiet line the page shows when that visit was gone and a
// fresh workspace took its place. The visitor's id (not its token, which only the cookie holds) is kept in this
// browser's storage, so that a start answered with a new visit can tell a returning browser, whose earlier workspace is
// no longer there (it lasted its 24 hours, or a clean restart of the demo ended it), from a browser on its first visit.
// A local install answers with no visitor, so it keeps nothing and never shows the line.
import type { QueryClient } from '@tanstack/react-query';
import { APP_SLUG } from '@/kit/config';
import type { WorkspaceCreated } from './types';

/** The storage key of the last visitor this browser was given. */
export const VISITOR_KEY = `${APP_SLUG}.visitor`;

function storedVisitor(): string | null {
  try {
    return window.localStorage.getItem(VISITOR_KEY);
  } catch {
    return null;
  }
}

function storeVisitor(id: string): void {
  try {
    window.localStorage.setItem(VISITOR_KEY, id);
  } catch {
    // A browser that keeps no storage simply never shows the line on a later visit.
  }
}

/** Per store of answers (one per page load): whether the line is on the page, and who listens for it. */
const lines = new WeakMap<
  QueryClient,
  { fresh: boolean; listeners: Set<() => void>; ownStartAt: number | null }
>();

function lineOf(client: QueryClient) {
  let line = lines.get(client);
  if (!line) lines.set(client, (line = { fresh: false, listeners: new Set(), ownStartAt: null }));
  return line;
}

/**
 * How long after the page's own fresh start a workspace found gone again is not replaced by itself: the notice and its
 * Start again stand instead, so a visit that cannot hold (a browser that drops what it is sent) never turns into a run of
 * starts.
 */
export const OWN_START_AGAIN_MS = 60_000;

/** Whether the page sent a fresh start by itself too lately to send another. */
export function ownStartLately(client: QueryClient, now = Date.now()): boolean {
  const at = lineOf(client).ownStartAt;
  return at !== null && now - at < OWN_START_AGAIN_MS;
}

/** Notes that the page sends a fresh start by itself. */
export function noteOwnStart(client: QueryClient, now = Date.now()): void {
  lineOf(client).ownStartAt = now;
}

function setFresh(client: QueryClient, value: boolean): void {
  const line = lineOf(client);
  if (line.fresh === value) return;
  line.fresh = value;
  for (const listener of [...line.listeners]) listener();
}

/**
 * Notes a start's answer. `again` is true for a start the page sent because the workspace it showed was gone. The line
 * is shown when the answer made a new visit and this browser had an earlier one: after such a start, or when the
 * visitor the browser remembers is not the one the answer names.
 */
export function noteStart(client: QueryClient, answer: WorkspaceCreated, again: boolean): void {
  const id = answer.visitorId;
  const before = id ? storedVisitor() : null;
  if (id) storeVisitor(id);
  if (answer.created && (again || (id !== null && before !== null && before !== id))) setFresh(client, true);
}

/** Whether the line is on the page. */
export const freshWorkspace = (client: QueryClient): boolean => lineOf(client).fresh;

/** Takes the line away, when the person dismisses it. */
export const dismissFresh = (client: QueryClient): void => setFresh(client, false);

export function subscribeFresh(client: QueryClient, listener: () => void): () => void {
  const { listeners } = lineOf(client);
  listeners.add(listener);
  return () => void listeners.delete(listener);
}
