// Whether the release box reads "Planning again." in place of today's release, as the box draws it, for the parts of
// the page that speak of the box without drawing it (the tour's sixth card). The box writes here what it draws, before
// the frame is painted, and the card reads this, never a read of its own that could end its hold at another moment.
import type { QueryClient } from '@tanstack/react-query';
import { useCallback, useSyncExternalStore } from 'react';

interface Store {
  planning: boolean;
  /** Whether the board's orders line reads its held form; null while the board draws no orders line. */
  ordersLine: boolean | null;
  listeners: Set<() => void>;
}

const stores = new WeakMap<QueryClient, Store>();

function storeOf(client: QueryClient): Store {
  let store = stores.get(client);
  if (!store) {
    store = { planning: false, ordersLine: null, listeners: new Set() };
    stores.set(client, store);
  }
  return store;
}

/** The box says whether it now reads "Planning again."; false once it is no longer drawn. */
export function showReleaseBoxPlanning(client: QueryClient, planning: boolean): void {
  const store = storeOf(client);
  if (store.planning === planning) return;
  store.planning = planning;
  for (const listener of [...store.listeners]) listener();
}

/**
 * The board says whether its orders line now reads its held form, from the one read it draws that line from; null once
 * it draws no orders line. The tour's seventh card follows this, so a second read of the board that stalls never holds it.
 */
export function showOrdersLinePlanning(client: QueryClient, planning: boolean | null): void {
  const store = storeOf(client);
  if (store.ordersLine === planning) return;
  store.ordersLine = planning;
  for (const listener of [...store.listeners]) listener();
}

/** What the board's orders line shows now: held (true), its counts (false), or not drawn (null). */
export function useOrdersLinePlanning(client: QueryClient): boolean | null {
  const subscribe = useCallback(
    (changed: () => void) => {
      const store = storeOf(client);
      store.listeners.add(changed);
      return () => void store.listeners.delete(changed);
    },
    [client],
  );
  const snapshot = useCallback(() => storeOf(client).ordersLine, [client]);
  return useSyncExternalStore(subscribe, snapshot, snapshot);
}

/** Whether the release box reads "Planning again." now. */
export function useReleaseBoxPlanning(client: QueryClient): boolean {
  const subscribe = useCallback(
    (changed: () => void) => {
      const store = storeOf(client);
      store.listeners.add(changed);
      return () => void store.listeners.delete(changed);
    },
    [client],
  );
  const snapshot = useCallback(() => storeOf(client).planning, [client]);
  return useSyncExternalStore(subscribe, snapshot, snapshot);
}
