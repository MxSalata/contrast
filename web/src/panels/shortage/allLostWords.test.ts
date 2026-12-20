import { describe, expect, it } from 'vitest';
import type { OrderList } from '@/api/types';
import type { CalendarResponse } from '@/panels/calendar/types';
import * as L from './allLostWords';

type Order = OrderList['orders'][number];

const GINGERBREAD = { partId: 'PART004', partName: 'Gingerbread Cookies (10 ct)' };
const order = (
  position: number,
  committedShipDate: string,
  dueGroup: Order['dueGroup'] = 'later',
): Order => ({
  orderId: `00000000-0000-4000-8000-${String(position).padStart(12, '0')}`,
  position,
  customerName: `Store ${position}`,
  committedShipDate,
  dueGroup,
  remainingBaskets: position % 5 === 0 ? 1 : 3,
  shortOf: [GINGERBREAD],
});
const PLANNING = '2026-12-18';

type Shipment = CalendarResponse['shipments'][number];
/** A shipment on its way as the calendar lists it: its expected day, whether it is past its promised date, and its lines. */
const shipment = (
  n: number,
  day: string | null,
  late: boolean,
  lines: { partId: string; partName: string; quantity: number }[],
): Shipment => ({
  shipmentId: `00000000-0000-4000-9000-${String(n).padStart(12, '0')}`,
  supplierId: `SUP${n}`,
  supplierName: `Supplier ${n}`,
  day,
  beforeWindow: false,
  eta: day ? `${day}T09:00:00` : null,
  committed: null,
  requested: null,
  pastEta: late,
  pastCommitted: late,
  overdue: late,
  lines: lines.map((l) => ({ ...l, shortPart: false })),
  packs: lines.reduce((m, l) => m + l.quantity, 0),
  carriesShortPart: false,
  carriesPart: lines.some((l) => l.partId === GINGERBREAD.partId),
});
const CANES = { partId: 'PART001', partName: 'Candy Canes (12 ct)' };

describe('the words of "All 9"', () => {
  it('names the button and the list from the count and the shipment', () => {
    expect(L.allLostButton(9)).toBe('All 9');
    expect(L.allLostName(9)).toBe('All 9 orders ready now that become short');
    expect(L.allLostName(1)).toBe('All 1 order ready now that becomes short');
    expect(L.allLostCaption('the late 440')).toBe(
      'Ready now, short if the late 440 are received, by ship date',
    );
  });

  it('puts the orders in ship-date order, and by queue place within a day', () => {
    const list = [
      order(287, '2026-12-27'),
      order(250, '2027-01-02'),
      order(261, '2026-12-27'),
      order(254, '2026-12-24'),
    ];
    expect(L.byShipDate(list).map((o) => o.position)).toEqual([254, 261, 287, 250]);
    // The answer's own order is left as it was.
    expect(list.map((o) => o.position)).toEqual([287, 250, 261, 254]);
  });

  it('gives the span of the ship dates and whether any is due now, from the orders alone', () => {
    const later = [order(287, '2026-12-27'), order(250, '2027-01-02'), order(254, '2026-12-24')];
    expect(L.allLostSpan(later, PLANNING)).toBe(
      'The 3 ship from Thu 24 Dec to Sat 2 Jan 2027. None is due now.',
    );
    expect(L.allLostSpan([order(1, '2026-12-27'), order(2, '2026-12-27')], PLANNING)).toBe(
      'The 2 all ship on Sun 27 Dec. None is due now.',
    );
    expect(L.allLostSpan([order(1, '2026-12-27')], PLANNING)).toBe(
      'It ships on Sun 27 Dec. It is not due now.',
    );
    // Where some are due now, it says so and how many.
    expect(L.allLostSpan([order(1, '2026-12-18', 'today'), order(2, '2026-12-27')], PLANNING)).toBe(
      'The 2 ship from Fri 18 Dec to Sun 27 Dec. 1 is due now.',
    );
    expect(
      L.allLostSpan(
        [order(1, '2026-12-17', 'overdue'), order(2, '2026-12-18', 'today'), order(3, '2026-12-27')],
        PLANNING,
      ),
    ).toBe('The 3 ship from Thu 17 Dec to Sun 27 Dec. 2 are due now.');
    expect(
      L.allLostSpan([order(1, '2026-12-17', 'overdue'), order(2, '2026-12-18', 'today')], PLANNING),
    ).toBe('The 2 ship from Thu 17 Dec to Fri 18 Dec. All 2 are due now.');
    expect(L.allLostSpan([order(1, '2026-12-18', 'today')], PLANNING)).toBe(
      'It ships on Fri 18 Dec. It is due now.',
    );
    // An order due within the week is not due now.
    expect(L.allLostSpan([order(1, '2026-12-21', 'next_7_days')], PLANNING)).toBe(
      'It ships on Mon 21 Dec. It is not due now.',
    );
    expect(L.allLostSpan([], PLANNING)).toBe('');
  });

  it('says when the first of them ships, from the orders alone', () => {
    const later = [order(287, '2026-12-27'), order(250, '2027-01-02'), order(254, '2026-12-24')];
    expect(L.firstShipsLine(later, PLANNING)).toBe('The first of these 3 ships on Thu 24 Dec.');
    expect(L.firstShipsLine([order(1, '2027-01-02')], PLANNING)).toBe('This order ships on Sat 2 Jan 2027.');
    expect(L.firstShipsLine([], PLANNING)).toBe('');
  });

  it('names the ingredient they lack where every order lacks that one and no other', () => {
    expect(L.lackedPart([order(1, '2026-12-27'), order(2, '2026-12-28')])).toEqual(GINGERBREAD);
    expect(
      L.lackedPart([order(1, '2026-12-27'), { ...order(2, '2026-12-28'), shortOf: [GINGERBREAD, CANES] }]),
    ).toBeNull();
    expect(
      L.lackedPart([order(1, '2026-12-27'), { ...order(2, '2026-12-28'), shortOf: [CANES] }]),
    ).toBeNull();
    expect(L.lackedPart([{ ...order(1, '2026-12-27'), shortOf: [] }])).toBeNull();
    expect(L.lackedPart([])).toBeNull();
  });

  it('counts the deliveries of the ingredient expected before the first ship date, their quantity and those past their promised date', () => {
    const g = (quantity: number) => ({ ...GINGERBREAD, quantity });
    const list = [
      shipment(1, '2026-12-06', true, [g(240)]),
      shipment(2, '2026-12-17', false, [g(120), { ...CANES, quantity: 40 }, g(60)]),
      shipment(3, '2026-12-23', false, [g(100)]),
      // On the first ship date itself: not before it.
      shipment(4, '2026-12-24', false, [g(500)]),
      // Another ingredient alone.
      shipment(5, '2026-12-08', true, [{ ...CANES, quantity: 440 }]),
    ];
    expect(L.expectedBefore(list, GINGERBREAD.partId, '2026-12-24')).toEqual({
      shipments: 3,
      quantity: 520,
      pastPromised: 1,
    });
    expect(L.expectedBefore(list, GINGERBREAD.partId, '2026-12-06')).toEqual({
      shipments: 0,
      quantity: 0,
      pastPromised: 0,
    });
    // A shipment of it with no expected day: whether it comes before cannot be said.
    expect(
      L.expectedBefore([...list, shipment(6, null, false, [g(10)])], GINGERBREAD.partId, '2026-12-24'),
    ).toBeNull();
    // One of another ingredient with no day changes nothing.
    expect(
      L.expectedBefore(
        [...list, shipment(6, null, false, [{ ...CANES, quantity: 10 }])],
        GINGERBREAD.partId,
        '2026-12-24',
      ),
    ).toEqual({ shipments: 3, quantity: 520, pastPromised: 1 });
    // Past its expected date, and overdue by a workspace that counts by that date, yet not past its promised date.
    expect(
      L.expectedBefore(
        [{ ...shipment(7, '2026-12-10', false, [g(5)]), pastEta: true, overdue: true }],
        GINGERBREAD.partId,
        '2026-12-24',
      ),
    ).toEqual({ shipments: 1, quantity: 5, pastPromised: 0 });
  });

  it('says what is expected before then as expected, not stock, and never more', () => {
    const name = GINGERBREAD.partName;
    expect(L.beforeThenLine({ shipments: 11, quantity: 2541, pastPromised: 5 }, name)).toBe(
      'Before then, 11 deliveries of gingerbread cookies are expected, 2,541 packs: expected, not stock. 5 of them are past their promised date.',
    );
    expect(L.beforeThenLine({ shipments: 2, quantity: 300, pastPromised: 0 }, name)).toBe(
      'Before then, 2 deliveries of gingerbread cookies are expected, 300 packs: expected, not stock.',
    );
    expect(L.beforeThenLine({ shipments: 3, quantity: 300, pastPromised: 1 }, name)).toBe(
      'Before then, 3 deliveries of gingerbread cookies are expected, 300 packs: expected, not stock. 1 of them is past its promised date.',
    );
    expect(L.beforeThenLine({ shipments: 1, quantity: 1, pastPromised: 1 }, name)).toBe(
      'Before then, 1 delivery of gingerbread cookies is expected, 1 pack: expected, not stock. It is past its promised date.',
    );
    expect(L.beforeThenLine({ shipments: 0, quantity: 0, pastPromised: 0 }, name)).toBe(
      'No delivery of gingerbread cookies is expected before then.',
    );
    // A name with no count in it keeps its own unit.
    expect(L.beforeThenLine({ shipments: 1, quantity: 40, pastPromised: 0 }, 'Toffee')).toBe(
      'Before then, 1 delivery of toffee is expected, 40 toffee: expected, not stock.',
    );
  });

  it('says what each order lacks, every ingredient where it lacks more than one', () => {
    expect(L.lacksOf(order(1, '2026-12-27'))).toBe('Gingerbread cookies');
    expect(
      L.lacksOf({
        ...order(1, '2026-12-27'),
        shortOf: [GINGERBREAD, { partId: 'PART001', partName: 'Candy Canes (12 ct)' }],
      }),
    ).toBe('Gingerbread cookies, candy canes');
    expect(L.shortOrderId('a033eba5-1c2d-4e5f-8a9b-0c1d2e3f4a5b')).toBe('a033eba5');
  });

  it('copies the list as text: its name, its sentence, a head line, then one line per order by ship date, tab-separated', () => {
    const list = [order(287, '2026-12-27'), order(250, '2027-01-02'), order(255, '2026-12-24')];
    expect(L.allLostText({ shipment: 'the late 440', orders: list, planningDate: PLANNING })).toBe(
      [
        'Ready now, short if the late 440 are received, by ship date.',
        'The 3 ship from Thu 24 Dec to Sat 2 Jan 2027. None is due now.',
        'Store\tQueue\tShips\tBaskets\tShort of\tOrder id',
        'Store 255\t255\tThu 24 Dec 2026\t1\tGingerbread cookies\t00000000-0000-4000-8000-000000000255',
        'Store 287\t287\tSun 27 Dec 2026\t3\tGingerbread cookies\t00000000-0000-4000-8000-000000000287',
        'Store 250\t250\tSat 2 Jan 2027\t1\tGingerbread cookies\t00000000-0000-4000-8000-000000000250',
        '',
      ].join('\n'),
    );
  });
});
