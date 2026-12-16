// "Try again" beside a decision whose analysis did not finish: asks Supply Chain Orchestrator to try the decision
// again and follows the operation that starts. One press sends once: the button is off from the press until a
// refusal or the end of the operation, and each press carries its own key. A press whose answer was lost is kept
// outside the button (which is drawn anew once the issue reads failed again), so the next press sends that same key and
// the server answers it once. A refusal, or the attempt failing again, is shown in the product's own words beside the
// button. An installation whose API has no such route yet says so, and the button goes.
import { Button, Group, Text } from '@mantine/core';
import { useEffect, useRef } from 'react';
import { ApiError, isStaleAnswer, newAction, type Action } from '@/api/client';
import {
  operationRunning,
  useOperation,
  useResetting,
  useRetry,
  useRetryLost,
  useRetryRefused,
  useRetryMissing,
  useRetryOperationId,
} from '@/api/hooks';
import type { RetryRequest } from '@/api/types';
import { isLost, useLostOutcome } from '@/api/ownChange';
import * as W from '@/api/words';

export function TryAgain({
  episodeId,
  issue,
  compact = false,
}: {
  episodeId: string;
  issue: RetryRequest;
  compact?: boolean;
}) {
  const retry = useRetry(episodeId);
  const refusedBefore = useRetryRefused(episodeId);
  // A "Try again" whose answer was lost: once the shortage, read again, says it was not tried, the button is drawn
  // again with that sentence.
  const lostPress = useRetryLost(episodeId);
  const lostOutcome = useLostOutcome(lostPress?.pressed);
  const missing = useRetryMissing();
  const resetting = useResetting();
  const operationId = useRetryOperationId(episodeId);
  const operation = useOperation(operationId);
  // An accepted retry is followed until its operation ends: the button stays off meanwhile.
  const following = !!operationId && operationRunning(operation.data);
  // Set at the press itself, so a second click before the button is drawn off sends nothing; let go after a refusal,
  // or once the accepted retry's operation has ended.
  const inFlight = useRef(false);
  const last = useRef<Action | null>(null);
  useEffect(() => {
    if (operationId && !following) inFlight.current = false;
  }, [operationId, following]);

  if (missing)
    return (
      <Text span size="sm" data-testid={`retry-missing-${episodeId}`}>
        {W.RETRY_NOT_AVAILABLE}
      </Text>
    );

  const press = () => {
    if (inFlight.current) return;
    inFlight.current = true;
    // An answer that never came: the same key again, which the server answers once.
    const lost = isLost(retry.error) || lostPress !== null;
    const action = lost ? (lostPress?.action ?? last.current ?? newAction()) : newAction();
    last.current = action;
    retry.mutate(
      {
        request: { decisionIssueId: issue.decisionIssueId, evidenceRevision: issue.evidenceRevision },
        action,
      },
      {
        onError: () => {
          inFlight.current = false;
        },
      },
    );
  };

  const error = retry.error ?? refusedBefore;
  const refused = error && !isStaleAnswer(error) && !isLost(error) ? error : null;
  const ended = operation.data?.operation;
  const message =
    lostOutcome === 'not_done'
      ? W.LOST_RETRY.notDone
      : refused
        ? refused instanceof ApiError
          ? refused.message
          : W.NO_ANSWER
        : ended?.state === 'failed'
          ? (ended.error?.message ?? W.NO_ANSWER)
          : null;
  return (
    <Group component="span" gap={8} wrap="wrap" className="sh-try-again">
      <Button
        size={compact ? 'compact-xs' : 'xs'}
        variant="default"
        onClick={press}
        loading={retry.isPending || following}
        disabled={retry.isPending || following || resetting}
        data-testid={`try-again-${episodeId}`}
      >
        {W.TRY_AGAIN}
      </Button>
      {message ? (
        <Text span size="xs" role="alert" c="red" data-testid={`try-again-error-${episodeId}`}>
          {message}
        </Text>
      ) : null}
    </Group>
  );
}
