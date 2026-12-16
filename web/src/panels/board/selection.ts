// The order this browser last selected, kept so that only a first visit is taken to the start order. Every read and
// write is wrapped: where the browser keeps nothing (a private window, blocked storage), every visit is a first visit.

const KEY = 'contrast.board.selectedOrder';

export function readStoredSelection(): string | null {
  try {
    return window.localStorage.getItem(KEY);
  } catch {
    return null;
  }
}

export function storeSelection(orderId: string): void {
  try {
    window.localStorage.setItem(KEY, orderId);
  } catch {
    // Nothing is kept: the next visit is a first visit again.
  }
}

/** The order an address names: `#/orders/<orderId>`, also with the lots view after it; null for any other address. */
export function orderInPath(pathname: string): string | null {
  const m = /^\/orders\/([^/]+)(?:\/lots(?:\/[^/]+)?)?\/?$/.exec(pathname);
  if (!m) return null;
  try {
    return decodeURIComponent(m[1]);
  } catch {
    return null;
  }
}

// Whether the answer's window was open is kept in the browser's own entry for the address (its history state), so a
// reload draws the board as the reader left it: the start order a first visit selects, or a window closed since, is
// not opened by a reload. An address opened afresh, from a link or in a new tab, holds nothing and opens the window.
const WINDOW_KEY = 'contrastWindowOpen';

/** Whether the answer's window was open when this tab last showed the address; null when the entry does not say. */
export function windowOpenInEntry(): boolean | null {
  try {
    const state: unknown = window.history.state;
    if (state && typeof state === 'object' && WINDOW_KEY in state) {
      return (state as Record<string, unknown>)[WINDOW_KEY] === true;
    }
  } catch {
    // Nothing can be read: the address alone decides, as on a link.
  }
  return null;
}

/** Keeps in the address's entry whether the answer's window is open, beside what the router keeps there. */
export function keepWindowOpenInEntry(open: boolean): void {
  try {
    const state = window.history.state as Record<string, unknown> | null;
    if (state?.[WINDOW_KEY] === open) return;
    window.history.replaceState({ ...state, [WINDOW_KEY]: open }, '');
  } catch {
    // Nothing is kept: a reload opens the window from the address alone.
  }
}

/** What the evidence panel shows for the selected order: its evidence, or the lots passed over for one part. */
export type EvidenceView = { kind: 'evidence' } | { kind: 'lots'; partId: string | null };

/**
 * The panel's view an address names: `#/orders/<orderId>` is the evidence, `#/orders/<orderId>/lots` the lots passed
 * over for the order's first blocking part, and `#/orders/<orderId>/lots/<partId>` those for one part; null for an
 * address that names no order.
 */
export function viewInPath(pathname: string): EvidenceView | null {
  const m = /^\/orders\/[^/]+(?:\/(lots)(?:\/([^/]+))?)?\/?$/.exec(pathname);
  if (!m) return null;
  if (!m[1]) return { kind: 'evidence' };
  if (!m[2]) return { kind: 'lots', partId: null };
  try {
    return { kind: 'lots', partId: decodeURIComponent(m[2]) };
  } catch {
    return null;
  }
}

/** The address of an order with the panel's view, the inverse of `orderInPath` and `viewInPath`. */
export function pathOfView(orderId: string, view: EvidenceView): string {
  const order = `/orders/${encodeURIComponent(orderId)}`;
  if (view.kind === 'evidence') return order;
  return view.partId === null ? `${order}/lots` : `${order}/lots/${encodeURIComponent(view.partId)}`;
}
