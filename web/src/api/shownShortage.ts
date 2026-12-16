// The shortage as the shortage view shows it, for the parts of the page that speak of the view without drawing it
// (the tour's cards over it). The view keeps the proposal its reader was given while the evidence moves under it, so
// what it shows is not always the newest answer: it writes here what it shows, and the cards read this, never a read
// of their own that could differ from it.
import type { QueryClient } from '@tanstack/react-query';
import { useCallback, useSyncExternalStore } from 'react';
import type { ShortageDetail } from './types';

/** What the view shows of one shortage: the detail drawn, and whether it is one kept after the evidence moved. */
export interface ShownShortage {
  /** Null while the view is open but draws no shortage: still reading it, or its read failed with nothing to show. */
  detail: ShortageDetail | null;
  kept: boolean;
}

interface Store {
  views: Map<string, ShownShortage>;
  listeners: Set<() => void>;
}

const stores = new WeakMap<QueryClient, Store>();

function storeOf(client: QueryClient): Store {
  let store = stores.get(client);
  if (!store) {
    store = { views: new Map(), listeners: new Set() };
    stores.set(client, store);
  }
  return store;
}

/** The view says what it now shows of a shortage, or null once it no longer shows it. */
export function showShortage(client: QueryClient, episodeId: string, view: ShownShortage | null): void {
  const store = storeOf(client);
  const was = store.views.get(episodeId);
  if (view ? was?.detail === view.detail && was.kept === view.kept : !was) return;
  if (view) store.views.set(episodeId, view);
  else store.views.delete(episodeId);
  for (const listener of [...store.listeners]) listener();
}

/** What the view shows of a shortage now, or undefined while it shows none. */
export function shownShortageOf(client: QueryClient, episodeId: string): ShownShortage | undefined {
  return storeOf(client).views.get(episodeId);
}

/** Changes whenever the view shows something else, for what is read from it without asking. */
export function useShownShortageOf(client: QueryClient, episodeId: string | null): ShownShortage | undefined {
  const subscribe = useCallback(
    (changed: () => void) => {
      const store = storeOf(client);
      store.listeners.add(changed);
      return () => void store.listeners.delete(changed);
    },
    [client],
  );
  const snapshot = useCallback(
    () => (episodeId ? shownShortageOf(client, episodeId) : undefined),
    [client, episodeId],
  );
  return useSyncExternalStore(subscribe, snapshot, snapshot);
}
