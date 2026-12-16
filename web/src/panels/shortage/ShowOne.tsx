import { Anchor, Box, Button, Group, Loader, Text } from '@mantine/core';
import { useNavigate } from 'react-router';
import { useOrderEvidence } from '@/api/hooks';
import { lostByPartOf, type InboundView, type ShortageDetail } from '@/api/types';
import * as W from '@/api/words';
import { askRowOnBoard, markReturn } from '@/routes';
import { canCompare, usePacks, usePacksAt } from './packs';
import { usePacksShown } from './packsShown';
import { compareLink, controlShipment } from './packsWords';
import * as O from './showOneWords';

/**
 * "Show on the board": opens the order on the board with its "Why not?", the focus on the panel's heading, and the board
 * on the tab that holds the order, with its row in view.
 */
export function useShowOnBoard() {
  const navigate = useNavigate();
  return (order: { orderId: string; dueGroup: string }) => {
    markReturn();
    askRowOnBoard(
      order.orderId,
      order.dueGroup === 'later' ? 'later' : order.dueGroup === 'next_7_days' ? 'next_7_days' : 'due_now',
    );
    void navigate(`/orders/${encodeURIComponent(order.orderId)}`);
  };
}

/** A line that waits for a read: a small spinner and its words while it is read, a way to read again if it fails. */
function Waiting({
  words,
  failed,
  onRetry,
  testId,
}: {
  words: string;
  failed: boolean;
  onRetry: () => void;
  testId: string;
}) {
  if (failed)
    return (
      <Group gap={8} data-testid={`${testId}-not-read`}>
        <Text size="sm">{O.SHOW_ONE_NOT_READ}</Text>
        <Button size="compact-xs" variant="default" onClick={onRetry}>
          {W.TRY_AGAIN}
        </Button>
      </Group>
    );
  return (
    <Group gap={6} role="status" data-testid={`${testId}-wait`}>
      <Loader size={12} aria-hidden />
      <Text size="sm">{words}</Text>
    </Group>
  );
}

/**
 * "Show me one": the first ready order, by its place in the queue, that receiving the whole shipment would make short,
 * as the shortage's own answer lists them. Its store, place and day show at once; what it needs and what is left at its
 * turn now come from its own evidence; what it lacks once the whole shipment is in, and the orders the shipment makes
 * ready that take it first, from the packs answer at the full quantity. Both are read only once it is opened. Why
 * ready orders become short, and over which orders that is counted, stand under them, with the order's "Show on the
 * board" and, where "How many packs are enough?" shows this same shipment and its answer has a first loss, "Compare 119
 * and 120 packs", which brings the control there. No figure of what would be left after the receipt is shown: no
 * answer gives one.
 */
export function ShowOne({
  id,
  detail,
  ship,
  openOrders,
}: {
  id: string;
  detail: ShortageDetail;
  ship: InboundView;
  /** Every open order of the plan, from the board's answer of the same plan; null where the page holds none. */
  openOrders: number | null;
}) {
  const showOnBoard = useShowOnBoard();
  const shown = usePacksShown();
  const mine =
    shown &&
    shown.episodeId === detail.shortage.episodeId &&
    shown.planId === detail.context.planId &&
    shown.shipmentId === ship.shipmentId
      ? shown
      : null;
  // The control's own read, with its own arguments, so the answer is shared and never asked twice.
  const boundary = usePacks(
    mine?.episodeId ?? '',
    mine?.planId ?? '',
    mine?.shipmentId ?? '',
    mine?.orderId ?? null,
    !!mine && mine.asked,
  ).data;
  const e = ship.whatItFrees;
  const order = e.lostOrders?.orders[0] ?? null;
  const part = order?.shortOf[0] ?? lostByPartOf(e)?.[0] ?? null;
  const full = ship.lines
    .filter((l) => l.partId === detail.shortage.partId)
    .reduce((n, l) => n + l.quantity, 0);
  const evidence = useOrderEvidence(order?.orderId ?? null);
  const packs = usePacksAt(
    detail.shortage.episodeId,
    detail.context.planId,
    ship.shipmentId,
    order ? full : null,
  );
  if (!order || !part) return null;
  const needs = evidence.data?.parts.find((p) => p.partId === part.partId) ?? null;
  const lostThere = packs.data?.lost.orders.find((o) => o.orderId === order.orderId);
  const takenBy = lostThere?.shortOf.find((p) => p.partId === part.partId)?.takenBy ?? null;
  const receivedPart = detail.shortage.partName;
  // The ingredient it lacks, by its name, or by its id where the data gives no name.
  const partName = part.partName ?? part.partId;
  // Named for all the ready orders made short only where they all lack that one ingredient.
  const byPart = lostByPartOf(e);
  const allLack = byPart?.length === 1 ? (byPart[0].partName ?? byPart[0].partId) : null;
  return (
    <Box
      id={id}
      className="sh-show-one"
      role="region"
      aria-label={O.showOneName(controlShipment(detail, ship))}
      data-testid="show-one"
    >
      <Text size="sm" fw={600} data-testid="show-one-order">
        {O.showOneOrder(order.customerName, order.position, order.committedShipDate)}
      </Text>
      {evidence.data ? (
        needs ? (
          <Text size="sm" data-testid="show-one-before">
            {O.showOneBefore(needs.needed, needs.partName, needs.availableAtTurn)}
          </Text>
        ) : null
      ) : (
        <Waiting
          words={O.SHOW_ONE_COUNTING}
          failed={evidence.isError}
          onRetry={() => void evidence.refetch()}
          testId="show-one-before"
        />
      )}
      {packs.data ? (
        <Text size="sm" data-testid="show-one-after">
          {O.showOneAfter({ full, receivedPart, partName, takenBy })}
        </Text>
      ) : (
        <Waiting
          words={O.SHOW_ONE_CHECKING}
          failed={packs.isError}
          onRetry={() => void packs.refetch()}
          testId="show-one-after"
        />
      )}
      <Text size="sm" c="dimmed" data-testid="show-one-why">
        {O.showOneWhy({ lost: e.ordersLost ?? 0, receivedPart, partName: allLack, openOrders })}
      </Text>
      <Group gap={8} wrap="wrap" align="baseline">
        <Text size="sm" data-testid="show-one-queue">
          {O.showOneQueue(allLack)}
        </Text>
        <Anchor
          component="button"
          type="button"
          size="sm"
          className="sh-inline-button"
          aria-label={W.showOnBoardName(order.customerName, order.position)}
          onClick={() => showOnBoard(order)}
          data-testid="show-one-board"
        >
          {W.SHOW_ON_BOARD}
        </Anchor>
        {mine && boundary && canCompare(boundary) ? (
          <Anchor
            component="button"
            type="button"
            size="sm"
            className="sh-inline-button"
            onClick={() => mine.compare()}
            data-testid="show-one-compare"
          >
            {compareLink(boundary.packs.firstLoss!, receivedPart)}
          </Anchor>
        ) : null}
      </Group>
    </Box>
  );
}
