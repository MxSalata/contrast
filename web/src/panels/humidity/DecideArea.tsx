// The humidity decision: where it stands in words, the two options and what each does, and the Decide buttons while
// the decision waits and this workspace may make it. A refused decision shows the answer's own words.
import { Alert, Button, Group, Loader, Text, Textarea } from '@mantine/core';
import { IconAlertTriangle, IconCircleCheck, IconLock } from '@tabler/icons-react';
import { useEffect, useId, useRef, useState } from 'react';
import { ApiError, isStaleAnswer, newAction, type Action } from '@/api/client';
import { actionTime } from '@/api/format';
import { keys, operationRunning, useOperation, useResetting } from '@/api/hooks';
import { isLost } from '@/api/ownChange';
import type { TaskList } from '@/api/types';
import * as W from '@/api/words';
import { LostLine } from '@/panels/LostLine';
import { Hint } from '@/kit/components/Hint';
import { TaskNamed } from '@/panels/TaskNamed';
import * as SW from '@/panels/shortage/words';
import { useHeldAnswer } from '@/panels/tasks/state';
import {
  canRetryHumidity,
  useDecideHumidity,
  useRetryHumidity,
  useRetryHumidityMissing,
  useRetryHumidityLost,
  useRetryHumidityRefused,
  useRetryHumidityOperationId,
} from './hooks';
import type { HumidityDecision, HumidityOptionId } from './status';
import * as H from './words';

/**
 * Where the decision stands, in one sentence (two after a decision made in the worklist, or once Inspect pressed here is
 * being saved or saved). `place` is the answer's name for the stock's place. A failed decision says what the shortage's
 * failed decision says.
 */
/**
 * Inspect pressed in this panel, being saved or saved: what was asked then stands where the buttons were, and the
 * panel's state line above leaves it to that line, so the sentence is said once.
 */
export const askedHere = (decision: HumidityDecision): boolean =>
  (decision.state === 'deciding' || decision.state === 'decided') &&
  decision.chosen?.optionId === 'inspect' &&
  decision.chosen.choiceSource === 'panel';

export function stateSentence(
  decision: HumidityDecision,
  timeZone: string,
  place: string = H.THE_WAREHOUSE,
): string {
  const chosen = decision.chosen;
  const asked =
    chosen && chosen.optionId === 'inspect' && chosen.choiceSource === 'panel'
      ? H.askedInspect(actionTime(chosen.decidedAt, timeZone), place)
      : null;
  switch (decision.state) {
    case 'raising':
      return H.STATE_RAISING;
    case 'analysing':
      return H.STATE_ANALYSING;
    case 'awaiting_decision':
      return H.STATE_AWAITING;
    case 'deciding':
      return asked ? `${asked} ${H.STATE_DECIDING}` : H.STATE_DECIDING;
    case 'cancelled':
      return H.STATE_CANCELLED;
    case 'failed':
      return W.failedSentence(decision.failureCause, !!chosen);
    case 'decided': {
      if (!chosen || chosen.optionId === 'dismiss')
        return chosen?.choiceSource === 'product_worklist'
          ? `${H.NO_INSPECTION_NEEDED} ${H.DECIDED_IN_WORKLIST}`
          : H.NO_INSPECTION_NEEDED;
      if (asked) return `${asked} ${H.inspectionTaskSent(decision.workflowTaskId ?? null)}`;
      return `${H.inspectionRequested(actionTime(chosen.decidedAt, timeZone))} ${H.DECIDED_IN_WORKLIST}`;
    }
  }
}

/**
 * "Try again" on a humidity decision that failed, as the shortage's: one press sends once with its own key, the accepted
 * retry is followed until its operation ends, and a refusal or a new failure is shown in the product's own words. A
 * press whose answer was lost is kept outside the button (which is drawn anew once the decision reads failed again), so
 * its line is said here and the next press sends that same key. An installation without the route says so, and the
 * button goes.
 */
function HumidityTryAgain({ decisionIssueId }: { decisionIssueId: string }) {
  const retry = useRetryHumidity();
  const missing = useRetryHumidityMissing();
  const refusedBefore = useRetryHumidityRefused();
  const lostPress = useRetryHumidityLost();
  const resetting = useResetting();
  const operationId = useRetryHumidityOperationId();
  const operation = useOperation(operationId);
  const following = !!operationId && operationRunning(operation.data);
  const inFlight = useRef(false);
  const last = useRef<Action | null>(null);
  useEffect(() => {
    if (operationId && !following) inFlight.current = false;
  }, [operationId, following]);

  if (missing)
    return (
      <Text size="sm" data-testid="humidity-retry-missing">
        {W.RETRY_NOT_AVAILABLE}
      </Text>
    );

  const press = () => {
    if (inFlight.current) return;
    inFlight.current = true;
    const lost = isLost(retry.error) || lostPress !== null;
    const action = lost ? (lostPress?.action ?? last.current ?? newAction()) : newAction();
    last.current = action;
    retry.mutate(
      { decisionIssueId, action },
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
  const message = refused
    ? refused instanceof ApiError
      ? refused.message
      : W.NO_ANSWER
    : ended?.state === 'failed'
      ? (ended.error?.message ?? W.NO_ANSWER)
      : null;
  return (
    <Group gap={8} wrap="wrap" className="hum-try-again">
      <Button
        size="xs"
        variant="default"
        onClick={press}
        loading={retry.isPending || following}
        disabled={retry.isPending || following || resetting}
        data-testid="humidity-try-again"
      >
        {W.TRY_AGAIN}
      </Button>
      {lostPress ? (
        <LostLine pressed={lostPress.pressed} words={W.LOST_RETRY} testId="humidity-try-again-lost" />
      ) : null}
      {message ? (
        <Text span size="xs" role="alert" c="red" data-testid="humidity-try-again-error">
          {message}
        </Text>
      ) : null}
    </Group>
  );
}

/**
 * A sentence with the tasks it names linked to them in Contrast's workflow view, the words staying the same: the
 * decision task by its number, and the inspection task the choice to inspect made, once the workflow tasks read name it.
 */
function TaskLinked({
  sentence,
  taskId,
  decisionIssueId,
}: {
  sentence: string;
  taskId: string | null;
  decisionIssueId: string;
}) {
  const tasks = useHeldAnswer<TaskList>(keys.tasks);
  const inspection = [...(tasks?.items ?? []), ...(tasks?.recent ?? [])].find(
    (t) =>
      t.kind === 'inspection' &&
      t.belongsTo.type === 'humidity_decision' &&
      t.belongsTo.decisionIssueId === decisionIssueId,
  );
  const inspectionWords = [H.AN_INSPECTION_TASK, H.AN_INSPECTION_TASK_LOWER].find((w) =>
    sentence.includes(w),
  );
  return (
    <TaskNamed
      sentence={sentence}
      tasks={[
        {
          words: taskId ? H.decisionTaskWords(taskId) : '',
          taskId,
          testId: 'humidity-decision-task',
        },
        {
          words: inspectionWords ?? '',
          taskId: inspection?.taskId ?? null,
          testId: 'humidity-inspection-task',
        },
      ]}
    />
  );
}

/**
 * The two options, each with what it means and what it does; `place` is the answer's name for the stock's place. While
 * the decision waits and this workspace may make it, the cards are the choice, as the shortage's are: one press chooses
 * a card, and the Decide button under them decides. Otherwise they are a list to read.
 */
export function Options({
  place,
  choice = null,
  onChoose,
  disabled = false,
}: {
  place: string;
  choice?: HumidityOptionId | null;
  onChoose?: (optionId: HumidityOptionId) => void;
  /** While a choice is being sent: the cards stay as they are, and none can be chosen. */
  disabled?: boolean;
}) {
  const options: { id: HumidityOptionId; name: string; means: string; does: string }[] = [
    { id: 'inspect', name: H.INSPECT, means: H.inspectMeans(place), does: H.INSPECT_DOES },
    { id: 'dismiss', name: H.DISMISS, means: H.DISMISS_MEANS, does: H.DISMISS_DOES },
  ];
  const headingId = useId();
  const group = useId();
  return (
    <div className="hum-block">
      <h3 className="hum-h3" id={headingId}>
        {H.OPTIONS}
      </h3>
      {onChoose ? (
        <div
          role="radiogroup"
          aria-labelledby={headingId}
          className="hum-options"
          data-testid="humidity-options"
        >
          {options.map((o) => {
            const id = `${group}-${o.id}`;
            const chosen = choice === o.id;
            return (
              <label
                key={o.id}
                className={`hum-option${disabled ? '' : ' hum-option-open'}${chosen ? ' hum-option-chosen' : ''}`}
                data-testid={`humidity-option-${o.id}`}
              >
                <input
                  type="radio"
                  className="hum-option-radio"
                  name={group}
                  value={o.id}
                  checked={chosen}
                  disabled={disabled}
                  onChange={() => onChoose(o.id)}
                  aria-labelledby={`${id}-name`}
                  aria-describedby={`${id}-means ${id}-does`}
                  data-testid={`humidity-radio-${o.id}`}
                />
                <span className="hum-option-head">
                  <span className="hum-option-mark" aria-hidden />
                  <strong id={`${id}-name`}>{o.name}</strong>
                </span>
                <span id={`${id}-means`}>{o.means}</span>
                <span id={`${id}-does`} className="hum-dim">
                  {o.does}
                </span>
              </label>
            );
          })}
        </div>
      ) : (
        <ul className="hum-options" aria-labelledby={headingId} data-testid="humidity-options">
          {options.map((o) => (
            <li key={o.id} className="hum-option" data-testid={`humidity-option-${o.id}`}>
              <strong>{o.name}</strong>
              <span>{o.means}</span>
              <span className="hum-dim">{o.does}</span>
            </li>
          ))}
        </ul>
      )}
    </div>
  );
}

/** The read-only line where this workspace may not decide, the options, the Decide group and the version's note. */
export function DecideArea({
  decision,
  mode,
  timeZone,
  place,
  withOptions = false,
}: {
  decision: HumidityDecision;
  mode: 'demo' | 'local' | undefined;
  timeZone?: string;
  place?: string;
  /** Draw the two options above, as the choice while the decision is open. */
  withOptions?: boolean;
}) {
  const decide = useDecideHumidity();
  const [comment, setComment] = useState('');
  const [pressed, setPressed] = useState<HumidityOptionId | null>(null);
  // The card chosen: nothing until the reader chooses, and nothing again for another decision.
  const [choice, setChoice] = useState<HumidityOptionId | null>(null);
  const [choiceFor, setChoiceFor] = useState(decision.decisionIssueId);
  if (choiceFor !== decision.decisionIssueId) {
    setChoiceFor(decision.decisionIssueId);
    setChoice(null);
  }
  const hintId = useId();
  const noteId = useId();
  const rowRef = useRef<HTMLDivElement>(null);
  const open = decision.state === 'awaiting_decision' && !decision.readOnly;
  const asked = !!timeZone && askedHere(decision);
  // Once a card is chosen, the Decide button under the cards is brought into view if it is not (on a phone it can sit
  // below the window's fold).
  useEffect(() => {
    const row = rowRef.current;
    if (!choice || !row) return;
    const box = row.getBoundingClientRect();
    if (box.top >= 0 && box.bottom + 16 <= window.innerHeight) return;
    const still = window.matchMedia?.('(prefers-reduced-motion: reduce)').matches ?? false;
    row.scrollIntoView?.({ block: 'nearest', behavior: still ? 'auto' : 'smooth' });
  }, [choice]);

  const send = (optionId: HumidityOptionId) => {
    setPressed(optionId);
    const typed = comment.trim();
    decide.mutate({
      decisionIssueId: decision.decisionIssueId,
      request: typed ? { optionId, comment: typed } : { optionId },
      action: newAction(),
    });
  };

  const error =
    decide.error && !isLost(decide.error)
      ? decide.error instanceof ApiError
        ? decide.error.message
        : W.NO_ANSWER
      : null;

  return (
    <>
      {/* Where this workspace may not decide, it says so before the cards, so that nobody presses one to find out. */}
      {decision.readOnly ? (
        <Group gap={6} wrap="nowrap" align="flex-start" className="hum-read-only">
          <IconLock size={16} aria-hidden className="hum-icon" />
          <Text size="sm" data-testid="humidity-read-only">
            {mode === 'demo' ? H.READ_ONLY_DEMO : H.READ_ONLY_WORKSPACE}
          </Text>
        </Group>
      ) : null}
      {withOptions ? (
        <Options
          place={place ?? H.THE_WAREHOUSE}
          choice={open ? choice : null}
          onChoose={open ? setChoice : undefined}
          disabled={decide.isPending}
        />
      ) : null}
      <div className="hum-block hum-decide-block">
        {open ? (
          <>
            <Group
              gap="sm"
              wrap="wrap"
              align="center"
              role="group"
              aria-label={H.DECIDE}
              className="hum-decide"
              data-testid="humidity-decide"
              ref={rowRef}
            >
              <Button
                onClick={() => choice && send(choice)}
                disabled={!choice || decide.isPending}
                loading={decide.isPending && pressed !== null && pressed === choice}
                aria-describedby={choice ? noteId : `${hintId} ${noteId}`}
                data-testid="humidity-decide-button"
              >
                {choice ? H.decideAs(choice === 'inspect' ? H.INSPECT : H.DISMISS) : H.DECIDE}
              </Button>
              {choice ? null : (
                <Text size="sm" fw={600} id={hintId} data-testid="humidity-decide-hint">
                  {H.CHOOSE_AN_OPTION}
                </Text>
              )}
              <Text size="sm" id={noteId} className="hum-decide-note" data-testid="humidity-decide-note">
                {H.DECIDE_NOTE} {SW.PRACTICE_RESET}
              </Text>
            </Group>
            <Textarea
              className="hum-comment"
              label={H.COMMENT}
              value={comment}
              onChange={(e) => setComment(e.currentTarget.value.slice(0, H.COMMENT_MAX))}
              maxLength={H.COMMENT_MAX}
              autosize
              minRows={1}
              maxRows={4}
              disabled={decide.isPending}
              data-testid="humidity-comment"
            />
          </>
        ) : null}
        {asked ? (
          // Where the buttons were: what was asked, when, and the task it made, as the shortage's decided line says it.
          <Group gap="xs" wrap="nowrap" align="flex-start" data-testid="humidity-asked">
            {decision.state === 'decided' ? (
              <IconCircleCheck size={18} aria-hidden className="hum-icon" />
            ) : (
              <Loader size={14} aria-hidden />
            )}
            <Hint label={W.ACTION_TIME_TITLE}>
              <Text fw={600} role="status">
                <TaskLinked
                  sentence={stateSentence(decision, timeZone!, place)}
                  taskId={decision.workflowTaskId ?? null}
                  decisionIssueId={decision.decisionIssueId}
                />
              </Text>
            </Hint>
          </Group>
        ) : null}
        {decision.state === 'failed' && !decision.readOnly && canRetryHumidity() ? (
          // The way out: the panel's state line above says once what happened.
          <Group gap="sm" align="center" wrap="wrap" data-testid="humidity-failed">
            <HumidityTryAgain decisionIssueId={decision.decisionIssueId} />
          </Group>
        ) : null}
        {/* A decision that failed says so in its own sentence, and nothing else beside it. */}
        {isLost(decide.error) && decision.state !== 'failed' ? (
          <LostLine pressed={decide.context} words={W.LOST_DECIDE} testId="humidity-lost" />
        ) : null}
        {error ? (
          <Alert
            role="alert"
            color="red"
            variant="light"
            icon={<IconAlertTriangle size={18} aria-hidden />}
            data-testid="humidity-error"
          >
            {error}
          </Alert>
        ) : null}
        <Text size="sm" c="dimmed" data-testid="humidity-version-note">
          {H.VERSION_NOTE}
        </Text>
      </div>
    </>
  );
}
