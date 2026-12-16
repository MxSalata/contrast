import { Button, Text, VisuallyHidden } from '@mantine/core';
import { useMediaQuery } from '@mantine/hooks';
import { useQuery } from '@tanstack/react-query';
import { useCallback, useId, useLayoutEffect, useRef, useState, type CSSProperties } from 'react';
import { getBoard } from '@/api/client';
import { addDays, count, shortDate } from '@/api/format';
import type { BoardRow, BoardTab } from '@/api/types';
import * as W from '@/api/words';
import { Hint } from '@/kit/components/Hint';
import { Treemap, type Placed, type Room } from '@/kit/components/Treemap';
import { STATE_ICONS } from '@/panels/board/rows';
import { states, type CalendarResponse, type DayFilter } from './types';
import * as C from './words';

type State = (typeof states)[number];
type Shipment = CalendarResponse['shipments'][number];

/** A state's colours, as everywhere on the page. */
export const stateColour = (state: State): CSSProperties => ({
  color: `var(--kit-state-${state}-fg)`,
  background: `var(--kit-state-${state}-bg)`,
  borderColor: `var(--kit-state-${state}-bd)`,
});

/**
 * The orders due in a span of days, as "Show these in the table" lists them: the open ones of the span's tab and the
 * released ones, read whole and put back in queue order. The table reads them under the same key, so what the map
 * shows is what the table then shows, from one read.
 */
export const dayOrdersKey = (planId: string, dates: DayFilter) => ['calendar', 'orders', planId, dates];

export async function readDayOrders(
  planId: string,
  planningDate: string,
  dates: DayFilter,
): Promise<BoardRow[]> {
  const due: BoardTab =
    dates.from <= planningDate ? 'due_now' : dates.from <= addDays(planningDate, 7) ? 'next_7_days' : 'later';
  const items: BoardRow[] = [];
  for (const group of [due, 'released'] as BoardTab[]) {
    let cursor: string | undefined;
    do {
      const answer = await getBoard({ tab: group, limit: 500, cursor });
      if (answer.context.planId !== planId) throw new Error(C.PLAN_CHANGED);
      items.push(
        ...answer.items.filter((r) => r.committedShipDate >= dates.from && r.committedShipDate <= dates.to),
      );
      cursor = answer.page.nextCursor ?? undefined;
    } while (cursor);
  }
  return items.sort((a, b) => a.position - b.position);
}

/** Room a tile needs for the store's name and its baskets, and for the name alone. */
type Fit = 'both' | 'name' | 'none';
const fit = (room: Room): Fit =>
  room.width >= 64 && room.height >= 34 ? 'both' : room.width >= 34 && room.height >= 18 ? 'name' : 'none';
/**
 * A tall tile gives the store's name two lines before it is cut short, when each of its words fits a line whole; a word
 * is never broken across two lines.
 */
const NAME_CHARACTER = 7;
const nameLines = (room: Room, name: string) =>
  room.height >= 52 && name.split(' ').every((w) => w.length * NAME_CHARACTER <= room.width - 10) ? 2 : 1;
/**
 * A shipment's words on one line in a wide tile, or wrapped over up to three in a narrower, taller one; where they do not
 * fit, its figure of packs alone; and nothing but its colour and border only where not even that fits.
 */
type ShipmentFit = 'both' | 'figure' | 'none';
/** Roughly how wide a figure of the shipment's small type is, and the tile's border and padding beside it. */
const FIGURE_CHARACTER = 6.5;
const FIGURE_FRAME = 10;
export const shipmentFit = (room: Room, figure: string): ShipmentFit =>
  (room.width >= 150 && room.height >= 20) || (room.width >= 56 && room.height >= 50)
    ? 'both'
    : room.width >= figure.length * FIGURE_CHARACTER + FIGURE_FRAME && room.height >= 20
      ? 'figure'
      : 'none';

/** Roughly how wide a line of the map's small type is, to choose the heading's longest form that fits. */
const HEADING_CHARACTER = 6.8;
const longestThatFits = (forms: string[], width: number) =>
  forms.find((f) => f.length * HEADING_CHARACTER <= width - 8) ?? '';

const HEADING_HEIGHT = 20;
/** The state's icon, as the board's summary shows it, and the room it takes in a heading or a tile. */
const ICON = 12;
const ICON_ROOM = ICON + 2;
/** A tile too small for words still shows its state's icon where the icon fits whole. */
const iconFits = (room: Room) => room.width >= ICON_ROOM && room.height >= ICON_ROOM + 2;
/**
 * An order's tile is a button with a border and padding 12 px across: one with less room is not drawn as a button at
 * all, and the order is listed by name under the map instead.
 */
const TILE_MIN = 12;
const tileDrawn = (room: Room) => room.width >= TILE_MIN && room.height >= TILE_MIN;
/** A shipment's tile has a border 4 px across: one with less room than that and a pixel of colour is not drawn. */
const SHIPMENT_MIN = 6;
const shipmentDrawn = (room: Room) => room.width >= SHIPMENT_MIN && room.height >= SHIPMENT_MIN;

/**
 * A group's heading: its state's icon, then the longest of its forms that fits beside it, so even the narrowest group
 * says its state by more than its colour.
 */
export function StateHeading({ state, forms, width }: { state: State; forms: string[]; width: number }) {
  return (
    <span className="calendar-map-heading" data-state={state}>
      {STATE_ICONS[state](ICON)}
      <span>{longestThatFits(forms, width - ICON_ROOM)}</span>
    </span>
  );
}

/**
 * The orders due in the picked span as a map: one tile an order, its area in proportion to its baskets, its colour its
 * state's, grouped by state in the board's order with each group's name and figures over it, the larger orders first.
 * A tile opens that order's explanation, as the store's name does in the table.
 */
export function DayOrdersMap({
  planId,
  planningDate,
  dates,
  orders,
  onShowOrder,
}: {
  planId: string;
  planningDate: string;
  dates: DayFilter;
  /** The number of orders the calendar counts in the span, for the sentence that names the table. */
  orders: number;
  onShowOrder?: (orderId: string) => void;
}) {
  const query = useQuery({
    queryKey: dayOrdersKey(planId, dates),
    queryFn: () => readDayOrders(planId, planningDate, dates),
  });
  // More room on a tall screen, where the busiest days read better for it.
  const tall = useMediaQuery('(min-height: 1000px)', false);
  const height = tall ? 240 : 180;
  const alternative = useId();
  // The orders whose tile shows its store's name cut short, as each tile measures its own name once it is drawn.
  const [cut, setCut] = useState<ReadonlySet<string>>(() => new Set());
  const onCut = useCallback(
    (orderId: string, isCut: boolean) =>
      setCut((now) => {
        if (now.has(orderId) === isCut) return now;
        const next = new Set(now);
        if (isCut) next.add(orderId);
        else next.delete(orderId);
        return next;
      }),
    [],
  );
  if (query.isError)
    return (
      <div className="calendar-map-wait">
        <Text role="alert">{C.DAY_NOT_READ}</Text>
        <Button size="xs" variant="default" onClick={() => void query.refetch()}>
          {W.READ_AGAIN}
        </Button>
      </div>
    );
  if (!query.data)
    return (
      <Text role="status" className="calendar-map-wait" style={{ height }}>
        {C.READING_DAY}
      </Text>
    );
  const rows = query.data;
  if (!rows.length) return null;
  const twins = new Set(
    rows
      .filter((r, i) => rows.findIndex((o) => o.customerId === r.customerId) !== i)
      .map((r) => r.customerId),
  );
  const range = C.dayRange(shortDate(dates.from), shortDate(dates.to));
  const groups = states
    .map((s) => {
      const items = rows
        .filter((r) => r.state === s)
        .sort((a, b) => b.remainingBaskets - a.remainingBaskets || a.position - b.position);
      const baskets = items.reduce((n, r) => n + r.remainingBaskets, 0);
      const word = W.STATE_WORDS[s];
      return {
        key: s,
        name: C.stateLine(word, items.length, baskets),
        heading: (width: number) => (
          <StateHeading
            state={s}
            forms={[
              C.stateLine(word, items.length, baskets),
              C.stateFigure(word, items.length),
              count(items.length),
            ]}
            width={width}
          />
        ),
        items,
      };
    })
    .filter((g) => g.items.length);
  return (
    <div className="calendar-map" aria-live="off">
      <VisuallyHidden id={alternative}>{C.dayMapAlternative(orders)}</VisuallyHidden>
      <Treemap
        label={C.dayMapLabel(range)}
        describedBy={alternative}
        testId="day-orders-map"
        groups={groups}
        value={(r) => r.remainingBaskets}
        itemKey={(r) => r.orderId}
        height={height}
        headingHeight={HEADING_HEIGHT}
        drawn={(_, room) => tileDrawn(room)}
        tile={(r, room) => (
          <OrderTile
            row={r}
            twin={twins.has(r.customerId)}
            fit={fit(room)}
            icon={iconFits(room)}
            lines={nameLines(room, r.customerName)}
            room={room}
            cutShort={cut.has(r.orderId)}
            onCut={onCut}
            onShowOrder={onShowOrder}
          />
        )}
        after={(placed) => (
          <NamedBelow
            placed={placed.filter((p) => !p.drawn || fit(p.room) === 'none' || cut.has(p.item.orderId))}
            twins={twins}
            onShowOrder={onShowOrder}
          />
        )}
      />
      <Text size="sm" className="calendar-map-key">
        {C.TILE_SIZE_BASKETS}
      </Text>
    </div>
  );
}

/**
 * The orders whose tiles are too small for their stores' names, or too small to draw at all, listed by name under the
 * map in the map's order: each opens that order's explanation, as its tile does.
 */
function NamedBelow({
  placed,
  twins,
  onShowOrder,
}: {
  placed: readonly Placed<BoardRow>[];
  twins: ReadonlySet<string>;
  onShowOrder?: (orderId: string) => void;
}) {
  const heading = useId();
  if (!placed.length) return null;
  return (
    <div className="calendar-named" role="group" aria-labelledby={heading}>
      <Text size="sm" span id={heading}>
        {C.NAMED_BELOW}
      </Text>
      {placed.map(({ item: row, drawn }) => (
        // An order not drawn in the map has its mark here, so its explanation's window gives the focus back to this
        // button when it closes; a drawn tile keeps the mark, and the focus goes back to it.
        <span
          key={row.orderId}
          data-order-id={drawn ? undefined : row.orderId}
          className="calendar-named-cell"
        >
          <button
            type="button"
            className="calendar-named-order"
            data-state={row.state}
            data-testid={`why-not-named-${row.position}`}
            style={stateColour(row.state)}
            aria-label={C.orderTile(
              row.customerName,
              twins.has(row.customerId) ? row.position : null,
              row.remainingBaskets,
              W.STATE_IN_SENTENCE[row.state],
            )}
            onClick={() => onShowOrder?.(row.orderId)}
          >
            {STATE_ICONS[row.state](ICON)}
            <span>
              {C.namedOrder(
                row.customerName,
                twins.has(row.customerId) ? row.position : null,
                row.remainingBaskets,
              )}
            </span>
          </button>
        </span>
      ))}
    </div>
  );
}

function OrderTile({
  row,
  twin,
  fit,
  icon,
  lines,
  room,
  cutShort,
  onCut,
  onShowOrder,
}: {
  row: BoardRow;
  twin: boolean;
  fit: Fit;
  /**
   * Whether the store's name would show cut short here: the tile then shows its state's icon in place of a cut name,
   * and the order is listed by its full name under the map.
   */
  cutShort: boolean;
  /** Whether the state's icon fits, shown when no words do. */
  icon: boolean;
  lines: number;
  room: Room;
  /** Told whether the store's name shows whole in the tile, once it is drawn and whenever its room changes. */
  onCut?: (orderId: string, cut: boolean) => void;
  onShowOrder?: (orderId: string) => void;
}) {
  const name = useRef<HTMLSpanElement>(null);
  useLayoutEffect(() => {
    const measure = () => {
      const el = name.current;
      const tile = el?.parentElement;
      if (!el || !tile || fit === 'none') return onCut?.(row.orderId, false);
      // Cut short: more lines than are shown, a word wider than the tile, or a line below the tile's foot.
      const below = el.getBoundingClientRect().bottom - tile.getBoundingClientRect().bottom;
      onCut?.(
        row.orderId,
        el.scrollHeight > el.clientHeight + 1 || el.scrollWidth > el.clientWidth + 1 || below > 0.5,
      );
    };
    measure();
    // The page's own type may arrive after the first measure, and change how much of the name fits.
    void document.fonts?.ready.then(measure);
  }, [row.orderId, row.customerName, fit, lines, room.width, room.height, onCut]);
  return (
    // The order's own mark, as its row in the table has: the explanation's window points at the tile, and gives the
    // focus back to its button when it closes.
    <span data-order-id={row.orderId} className="calendar-tile-cell">
      <Hint
        label={C.orderHint(row.customerName, row.position, row.remainingBaskets, W.STATE_WORDS[row.state])}
        describes={false}
      >
        <button
          type="button"
          className="calendar-tile"
          data-state={row.state}
          data-fit={fit}
          data-cut={cutShort ? '' : undefined}
          data-testid={`why-not-tile-${row.position}`}
          style={stateColour(row.state)}
          aria-label={C.orderTile(
            row.customerName,
            twin ? row.position : null,
            row.remainingBaskets,
            W.STATE_IN_SENTENCE[row.state],
          )}
          onClick={() => onShowOrder?.(row.orderId)}
        >
          <span ref={name} className="calendar-tile-name" style={{ WebkitLineClamp: lines }}>
            {row.customerName}
          </span>
          <span className="calendar-tile-size">{C.baskets(row.remainingBaskets)}</span>
          {(fit === 'none' || cutShort) && icon ? STATE_ICONS[row.state](ICON) : null}
        </button>
      </Hint>
    </span>
  );
}

/**
 * The undelivered shipments of the ingredients the picked span's orders wait for. Of one ingredient, their packs can
 * be compared: they are a map, each tile's area in proportion to its packs. Of several, they cannot: they stay equal
 * cards, under each ingredient's name.
 */
export function ShipmentsMap({
  shipments,
  parts,
  labelledBy,
}: {
  shipments: readonly Shipment[];
  /** The ingredients the span's orders wait for, in the calendar's order. */
  parts: readonly { partId: string; partName: string }[];
  labelledBy: string;
}) {
  const carried = parts.filter((p) => shipments.some((s) => s.lines.some((l) => l.partId === p.partId)));
  const linesOf = (s: Shipment, partId: string) => s.lines.filter((l) => l.partId === partId);
  if (carried.length === 1) {
    const partId = carried[0].partId;
    const packs = (s: Shipment) => linesOf(s, partId).reduce((n, l) => n + l.quantity, 0);
    return (
      <div className="calendar-map" aria-live="off">
        <Treemap
          labelledBy={labelledBy}
          testId="day-shipments-map"
          groups={[{ key: partId, items: shipments }]}
          value={packs}
          itemKey={(s) => s.shipmentId}
          height={90}
          drawn={(_, room) => shipmentDrawn(room)}
          tile={(s, room) => (
            <ShipmentTile shipment={s} lines={linesOf(s, partId)} fit={shipmentFit(room, count(packs(s)))} />
          )}
          after={(placed) =>
            placed.some((p) => !p.drawn) ? (
              <div className="calendar-named">
                <Text size="sm" span>
                  {C.NOT_IN_MAP}
                </Text>
                {placed
                  .filter((p) => !p.drawn)
                  .map(({ item: s }) => (
                    <ShipmentTile key={s.shipmentId} shipment={s} lines={linesOf(s, partId)} />
                  ))}
              </div>
            ) : null
          }
        />
        <Text size="sm" className="calendar-map-key">
          {C.TILE_SIZE_PACKS}
        </Text>
      </div>
    );
  }
  return (
    <div role="group" aria-labelledby={labelledBy}>
      {carried.map((p) => (
        <div key={p.partId} role="group" aria-label={p.partName} className="calendar-shipment-group">
          <Text size="xs" fw={600} aria-hidden="true">
            {p.partName}
          </Text>
          {shipments
            .filter((s) => linesOf(s, p.partId).length)
            .map((s) => (
              <ShipmentTile key={s.shipmentId} shipment={s} lines={linesOf(s, p.partId)} />
            ))}
        </div>
      ))}
    </div>
  );
}

function ShipmentTile({
  shipment: s,
  lines,
  fit,
}: {
  shipment: Shipment;
  lines: Shipment['lines'];
  /** Drawn as a map's tile when given: words where they fit, else its figure of packs; else as a card of its words' size. */
  fit?: ShipmentFit;
}) {
  const words = C.lines(lines);
  const figure = count(lines.reduce((n, l) => n + l.quantity, 0));
  const promisedDate = s.committed ? shortDate(s.committed) : null;
  const late = C.shipmentLate(s.pastCommitted, s.pastEta);
  return (
    <Hint
      label={C.shipmentTileHint(s.supplierName, words, promisedDate, s.eta ? shortDate(s.eta) : null, late)}
      describes={false}
    >
      <span
        role="img"
        aria-label={C.shipmentTile(s.supplierName, words, promisedDate, late)}
        className="calendar-shipment"
        data-tile={fit ? '' : undefined}
        data-fit={fit}
        data-late={s.pastEta || (!s.eta && s.pastCommitted)}
        style={s.carriesShortPart ? stateColour('short') : undefined}
      >
        {fit === 'figure' ? figure : words}
      </span>
    </Hint>
  );
}
