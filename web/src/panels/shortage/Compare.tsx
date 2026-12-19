import { Anchor, Box, Text, VisuallyHidden } from '@mantine/core';
import { IconAlertTriangle, IconArrowRight, IconChevronDown } from '@tabler/icons-react';
import { useEffect, useId, useRef, useState } from 'react';
import { count, quantityWithUnit, unitsName } from '@/api/format';
import { keys, useBoardAnswerHeld, useBoardAnsweredOnce } from '@/api/hooks';
import { lostByPartOf, type InboundView, type ShortageDetail } from '@/api/types';
import * as A from './actionWords';
import * as M from './compareWords';
import { gainedDueNowOf, inboundStatusInSentence, lostDueNowOf } from './inbound';
import { controlShipment } from './packsWords';
import { leadOf } from './proposal';
import { ShowOne } from './ShowOne';
import * as O from './showOneWords';
import * as P from './words';
import './compare.css';

/** Whether a shipment's effect lists a ready order it makes short and what that order lacks, so one can be shown. */
export const canShowOne = (ship: InboundView): boolean => {
  const first = ship.whatItFrees.lostOrders?.orders[0];
  return !!first && (first.shortOf.length > 0 || (lostByPartOf(ship.whatItFrees)?.length ?? 0) > 0);
};

/** The test ids of one row: the row, its header, and its cells. */
type RowIds = {
  row: string;
  caption: string;
  dueNow: string;
  gained: string;
  lost: string;
  net: string;
  /** The old name of the "All dates" figures, kept for the button that opens one order made short. */
  allDates: string;
};
const LEAD_IDS: RowIds = {
  row: 'result-lead',
  caption: 'result-lead-caption',
  dueNow: 'lead-due-now',
  gained: 'lead-gained',
  lost: 'lead-lost',
  net: 'lead-net',
  allDates: 'lead-all-dates',
};
const SHOWN_IDS: RowIds = {
  row: 'result-shown',
  caption: 'result-shown-caption',
  dueNow: 'result-due-now',
  gained: 'result-gained',
  lost: 'result-lost',
  net: 'result-net',
  allDates: 'result-all-dates',
};

/** How many of the short ingredient a shipment carries. */
const quantityOf = (detail: ShortageDetail, ship: InboundView) =>
  ship.lines.filter((l) => l.partId === detail.shortage.partId).reduce((n, l) => n + l.quantity, 0);

/** "Today's 117 packs": the shipment as the packs control names it, with its unit. */
function nameOf(detail: ShortageDetail, ship: InboundView): string {
  const qty = quantityOf(detail, ship);
  const unit = unitsName(detail.shortage.partName);
  return M.rowName(controlShipment(detail, ship), qty === 1 && unit === 'packs' ? 'pack' : unit);
}

/**
 * The box around the table: it scrolls sideways only where the table is wider than the column (a narrow phone), and only
 * then can it be reached by the keyboard and is it named, so that it can be scrolled without a pointer.
 */
function useWider() {
  const ref = useRef<HTMLDivElement>(null);
  const [wider, setWider] = useState(false);
  useEffect(() => {
    const el = ref.current;
    if (!el || typeof ResizeObserver === 'undefined') return;
    const check = () => setWider(el.scrollWidth > el.clientWidth + 1);
    const watch = new ResizeObserver(check);
    watch.observe(el);
    if (el.firstElementChild) watch.observe(el.firstElementChild);
    check();
    return () => watch.disconnect();
  }, []);
  return { ref, wider };
}

/**
 * One delivery's row: its name and, under it, its supplier, its status and why it leads; then the orders due now that are
 * ready before and after it, the orders it makes ready, the ready orders it makes short (the heaviest figure, with "Show
 * me one" under it where one can be shown), and the net.
 */
function Row({
  detail,
  ship,
  tag,
  lead,
  readyNow,
  waiting,
  ids,
  showOne,
}: {
  detail: ShortageDetail;
  ship: InboundView;
  tag: 'pick' | 'decided' | null;
  /** The row the view leads with, marked at its side, where two rows stand. */
  lead: boolean;
  readyNow: number | null;
  /** The board has not answered yet: the cell of the orders due now keeps its place, with a mark that it waits. */
  waiting: boolean;
  ids: RowIds;
  showOne: { open: boolean; panelId: string; onToggle: () => void };
}) {
  const e = ship.whatItFrees;
  if (!e.computed || e.ordersGained === null || e.ordersLost === null) return null;
  const freed = gainedDueNowOf(ship);
  const lostDueNow = lostDueNowOf(ship);
  // After the receipt: the orders due now that are ready, with those it makes ready and without those it makes short.
  const readyAfter =
    freed !== null && lostDueNow !== null && readyNow !== null ? readyNow + freed - lostDueNow : null;
  const lost = e.ordersLost;
  return (
    <tr className={lead ? 'cmp-row cmp-lead' : 'cmp-row'} data-testid={ids.row}>
      <th scope="row" className="cmp-name" data-testid={ids.caption}>
        <span className="cmp-name-main">{nameOf(detail, ship)}</span>{' '}
        <span className="cmp-name-sub">
          {M.rowSub(ship.supplierName, inboundStatusInSentence(ship, detail.context.planningDate), tag)}
        </span>
      </th>
      {readyNow !== null && readyAfter !== null ? (
        <td className="cmp-cell" data-testid={ids.dueNow}>
          <span className="cmp-fig cmp-big cmp-due" aria-hidden>
            <span className="cmp-num">{count(readyNow)}</span>
            <IconArrowRight size={18} className="cmp-arrow" />
            <span className="cmp-num">{count(readyAfter)}</span>
          </span>
          <VisuallyHidden>{P.resultDueNowName(readyNow, readyAfter)}</VisuallyHidden>
        </td>
      ) : waiting && freed !== null && lostDueNow !== null ? (
        <td className="cmp-cell" data-testid={`${ids.dueNow}-wait`} aria-busy="true">
          <span className="cmp-fig cmp-big cmp-wait" aria-hidden>
            …
          </span>
          <VisuallyHidden>{P.RESULT_DUE_NOW_WAITING}</VisuallyHidden>
        </td>
      ) : (
        <td className="cmp-cell" />
      )}
      <td className="cmp-cell" data-testid={ids.gained}>
        <span className="cmp-fig cmp-big state-word" data-state="ready">
          {P.resultGain(e.ordersGained)}
        </span>
      </td>
      <td className="cmp-cell" data-testid={ids.lost}>
        {lost > 0 ? (
          <span className="cmp-fig cmp-big cmp-lost state-word" data-state="short">
            <IconAlertTriangle size={20} aria-hidden className="cmp-warn" />
            {P.resultLost(lost)}
          </span>
        ) : (
          <span className="cmp-fig cmp-none">{P.resultLost(lost)}</span>
        )}
        {lost > 0 && canShowOne(ship) ? (
          <Anchor
            component="button"
            type="button"
            size="sm"
            fw={600}
            className="sh-inline-button cmp-show-one"
            aria-expanded={showOne.open}
            aria-controls={showOne.panelId}
            aria-label={O.showMeOneName(lost)}
            onClick={showOne.onToggle}
            data-testid={`${ids.allDates}-show-one`}
          >
            {O.SHOW_ME_ONE.slice(0, O.SHOW_ME_ONE.lastIndexOf(' ') + 1)}
            <span className="cmp-show-one-end">
              {O.SHOW_ME_ONE.slice(O.SHOW_ME_ONE.lastIndexOf(' ') + 1)}
              <IconChevronDown
                size={14}
                aria-hidden
                className="cmp-chevron"
                style={{ transform: showOne.open ? 'rotate(180deg)' : undefined }}
              />
            </span>
          </Anchor>
        ) : null}
      </td>
      <td className="cmp-cell" data-testid={ids.net}>
        <span className="cmp-fig cmp-net">{P.resultNet(e.ordersGained - lost)}</span>
      </td>
    </tr>
  );
}

/**
 * The result of a receipt, first under the heading: one table of the deliveries, each received alone, every figure the
 * shipment's own effect as the picture and the paragraph under them give it; the count before is the board's, of the
 * same plan. Where the rules put another shipment first (or the decision in force names one) than the one picked in the
 * picture, both shipments have a row, the one led with first and marked at its side: the largest figures on the view
 * are never only those of a shipment the rules do not recommend. With one shipment, one row. Under the table, one line
 * says what the figures assume; under that, the order "Show me one" opens.
 */
export function ResultTiles({ detail, ship }: { detail: ShortageDetail; ship: InboundView }) {
  const board = useBoardAnswerHeld(keys.board('due_now'));
  const samePlan = board?.context.planId === detail.context.planId;
  const readyNow = samePlan ? board!.summary.dueNow.ready.orders : null;
  // Until the board first answers, the cell of the orders due now stands empty rather than missing, so that its answer
  // moves nothing under the table.
  const waiting = !useBoardAnsweredOnce();
  const lead = leadOf(detail);
  const leadShip = lead?.ship && lead.ship.whatItFrees.computed ? lead.ship : null;
  const tagOf = (s: InboundView) =>
    lead?.ship && lead.ship.shipmentId === s.shipmentId ? (lead.decided ? 'decided' : 'pick') : null;
  const e = ship.whatItFrees;
  const { ref, wider } = useWider();
  // "Show me one": the shipment whose order is open, kept with the shipment picked in the picture, so that picking
  // another shipment, or pressing the other row's button, closes it. The table is drawn afresh for each shipment picked
  // (its key), so picking the first one back finds it closed.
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
  const two = !!leadShip && leadShip.shipmentId !== ship.shipmentId;
  const shownComputed = e.computed && e.ordersGained !== null && e.ordersLost !== null;
  if (!two && !shownComputed) return null;
  const rowProps = { detail, readyNow, waiting };
  return (
    <Box className={two ? 'sh-result cmp cmp-two' : 'sh-result cmp'} data-testid="shortage-result">
      <div
        ref={ref}
        className="cmp-wrap"
        tabIndex={wider ? 0 : undefined}
        role={wider ? 'region' : undefined}
        aria-label={wider ? M.CMP_CAPTION : undefined}
      >
        <table className="cmp-table" data-testid="compare-table">
          <caption className="cmp-caption">{M.CMP_CAPTION}</caption>
          <colgroup span={2} />
          <colgroup span={3} />
          <thead>
            <tr className="cmp-head-group">
              <td colSpan={2} />
              <th scope="colgroup" colSpan={3} className="cmp-group">
                {P.RESULT_ALL_DATES}
              </th>
            </tr>
            <tr className="cmp-head">
              <th scope="col" className="cmp-head-name">
                {M.CMP_DELIVERY}
              </th>
              <th scope="col">{P.RESULT_DUE_NOW}</th>
              <th scope="col">{M.CMP_BECOME_READY}</th>
              <th scope="col">{M.CMP_BECOME_SHORT}</th>
              <th scope="col">{M.CMP_NET}</th>
            </tr>
          </thead>
          <tbody>
            {two ? (
              <Row
                {...rowProps}
                ship={leadShip!}
                tag={tagOf(leadShip!)}
                lead
                ids={LEAD_IDS}
                showOne={showOneOf(leadShip!)}
              />
            ) : null}
            <Row
              {...rowProps}
              ship={ship}
              tag={tagOf(ship)}
              lead={false}
              ids={SHOWN_IDS}
              showOne={showOneOf(ship)}
            />
          </tbody>
        </table>
      </div>
      <Text size="sm" className="sh-result-basis" data-testid="result-basis">
        {two
          ? A.BOTH_BASIS
          : P.resultBasis(
              quantityWithUnit(quantityOf(detail, ship), detail.shortage.partName),
              ship.supplierName,
            )}
      </Text>
      {openShip ? (
        <ShowOne
          id={panelId}
          detail={detail}
          ship={openShip}
          openOrders={samePlan ? board!.summary.openOrders : null}
        />
      ) : null}
    </Box>
  );
}
