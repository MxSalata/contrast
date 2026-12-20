// The page's own addresses beyond the home page, shared by the shell and the panels that link to them.

/** The packing list of one release: the shell's route pattern. */
export const PACKING_ROUTE = '/releases/:releaseId/packing';

/** The link to one release's packing list. */
export const packingListHref = (releaseId: string) => `#/releases/${encodeURIComponent(releaseId)}/packing`;

/** The generation a release id belongs to: the 3 of `rel-3-1`; null for an id of another form. */
export function releaseGeneration(releaseId: string): number | null {
  const m = /^rel-(\d+)-\d+$/.exec(releaseId);
  return m ? Number(m[1]) : null;
}

/** Whether a path is a packing list's: the tour counts it as a page of its own. */
export const isPackingPath = (pathname: string) => /^\/releases\/[^/]+\/packing$/.test(pathname);

/** The workflow tasks, and one task among them: the shell's route patterns. */
export const TASKS_PATH = '/tasks';
export const TASK_ROUTE = '/tasks/:taskId';

/** The link to the workflow tasks, and to one task by its number in the product. */
export const TASKS_HREF = '#/tasks';
export const taskHref = (taskId: string) => `#/tasks/${encodeURIComponent(taskId)}`;

// The address names the view in front of the reader and nothing else: an order's address while its window is open,
// the board's own (#/) when the board shows with no window. The order marked on the board with no window open (the
// start order a first visit marks, or the order whose window was just closed) is kept in the browser's own entry for
// the address (its history state), so a reload marks the same row. An address opened afresh, from a link or in a new
// tab, holds nothing.
const MARK_KEY = 'contrastMarked';

/** The order marked on the board when this tab last showed the address; null when the entry holds none. */
export function markInEntry(): string | null {
  try {
    const state: unknown = window.history.state;
    if (state && typeof state === 'object' && MARK_KEY in state) {
      const marked = (state as Record<string, unknown>)[MARK_KEY];
      return typeof marked === 'string' ? marked : null;
    }
  } catch {
    // Nothing can be read: the row is marked as on a link.
  }
  return null;
}

/** Keeps in the address's entry the order marked on the board, beside what the router keeps there. */
export function keepMarkInEntry(orderId: string | null): void {
  try {
    const state = window.history.state as Record<string, unknown> | null;
    if ((state?.[MARK_KEY] ?? null) === orderId) return;
    window.history.replaceState({ ...state, [MARK_KEY]: orderId }, '');
  } catch {
    // Nothing is kept: a reload marks the row as on a link.
  }
}

/**
 * The board's address as it was last shown (the selected order, and its panel's view), so "Back to the board" from
 * the shortage view returns to it; the board itself until one is shown.
 */
let lastHome = '/';
let homeShown = false;
let firstVisitOnReturn = false;
export const rememberHome = (pathname: string) => {
  lastHome = pathname;
  homeShown = true;
  firstVisitOnReturn = false;
};
export const homeAddress = () => lastHome;

/**
 * "Back to the board" on a page loaded at a view of its own (a reload of the shortage view, a link to it): the board
 * was not shown since the load, so it is opened as on a first visit, with the start order selected. Called when Back is
 * pressed; the board reads it as it is first drawn, and showing the board clears it.
 */
export const backToBoardPressed = () => {
  if (!homeShown) firstVisitOnReturn = true;
};
export const isFirstVisitOnReturn = () => firstVisitOnReturn;

/**
 * When "Back to the board" was last pressed. For a while after it, the board (however often it is drawn again in that
 * time) moves the focus to the selected order's panel, so a keyboard user carries on where they were; the reader's own
 * key or pointer ends it sooner.
 */
let returnedAt: number | null = null;
export const markReturn = () => {
  returnedAt = Date.now();
};
export const returningWithin = (ms: number) => returnedAt !== null && Date.now() - returnedAt < ms;
export const endReturn = () => {
  returnedAt = null;
};

/**
 * An order that "Show on the board" asked for from another view, with the board's tab that holds it: the board opens
 * on that tab and brings the order's row into view, if it is drawn within a while of the press.
 */
let rowAsked: { orderId: string; tab: 'due_now' | 'next_7_days' | 'later'; at: number } | null = null;
export const askRowOnBoard = (orderId: string, tab: 'due_now' | 'next_7_days' | 'later') => {
  rowAsked = { orderId, tab, at: Date.now() };
};
export const rowAskedWithin = (ms: number) =>
  rowAsked !== null && Date.now() - rowAsked.at < ms ? rowAsked : null;
export const endRowAsked = () => {
  rowAsked = null;
};

/**
 * Where the board was scrolled to when a view that replaces it opened, so "Back to the board" returns the board to
 * that place rather than to wherever the view was scrolled.
 */
let boardScroll = 0;
export const rememberBoardScroll = (y: number) => {
  boardScroll = y;
};
export const boardScrollY = () => boardScroll;
