import { Box, Button, Group, Text } from '@mantine/core';
import { IconAlertTriangle } from '@tabler/icons-react';
import type { PacksStep, ShortagePacks } from '@/api/types';
import * as W from '@/api/words';
import { usePacksAt } from './packs';
import { madeShortOf, pairOf } from './packsPair';
import * as R from './packsWords';
import { pairCaption, pairMadeShort, pairRow } from './pairWords';
import * as P from './words';
import './pairTable.css';

/** The order the control names (the one marked on the board), so that another order of its store is said to be another. */
type Named = { orderId: string; customerName: string };

/**
 * The last quantity before the first ready order becomes short and the first that makes one short, side by side under
 * the control's figures, as a small table that does not change while the control moves: Become ready, Become short and
 * Net at each, from the answer the control already has. Under it, while the control's own quantity makes no ready order
 * short, one line names the order the first quantity makes short, read once for that quantity (the read the rows make
 * when the control comes to it, so a later press there reads nothing again). Nothing where the answer has no such pair.
 */
export function PairTable({
  answer,
  episodeId,
  planId,
  shipmentId,
  shipment,
  partName,
  lost,
  named,
}: {
  answer: ShortagePacks;
  episodeId: string;
  planId: string;
  shipmentId: string;
  /** The shipment as the control names it: "the late 440". */
  shipment: string;
  partName: string;
  /** The ready orders the control's own quantity makes short: where it makes some, its rows name them instead. */
  lost: number;
  named: Named | null;
}) {
  const pair = pairOf(answer);
  // The answer already holds the orders at one quantity; the first is read only where that is another quantity.
  const own = pair !== null && answer.at.quantity === pair.first;
  const atQuery = usePacksAt(episodeId, planId, shipmentId, pair !== null && !own ? pair.first : null);
  if (!pair) return null;
  const read = own ? answer.at : (atQuery.data ?? null);
  const at = read && read.quantity === pair.first ? read : null;
  const short = at ? madeShortOf(at) : null;
  const rows: [number, PacksStep][] = [
    [pair.safe, pair.safeStep],
    [pair.first, pair.firstStep],
  ];
  return (
    <Box className="pk-pair" data-testid="packs-pair">
      <table className="pk-pair-table">
        <caption>
          {pairCaption({
            safe: pair.safe,
            first: pair.first,
            shipment,
            lost: pair.firstStep.ordersLost,
            partName,
          })}
        </caption>
        <thead>
          <tr>
            <td />
            <th scope="col">{P.PACKS_GAINED}</th>
            <th scope="col">{P.PACKS_LOST}</th>
            <th scope="col">{P.PACKS_NET}</th>
          </tr>
        </thead>
        <tbody>
          {rows.map(([q, s]) => (
            <tr key={q} data-testid={`packs-pair-${q}`}>
              <th scope="row">{pairRow(q, partName)}</th>
              <td data-state={s.ordersGained > 0 ? 'ready' : undefined}>{P.packsFigure(s.ordersGained)}</td>
              <td data-state={s.ordersLost > 0 ? 'short' : undefined}>
                {s.ordersLost > 0 ? (
                  <IconAlertTriangle size={13} aria-hidden className="pk-pair-mark" />
                ) : null}
                {R.lostFigure(s.ordersLost)}
              </td>
              <td>{P.packsFigure(s.netOrders)}</td>
            </tr>
          ))}
        </tbody>
      </table>
      {lost === 0 ? (
        <Box className="pk-pair-line">
          {short ? (
            <Text size="sm" data-testid="packs-pair-short">
              {pairMadeShort({
                first: pair.first,
                partName,
                store: short.order.customerName,
                another:
                  !!named &&
                  short.order.customerName === named.customerName &&
                  short.order.orderId !== named.orderId,
                position: short.order.position,
                committed: short.order.committedShipDate,
                lacks: R.rowLacks(short.order.shortOf),
                more: short.more,
              })}
            </Text>
          ) : !own && atQuery.isError ? (
            <Group gap={8} data-testid="packs-pair-not-read">
              <Text size="sm">{P.PACKS_ROWS_NOT_READ}</Text>
              <Button size="compact-xs" variant="default" onClick={() => void atQuery.refetch()}>
                {W.TRY_AGAIN}
              </Button>
            </Group>
          ) : null}
        </Box>
      ) : null}
    </Box>
  );
}
