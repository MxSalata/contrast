// Which control has "In Supply Chain Orchestrator now" open, and at which group. Any control of the page may open the
// window: the quiet line under the contest's tasks opens it at its top, and a link beside a decision or a release opens
// it at the group that holds what that act left in the product. One window is open at a time, drawn by the control
// that opened it, so focus goes back to that control when it closes.
import { useCallback, useSyncExternalStore } from 'react';
import type { ProductHeldGroup } from '@/api/types';

/** The control that has the window open, and the group it opened it at (null: the window's top). */
export interface Opened {
  by: string;
  group: ProductHeldGroup | null;
}

let opened: Opened | null = null;
const listeners = new Set<() => void>();

function changed(next: Opened | null) {
  if (opened?.by === next?.by && opened?.group === next?.group) return;
  opened = next;
  for (const listener of [...listeners]) listener();
}

/** Opens the window at `group`, drawn by the control `by`; a window another control had open closes. */
export function openProductHeld(group: ProductHeldGroup | null, by: string): void {
  changed({ by, group });
}

/** Closes the window, whichever control opened it. */
export function closeProductHeld(): void {
  changed(null);
}

/** What is open now: the control and the group, or null. */
export function productHeldOpened(): Opened | null {
  return opened;
}

const subscribe = (listener: () => void) => {
  listeners.add(listener);
  return () => void listeners.delete(listener);
};

/** Whether control `by` has the window open, and at which group (null: its top, or not open). */
export function useProductHeldOpen(by: string): { opened: boolean; group: ProductHeldGroup | null } {
  const snapshot = useCallback(() => (opened?.by === by ? opened : null), [by]);
  const mine = useSyncExternalStore(subscribe, snapshot, snapshot);
  return { opened: mine !== null, group: mine?.group ?? null };
}
