import { Anchor, Box, Button, Group, Loader, Text } from '@mantine/core';
import { IconArrowRight, IconChevronDown } from '@tabler/icons-react';
import { useNavigate } from 'react-router';
import { useId, useState, type ReactNode } from 'react';
import { useOrderEvidence } from '@/api/hooks';
import { lostByPartOf, type InboundView, type ShortageDetail } from '@/api/types';
import * as W from '@/api/words';
import { STATE_ICONS } from '@/panels/board/rows';
import { askRowOnBoard, markReturn } from '@/routes';
import { canCompare, usePacks, usePacksAt } from './packs';
import { usePacksShown } from './packsShown';
import { compareLink, controlShipment } from './packsWords';
import * as O from './showOneWords';
import './showOne.css';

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

/** One side of the order, before or after: its head, its state with the state's mark and word, then its lines. */
function Side({
  head,
  state,
  testId,
  children,
}: {
  head: string;
  state: 'ready' | 'short';
  testId: string;
  children: ReactNode;
}) {
  return (
    <div className="one-side" data-testid={testId}>
      <Text size="xs" fw={600} className="one-side-head">
        {head}
      </Text>
      <span className="one-state state-word" data-state={state}>
        {STATE_ICONS[state](16)}
        {W.STATE_WORDS[state]}
      </span>
      {children}
    </div>
  );
}

/**
 * "Show me one": the first ready order, by its place in the queue, that receiving the whole shipment would make short,
 * as the shortage's own answer lists them, shown as before and after. Its store, place and day head it at once; then two
 * cells side by side: "Now", ready, with what it needs and what is left at its turn, from its own evidence; and "With
 * all 440 packs received", short, with what it misses and what is left at its turn (where the answer does not say, what
 * it lacks), from the packs answer at the full quantity. Both are read only once it is opened, and the card says it is
 * busy while either is read. Under the cells, the orders the shipment makes
 * ready that take the ingredient first; then why ready orders become short, and over which orders that is counted,
 * open; then "Show those 53 orders", which lists the nearest ten of them, the order's "Show on the board" and, where "How many packs are enough?" shows this same shipment and its
 * answer has a first loss, "Compare 119 and 120 packs", which brings the control there.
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
  const thoseId = useId();
  const [thoseOpen, setThoseOpen] = useState(false);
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
  const lacking = lostThere?.shortOf.find((p) => p.partId === part.partId) ?? null;
  const takenBy = lacking?.takenBy ?? null;
  // What it misses and what is left at its turn once the whole shipment is in, where the answer gives them.
  const missing =
    lacking && typeof lacking.shortfall === 'number' && typeof lacking.availableAtTurn === 'number'
      ? { shortfall: lacking.shortfall, left: lacking.availableAtTurn }
      : null;
  const receivedPart = detail.shortage.partName;
  // The ingredient it lacks, by its name, or by its id where the data gives no name.
  const partName = part.partName ?? part.partId;
  // Named for all the ready orders made short only where they all lack that one ingredient.
  const byPart = lostByPartOf(e);
  const allLack = byPart?.length === 1 ? (byPart[0].partName ?? byPart[0].partId) : null;
  const busy = (!evidence.data && !evidence.isError) || (!packs.data && !packs.isError);
  const takers = packs.data ? O.oneTakers({ receivedPart, partName, takenBy }) : null;
  return (
    <Box
      id={id}
      className="sh-show-one"
      role="region"
      aria-label={O.showOneName(controlShipment(detail, ship))}
      aria-busy={busy}
      data-testid="show-one"
    >
      <Text size="sm" fw={600} data-testid="show-one-order">
        {O.showOneHead(order.customerName, order.position, order.committedShipDate)}
      </Text>
      <div className="one-sides" aria-live="polite" data-testid="show-one-sides">
        <Side head={O.ONE_NOW} state="ready" testId="show-one-now">
          {evidence.data ? (
            needs ? (
              <Text size="sm" data-testid="show-one-before">
                <span className="one-line">{O.oneNeeds(needs.needed, needs.partName)}</span>{' '}
                <span className="one-line">{O.oneLeft(needs.availableAtTurn)}</span>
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
        </Side>
        <IconArrowRight size={18} aria-hidden className="one-arrow" />
        <Side head={O.oneWithAll(full, receivedPart)} state="short" testId="show-one-with-all">
          {packs.data ? (
            <Text size="sm" data-testid="show-one-after">
              {missing ? (
                <>
                  <span className="one-line">{O.oneMissing(missing.shortfall, partName)}</span>{' '}
                  <span className="one-line">{O.oneLeft(missing.left)}</span>
                </>
              ) : (
                <span className="one-line">{O.oneLacks(partName)}</span>
              )}
            </Text>
          ) : (
            <Waiting
              words={O.SHOW_ONE_CHECKING}
              failed={packs.isError}
              onRetry={() => void packs.refetch()}
              testId="show-one-after"
            />
          )}
        </Side>
      </div>
      {takers ? (
        <Text size="sm" data-testid="show-one-takers">
          {takers}
        </Text>
      ) : null}
      <Text size="sm" c="dimmed" data-testid="show-one-why">
        {O.showOneWhy({ lost: e.ordersLost ?? 0, receivedPart, partName: allLack, openOrders })}
      </Text>
      <Text size="sm" c="dimmed" data-testid="show-one-queue">
        {O.showOneQueue(allLack)}
      </Text>
      <Group gap={12} wrap="wrap" align="baseline" className="one-actions">
        {takers && takenBy ? (
          <Anchor
            component="button"
            type="button"
            size="sm"
            className="sh-inline-button one-those-open"
            aria-expanded={thoseOpen}
            aria-controls={thoseId}
            onClick={() => setThoseOpen((o) => !o)}
            data-testid="show-one-those-open"
          >
            {O.showThose(takenBy.total)}
            <IconChevronDown
              size={14}
              aria-hidden
              className="cmp-chevron"
              style={{ transform: thoseOpen ? 'rotate(180deg)' : undefined }}
            />
          </Anchor>
        ) : null}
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
      {takers && takenBy && thoseOpen ? (
        <ul id={thoseId} className="one-those" data-testid="show-one-those">
          {takenBy.orders.slice(0, O.THOSE_SHOWN).map((t) => (
            <li key={t.orderId}>{O.thoseItem(t.customerName, t.position)}</li>
          ))}
          {takenBy.total > Math.min(O.THOSE_SHOWN, takenBy.orders.length) ? (
            <li className="one-those-more">
              {W.andMoreOrders(takenBy.total - Math.min(O.THOSE_SHOWN, takenBy.orders.length), false)}
            </li>
          ) : null}
        </ul>
      ) : null}
    </Box>
  );
}
