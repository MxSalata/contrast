// What the page knows of one release's packing start, kept with the page's other reads rather than in the control, so
// leaving the packing list and coming back (or the list drawn again) follows the same start instead of offering a new
// one. A change of generation drops it with everything else the page held of the old workspace.
import { useQuery, useQueryClient } from '@tanstack/react-query';
import type { Action } from '@/api/client';
import { useOperation } from '@/api/hooks';

export interface StartAttempt {
  /** The key the start was sent with; sent again with it after a stopped production or no answer. */
  action: Action;
  sentAt: number;
  /** The operation the answer named, followed until it ends. */
  operationId: string | null;
  /** Whether the start has had its answer (the operation, the table route's release, or an error). */
  answered: boolean;
  /** The start's error, when its answer was one. */
  error: unknown;
}

const keyOf = (releaseId: string) => ['packing-start', releaseId] as const;

/** The start attempt kept for this release, and the way to change it. */
export function useStartAttempt(
  releaseId: string,
): [StartAttempt | null, (next: StartAttempt | null) => void] {
  const client = useQueryClient();
  const key = keyOf(releaseId);
  const { data } = useQuery<StartAttempt | null>({
    queryKey: key,
    // Never asked of the server: what the page set is the answer.
    queryFn: () => client.getQueryData<StartAttempt | null>(key) ?? null,
    enabled: false,
    initialData: null,
    staleTime: Infinity,
    gcTime: Infinity,
  });
  return [data ?? null, (next) => client.setQueryData(key, next)];
}

/**
 * Whether a start of this release is on its way or its operation has not ended: sent and not answered, or followed and
 * not reported failed. Cancelling meanwhile would send a second change that contradicts the first.
 */
export function useStartUnderWay(releaseId: string): boolean {
  const [attempt] = useStartAttempt(releaseId);
  const operation = useOperation(attempt?.operationId ?? null);
  if (!attempt || attempt.error) return false;
  if (!attempt.answered) return true;
  if (!attempt.operationId) return false;
  return operation.data?.operation.state !== 'failed';
}
