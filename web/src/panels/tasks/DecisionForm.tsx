// The form of a decision task on a shortage. The task has no actions of its own: its buttons are the choices of the
// shortage's decision issue, by letter, each with what it does as the shortage view says it, and the rules' pick
// tagged. A press decides through the shortage view's own decision call, with the same issue, evidence revision and
// option, so pressing here and pressing Decide in the shortage view are one and the same act.
import { Alert, Box, Button, Text } from '@mantine/core';
import { IconAlertTriangle } from '@tabler/icons-react';
import { useState } from 'react';
import { ApiError, newAction, type Action } from '@/api/client';
import { actionTime, percent, quantityWithUnit, sentenceDate, shortPartName } from '@/api/format';
import { keys, useDecide, useShortage } from '@/api/hooks';
import { isLost } from '@/api/ownChange';
import { lostByPartOf, type OptionId, type ShortageDetail, type Task } from '@/api/types';
import * as W from '@/api/words';
import { LostLine } from '@/panels/LostLine';
import { firstLateShipment } from '@/panels/shortage/FixBlock';
import { issueDetail } from '@/panels/shortage/afterWords';
import { inboundStatusInSentence } from '@/panels/shortage/inbound';
import * as SW from '@/panels/shortage/words';
import { ChoiceForm, useAnsweredElsewhere, type ChoiceCard, type FormStage } from './ChoiceForm';
import { belongsHref } from './parts';
import { useReadSinceClosed, useRecording } from './state';
import * as T from './words';

/** Answers that keep the press for a retry with the same key, as the shortage view's Decide row does. */
const RETRYABLE = new Set(['workspace_busy', 'production_stopped']);

/**
 * What Contrast knows around the task: the shipment the shortage view weighs first, and the way to the shortage. What
 * receiving each choice's shipment gains and costs is on that choice's card.
 */
function Around({ detail, href }: { detail: ShortageDetail; href: string }) {
  const ship = firstLateShipment(detail);
  if (!ship) return null;
  const planningDate = detail.context.planningDate;
  const qty = ship.lines
    .filter((l) => l.partId === detail.shortage.partId)
    .reduce((n, l) => n + l.quantity, 0);
  return (
    <section className="task-around" aria-label={T.AROUND_HEADING} data-testid="task-around">
      <Text size="sm" fw={600} data-testid="task-around-shipment">
        {W.fixShipmentLine({
          supplierName: ship.supplierName,
          what: quantityWithUnit(qty, detail.shortage.partName),
          promised: sentenceDate(ship.committed, planningDate),
          status: inboundStatusInSentence(ship, planningDate),
        })}
      </Text>
      <a href={href} className="task-around-link" data-testid="task-see-shortage">
        {T.SEE_SHORTAGE}
      </a>
    </section>
  );
}

/** What each choice does, as the shortage view's list of options says it, with its shipment and ingredient named. */
function linesOf(detail: ShortageDetail, optionId: OptionId): string[] {
  const option = detail.shortage.decisionIssue?.options.find((o) => o.optionId === optionId);
  if (!option) return [];
  const ship = option.shipmentId
    ? detail.evidence.inbound.find((s) => s.shipmentId === option.shipmentId)
    : null;
  const { partId, partName } = detail.shortage;
  const qty = ship ? ship.lines.filter((l) => l.partId === partId).reduce((n, l) => n + l.quantity, 0) : 0;
  const lines = [
    T.namedShipment(
      option.sentence,
      ship && qty > 0
        ? T.shipmentFrom(quantityWithUnit(qty, partName), ship.supplierName)
        : T.shipmentOfPart(shortPartName(partName, false)),
    ),
  ];
  const record = optionId === 'chase_supplier' && ship ? ship.supplierRecord : null;
  if (record)
    lines.push(
      W.supplierRecordLine({
        committed: { ...record.onTimeCommitted, text: percent(record.onTimeCommitted) },
        requested: { ...record.onTimeRequested, text: percent(record.onTimeRequested) },
      }),
    );
  return lines;
}

/**
 * What a choice about a shipment gains and costs: the effect of receiving its shipment, where the shortage view works it
 * out, for asking the dock and for chasing the supplier alike. Holding names no shipment, so it shows none.
 */
function tradeOf(detail: ShortageDetail, optionId: OptionId): ChoiceCard['trade'] {
  if (optionId !== 'ask_dock' && optionId !== 'chase_supplier') return undefined;
  const option = detail.shortage.decisionIssue?.options.find((o) => o.optionId === optionId);
  const ship = option?.shipmentId
    ? detail.evidence.inbound.find((s) => s.shipmentId === option.shipmentId)
    : null;
  const e = ship?.whatItFrees;
  if (!e?.computed || e.ordersGained === null || e.ordersLost === null) return undefined;
  return {
    gains: T.gainsLine(e.ordersGained, e.basketsGained ?? 0),
    costs: T.costsLine(e.ordersLost, e.basketsLost ?? 0, lostByPartOf(e)),
    condition: T.ifReceived(W.FIX_CONDITION),
  };
}

export function ShortageDecisionForm({ task, timeZone }: { task: Task; timeZone: string }) {
  const belongs = task.belongsTo;
  const episodeId = belongs.type === 'decision_issue' ? belongs.episodeId : '';
  const shortage = useShortage(episodeId);
  const decide = useDecide(episodeId);
  const recording = useRecording(task);
  const readSince = useReadSinceClosed(task, keys.shortage(episodeId), shortage);
  const [pressed, setPressed] = useState<{ optionId: OptionId; action: Action; at: number } | null>(null);
  // A press the route refused sent nothing: the task answered after it was answered elsewhere.
  const sent = recording || (pressed !== null && !(decide.error instanceof ApiError));
  const elsewhere = useAnsweredElsewhere(task, sent);
  const href = belongsHref(task);
  const place = { href, words: T.SEE_SHORTAGE };
  if (belongs.type !== 'decision_issue') return null;

  const detail = shortage.data;
  const issue =
    detail?.shortage.decisionIssue?.decisionIssueId === belongs.decisionIssueId
      ? detail.shortage.decisionIssue
      : null;
  // The choices the task takes, in letter order, each one the issue still holds as legal: one not legal is not drawn.
  const cards: ChoiceCard[] = (task.choices ?? [])
    .filter((c) => !issue || issue.options.some((o) => o.optionId === c.optionId && o.legal))
    .map((c) => ({
      letter: c.letter,
      optionId: c.optionId,
      name: c.name,
      lines: detail ? linesOf(detail, c.optionId as OptionId) : [],
      trade: detail ? tradeOf(detail, c.optionId as OptionId) : undefined,
      pick: !!detail && detail.evidence.rulesPick === c.optionId,
    }));
  const nameOf = (letter: string) => task.choices?.find((c) => c.letter === letter)?.name ?? null;

  const send = (optionId: OptionId, action: Action) => {
    if (!issue) return;
    setPressed({ optionId, action, at: Date.now() });
    decide.mutate({
      request: { decisionIssueId: issue.decisionIssueId, evidenceRevision: issue.evidenceRevision, optionId },
      action,
    });
  };

  let stage: FormStage;
  // The card the decision names, for its label once the press is sent or the task answered.
  let decided: { optionId: string; time: string | null } | null = null;
  // A task the product has closed with one of its choices waits for Contrast's own read of the shortage, asked after the
  // decision, before it says Done: the product closes the task before Contrast records the decision, and a read held from
  // before says nothing of it. A read that failed says so, with Try again. A choice still read as being decided is drawn
  // as being recorded, below.
  if (!task.open && !readSince && issue?.state !== 'deciding' && task.answer && nameOf(task.answer)) {
    stage = shortage.isError
      ? {
          stage: 'still',
          line: T.closedShortageNotRead(task.taskId, task.answer),
          retry: () => void shortage.refetch(),
        }
      : { stage: 'still', line: T.LOADING_SHORTAGE, busy: true };
  } else if (!task.open && issue?.state !== 'deciding') {
    // A closed task whose issue still reads deciding is drawn as being recorded, below, until the issue reads decided.
    const name = task.answer ? nameOf(task.answer) : null;
    if (task.answer && name) {
      const when = issue?.chosen?.decidedAt ?? task.completedAt;
      // The product's issue id is under the line, behind "Details", for whoever checks it in the product.
      const closed =
        issue?.state === 'decided' && issue.productIssueUid ? [issueDetail(issue.productIssueUid)] : [];
      const answered = task.choices?.find((c) => c.letter === task.answer);
      decided = answered
        ? { optionId: answered.optionId, time: when ? actionTime(when, timeZone) : null }
        : null;
      stage = {
        stage: 'done',
        line:
          `${when ? W.decidedLine(actionTime(when, timeZone), name, task.answer) : ''} ` +
          `${T.taskAnswered(task.taskId, task.answer)}`.trim(),
        elsewhere,
        details: closed,
      };
    } else if (task.answer && task.answer !== 'Withdrawn') {
      // Answered in the product's own worklist with something that is not one of the issue's choices.
      stage = { stage: 'ended', line: W.ANSWERED_IN_WORKLIST };
    } else stage = { stage: 'still', line: '', busy: false };
  } else if (task.readOnly) {
    // The demo's shared view answers nothing: the choices with no button, and why, once.
    stage = { stage: 'read_only', line: T.READ_ONLY_SHARED };
  } else if (recording || (issue && (issue.state === 'deciding' || issue.state === 'decided'))) {
    const mine = pressed ? task.choices?.find((c) => c.optionId === pressed.optionId) : null;
    const chosen = issue?.chosen ? task.choices?.find((c) => c.optionId === issue.chosen!.optionId) : null;
    const shown = mine ?? chosen ?? null;
    const at = mine ? new Date(pressed!.at).toISOString() : (issue?.chosen?.decidedAt ?? null);
    decided = shown ? { optionId: shown.optionId, time: null } : null;
    stage = {
      stage: 'recording',
      pressed:
        shown && at
          ? { choice: T.choiceButton(shown.letter, shown.name), time: actionTime(at, timeZone) }
          : null,
      others: cards.filter((c) => c.optionId !== shown?.optionId),
    };
  } else if (!detail) {
    stage = shortage.isError
      ? { stage: 'still', line: T.SHORTAGE_NOT_READ, retry: () => void shortage.refetch() }
      : { stage: 'still', line: T.LOADING_SHORTAGE, busy: true };
  } else if (issue?.state === 'failed') {
    stage = { stage: 'still', line: W.failedSentence(issue.failureCause, !!issue.chosen) };
  } else if (
    !issue ||
    issue.state !== 'awaiting_decision' ||
    detail.evidence.evidenceChanged ||
    cards.length === 0
  ) {
    stage = { stage: 'still', line: T.NOT_DECIDABLE_SHORTAGE };
  } else stage = { stage: 'choose' };

  const error = decide.error instanceof ApiError ? decide.error : null;
  const below =
    isLost(decide.error) && issue?.state !== 'failed' ? (
      <LostLine pressed={decide.context} words={W.LOST_DECIDE} />
    ) : error && stage.stage === 'choose' ? (
      <Alert
        role="alert"
        color="red"
        mt="sm"
        icon={<IconAlertTriangle size={18} aria-hidden />}
        title={error.message}
        data-testid="task-refused"
      >
        {RETRYABLE.has(error.code) && pressed ? (
          <Button
            size="xs"
            variant="light"
            color="red"
            onClick={() => send(pressed.optionId, pressed.action)}
          >
            {W.TRY_AGAIN}
          </Button>
        ) : null}
      </Alert>
    ) : null;

  // A closed task with no answer of its own shows no form: its facts say it.
  if (stage.stage === 'still' && stage.line === '') return null;
  // Where this page may decide, the note says it is practice, as the shortage view's note does.
  const practice = task.readOnly ? '' : ` ${SW.PRACTICE_RESET}`;
  return (
    <ChoiceForm
      task={task}
      around={detail ? <Around detail={detail} href={href} /> : null}
      sentence={T.CHOOSE_SHORTAGE}
      cards={cards}
      stage={stage}
      place={stage.stage === 'ended' ? { href, words: T.TRY_IN_SHORTAGE } : place}
      pending={decide.isPending ? (pressed?.optionId ?? null) : null}
      onPress={(c) => send(c.optionId as OptionId, newAction())}
      note={(c) =>
        `${SW.decisionRecords((c?.optionId as OptionId | undefined) ?? null)} ${SW.DECISION_FINAL}${practice}`
      }
      decided={decided}
      below={below ? <Box mt="sm">{below}</Box> : null}
    />
  );
}
