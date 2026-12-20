import { Alert, Box, Button, Group, Loader, Text } from '@mantine/core';
import { IconAlertTriangle, IconCircleCheck } from '@tabler/icons-react';
import { useMutationState, type MutationState } from '@tanstack/react-query';
import { useEffect, useId, useLayoutEffect, useRef, useState, type ReactNode, type RefObject } from 'react';
import { ApiError, newAction, type Action } from '@/api/client';
import { actionTime, unitsName } from '@/api/format';
import { decideKey, useAnalyse, useAnalysisAsked, useDecide } from '@/api/hooks';
import type { DecideRequest, InboundView, OptionId, ShortageDetail } from '@/api/types';
import { isLost } from '@/api/ownChange';
import * as W from '@/api/words';
import { Details } from '@/panels/Details';
import { LostLine } from '@/panels/LostLine';
import { ProductHeldLink } from '@/panels/product';
import { SEE_ISSUE } from '@/panels/product/words';
import { Hint } from '@/kit/components/Hint';
import { backToBoardPressed, homeAddress, markReturn } from '@/routes';
import { DockBrief } from './DockBrief';
import { NotHereYetButton, NotHereYetPanel } from './NotHereYet';
import { gainedDueNowOf, suggestedShipment } from './inbound';
import { Options } from './OptionsAndProposal';
import {
  NOTHING_SENT_OR_RELEASED,
  decidedHint,
  decisionSaved,
  issueDetail,
  nextAct,
  recordReceiptOf,
  zonedDecided,
} from './afterWords';
import { controlShipment } from './packsWords';
import { recordReceiptFrom } from './receiptWords';
import { useSavingLine } from './savingLine';
import { TryAgain } from './TryAgain';
import * as P from './words';

/** Answers that keep the action for a retry with the same key. */
const RETRYABLE = new Set(['workspace_busy', 'production_stopped']);

/**
 * The decision and its states: the option cards, of which the reader chooses one, and under them the one button that
 * decides it, while the decision issue waits for a decision; else what the product and Contrast have recorded. `held`: the proposal shown is one kept after the evidence moved, so it cannot be
 * decided on.
 */
export function DecisionArea({
  detail,
  timeZone,
  onRefresh,
  held = false,
  onRecordShipment,
}: {
  detail: ShortageDetail;
  timeZone: string;
  onRefresh: () => void;
  held?: boolean;
  /** After a decision about a shipment: opens that shipment's receipt, the dialog its row's "Record receipt" opens. */
  onRecordShipment?: (shipmentId: string) => void;
}) {
  const { shortage, evidence, context } = detail;
  const issue = shortage.decisionIssue;
  const decide = useDecide(shortage.episodeId);
  const analyse = useAnalyse(shortage.episodeId);
  // Outside the base workspace nothing analyses a shortage until it is asked: opening the view asks once, so the
  // board's "Open to analyse." is true. Asked before the view is first painted, so it never says "Analysing" unasked.
  const asked = useAnalysisAsked(detail);
  const askOnOpen = context.kind !== 'base' && shortage.state === 'decision_required' && !issue && !held;
  const askedOnOpen = useRef(false);
  const ask = analyse.mutate;
  useLayoutEffect(() => {
    if (!askOnOpen || askedOnOpen.current) return;
    askedOnOpen.current = true;
    ask(newAction());
  }, [askOnOpen, ask]);
  const [pending, setPending] = useState<{ optionId: OptionId; action: Action } | null>(null);
  // The option chosen on the cards: nothing until the reader chooses, and nothing again for a new decision issue.
  const [choice, setChoice] = useState<OptionId | null>(null);
  const [choiceFor, setChoiceFor] = useState(issue?.decisionIssueId);
  if (choiceFor !== issue?.decisionIssueId) {
    setChoiceFor(issue?.decisionIssueId);
    setChoice(null);
  }
  const hintId = useId();
  const noteId = useId();
  const nextLineId = useId();
  const whyId = useId();
  // "Not here yet" after "Ask the dock" is decided: open for the decision issue it was opened on, and for no other.
  const notHereId = useId();
  const [notHereFor, setNotHereFor] = useState<string | null>(null);
  // The issue a choice was sent for. The answer to a choice comes before the issue reads "deciding", so until the
  // issue moves on (or the choice is refused) the area says the choice is being saved and the buttons stay off: they
  // never come back for a moment between the answer and the next read.
  const [sentFor, setSentFor] = useState<string | null>(null);
  // Once the issue has moved on, a choice sent before is no longer waited for (the issue state as last drawn is kept,
  // so the change is seen while drawing).
  const issueState = issue?.state;
  const [drawnState, setDrawnState] = useState(issueState);
  if (issueState !== drawnState) {
    setDrawnState(issueState);
    if (issueState !== 'awaiting_decision') setSentFor(null);
  }
  const saving =
    !!issue && sentFor === issue.decisionIssueId && issue.state === 'awaiting_decision' && !decide.isError;
  // The saving line, which changes once it has stood for the minute it names.
  const savingLine = useSavingLine(issue?.state === 'deciding' || saving);
  // A decision this page showed as not confirmed, kept so that once Supply Chain Orchestrator turns out to have
  // recorded it after all, the decided line says so rather than read as if nothing had happened between.
  const [unconfirmedSeen, setUnconfirmedSeen] = useState<string | null>(null);
  if (issue?.state === 'failed' && issue.chosen && unconfirmedSeen !== issue.decisionIssueId)
    setUnconfirmedSeen(issue.decisionIssueId);

  // The Decided line that answers the reader's own press here. The pressed button is gone by then, so the line takes
  // the focus the button lost; and its explanation stays shut until the reader leaves the line, so nothing opens
  // over the cards under a pointer that only rests where the button was.
  const [ownFor, setOwnFor] = useState<string | null>(null);
  const decidedRef = useRef<HTMLParagraphElement>(null);
  const afterRef = useRef<HTMLDivElement>(null);
  const ownDecided = issue?.state === 'decided' && ownFor === issue.decisionIssueId;
  // The decision's result and the next step come into view together once the reader's own decision is recorded.
  const shown = useRef<string | null>(null);
  useEffect(() => {
    const line = decidedRef.current;
    if (!ownDecided || !line || !issue || shown.current === issue.decisionIssueId) return;
    const step =
      afterRef.current?.querySelector<HTMLElement>('[data-testid="next-step"]') ?? afterRef.current;
    // Until the next step is on the page there is nothing to bring into view with the line: a later answer tries again.
    if (!step) return;
    shown.current = issue.decisionIssueId;
    showResult(line, step);
  }, [ownDecided, issue]);
  useEffect(() => {
    const line = decidedRef.current;
    if (!ownDecided || !line) return;
    if (!document.activeElement || document.activeElement === document.body)
      line.focus({ preventScroll: true });
    const left = () => setOwnFor(null);
    line.addEventListener('pointerleave', left);
    line.addEventListener('blur', left);
    return () => {
      line.removeEventListener('pointerleave', left);
      line.removeEventListener('blur', left);
    };
  }, [ownDecided]);

  const send = (optionId: OptionId, action: Action) => {
    if (!issue) return;
    setPending({ optionId, action });
    setSentFor(issue.decisionIssueId);
    setOwnFor(issue.decisionIssueId);
    decide.mutate({
      request: { decisionIssueId: issue.decisionIssueId, evidenceRevision: issue.evidenceRevision, optionId },
      action,
    });
  };

  const refresh = () => {
    // Outside the base workspace a refresh asks for a new analysis first; in it the next one comes by itself.
    if (context.kind !== 'base') analyse.mutate(newAction(), { onSettled: onRefresh });
    else onRefresh();
  };

  // A choice pressed elsewhere on the page (on its decision task) and refused is said here too, where the reader may
  // have gone before its answer came: the latest press on this issue, if it was refused.
  const latest = useMutationState({
    filters: { mutationKey: decideKey(shortage.episodeId) },
    select: (m) => m.state as MutationState<unknown, Error, { request: DecideRequest; action: Action }>,
  }).at(-1);
  const refusedElsewhere =
    latest?.error instanceof ApiError && latest.variables?.request.decisionIssueId === issue?.decisionIssueId
      ? latest.error
      : null;
  const error = decide.error instanceof ApiError ? decide.error : refusedElsewhere;
  const legal = [...(issue?.options ?? [])]
    .filter((o) => o.legal)
    .sort((a, b) => a.letter.localeCompare(b.letter));
  let body: ReactNode = null;
  // Whether the cards can be chosen now, and else the option the decision being saved or made names.
  let offering = false;
  let marked: OptionId | null = null;
  // Whether the proposal the cards show is older than the evidence: then no card shows a figure.
  let stale = false;
  const rowRef = useRef<HTMLDivElement>(null);

  if (shortage.state === 'resolved' || issue?.state === 'cancelled') {
    body = <Text>{W.CLOSED_RESOLVED}</Text>;
  } else if (!issue && analyse.isError && !analyse.isPending) {
    // The analysis could not be asked for (a visitor's limit, a stopped production): why, and the way to ask again.
    body = (
      <Alert
        role="alert"
        color="yellow"
        icon={<IconAlertTriangle size={18} aria-hidden />}
        title={analyse.error instanceof ApiError ? analyse.error.message : W.NO_ANSWER}
        data-testid="analyse-error"
      >
        <Button size="xs" variant="light" onClick={() => analyse.mutate(newAction())}>
          {W.TRY_AGAIN}
        </Button>
      </Alert>
    );
  } else if (!issue) {
    body = (
      <Group gap="xs" role="status" aria-busy={!asked}>
        <Loader size={14} aria-hidden />
        {asked ? <Text size="sm">{W.analysingInProduct(null)}</Text> : null}
      </Group>
    );
  } else if (held || issue.state === 'superseded' || evidence.evidenceChanged) {
    stale = true;
    body = (
      <Group gap="sm">
        <Text fw={600} role="status" data-testid="evidence-changed">
          {W.EVIDENCE_CHANGED}
        </Text>
        <Button
          size="xs"
          variant="default"
          onClick={refresh}
          loading={analyse.isPending}
          data-testid="refresh"
        >
          {W.REFRESH}
        </Button>
      </Group>
    );
  } else if (issue.state === 'failed' && issue.failureCause === 'worklist') {
    // The task was answered in the product's worklist, which Contrast does not take: the decision is made here.
    body = (
      <Group gap="xs" wrap="nowrap" align="flex-start" data-testid="answered-in-worklist">
        <IconAlertTriangle size={18} aria-hidden className="sh-warn" />
        <Box>
          <Text fw={600} mb={6}>
            {W.ANSWERED_IN_WORKLIST}
          </Text>
          <TryAgain episodeId={shortage.episodeId} issue={issue} />
        </Box>
      </Group>
    );
  } else if (issue.state === 'failed' && !issue.chosen) {
    body = (
      <Group gap="xs" wrap="nowrap" align="flex-start" data-testid="analysis-failed">
        <IconAlertTriangle size={18} aria-hidden className="sh-warn" />
        <Box>
          <Text fw={600} mb={6}>
            {W.ANALYSIS_DID_NOT_FINISH}
          </Text>
          <TryAgain episodeId={shortage.episodeId} issue={issue} />
        </Box>
      </Group>
    );
  } else if (issue.state === 'failed') {
    // A choice made before the hand-off failed is kept on the row, and its card stays marked so the reader sees which
    // decision is kept; "Try again" checks the task once more.
    marked = issue.chosen?.optionId ?? null;
    body = (
      <Box>
        <Text mb={6}>{W.PRODUCT_DID_NOT_ANSWER}</Text>
        <TryAgain episodeId={shortage.episodeId} issue={issue} />
      </Box>
    );
  } else if (issue.state === 'raising' || issue.state === 'analysing') {
    body = (
      <Group gap="xs" role="status">
        <Loader size={14} aria-hidden />
        <Text size="sm">
          {issue.state === 'raising' ? W.RAISING_IN_PRODUCT : W.analysingInProduct(issue.productIssueUid)}
        </Text>
      </Group>
    );
  } else if (issue.state === 'deciding' || saving) {
    const sent = pending?.optionId ?? issue.chosen?.optionId ?? null;
    marked = sent;
    // The saving line stands beside the button it answers, so the button does not move under the reader's pointer.
    body = (
      <Group gap="sm" wrap="wrap" align="center" className="sh-decide-row" ref={rowRef}>
        <Group role="group" aria-label={W.DECIDE} gap="xs">
          <Button disabled>{sent ? P.decideAs(W.OPTION_LABELS[sent]) : W.DECIDE}</Button>
        </Group>
        <Group gap="xs" role="status" wrap="nowrap" className="sh-decide-saving">
          <Loader size={14} aria-hidden />
          <Text size="sm">{savingLine}</Text>
        </Group>
      </Group>
    );
  } else if (issue.state === 'decided') {
    const chosen = issue.chosen;
    const option = issue.options.find((o) => o.optionId === chosen?.optionId);
    marked = option?.optionId ?? null;
    // The product's own sentence says what was decided; where it is given it stands in for the page's shorter one, so
    // the decision is stated once, then that it is saved, then in one line the act it leaves to the reader and that
    // Contrast sent nothing, then the one solid button for the next step.
    const action = shortage.state === 'action_outstanding' ? shortage.actionOutstanding : null;
    // The next step, by what is true now: a decision about a shipment waits for packs, which are recorded from a row
    // here (in a workspace that records receipts); else the orders that are ready can be released. The solid button
    // follows the decision made. Where receiving the decided shipment would leave ready orders short, the table's marked
    // row, the one that frees orders with none becoming short, stands beside it as a quiet button, and one sentence says
    // why.
    const decidedShip = option?.shipmentId
      ? evidence.inbound.find((s) => s.shipmentId === option.shipmentId)
      : null;
    const suggested = suggestedShipment(evidence.inbound);
    const leavesShort = !!decidedShip?.whatItFrees.computed && (decidedShip.whatItFrees.ordersLost ?? 0) > 0;
    const nextShip = !decidedShip || context.readOnly ? null : decidedShip;
    const otherShip =
      nextShip && leavesShort && suggested && suggested.shipmentId !== nextShip.shipmentId ? suggested : null;
    const partQuantity = (s: InboundView) =>
      s.lines.filter((l) => l.partId === shortage.partId).reduce((n, l) => n + l.quantity, 0);
    // The button names the shipment as the packs control does ("today's 117"), with its unit.
    const next = nextShip
      ? {
          shipmentId: nextShip.shipmentId,
          words: recordReceiptOf(
            controlShipment(detail, nextShip),
            unitsName(shortage.partName) || 'units',
            partQuantity(nextShip),
          ),
          supplierName: nextShip.supplierName,
        }
      : null;
    const other = otherShip
      ? {
          shipmentId: otherShip.shipmentId,
          words: recordReceiptOf(
            controlShipment(detail, otherShip),
            unitsName(shortage.partName) || 'units',
            partQuantity(otherShip),
          ),
          supplierName: otherShip.supplierName,
        }
      : null;
    // When the marked row stands beside the decided shipment, one sentence above them says why.
    const why =
      otherShip && decidedShip
        ? P.nextNotDecided(
            shortage.partName,
            {
              supplierName: decidedShip.supplierName,
              quantity: partQuantity(decidedShip),
              ordersLost: decidedShip.whatItFrees.ordersLost ?? 0,
            },
            {
              supplierName: otherShip.supplierName,
              quantity: partQuantity(otherShip),
              ordersGained: otherShip.whatItFrees.ordersGained ?? 0,
              gainedDueNow: gainedDueNowOf(otherShip),
              dueNow: shortage.figures.blockedOrders.overdue + shortage.figures.blockedOrders.today,
            },
          )
        : null;
    // While the dock's call is outstanding, "Not here yet" opens what can be done if the dock says no.
    const notHereOffered = !!action && option?.optionId === 'ask_dock';
    const notHereOpen = notHereFor === issue.decisionIssueId;
    body = (
      <Box>
        {action || (chosen && option) ? (
          <Group gap="xs" wrap="nowrap" align="flex-start">
            <IconCircleCheck size={18} aria-hidden className="sh-ok" />
            <Hint label={ownDecided ? null : decidedHint}>
              <Text
                data-testid="decided-line"
                ref={decidedRef}
                tabIndex={ownDecided ? -1 : undefined}
                className="sh-decided-line"
              >
                {action
                  ? zonedDecided(action.sentence, action.decidedAt, timeZone)
                  : W.decidedLine(
                      actionTime(chosen!.decidedAt, timeZone),
                      W.OPTION_LABELS[option!.optionId],
                      option!.letter,
                    )}
              </Text>
            </Hint>
          </Group>
        ) : null}
        {/* What the decision leaves as it is, in words; the product's issue id stays one press away under it. */}
        {action || (chosen && option) ? (
          <Box pl={28} mt={4}>
            <Text data-testid="decided-saved">
              {decisionSaved(shortage.figures.blockedOrders, shortage.partName)}
            </Text>
            {issue.productIssueUid ? (
              <Details lines={[issueDetail(issue.productIssueUid)]} testId="decided-issue" />
            ) : null}
          </Box>
        ) : null}
        {/* One line for what follows: the act the decision leaves to the reader, in bold, then what the decision did not do. */}
        {action && option ? (
          <Text mt="xs" fw={400} id={nextLineId} data-testid="next-line">
            <Text span fw={600} data-testid="next-line-act">
              {nextAct(option.optionId, next && onRecordShipment ? 'record-receipt' : 'review-release')}
            </Text>{' '}
            {NOTHING_SENT_OR_RELEASED}
          </Text>
        ) : null}
        {unconfirmedSeen === issue.decisionIssueId ? (
          <Text mt="xs" data-testid="confirmed-after-all">
            {W.CONFIRMED_AFTER_ALL}
          </Text>
        ) : null}
        {action && why ? (
          <Text mt="xs" id={whyId} data-testid="next-why">
            {why}
          </Text>
        ) : null}
        {/* The next step as the one solid button, with the message to copy beside it (under it on a phone). */}
        {action ? (
          <div className="sh-after-row" data-testid="after-row" ref={afterRef}>
            <NextStep
              shipment={next}
              other={other}
              onRecordShipment={onRecordShipment}
              describedBy={option ? nextLineId : undefined}
              otherDescribedBy={why ? whyId : undefined}
            />
            {/* The second way forward after asking the dock, for the answer no, beside the receipt for the answer yes. */}
            {notHereOffered ? (
              <NotHereYetButton
                open={notHereOpen}
                controls={notHereId}
                onToggle={() => setNotHereFor(notHereOpen ? null : issue.decisionIssueId)}
              />
            ) : null}
            {option ? <DockBrief detail={detail} optionId={option.optionId} /> : null}
            {/* The product's own record of the decision's issue, where the product holds it, one press away. */}
            {issue.productIssueUid ? (
              <ProductHeldLink group="issues" testId="decided-see-issue">
                {SEE_ISSUE}
              </ProductHeldLink>
            ) : null}
          </div>
        ) : null}
        {notHereOffered && notHereOpen ? <NotHereYetPanel detail={detail} id={notHereId} /> : null}
      </Box>
    );
  } else {
    // The decision itself: one button, directly under the cards, that names the chosen option. Choosing a card decides
    // nothing, because a decision answers the workflow task in Supply Chain Orchestrator for good.
    offering = true;
    const chosen = choice && legal.some((o) => o.optionId === choice) ? choice : null;
    body = (
      <>
        <Group
          role="group"
          aria-label={W.DECIDE}
          gap="sm"
          wrap="wrap"
          align="center"
          className="sh-decide-row"
          ref={rowRef}
        >
          <Button
            onClick={() => chosen && send(chosen, newAction())}
            loading={decide.isPending && !!chosen && pending?.optionId === chosen}
            disabled={!chosen || decide.isPending}
            aria-describedby={chosen ? noteId : `${hintId} ${noteId}`}
            data-testid="decide-button"
          >
            {chosen ? P.decideAs(W.OPTION_LABELS[chosen]) : W.DECIDE}
          </Button>
          {chosen ? null : (
            <Text size="sm" fw={600} id={hintId} data-testid="decide-hint">
              {P.CHOOSE_AN_OPTION}
            </Text>
          )}
          <Text size="sm" id={noteId} className="sh-decide-note" data-testid="decide-note">
            {P.decisionRecords(chosen)} {P.DECISION_FINAL}
            {context.readOnly ? null : ` ${P.PRACTICE_RESET}`}
          </Text>
        </Group>
        {/* The call the chosen option leaves to the reader: a message for it, to copy. */}
        <DockBrief detail={detail} optionId={chosen} />
      </>
    );
  }

  return (
    <DecideFrame
      rowRef={rowRef}
      chosen={offering ? choice : null}
      saving={saving || issue?.state === 'deciding'}
    >
      {/* The tour's target: the cards and the Decide button while a decision is awaited, then the line that records it */}
      <Box className="sh-decide" data-testid="decision-area" data-kit-tour="shortage-decide">
        <Options
          detail={detail}
          choice={offering ? choice : marked}
          onChoose={offering && !decide.isPending ? setChoice : undefined}
          settled={!offering && marked !== null}
          stale={stale}
        />
        {body}
        {/* A decision that failed in the product says so in its own form, and nothing else beside it. */}
        {isLost(decide.error) && issue?.state !== 'failed' ? (
          <LostLine pressed={decide.context} words={W.LOST_DECIDE} />
        ) : error && issue?.state === 'awaiting_decision' ? (
          <Alert
            role="alert"
            color="red"
            mt="sm"
            icon={<IconAlertTriangle size={18} aria-hidden />}
            title={error.message}
          >
            {RETRYABLE.has(error.code) && pending ? (
              <Button
                size="xs"
                variant="light"
                color="red"
                onClick={() => send(pending.optionId, pending.action)}
              >
                {W.TRY_AGAIN}
              </Button>
            ) : null}
          </Alert>
        ) : null}
      </Box>
    </DecideFrame>
  );
}

/**
 * The decision's frame: once a card is chosen, and again when the choice is being saved, the row with the Decide
 * button and its line is brought into view if it is not, so the button never sits at the screen's edge.
 */
function DecideFrame({
  rowRef,
  chosen,
  saving,
  children,
}: {
  rowRef: RefObject<HTMLDivElement | null>;
  chosen: OptionId | null;
  saving: boolean;
  children: ReactNode;
}) {
  useEffect(() => {
    const row = rowRef.current;
    if ((!chosen && !saving) || !row) return;
    const box = row.getBoundingClientRect();
    if (box.bottom + 16 <= window.innerHeight && box.top >= 0) return;
    const still = window.matchMedia?.('(prefers-reduced-motion: reduce)').matches ?? false;
    window.scrollBy?.({ top: box.bottom + 24 - window.innerHeight, behavior: still ? 'auto' : 'smooth' });
  }, [rowRef, chosen, saving]);
  return <>{children}</>;
}

/**
 * After the reader's own decision: the decided line and the next step's button under it are brought into view together
 * where they are not, clear of the sticky header; where both do not fit on the screen, the decided line comes first.
 * Nothing moves where the page is not laid out (no height), or where both are already in view.
 */
function showResult(first: HTMLElement, last: HTMLElement) {
  const line = first.getBoundingClientRect();
  const step = last.getBoundingClientRect();
  if (!line.height || !step.height) return;
  const header = document.querySelector('.app-header')?.getBoundingClientRect().bottom ?? 0;
  const top = Math.max(header, 0) + 16;
  if (line.top >= top && step.bottom + 16 <= window.innerHeight) return;
  const up = line.top - top;
  const by = line.top < top ? up : Math.min(step.bottom + 24 - window.innerHeight, up);
  const still = window.matchMedia?.('(prefers-reduced-motion: reduce)').matches ?? false;
  window.scrollBy?.({ top: by, behavior: still ? 'auto' : 'smooth' });
}

/** The one next step after a decision: open the shipment's receipt, or review today's release. */
function NextStep({
  shipment,
  other = null,
  onRecordShipment,
  describedBy,
  otherDescribedBy,
}: {
  shipment: { shipmentId: string; words: string; supplierName: string } | null;
  /** The table's marked row, where the decided shipment would leave ready orders short: a quiet button beside it. */
  other?: { shipmentId: string; words: string; supplierName: string } | null;
  onRecordShipment?: (shipmentId: string) => void;
  /** The line above it, which says the act the button follows. */
  describedBy?: string;
  /** The sentence that says why the quiet button stands beside the solid one. */
  otherDescribedBy?: string;
}) {
  // The receipt opens in a dialog straight from the step, so the button says that it opens one.
  if (shipment && onRecordShipment)
    return (
      <>
        <Button
          variant="filled"
          // Its name says whose shipment it records, as each row's "Record receipt" does.
          aria-label={recordReceiptFrom(shipment.words, shipment.supplierName)}
          aria-describedby={describedBy}
          aria-haspopup="dialog"
          onClick={() => onRecordShipment(shipment.shipmentId)}
          className="sh-next-step"
          data-testid="next-step"
          data-next="record-receipt"
        >
          {shipment.words}
        </Button>
        {other ? (
          <Button
            variant="default"
            aria-label={recordReceiptFrom(other.words, other.supplierName)}
            aria-describedby={otherDescribedBy}
            aria-haspopup="dialog"
            onClick={() => onRecordShipment(other.shipmentId)}
            className="sh-next-step"
            data-testid="next-step-other"
          >
            {other.words}
          </Button>
        ) : null}
      </>
    );
  return (
    <Button
      variant="filled"
      component="a"
      aria-describedby={describedBy}
      href={`#${homeAddress()}`}
      onClick={() => {
        backToBoardPressed();
        markReturn();
      }}
      className="sh-next-step"
      data-testid="next-step"
      data-next="review-release"
    >
      {P.NEXT_REVIEW_RELEASE}
    </Button>
  );
}
