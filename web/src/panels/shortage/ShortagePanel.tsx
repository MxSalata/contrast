import {
  Alert,
  Anchor,
  Badge,
  Box,
  Button,
  Group,
  Loader,
  Paper,
  Stack,
  Table,
  Text,
  Title,
  VisuallyHidden,
} from '@mantine/core';
import {
  IconAlertTriangle,
  IconArrowLeft,
  IconCircleCheck,
  IconCheck,
  IconClockHour4,
  IconTruckDelivery,
} from '@tabler/icons-react';
import { useQueryClient } from '@tanstack/react-query';
import { useEffect, useId, useLayoutEffect, useRef, useState, type MouseEvent } from 'react';
import { useMediaQuery } from '@mantine/hooks';
import { ApiError, isStaleAnswer } from '@/api/client';
import { actionTime, count, percent, quantityWithUnit, shortDate } from '@/api/format';
import { keys, useAnalysisAsked, useBoardAnswerHeld, useShortage, useWorkspaceInfo } from '@/api/hooks';
import { useHeldUnread, useHolder, useOwnPresses } from '@/api/ownChange';
import { ReadAgain } from '@/panels/ReadAgain';
import { StillWaiting, stillWaiting } from '@/panels/StillWaiting';
import { showShortage } from '@/api/shownShortage';
import type { InboundView, ReceiptEnvelope, ShortageDetail } from '@/api/types';
import * as W from '@/api/words';
import { Hint } from '@/kit/components/Hint';
import { backToBoardPressed, homeAddress, markReturn } from '@/routes';
import { useTourTarget } from '@/kit/tour';
import { RECEIPT_ROW, RECEIPT_TARGET } from '@/tour';
import { ScrollTable } from '@/ScrollTable';
import { Details } from '@/panels/Details';
import { ProductHeldLink } from '@/panels/product';
import { SEE_IT } from '@/panels/product/words';
import { planDetail, receiptDetail, stillShortLater, zonedDecided } from './afterWords';
import { DecisionArea } from './DecisionArea';
import { FixBlock, firstLateShipment } from './FixBlock';
import { focusBackTarget } from './focusBack';
import {
  dueOrExpectedToday,
  gainedDueNowOf,
  rangeOf,
  inboundStatus,
  receivedAlone,
  suggestedShipment,
} from './inbound';
export { inboundStatus, inboundStatusInSentence, suggestedShipment } from './inbound';
import { listDate } from './OrderListView';
import { PacksLink } from './PacksLink';
import { ReceiptDialog } from './ReceiptDialog';
import * as A from './actionWords';
import { leadOf } from './proposal';
import * as R from './receiptWords';
import { useRecordedReceipt } from './receiptStore';
import * as V from './viewWords';
import * as P from './words';
import './shortage.css';

/** Seconds between reads of the shortage while its decision waits, so a replaced decision issue is seen. */
export const HELD_CHECK_SECONDS = 5;
export { WAIT_NOTE_SECONDS } from './FixBlock';

type Shortage = ShortageDetail['shortage'];

/** The state line of a shortage, as the list and the panel both show it. */
export function lineOf(detail: Shortage, timeZone: string, analysing = false): string {
  const resolvedAt = detail.resolvedAt ? actionTime(detail.resolvedAt, timeZone) : null;
  const { resolvedPlanId } = detail;
  if (detail.state === 'resolved' && resolvedPlanId)
    return P.resolvedLine(resolvedPlanId, resolvedAt ?? '').trim();
  return W.shortageLine({
    partName: detail.partName,
    state: detail.state,
    blocked: detail.figures.blockedOrders,
    issueState: detail.decisionIssue?.state ?? (analysing ? 'analysing' : null),
    actionSentence: detail.actionOutstanding
      ? zonedDecided(detail.actionOutstanding.sentence, detail.actionOutstanding.decidedAt, timeZone)
      : null,
    resolvedAt,
    choiceKept: !!detail.decisionIssue?.chosen,
    failureCause: detail.decisionIssue?.failureCause ?? null,
  });
}

/** The shortage's first line on the board: the view's first sentence with a short tail, so it keeps to one line. */
export function boardLineOf(detail: Shortage, timeZone: string): string {
  const resolvedAt = detail.resolvedAt ? actionTime(detail.resolvedAt, timeZone) : null;
  if (detail.state === 'resolved' && detail.resolvedPlanId)
    return P.resolvedLine(detail.resolvedPlanId, resolvedAt ?? '').trim();
  const action = detail.actionOutstanding;
  return W.boardShortageLine({
    partName: detail.partName,
    state: detail.state,
    blocked: detail.figures.blockedOrders,
    issueState: detail.decisionIssue?.state ?? null,
    decided: action ? { optionId: action.optionId, time: actionTime(action.decidedAt, timeZone) } : null,
    resolvedAt,
    choiceKept: !!detail.decisionIssue?.chosen,
    failureCause: detail.decisionIssue?.failureCause ?? null,
  });
}

/**
 * What the panel shows from a fresh read, given the detail it kept while a decision was awaited. A proposal is never
 * swapped under its reader: once the evidence moves, the kept one stays, read only, until "Refresh".
 */
export function heldView(
  held: ShortageDetail | null,
  fresh: ShortageDetail,
): { shown: ShortageDetail; held: boolean } {
  if (!held || fresh.shortage.state !== 'decision_required') return { shown: fresh, held: false };
  // A kept proposal belongs to its own shortage: another shortage's answer is always shown as it is.
  if (held.shortage.episodeId !== fresh.shortage.episodeId) return { shown: fresh, held: false };
  const was = held.shortage.decisionIssue;
  const now = fresh.shortage.decisionIssue;
  if (was && now && was.decisionIssueId === now.decisionIssueId) {
    if (now.state === 'superseded' || fresh.evidence.evidenceChanged) return { shown: held, held: true };
    return { shown: fresh, held: false };
  }
  return { shown: held, held: true };
}

/**
 * Why the shortage asks for a decision again, under its state line, with the decision that was in force before it
 * struck through.
 */
export function ReReview({ detail, timeZone }: { detail: ShortageDetail; timeZone?: string }) {
  const { lastTrigger, previousAction } = detail.shortage;
  if (!lastTrigger) return null;
  return (
    <Box className="sh-again">
      <Text size="sm" fw={600} data-testid="re-review-line">
        {P.REVIEW_AGAIN[lastTrigger]}
      </Text>
      {previousAction && lastTrigger === 'receipt' && timeZone ? (
        <Hint label={W.ACTION_TIME_TITLE}>
          <Text size="sm" c="dimmed" data-testid="previous-action">
            {W.decidedBeforeReceipt(actionTime(previousAction.decidedAt, timeZone), previousAction.optionId)}
          </Text>
        </Hint>
      ) : previousAction ? (
        <Text size="sm" c="dimmed">
          {P.EARLIER_DECISION}
          <s data-testid="previous-action">
            {timeZone
              ? zonedDecided(previousAction.sentence, previousAction.decidedAt, timeZone)
              : previousAction.sentence}
          </s>
        </Text>
      ) : null}
    </Box>
  );
}

function Figures({ detail }: { detail: ShortageDetail }) {
  const { shortage, evidence } = detail;
  const b = shortage.figures.blockedOrders;
  const due = [
    ...(evidence.blockedOrdersByGroup.overdue ?? []),
    ...(evidence.blockedOrdersByGroup.today ?? []),
  ];
  const rows: [string, number, string][] = [
    [W.DUE_ROWS[0], b.overdue + b.today, due.map((r) => r.customerName).join(', ')],
    [W.DUE_ROWS[1], b.next_7_days, ''],
    [W.DUE_ROWS[2], b.later, ''],
    [W.DUE_ROWS[3], b.total, ''],
  ];
  return (
    // Under its closed heading, "The shortage in figures", which names it.
    <Box data-kit-tour="shortage-figures">
      <ScrollTable minWidth={300}>
        <Table aria-label={W.ORDERS_IT_BLOCKS} verticalSpacing={6} className="sh-table">
          <Table.Thead>
            <Table.Tr>
              <Table.Th scope="col">Due</Table.Th>
              <Table.Th scope="col" ta="right">
                {W.blockedBy(shortage.partName)}
              </Table.Th>
              <Table.Th scope="col">Note</Table.Th>
            </Table.Tr>
          </Table.Thead>
          <Table.Tbody>
            {rows.map(([label, n, note], i) => (
              <Table.Tr key={label} className={i === 3 ? 'sh-total' : undefined}>
                <Table.Th scope="row" fw={i === 3 ? 700 : 400}>
                  {label}
                </Table.Th>
                <Table.Td ta="right" className="sh-num">
                  <span className="sh-figure-cell">
                    {count(n)}
                    {i < 3 ? (
                      <span className="sh-figure-track" aria-hidden="true">
                        <span
                          className="sh-picture-short"
                          style={{ width: `${b.total ? (n / b.total) * 100 : 0}%` }}
                        />
                      </span>
                    ) : null}
                  </span>
                </Table.Td>
                <Table.Td c="dimmed">{note}</Table.Td>
              </Table.Tr>
            ))}
          </Table.Tbody>
        </Table>
      </ScrollTable>
      <Text size="sm" mt={6}>
        {W.unitsShortLine(shortage.figures.unitsShort, shortage.partName)}
      </Text>
      <Text size="sm" c="dimmed" mt={2} data-testid="figures-first-reason">
        {W.FIRST_REASON_ON_BOARD}
      </Text>
    </Box>
  );
}

/** A shipment's own effect in its cell, broken only after its comma: "104 more ready," then "9 become short". */
/** Whether a shipment's effect is known as figures, so it can stand as signed numbers in their columns. */
const signed = (s: InboundView) =>
  !s.whatItFrees.calculating &&
  s.whatItFrees.computed &&
  s.whatItFrees.ordersGained !== null &&
  s.whatItFrees.ordersLost !== null;

/** A shipment's own effect in words, gained, lost and net: "104 more ready, 9 become short; net +95". */
const receivedAloneWithNet = (s: InboundView) => {
  const words = receivedAlone(s);
  const e = s.whatItFrees;
  return words && e.ordersGained !== null && e.ordersLost !== null
    ? words + P.aloneNetWords(e.ordersGained - e.ordersLost)
    : words;
};

function ReceivedAlone({ text }: { text: string }) {
  const cut = text.indexOf(', ');
  if (cut < 0) return <>{text}</>;
  return (
    <>
      <span className="sh-nowrap">{text.slice(0, cut + 1)}</span>{' '}
      <span className="sh-nowrap">{text.slice(cut + 2)}</span>
    </>
  );
}

/** The room left between the header and the marked row the tour's seventh card asks for, so its ring shows whole. */
const MARKED_ROW_ROOM_PX = 16;

export function Inbound({
  detail,
  onRecord,
  carrier,
  pointed = null,
}: {
  detail: ShortageDetail;
  onRecord(shipmentId: string): void;
  /** Whether the tour's seventh step points here: until a receipt is recorded from this view. */
  carrier: boolean;
  /** The shipment the decision's next step points at, whose row is marked. */
  pointed?: string | null;
}) {
  const { shortage, evidence, context } = detail;
  const headingId = useId();
  const othersId = useId();
  const suggested = suggestedShipment(evidence.inbound);
  const dueNow = shortage.figures.blockedOrders.overdue + shortage.figures.blockedOrders.today;
  // While the tour's seventh card asks for the marked row's Record receipt on a wide screen, the card stands beside that
  // row (its tour name, below) and the row is brought just under the header, so the card, taller than half the screen,
  // has the room below the row and stands there, clear of it. Looked at again as the view settles, unless the reader
  // has scrolled since. A phone's card is its own bar, by the whole section as before.
  const phone = useMediaQuery('(max-width: 47.99em)', false, { getInitialValueInEffect: false });
  const tourAtRow = useTourTarget() === RECEIPT_TARGET && carrier && !phone;
  const markedRow = useRef<HTMLTableRowElement | null>(null);
  const suggestedId = suggested?.shipmentId;
  useEffect(() => {
    if (!tourAtRow || !suggestedId) return;
    let left: number | null = null;
    const bring = () => {
      const row = markedRow.current;
      if (!row || (left !== null && Math.abs(window.scrollY - left) > 2)) return;
      const under = document.querySelector('.app-header')?.getBoundingClientRect().bottom ?? 0;
      const top = Math.max(
        0,
        Math.round(window.scrollY + row.getBoundingClientRect().top - under - MARKED_ROW_ROOM_PX),
      );
      if (Math.abs(top - window.scrollY) > 2) window.scrollTo({ top });
      left = window.scrollY;
    };
    bring();
    const timers = [400, 1200].map((ms) => window.setTimeout(bring, ms));
    return () => timers.forEach((t) => window.clearTimeout(t));
  }, [tourAtRow, suggestedId]);
  const others = dueOrExpectedToday(evidence.inbound, firstLateShipment(detail), context.planningDate);
  // Gained, lost and net together: each shipment's net is its own gain less its own loss, and the line gives the lowest
  // and highest of those nets beside the ranges of gains and losses.
  const othersLine = A.othersDueTodayLine({
    partName: shortage.partName,
    shipments: others.length,
    gained: rangeOf(others, (s) => s.whatItFrees.ordersGained),
    lost: rangeOf(others, (s) => s.whatItFrees.ordersLost),
    net: rangeOf(others, (s) =>
      s.whatItFrees.ordersGained === null || s.whatItFrees.ordersLost === null
        ? null
        : s.whatItFrees.ordersGained - s.whatItFrees.ordersLost,
    ),
  });
  // The supplier the chase option names: its on-time record stands under the table, beside its rows.
  const chaseId = shortage.decisionIssue?.options.find((o) => o.optionId === 'chase_supplier')?.shipmentId;
  const chased = chaseId ? (evidence.inbound.find((s) => s.shipmentId === chaseId) ?? null) : null;
  // A receipt is recorded in a workspace of one's own: the demo's shared view offers no button, and says so once.
  const canRecord = !context.readOnly;
  const columns = [
    ...W.inboundColumns(shortDate(context.planningDate).replace(/^\w+ /, '')),
    ...(canRecord ? [R.RECEIPT_COLUMN] : []),
  ];
  return (
    // The tour's seventh step shows the shipments, whose rows each offer "Record receipt".
    // Under its closed heading, "Every undelivered shipment of candy canes (11)", which names the table.
    <Box className="sh-inbound" data-kit-tour={carrier ? RECEIPT_TARGET : undefined}>
      <Group gap="xs" align="center" wrap="wrap">
        <IconTruckDelivery size={18} aria-hidden />
        <VisuallyHidden id={headingId}>
          {V.foldShipments(shortage.partName, evidence.inbound.length)}
        </VisuallyHidden>
        <Badge variant="outline" color="gray" radius="xl" className="sh-chip-dashed" tt="none">
          {W.EXPECTED_NOT_STOCK}
        </Badge>
        {evidence.inbound.length > 0 && canRecord ? (
          <Text size="sm" data-testid="receipt-when">
            {P.receiptOnlyWhenIn(shortage.partName)}
          </Text>
        ) : null}
      </Group>
      {evidence.inbound.length === 0 ? (
        <Text size="sm" mt={6}>
          {W.NO_INBOUND}
        </Text>
      ) : (
        <ScrollTable minWidth={820}>
          <Table
            aria-labelledby={headingId}
            aria-describedby={othersLine ? othersId : undefined}
            verticalSpacing={6}
            horizontalSpacing={8}
            className="sh-table"
          >
            <Table.Thead>
              <Table.Tr>
                {columns.map((c, i) => (
                  <Table.Th key={c} scope="col" ta={i === 1 ? 'right' : undefined}>
                    {/* The receipt's buttons name themselves: their column's name is for a screen reader. The effect's
                        column is four figures, each under a small heading of its own. */}
                    {c === R.RECEIPT_COLUMN ? (
                      <VisuallyHidden>{c}</VisuallyHidden>
                    ) : c === W.IF_RECEIVED_ALONE ? (
                      <>
                        <span data-testid="alone-heading">{c}</span>
                        <span className="sh-signed sh-signed-head" aria-hidden="true">
                          <span>{P.ALONE_READY}</span>
                          <span>{P.ALONE_SHORT}</span>
                          <span>{P.ALONE_NET}</span>
                          <span>{P.aloneToday(dueNow)}</span>
                        </span>
                      </>
                    ) : (
                      c
                    )}
                  </Table.Th>
                ))}
              </Table.Tr>
            </Table.Thead>
            <Table.Tbody>
              {evidence.inbound.map((s) => {
                const st = inboundStatus(s, context.planningDate);
                const qty = s.lines
                  .filter((l) => l.partId === shortage.partId)
                  .reduce((n, l) => n + l.quantity, 0);
                const freedDueNow = gainedDueNowOf(s) ?? 0;
                return (
                  <Table.Tr
                    key={s.shipmentId}
                    data-testid={`inbound-${s.shipmentId}`}
                    data-suggested={s === suggested || undefined}
                    data-kit-tour={carrier && !phone && s === suggested ? RECEIPT_ROW : undefined}
                    ref={s === suggested ? markedRow : undefined}
                    data-pointed={s.shipmentId === pointed || undefined}
                  >
                    <Table.Td className="sh-supplier">
                      {s.supplierName}
                      {s === suggested ? (
                        <Text
                          component="span"
                          size="xs"
                          fw={600}
                          className="sh-suggested"
                          data-testid="suggested-shipment"
                        >
                          {P.suggestedRow({
                            ordersGained: s.whatItFrees.ordersGained ?? 0,
                            gainedDueNow: gainedDueNowOf(s),
                            dueNow,
                          })}
                        </Text>
                      ) : null}
                    </Table.Td>
                    <Table.Td ta="right" className="sh-num sh-quantity" data-label={columns[1]}>
                      {count(qty)}
                    </Table.Td>
                    {/* A date in the planning date's year without its year, as the snapshot's own date gives it. */}
                    <Table.Td className="sh-nowrap sh-promised" data-label={columns[2]}>
                      {listDate(s.committed, context.planningDate)}
                    </Table.Td>
                    <Table.Td className="sh-nowrap sh-expected" data-label={columns[3]}>
                      {listDate(s.eta, context.planningDate)}
                    </Table.Td>
                    <Table.Td className="sh-status">
                      <Badge
                        color={st.color}
                        variant="light"
                        radius="xl"
                        tt="none"
                        leftSection={<IconClockHour4 size={13} aria-hidden />}
                      >
                        {st.text}
                      </Badge>
                    </Table.Td>
                    {/* The effect in words, for a reader of words, and as signed figures in four columns: the orders
                        that become ready, the ready ones that become short, the net, and what it does for the orders
                        due now. */}
                    <Table.Td className="sh-alone" data-label={W.IF_RECEIVED_ALONE}>
                      <span
                        className={signed(s) ? 'app-sr' : undefined}
                        data-testid={`received-alone-${s.shipmentId}`}
                      >
                        {s.whatItFrees.calculating ? (
                          P.CALCULATING
                        ) : (
                          <ReceivedAlone text={receivedAloneWithNet(s) || P.NOT_CALCULATED} />
                        )}
                        {/* The third figure in words too, since the signed figures are hidden from a reader of words. */}
                        {signed(s) && dueNow > 0 && freedDueNow > 0
                          ? `; ${P.aloneFreesWords(freedDueNow, dueNow)}`
                          : null}
                      </span>
                      {signed(s) ? (
                        <span className="sh-signed" aria-hidden="true" data-testid={`signed-${s.shipmentId}`}>
                          <span className="sh-signed-gain" data-label={P.ALONE_READY}>
                            {P.aloneGain(s.whatItFrees.ordersGained ?? 0)}
                          </span>
                          <span
                            className={s.whatItFrees.ordersLost ? 'sh-signed-loss' : 'sh-signed-none'}
                            data-label={P.ALONE_SHORT}
                          >
                            {P.aloneLoss(s.whatItFrees.ordersLost ?? 0)}
                          </span>
                          <span className="sh-signed-net" data-label={P.ALONE_NET}>
                            {P.aloneNet((s.whatItFrees.ordersGained ?? 0) - (s.whatItFrees.ordersLost ?? 0))}
                          </span>
                          <span className="sh-signed-today" data-label={P.aloneToday(dueNow)}>
                            {dueNow > 0 && (gainedDueNowOf(s) ?? 0) > 0 ? (
                              <>
                                {gainedDueNowOf(s) === dueNow ? <IconCheck size={14} aria-hidden /> : null}
                                {P.aloneFrees(gainedDueNowOf(s) ?? 0, dueNow)}
                              </>
                            ) : (
                              '-'
                            )}
                          </span>
                        </span>
                      ) : null}
                    </Table.Td>
                    {canRecord ? (
                      <Table.Td className="sh-record">
                        <Button
                          size="compact-xs"
                          variant="default"
                          onClick={() => onRecord(s.shipmentId)}
                          aria-label={R.recordReceiptLabel(
                            s.supplierName,
                            quantityWithUnit(qty, shortage.partName),
                          )}
                          data-testid={`record-receipt-${s.shipmentId}`}
                        >
                          {R.RECORD_RECEIPT}
                        </Button>
                      </Table.Td>
                    ) : null}
                  </Table.Tr>
                );
              })}
            </Table.Tbody>
          </Table>
        </ScrollTable>
      )}
      {/* The line about the other shipments stands under the table, outside its scroll box: it is read whole at any
          width, and still describes the table. */}
      {evidence.inbound.length > 0 && othersLine ? (
        <Text size="sm" className="sh-others" id={othersId} data-testid="fix-others">
          {othersLine}
        </Text>
      ) : null}
      {chased ? (
        <Text size="sm" c="dimmed" mt={4} data-testid="supplier-record">
          {V.supplierRecord(chased.supplierName, {
            committed: {
              ...chased.supplierRecord.onTimeCommitted,
              text: percent(chased.supplierRecord.onTimeCommitted),
            },
            requested: {
              ...chased.supplierRecord.onTimeRequested,
              text: percent(chased.supplierRecord.onTimeRequested),
            },
          })}
        </Text>
      ) : null}
      {!canRecord && evidence.inbound.length > 0 ? (
        <Text size="xs" c="dimmed" mt={4}>
          {R.READ_ONLY}
        </Text>
      ) : null}
      {evidence.receipts.length > 0 ? (
        <Box mt="sm" data-testid="received-here">
          <Title order={4} className="sh-h4">
            {R.RECEIVED_HERE}
          </Title>
          <Box component="ul" className="sh-received">
            {evidence.receipts.flatMap((r) =>
              r.lines
                .filter((l) => l.partId === shortage.partId)
                .map((l) => (
                  <li key={l.lotId}>
                    <Text size="sm" component="span">
                      {R.receivedLine(r, l)}
                    </Text>
                  </li>
                )),
            )}
          </Box>
          <Details
            lines={evidence.receipts
              .filter((r) => r.lines.some((l) => l.partId === shortage.partId))
              .map((r) => receiptDetail(r.receiptId))}
            testId="received-here-ids"
          />
        </Box>
      ) : null}
    </Box>
  );
}

/**
 * The confirmation of the receipt recorded from this view, at its top, given the focus when it appears. The tour's
 * seventh step then points here, so its card and its words after the receipt are in view with it.
 */
function Recorded({ answer, timeZone }: { answer: ReceiptEnvelope | null; timeZone: string }) {
  const ref = useRef<HTMLDivElement>(null);
  // The confirmation appears where the reader's pointer rests after "Record receipt" and takes the focus: the
  // explanation of its time stays shut until the reader leaves the confirmation, so nothing opens over it uninvited.
  const [left, setLeft] = useState(false);
  useEffect(() => {
    const el = ref.current;
    if (!answer || !el) return;
    const leave = () => setLeft(true);
    el.addEventListener('pointerleave', leave);
    el.addEventListener('focusout', leave);
    return () => {
      el.removeEventListener('pointerleave', leave);
      el.removeEventListener('focusout', leave);
    };
  }, [answer]);
  useEffect(() => {
    const el = ref.current;
    if (!answer || !el) return;
    el.focus({ preventScroll: true });
    // Brought into view below the sticky header, which would otherwise cover it, with a little room above it.
    const under = document.querySelector('.app-header')?.getBoundingClientRect().bottom ?? 0;
    const box = el.getBoundingClientRect();
    if (box.top < under + 8 || box.bottom > window.innerHeight)
      window.scrollTo({ top: Math.max(0, window.scrollY + box.top - under - 8) });
  }, [answer]);
  if (!answer) return null;
  return (
    <Alert
      ref={ref}
      tabIndex={-1}
      color="green"
      role="status"
      data-testid="receipt-recorded"
      data-kit-tour={RECEIPT_TARGET}
      className="sh-recorded"
    >
      <Text fw={700} mb={4} data-testid="receipt-recorded-due-now">
        {R.dueNowLead(answer.change)}
      </Text>
      <Hint label={left ? W.ACTION_TIME_TITLE : null}>
        <span data-testid="receipt-recorded-line">
          {R.recordedLine(
            answer.receipt,
            answer.change,
            actionTime(answer.receipt.recordedAt, timeZone),
            answer.productWrite?.writes === true,
          )}
        </span>
      </Hint>
      <Details
        lines={[receiptDetail(answer.receipt.receiptId), planDetail(answer.planId)]}
        testId="receipt-recorded-ids"
      />
      {/* The lot Contrast adds to the product's inventory, in the product's own records, one press away. */}
      {answer.productWrite?.writes ? (
        <Box mt={4}>
          <ProductHeldLink group="receipts" testId="receipt-see-in-product">
            {SEE_IT}
          </ProductHeldLink>
        </Box>
      ) : null}
      <Box mt={8}>
        <Button
          component="a"
          href={`#${homeAddress()}`}
          onClick={() => {
            backToBoardPressed();
            markReturn();
          }}
          size="xs"
          // Where the receipt made orders due now ready, releasing them is the next step: the one filled button.
          variant={answer.change.after.dueNow.ready > 0 ? 'filled' : 'default'}
          data-testid="receipt-back-to-board"
        >
          {P.backToRelease(answer.change.after.dueNow.ready)}
        </Button>
      </Box>
    </Alert>
  );
}

/** Brings an element under the sticky header, with a little room above it, and gives the focus to `focus`. */
function bringUnderHeader(el: HTMLElement, focus: HTMLElement | null): void {
  const under = document.querySelector('.app-header')?.getBoundingClientRect().bottom ?? 0;
  window.scrollTo({ top: Math.max(0, window.scrollY + el.getBoundingClientRect().top - under - 8) });
  focus?.focus({ preventScroll: true });
}

/** "How many packs": the packs control under the header, the focus on its first stop (else its heading). */
function jumpToPacks(): void {
  const control = document.querySelector<HTMLElement>('[data-testid="packs"]');
  if (!control) return;
  const first =
    control.querySelector<HTMLElement>('.sh-packs-stops button:not([disabled])') ??
    document.querySelector<HTMLElement>('[data-testid="packs-heading"]');
  if (first && !first.matches('button, a[href], input')) first.setAttribute('tabindex', '-1');
  bringUnderHeader(control.parentElement?.querySelector('[data-testid="packs-heading"]') ?? control, first);
}

/**
 * "Shipments (11)": every undelivered shipment opened and brought under the header, the focus on the "Record receipt"
 * of the shipment the decision or the rules name (`shipmentId`), else of the first row, else on the heading itself.
 */
function jumpToShipments(shipmentId: string | null): void {
  const fold = document.querySelector<HTMLDetailsElement>('[data-testid="fold-shipments"]');
  if (!fold) return;
  fold.open = true;
  const named = shipmentId
    ? document.querySelector<HTMLElement>(`[data-testid="record-receipt-${CSS.escape(shipmentId)}"]`)
    : null;
  const target =
    named ??
    fold.querySelector<HTMLElement>('[data-testid^="record-receipt-"]') ??
    fold.querySelector<HTMLElement>('summary');
  bringUnderHeader(fold, target);
}

/**
 * The line at the view's top: "Back to the board" at its left, then two jumps into the view, "How many packs" (where
 * the view shows the control) and "Shipments (11)". It scrolls with the page; on a phone it stays one row and scrolls
 * sideways.
 */
function JumpLine({
  detail,
  onBack,
  onShipments,
}: {
  detail: ShortageDetail | null;
  onBack: () => void;
  onShipments: (shipmentId: string | null) => void;
}) {
  const open = !!detail && detail.shortage.state !== 'resolved';
  const lead = detail ? leadOf(detail) : null;
  // The decision in force names its shipment; before it, the rules' pick does (`leadOf` reads both).
  const named = lead?.ship?.shipmentId ?? null;
  const jump = (event: MouseEvent, act: () => void) => {
    event.preventDefault();
    act();
  };
  return (
    <nav aria-label={V.JUMPS_NAME} className="sh-jumps" data-testid="shortage-jumps">
      <Anchor
        href={`#${homeAddress()}`}
        onClick={onBack}
        className="sh-back"
        size="sm"
        data-testid="back-to-board"
      >
        <IconArrowLeft size={15} aria-hidden /> {W.BACK_TO_BOARD}
      </Anchor>
      {open && detail.evidence.inbound.length > 0 ? (
        <>
          <span className="sh-jumps-sep" aria-hidden>
            ·
          </span>
          <Anchor
            href={`#/shortages/${encodeURIComponent(detail.shortage.episodeId)}`}
            onClick={(e) => jump(e, jumpToPacks)}
            size="sm"
            data-testid="jump-packs"
          >
            {V.JUMP_PACKS}
          </Anchor>
          <span className="sh-jumps-sep" aria-hidden>
            ·
          </span>
          <Anchor
            href={`#/shortages/${encodeURIComponent(detail.shortage.episodeId)}`}
            onClick={(e) => jump(e, () => onShipments(named))}
            size="sm"
            data-testid="jump-shipments"
          >
            {V.jumpShipments(detail.evidence.inbound.length)}
          </Anchor>
        </>
      ) : null}
    </nav>
  );
}

function PanelError({ error, onRetry }: { error: unknown; onRetry: () => void }) {
  // An address kept from before a reset (the browser's Back reaches it) names a shortage of a plan the workspace no
  // longer has. It is never asked for, so asking again changes nothing: the view's Back to the board is the way on.
  if (isStaleAnswer(error)) {
    return (
      <Alert
        role="alert"
        color="red"
        icon={<IconAlertTriangle size={18} aria-hidden />}
        title={W.NO_SUCH_SHORTAGE}
        data-testid="shortage-not-in-plan"
      />
    );
  }
  const message = error instanceof ApiError ? error.message : W.NO_SUCH_SHORTAGE;
  // No shortage by that id in this workspace: asking again gets the same answer, so the way on is Back to the board.
  if (error instanceof ApiError && error.status === 404)
    return (
      <Alert
        role="alert"
        color="red"
        icon={<IconAlertTriangle size={18} aria-hidden />}
        title={message}
        data-testid="shortage-not-found"
      />
    );
  return (
    <Alert role="alert" color="red" icon={<IconAlertTriangle size={18} aria-hidden />} title={message}>
      <Button size="xs" variant="light" color="red" onClick={onRetry}>
        {W.TRY_AGAIN}
      </Button>
    </Alert>
  );
}

/** The product's worklist address, once the workspace's answer carries one; none on the demo. */
const worklistOf = (links: object | undefined): string | null =>
  (links as { worklist?: string | null } | undefined)?.worklist ?? null;

/**
 * Whether what the view holds was read before it opened, of a decision issue that moves on by itself (none yet, being
 * raised, being analysed), while the view's own first read is under way.
 */
function readBeforeTheView(query: {
  data: ShortageDetail | undefined;
  isFetching: boolean;
  isFetchedAfterMount: boolean;
}): boolean {
  if (!query.data || query.isFetchedAfterMount || !query.isFetching) return false;
  const state = query.data.shortage.decisionIssue?.state;
  return state === undefined || state === 'raising' || state === 'analysing';
}

/**
 * The shortage view: one shortage with what to do first, the result of a receipt, the options and their decision, then
 * the picture, the evidence and the proposal.
 */
export function ShortagePanel({ episodeId }: { episodeId: string }) {
  const headingId = useId();
  const query = useShortage(episodeId);
  const info = useWorkspaceInfo();
  const recorded = useRecordedReceipt(episodeId);
  // The board reads this shortage for its own line, and that read may be minutes old when the view opens. An issue
  // that was still being raised or analysed then has usually moved on: the view draws it from its own first read, and
  // until that answers it shows that it is loading, never a state the product left behind.
  const fresh = readBeforeTheView(query) ? undefined : query.data;
  const timeZone = info.data?.rules.timeZone;
  const [receiptOf, setReceiptOf] = useState<{ shipmentId: string; supplierName: string } | null>(null);
  const opener = useRef<HTMLElement | null>(null);
  const openReceipt = (shipmentId: string) => {
    opener.current = document.activeElement instanceof HTMLElement ? document.activeElement : null;
    const s = query.data?.evidence.inbound.find((x) => x.shipmentId === shipmentId);
    setReceiptOf({ shipmentId, supplierName: s?.supplierName ?? '' });
  };
  // The dialog closes: the focus goes back to its button where the row is still there, or to the same control drawn
  // again while the dialog was open; after a receipt the view's confirmation takes it.
  const giveFocusBack = () => {
    const el = focusBackTarget(opener.current);
    if (el && !document.querySelector('[data-testid="receipt-recorded"]')) el.focus();
  };
  const closeReceipt = () => {
    setReceiptOf(null);
    setTimeout(giveFocusBack, 0);
  };
  // Once the dialog has finished fading, the focus is given back again if nothing holds it: what the view draws while
  // the dialog leaves can take away the control it went back to, and the page's body would keep it.
  const receiptGone = () => {
    const at = document.activeElement;
    if (!at || at === document.body || at === document.documentElement || !at.isConnected) giveFocusBack();
  };
  // After a decision about a shipment, its next step opens that shipment's receipt at once, the same dialog its row's
  // "Record receipt" opens, and marks its row in the table, whose fold it opens so the mark is in sight once the dialog
  // closes. Closed without a receipt, the dialog gives the focus back to the step that opened it.
  const [pointed, setPointed] = useState<string | null>(null);
  const [shipmentsOpen, setShipmentsOpen] = useState(false);
  const recordShipment = (shipmentId: string) => {
    setPointed(shipmentId);
    setShipmentsOpen(true);
    openReceipt(shipmentId);
  };
  const [held, setHeld] = useState<ShortageDetail | null>(null);
  // The reader's own change (a receipt, a decision, a release) is shown, never offered: the detail kept for him is let
  // go of at once from the press, and nothing is kept again until the first answer asked for after his change, which
  // shows its state. A change made before the view opened is already in its first read.
  const presses = useOwnPresses();
  const [ownSeen, setOwnSeen] = useState(presses);
  let kept = held;
  if (presses !== ownSeen) {
    setOwnSeen(presses);
    setHeld(null);
    kept = null;
  }
  // From the press until the shortage is read again after his own change, what the page holds is the state before it:
  // after a receipt, a release or a reset (a new plan) the view shows his confirmation and "Planning again." in place
  // of every sentence of that state. A decision or "Try again" is shown through the issue's move, from the press.
  const holder = useHolder(keys.shortage(episodeId));
  const beforeOwnAnswer = holder !== null;
  const planning = holder !== null && holder.kind !== 'decision';
  const view = fresh ? heldView(kept, fresh) : null;
  const detail = view?.shown;

  // Keep the last detail shown while a decision was awaited; drop it once the fresh read is shown instead. Set while
  // rendering, so the read that replaces the issue is never drawn before it is compared with the kept one.
  if (fresh && !view?.held && !beforeOwnAnswer) {
    const awaited =
      fresh.shortage.decisionIssue?.state === 'awaiting_decision' && !fresh.evidence.evidenceChanged;
    const next = awaited ? fresh : null;
    if (next !== held) setHeld(next);
  }

  // A receipt recorded here that closed this very shortage: the plan made with it has no such shortage, as the receipt's
  // answer says. The view says the shortage is closed, offers the way back to the board, and asks for it no more.
  const closedPart = detail?.shortage.partId;
  const closed =
    !!recorded && !!closedPart && recorded.change.shortages.closed.some((x) => x.partId === closedPart);
  // A receipt recorded here that left no order due now short of this ingredient: under the green result the view says
  // the shortage is left for later orders only, and asks for no decision in that line.
  const blockedNow = detail?.shortage.figures.blockedOrders;
  const laterOnly =
    !!recorded &&
    !closed &&
    !!blockedNow &&
    detail?.shortage.state !== 'resolved' &&
    blockedNow.overdue + blockedNow.today === 0 &&
    blockedNow.total > 0;

  // While a decision is awaited, read the shortage again every few seconds; the timer ends with the view. A read still
  // under way when the timer comes round is left to finish, so an answer slower than the period is still shown.
  const awaiting = fresh?.shortage.decisionIssue?.state === 'awaiting_decision';
  const { refetch } = query;
  useEffect(() => {
    if (!awaiting || closed) return;
    const t = setInterval(() => void refetch({ cancelRefetch: false }), HELD_CHECK_SECONDS * 1000);
    return () => clearInterval(t);
  }, [awaiting, closed, refetch]);

  const refresh = () => {
    setHeld(null);
    void refetch();
  };

  // What the view shows, the kept proposal included, is what the tour's cards over it read: written as it is drawn,
  // before the page is painted, and taken back when the view closes.
  // While it draws its loading or error form it says it shows no shortage, never an answer it does not draw.
  const client = useQueryClient();
  const drawsDetail = !info.isError && !!detail && !!timeZone;
  const shownDetail = drawsDetail ? (view?.shown ?? null) : null;
  const shownKept = drawsDetail && !!view?.held;
  useLayoutEffect(() => {
    showShortage(client, episodeId, { detail: shownDetail, kept: shownKept });
  }, [client, episodeId, shownDetail, shownKept]);
  // A read after the reader's own change that failed, or had no answer in time: the held line says so, with "Read again".
  const unread = useHeldUnread(keys.shortage(episodeId));
  // Outside the base workspace nothing says "Analysing" before the view has asked for the analysis.
  const asked = useAnalysisAsked(detail);
  // A read in the background that failed keeps the answer on the page, with a line that it could not be read again.
  const notReadAgain = query.isError && !!detail && !planning && !closed;
  useLayoutEffect(() => () => showShortage(client, episodeId, null), [client, episodeId]);

  // The view replaces the board: it opens at its top with its heading focused, wherever the board was scrolled.
  const headingRef = useRef<HTMLHeadingElement>(null);
  useLayoutEffect(() => {
    window.scrollTo(0, 0);
    headingRef.current?.focus({ preventScroll: true });
  }, []);

  // Every undelivered shipment opens by itself where a receipt is the next step: a decision is in force, today's orders
  // due now are released, or the tour's card about the receipt points into this view. The reader may close it again.
  const tourAtReceipt = useTourTarget() === RECEIPT_TARGET && !recorded;
  const decisionInForce = !!detail?.shortage.actionOutstanding;
  const released = useBoardAnswerHeld(keys.board('due_now'))?.summary.dueNow.released;
  const releasedToday = (typeof released === 'number' ? released : (released?.orders ?? 0)) > 0;
  const autoOpen = decisionInForce || tourAtReceipt || releasedToday;
  const [autoSeen, setAutoSeen] = useState(false);
  if (autoOpen !== autoSeen) {
    setAutoSeen(autoOpen);
    if (autoOpen) setShipmentsOpen(true);
  }

  // The title joins the state line while the shortage waits for the reader's decision with orders due now blocked:
  // "Candy canes: short. 3 orders due now blocked." The options and the Decide button under it ask for the decision.
  const dueNowBlocked = detail
    ? detail.shortage.figures.blockedOrders.overdue + detail.shortage.figures.blockedOrders.today
    : 0;
  // Once decided, the line under the options says the decision, with the next step under it; the title goes on saying
  // what is still short, as while the decision was awaited, so the decision is said once on the page.
  const decidedBelow =
    !!detail &&
    !view?.held &&
    !detail.evidence.evidenceChanged &&
    detail.shortage.state === 'action_outstanding' &&
    !!detail.shortage.actionOutstanding &&
    detail.shortage.decisionIssue?.state === 'decided';
  const titleJoined =
    !!detail &&
    !closed &&
    !planning &&
    !laterOnly &&
    !view?.held &&
    ((detail.shortage.state === 'decision_required' &&
      detail.shortage.decisionIssue?.state === 'awaiting_decision') ||
      decidedBelow) &&
    dueNowBlocked > 0;
  // After a receipt that leaves no order due now short, or closes the shortage, the title says so in the page's ink; so
  // does a decided shortage with none due now, whose line says the same words.
  const titleClass = closed
    ? 'sh-title sh-title-closed'
    : laterOnly || (decidedBelow && dueNowBlocked === 0)
      ? 'sh-title sh-title-ink'
      : 'sh-title';
  const backToBoard = () => {
    backToBoardPressed();
    markReturn();
  };

  return (
    <section aria-labelledby={headingId} data-kit-tour="shortage" className="sh-panel">
      <JumpLine
        detail={detail ?? null}
        onBack={backToBoard}
        onShipments={(id) => {
          setShipmentsOpen(true);
          jumpToShipments(id);
        }}
      />
      <Paper withBorder radius="md" className="sh-paper">
        <div className="sh-title-row">
          <Title
            order={2}
            id={headingId}
            className="sh-overline"
            ref={headingRef}
            tabIndex={-1}
            data-testid="shortage-heading"
          >
            {W.EVIDENCE_ISSUE}
          </Title>
          {detail && timeZone && !info.isError ? (
            <Title order={3} className={titleClass} data-testid="shortage-title">
              {closed ? <IconCircleCheck size={22} aria-hidden className="sh-closed-icon" /> : null}
              {closed ? (
                R.noLongerShortHeading(detail.shortage.partName)
              ) : laterOnly ? (
                R.noneShortDueNowHeading(detail.shortage.partName)
              ) : titleJoined ? (
                // The state line joined to the title: its own test id stays on the words it holds.
                <>
                  {V.titleShort(detail.shortage.partName)}{' '}
                  <span data-testid="shortage-state-line">{V.dueNowBlocked(dueNowBlocked)}</span>
                </>
              ) : (
                W.shortHeading(detail.shortage.partName)
              )}
            </Title>
          ) : null}
        </div>
        {query.isError && !detail ? (
          <PanelError error={query.error} onRetry={() => void query.refetch()} />
        ) : info.isError ? (
          <PanelError error={info.error} onRetry={() => void info.refetch()} />
        ) : (!detail && stillWaiting(query)) || (!timeZone && stillWaiting(info)) ? (
          <StillWaiting
            readKeys={[...(detail ? [] : [keys.shortage(episodeId)]), ...(timeZone ? [] : [keys.info])]}
            testId="shortage-still-waiting"
          />
        ) : !detail || !timeZone ? (
          <Group gap="xs" role="status" py="md">
            <Loader size="sm" aria-hidden />
            <Text>{W.LOADING}</Text>
          </Group>
        ) : (
          <Stack gap={0} className="sh-body">
            <Recorded answer={recorded} timeZone={timeZone} />
            {notReadAgain ? (
              <Group gap={8} className="sh-not-read" data-testid="shortage-not-read-again">
                <Text size="sm" role="status">
                  {W.SHORTAGE_NOT_READ_AGAIN}
                </Text>
                <Button size="xs" variant="default" onClick={() => void query.refetch()}>
                  {W.TRY_AGAIN}
                </Button>
              </Group>
            ) : null}
            <Box className="sh-head">
              {closed ? (
                // The way back to the board is the green box's, above, which names what can be released there.
                <Text data-testid="shortage-closed" role="status" className="sh-state-line">
                  {R.closedByReceipt(detail.shortage.partName)}
                </Text>
              ) : planning ? (
                <Box>
                  <Text data-testid="shortage-planning" role="status" className="sh-state-line">
                    {unread ? W.HELD_UNREAD : W.PLANNING_AGAIN}
                  </Text>
                  <ReadAgain readKey={keys.shortage(episodeId)} testId="shortage-read-again" />
                </Box>
              ) : titleJoined ? null : (
                <Hint
                  label={
                    !decidedBelow &&
                    detail.shortage.state === 'action_outstanding' &&
                    detail.shortage.decisionIssue?.state !== 'deciding'
                      ? W.ACTION_TIME_TITLE
                      : null
                  }
                >
                  <Text data-testid="shortage-state-line" className="sh-state-line">
                    {laterOnly || decidedBelow
                      ? stillShortLater(detail.shortage.partName, detail.shortage.figures.blockedOrders.total)
                      : lineOf(
                          detail.shortage,
                          timeZone,
                          detail.context.kind === 'base' && detail.shortage.state === 'decision_required',
                        )}
                  </Text>
                </Hint>
              )}
              {planning || closed ? null : <ReReview detail={detail} timeZone={timeZone} />}
              {planning || closed ? null : (
                <FixBlock
                  detail={detail}
                  worklistUrl={info.data?.mode === 'local' ? worklistOf(info.data.links) : null}
                  timeZone={timeZone}
                  held={!!view?.held}
                  asked={asked}
                  overdueBasis={info.data?.rules.overdueBasis ?? 'past_committed'}
                  decision={
                    // The options and the Decide button come directly under the tiles: the decision is the one thing
                    // the view asks for. First under the tiles, one line that leads to "How many packs are enough?"
                    // with its best fact, where the shipment it shows costs ready orders.
                    <div data-testid="decision-slot">
                      <PacksLink detail={detail} />
                      <DecisionArea
                        detail={detail}
                        timeZone={timeZone}
                        onRefresh={refresh}
                        held={!!view?.held}
                        onRecordShipment={recordShipment}
                      />
                    </div>
                  }
                  inbound={
                    <Inbound detail={detail} onRecord={openReceipt} carrier={!recorded} pointed={pointed} />
                  }
                  figures={<Figures detail={detail} />}
                  shipmentsOpen={shipmentsOpen}
                  onShipmentsOpen={setShipmentsOpen}
                />
              )}
            </Box>
            <ReceiptDialog
              shipmentId={receiptOf?.shipmentId ?? null}
              supplierName={receiptOf?.supplierName ?? ''}
              episodeId={episodeId}
              timeZone={timeZone}
              onClose={closeReceipt}
              onClosed={receiptGone}
            />
            <Box className="sh-foot" data-testid="shortage-foot">
              <Text size="xs" c="dimmed" data-testid="receipts-sentence">
                {W.RECEIPTS_NOT_RECORDED}
              </Text>
            </Box>
          </Stack>
        )}
      </Paper>
      {/* The way back again at the view's end, for a reader who has read it through: none under a view that drew no
          shortage, where the one at its top is close by. */}
      {detail ? (
        <Button
          variant="subtle"
          size="sm"
          className="sh-back-end"
          leftSection={<IconArrowLeft size={15} aria-hidden />}
          onClick={() => {
            backToBoard();
            window.location.hash = `#${homeAddress()}`;
          }}
          data-testid="back-to-board-end"
        >
          {W.BACK_TO_BOARD}
        </Button>
      ) : null}
    </section>
  );
}
