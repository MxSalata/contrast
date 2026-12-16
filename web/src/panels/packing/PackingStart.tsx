// "Mark packing started", and what happens after the press. The start is sent once with its key; an answer that names
// an operation is followed until the operation ends. A start with no definite answer yet is not a failure: after a
// minute the page says the start was sent and is still being checked, and keeps checking. A new start, with a new key,
// is offered only when the operation is reported failed or the start is refused; a start that met a stopped production
// or no answer at all is sent again with the same key, which the server answers once.
import { Alert, Button, Group, Loader, Text } from '@mantine/core';
import { IconAlertTriangle } from '@tabler/icons-react';
import { useQueryClient } from '@tanstack/react-query';
import { useEffect, useId, useState } from 'react';
import { ApiError, isOperationAnswer, isStaleAnswer, newAction, type Action } from '@/api/client';
import { operationRunning, useOperation, useResetting, useStartPacking } from '@/api/hooks';
import { isLost } from '@/api/ownChange';
import * as W from '@/api/words';
import { LostLine } from '@/panels/LostLine';
import { useStartAttempt } from './startState';
import { StartAsk } from './StartAsk';
import * as P from './words';

/** After this long with no definite answer, the start's outcome is said to be unknown, not failed. */
export const UNCONFIRMED_AFTER_MS = 60_000;

/**
 * One release's packing start as every control that offers it follows it: the start kept with the page's reads (so the
 * packing list and a packing task's form follow the same start), the operation it names, and what the control shows
 * after the press. `send` sends a start with its key: a new key for a new start, the same key to send it again.
 */
export function usePackingStart(releaseId: string) {
  const client = useQueryClient();
  const start = useStartPacking(releaseId);
  const resetting = useResetting();
  // Kept outside the control, so coming back to it follows the start already sent.
  const [attempt, setAttempt] = useStartAttempt(releaseId);
  const [slow, setSlow] = useState(false);
  const operationId = attempt?.operationId ?? null;
  const operation = useOperation(operationId);

  const send = (action: Action, fresh: boolean) => {
    setSlow(false);
    const sent = {
      action,
      sentAt: Date.now(),
      operationId: fresh ? null : operationId,
      answered: false,
      error: null,
    };
    setAttempt(sent);
    // The answer is kept even when the control was left meanwhile.
    start.mutateAsync(action).then(
      (answer) =>
        // The table route's answer already holds the started release, which the hook reads again.
        setAttempt(
          isOperationAnswer(answer)
            ? { ...sent, operationId: answer.operation.operationId, answered: true }
            : null,
        ),
      (e: unknown) => {
        // An answer for a generation the page has left belongs to nobody now.
        setAttempt(isStaleAnswer(e) ? null : { ...sent, answered: true, error: e });
        // A refusal may mean the release moved on (started, cancelled): read it again.
        void client.invalidateQueries({ queryKey: ['release'] });
      },
    );
  };

  const op = operation.data?.operation;
  const failed = op?.state === 'failed';
  const error = attempt?.error ?? null;
  const apiError = error instanceof ApiError && error.status > 0 ? error : null;
  // A refusal in words is a definite answer; a stopped production or no answer at all leaves the start to send again.
  const sameKeyAgain = !!error && (!apiError || apiError.code === 'production_stopped');
  const following =
    !!attempt &&
    !failed &&
    !error &&
    // Answered with an operation not read yet: already following it, so no start is offered meanwhile.
    (!attempt.answered ||
      (operationId !== null && (operation.data === undefined || operationRunning(operation.data))));
  // An operation that can no longer be read (another generation, not found) has no outcome to show: still checking.
  const lost = !!operationId && operation.isError;

  useEffect(() => {
    if (!attempt || !(following || lost)) return;
    const wait = Math.max(0, attempt.sentAt + UNCONFIRMED_AFTER_MS - Date.now());
    const timer = setTimeout(() => setSlow(true), wait);
    return () => clearTimeout(timer);
  }, [attempt, following, lost]);

  // A start whose answer was lost: the release, read again, says whether packing was marked started.
  const lostAnswer = !failed && isLost(error);
  const message = failed
    ? (op?.error?.message ?? W.NO_ANSWER)
    : error && !lostAnswer
      ? (apiError?.message ?? W.NO_ANSWER)
      : null;
  return {
    send,
    attempt,
    /** The start is on its way, or its operation is still running (or can no longer be read): no new start meanwhile. */
    underWay: following || lost || op?.state === 'succeeded',
    /** What to say while it is under way. */
    waitingLine: (following || lost) && (slow || lost) ? P.START_UNCONFIRMED : P.STARTING,
    sameKeyAgain,
    lostAnswer,
    message,
    /** When the lost start was pressed, for the page's line about it. */
    pressedContext: start.context,
    resetting,
  };
}

export function PackingStart({ releaseId }: { releaseId: string }) {
  const noteId = useId();
  const {
    send,
    attempt,
    underWay,
    waitingLine,
    sameKeyAgain,
    lostAnswer,
    message,
    pressedContext,
    resetting,
  } = usePackingStart(releaseId);

  if (underWay)
    return (
      <Group gap={8} wrap="nowrap" role="status" data-testid="packing-start-pending">
        <Loader size="xs" aria-hidden />
        <Text size="sm">{waitingLine}</Text>
      </Group>
    );

  return (
    <Group gap="sm" align="center" wrap="wrap">
      {lostAnswer ? <LostLine pressed={pressedContext} words={W.LOST_START} testId="packing-lost" /> : null}
      {message ? (
        <Alert
          role="alert"
          color={sameKeyAgain ? 'yellow' : 'red'}
          icon={<IconAlertTriangle size={18} aria-hidden />}
          data-testid="packing-error"
          py={6}
        >
          {message}
        </Alert>
      ) : null}
      {sameKeyAgain && attempt ? (
        <Button
          size="sm"
          variant="light"
          onClick={() => send(attempt.action, false)}
          disabled={resetting}
          data-testid="packing-start-again"
        >
          {W.TRY_AGAIN}
        </Button>
      ) : (
        <StartAsk
          onStart={() => send(newAction(), true)}
          disabled={resetting}
          testId="packing-start"
          button={(ask, off) => (
            <Group gap="sm" align="center" wrap="wrap">
              <Button
                size="sm"
                onClick={ask}
                disabled={off}
                aria-describedby={noteId}
                data-testid="packing-start"
              >
                {P.START_PACKING}
              </Button>
              <Text size="sm" c="dimmed" id={noteId} data-testid="packing-start-note">
                {P.START_CANNOT_CANCEL}
              </Text>
            </Group>
          )}
        />
      )}
    </Group>
  );
}
