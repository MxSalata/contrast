import { Badge, Box, Button, Group, Loader, Stack, Text, VisuallyHidden } from '@mantine/core';
import { IconAlertTriangle, IconArrowBarToUp, IconInfoCircle } from '@tabler/icons-react';
import { keepPreviousData, useQuery, useQueryClient } from '@tanstack/react-query';
import { useEffect, useState } from 'react';
import { ApiError, getOrderFirst } from '@/api/client';
import type { OrderEvidence } from '@/api/types';
import * as W from '@/api/words';
import { useReadPlanAgain } from '@/panels/board/plan';
import * as R from '@/panels/shortage/packsWords';
import '@/panels/shortage/packs.css';
import type { FirstListOrder, OrderFirstLook } from './firstTypes';
import * as F from './firstWords';

/** The orders whose look was asked for on this page: the look is worked out again by itself for each new plan. */
const asked = new Set<string>();
/** Forgets every look asked for, as a new page starts with none. */
export const forgetLooks = () => asked.clear();

/** The read's key: one look per order and plan, so a look of another plan is never the one on screen. */
export const orderFirstKey = (orderId: string, planId: string) => ['order-first', orderId, planId] as const;

/** Whether going first can help: the order is not ready, and every ingredient it is short of was taken by earlier orders. */
export function goingFirstHelps(evidence: OrderEvidence): boolean {
  const o = evidence.order;
  return (
    (o.state === 'short' || o.state === 'no_lasting_stock') &&
    evidence.blockers.length > 0 &&
    evidence.blockers.every((b) => b.cause === 'taken_by_earlier_orders')
  );
}

/**
 * Under the panel's first lines, for an order that is not ready: "What if this order went first?". An order going first
 * cannot help is told so before any press, and has no button. The look records nothing; it names the plan it was
 * worked out on, and one of another plan is never left on screen: it is worked out again by itself.
 */
export function OrderFirst({ evidence, planId }: { evidence: OrderEvidence; planId: string }) {
  const o = evidence.order;
  if (o.state !== 'short' && o.state !== 'no_lasting_stock') return null;
  if (!goingFirstHelps(evidence))
    return (
      <Box className="ev-first-look" mt={8} data-testid="order-first">
        <Group gap={6} wrap="nowrap" align="flex-start">
          <IconInfoCircle size={16} aria-hidden className="ev-first-icon" />
          <Text size="sm" data-testid="order-first-not-helped">
            {F.notHelpedLine(evidence.blockers)}
          </Text>
        </Group>
      </Box>
    );
  return <Look key={o.orderId} orderId={o.orderId} planId={planId} />;
}

function Look({ orderId, planId }: { orderId: string; planId: string }) {
  const [on, setOn] = useState(() => asked.has(orderId));
  const query = useQuery({
    queryKey: orderFirstKey(orderId, planId),
    queryFn: () => getOrderFirst(orderId),
    enabled: on,
    staleTime: Infinity,
    // The look of the plan before stays in the cache while the new plan's is worked out, never on screen: it only
    // tells the block to say that the look is worked out again.
    placeholderData: keepPreviousData,
    // The plan changed while the look was worked out: it is asked again, on the plan the page reads next.
    retry: (n, e) => n < 2 && e instanceof ApiError && e.code === 'plan_changed',
  });
  const look = query.data && query.data.context.planId === planId ? query.data : undefined;
  // A look of another plan is in hand: the block says the look is worked out again on the new plan.
  const again = !look && !!query.data;
  const { refetch, isPlaceholderData, isFetching } = query;
  const client = useQueryClient();
  const readPlanAgain = useReadPlanAgain();
  const answer = query.data;
  const stale = on && !!answer && !look && !isPlaceholderData && !isFetching;
  useEffect(() => {
    // An answer worked out on another plan than the board's is never shown. The plan moved on after the board was read:
    // the answer is kept under its own plan, and the board and the order are read again once, so the look is shown when
    // the page shows that plan, and is not asked again meanwhile.
    if (!stale || !answer) return;
    client.setQueryData(orderFirstKey(orderId, answer.context.planId), answer);
    readPlanAgain();
  }, [stale, answer, client, orderId, readPlanAgain]);

  const press = () => {
    asked.add(orderId);
    setOn(true);
  };

  let body;
  if (!on)
    body = (
      <Button
        variant="default"
        size="sm"
        leftSection={<IconArrowBarToUp size={16} aria-hidden />}
        onClick={press}
        data-testid="order-first-button"
      >
        {F.FIRST_BUTTON}
      </Button>
    );
  else if (look) body = <Result look={look} />;
  else if (query.isError && !query.isFetching)
    body = (
      <Group gap="sm" role="alert" data-testid="order-first-error">
        <Text size="sm">
          {F.FIRST_FAILED} {query.error instanceof ApiError ? query.error.message : W.NO_ANSWER}
        </Text>
        <Button size="xs" variant="light" onClick={() => void refetch()}>
          {F.FIRST_TRY_AGAIN}
        </Button>
      </Group>
    );
  else
    body = (
      <Group gap="xs" role="status" data-testid="order-first-working">
        <Loader size="xs" />
        <Text size="sm">{again ? F.FIRST_AGAIN : F.FIRST_WORKING}</Text>
      </Group>
    );
  return (
    <Box className="ev-first-look" mt={8} data-testid="order-first">
      {body}
    </Box>
  );
}

/**
 * An order that would become short, as a row of the shape "How many packs are enough?" draws: the store, its place in
 * the queue, the day it is due, the tag "Becomes short" with its icon, what it lacks and its baskets. Between the cells,
 * words a screen reader reads as a pause.
 */
function LostRow({ order }: { order: FirstListOrder }) {
  const pause = <VisuallyHidden>, </VisuallyHidden>;
  const lacks = R.rowLacks(order.shortOf);
  return (
    <li className="pk-row" data-testid={`order-first-lost-${order.position}`}>
      <span className="pk-row-store">{order.customerName}</span>
      {pause}
      <span className="pk-row-queue">{R.rowQueue(order.position)}</span>
      {pause}
      <span className="pk-row-due">{R.rowDue(order.committedShipDate)}</span>
      {pause}
      <Badge
        variant="light"
        radius="xl"
        tt="none"
        size="sm"
        className="pk-tag"
        leftSection={<IconAlertTriangle size={12} aria-hidden />}
      >
        {R.BECOMES_SHORT}
      </Badge>
      {lacks ? (
        <>
          {pause}
          <span className="pk-row-lacks">{lacks}</span>
        </>
      ) : null}
      {pause}
      <span className="pk-row-baskets">{R.rowBaskets(order.remainingBaskets)}</span>
    </li>
  );
}

function Result({ look }: { look: OrderFirstLook }) {
  const o = look.order;
  const day = look.rulesInForce.planningDate;
  const others = look.gained.orders.filter((g) => g.orderId !== o.orderId);
  const othersTotal = look.gained.total - (o.stateFirst === 'ready' ? 1 : 0);
  const also = F.alsoLine(
    othersTotal,
    others.map((g) => F.namedOrder(g, day)),
  );
  return (
    <Stack gap={4} aria-live="polite" data-testid="order-first-result" data-plan-id={look.context.planId}>
      <Text size="sm" fw={600} data-testid="order-first-heading">
        {F.FIRST_HEADING}
      </Text>
      <Text size="sm" data-testid="order-first-line">
        {F.firstLine(o, day)}
        {also ? ` ${also}` : ''}
      </Text>
      {look.lost.total === 0 || look.lost.orders.length === 0 ? (
        <Text size="sm" data-testid="order-first-lost">
          {F.lostLine(
            look.lost.total,
            look.lost.orders.map((l) => F.namedOrder(l, day)),
          )}
        </Text>
      ) : (
        <Box data-testid="order-first-lost">
          <Text size="sm">{F.lostHead(look.lost.total)}</Text>
          <ul className="pk-rows" aria-label={F.lostHead(look.lost.total).replace(/:$/, '')}>
            {look.lost.orders.map((l) => (
              <LostRow key={l.orderId} order={l} />
            ))}
          </ul>
          {look.lost.total > look.lost.orders.length ? (
            <Text size="sm" c="dimmed">
              {F.lostMore(look.lost.total - look.lost.orders.length)}
            </Text>
          ) : null}
        </Box>
      )}
      <Text size="sm" data-testid="order-first-balance">
        {F.balanceGainedLost(look)}{' '}
        <Text span inherit fw={600} data-testid="order-first-net">
          {F.balanceNet(look)}
        </Text>{' '}
        {F.NOTHING_RECORDED}
      </Text>
      <Text size="xs" c="dimmed" data-testid="order-first-rules">
        {F.rulesLine(look.rulesInForce)}
      </Text>
    </Stack>
  );
}
