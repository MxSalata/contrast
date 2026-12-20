// "All 9": beside "Show me one", a text button that opens every ready order the shipment would make short, as the
// shortage's own answer lists them, in ship-date order: store, place in the queue, ship date, baskets, what each lacks
// once the shipment is in, and the order's id. Above the list one sentence gives the span of their ship dates and
// whether any is due now; under it, one button copies the list as text. The button stands in the table's cell; the list
// opens under the table, in the block that holds it, so the table keeps its height. Above the list, two lines say when
// the cost bites: the day the first of them ships, and the deliveries of the ingredient they lack that the calendar
// expects before that day (expected, not stock), read once when the list is first opened.
import { Anchor, Button, Group, Text, Textarea } from '@mantine/core';
import { IconChevronDown, IconCopy } from '@tabler/icons-react';
import { useQuery } from '@tanstack/react-query';
import { useEffect, useId, useRef, useState } from 'react';
import { createPortal } from 'react-dom';
import { copyText } from '@/api-docs/copy';
import { getCalendar } from '@/api/client';
import { count } from '@/api/format';
import type { InboundView, ShortageDetail } from '@/api/types';
import * as L from './allLostWords';
import { listDate } from './OrderListView';
import { controlShipment } from './packsWords';
import './allLost.css';

/**
 * The orders a shipment would make short, where the answer lists every one of them: none where it makes none short or
 * where its list is cut at the answer's limit (then "All" would not be true).
 */
export function allLostOf(ship: InboundView) {
  const list = ship.whatItFrees.lostOrders;
  if (!list || list.total === 0 || list.more > 0 || list.orders.length !== list.total) return null;
  return list.orders;
}

/**
 * The box around the list's table: it scrolls sideways only where the table is wider than the column (a narrow phone),
 * and only then is it a stop for the keys, with a name, so that it can be scrolled without a pointer.
 */
function useWider(on: boolean) {
  const ref = useRef<HTMLDivElement>(null);
  const [wider, setWider] = useState(false);
  useEffect(() => {
    const el = ref.current;
    if (!on || !el || typeof ResizeObserver === 'undefined') return;
    const check = () => setWider(el.scrollWidth > el.clientWidth + 1);
    const watch = new ResizeObserver(check);
    watch.observe(el);
    if (el.firstElementChild) watch.observe(el.firstElementChild);
    check();
    return () => watch.disconnect();
  }, [on]);
  return { ref, wider };
}

export function AllLost({ detail, ship }: { detail: ShortageDetail; ship: InboundView }) {
  const listId = useId();
  const buttonRef = useRef<HTMLButtonElement>(null);
  const [open, setOpen] = useState(false);
  // Where the list opens: the block that holds the table, found from the button once it is pressed.
  const [home, setHome] = useState<Element | null>(null);
  const [copied, setCopied] = useState<{ text: string; taken: boolean } | null>(null);
  const areaRef = useRef<HTMLTextAreaElement>(null);
  const { ref: wrapRef, wider } = useWider(open);
  const orders = allLostOf(ship);
  const shipment = controlShipment(detail, ship);
  const planningDate = detail.context.planningDate;
  const text = orders ? L.allLostText({ shipment, orders, planningDate }) : '';
  const shown = copied && copied.text === text ? copied : null;
  // The deliveries of the ingredient the orders lack: the calendar's answer for that ingredient, the same read the
  // calendar makes, asked once the list is opened. Until it answers, or where it cannot be read, the first line stands
  // alone.
  const part = orders ? L.lackedPart(orders) : null;
  const planId = detail.context.planId;
  const calendar = useQuery({
    queryKey: ['calendar', planId, part?.partId ?? ''],
    queryFn: () => getCalendar(planId, part!.partId),
    enabled: open && !!part,
    retry: false,
  });
  useEffect(() => {
    if (!shown || shown.taken) return;
    areaRef.current?.focus();
    areaRef.current?.select();
  }, [shown]);
  if (!orders) return null;
  const caption = L.allLostCaption(shipment);
  const firstDate = L.byShipDate(orders)[0]?.committedShipDate;
  const before =
    part && firstDate && calendar.data
      ? L.expectedBefore(calendar.data.shipments, part.partId, firstDate)
      : null;
  const H = L.ALL_LOST_HEADS;
  const list = (
    <div id={listId} className="all-lost" role="region" aria-label={caption} data-testid="all-lost">
      <Text size="sm" fw={600} data-testid="all-lost-first">
        {L.firstShipsLine(orders, planningDate)}
      </Text>
      {before && part ? (
        <Text size="sm" data-testid="all-lost-before">
          {L.beforeThenLine(before, part.partName)}
        </Text>
      ) : null}
      <Text size="sm" fw={600} data-testid="all-lost-span">
        {L.allLostSpan(orders, planningDate)}
      </Text>
      <div
        ref={wrapRef}
        className="all-lost-wrap"
        tabIndex={wider ? 0 : undefined}
        role={wider ? 'region' : undefined}
        aria-label={wider ? L.ALL_LOST_BOX : undefined}
      >
        <table className="all-lost-table" data-testid="all-lost-table">
          <caption className="all-lost-caption">{caption}</caption>
          <thead>
            <tr>
              <th scope="col">{H.store}</th>
              <th scope="col" className="all-lost-num">
                {H.position}
              </th>
              <th scope="col">{H.ships}</th>
              <th scope="col" className="all-lost-num">
                {H.baskets}
              </th>
              <th scope="col">{H.shortOf}</th>
              <th scope="col">{H.orderId}</th>
            </tr>
          </thead>
          <tbody>
            {L.byShipDate(orders).map((o) => (
              <tr key={o.orderId} data-testid={`all-lost-${o.position}`}>
                <th scope="row" className="all-lost-store">
                  {o.customerName}
                </th>
                <td className="all-lost-num">{count(o.position)}</td>
                <td className="all-lost-date">{listDate(o.committedShipDate, planningDate)}</td>
                <td className="all-lost-num">{count(o.remainingBaskets)}</td>
                <td>{L.lacksOf(o)}</td>
                <td className="all-lost-id">{L.shortOrderId(o.orderId)}</td>
              </tr>
            ))}
          </tbody>
        </table>
      </div>
      <Group gap="sm" wrap="wrap" align="center">
        <Button
          size="xs"
          variant="default"
          leftSection={<IconCopy size={14} aria-hidden />}
          onClick={() => void copyText(text).then((taken) => setCopied({ text, taken }))}
          data-testid="all-lost-copy"
        >
          {L.COPY_LIST}
        </Button>
        <Text size="sm" role="status" data-testid="all-lost-status">
          {shown ? (shown.taken ? L.LIST_COPIED : L.LIST_COPY_REFUSED) : ''}
        </Text>
      </Group>
      {shown && !shown.taken ? (
        <Textarea
          ref={areaRef}
          readOnly
          value={text}
          autosize
          minRows={3}
          maxRows={8}
          aria-label={L.LIST_TEXT_LABEL}
          className="all-lost-text"
          data-testid="all-lost-text"
        />
      ) : null}
    </div>
  );
  return (
    <>
      <span className="all-lost-gap"> </span>
      <Anchor
        ref={buttonRef}
        component="button"
        type="button"
        size="sm"
        fw={600}
        className="sh-inline-button all-lost-open"
        aria-expanded={open}
        aria-controls={listId}
        aria-label={L.allLostName(orders.length)}
        onClick={() => {
          setHome(buttonRef.current?.closest('.sh-result') ?? null);
          setOpen((o) => !o);
        }}
        data-testid="all-lost-open"
      >
        {L.allLostButton(orders.length)}
        <IconChevronDown
          size={14}
          aria-hidden
          className="cmp-chevron"
          style={{ transform: open ? 'rotate(180deg)' : undefined }}
        />
      </Anchor>
      {open ? (home ? createPortal(list, home) : list) : null}
    </>
  );
}
