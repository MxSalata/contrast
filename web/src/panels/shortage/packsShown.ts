// Which shipment "How many packs are enough?" shows, and what it asked the route with, so that the link under the tiles
// speaks of that same shipment and reads the same answer (the same query, so no second request), and can bring the
// control into view. The control publishes it while it is drawn and takes it back when it goes.
import { useSyncExternalStore } from 'react';

export type PacksShown = {
  episodeId: string;
  planId: string;
  shipmentId: string;
  /** The order the control asks about (the one marked on the board), null where the workspace names none. */
  orderId: string | null;
  /** Whether the control has asked yet: it asks once the workspace has said which order is marked. */
  asked: boolean;
  /** Brings the control's heading into view and gives it the focus. */
  focus: () => void;
  /**
   * Brings the control into view at the last quantity before the first ready order becomes short, with the focus on the
   * stop at the first, so one Enter shows the first loss.
   */
  compare: () => void;
};

let shown: PacksShown | null = null;
const listeners = new Set<() => void>();

function set(next: PacksShown | null) {
  if (next === shown) return;
  shown = next;
  for (const l of listeners) l();
}

/** The control says what it shows; the function it returns takes it back, if nothing has replaced it since. */
export function publishPacksShown(next: PacksShown): () => void {
  set(next);
  return () => {
    if (shown === next) set(null);
  };
}

/** What the control shows now, or null where no control is drawn. */
export function usePacksShown(): PacksShown | null {
  return useSyncExternalStore(
    (listener) => {
      listeners.add(listener);
      return () => listeners.delete(listener);
    },
    () => shown,
    () => null,
  );
}
