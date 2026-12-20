// The frame every decision task's form shares: what Contrast knows around the decision, then one card per choice of
// its issue, by letter, each with what it does and a button that answers the task; from the press until the product
// has answered, the strip that says the choice is being recorded; once answered, the strip that says what was decided.
import { Anchor, Badge, Button, Group, Loader, Text } from '@mantine/core';
import { IconCircleCheck, IconInfoCircle, IconLock } from '@tabler/icons-react';
import { useEffect, useId, useRef, useState, type ReactNode } from 'react';
import type { Task } from '@/api/types';
import * as W from '@/api/words';
import { Details } from '@/panels/Details';
import * as T from './words';

/** One choice of the issue, as its card draws it. */
export interface ChoiceCard {
  letter: string;
  optionId: string;
  name: string;
  /** What the choice does, in the words the issue's own view gives it. */
  lines: string[];
  /** The rules' pick, tagged as the shortage view tags it. */
  pick?: boolean;
  /** What it gains and costs, where the issue's own view works it out, with the condition both hold under. */
  trade?: { gains: string; costs: string; condition: string };
}

/**
 * Where the form stands: what it draws in place of the choices, or beside them. A recording strip may say it in its own
 * line (a task whose answers are its own actions, not an issue's choices); a read-only form draws the choices with no
 * button and says why once.
 */
export type FormStage =
  | { stage: 'choose' }
  | {
      stage: 'recording';
      pressed: { choice: string; time: string } | null;
      others: ChoiceCard[];
      line?: string;
    }
  | { stage: 'read_only'; line: string }
  | { stage: 'done'; line: string; elsewhere: boolean; details?: string[] }
  | { stage: 'ended'; line: string; details?: string[] }
  | { stage: 'still'; line: string; busy?: boolean; retry?: () => void };

/** A link from a strip to the place the decision is shown in full. */
export interface PlaceLink {
  href: string;
  words: string;
}

/**
 * Whether the task was seen open on this page and the product then answered it with no press sent from this page: a
 * press here, or the reader's own choice shown as being recorded anywhere on the page, counts as sent.
 */
export function useAnsweredElsewhere(task: Task, sent: boolean): boolean {
  const [seen, setSeen] = useState({ open: task.open, sent });
  if ((task.open && !seen.open) || (sent && !seen.sent))
    setSeen({ open: seen.open || task.open, sent: seen.sent || sent });
  return !task.open && seen.open && !seen.sent && !sent;
}

export function ChoiceForm({
  task,
  around,
  sentence,
  cards,
  stage,
  place,
  pending,
  onPress,
  below,
  choose,
  after,
  note,
  decided = null,
}: {
  task: Task;
  /** What Contrast knows around the decision, drawn above the choices. */
  around: ReactNode;
  /** The sentence under the group's heading: how a press reaches the product. */
  sentence: string;
  cards: ChoiceCard[];
  stage: FormStage;
  place: PlaceLink;
  /** The choice whose press waits for its answer. */
  pending: string | null;
  onPress: (card: ChoiceCard) => void;
  /** Under the form: a refusal in the route's own words, or what the page knows of an answer that was lost. */
  below?: ReactNode;
  /**
   * In place of the choices' cards, for a task whose buttons are its own actions: drawn while the form waits for a
   * press. A button in it marked `data-task-press` takes its own place away when pressed, so the focus then follows the
   * press to the strip, as for a choice.
   */
  choose?: ReactNode;
  /** Last, under everything the form says: what Contrast knows that would push the buttons down if drawn above them. */
  after?: ReactNode;
  /** Beside the Decide button: what the press does and that it is final, for the card chosen (or none yet). */
  note?: (card: ChoiceCard | null) => string;
  /** Once decided: the choice the task was answered with and when, for its card's label. */
  decided?: { optionId: string; time: string | null } | null;
}) {
  const headingId = useId();
  const sentenceId = useId();
  const noteId = useId();
  const hintId = useId();
  // The card chosen: nothing until the reader chooses; choosing decides nothing, the one button under the cards does.
  const [chosenId, setChosenId] = useState<string | null>(null);
  const chosen = cards.find((c) => c.optionId === chosenId) ?? null;
  // Once the press is sent or the task answered, the cards stay, greyed, and the chosen one says it is the decision.
  const settled = stage.stage === 'recording' || stage.stage === 'done';
  const settledId = settled ? (decided?.optionId ?? null) : null;
  const settledCards = settled ? cards : [];
  // A press here takes its button away: the focus then goes to the strip that says what became of it, not to the page.
  const pressedHere = useRef(false);
  const live = useRef<HTMLDivElement>(null);
  useEffect(() => {
    if (!pressedHere.current || stage.stage === 'choose') return;
    pressedHere.current = false;
    live.current?.focus({ preventScroll: true });
  }, [stage.stage]);
  return (
    <div className="task-form" data-testid="task-form" data-stage={stage.stage}>
      {around}
      {stage.stage === 'choose' && choose ? (
        <div
          onClickCapture={(e) => {
            if (e.target instanceof Element && e.target.closest('[data-task-press]'))
              pressedHere.current = true;
          }}
        >
          {choose}
        </div>
      ) : null}
      {stage.stage === 'read_only' && cards.length > 0 ? (
        <section className="task-choose" aria-labelledby={headingId} data-testid="task-read-only-choices">
          <h3 className="task-h3" id={headingId}>
            {T.choicesOf(task.taskId)}
          </h3>
          <div className="task-choices">
            {cards.map((c) => (
              <div
                key={c.optionId}
                className={`task-choice task-option${c.pick ? ' task-choice-pick' : ''}`}
                data-testid={`task-choice-${c.letter}`}
              >
                <CardBody card={c} />
              </div>
            ))}
          </div>
        </section>
      ) : null}
      {stage.stage === 'read_only' ? (
        <Group
          gap={6}
          wrap="nowrap"
          align="flex-start"
          className="task-still"
          data-testid="task-read-only-line"
        >
          <IconLock size={16} aria-hidden />
          <Text size="sm" data-testid="task-read-only">
            {stage.line}
          </Text>
        </Group>
      ) : null}
      {stage.stage === 'choose' && !choose ? (
        <section className="task-choose" aria-labelledby={headingId}>
          <h3 className="task-h3" id={headingId}>
            {T.chooseOne(task.taskId)}
          </h3>
          <Text size="sm" id={sentenceId} className="task-choose-sentence" data-testid="task-choose-sentence">
            {sentence}
          </Text>
          <div
            role="radiogroup"
            aria-labelledby={headingId}
            aria-describedby={sentenceId}
            className="task-choices"
            data-testid="task-choices"
          >
            {cards.map((c) => (
              <label
                key={c.optionId}
                className={`task-choice task-option task-choice-open${c.pick ? ' task-choice-pick' : ''}${chosenId === c.optionId ? ' task-choice-chosen' : ''}`}
                data-testid={`task-choice-${c.letter}`}
              >
                <input
                  type="radio"
                  className="task-choice-radio"
                  name={headingId}
                  value={c.optionId}
                  checked={chosenId === c.optionId}
                  disabled={pending !== null}
                  onChange={() => setChosenId(c.optionId)}
                  aria-label={T.choiceButton(c.letter, c.name)}
                  data-testid={`task-radio-${c.letter}`}
                />
                <CardBody card={c} mark />
              </label>
            ))}
          </div>
          <Group
            gap="sm"
            wrap="wrap"
            align="center"
            className="task-decide-row"
            role="group"
            aria-label={W.DECIDE}
          >
            <Button
              size="md"
              onClick={() => {
                if (!chosen) return;
                pressedHere.current = true;
                onPress(chosen);
              }}
              loading={pending !== null && pending === chosen?.optionId}
              disabled={!chosen || pending !== null}
              aria-describedby={chosen ? noteId : `${hintId} ${noteId}`}
              data-testid="task-decide"
            >
              {chosen ? T.decideAs(chosen.name) : W.DECIDE}
            </Button>
            {chosen ? null : (
              <Text size="sm" fw={600} id={hintId} data-testid="task-decide-hint">
                {T.CHOOSE_A_CARD}
              </Text>
            )}
            {note ? (
              <Text size="sm" id={noteId} className="task-decide-note" data-testid="task-decide-note">
                {note(chosen)}
              </Text>
            ) : null}
          </Group>
        </section>
      ) : null}
      {settledCards.length > 0 ? (
        <section className="task-choose" aria-labelledby={headingId} data-testid="task-settled-choices">
          <h3 className="task-h3" id={headingId}>
            {T.choicesOf(task.taskId)}
          </h3>
          <div className="task-choices">
            {cards.map((c) => (
              <div
                key={c.optionId}
                className={`task-choice task-option${c.pick ? ' task-choice-pick' : ''}${c.optionId === settledId ? ' task-choice-chosen' : ' task-choice-greyed'}`}
                data-testid={`task-choice-${c.letter}`}
                data-chosen={c.optionId === settledId || undefined}
              >
                <CardBody
                  card={c}
                  label={
                    c.optionId === settledId
                      ? stage.stage === 'done'
                        ? T.yourDecision(decided?.time ?? null)
                        : T.SAVING_DECISION
                      : null
                  }
                />
              </div>
            ))}
          </div>
        </section>
      ) : null}
      <div aria-live="polite" className="task-live" ref={live} tabIndex={-1} data-testid="task-live">
        {stage.stage === 'recording' ? (
          <div className="task-strip" data-state="released" data-testid="task-recording">
            <Loader size={18} aria-hidden className="task-strip-icon" />
            <Text size="sm" className="task-strip-text">
              {stage.line ?? T.recordingLine(task.taskId, stage.pressed)}
            </Text>
          </div>
        ) : stage.stage === 'done' ? (
          <div className="task-strip" data-state="ready" data-testid="task-done">
            <IconCircleCheck size={18} aria-hidden className="task-strip-icon" />
            <span className="tasks-state" data-state="ready">
              {T.DONE}
            </span>
            <div className="task-strip-text">
              <Text size="sm" data-testid="task-done-line">
                {stage.line}
              </Text>
              <Details lines={stage.details ?? []} testId="task-done-ids" />
              {stage.elsewhere ? (
                <Text size="sm" mt={4} data-testid="task-elsewhere">
                  <span className="tasks-state" data-state="neutral">
                    {T.ANSWERED_ELSEWHERE}
                  </span>{' '}
                  {T.ANSWERED_ELSEWHERE_LINE}
                </Text>
              ) : null}
            </div>
            <Anchor href={place.href} size="sm" className="task-strip-link">
              {place.words}
            </Anchor>
          </div>
        ) : stage.stage === 'ended' ? (
          <div className="task-strip" data-state="neutral" data-testid="task-ended">
            <IconInfoCircle size={18} aria-hidden className="task-strip-icon" />
            <div className="task-strip-text">
              <Text size="sm" data-testid="task-ended-line">
                {stage.line}
              </Text>
              <Details lines={stage.details ?? []} testId="task-ended-ids" />
            </div>
            <Anchor href={place.href} size="sm" className="task-strip-link">
              {place.words}
            </Anchor>
          </div>
        ) : stage.stage === 'still' ? (
          <Group gap="xs" wrap="nowrap" align="flex-start" className="task-still" data-testid="task-still">
            {stage.busy ? <Loader size={14} aria-hidden /> : <IconInfoCircle size={16} aria-hidden />}
            <Text size="sm">
              {stage.line}
              {stage.busy ? null : stage.retry ? (
                <>
                  {' '}
                  <Anchor component="button" type="button" size="sm" onClick={stage.retry}>
                    {W.TRY_AGAIN}
                  </Anchor>
                </>
              ) : (
                <>
                  {' '}
                  <Anchor href={place.href} size="sm">
                    {place.words}
                  </Anchor>
                </>
              )}
            </Text>
          </Group>
        ) : null}
      </div>
      {below}
      {after}
    </div>
  );
}

/**
 * A choice's letter with its tags (the reader's decision, the rules' pick) in one row, as on the shortage view's cards,
 * its name the card's whole width under them, then what it does and, where worked out, what it gains and costs.
 */
function CardBody({
  card: c,
  label = null,
  mark = false,
}: {
  card: ChoiceCard;
  label?: string | null;
  /** On a card that can be chosen: the circle that shows whether it is the one chosen. */
  mark?: boolean;
}) {
  return (
    <>
      <div className="task-choice-head">
        {mark ? <span className="task-choice-mark" aria-hidden /> : null}
        <span className="task-letter" aria-hidden>
          {c.letter}
        </span>
        {label ? (
          <Badge
            variant="light"
            color="green"
            radius="xl"
            tt="none"
            data-testid="task-your-decision"
            leftSection={<IconCircleCheck size={13} aria-hidden />}
          >
            {label}
          </Badge>
        ) : null}
        {c.pick ? (
          <Badge
            variant="outline"
            color="gray"
            radius="xl"
            tt="none"
            className="task-choice-pick-tag"
            leftSection={<IconCircleCheck size={13} aria-hidden />}
          >
            {W.RULES_PICK}
          </Badge>
        ) : null}
      </div>
      <Text fw={700} className="task-choice-name">
        {c.name}
      </Text>
      <div className="task-choice-lines">
        {c.lines.map((line) => (
          <Text size="sm" key={line}>
            {line}
          </Text>
        ))}
        {c.trade ? (
          <>
            <div className="task-trade" data-testid={`task-trade-${c.letter}`}>
              <Text className="task-trade-line">
                <span className="task-trade-label">{T.GAINS}</span> {c.trade.gains}
              </Text>
              <Text className="task-trade-line">
                <span className="task-trade-label">{T.COSTS}</span> {c.trade.costs}
              </Text>
            </div>
            <Text size="xs" c="dimmed">
              {c.trade.condition}
            </Text>
          </>
        ) : null}
      </div>
    </>
  );
}
