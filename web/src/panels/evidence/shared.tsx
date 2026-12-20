import { Badge, Group, Stack, Text, Title } from '@mantine/core';
import { IconAlertTriangle, IconCircleCheck, IconHourglassLow, IconPackage } from '@tabler/icons-react';
import type { ReactNode } from 'react';
import { cellDate } from '@/api/format';
import type { EvidencePart, OrderEvidence, OrderState, RunOut } from '@/api/types';
import { QueueBreakMark, namedBreakpoint } from '@/panels/board/QueueBreakMark';
import * as E from './words';

// The pieces both views of the panel show: the heading's choice, the store's title row and the first lines.

/** The board's figures the panel's sentences read: the open orders of the summary and the stored run-out. */
export interface BoardFigures {
  openOrders: number;
  runOut: RunOut[] | null | undefined;
}

const STATE_LOOK: Record<OrderState, { color: string; icon: ReactNode }> = {
  ready: { color: 'green', icon: <IconCircleCheck size={14} aria-hidden /> },
  short: { color: 'red', icon: <IconAlertTriangle size={14} aria-hidden /> },
  no_lasting_stock: { color: 'yellow', icon: <IconHourglassLow size={14} aria-hidden /> },
  released: { color: 'gray', icon: <IconPackage size={14} aria-hidden /> },
};

/** "Why not?" for an order that is not ready, the plain evidence heading for one that is ready or released. */
export const headingOf = (state: OrderState) =>
  state === 'short' || state === 'no_lasting_stock' ? E.WHY_NOT : E.EVIDENCE_SELECTED;

/** The part a lots view shows: the one named, else the order's primary blocker, else its first part. */
export function lotsPartOf(evidence: OrderEvidence, partId: string | null): EvidencePart | null {
  const named = partId ? evidence.parts.find((p) => p.partId === partId) : undefined;
  if (named) return named;
  const primary = evidence.blockers[0]?.partId;
  return evidence.parts.find((p) => p.partId === primary) ?? evidence.parts[0] ?? null;
}

/** The figures of the first line for one blocker, read from GET /orders/{orderId}/evidence and the board. */
export function figuresFor(evidence: OrderEvidence, partId: string, board: BoardFigures): E.FirstLineFigures {
  const part = evidence.parts.find((p) => p.partId === partId);
  const run = board.runOut?.find((r) => r.partId === partId);
  return {
    position: evidence.order.position,
    openOrders: board.openOrders,
    runOutAt: run?.position ?? null,
    usable: part ? E.usableAtStart(part) : null,
    taken: part ? E.takenAtStart(part) : null,
    reserved: part ? E.reservedUsable(part) : null,
  };
}

/**
 * The first line's words, with the queue's breakpoint marked where the line names it ("... by position 89."): the same
 * mark the board's run-out line carries, drawn inline before the place, so the line keeps its height.
 */
function FirstLineWords({ words, runOutAt }: { words: string; runOutAt: number | null }) {
  const named = namedBreakpoint(words, runOutAt);
  if (!named) return <>{words}</>;
  return (
    <>
      {named.before}
      <span className="ev-break-place">
        <QueueBreakMark />
        {named.place}
      </span>
    </>
  );
}

/** The panel's first lines: item one for the primary blocker, then the ingredients too little of which lasts. */
export function FirstLines({ evidence, board }: { evidence: OrderEvidence; board: BoardFigures }) {
  const primary = evidence.blockers[0];
  if (!primary) return null;
  const boundary = cellDate(evidence.order.expiryBoundary);
  const lastDay = evidence.rulesInForce.shelfLifeLastDay;
  const factOf = (partId: string) =>
    evidence.parts.find((p) => p.partId === partId)?.factId ?? `part:${partId}`;
  const lasting = evidence.blockers.filter((b) => b.cause === 'shelf_life' && b !== primary);
  const figures = figuresFor(evidence, primary.partId, board);
  return (
    <Stack gap={4} className="ev-first" data-state={evidence.order.state}>
      <Group gap={6} wrap="nowrap" align="flex-start">
        <IconAlertTriangle size={16} aria-hidden className="ev-first-icon" />
        <Text
          fw={600}
          data-testid="evidence-first-line"
          data-fact-id={factOf(primary.partId)}
          className="ev-first-text"
        >
          <FirstLineWords
            words={E.firstLine(primary, figures, boundary, lastDay)}
            runOutAt={figures.runOutAt}
          />
        </Text>
      </Group>
      {lasting.length ? (
        <Group gap={6} wrap="nowrap" align="flex-start">
          <IconHourglassLow size={16} aria-hidden className="ev-first-icon" />
          <Text data-testid="evidence-not-lasting" className="ev-first-text">
            {E.notLastingLead(boundary, lasting.length, lastDay)}
            {lasting.map((b, i) => (
              <span key={b.partId} data-fact-id={factOf(b.partId)}>
                {i ? ', ' : ''}
                {b.partName}
              </span>
            ))}
            .
          </Text>
        </Group>
      ) : null}
    </Stack>
  );
}

/** The store, its short order id and its state, at the top of both views. */
/** The order's state as the pill the board draws, naming the first blocking ingredient. */
export function OrderState({ evidence }: { evidence: OrderEvidence }) {
  const o = evidence.order;
  const look = STATE_LOOK[o.state];
  return (
    <Badge
      color={look.color}
      variant="light"
      radius="xl"
      tt="none"
      leftSection={look.icon}
      className="state-badge"
      data-state={o.state}
      data-fact-id={o.factId}
      data-testid="evidence-state"
    >
      {E.stateBadge(o.state, evidence.blockers[0] ?? null)}
    </Badge>
  );
}

/**
 * The order's title. With an answer it is the answer itself, "Lakeview Supermarket: short by 4 packs of candy canes",
 * set larger, and the state's pill stands with the answer's chips under it; without one it is the store's name with
 * the order's short id and the pill beside it.
 */
export function OrderTitle({ evidence, answer }: { evidence: OrderEvidence; answer?: string }) {
  const o = evidence.order;
  if (answer)
    return (
      <Title
        order={3}
        className="ev-title ev-title-answer"
        data-fact-id={o.factId}
        data-testid="evidence-answer"
      >
        {o.customerName}: {answer}
      </Title>
    );
  return (
    <Group justify="space-between" align="center" wrap="wrap" gap={8} className="ev-title-row">
      <Group gap={8} align="baseline" wrap="wrap">
        <Title order={3} className="ev-title" data-fact-id={o.factId}>
          {o.customerName}
        </Title>
        <Text span className="ev-id" data-fact-id={o.factId}>
          {o.orderId.slice(0, 8)}
        </Text>
      </Group>
      <OrderState evidence={evidence} />
    </Group>
  );
}
