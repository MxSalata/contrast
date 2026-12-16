// Board and panel show one plan. When the panel's answer names a plan other than the board's, both are read again, so
// neither keeps a figure of a plan the other no longer shows.
import { useQueryClient } from '@tanstack/react-query';
import { useCallback } from 'react';
import { readPlanAgain } from '@/api/hooks';

/**
 * What the evidence panel calls on a plan mismatch: the board's pages, every evidence answer, the release list, each
 * shortage and the next lot's answers are read again (a release is the usual reason a plan moves on).
 */
export function useReadPlanAgain(): () => void {
  const client = useQueryClient();
  return useCallback(() => readPlanAgain(client), [client]);
}
