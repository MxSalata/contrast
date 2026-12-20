import { Anchor, Box, Text, VisuallyHidden } from '@mantine/core';
import { IconAlertTriangle, IconArrowDown, IconArrowRight, IconChevronDown } from '@tabler/icons-react';
import { useEffect, useId, useRef, useState } from 'react';
import { count, quantityWithUnit, unitsName } from '@/api/format';
import { keys, useBoardAnswerHeld, useBoardAnsweredOnce, useScoRun } from '@/api/hooks';
import { lostByPartOf, type InboundView, type ShortageDetail } from '@/api/types';
import * as A from './actionWords';
import { AllLost } from './AllLost';
import * as M from './compareWords';
import { gainedDueNowOf, inboundStatusInSentence, lostDueNowOf } from './inbound';
import { controlShipment } from './packsWords';
import { leadOf } from './proposal';
import { jumpToScoRun } from './scoJump';
import { scoViewOf } from './scoView';
import * as SW from './scoWords';
import { ShowOne } from './ShowOne';
import * as O from './showOneWords';
import * as P from './words';
import './compare.css';

/** Whether a shipment's effect lists a ready order it makes short and what that order lacks, so one can be shown. */
export const canShowOne = (ship: InboundView): boolean => {
  const first = ship.whatItFrees.lostOrders?.orders[0];
  return !!first && (first.shortOf.length > 0 || (lostByPartOf(ship.whatItFrees)?.length ?? 0) > 0);
};

/**
 * The order "Why this order?" opens, in words, from the shortage's own answer: its store, its ship day and what it is short
 * of. Null where no order can be shown.
 */
function oneLineOf(ship: InboundView): { store: string; line: string } | null {
  if (!canShowOne(ship)) return null;
  const o = ship.whatItFrees.lostOrders!.orders[0];
  const line = O.oneInView(
    o.customerName,
    o.committedShipDate,
    o.shortOf.map((p) => p.partName),
  );
  return { store: o.customerName, line };
}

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

/** Whether a shipment's own effect is worked out, so that the table has a row for it. */
const rowShown = (s: InboundView) =>
  s.whatItFrees.computed && s.whatItFrees.ordersGained !== null && s.whatItFrees.ordersLost !== null;

/**
 * The deliveries the table of the result has a row for, in row order: the shipment the rules put first (or the decision
 * names) and then the one picked in the picture, where those differ; else the picked one alone. A shipment whose effect
 * is not worked out has no row.
 */
export function tableShips(detail: ShortageDetail, ship: InboundView): InboundView[] {
  const lead = leadOf(detail);
  const leadShip = lead?.ship && lead.ship.whatItFrees.computed ? lead.ship : null;
  const two = !!leadShip && leadShip.shipmentId !== ship.shipmentId;
  return (two ? [leadShip!, ship] : [ship]).filter(rowShown);
}

/**
 * Whether the deliveries `ships` (the table's rows, in row order) are all a run should try: once the product has raised
 * the decision and given its choices, every row the table shows has its figures, and the lead choice's delivery, where
 * it names one on its way, is among them. While the issue is still being raised its choices are not yet the analysed
 * ones (on a fresh start both can name the late delivery), so the table may yet gain its lead row.
 */
export function tableSettled(detail: ShortageDetail, ships: InboundView[]): boolean {
  const issue = detail.shortage.decisionIssue;
  // A shortage that needs a decision and has no issue yet is being analysed (outside the base workspace, the view's
  // opening asks for it).
  if (!issue) return detail.shortage.state !== 'decision_required';
  if (issue.state === 'raising' || issue.state === 'analysing' || !issue.options.length) return false;
  if (!ships.length || !ships.every(rowShown)) return false;
  const lead = leadOf(detail)?.ship;
  return !lead || ships.some((s) => s.shipmentId === lead.shipmentId);
}

/** Each of those rows' names as the table gives them ("Today's 117 packs"). */
export const tableNames = (detail: ShortageDetail, ship: InboundView): string[] =>
  tableShips(detail, ship).map((s) => nameOf(detail, s));

/**
 * The box around the table: it scrolls sideways only where the table is wider than the column (a narrow phone), and only
 * then can it be reached by the keyboard and is it named, so that it can be scrolled without a pointer.
 */
export function useWider() {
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
 * ready before and after it, the orders it makes ready, the ready orders it makes short (the heaviest figure, with one of
 * them named under it and "Why this order?" under that, where one can be shown), and the net.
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
  const one = lost > 0 ? oneLineOf(ship) : null;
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
        {one ? (
          <div className="cmp-one" data-testid={`${ids.allDates}-one`}>
            <span className="cmp-one-line">{one.line}</span>
          </div>
        ) : null}
        {/* The two controls under the count: on a phone they stand under the row's other figures, so that they widen
            no column and Become short and Net keep their room. */}
        {one ? (
          <div className="cmp-controls">
            <Anchor
              component="button"
              type="button"
              size="sm"
              fw={600}
              className="sh-inline-button cmp-show-one"
              aria-expanded={showOne.open}
              aria-controls={showOne.panelId}
              aria-label={O.whyThisOrderName(lost, one.store)}
              onClick={showOne.onToggle}
              data-testid={`${ids.allDates}-show-one`}
            >
              <span className="cmp-show-one-words">{O.WHY_THIS_ORDER}</span>
              <IconChevronDown
                size={14}
                aria-hidden
                className="cmp-chevron"
                style={{ transform: showOne.open ? 'rotate(180deg)' : undefined }}
              />
            </Anchor>
            <AllLost detail={detail} ship={ship} />
          </div>
        ) : (
          <AllLost detail={detail} ship={ship} />
        )}
      </td>
      <td className="cmp-cell" data-testid={ids.net}>
        <span className="cmp-fig cmp-net">{P.resultNet(e.ordersGained - lost)}</span>
      </td>
    </tr>
  );
}

/** The shipment of the option the rules put first, where that option names one. */
function pickShipOf(detail: ShortageDetail): InboundView | null {
  const pick = detail.shortage.decisionIssue?.options.find((o) => o.optionId === detail.evidence.rulesPick);
  return pick?.shipmentId
    ? (detail.evidence.inbound.find((s) => s.shipmentId === pick.shipmentId) ?? null)
    : null;
}

/**
 * The result of a receipt, first under the heading: one table of the deliveries, each received alone, every figure the
 * shipment's own effect as the picture and the paragraph under them give it; the count before is the board's, of the
 * same plan. Where the decision in force, or else the rules, name another shipment than the one picked in the picture,
 * both shipments have a row: the largest figures on the view are those of the shipment the rules recommend, or stand
 * beside them. A decision for the picked shipment, or for no shipment, keeps the rules' pick as the other row, so the
 * comparison stays after any decision. The one led with (the decision in force, else the rules' pick) is marked at its
 * side. With one shipment, one row. Under the table, where the table is too narrow to name an order under its count, that
 * order in words; then one line says what the figures assume, ending with a link down to "Would Supply Chain
 * Orchestrator agree?" where that panel is drawn; under that, the order "Why this order?" opens.
 */
export function ResultTiles({ detail, ship }: { detail: ShortageDetail; ship: InboundView }) {
  const board = useBoardAnswerHeld(keys.board('due_now'));
  const samePlan = board?.context.planId === detail.context.planId;
  const readyNow = samePlan ? board!.summary.dueNow.ready.orders : null;
  // Until the board first answers, the cell of the orders due now stands empty rather than missing, so that its answer
  // moves nothing under the table.
  const waiting = !useBoardAnsweredOnce();
  const lead = leadOf(detail);
  const pickShip = pickShipOf(detail);
  const decidedId = lead?.decided ? (lead.ship?.shipmentId ?? null) : null;
  const leadId = lead?.ship?.shipmentId ?? pickShip?.shipmentId ?? null;
  const leadShip =
    [lead?.ship ?? null, pickShip].find(
      (s): s is InboundView => !!s && s.whatItFrees.computed && s.shipmentId !== ship.shipmentId,
    ) ?? null;
  const tagOf = (s: InboundView) =>
    s.shipmentId === decidedId ? 'decided' : s.shipmentId === pickShip?.shipmentId ? 'pick' : null;
  const e = ship.whatItFrees;
  const { ref, wider } = useWider();
  // The run in Supply Chain Orchestrator further down the view, read with the panel's own key so the answer is shared:
  // the link down to it stands only where the panel itself is drawn.
  const scoShown = scoViewOf(useScoRun(detail.shortage.episodeId).data) !== 'off';
  // "Why this order?": the shipment whose order is open, kept with the shipment picked in the picture, so that picking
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
  const openOrder = openShip?.whatItFrees.lostOrders?.orders[0] ?? null;
  // The order opens under the table, below the fold on a short screen: once opened it is brought into view, and the
  // line of words under the table says which order it is. The focus stays on the button, which closes it again.
  const openId = openShip?.shipmentId ?? null;
  useEffect(() => {
    const el = openId ? document.getElementById(panelId) : null;
    if (!el || typeof el.scrollIntoView !== 'function') return;
    const still = window.matchMedia?.('(prefers-reduced-motion: reduce)').matches ?? false;
    el.scrollIntoView({ block: 'nearest', behavior: still ? 'auto' : 'smooth' });
  }, [openId, panelId]);
  // The other row's shipment is never the one picked in the picture (leadShip leaves it out), so it alone decides a
  // second row.
  const two = !!leadShip;
  const shownComputed = e.computed && e.ordersGained !== null && e.ordersLost !== null;
  if (!two && !shownComputed) return null;
  const rowProps = { detail, readyNow, waiting };
  // The orders named under their counts, again for under the table, where a narrow table has no room for them.
  const below = (two ? [leadShip!, ship] : [ship])
    .filter((s) => (s.whatItFrees.ordersLost ?? 0) > 0)
    .map((s) => ({ ship: s, one: oneLineOf(s) }));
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
                lead={leadShip!.shipmentId === leadId}
                ids={LEAD_IDS}
                showOne={showOneOf(leadShip!)}
              />
            ) : null}
            <Row
              {...rowProps}
              ship={ship}
              tag={tagOf(ship)}
              lead={two && ship.shipmentId === leadId}
              ids={SHOWN_IDS}
              showOne={showOneOf(ship)}
            />
          </tbody>
        </table>
      </div>
      {below.map(({ ship: s, one }) =>
        one ? (
          <Text
            key={s.shipmentId}
            size="sm"
            className="cmp-one-below"
            data-testid={`${s.shipmentId === ship.shipmentId ? SHOWN_IDS.allDates : LEAD_IDS.allDates}-one-below`}
          >
            {O.oneInViewBelow(s.whatItFrees.ordersLost!, one.line)}
          </Text>
        ) : null,
      )}
      <Text size="sm" className="sh-result-basis" data-testid="result-basis">
        {two
          ? A.BOTH_BASIS
          : P.resultBasis(
              quantityWithUnit(quantityOf(detail, ship), detail.shortage.partName),
              ship.supplierName,
            )}
        {/* In the line's own run of text, so the view gains no line where the line has room for it. */}
        {scoShown ? (
          <>
            {' '}
            <Anchor
              component="button"
              type="button"
              size="sm"
              fw={600}
              className="cmp-sco-jump"
              aria-label={SW.jumpName(two)}
              onClick={jumpToScoRun}
              data-testid="sco-jump"
            >
              {SW.JUMP}
              <IconArrowDown size={14} aria-hidden className="cmp-sco-jump-icon" />
            </Anchor>
          </>
        ) : null}
      </Text>
      <VisuallyHidden role="status" data-testid="show-one-said">
        {openOrder
          ? O.showOneHead(openOrder.customerName, openOrder.position, openOrder.committedShipDate)
          : null}
      </VisuallyHidden>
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
