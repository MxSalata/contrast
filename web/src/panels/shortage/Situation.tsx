import { Box, Button, Group, Text } from '@mantine/core';
import { useEffect, useState } from 'react';
import { keys, useBoard, useBoardAnswerHeld } from '@/api/hooks';
import { useHolder } from '@/api/ownChange';
import { lostByPartOf, type BoardResponse, type InboundView, type ShortageDetail } from '@/api/types';
import * as W from '@/api/words';
import { suggestedShipment } from './inbound';
import * as P from './words';

export function Situation({
  detail,
  ship,
  onSelect,
}: {
  detail: ShortageDetail;
  ship: InboundView | null;
  onSelect: (id: string) => void;
}) {
  const board = useBoardAnswerHeld(keys.board('due_now'));
  const held = useHolder(keys.board('due_now'));
  const [expanded, setExpanded] = useState(false);
  const shipments = detail.evidence.inbound;
  const compact = shipments.slice(0, 4);
  // The shipment the table's marked row names (it frees orders with none becoming short) is always among the chips in
  // view, never behind "+N more": the sentences beside the options and under the table name it. It takes the last of
  // the first four places that is not the chosen shipment's, so the chips keep their width and their two lines.
  const suggested = suggestedShipment(shipments);
  if (suggested && !compact.some((s) => s.shipmentId === suggested.shipmentId)) {
    const at = compact[3]?.shipmentId === ship?.shipmentId ? 2 : 3;
    if (compact.length > at) compact[at] = suggested;
    else compact.push(suggested);
  }
  if (ship && !compact.some((s) => s.shipmentId === ship.shipmentId)) compact.push(ship);
  const place = (s: InboundView) => shipments.findIndex((x) => x.shipmentId === s.shipmentId);
  compact.sort((a, b) => place(a) - place(b));
  const visible = expanded ? shipments : compact;
  const { unitsShort, blockedOrders } = detail.shortage.figures;
  const scale = Math.max(
    1,
    ...detail.evidence.inbound.flatMap((s) =>
      s.whatItFrees.computed ? [s.whatItFrees.ordersGained ?? 0, s.whatItFrees.ordersLost ?? 0] : [],
    ),
  );
  const e = ship?.whatItFrees;
  const computed =
    e?.computed &&
    e.ordersGained !== null &&
    e.ordersLost !== null &&
    e.basketsGained !== null &&
    e.basketsLost !== null;
  return (
    // Under its closed heading, "Stock on hand and incoming deliveries", which is its only toggle.
    <Box className="sh-picture" data-testid="situation">
      <Box>
        {held ? null : board?.context.planId === detail.context.planId ? (
          <Stock detail={detail} board={board} />
        ) : (
          <ReadStock detail={detail} />
        )}
        <Text size="sm">
          {P.shortStock(
            unitsShort,
            detail.shortage.partName,
            blockedOrders.total,
            blockedOrders.today + blockedOrders.overdue,
          )}
        </Text>
        <Text size="sm" fw={600}>
          {P.PICTURE_RECEIPT}
        </Text>

        <Group gap={6} my={4} className="sh-shipment-chips">
          {visible.map((s) => (
            <Button
              key={s.shipmentId}
              size="compact-xs"
              variant={s.shipmentId === ship?.shipmentId ? 'light' : 'default'}
              aria-pressed={s.shipmentId === ship?.shipmentId}
              onClick={() => onSelect(s.shipmentId)}
            >
              {P.shipmentChip(s, detail)}
            </Button>
          ))}
          {shipments.length > compact.length ? (
            <Button
              size="compact-xs"
              variant="default"
              aria-expanded={expanded}
              onClick={() => setExpanded(!expanded)}
            >
              {expanded ? P.FEWER_SHIPMENTS : P.moreShipmentChips(shipments.length - compact.length)}
            </Button>
          ) : null}
        </Group>
        {ship && computed ? (
          <div role="img" aria-label={P.balanceName(ship)}>
            <div className="sh-balance" aria-hidden="true">
              <div className="sh-balance-cost">
                <span className="sh-picture-short" style={{ width: `${(e.ordersLost! / scale) * 100}%` }}>
                  {e.ordersLost! > 0 ? (
                    <span className="sh-cost-number">{P.costNumber(e.ordersLost!)}</span>
                  ) : null}
                </span>
              </div>
              <div>
                <span className="sh-picture-ready" style={{ width: `${(e.ordersGained! / scale) * 100}%` }}>
                  <span className="sh-gain-number">{P.gainNumber(e.ordersGained!, e.basketsGained!)}</span>
                </span>
              </div>
            </div>
            <div className="sh-balance-labels" aria-hidden="true">
              <Text size="sm">{P.balanceCost(e.ordersLost!, e.basketsLost!, lostByPartOf(e))}</Text>
              <Text size="sm">
                {P.balanceGain(e.ordersGained!, e.basketsGained!)} ·{' '}
                <span className="sh-balance-net">{P.balanceNet(e.ordersGained! - e.ordersLost!)}</span>
              </Text>
            </div>
          </div>
        ) : (
          <Box className="sh-picture-unknown">
            <Text size="sm">
              {!ship ? W.NO_INBOUND : e?.calculating ? P.PICTURE_CALCULATING : W.FIX_NOT_CALCULATED}
            </Text>
            {ship && !e?.calculating && detail.evidence.inbound.length > 12 ? (
              <Text size="sm">{P.PICTURE_LIMIT}</Text>
            ) : null}
          </Box>
        )}
      </Box>
    </Box>
  );
}

function Stock({ detail, board }: { detail: ShortageDetail; board: BoardResponse | undefined }) {
  const stock =
    board?.context.planId === detail.context.planId
      ? board?.runOut?.find((r) => r.partId === detail.shortage.partId)
      : undefined;
  const usable = stock?.usableUnits;
  const { unitsShort } = detail.shortage.figures;
  // The bar's sentence, on its own line under the bar: the usable stock and the last order that gets any, when the
  // plan says which.
  const line =
    usable != null && stock?.position != null
      ? P.stockBarLine(usable, detail.shortage.partName, stock.position)
      : usable != null
        ? P.usableStock(usable, detail.shortage.partName)
        : '';
  return usable != null ? (
    <>
      <div className="sh-stock-bar" data-testid="stock-bar">
        <span
          aria-hidden="true"
          className="sh-picture-ready"
          style={{ width: `${usable + unitsShort ? (usable / (usable + unitsShort)) * 100 : 0}%` }}
        />
        <span
          aria-hidden="true"
          className="sh-picture-short"
          style={{ width: `${usable + unitsShort ? (unitsShort / (usable + unitsShort)) * 100 : 0}%` }}
        />
      </div>
      <p className="sh-stock-line" data-testid="stock-line">
        {line}
      </p>
    </>
  ) : null;
}

function ReadStock({ detail }: { detail: ShortageDetail }) {
  const { data, refetch } = useBoard('due_now');
  const board = data?.pages[0];
  const wrongPlan = !!board && board.context.planId !== detail.context.planId;
  useEffect(() => {
    if (wrongPlan) void refetch();
  }, [wrongPlan, refetch]);
  return <Stock detail={detail} board={board} />;
}
