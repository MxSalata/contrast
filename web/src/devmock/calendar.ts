import { addDays } from '@/api/format';
import type { BoardRow, Context, DueGroup } from '@/api/types';
import { states, type CalendarResponse } from '@/panels/calendar/types';
import type { Reference, RefOrder } from './reference';

export function calendarAnswer(
  context: Context,
  rows: BoardRow[],
  orders: RefOrder[],
  ref: Reference,
  received: Set<string>,
  part: string | null,
): CalendarResponse {
  const planningDate = context.planningDate;
  const dates = rows.map((r) => r.committedShipDate).sort();
  const from = dates[0] && dates[0] < planningDate ? dates[0] : planningDate;
  const to = [addDays(from, 29), addDays(planningDate, 7)].sort()[1];
  const total = (list: BoardRow[]) => ({
    orders: list.length,
    baskets: list.reduce((n, r) => n + r.remainingBaskets, 0),
  });
  const counts = (list: BoardRow[]) => ({
    ...total(list),
    ready: total(list.filter((r) => r.state === 'ready')),
    short: total(list.filter((r) => r.state === 'short')),
    no_lasting_stock: total(list.filter((r) => r.state === 'no_lasting_stock')),
    released: total(list.filter((r) => r.state === 'released')),
  });
  const partName = (id: string) => ref.parts.find((p) => p.part === id)?.name ?? id;
  const withPart = (list: BoardRow[]) =>
    list.filter(
      (r) =>
        r.state !== 'released' &&
        orders.find((o) => o.id === r.orderId)?.blockers.some((b) => b.part === part),
    );
  const detail = (list: BoardRow[]) => ({
    ...total(list),
    counts: counts(list),
    withPart: part ? total(withPart(list)) : null,
    blockers: Array.from(new Set(list.flatMap((r) => (r.primaryBlocker ? [r.primaryBlocker.partId] : []))))
      .map((id) => ({
        partId: id,
        partName: partName(id),
        ...total(list.filter((r) => r.primaryBlocker?.partId === id)),
      }))
      .sort((a, b) => b.orders - a.orders || a.partId.localeCompare(b.partId)),
  });
  const group = (date: string): DueGroup =>
    date < planningDate
      ? 'overdue'
      : date === planningDate
        ? 'today'
        : date <= addDays(planningDate, 7)
          ? 'next_7_days'
          : 'later';
  const days: CalendarResponse['days'] = [];
  for (let date = from; date <= to; date = addDays(date, 1))
    days.push({
      date,
      dueGroup: group(date),
      overdue: date < planningDate,
      today: date === planningDate,
      ...detail(rows.filter((r) => r.committedShipDate === date)),
    });
  const later = rows.filter((r) => r.committedShipDate > to);
  const shortIds = new Set(
    rows
      .filter((r) => r.state === 'short')
      .flatMap(
        (r) =>
          orders
            .find((o) => o.id === r.orderId)
            ?.blockers.filter((b) => b.cause === 'takenByEarlierOrders')
            .map((b) => b.part) ?? [],
      ),
  );
  const shipments = ref.inbound
    .filter((s) => !received.has(s.shipment))
    .map((s) => ({
      shipmentId: s.shipment,
      supplierId: s.supplierId,
      supplierName: s.supplier,
      day: (s.eta || s.committed).slice(0, 10),
      beforeWindow: (s.eta || s.committed).slice(0, 10) < from,
      eta: s.eta ? s.eta.replace(' ', 'T') : null,
      committed: s.committed ? s.committed.replace(' ', 'T') : null,
      requested: s.requested ? s.requested.replace(' ', 'T') : null,
      pastEta: s.pastEta,
      pastCommitted: s.pastCommitted,
      overdue: s.pastCommitted,
      lines: [...s.lines]
        .sort((a, b) => a.part.localeCompare(b.part))
        .map((l) => ({
          partId: l.part,
          partName: partName(l.part),
          quantity: l.qty,
          shortPart: shortIds.has(l.part),
        })),
      packs: s.lines.reduce((n, l) => n + l.qty, 0),
      carriesShortPart: s.lines.some((l) => shortIds.has(l.part)),
      carriesPart: part ? s.lines.some((l) => l.part === part) : null,
    }))
    // As the instance answers: by day, those with no date last, then by shipment.
    .sort((a, b) => (a.day || '~').localeCompare(b.day || '~') || a.shipmentId.localeCompare(b.shipmentId));
  const storeCell = (list: BoardRow[]) => ({
    orders: list.length,
    worstState:
      (['short', 'no_lasting_stock', 'ready', 'released'] as const).find((s) =>
        list.some((r) => r.state === s),
      ) ?? 'ready',
    counts: Object.fromEntries(states.map((s) => [s, list.filter((r) => r.state === s).length])) as Record<
      (typeof states)[number],
      number
    >,
  });
  return {
    context,
    planningDate,
    window: {
      from,
      to,
      days: days.length,
      horizon: 30,
      firstOrderDate: dates[0] ?? null,
      lastOrderDate: dates.at(-1) ?? null,
    },
    totals: counts(rows),
    days,
    ranges: (['due_now', 'next_7_days', 'later'] as const).map((tab) => {
      const list = rows.filter((r) =>
        tab === 'due_now' ? r.committedShipDate <= planningDate : group(r.committedShipDate) === tab,
      );
      return {
        tab,
        from: tab === 'due_now' ? from : addDays(planningDate, tab === 'next_7_days' ? 1 : 8),
        to:
          tab === 'due_now'
            ? planningDate
            : tab === 'next_7_days'
              ? addDays(planningDate, 7)
              : (dates.at(-1) ?? null),
        ...total(list),
        unreleased: total(list.filter((r) => r.state !== 'released')),
        counts: counts(list),
      };
    }),
    beyond: later.length
      ? {
          from: addDays(to, 1),
          to: dates.at(-1)!,
          firstOrderDate: later.map((r) => r.committedShipDate).sort()[0],
          ...detail(later),
        }
      : null,
    stores: Array.from(new Set(rows.map((r) => r.customerId)))
      .map((id) => {
        const list = rows.filter((r) => r.customerId === id);
        const beyond = list.filter((r) => r.committedShipDate > to);
        return {
          customerId: id,
          customerName: list[0].customerName,
          orders: list.length,
          days: days.flatMap((d) => {
            const due = list.filter((r) => r.committedShipDate === d.date);
            return due.length ? [{ date: d.date, ...storeCell(due) }] : [];
          }),
          beyond: beyond.length ? { from: addDays(to, 1), ...storeCell(beyond) } : null,
        };
      })
      .sort((a, b) => b.orders - a.orders),
    shipments,
    part: part
      ? {
          partId: part,
          partName: partName(part),
          shortageOpen: shortIds.has(part),
          ...total(withPart(rows)),
          shipments: shipments.filter((s) => s.carriesPart).length,
          packs: shipments
            .flatMap((s) => s.lines)
            .filter((l) => l.partId === part)
            .reduce((n, l) => n + l.quantity, 0),
        }
      : null,
    shortParts: [...shortIds]
      .map((id) => ({
        partId: id,
        partName: partName(id),
        ordersStoppedFirst: rows.filter((r) => r.state === 'short' && r.primaryBlocker?.partId === id).length,
      }))
      .sort((a, b) => b.ordersStoppedFirst - a.ordersStoppedFirst),
  };
}
