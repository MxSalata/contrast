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
import { IconAlertTriangle, IconBolt, IconChevronRight, IconTruckDelivery } from '@tabler/icons-react';
import { useQueryClient, type InfiniteData } from '@tanstack/react-query';
import { useEffect, useId, useState, type ReactNode } from 'react';
import { ApiError } from '@/api/client';
import { count, percent, quantityWithUnit, sentenceDate, shortDate } from '@/api/format';
import { keys, useOrderEvidence, usePlanError, useShortageInBackground } from '@/api/hooks';
import { useHeldLine } from '@/api/ownChange';
import { ReadAgain } from '@/panels/ReadAgain';
import { StillWaiting, stillWaiting } from '@/panels/StillWaiting';
import {
  lostByPartOf,
  type BoardResponse,
  type BoardRow,
  type EvidencePart,
  type InboundView,
  type OrderEvidence,
  type RunOut,
  type ShortageDetail,
} from '@/api/types';
import * as W from '@/api/words';
import { effectNotCalculated, effectsLimitNote, inboundStatus } from '@/panels/shortage';
import { gainedDueNowOf, inboundStatusInSentence } from '@/panels/shortage/inbound';
import { actionSentence } from '@/panels/shortage/proposal';
import { ScrollTable } from '@/ScrollTable';
import { LotsPassedOver } from './LotsPassedOver';
import { FirstLines, headingOf, OrderTitle, type BoardFigures } from './shared';
import * as E from './words';
import { LostParts } from './LostParts';
import { OrderFirst } from './OrderFirst';
import './evidence.css';

export interface EvidencePanelProps {
  /** The selected order (the hash's id). */
  orderId: string;
  /** The board's view: which plan it shows and the figures the panel's sentences need. */
  board: {
    /** The first page of GET /board: its `context.planId`. */
    planId: string;
    /** `summary.openOrders`: "position <n> of <openOrders>". */
    openOrders: number;
    /** The `runOut` of GET /board: "they run out at position <n>". */
    runOut: RunOut[] | null | undefined;
  } | null;
  /** The view inside the panel: the evidence, or "Why not? · Lots passed over" for one part. */
  view: { kind: 'evidence' } | { kind: 'lots'; partId: string | null };
  /** Sets the hash for a view; the panel never writes the hash itself. */
  onView(view: EvidencePanelProps['view']): void;
  /** The evidence's plan differs from the board's: the board reads GET /board again. */
  onPlanMismatch(planId: string): void;
  /** How many times "Why not?" was pressed on this order while the panel already showed it (0: not since it opened). */
  answered?: number;
}

/**
 * For a screen reader, once "Why not?" is pressed on the order the panel already shows: the words that say this is the
 * answer, never drawn on the page. The live region is drawn, empty, with the order's answer (never while a wait is shown, which has its own), before
 * the first press, and emptied for a moment at each press, so a screen reader announces the same words again.
 */
function AnswerNote({ presses }: { presses: number }) {
  // The press the words were last put up for: until the moment after a new press, they are empty.
  const [putUpFor, setPutUpFor] = useState(0);
  useEffect(() => {
    if (presses === 0) return;
    const t = setTimeout(() => setPutUpFor(presses), 100);
    return () => clearTimeout(t);
  }, [presses]);
  const text = presses > 0 && putUpFor === presses ? E.ANSWER_SHOWN : '';
  // Heard, not shown: the window already says its reason once, under the title.
  return (
    <VisuallyHidden
      component="span"
      role="status"
      className="ev-answer-note"
      data-testid="evidence-answer-note"
    >
      {text}
    </VisuallyHidden>
  );
}

const dayMonth = (value: string) => shortDate(value).replace(/^\w+ /, '');

function OrderFacts({ evidence, openOrders }: { evidence: OrderEvidence; openOrders: number }) {
  const o = evidence.order;
  const facts: [string, string, string][] = [
    ['queue', E.FACT_LABELS.queue, E.queueFact(o.position, openOrders)],
    [
      'committed',
      E.FACT_LABELS.committed,
      sentenceDate(o.committedShipDate, evidence.rulesInForce.planningDate),
    ],
    ['baskets', E.FACT_LABELS.baskets, count(o.remainingBaskets)],
    ['placed', E.FACT_LABELS.placed, sentenceDate(o.placedDate, evidence.rulesInForce.planningDate)],
    [
      'requested',
      E.FACT_LABELS.requested,
      sentenceDate(o.requestedShipDate, evidence.rulesInForce.planningDate),
    ],
    [
      'boundary',
      E.boundaryLabel(evidence.rulesInForce.shelfLifeLastDay),
      sentenceDate(o.expiryBoundary, evidence.rulesInForce.planningDate),
    ],
  ];
  facts.push(['id', E.ORDER_ID, o.orderId.slice(0, 8)]);
  return (
    <dl className="ev-facts">
      {facts.map(([key, label, value]) => (
        <div key={key} className="ev-fact">
          <dt>{label}</dt>
          <dd data-fact-id={o.factId} data-testid={`order-fact-${key}`}>
            {value}
          </dd>
        </div>
      ))}
    </dl>
  );
}

/**
 * The window's head: the answer as the title and one line of the order's place in the queue. The reason follows once,
 * in the first line under it, with every figure the answer's own.
 */
function AnswerHead({ evidence, board }: { evidence: OrderEvidence; board: BoardFigures }) {
  const o = evidence.order;
  const primary = evidence.blockers[0] ?? null;
  const part = primary ? evidence.parts.find((p) => p.partId === primary.partId) : undefined;
  const shortBy =
    primary && part && primary.cause !== 'shelf_life'
      ? quantityWithUnit(primary.shortfall, part.partName)
      : null;
  return (
    <>
      <OrderTitle evidence={evidence} answer={E.answerTitle(o.state, shortBy, evidence.blockers.length)} />
      <Text className="ev-scope" data-testid="evidence-scope">
        {E.scopeLine(
          o.position,
          board.openOrders,
          o.remainingBaskets,
          sentenceDate(o.committedShipDate, evidence.rulesInForce.planningDate),
        )}
      </Text>
    </>
  );
}

/** The order's row as the board's answers already hold it, on any tab; null where none does. */
function useBoardRow(orderId: string): BoardRow | null {
  const client = useQueryClient();
  return (
    client
      .getQueriesData<InfiniteData<BoardResponse>>({ queryKey: ['board'] })
      .flatMap(([, data]) => data?.pages ?? [])
      .flatMap((page) => page?.items ?? [])
      .find((r) => r.orderId === orderId) ?? null
  );
}

/**
 * While the order's answer is read: its title at once from the board's row (the store and what it is short by), so
 * the window never opens on an empty head. Nothing where the board's answer does not hold the row.
 */
function RowTitle({ row }: { row: BoardRow | null }) {
  if (!row) return null;
  return (
    <Title order={3} className="ev-title ev-title-answer" data-testid="evidence-row-title">
      {E.rowTitle(row)}
    </Title>
  );
}

/**
 * What to do first about the ingredient that stops the order, at the top of the window under the reason: the same
 * sentence the shortage view opens with, read from the shortage's own answer (the board has usually read it already).
 * For an order due now that this ingredient alone stops, the orders due now the action would free are said to hold this
 * one. Nothing while that answer is read, or once the shortage is decided.
 */
function Action({ evidence }: { evidence: OrderEvidence }) {
  const primary = evidence.blockers[0] ?? null;
  const shortage = primary ? evidence.shortages.find((s) => s.partId === primary.partId) : undefined;
  const { data } = useShortageInBackground(shortage?.episodeId ?? '', !!shortage);
  if (!primary || !shortage || !data || data.shortage.episodeId !== shortage.episodeId) return null;
  if (data.context.planId !== evidence.context.planId) return null;
  const group = evidence.order.dueGroup;
  const thisOrder =
    (group === 'overdue' || group === 'today') &&
    evidence.blockers.length === 1 &&
    primary.cause !== 'shelf_life';
  const sentence = actionSentence(data, thisOrder);
  if (!sentence) return null;
  const ask = askDock(data, thisOrder);
  return (
    <Stack gap={2} className="ev-action" data-testid="evidence-action">
      <Group gap={8} wrap="nowrap" align="flex-start">
        <IconBolt size={16} aria-hidden className="ev-first-icon ev-action-icon" />
        <Text fw={600} className="ev-first-text" data-testid="evidence-action-question">
          {ask?.question ?? sentence}
        </Text>
      </Group>
      {ask?.frees ? (
        <Text className="ev-first-text ev-action-frees" data-testid="evidence-action-frees">
          {ask.frees}
        </Text>
      ) : null}
    </Stack>
  );
}

/**
 * Where the rules lead with asking the dock about a shipment, what to do first as their question and one sentence of
 * what the shipment frees, from the shortage's own answer: the option the rules put first, its shipment, its quantity
 * of the ingredient, its status today and its effect. Null for any other option, which keeps its one sentence.
 */
function askDock(
  detail: ShortageDetail,
  thisOrder: boolean,
): { question: string; frees: string | null } | null {
  const options = detail.shortage.decisionIssue?.options ?? [];
  const option = options.find((o) => o.optionId === detail.evidence.rulesPick);
  if (!option || option.optionId !== 'ask_dock' || !option.shipmentId) return null;
  const ship = detail.evidence.inbound.find((s) => s.shipmentId === option.shipmentId);
  if (!ship) return null;
  const qty = ship.lines
    .filter((l) => l.partId === detail.shortage.partId)
    .reduce((n, l) => n + l.quantity, 0);
  const question = E.askDockQuestion({
    supplierName: ship.supplierName,
    what: quantityWithUnit(qty, detail.shortage.partName),
    status: inboundStatusInSentence(ship, detail.context.planningDate),
    single: qty === 1,
  });
  const e = ship.whatItFrees;
  const due = gainedDueNowOf(ship);
  const b = detail.shortage.figures.blockedOrders;
  const frees =
    e.computed && e.ordersGained !== null && e.ordersLost !== null && due !== null
      ? E.askDockFrees({
          ordersGained: e.ordersGained,
          gainedDueNow: due,
          ordersLost: e.ordersLost,
          dueNow: b.overdue + b.today,
          single: qty === 1,
          thisOrder,
        })
      : null;
  return { question, frees };
}

function Lines({ evidence }: { evidence: OrderEvidence }) {
  if (evidence.lines.length === 0)
    return (
      <Text size="sm" c="dimmed" className="ev-lines">
        {E.NOT_IN_THIS_ANSWER}
      </Text>
    );
  return (
    <ul className="ev-lines" aria-label="Basket lines">
      {evidence.lines.map((l) => (
        <li key={l.lineId} data-fact-id={l.factId}>
          {E.lineWords(l)}
        </li>
      ))}
    </ul>
  );
}

/** The lot a part takes next, or took first: a picked or candidate lot, earliest to expire. */
function nextLot(part: EvidencePart) {
  return part.lots.find((l) => l.status === 'picked' || l.status === 'candidate') ?? null;
}

function ResultCell({ part, evidence }: { part: EvidencePart; evidence: OrderEvidence }) {
  if (part.blocker)
    return (
      <Group gap={6} wrap="wrap">
        <Badge
          color={part.blocker.cause === 'shelf_life' ? 'yellow' : 'red'}
          variant="light"
          radius="xl"
          tt="none"
          leftSection={<IconAlertTriangle size={12} aria-hidden />}
          className="state-badge"
          data-state={part.blocker.cause === 'shelf_life' ? 'no_lasting_stock' : 'short'}
        >
          {`Short ${count(part.blocker.shortfall)}`}
        </Badge>
        <Text span size="xs" c="dimmed">
          {W.CAUSE_WORDS[part.blocker.cause]}
        </Text>
      </Group>
    );
  const picks = evidence.picks.filter((k) => k.partId === part.partId);
  if (picks.length) {
    const first = [...picks].sort((a, b) => a.expiry.localeCompare(b.expiry))[0];
    return (
      <Text span size="sm" data-fact-id={`lot:${first.lotId}`}>
        {`${E.PICKED} · ${E.dayMonthYear(first.expiry)}`}
      </Text>
    );
  }
  const lot = nextLot(part);
  if (lot?.expiry)
    return (
      <Text span size="sm" data-fact-id={`lot:${lot.lotId}`}>
        {`${E.ENOUGH} · ${E.dayMonthYear(lot.expiry)}`}
      </Text>
    );
  return (
    <Text span size="sm">
      {part.result === 'picked' ? E.PICKED : E.ENOUGH}
    </Text>
  );
}

/** The ingredients with the blocking ones first, each group in the answer's own order. */
function blockingFirst(parts: EvidencePart[]) {
  return [...parts.filter((p) => p.blocker), ...parts.filter((p) => !p.blocker)];
}

function Parts({ evidence, onLots }: { evidence: OrderEvidence; onLots: (partId: string | null) => void }) {
  const headingId = useId();
  const blocked = evidence.blockers.length > 0;
  return (
    <Box className="ev-block">
      <Group justify="space-between" align="baseline" wrap="wrap" gap={6}>
        <Group gap={8} align="baseline">
          <Title order={3} className="ev-h3" id={headingId}>
            {blocked ? E.AT_ITS_TURN : E.PICKED_AT_ITS_TURN}
          </Title>
          {evidence.allOrNothing ? (
            <Text span size="sm" c="dimmed">
              {E.ALL_OR_NOTHING}
            </Text>
          ) : null}
        </Group>
        {blocked ? (
          <Anchor
            component="button"
            type="button"
            size="sm"
            onClick={() => onLots(null)}
            data-testid="open-lots"
          >
            {E.LOTS_PASSED_OVER}
          </Anchor>
        ) : null}
      </Group>
      {/* One line for each ingredient, across the window: its name, what the order needs, what is usable when its
          turn comes with a bar of that against the need, and the result. The blocking ingredients come first, tinted. */}
      <Table aria-labelledby={headingId} verticalSpacing={4} className="ev-table ev-parts">
        <Table.Thead>
          <Table.Tr>
            {E.PART_COLUMNS.map((c, i) => (
              <Table.Th
                key={c}
                scope="col"
                ta={i === 1 || i === 2 ? 'right' : undefined}
                data-kit-tour={i === 1 ? 'why-not-needs' : i === 2 ? 'why-not-left' : undefined}
              >
                {c}
              </Table.Th>
            ))}
          </Table.Tr>
        </Table.Thead>
        {blockingFirst(evidence.parts).map((p) => (
          <Table.Tbody
            key={p.partId}
            data-fact-id={p.factId}
            data-testid={`part-${p.partId}`}
            className={p.blocker ? 'ev-part ev-part-blocking' : 'ev-part'}
          >
            <Table.Tr className="ev-part-figures">
              <Table.Th scope="row" className="ev-part-name">
                {p.partName}
              </Table.Th>
              {/* Each figure carries its column's name, which the narrow window's card shows beside it. */}
              <Table.Td ta="right" className="ev-num" data-label={E.PART_COLUMNS[1]}>
                {count(p.needed)}
              </Table.Td>
              <Table.Td ta="right" className="ev-num ev-part-usable" data-label={E.PART_COLUMNS[2]}>
                <span className="ev-bar" aria-hidden="true">
                  <span
                    style={{
                      width: `${p.needed > 0 ? (Math.min(p.availableAtTurn, p.needed) / p.needed) * 100 : 100}%`,
                    }}
                  />
                </span>
                <span className="ev-usable-figure">{count(p.availableAtTurn)}</span>
              </Table.Td>
              <Table.Td className="ev-part-result">
                <ResultCell part={p} evidence={evidence} />
              </Table.Td>
            </Table.Tr>
          </Table.Tbody>
        ))}
      </Table>
    </Box>
  );
}

/** One undelivered shipment: what it carries, its status, the label, and its effect with the gain and the cost together. */
function Shipment({
  s,
  evidence,
  names,
  more = false,
}: {
  s: InboundView;
  evidence: OrderEvidence;
  names: Map<string, string>;
  /** Not past its promised date: folded away while the list is folded. */
  more?: boolean;
}) {
  const blockerParts = new Set(evidence.blockers.map((b) => b.partId));
  const what = E.carries(
    s.lines
      .filter((l) => blockerParts.has(l.partId))
      .map((l) => ({ quantity: l.quantity, partName: names.get(l.partId) ?? l.partId })),
  );
  const promised = sentenceDate(s.committed, evidence.rulesInForce.planningDate);
  const status = inboundStatus(s, evidence.rulesInForce.planningDate);
  const e = s.whatItFrees;
  const computed =
    e.computed &&
    e.ordersGained !== null &&
    e.ordersLost !== null &&
    e.netOrders !== null &&
    e.netBaskets !== null;
  return (
    <li
      className={more ? 'ev-ship ev-ship-more' : 'ev-ship'}
      tabIndex={more ? -1 : undefined}
      data-fact-id={s.factId}
      data-testid={`shipment-${s.shipmentId}`}
    >
      <Group gap={6} wrap="wrap" mb={2}>
        <Badge
          variant="outline"
          color="gray"
          radius="xl"
          tt="none"
          className="ev-chip-dashed"
          data-fact-id={s.factId}
        >
          {W.EXPECTED_NOT_STOCK}
        </Badge>
        <Badge
          color={status.color}
          variant="light"
          radius="xl"
          tt="none"
          data-fact-id={s.factId}
          data-testid={`shipment-status-${s.shipmentId}`}
        >
          {status.text}
        </Badge>
      </Group>
      {computed ? (
        <>
          <Text size="sm" data-fact-id={`effect:${s.shipmentId}`} data-testid={`effect-${s.shipmentId}`}>
            <span className="ev-gain">
              {E.effectGain({ ordersGained: e.ordersGained!, supplierName: s.supplierName, what, promised })}
            </span>
            {'; '}
            <span className="ev-cost">
              {E.effectCost({
                ordersLost: e.ordersLost!,
                netOrders: e.netOrders!,
                netBaskets: e.netBaskets!,
                lostByPart: lostByPartOf(e),
              })}
            </span>
          </Text>
          <LostParts lostByPart={lostByPartOf(e)} />
        </>
      ) : (
        <Text size="sm" data-fact-id={`effect:${s.shipmentId}`} data-testid={`effect-${s.shipmentId}`}>
          {effectNotCalculated({ supplierName: s.supplierName, what, promised })}
        </Text>
      )}
    </li>
  );
}

function Inbound({ evidence }: { evidence: OrderEvidence }) {
  const headingId = useId();
  const listId = useId();
  const [allShown, setAllShown] = useState(false);
  if (evidence.blockers.length === 0) return null;
  const names = new Map(evidence.parts.map((p) => [p.partId, p.partName]));
  for (const b of evidence.blockers) names.set(b.partId, b.partName);
  const partNames = evidence.blockers.map((b) => b.partName);
  // Shipments past their promised date are listed in full; the others wait under one row until asked for.
  const others = evidence.inbound.filter((s) => !s.pastCommitted).length;
  const folded = !allShown && others > 0;
  // Effects past the limit say "not calculated" each; the reason is said once, under the list.
  const left = evidence.inbound.filter((s) => !s.whatItFrees.computed).length;
  return (
    <Box className="ev-block" data-testid="evidence-inbound" data-kit-tour="why-not-shipments">
      <Group gap="xs" align="center" wrap="wrap">
        <IconTruckDelivery size={18} aria-hidden />
        <Title order={3} className="ev-h3" id={headingId}>
          {E.inboundHeading(partNames)}
        </Title>
      </Group>
      {evidence.inbound.length === 0 ? (
        <Text size="sm" mt={6}>
          {partNames.length === 1 ? W.NO_INBOUND : E.NO_INBOUND_SEVERAL}
        </Text>
      ) : (
        <>
          {/* The folded shipments stay in the list, hidden until "Show them" is pressed, so every fact the answer
              gives is still on the page, in the same words. */}
          <ul
            className={`ev-ships${folded ? ' ev-ships-folded' : ''}`}
            aria-labelledby={headingId}
            id={listId}
          >
            {evidence.inbound.map((s) => (
              <Shipment key={s.shipmentId} s={s} evidence={evidence} names={names} more={!s.pastCommitted} />
            ))}
          </ul>
          {folded ? (
            <Group gap="sm" className="ev-ships-fold" data-testid="ships-more">
              <Text size="sm" fw={600}>
                {E.moreShipments(others, others < evidence.inbound.length)}
              </Text>
              <Button
                variant="default"
                size="compact-xs"
                aria-controls={listId}
                aria-expanded={false}
                onClick={() => {
                  setAllShown(true);
                  // The row goes once pressed: focus moves to the first shipment it showed.
                  requestAnimationFrame(() =>
                    document.getElementById(listId)?.querySelector<HTMLElement>('.ev-ship-more')?.focus(),
                  );
                }}
              >
                {W.SHOW_THEM}
              </Button>
            </Group>
          ) : null}
          {left > 0 ? (
            <Text size="sm" mt={6} data-testid="effects-limit-note">
              {effectsLimitNote({
                notCalculated: left,
                shipments: evidence.inbound.length,
                calculated: evidence.inbound.length - left,
                overdueBasis: evidence.rulesInForce.overdueBasis,
              })}
            </Text>
          ) : null}
        </>
      )}
    </Box>
  );
}

/** The least width the suppliers' table keeps before it scrolls sideways: under the sheet's width on a 320 px phone. */
const SUPPLIERS_MIN_WIDTH = 220;

function Suppliers({ evidence }: { evidence: OrderEvidence }) {
  const headingId = useId();
  const seen = new Map<string, InboundView['supplierRecord']>();
  for (const s of evidence.inbound) if (!seen.has(s.supplierId)) seen.set(s.supplierId, s.supplierRecord);
  const records = [...seen.values()];
  if (records.length === 0) return null;
  const [from, to] = records[0].dateRange;
  return (
    <Box className="ev-block">
      <Title order={3} className="ev-h3" id={headingId}>
        {E.supplierHeading(records.length > 1, dayMonth(from), dayMonth(to))}
      </Title>
      {/* Three short columns: they fit a phone's sheet, so the table scrolls sideways only on a screen narrower still. */}
      <ScrollTable minWidth={SUPPLIERS_MIN_WIDTH}>
        <Table aria-labelledby={headingId} verticalSpacing={5} className="ev-table">
          <Table.Thead>
            <Table.Tr>
              {E.SUPPLIER_COLUMNS.map((c, i) => (
                <Table.Th key={c} scope="col" ta={i ? 'right' : undefined}>
                  {c}
                </Table.Th>
              ))}
            </Table.Tr>
          </Table.Thead>
          <Table.Tbody>
            {records.map((r) => (
              <Table.Tr key={r.supplierId} data-testid={`supplier-${r.supplierId}`}>
                <Table.Th scope="row" fw={400}>
                  {r.supplierName}
                </Table.Th>
                <Table.Td ta="right" className="ev-num" data-fact-id={`supplier:${r.supplierId}/committed`}>
                  {E.ofPercent(
                    r.onTimeCommitted.numerator,
                    r.onTimeCommitted.denominator,
                    percent(r.onTimeCommitted),
                  )}
                </Table.Td>
                <Table.Td ta="right" className="ev-num" data-fact-id={`supplier:${r.supplierId}/requested`}>
                  {E.ofPercent(
                    r.onTimeRequested.numerator,
                    r.onTimeRequested.denominator,
                    percent(r.onTimeRequested),
                  )}
                </Table.Td>
              </Table.Tr>
            ))}
          </Table.Tbody>
        </Table>
      </ScrollTable>
    </Box>
  );
}

/** The order's shortages, each with its way to the shortage view: drawn directly under the reason they explain. */
function Shortages({ evidence }: { evidence: OrderEvidence }) {
  if (evidence.shortages.length === 0) return null;
  const names = new Map(evidence.blockers.map((b) => [b.partId, b.partName]));
  return (
    <Stack gap={8} className="ev-shortages" data-testid="evidence-shortages">
      {evidence.shortages.map((s) => (
        <Paper
          key={s.episodeId}
          withBorder
          radius="md"
          className="ev-shortage"
          data-fact-id={`part:${s.partId}`}
        >
          <Group justify="space-between" wrap="wrap" gap={8}>
            <Group gap={8} wrap="nowrap" align="flex-start">
              <IconAlertTriangle size={18} aria-hidden className="ev-first-icon" />
              <div>
                <Text fw={600}>{E.shortageTitle(names.get(s.partId) ?? s.partId)}</Text>
                <Text size="sm" c="dimmed">
                  {E.SHORTAGE_STATE[s.state]}
                </Text>
              </div>
            </Group>
            <Button
              component="a"
              href={`#/shortages/${encodeURIComponent(s.episodeId)}`}
              variant="default"
              size="xs"
              rightSection={<IconChevronRight size={14} aria-hidden />}
              data-testid={`see-shortage-${s.episodeId}`}
            >
              {W.SEE_THE_SHORTAGE}
            </Button>
          </Group>
        </Paper>
      ))}
    </Stack>
  );
}

/** The panel's foot, in the small muted style: that an expected shipment is not stock, under a list of shipments. */
function Foot({ evidence }: { evidence: OrderEvidence }) {
  if (evidence.blockers.length === 0) return null;
  return (
    <Box className="ev-foot" data-testid="evidence-foot">
      <Text size="xs" c="dimmed" data-testid="receipts-sentence">
        {W.RECEIPTS_NOT_RECORDED}
      </Text>
    </Box>
  );
}

function Waiting({ text }: { text: string }) {
  return (
    <Group gap="xs" role="status" py="md" data-testid="evidence-loading">
      <Loader size="sm" aria-hidden />
      <Text>{text}</Text>
    </Group>
  );
}

function PanelError({ error, onRetry }: { error: unknown; onRetry: () => void }) {
  const api = error instanceof ApiError ? error : null;
  const message = api ? api.message : W.NO_ANSWER;
  return (
    <Alert role="alert" color="red" icon={<IconAlertTriangle size={18} aria-hidden />} title={message}>
      {api?.status === 404 ? (
        <Anchor href="#/" size="sm">
          {W.BACK_TO_BOARD}
        </Anchor>
      ) : (
        <Button size="xs" variant="light" color="red" onClick={onRetry}>
          {W.TRY_AGAIN}
        </Button>
      )}
    </Alert>
  );
}

/**
 * The evidence panel: the selected order's evidence from GET /orders/{orderId}/evidence, its first line first, or the
 * lots it passed over.
 */
export function EvidencePanel({
  orderId,
  board,
  view,
  onView,
  onPlanMismatch,
  answered = 0,
}: EvidencePanelProps) {
  const headingId = useId();
  const query = useOrderEvidence(orderId);
  // While the board's newest read could not give a plan, the panel shows none either and does not look as if loading.
  const planError = usePlanError();
  // From the reader's own receipt, release, cancel or reset until the order is read again, its answer is the state
  // before: the panel says the plan is made again instead.
  const held = useHeldLine(keys.orderEvidence(orderId));
  const data = query.data;
  // An answer for an order selected earlier is never shown for this one.
  const evidence = data && data.order.orderId === orderId ? data : undefined;
  const planId = evidence?.context.planId ?? null;
  const mismatch = !!evidence && !!board && planId !== board.planId;
  const { refetch } = query;

  useEffect(() => {
    // Board and panel show one plan: on a difference both are read again, and nothing is shown until they agree.
    if (mismatch && planId) {
      onPlanMismatch(planId);
      void refetch();
    }
    // Only a new pair of plans asks again; the callbacks' identities do not.
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [mismatch, planId, board?.planId]);

  const lots = view.kind === 'lots';
  // Before the answer, the board's row names the order at once: "Why not?" for one that is not ready.
  const row = useBoardRow(orderId);
  const heading =
    lots && !held
      ? E.LOTS_HEADING
      : evidence && !held
        ? headingOf(evidence.order.state)
        : !evidence && !held && row
          ? headingOf(row.state)
          : E.EVIDENCE_SELECTED;

  let body: ReactNode;
  if (held && evidence)
    body = (
      <>
        <Text role="status" py="md" data-testid="evidence-planning">
          {held}
        </Text>
        <ReadAgain readKey={keys.orderEvidence(orderId)} />
      </>
    );
  else if (planError && !board)
    body = (
      <Text size="sm" data-testid="evidence-no-plan">
        {W.NO_PLAN_SEE_BOARD}
      </Text>
    );
  else if (query.isError && !evidence)
    body = <PanelError error={query.error} onRetry={() => void refetch()} />;
  else if (!evidence && stillWaiting(query))
    body = <StillWaiting readKeys={[keys.orderEvidence(orderId)]} testId="evidence-still-waiting" />;
  else if (!evidence || !board)
    body = (
      <>
        <RowTitle row={held ? null : row} />
        <Waiting text={E.LOADING_EVIDENCE} />
      </>
    );
  else if (mismatch) body = <Waiting text={E.PLAN_CHANGED} />;
  else if (lots)
    body = (
      <LotsPassedOver
        evidence={evidence}
        partId={view.partId}
        board={board}
        onBack={() => onView({ kind: 'evidence' })}
        onPart={(partId) => onView({ kind: 'lots', partId })}
      />
    );
  else
    body = (
      <Stack gap={0}>
        {/* Two columns where the window is wide enough (evidence.css): the order and its ingredients on the left, the
            shipments on the way and their suppliers on the right. Narrower, one column in the same order. */}
        <div className="ev-columns">
          <div className="ev-column" data-testid="evidence-column-order">
            <Box className="ev-head">
              <AnswerHead evidence={evidence} board={board} />
              <FirstLines evidence={evidence} board={board} />
              <Action evidence={evidence} />
              <OrderFirst evidence={evidence} planId={board.planId} />
              <Shortages evidence={evidence} />
              <details className="ev-details" data-testid="evidence-details">
                <summary>{E.DETAILS}</summary>
                <OrderFacts evidence={evidence} openOrders={board.openOrders} />
              </details>
            </Box>
            <Box className="ev-block">
              <Lines evidence={evidence} />
            </Box>
            <Parts evidence={evidence} onLots={(partId) => onView({ kind: 'lots', partId })} />
          </div>
          <div className="ev-column" data-testid="evidence-column-inbound">
            <Inbound evidence={evidence} />
            <Suppliers evidence={evidence} />
          </div>
        </div>
        <Foot evidence={evidence} />
      </Stack>
    );

  return (
    <section
      aria-labelledby={headingId}
      className="ev-panel"
      data-testid="evidence-panel"
      data-kit-tour="evidence"
    >
      <Paper withBorder radius="md" className="ev-paper">
        <div className="ev-heading-row">
          <Title order={2} id={headingId} className="ev-heading" data-testid="evidence-heading" tabIndex={-1}>
            {heading}
          </Title>
          {!lots && evidence && board && !mismatch && !held ? <AnswerNote presses={answered} /> : null}
        </div>
        {body}
      </Paper>
    </section>
  );
}
