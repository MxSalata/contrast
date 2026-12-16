import { Anchor, Box, Group, Loader, Text, VisuallyHidden } from '@mantine/core';
import {
  IconArrowRight,
  IconAlertTriangle,
  IconBolt,
  IconChevronDown,
  IconChevronRight,
  IconCircle,
  IconCircleCheck,
  IconCircleX,
  IconExternalLink,
  IconInfoCircle,
  IconReplace,
  IconUser,
} from '@tabler/icons-react';
import { useEffect, useId, useState, type ReactNode } from 'react';
import { actionTime, count, quantityWithUnit, sentenceDate, unitsName } from '@/api/format';
import { keys, useBoardAnswerHeld, useBoardAnsweredOnce } from '@/api/hooks';
import {
  issueTimesOf,
  lostByPartOf,
  productRecordsOf,
  type DecisionIssue,
  type InboundView,
  type ShortageDetail,
} from '@/api/types';
import * as W from '@/api/words';
import { LostParts } from '@/panels/evidence/LostParts';
import { SWITCH_SENTENCES } from '@/panels/drawer/words';
import { taskHref } from '@/routes';
import { SignInLine } from '@/SignInLine';
import { Fold } from './Fold';
import { ProposalBlock } from './OptionsAndProposal';
import { OrderListView } from './OrderListView';
import { PacksControl } from './PacksControl';
import { controlShipment } from './packsWords';
import { ProductRecordPanel } from './ProductRecord';
import * as C from './recordWords';
import { gainedDueNowOf, inboundStatusInSentence, lostDueNowOf } from './inbound';
import * as A from './actionWords';
import { actionSentence, actionShipment, leadOf } from './proposal';
import * as V from './viewWords';
import * as P from './words';
import { ShowOne, useShowOnBoard } from './ShowOne';
import * as O from './showOneWords';
import { Situation } from './Situation';

/** Seconds the analysing step stands before it says how the product starts an analysis. */
export const WAIT_NOTE_SECONDS = 10;

/**
 * The shipment whose effect the block opens with: the first one past its promised date, in the evidence's order (past
 * their promised date first); the first listed when none is past it.
 */
export function firstLateShipment(detail: ShortageDetail): InboundView | null {
  const list = detail.evidence.inbound;
  return list.find((s) => s.pastCommitted) ?? list[0] ?? null;
}

/**
 * The shipment the block weighs, in two sentences: the shipment itself, with its promised date and its status, then its
 * effect, gain and cost together, with the condition it holds under in small type beneath.
 */
function EffectSentence({ detail, ship }: { detail: ShortageDetail; ship: InboundView }) {
  const qty = ship.lines
    .filter((l) => l.partId === detail.shortage.partId)
    .reduce((n, l) => n + l.quantity, 0);
  // The view's first quantity of the ingredient: its unit is said here, once.
  const what = quantityWithUnit(qty, detail.shortage.partName);
  const planningDate = detail.context.planningDate;
  const shipment = W.fixShipmentLine({
    supplierName: ship.supplierName,
    what,
    promised: sentenceDate(ship.committed, planningDate),
    status: inboundStatusInSentence(ship, planningDate),
  });
  const e = ship.whatItFrees;
  const listId = useId();
  const [listOpen, setListOpen] = useState(false);
  // The orders the shipment would cost, as the shortage's answer lists them; null where its effect was not calculated.
  const lost = e.lostOrders && e.lostOrders.total > 0 ? e.lostOrders : null;
  const showOnBoard = useShowOnBoard();
  const computed =
    e.computed &&
    e.ordersGained !== null &&
    e.ordersLost !== null &&
    e.netOrders !== null &&
    e.netBaskets !== null;
  const parts = computed
    ? W.fixEffectParts({
        ordersGained: e.ordersGained!,
        ordersLost: e.ordersLost!,
        netOrders: e.netOrders!,
        netBaskets: e.netBaskets!,
        lostByPart: lostByPartOf(e),
      })
    : { before: '', count: null, after: '' };
  return (
    <Box data-testid="fix-effect" className="sh-fix-effect">
      <Text fw={600} data-testid="fix-shipment">
        {shipment}
      </Text>
      {computed ? (
        <>
          <Text fw={600} data-testid="fix-effect-line">
            {parts.before}
            {parts.count && lost ? (
              <Anchor
                component="button"
                type="button"
                fw={600}
                className="sh-inline-button"
                aria-expanded={listOpen}
                aria-controls={listId}
                onClick={() => setListOpen((o) => !o)}
                data-testid="fix-lost-open"
              >
                {parts.count}
              </Anchor>
            ) : (
              parts.count
            )}
            {parts.after}
          </Text>
          <Text size="xs" c="dimmed" data-testid="fix-condition">
            {W.FIX_CONDITION}
          </Text>
          <LostParts lostByPart={lostByPartOf(e)} />
          {lost ? (
            <Box id={listId} hidden={!listOpen} className="sh-lost-orders" data-testid="fix-lost">
              {listOpen ? (
                <>
                  <Text size="sm" fw={600} mt={6} data-testid="fix-lost-heading">
                    {W.lostListHeading(lostByPartOf(e))}
                  </Text>
                  <OrderListView
                    list={lost}
                    planningDate={planningDate}
                    label={W.lostListHeading(lostByPartOf(e))}
                    testId="fix-lost-list"
                    withShortOf={(lostByPartOf(e)?.length ?? 0) > 1}
                    onShow={showOnBoard}
                  />
                </>
              ) : null}
            </Box>
          ) : null}
        </>
      ) : (
        <Text fw={600} data-testid="fix-effect-line">
          {e.calculating ? P.CALCULATING : W.FIX_NOT_CALCULATED}
        </Text>
      )}
    </Box>
  );
}

type StepStatus = 'done' | 'current' | 'waiting' | 'not_reached';
export type ProductStep = {
  step: 'raise' | 'analyse' | 'task';
  label: string;
  status: StepStatus;
  /**
   * The step's state in words, from the answer: the issue's id and when it was raised on the first step, when the
   * analysis finished on the second, and the issue's own state on the step it stands at, with the decision's time once
   * it is saved.
   */
  words: string;
};

const STEPS = ['raise', 'analyse', 'task'] as const;

const LIVE: ReadonlySet<DecisionIssue['state']> = new Set([
  'raising',
  'analysing',
  'awaiting_decision',
  'deciding',
  'decided',
]);

/**
 * The three things Supply Chain Orchestrator did or holds for a decision issue, each with its state: the issue raised
 * (by its Business KPI, or created through its issue API), the analysis by its process, and the decision task. The step the issue stands at says the issue's own state; the steps before it are done, and the steps after
 * it are waiting, or not reached once the issue has ended before them.
 */
export function productSteps(issue: DecisionIssue, held = false): ProductStep[] {
  const state = held ? 'superseded' : issue.state;
  // A failed issue stands at the step the answer marks failed, where it gives one.
  const failedAt =
    state === 'failed' ? STEPS.findIndex((step) => issue.productSteps[step].state === 'failed') : -1;
  const at =
    failedAt >= 0
      ? failedAt
      : state === 'raising'
        ? 0
        : state === 'analysing'
          ? 1
          : LIVE.has(state)
            ? 2
            : issue.productIssueUid === null
              ? 0
              : issue.workflowTaskId === null && !issue.chosen
                ? 1
                : 2;
  const words = P.productIssueChip(state, issue.route, issue.productIssueUid);
  const live = LIVE.has(state);
  const labels: [ProductStep['step'], string][] = [
    ['raise', P.STEP_RAISED],
    ['analyse', P.STEP_ANALYSED],
    ['task', P.stepTask(issue.workflowTaskId)],
  ];
  // A step that is done says so by its tick: its evidence (the issue's id, when it was raised and analysed, and by
  // which process) is in the product's record, one press away.
  const done = (): Pick<ProductStep, 'words'> => ({ words: '' });
  // A failed issue says what happened at each step it did not get past, in plain words.
  const failed = (step: ProductStep['step'], current: boolean): string => {
    if (step === 'task')
      return !current || !issue.workflowTaskId
        ? P.FAILED_STEP_WORDS.task
        : issue.chosen
          ? P.DECISION_NOT_ANSWERED
          : P.NO_DECISION_MADE;
    if (step === 'analyse') return current ? P.FAILED_STEP_WORDS.analyse : P.NOT_ANALYSED;
    return P.FAILED_STEP_WORDS.raise;
  };
  return labels.map(([step, label], i): ProductStep =>
    i < at
      ? { step, label, status: 'done', ...done() }
      : i === at
        ? {
            step,
            label,
            status: 'current',
            // The closed issue says the decision was saved without its time: the decided line above gives it.
            words: state === 'failed' ? failed(step, true) : words,
          }
        : live
          ? { step, label, status: 'waiting', words: P.STEP_WAITING }
          : state === 'failed'
            ? { step, label, status: 'not_reached', words: failed(step, false) }
            : { step, label, status: 'not_reached', words: P.STEP_NOT_REACHED },
  );
}

/** The test id of each step's link to its record in the product. */
const OPEN_TEST_ID: Record<ProductStep['step'], string> = {
  raise: 'open-issue',
  analyse: 'open-analysis',
  task: 'open-worklist',
};

const CURRENT_ICON: Record<DecisionIssue['state'], ReactNode> = {
  raising: <Loader size={14} aria-hidden />,
  analysing: <Loader size={14} aria-hidden />,
  awaiting_decision: <IconUser size={16} aria-hidden />,
  deciding: <Loader size={14} aria-hidden />,
  decided: <IconCircleCheck size={16} aria-hidden />,
  superseded: <IconReplace size={16} aria-hidden />,
  cancelled: <IconCircleX size={16} aria-hidden />,
  failed: <IconAlertTriangle size={16} aria-hidden />,
};

function StepIcon({ status, state }: { status: StepStatus; state: DecisionIssue['state'] }) {
  if (status === 'done') return <IconCircleCheck size={16} aria-hidden />;
  if (status === 'current') return <>{CURRENT_ICON[state]}</>;
  return <IconCircle size={16} aria-hidden />;
}

/** The note the analysing step gains once it has stood a while; the wait starts again for a new issue. */
function useWaitedFor(key: string, waiting: boolean): boolean {
  const [waitedFor, setWaitedFor] = useState<string | null>(null);
  useEffect(() => {
    if (!waiting) return;
    const t = setTimeout(() => setWaitedFor(key), WAIT_NOTE_SECONDS * 1000);
    return () => clearTimeout(t);
  }, [key, waiting]);
  return waiting && waitedFor === key;
}

/**
 * "In Supply Chain Orchestrator": the product's three steps for the shortage's decision issue, each with its state,
 * shown for every issue that exists in the product, a visitor's too. The decision task opens in Contrast's workflow
 * view; beside it the product's administrator list is linked only on a local install whose workspace gives its address. A simulated issue shows the same steps, as the simulation gives them, under a
 * heading that says so, followed by the one sentence the installation's profile gives for it; while no decision issue
 * exists yet the line says the analysis is under way.
 */
export function ProductSteps({
  detail,
  worklistUrl,
  timeZone,
  held = false,
}: {
  detail: ShortageDetail;
  worklistUrl: string | null;
  timeZone: string;
  held?: boolean;
}) {
  const issue = detail.shortage.decisionIssue;
  const analysingNoIssue =
    !issue && detail.context.kind === 'base' && detail.shortage.state === 'decision_required';
  const analysing =
    !held && (issue ? issue.state === 'raising' || issue.state === 'analysing' : analysingNoIssue);
  const waited = useWaitedFor(issue?.decisionIssueId ?? '', analysing);
  const signInId = useId();
  const recordId = useId();
  const [recordOpen, setRecordOpen] = useState(false);
  const wait = waited ? (
    <Text size="sm" c="dimmed" mt={6} data-testid="analysing-wait">
      {P.ANALYSIS_MAY_TAKE}
    </Text>
  ) : null;

  if (!issue) {
    if (!analysingNoIssue) return null;
    return (
      <Box className="sh-steps" data-testid="product-steps" role="status">
        <Group gap="xs" wrap="nowrap" align="center">
          <Loader size={14} aria-hidden />
          <Text size="sm">{W.analysingInProduct(null)}</Text>
        </Group>
        {wait}
      </Box>
    );
  }
  const simulated = !!issue.simulated;
  const state = held ? 'superseded' : issue.state;
  const steps = productSteps(issue, held);
  // A visitor has no sign-in to the product, so a visitor's workspace never links the product's records; nor does a
  // simulated issue, which the product never held. Each step opens its own record once the step is reached and the
  // answer gives the record's address: the issue, the analysis, and the worklist that holds the decision task.
  const records = productRecordsOf(issue);
  const linkable = !simulated && detail.context.kind !== 'visitor';
  const reached = (s: ProductStep) => s.status === 'done' || s.status === 'current';
  const hrefOf = (s: ProductStep): string | null => {
    if (!linkable) return null;
    if (s.step === 'raise') return reached(s) && issue.productIssueUid ? records.issueUrl : null;
    if (s.step === 'analyse') return reached(s) ? records.analysisUrl : null;
    return s.status === 'current' ? worklistUrl : null;
  };
  // The decision task opens in Contrast's own workflow view, in every mode, once the product has given its number.
  const taskId = simulated ? null : issue.workflowTaskId;
  const times = issueTimesOf(issue);
  const time = (t: string | null) => (t ? actionTime(t, timeZone) : null);
  // Each step's evidence and its own page in the product, in the product's record: the issue's id and when it was
  // raised, the analysis by its process's name, and the worklist that holds the decision task. Every page is behind
  // the product's sign-in, which one line under them names.
  const placeWords: Record<ProductStep['step'], string> = {
    raise: [
      issue.route === 'kpi' ? P.STEP_RAISED_BY_KPI : P.STEP_CREATED_BY_API,
      issue.productIssueUid
        ? P.raisedEvidence(W.shortIssueId(issue.productIssueUid), time(times.raisedAt))
        : '',
    ]
      .filter(Boolean)
      .join(': '),
    analyse: [P.stepAnalysed(records.analysisProcess), times.analysedAt ? time(times.analysedAt) : '']
      .filter(Boolean)
      .join(', '),
    task: P.stepTask(issue.workflowTaskId),
  };
  const anyLink = steps.some((s) => hrefOf(s) !== null);
  const places = (
    <Box className="sh-places" data-testid="product-places">
      <Text size="sm" fw={600}>
        {P.WHERE_IN_PRODUCT}
      </Text>
      <ul className="sh-place-list" role="list">
        {steps
          .filter((s) => reached(s))
          .map((s) => {
            const href = hrefOf(s);
            return (
              <li key={s.step} data-testid={`product-place-${s.step}`}>
                {s.step === 'task' ? (
                  <>
                    {placeWords.task}
                    {href ? (
                      <>
                        {' · '}
                        <Anchor
                          href={href}
                          target="_blank"
                          rel="noopener"
                          data-testid={OPEN_TEST_ID.task}
                          aria-describedby={signInId}
                          inherit
                        >
                          {P.STEP_ADMIN_LIST}
                          <IconExternalLink size={13} aria-hidden className="sh-external" />
                          <VisuallyHidden>{P.OPENS_NEW_TAB}</VisuallyHidden>
                        </Anchor>
                      </>
                    ) : null}
                  </>
                ) : href ? (
                  <Anchor
                    href={href}
                    target="_blank"
                    rel="noopener"
                    data-testid={OPEN_TEST_ID[s.step]}
                    aria-describedby={signInId}
                    inherit
                  >
                    {placeWords[s.step]}
                    <IconExternalLink size={13} aria-hidden className="sh-external" />
                    <VisuallyHidden>{P.OPENS_NEW_TAB}</VisuallyHidden>
                  </Anchor>
                ) : (
                  placeWords[s.step]
                )}
              </li>
            );
          })}
      </ul>
      {anyLink ? <SignInLine id={signInId} account="administrator" testId="product-steps-sign-in" /> : null}
    </Box>
  );
  return (
    <Box
      className="sh-steps"
      data-testid="product-steps"
      data-state={state}
      data-simulated={simulated || undefined}
      data-kit-tour="shortage-product"
    >
      <div className="sh-steps-line">
        <Text component="h4" className="sh-steps-title" id={`steps-${issue.decisionIssueId}`}>
          {simulated ? P.IN_PRODUCT_SIMULATED : P.IN_PRODUCT}
        </Text>
        <ol className="sh-step-list" aria-labelledby={`steps-${issue.decisionIssueId}`} role="list">
          {steps.map((s, i) => (
            <li
              key={s.step}
              className={`sh-step sh-step-${s.status}`}
              data-testid={`product-step-${s.step}`}
              data-status={s.status}
            >
              {i > 0 ? <IconChevronRight size={14} aria-hidden className="sh-step-arrow" /> : null}
              <span className="sh-step-icon">
                <StepIcon status={s.status} state={state} />
              </span>
              <span
                className="sh-step-label"
                data-testid={
                  s.step === 'raise' && issue.route === 'kpi'
                    ? 'raised-by'
                    : s.step === 'task'
                      ? 'worklist-task'
                      : undefined
                }
              >
                {s.step === 'task' && taskId ? (
                  <Anchor href={taskHref(taskId)} inherit data-testid="open-task">
                    {s.label}
                  </Anchor>
                ) : (
                  s.label
                )}
              </span>
              <span className="sh-step-state">{s.words}</span>
              {s.status === 'done' ? <VisuallyHidden>{P.STEP_DONE}</VisuallyHidden> : null}
            </li>
          ))}
        </ol>
        <Anchor
          component="button"
          type="button"
          size="sm"
          className="sh-inline-button sh-steps-record"
          aria-expanded={recordOpen}
          aria-controls={recordId}
          onClick={() => setRecordOpen((o) => !o)}
          data-testid="product-record-open"
        >
          {C.SHOW_RECORD}
        </Anchor>
      </div>
      {wait}
      {simulated ? (
        <Group gap="xs" wrap="nowrap" align="flex-start" mt={6} data-testid="product-simulated">
          <IconInfoCircle size={16} aria-hidden className="sh-icon" />
          <Text size="sm">{SWITCH_SENTENCES.CONTRAST_VISITOR_ISSUES}</Text>
        </Group>
      ) : null}
      {recordOpen ? (
        <ProductRecordPanel
          id={recordId}
          detail={detail}
          issue={issue}
          state={state}
          timeZone={timeZone}
          onClose={() => setRecordOpen(false)}
          places={simulated ? null : places}
        />
      ) : null}
    </Box>
  );
}

/** Whether a shipment's effect lists a ready order it makes short and what that order lacks, so one can be shown. */
export const canShowOne = (ship: InboundView): boolean => {
  const first = ship.whatItFrees.lostOrders?.orders[0];
  return !!first && (first.shortOf.length > 0 || (lostByPartOf(ship.whatItFrees)?.length ?? 0) > 0);
};

/**
 * Above the tiles of the shipment the view leads with: "If today's 117 packs are received (recommended by the rules)",
 * the shipment named as the packs control names it.
 */
function leadCaptionOf(detail: ShortageDetail, ship: InboundView, decided: boolean): string {
  const qty = ship.lines
    .filter((l) => l.partId === detail.shortage.partId)
    .reduce((n, l) => n + l.quantity, 0);
  const unit = unitsName(detail.shortage.partName);
  return V.leadCaption({
    name: controlShipment(detail, ship),
    units: qty === 1 && unit === 'packs' ? 'pack' : unit,
    single: qty === 1,
    decided,
  });
}

/**
 * The two tiles of one shipment: the orders due now that are ready before and after, and gained, lost and net. Where it
 * makes ready orders short, their count carries the page's warning colour, and "Show me one" under it opens one of them
 * under the tiles.
 */
function ShipmentTiles({
  ship,
  readyNow,
  waiting,
  testIds,
  showOne,
}: {
  ship: InboundView;
  readyNow: number | null;
  /** The board has not answered yet: the tile of the orders due now keeps its place, with a mark that it waits. */
  waiting: boolean;
  testIds: { dueNow: string; allDates: string; net: string };
  showOne: { open: boolean; panelId: string; onToggle: () => void } | null;
}) {
  const e = ship.whatItFrees;
  if (!e.computed || e.ordersGained === null || e.ordersLost === null) return null;
  const freed = gainedDueNowOf(ship);
  const lostDueNow = lostDueNowOf(ship);
  // After the receipt: the orders due now that are ready, with those it makes ready and without those it makes short.
  const readyAfter =
    freed !== null && lostDueNow !== null && readyNow !== null ? readyNow + freed - lostDueNow : null;
  return (
    <div className="sh-result-tiles" role="group" aria-label={P.RESULT_NAME}>
      {readyNow !== null && readyAfter !== null ? (
        <div className="sh-result-tile sh-result-tile-due" data-testid={testIds.dueNow}>
          <span className="sh-result-label">{P.RESULT_DUE_NOW}</span>
          <span className="sh-result-figure" aria-label={P.resultDueNowName(readyNow, readyAfter)}>
            <span className="sh-result-num">{count(readyNow)}</span>
            <IconArrowRight size={22} aria-hidden className="sh-result-arrow" />
            <span className="sh-result-num">{count(readyAfter)}</span>
          </span>
        </div>
      ) : waiting && freed !== null && lostDueNow !== null ? (
        <div
          className="sh-result-tile sh-result-tile-due"
          data-testid={`${testIds.dueNow}-wait`}
          aria-busy="true"
        >
          <span className="sh-result-label">{P.RESULT_DUE_NOW}</span>
          <span className="sh-result-figure">
            <span className="sh-result-num sh-result-wait" aria-hidden>
              …
            </span>
            <VisuallyHidden>{P.RESULT_DUE_NOW_WAITING}</VisuallyHidden>
          </span>
        </div>
      ) : null}
      {/* Gained, lost and net, each figure kept with its words, so a line breaks only between them. */}
      <div className="sh-result-tile" data-testid={testIds.allDates}>
        <span className="sh-result-label">{P.RESULT_ALL_DATES}</span>
        <span className="sh-result-figure">
          <span className="sh-result-part">
            <span className="sh-result-num state-word" data-state="ready">
              {P.resultGain(e.ordersGained)}
            </span>{' '}
            {P.RESULT_READY},
          </span>{' '}
          <span className="sh-result-part">
            <span className="sh-result-num state-word" data-state={e.ordersLost > 0 ? 'short' : undefined}>
              {e.ordersLost > 0 ? (
                <IconAlertTriangle size={20} aria-hidden className="sh-result-warn" />
              ) : null}
              {P.resultLost(e.ordersLost)}
            </span>{' '}
            {P.resultLostWords(e.ordersLost)},
          </span>{' '}
          <span className="sh-result-part">
            {P.RESULT_NET}{' '}
            <span className="sh-result-num" data-testid={testIds.net}>
              {P.resultNet(e.ordersGained - e.ordersLost)}
            </span>
          </span>
        </span>
        {showOne && e.ordersLost > 0 && canShowOne(ship) ? (
          <Anchor
            component="button"
            type="button"
            size="sm"
            fw={600}
            className="sh-inline-button sh-show-one-open"
            aria-expanded={showOne.open}
            aria-controls={showOne.panelId}
            aria-label={O.showMeOneName(e.ordersLost)}
            onClick={showOne.onToggle}
            data-testid={`${testIds.allDates}-show-one`}
          >
            {O.SHOW_ME_ONE}
            <IconChevronDown
              size={14}
              aria-hidden
              className="sh-show-one-chevron"
              style={{ transform: showOne.open ? 'rotate(180deg)' : undefined }}
            />
          </Anchor>
        ) : null}
      </div>
    </div>
  );
}

/**
 * The result of a receipt, first under the heading, every figure the shipment's own effect as the picture and the
 * paragraph under them give it; the count before is the board's, of the same plan. Where the rules put another
 * shipment first (or the decision in force names one) than the one picked in the picture, both shipments show their
 * tiles, the one led with first, each under a line that names it: the largest figures on the view are never only
 * those of a shipment the rules do not recommend. With one shipment, its two tiles and the line that names it under
 * them.
 */
export function ResultTiles({ detail, ship }: { detail: ShortageDetail; ship: InboundView }) {
  const board = useBoardAnswerHeld(keys.board('due_now'));
  const samePlan = board?.context.planId === detail.context.planId;
  const readyNow = samePlan ? board!.summary.dueNow.ready.orders : null;
  // Until the board first answers, the tile of the orders due now stands empty rather than missing, so that its answer
  // moves nothing under the tiles.
  const waiting = !useBoardAnsweredOnce();
  const lead = leadOf(detail);
  const leadShip = lead?.ship && lead.ship.whatItFrees.computed ? lead.ship : null;
  const shown = { dueNow: 'result-due-now', allDates: 'result-all-dates', net: 'result-net' };
  const e = ship.whatItFrees;
  // "Show me one": the shipment whose order is open, kept with the shipment picked in the picture, so that picking
  // another shipment, or pressing the other tile's button, closes it. The tiles are drawn afresh for each shipment
  // picked (their key), so picking the first one back finds it closed.
  const panelId = useId();
  const [one, setOne] = useState<{ picked: string; open: string } | null>(null);
  const openFor = one && one.picked === ship.shipmentId ? one.open : null;
  const showOneOf = (s: InboundView) => ({
    open: openFor === s.shipmentId,
    panelId,
    onToggle: () => setOne(openFor === s.shipmentId ? null : { picked: ship.shipmentId, open: s.shipmentId }),
  });
  const openShip = openFor
    ? (detail.evidence.inbound.find((s) => s.shipmentId === openFor && canShowOne(s)) ?? null)
    : null;
  const panel = openShip ? (
    <ShowOne
      id={panelId}
      detail={detail}
      ship={openShip}
      openOrders={samePlan ? board!.summary.openOrders : null}
    />
  ) : null;
  if (!leadShip || leadShip.shipmentId === ship.shipmentId) {
    if (!e.computed || e.ordersGained === null || e.ordersLost === null) return null;
    const qty = ship.lines
      .filter((l) => l.partId === detail.shortage.partId)
      .reduce((n, l) => n + l.quantity, 0);
    return (
      <Box className="sh-result" data-testid="shortage-result">
        <ShipmentTiles
          ship={ship}
          readyNow={readyNow}
          waiting={waiting}
          testIds={shown}
          showOne={showOneOf(ship)}
        />
        <Text size="sm" className="sh-result-basis" data-testid="result-basis">
          {P.resultBasis(quantityWithUnit(qty, detail.shortage.partName), ship.supplierName)}
        </Text>
        {panel}
      </Box>
    );
  }
  return (
    <Box className="sh-result sh-result-two" data-testid="shortage-result">
      <div className="sh-result-row sh-result-lead" data-testid="result-lead">
        <Text size="sm" fw={600} className="sh-result-caption" data-testid="result-lead-caption">
          {leadCaptionOf(detail, leadShip, lead!.decided)}
        </Text>
        <ShipmentTiles
          ship={leadShip}
          readyNow={readyNow}
          waiting={waiting}
          testIds={{ dueNow: 'lead-due-now', allDates: 'lead-all-dates', net: 'lead-net' }}
          showOne={showOneOf(leadShip)}
        />
      </div>
      {e.computed && e.ordersGained !== null && e.ordersLost !== null ? (
        <div className="sh-result-row" data-testid="result-shown">
          <Text size="sm" fw={600} className="sh-result-caption" data-testid="result-shown-caption">
            {A.shownCaption(actionShipment(detail, ship))}
          </Text>
          <ShipmentTiles
            ship={ship}
            readyNow={readyNow}
            waiting={waiting}
            testIds={shown}
            showOne={showOneOf(ship)}
          />
        </div>
      ) : null}
      <Text size="sm" className="sh-result-basis" data-testid="result-basis">
        {A.BOTH_BASIS}
      </Text>
      {panel}
    </Box>
  );
}

/**
 * Why the rules recommend the shipment they do, where the view's own shipment would make more orders ready in all: said
 * only while the advice stands, where the rules ask the dock about a shipment that frees orders due now and makes no
 * ready order short, and the shipment the view opens with is another one, with a larger net and ready orders it makes
 * short. "They free all 3 orders due now with none lost. The late 440 free more overall (net +95) but lose 9 ready
 * orders." Null elsewhere: where the rules fall back on the overdue shipment, where there is one shipment, and once a
 * decision is in force.
 */
export function recommendedAimOf(detail: ShortageDetail): string | null {
  if (!actionSentence(detail)) return null;
  const lead = leadOf(detail);
  const ship = lead?.ship;
  if (!lead || lead.option.optionId !== 'ask_dock' || !ship) return null;
  const e = ship.whatItFrees;
  const freed = gainedDueNowOf(ship);
  if (!e.computed || e.ordersLost !== 0 || e.ordersGained === null || freed === null || freed <= 0)
    return null;
  const other = firstLateShipment(detail);
  const o = other?.whatItFrees;
  if (!other || !o || other.shipmentId === ship.shipmentId || !o.computed) return null;
  if (o.ordersGained === null || o.ordersLost === null || o.ordersLost <= 0) return null;
  const otherNet = o.ordersGained - o.ordersLost;
  if (otherNet <= e.ordersGained) return null;
  const b = detail.shortage.figures.blockedOrders;
  return V.adviceAim({
    single: actionShipment(detail, ship).single,
    freed,
    dueNow: b.overdue + b.today,
    other: controlShipment(detail, other),
    otherNet,
    otherLost: o.ordersLost,
  });
}

/**
 * The advice at the top of the view, while the shortage waits for a decision: a question in weight 600, built from the
 * rules' option and its shipment, then one short sentence of what it frees. The sentence is the aim where another
 * shipment frees more in all; else, where the advised shipment frees orders due now and loses no ready order, what it
 * frees ("They free all 3 orders due now and 53 later ones, with none lost."); else there is none.
 */
export function adviceOf(detail: ShortageDetail): { question: string; aim: string | null } | null {
  if (!actionSentence(detail)) return null;
  const lead = leadOf(detail);
  if (!lead) return null;
  const shipment = lead.ship ? actionShipment(detail, lead.ship) : null;
  const question = V.adviceQuestion({
    optionId: lead.option.optionId,
    sentence: lead.option.sentence,
    shipment,
  });
  const aim = recommendedAimOf(detail);
  if (aim) return { question, aim };
  const e = lead.ship?.whatItFrees;
  const freed = lead.ship ? gainedDueNowOf(lead.ship) : null;
  const b = detail.shortage.figures.blockedOrders;
  const dueNow = b.overdue + b.today;
  if (
    !shipment ||
    lead.option.optionId === 'hold_review' ||
    !e?.computed ||
    e.ordersLost !== 0 ||
    e.ordersGained === null ||
    freed === null ||
    freed <= 0 ||
    dueNow <= 0
  )
    return { question, aim: null };
  return {
    question,
    aim: V.adviceAlone({
      single: shipment.single,
      freed,
      dueNow,
      later: Math.max(0, e.ordersGained - freed),
    }),
  };
}

/**
 * The advice, at the top of the view while the shortage waits for a decision: the question in weight 600, then, where
 * it has one, the sentence of what it frees.
 */
function Action({ detail }: { detail: ShortageDetail }) {
  const advice = adviceOf(detail);
  if (!advice) return null;
  return (
    <Group gap={8} wrap="nowrap" align="flex-start" className="sh-action" data-testid="shortage-action">
      <IconBolt size={18} aria-hidden className="sh-action-icon" />
      <div>
        <Text fw={600} className="sh-action-text" data-testid="shortage-question">
          {advice.question}
        </Text>
        {advice.aim ? (
          <Text size="sm" className="sh-action-aim" data-testid="shortage-aim">
            {advice.aim}
          </Text>
        ) : null}
      </div>
    </Group>
  );
}

/**
 * The shortage view's body under its title, the whole choice first: the advice, the tiles of the shipment it names
 * (and of the first late one), the options with the Decide button, the product's steps, and how many packs are enough;
 * then the rest under four closed headings: the stock and the incoming deliveries, every undelivered shipment, the
 * shortage in figures, and how the options were ranked.
 */
export function FixBlock({
  detail,
  worklistUrl,
  timeZone,
  held = false,
  asked = true,
  decision = null,
  inbound = null,
  figures = null,
  shipmentsOpen = false,
  onShipmentsOpen,
  overdueBasis = 'past_committed',
}: {
  detail: ShortageDetail;
  worklistUrl: string | null;
  timeZone: string;
  held?: boolean;
  /** Whether its analysis was asked for, or comes by itself: until then it does not say "Analysing". */
  asked?: boolean;
  /** The options and the Decide button, drawn directly under the tiles. */
  decision?: ReactNode;
  /** The table of undelivered shipments, under its closed heading. */
  inbound?: ReactNode;
  /** The shortage in figures, under its closed heading. */
  figures?: ReactNode;
  /** Whether the heading of every undelivered shipment stands open, and what hears it open or close. */
  shipmentsOpen?: boolean;
  onShipmentsOpen?: (open: boolean) => void;
  overdueBasis?: 'past_committed' | 'past_eta';
}) {
  const [selected, setSelected] = useState<string | null>(null);
  const ship = detail.evidence.inbound.find((s) => s.shipmentId === selected) ?? firstLateShipment(detail);
  return (
    <>
      <Action detail={detail} />
      {ship ? <ResultTiles key={ship.shipmentId} detail={detail} ship={ship} /> : null}
      {decision}
      {/* The product's steps for this decision, under the Decide row that answers its task. */}
      <ProductSteps detail={detail} worklistUrl={worklistUrl} timeZone={timeZone} held={held} />
      {/* How many packs of the picked shipment are enough: drawn again from its start for another shipment or plan. */}
      {ship ? (
        <PacksControl key={`${detail.context.planId} ${ship.shipmentId}`} detail={detail} ship={ship} />
      ) : null}
      <div className="sh-folds" data-testid="shortage-folds">
        <Fold title={V.FOLD_STOCK} testId="fold-stock">
          <Situation detail={detail} ship={ship} onSelect={setSelected} />
        </Fold>
        {inbound ? (
          <Fold
            title={V.foldShipments(detail.shortage.partName, detail.evidence.inbound.length)}
            testId="fold-shipments"
            open={shipmentsOpen}
            onOpenChange={onShipmentsOpen}
          >
            {inbound}
          </Fold>
        ) : null}
        {figures ? (
          <Fold title={V.FOLD_FIGURES} testId="fold-figures">
            {figures}
          </Fold>
        ) : null}
        <Fold title={V.FOLD_RANKED} testId="fold-ranked">
          <ProposalBlock detail={detail} asked={asked} overdueBasis={overdueBasis} />
          {ship ? (
            <Box className="sh-fix" data-testid="shortage-fix" data-kit-tour="shortage-fix">
              <EffectSentence detail={detail} ship={ship} />
            </Box>
          ) : null}
        </Fold>
      </div>
    </>
  );
}
