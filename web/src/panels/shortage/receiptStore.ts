// The confirmation of the last receipt recorded on this page, shown at the top of the shortage view it was recorded
// from until the workspace's generation changes or the page is loaded again.
import { useSyncExternalStore } from 'react';
import { onGenerationChange } from '@/api/client';
import type { ReceiptEnvelope } from '@/api/types';

export interface RecordedReceipt {
  episodeId: string;
  answer: ReceiptEnvelope;
}

let current: RecordedReceipt | null = null;
const listeners = new Set<() => void>();
const emit = () => listeners.forEach((l) => l());

export function setRecordedReceipt(value: RecordedReceipt | null): void {
  current = value;
  emit();
}

onGenerationChange(() => setRecordedReceipt(null));

const subscribe = (listener: () => void) => {
  listeners.add(listener);
  return () => void listeners.delete(listener);
};

/** The shortage whose view a receipt was recorded from, or null: there the tour's seventh step points at its confirmation. */
export function useRecordedEpisode(): string | null {
  return useSyncExternalStore(subscribe, () => current)?.episodeId ?? null;
}

/** The receipt recorded from this shortage's view, or null. */
export function useRecordedReceipt(episodeId: string): ReceiptEnvelope | null {
  const value = useSyncExternalStore(subscribe, () => current);
  return value && value.episodeId === episodeId ? value.answer : null;
}
