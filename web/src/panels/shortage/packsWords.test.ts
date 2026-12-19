import { describe, expect, it } from 'vitest';
import type { InboundView, PacksStep, ShortageDetail, ShortagePacks } from '@/api/types';
import fixture from '@/devmock/packs.json';
import counted from './packs-counts.json';
import { dueNowFreed, packsStops } from './packs';
import * as P from './words';
import * as R from './packsWords';

type Order = { shortOf: R.ShortOf[] };
const LATE = 'd9882c88-e199-4d8b-a7c6-42243814230c';
const late = fixture.shipments.find((s) => s.packs.shipmentId === LATE)!;
const other = counted as unknown as typeof late;
const lostAt = (answer: typeof late, n: number) => answer.at.find((a) => a.quantity === n)!.lost.orders;

const taken = (total: number, ...positions: number[]): R.Taken => ({
  total,
  more: Math.max(total - positions.length, 0),
  orders: positions.map((position) => ({ position, customerName: 'Corner Pantry' })),
});
const part = (partId: string, partName: string, t: R.Taken): R.ShortOf => ({ partId, partName, takenBy: t });

describe('the rows of the orders a quantity makes short', () => {
  it('gives each row its cells: store, queue, short date, what it lacks, its baskets', () => {
    expect(R.rowStore('Evergreen Grocers', false)).toBe('Evergreen Grocers');
    expect(R.rowStore('Lakeview Supermarket', true)).toBe('Another Lakeview Supermarket order');
    expect(R.rowQueue(1257)).toBe('queue 1,257');
    expect(R.rowDue('2026-12-25')).toBe('due Fri 25 Dec');
    expect(R.rowDue('2027-01-05T00:00:00Z')).toBe('due Tue 5 Jan');
    expect(R.rowLacks([{ partName: 'Gingerbread Cookies (10 ct)' }])).toBe('lacks gingerbread cookies');
    expect(
      R.rowLacks([{ partName: 'Gingerbread Cookies (10 ct)' }, { partName: 'Dark Chocolate Santas' }]),
    ).toBe('lacks gingerbread cookies and dark chocolate Santas');
    expect(R.rowLacks([])).toBe('');
    expect(R.rowBaskets(1)).toBe('1 basket');
    expect(R.rowBaskets(3)).toBe('3 baskets');
    expect(R.BECOMES_SHORT).toBe('Becomes short');
  });

  it('finds the reason most rows share, under either reading of the 21st day', () => {
    for (const answer of [late, other]) {
      const orders = lostAt(answer, 440) as unknown as Order[];
      const shared = R.sharedReason(orders)!;
      expect(shared).not.toBeNull();
      // Every order made short by the whole shipment shares it, so no row keeps a reason of its own.
      expect(orders.every((o) => R.reasonKey(o.shortOf) === shared.key)).toBe(true);
      const t = orders[0].shortOf[0].takenBy;
      expect(R.sharedReasonWords(shared.shortOf, orders.length)).toBe(
        `Earlier orders at queue ${t.orders[0].position}, ${t.orders[1].position} and ${t.total - 2} more, made ready by this receipt, take the gingerbread cookies these orders need.`,
      );
    }
    // One order listed: its reason is said above it, of "this order".
    const one = lostAt(late, 120) as unknown as Order[];
    expect(R.sharedReason(one)).not.toBeNull();
    expect(R.sharedReasonWords(one[0].shortOf, 1)).toMatch(
      / take the gingerbread cookies this order needs\.$/,
    );
  });

  it('says no shared reason where no two rows share one, and a row its own reason', () => {
    const a = { shortOf: [part('PART004', 'Gingerbread Cookies (10 ct)', taken(3, 249, 248))] };
    const b = { shortOf: [part('PART004', 'Gingerbread Cookies (10 ct)', taken(1, 97))] };
    const c = { shortOf: [part('PART004', 'Gingerbread Cookies (10 ct)', taken(3, 249, 248))] };
    expect(R.sharedReason([a, b])).toBeNull();
    expect(R.sharedReason([a, b, c])!.key).toBe(R.reasonKey(a.shortOf));
    expect(R.ownReasonWords(b.shortOf)).toBe('the earlier order at queue 97 takes its gingerbread cookies');
    expect(R.ownReasonWords(a.shortOf)).toBe(
      'earlier orders at queue 249, 248 and 1 more take its gingerbread cookies',
    );
    expect(R.ownReasonWords([part('P', 'Toffee', taken(2, 12, 10))])).toBe(
      'earlier orders at queue 12 and 10 take its toffee',
    );
    // An ingredient nobody earlier takes gives no reason; the row still says what it lacks.
    expect(R.reasonKey([part('P', 'Toffee', taken(0))])).toBeNull();
    expect(R.sharedReason([{ shortOf: [part('P', 'Toffee', taken(0))] }])).toBeNull();
  });

  it('says one taker in the singular and a second ingredient after the first', () => {
    expect(R.sharedReasonWords([part('PART008', 'Dark Chocolate Santas', taken(1, 190))], 1)).toBe(
      'The earlier order at queue 190, made ready by this receipt, takes the dark chocolate Santas this order needs.',
    );
    expect(
      R.sharedReasonWords(
        [
          part('PART004', 'Gingerbread Cookies (10 ct)', taken(58, 249, 248)),
          part('P', 'Toffee', taken(2, 120, 118)),
        ],
        2,
      ),
    ).toBe(
      'Earlier orders at queue 249, 248 and 56 more, made ready by this receipt, take the gingerbread cookies these orders need; the toffee goes to earlier orders at queue 120 and 118.',
    );
  });
});

describe('the words of the link to the packs control', () => {
  const ship = (p: Partial<InboundView>): InboundView =>
    ({
      shipmentId: 's',
      supplierName: 'Cocoa Ridge Chocolatiers',
      pastCommitted: false,
      eta: '2026-12-15T00:00:00Z',
      committed: '2026-12-15T00:00:00Z',
      lines: [{ partId: 'PART001', quantity: 440 }],
      ...p,
    }) as unknown as InboundView;
  const detailOf = (inbound: InboundView[]) =>
    ({
      shortage: { partId: 'PART001', partName: 'Candy Canes (12 ct)' },
      context: { planningDate: '2026-12-11' },
      evidence: { inbound },
    }) as unknown as ShortageDetail;

  it("names the control's shipment short, and the rules' shipment as the other case", () => {
    const lateShip = ship({ shipmentId: 'late', pastCommitted: true, committed: '2026-12-09T00:00:00Z' });
    const todayShip = ship({
      shipmentId: 'today',
      supplierName: 'Prairie Crunch Snacks',
      eta: '2026-12-11T00:00:00Z',
      lines: [{ partId: 'PART001', quantity: 117 }] as InboundView['lines'],
    });
    const laterShip = ship({
      shipmentId: 'later',
      lines: [{ partId: 'PART001', quantity: 280 }] as InboundView['lines'],
    });
    const d = detailOf([lateShip, todayShip, laterShip]);
    expect(R.controlShipment(d, lateShip)).toBe('the late 440');
    expect(R.controlShipment(d, todayShip)).toBe("today's 117");
    expect(R.controlShipment(d, laterShip)).toBe("Cocoa Ridge Chocolatiers' 280");
    expect(R.boundaryCase({ name: "today's 117", single: false })).toBe("If today's 117 do not arrive: ");
    expect(R.boundaryCase({ name: "today's 1", single: true })).toBe("If today's 1 does not arrive: ");
    expect(R.boundaryCase(null)).toBe('');
    expect(R.linkPlain("If today's 117 do not arrive: ", 'the late 440')).toBe(
      "If today's 117 do not arrive: how many of the late 440 are enough?",
    );
    expect(R.linkPlain('', 'the late 440')).toBe('How many of the late 440 are enough?');
  });

  it("says the boundary from either reading's answer, its figures as runs of their own", () => {
    const opening = "If today's 117 do not arrive: ";
    for (const answer of [late, other]) {
      const due = dueNowFreed(answer.packs.steps)!;
      const first = answer.packs.firstLoss!;
      const runs = R.boundaryRuns({
        opening,
        shipment: 'the late 440',
        dueNow: { ...due, blocked: due.freed },
        firstLoss: first,
      })!;
      expect(R.runsText(runs)).toBe(
        `${opening}${due.quantity} of the late 440 free all ${due.freed} due now, and the ${R.ordinal(first)} makes a ready order short.`,
      );
      expect(runs.filter((r) => r.figure).map((r) => r.text)).toEqual([
        String(due.quantity),
        String(due.freed),
        R.ordinal(first),
      ]);
      expect(R.compareLink(first, 'Candy Canes (12 ct)')).toBe(`Compare ${first - 1} and ${first} packs`);
    }
  });

  it('says a partial freeing and the order due now, and no sentence where there is no boundary', () => {
    const base = { opening: '', shipment: 'the late 440' };
    const say = (p: Parameters<typeof R.boundaryRuns>[0]) => {
      const runs = R.boundaryRuns(p);
      return runs ? R.runsText(runs) : null;
    };
    expect(say({ ...base, dueNow: { quantity: 8, freed: 2, blocked: 3 }, firstLoss: 120 })).toBe(
      '8 of the late 440 free 2 of the 3 due now, and the 120th makes a ready order short.',
    );
    expect(say({ ...base, dueNow: { quantity: 1, freed: 1, blocked: 1 }, firstLoss: 3 })).toBe(
      '1 of the late 440 frees the order due now, and the 3rd makes a ready order short.',
    );
    expect(say({ ...base, dueNow: { quantity: 8, freed: 2, blocked: 2 }, firstLoss: 22 })).toBe(
      '8 of the late 440 free both due now, and the 22nd makes a ready order short.',
    );
    // No first loss, a first loss no later than the fewest, or nothing due now freed: no sentence.
    expect(say({ ...base, dueNow: { quantity: 8, freed: 3, blocked: 3 }, firstLoss: null })).toBeNull();
    expect(say({ ...base, dueNow: { quantity: 8, freed: 3, blocked: 3 }, firstLoss: 8 })).toBeNull();
    expect(say({ ...base, dueNow: { quantity: 8, freed: 3, blocked: 3 }, firstLoss: 5 })).toBeNull();
    expect(say({ ...base, dueNow: null, firstLoss: 120 })).toBeNull();
  });

  it('writes a quantity as the place of its last pack', () => {
    expect([1, 2, 3, 4, 11, 12, 13, 21, 22, 23, 101, 111, 112, 120, 1001].map(R.ordinal)).toEqual([
      '1st',
      '2nd',
      '3rd',
      '4th',
      '11th',
      '12th',
      '13th',
      '21st',
      '22nd',
      '23rd',
      '101st',
      '111th',
      '112th',
      '120th',
      '1,001st',
    ]);
  });
});

describe('the figures under the control and its note', () => {
  it('counts the ready orders made short with no sign, and says what exploring does not do', () => {
    expect(R.lostFigure(1)).toBe('1');
    expect(R.lostFigure(0)).toBe('0');
    expect(R.lostBaskets(1)).toBe('1 basket');
    expect(R.lostBaskets(15)).toBe('15 baskets');
    expect(R.PACKS_EXPLORING).toBe('Exploring quantities records nothing and does not split a delivery.');
  });
});

describe("the stops of the late shipment's packs, named as its own", () => {
  // The late 440 as the shortage's answer gives it: past the date it was promised for.
  const lateShip = {
    shipmentId: LATE,
    supplierName: 'Cocoa Ridge Chocolatiers',
    pastCommitted: true,
    eta: '2026-12-09T00:00:00Z',
    committed: '2026-12-09T00:00:00Z',
    lines: [{ partId: 'PART001', quantity: 440 }],
  } as unknown as InboundView;
  const onTime = {
    ...lateShip,
    pastCommitted: false,
    eta: '2026-12-15T00:00:00Z',
    committed: '2026-12-15T00:00:00Z',
  };
  const detail = (ship: InboundView) =>
    ({
      shortage: { partId: 'PART001', partName: 'Candy Canes (12 ct)' },
      context: { planningDate: '2026-12-11' },
      evidence: { inbound: [ship] },
    }) as unknown as ShortageDetail;
  /** The words of the two stops that still carry words of their own, the last safe quantity and the first loss. */
  const words = (answer: ShortagePacks, ship: InboundView) => {
    const shipment = R.controlShipment(detail(ship), ship);
    return packsStops(answer)
      .filter((s) => s.kind === 'safe' || s.kind === 'loss')
      .map((s) => (s.kind === 'safe' ? P.packsStopSafe(s.quantity, shipment) : P.packsStopLoss(s.quantity)));
  };

  it("gives four stops at the answer's own quantities under either reading of the 21st day", () => {
    for (const a of [late, other]) {
      const answer = { packs: a.packs, order: a.order, at: a.at[0] } as unknown as ShortagePacks;
      const first = answer.packs.firstLoss!;
      const full = answer.packs.fullQuantity;
      expect(packsStops(answer)).toEqual([
        { kind: 'fewest', quantity: answer.order!.fewest },
        { kind: 'safe', quantity: first - 1 },
        { kind: 'loss', quantity: first },
        { kind: 'whole', quantity: full },
      ]);
      // Each stop of the late shipment carries its status and its quantity; the first loss stands beside the last
      // quantity before it.
      expect(words(answer, lateShip)).toEqual([
        `${first - 1} of the late ${full}: the last before a ready order becomes short`,
        `${first}: the first that makes a ready order short`,
      ]);
      // A shipment that is not past its promised date is never said to be late.
      expect(words(answer, onTime).join(' ')).not.toMatch(/late/);
      expect(words(answer, onTime)[0]).toBe(
        `${first - 1} of Cocoa Ridge Chocolatiers' ${full}: the last before a ready order becomes short`,
      );
    }
  });

  it('names the late shipment as late under the heading, and no other', () => {
    expect(
      P.packsHeadingOf(440, 'Candy Canes (12 ct)', 'Cocoa Ridge Chocolatiers', lateShip.pastCommitted),
    ).toBe('Of the late 440 packs of candy canes from Cocoa Ridge Chocolatiers');
    expect(
      P.packsHeadingOf(440, 'Candy Canes (12 ct)', 'Cocoa Ridge Chocolatiers', onTime.pastCommitted),
    ).toBe('Of the 440 packs of candy canes from Cocoa Ridge Chocolatiers');
    expect(P.packsStopLoss(1)).toBe('1: the first that makes a ready order short');
    expect(P.PACKS_ROWS_LOADING).toBe('Counting over all open orders…');
  });
});

describe("the words of the control's track", () => {
  it('captions each mark with the answer’s figures, under either reading of the 21st day', () => {
    for (const a of [late, other]) {
      const steps = a.packs.steps as PacksStep[];
      const due = dueNowFreed(steps)!;
      const lost = steps.find((s) => s.from <= a.packs.firstLoss! && a.packs.firstLoss! <= s.to)!.ordersLost;
      expect(R.dueCaption(due.freed, due.freed)).toBe(`All ${due.freed} due now ready`);
      expect(R.lossCaption(lost)).toBe('First to make a ready order short');
      expect(R.legendLine(due.quantity, R.dueCaption(due.freed, due.freed))).toBe(
        `${due.quantity}: all ${due.freed} due now ready`,
      );
      expect(R.legendLine(a.packs.firstLoss!, R.lossCaption(lost))).toBe(
        `${a.packs.firstLoss}: first to make a ready order short`,
      );
    }
    expect(R.WHOLE_CAPTION).toBe('The whole delivery');
    expect(R.legendLine(440, R.WHOLE_CAPTION)).toBe('440: the whole delivery');
  });

  it('says one order and many, and some of the orders due now', () => {
    expect(R.dueCaption(1, 1)).toBe('The order due now ready');
    expect(R.dueCaption(2, 3)).toBe('2 of 3 due now ready');
    expect(R.dueCaption(4, 3)).toBe('4 due now ready');
    expect(R.lossCaption(2)).toBe('First to make 2 ready orders short');
    expect(R.duePhrase(1, 1)).toBe('the fewest that free the order due now');
    expect(R.duePhrase(3, 3)).toBe('the fewest that free all 3 orders due now');
    expect(R.duePhrase(2, 3)).toBe('the fewest that free 2 of the 3 orders due now');
    expect(R.duePhrase(1, 0)).toBe('the fewest that free 1 order due now');
    expect(R.goTo(6, 'Candy Canes (12 ct)')).toBe('Go to 6 packs');
    expect(R.goTo(1, 'Candy Canes (12 ct)')).toBe('Go to 1 pack');
  });

  it('names each mark with its number first, and says at a mark what it is after the figures', () => {
    const due = { freed: 3, shortDueNow: 3 };
    expect(R.stopName(8, ['due'], 'the late 440', due)).toBe(
      '8 of the late 440: the fewest that free all 3 orders due now',
    );
    expect(R.stopName(119, ['safe'], 'the late 440', null)).toBe(
      '119 of the late 440: the last before a ready order becomes short',
    );
    expect(R.stopName(120, ['loss'], 'the late 440', null)).toBe(
      '120: the first that makes a ready order short',
    );
    expect(R.stopName(440, ['whole'], 'the late 440', null)).toBe('440: all of the late 440');
    expect(R.stopName(117, ['whole'], "today's 117", null)).toBe("117: all of today's 117");
    // Two kinds on one quantity: both said, the first one's first.
    expect(R.stopName(30, ['loss', 'due'], 'the late 440', due)).toBe(
      '30: the first that makes a ready order short; the fewest that free all 3 orders due now',
    );
    expect(
      R.valueTextAt('119 packs: 58 orders become ready, none become short, net +58 orders.', R.SAFE_PHRASE),
    ).toBe(
      '119 packs: 58 orders become ready, none become short, net +58 orders; the last before a ready order becomes short',
    );
    expect(R.valueTextAt('7 packs: 2 orders become ready.', null)).toBe('7 packs: 2 orders become ready.');
    expect(R.fewestPhrase('Lakeview Supermarket')).toBe('the fewest that free Lakeview Supermarket');
    expect(R.wholePhrase('the late 440')).toBe('all of the late 440');
    expect(R.LOSS_PHRASE).toBe('the first that makes a ready order short');
  });
});
