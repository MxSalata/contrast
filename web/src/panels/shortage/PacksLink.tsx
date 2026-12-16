import { Anchor, Text } from '@mantine/core';
import { IconArrowDown } from '@tabler/icons-react';
import type { ShortageDetail } from '@/api/types';
import { canCompare, dueNowFreed, freesAny, usePacks } from './packs';
import { usePacksShown } from './packsShown';
import * as R from './packsWords';
import { leadOf } from './proposal';
import './packs.css';

/**
 * One line under the tiles with the boundary of the shipment "How many packs are enough?" shows: the fewest packs that
 * free the orders due now, and the first pack that makes a ready order short. It stands as the other case beside the
 * shipment the rules lead with ("If today's 117 do not arrive: 8 of the late 440 free all 3 due now, and the 120th makes
 * a ready order short."), in ink with its figures in weight 600, and ends with "Compare 119 and 120 packs", which brings
 * the control to the last quantity before the first loss with the focus on the first one.
 *
 * It is drawn only while the control below shows a shipment of this shortage's plan whose effect makes ready orders
 * short. Its line stands from the first paint: plain words that lead to the control until the control's answer is in
 * (the same read as the control's, asked once), then the boundary in the same line. Where the answer gives no boundary
 * (no quantity frees an order due now, or the first loss comes no later than that) the line goes: no sentence without
 * one.
 */
export function PacksLink({ detail }: { detail: ShortageDetail }) {
  const shown = usePacksShown();
  const mine =
    shown && shown.episodeId === detail.shortage.episodeId && shown.planId === detail.context.planId
      ? shown
      : null;
  const ship = mine ? (detail.evidence.inbound.find((s) => s.shipmentId === mine.shipmentId) ?? null) : null;
  const costs = !!ship && ship.whatItFrees.computed && (ship.whatItFrees.ordersLost ?? 0) > 0;
  // The control's own read, with the same four arguments, so the answer is shared and never asked twice.
  const answer = usePacks(
    mine?.episodeId ?? '',
    mine?.planId ?? '',
    mine?.shipmentId ?? '',
    mine?.orderId ?? null,
    !!mine && costs && mine.asked,
  ).data;
  if (!mine || !ship || !costs) return null;

  const lead = leadOf(detail)?.ship ?? null;
  const other = lead && lead.shipmentId !== ship.shipmentId ? lead : null;
  const opening = R.boundaryCase(
    other
      ? {
          name: R.controlShipment(detail, other),
          single:
            other.lines
              .filter((l) => l.partId === detail.shortage.partId)
              .reduce((n, l) => n + l.quantity, 0) === 1,
        }
      : null,
  );
  const shipment = R.controlShipment(detail, ship);
  if (!answer)
    return (
      <div className="pk-link-line" data-testid="packs-link-line">
        <Anchor
          component="button"
          type="button"
          size="sm"
          fw={600}
          className="pk-link"
          onClick={() => mine.focus()}
          data-testid="packs-link"
        >
          {R.linkPlain(opening, shipment)}
          <IconArrowDown size={14} aria-hidden className="pk-link-icon" />
        </Anchor>
      </div>
    );

  const blocked = detail.shortage.figures.blockedOrders;
  const due = freesAny(answer.packs.steps) ? dueNowFreed(answer.packs.steps) : null;
  const runs = R.boundaryRuns({
    opening,
    shipment,
    dueNow: due ? { ...due, blocked: blocked.overdue + blocked.today } : null,
    firstLoss: answer.packs.firstLoss,
  });
  if (!runs) return null;
  return (
    <div className="pk-link-line" data-testid="packs-link-line">
      <Text component="div" size="sm" className="pk-boundary" data-testid="packs-boundary">
        {runs.map((r, i) =>
          r.figure ? (
            <Text span inherit fw={600} key={i} data-figure>
              {r.text}
            </Text>
          ) : (
            r.text
          ),
        )}
        {canCompare(answer) ? (
          <>
            {' '}
            <Anchor
              component="button"
              type="button"
              size="sm"
              fw={600}
              className="pk-link"
              onClick={() => mine.compare()}
              data-testid="packs-link"
            >
              {R.compareLink(answer.packs.firstLoss!, detail.shortage.partName)}
            </Anchor>
          </>
        ) : null}
      </Text>
    </div>
  );
}
