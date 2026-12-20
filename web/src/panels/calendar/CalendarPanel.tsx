import { Button, Group, NativeSelect, Paper, Text, Title, VisuallyHidden } from '@mantine/core';
import { useMediaQuery } from '@mantine/hooks';
import { useQuery, useQueryClient } from '@tanstack/react-query';
import { useEffect, useId, useRef, useState, type ReactNode } from 'react';
import { getCalendar } from '@/api/client';
import { count, dayMonth, shortDate } from '@/api/format';
import { useHeldLine } from '@/api/ownChange';
import type { BoardTab } from '@/api/types';
import { Hint } from '@/kit/components/Hint';
import { ReadAgain } from '@/panels/ReadAgain';
import * as W from '@/api/words';
import { DayOrdersMap, ShipmentsMap, stateColour as colour } from './DayMap';
import { states, type CalendarResponse, type DayFilter } from './types';
import * as C from './words';
import './calendar.css';

export type { DayFilter } from './types';

/** A phone's width, as the calendar's strip of days reads it. */
const PHONE_WIDTH = '(max-width: 36em)';
/** How long a press of the board's Calendar switch waits for the calendar it asked for: its first read on a cold start. */
const ASK_MS = 60_000;
/** When the board's Calendar switch was last turned on, until the calendar it asked for is drawn. */
let askedAt: number | null = null;

/**
 * The board's Calendar switch turned on: once the calendar is drawn, its heading is brought into view and takes the
 * focus on a phone, where the calendar starts far below the switch, and wherever it is not whole in the window. A
 * calendar drawn again for another reason (a tab, an ingredient, the board read again) moves nothing.
 */
export function askToSeeCalendar() {
  askedAt = Date.now();
}

/** Whether a press of the switch is waiting for this calendar; the press is answered once. */
function takeAsk(): boolean {
  const asked = askedAt !== null && Date.now() - askedAt < ASK_MS;
  askedAt = null;
  return asked;
}

export function CalendarPanel({
  planId,
  tab,
  onShow,
  onShowOrder,
  loading,
}: {
  planId: string;
  tab: BoardTab;
  onShow: (dates: DayFilter) => void;
  /** A tile of the picked day's map pressed: that order's explanation opens, as its store's name opens it. */
  onShowOrder?: (orderId: string) => void;
  /** What stands in the calendar's place until its first answer: the board's own frame, so nothing below it moves. */
  loading?: ReactNode;
}) {
  // Until the reader picks one, the ingredient is the first short one: the first answer names it.
  const [chosen, setPart] = useState<string | null>(null);
  const part = chosen ?? '';
  const client = useQueryClient();
  const key = ['calendar', planId, part];
  const held = useHeldLine(key);
  const query = useQuery({
    queryKey: key,
    queryFn: () => getCalendar(planId, part || undefined),
    refetchOnMount: 'always',
  });
  if (chosen === null && query.data) setPart(query.data.shortParts[0]?.partId ?? '');
  if (held)
    return (
      <>
        <Text role="status">{held}</Text>
        <ReadAgain readKey={key} />
      </>
    );
  if (query.isError)
    return (
      <>
        <Text role="alert">{C.NOT_READ}</Text>
        <Button
          onClick={() => {
            void client.invalidateQueries({ queryKey: ['board'] });
            void query.refetch();
          }}
        >
          {W.READ_AGAIN}
        </Button>
      </>
    );
  if (!query.data || chosen === null) return loading ?? <Text role="status">{C.LOADING}</Text>;
  return (
    <CalendarView
      data={query.data}
      tab={tab}
      part={part}
      onPart={setPart}
      onShow={onShow}
      orderMap
      onShowOrder={onShowOrder}
    />
  );
}

export function CalendarView({
  data,
  tab,
  part,
  onPart,
  onShow,
  orderMap = false,
  onShowOrder,
}: {
  data: CalendarResponse;
  tab: BoardTab;
  part: string;
  onPart: (part: string) => void;
  onShow: (dates: DayFilter) => void;
  /** The picked day's orders drawn as a map, read from the board (with the page's store of answers around it). */
  orderMap?: boolean;
  onShowOrder?: (orderId: string) => void;
}) {
  const [picked, setPicked] = useState<string | null>(null);
  const shipmentsHeading = useId();
  const headingId = useId();
  const heading = useRef<HTMLHeadingElement>(null);
  // Drawn after a press of the switch: the heading is brought into view and focused on a phone's width, where the
  // calendar stands below the board's boxes and tabs (and the parts of the page still being read above it can push it
  // further down), and on any width when it is out of the window.
  useEffect(() => {
    const h = heading.current;
    if (!takeAsk() || !h) return;
    // The page's sticky header covers the window's top: the room it leaves is the page's own scroll padding.
    const covered = parseFloat(getComputedStyle(document.documentElement).scrollPaddingTop) || 0;
    const box = h.getBoundingClientRect();
    const narrow = !!window.matchMedia?.(PHONE_WIDTH).matches;
    if (!narrow && box.top >= covered && box.bottom <= window.innerHeight) return;
    h.scrollIntoView?.({ block: 'start' });
    h.focus({ preventScroll: true });
  }, []);
  // A phone or a tablet: no keyboard to name, and a day is tapped.
  const touch = useMediaQuery('(hover: none) and (pointer: coarse)', false);
  // One tab stop for the whole strip: the day last focused, or today; left and right move between the days.
  const [focused, setFocused] = useState<number | null>(null);
  const buttons = useRef<(HTMLButtonElement | null)[]>([]);
  const cardRef = useRef<HTMLDivElement>(null);
  // A picked day's card opens under the picture: it is brought into view, so the pick is seen to do something.
  useEffect(() => {
    if (picked) cardRef.current?.scrollIntoView?.({ block: 'nearest' });
  }, [picked]);
  const columns = [
    ...data.days.map((d) => ({ ...d, from: d.date, to: d.date, label: dayMonth(d.date), beyond: false })),
    ...(data.beyond
      ? [
          {
            ...data.beyond,
            date: data.beyond.from,
            overdue: false,
            today: false,
            dueGroup: 'later' as const,
            label: C.BEYOND_WINDOW,
            beyond: true,
          },
        ]
      : []),
  ];
  const selected = columns.find((d) => d.date === picked);
  // The board's tab's days: the calendar draws the whole window, and marks the days the tab counts.
  const inTab = (d: (typeof columns)[number]) =>
    tab === 'released'
      ? d.counts.released.orders > 0
      : tab === 'due_now'
        ? d.overdue || d.today
        : d.dueGroup === tab;
  const tabColumns = columns.filter(inTab);
  // The bars are scaled to the busiest day in the window; the orders beyond it are given as figures, not a bar.
  const peak = Math.max(1, ...data.days.map((d) => d.orders));
  // A tab's first day comes to the strip's start (Due now: its first overdue day). When the calendar opens, the
  // planning date's column, marked Today, is whole in view: on a phone it comes to the start (the overdue days are a
  // scroll to the left), and on a computer only when the tab's first day would leave it out of view.
  const phone = useMediaQuery(PHONE_WIDTH, false, { getInitialValueInEffect: false });
  const shownTab = useRef<BoardTab | null>(null);
  useEffect(() => {
    const opening = shownTab.current === null;
    if (!opening && shownTab.current === tab) return;
    shownTab.current = tab;
    // Only the strip of days scrolls: the page itself stays where it is, so the tabs and the switch stay in view. The
    // day's whole column comes to the start, with the line that marks today at its edge.
    const bring = (index: number) => {
      const b = buttons.current[index]?.closest('.calendar-column');
      const s = b?.closest('.calendar-scroll');
      if (b && s) s.scrollLeft += b.getBoundingClientRect().left - s.getBoundingClientRect().left;
    };
    bring(
      tab === 'released'
        ? data.days.findIndex((d) => d.counts.released.orders > 0)
        : data.days.findIndex((d) => (tab === 'due_now' ? d.overdue || d.today : d.dueGroup === tab)),
    );
    if (!opening) return;
    const today = data.days.findIndex((d) => d.today);
    const b = buttons.current[today]?.closest('.calendar-column')?.getBoundingClientRect();
    const s = buttons.current[today]?.closest('.calendar-scroll')?.getBoundingClientRect();
    if (b && s && (phone || b.left < s.left - 1 || b.right > s.right + 1)) bring(today);
  }, [tab, data, phone]);
  const shipments = data.shipments.filter((s) => !part || s.carriesPart);
  const shipmentList = (
    items: CalendarResponse['shipments'],
    text: (s: CalendarResponse['shipments'][number]) => string = (s) => C.packs(s.packs),
    focusable = true,
  ) =>
    items.map((s) => (
      <Hint
        key={s.shipmentId}
        focusable={focusable}
        label={C.shipmentHint(s.supplierName, s.lines, s.day ? shortDate(s.day) : null)}
      >
        <span
          className="calendar-shipment"
          data-late={s.pastEta || (!s.eta && s.pastCommitted)}
          style={s.carriesShortPart ? colour('short') : undefined}
        >
          {text(s)}
        </span>
      </Hint>
    ));
  return (
    <section aria-labelledby={headingId} className="calendar">
      {/* The heading, its count and the ingredient's list on one row, so the days come higher on the screen. */}
      <Group justify="space-between" my={6} className="calendar-head">
        <Group gap="xs" align="baseline">
          <Title order={3} id={headingId} ref={heading} tabIndex={-1} className="calendar-heading">
            {C.CALENDAR_LABEL}
          </Title>
          <Text>{C.openOrders(data.totals.orders, data.totals.baskets)}</Text>
        </Group>
        <NativeSelect
          className="calendar-part"
          label={C.INGREDIENT}
          value={part}
          onChange={(e) => onPart(e.currentTarget.value)}
          data={[
            { value: '', label: C.ALL_INGREDIENTS },
            ...Array.from(
              new Map(
                [...data.shortParts, ...data.shipments.flatMap((s) => s.lines)].map((p) => [
                  p.partId,
                  { value: p.partId, label: p.partName },
                ]),
              ).values(),
            ),
          ]}
        />
      </Group>
      {data.part && <Text>{C.partLine(data.part)}</Text>}
      <Group gap="sm">
        {states.map((s) => (
          <span key={s} style={colour(s)} className="calendar-legend">
            {W.STATE_WORDS[s]}
          </span>
        ))}
      </Group>
      {data.totals.orders === 0 && <Text>{C.NO_OPEN_ORDERS}</Text>}
      <Text size="sm" mt={4}>
        {C.SHIPMENTS_BY_DATE}.
      </Text>
      {/* Each mark of the lane above the days, drawn as it is there, beside its words. */}
      <div className="calendar-mark-key" data-testid="calendar-mark-key">
        <span>{C.MARKS_ABOVE}</span>
        <span className="calendar-key">
          <span className="calendar-shipment calendar-key-sample" aria-hidden="true" />
          {C.MARK_SHIPMENT}
        </span>
        <span className="calendar-key">
          <span
            className="calendar-shipment calendar-key-sample"
            style={colour('short')}
            aria-hidden="true"
          />
          {C.MARK_SHORT}
        </span>
        <span className="calendar-key">
          <span className="calendar-shipment calendar-key-sample" data-late="true" aria-hidden="true" />
          {C.MARK_LATE}
        </span>
        {tabColumns.length > 0 && (
          <span className="calendar-key" data-testid="calendar-key-tab">
            <span className="calendar-key-sample calendar-key-tab" aria-hidden="true" />
            {C.MARK_TAB}
          </span>
        )}
      </div>
      {shipments.some((s) => s.beforeWindow || !s.day) && (
        <div>
          {C.EARLIER_ARRIVALS}{' '}
          {shipmentList(
            shipments.filter((s) => s.beforeWindow || !s.day),
            (s) => C.lines(s.lines),
          )}
        </div>
      )}
      <div className="calendar-scroll">
        <div className="calendar-columns">
          {columns.map((d, i) => {
            const arriving = shipments.filter((s) => s.day && s.day >= d.from && (d.beyond || s.day <= d.to));
            return (
              <div
                key={d.date}
                className="calendar-column"
                data-overdue={d.overdue}
                data-today={d.today}
                data-beyond={d.beyond}
                data-in-tab={inTab(d)}
              >
                <div className="calendar-mark" aria-hidden="true">
                  {d.today ? C.TODAY : d.overdue && !columns[i - 1]?.overdue ? W.OVERDUE : ''}
                </div>
                <div className="calendar-arrivals">
                  {/* The lane's marks are not tab stops: the day's name and its card say what arrives. */}
                  {shipmentList(arriving, undefined, false)}
                </div>
                <button
                  ref={(el) => {
                    buttons.current[i] = el;
                  }}
                  type="button"
                  className="calendar-day"
                  tabIndex={
                    i ===
                    (focused ??
                      Math.max(
                        0,
                        columns.findIndex((c) => c.today),
                      ))
                      ? 0
                      : -1
                  }
                  onFocus={() => setFocused(i)}
                  aria-label={C.dayLabel(
                    C.dayRange(shortDate(d.from), shortDate(d.to)),
                    d.orders,
                    d.today,
                    d.overdue,
                    arriving.length,
                  )}
                  aria-pressed={picked === d.date}
                  onClick={() => setPicked(d.date)}
                  onKeyDown={(e) => {
                    const next =
                      e.key === 'Home'
                        ? columns.findIndex((c) => c.today)
                        : e.key === 'ArrowLeft'
                          ? Math.max(0, i - 1)
                          : e.key === 'ArrowRight'
                            ? Math.min(columns.length - 1, i + 1)
                            : -1;
                    if (next >= 0) {
                      e.preventDefault();
                      buttons.current[next]?.focus();
                    }
                  }}
                >
                  {d.beyond ? (
                    <span className="calendar-beyond">
                      <span>{d.label}</span>
                      <strong>{C.orders(d.orders)}</strong>
                      {states
                        .filter((s) => d.counts[s].orders > 0)
                        .map((s) => (
                          <span key={s}>{C.stateFigure(W.STATE_WORDS[s], d.counts[s].orders)}</span>
                        ))}
                    </span>
                  ) : (
                    <>
                      {/* The day's count stands on top of its bar, and its date under it on one line. */}
                      <span className="calendar-bars" aria-hidden="true">
                        {states.map((s) => (
                          <span
                            key={s}
                            data-state={s}
                            style={{ ...colour(s), height: `${(d.counts[s].orders / peak) * 140}px` }}
                          />
                        ))}
                        <strong className="calendar-count">{d.orders}</strong>
                      </span>
                      <span className="calendar-date">{d.label}</span>
                    </>
                  )}
                  {part && d.beyond && <span>{C.waiting(d.withPart?.orders ?? 0)}</span>}
                  {/* With an ingredient chosen, a ringed figure under the date: how many of the day's orders wait for
                      it; none where none do. */}
                  {part && !d.beyond && (
                    <span className="calendar-waiting" data-testid="calendar-waiting">
                      {d.withPart?.orders ? <span>{count(d.withPart.orders)}</span> : null}
                    </span>
                  )}
                </button>
              </div>
            );
          })}
        </div>
      </div>
      {shipments.some((s) => s.day && s.day > data.window.to) && !data.beyond && (
        <div>
          {C.after(shortDate(data.window.to))}{' '}
          {shipmentList(
            shipments.filter((s) => s.day && s.day > data.window.to),
            (s) => C.lines(s.lines),
          )}
        </div>
      )}
      {tabColumns.length > 0 && (
        <Text size="sm" data-testid="calendar-tab-days">
          {C.tabDays(
            W.TAB_WORDS[tab],
            C.dayRange(shortDate(tabColumns[0].from), shortDate(tabColumns[tabColumns.length - 1].to)),
          )}
        </Text>
      )}
      <Text size="sm">{C.COLUMN_KEY}</Text>
      <Text size="sm">{touch ? C.TAP_A_DAY : C.KEYS}</Text>
      {selected && (
        <Paper
          ref={cardRef}
          withBorder
          p="sm"
          my="sm"
          role="region"
          aria-label={C.DAY_YOU_PICKED}
          aria-live="polite"
        >
          <Text fw={600}>{C.dayPicked(C.dayRange(shortDate(selected.from), shortDate(selected.to)))}</Text>
          <Text>{C.ordersAndBaskets(selected.orders, selected.baskets)}</Text>
          {states.map((s) => (
            <Text key={s}>
              {C.stateLine(W.STATE_WORDS[s], selected.counts[s].orders, selected.counts[s].baskets)}
            </Text>
          ))}
          {selected.blockers.map((b) => (
            <Text key={b.partId}>{C.waitFirst(b.orders, b.partName)}</Text>
          ))}
          {orderMap && selected.orders > 0 && (
            <DayOrdersMap
              key={selected.date}
              planId={data.context.planId}
              planningDate={data.planningDate}
              dates={{ from: selected.from, to: selected.to }}
              orders={selected.orders}
              onShowOrder={onShowOrder}
            />
          )}
          <Button mt="sm" onClick={() => onShow({ from: selected.from, to: selected.to })}>
            {C.showThese(selected.orders)}
          </Button>
          <Text size="sm" mt="sm" id={shipmentsHeading}>
            {C.SHIPMENTS_BY_DAY}
          </Text>
          {/* Each shipment gives only what it carries of the ingredients the day's orders wait for. */}
          <ShipmentsMap
            labelledBy={shipmentsHeading}
            parts={selected.blockers}
            shipments={data.shipments.filter(
              (s) =>
                s.day &&
                s.day <= selected.to &&
                s.lines.some((l) => selected.blockers.some((b) => b.partId === l.partId)),
            )}
          />
        </Paper>
      )}
      <details className="calendar-stores">
        <summary>{C.BY_STORE}</summary>
        <div className="calendar-scroll">
          <table>
            <caption>{C.STORES_CAPTION}</caption>
            <thead>
              <tr>
                <th scope="col">{C.STORE}</th>
                {columns.map((d) => (
                  <th scope="col" key={d.date}>
                    {d.label}
                  </th>
                ))}
              </tr>
            </thead>
            <tbody>
              {data.stores.map((store) => (
                <tr key={store.customerId}>
                  <th scope="row">{store.customerName}</th>
                  {columns.map((d) => {
                    const cell = d.beyond ? store.beyond : store.days.find((c) => c.date === d.date);
                    return (
                      <td key={d.date} style={cell ? colour(cell.worstState) : undefined}>
                        {cell ? (
                          <Hint
                            focusable={false}
                            label={C.storeHint(cell.orders, W.STATE_WORDS[cell.worstState])}
                          >
                            <span>{cell.orders}</span>
                          </Hint>
                        ) : (
                          ''
                        )}
                      </td>
                    );
                  })}
                </tr>
              ))}
            </tbody>
          </table>
        </div>
      </details>
      <VisuallyHidden>
        <table>
          <caption>{C.DAYS_CAPTION}</caption>
          <thead>
            <tr>
              <th scope="col">{C.DAY}</th>
              <th scope="col">{C.ORDERS}</th>
              <th scope="col">{C.BASKETS}</th>
              {states.map((s) => (
                <th key={s} scope="col">
                  {C.stateOrders(W.STATE_WORDS[s])}
                </th>
              ))}
              {part && <th scope="col">{C.WAITING_COLUMN}</th>}
            </tr>
          </thead>
          <tbody>
            {columns.map((d) => (
              <tr key={d.date}>
                <th scope="row">
                  {C.dayRange(shortDate(d.from), shortDate(d.to))}
                  {C.dayWhen(d.today, d.overdue)}
                </th>
                <td>{d.orders}</td>
                <td>{d.baskets}</td>
                {states.map((s) => (
                  <td key={s}>{d.counts[s].orders}</td>
                ))}
                {part && <td>{d.withPart?.orders ?? 0}</td>}
              </tr>
            ))}
          </tbody>
        </table>
      </VisuallyHidden>
    </section>
  );
}
