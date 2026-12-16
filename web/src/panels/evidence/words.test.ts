import { describe, expect, it } from 'vitest';
import type { Blocker } from '@/api/types';
import * as E from './words';

const canes = (over: Partial<Blocker> = {}): Blocker => ({
  partId: 'PART001',
  partName: 'Candy Canes (12 ct)',
  needed: 4,
  availableAtTurn: 0,
  shortfall: 4,
  cause: 'taken_by_earlier_orders',
  ...over,
});
const figures = (over: Partial<E.FirstLineFigures> = {}): E.FirstLineFigures => ({
  position: 93,
  openOrders: 504,
  runOutAt: 89,
  usable: 70,
  taken: 70,
  reserved: null,
  ...over,
});

describe("the evidence panel's first line", () => {
  it('says its one reason once: what it needs, none left at its place, and where earlier orders took them all', () => {
    expect(E.firstLine(canes(), figures(), 'Fri 1 Jan 2027')).toBe(
      'Needs 4 packs of candy canes, and none are left at position 93: earlier orders took all 70 usable packs by ' +
        'position 89.',
    );
  });

  it('says how many of them were taken when some are left at its turn', () => {
    const b = canes({ availableAtTurn: 2, shortfall: 2 });
    expect(E.firstLine(b, figures({ taken: null }), 'Fri 1 Jan 2027')).toBe(
      'Needs 4 packs of candy canes, and only 2 are left at position 93: earlier orders took 68 of the 70 usable ' +
        'packs by position 89.',
    );
  });

  it('leaves out what the answers do not give: the usable units and the run-out', () => {
    expect(E.firstLine(canes(), figures({ usable: null, taken: null, runOutAt: null }), 'x')).toBe(
      'Needs 4 packs of candy canes, and none are left at position 93: earlier orders took the usable packs.',
    );
  });

  it('gives the after-release form when the cause is no free stock', () => {
    expect(E.firstLine(canes({ cause: 'no_free_stock' }), figures({ reserved: 70 }), 'x')).toBe(
      'It needs 4 packs of candy canes; 0 available at its turn; no free stock: the 70 usable packs are reserved for ' +
        'released orders.',
    );
  });

  it('names the boundary when the cause is the shelf life', () => {
    const b = canes({ partName: 'Peppermint Bark (8 oz)', needed: 1, shortfall: 1, cause: 'shelf_life' });
    expect(E.firstLine(b, figures(), 'Fri 5 Feb 2027')).toBe(
      'It needs 1 peppermint bark; 0 available at its turn in lots lasting to Fri 5 Feb 2027 (position 93 of 504).',
    );
  });
});

describe("the evidence panel's effect and record words", () => {
  it('gives the gain and the cost of a shipment together', () => {
    const gain = E.effectGain({
      ordersGained: 113,
      supplierName: 'Cocoa Ridge Chocolatiers',
      what: '440 candy canes',
      promised: 'Wed 9 Dec',
    });
    expect(gain).toBe(
      '113 more orders ready if the Cocoa Ridge Chocolatiers shipment is received: 440 candy canes, promised Wed 9 Dec',
    );
    expect(E.effectCost({ ordersLost: 10, netOrders: 103, netBaskets: 224 })).toBe(
      '10 others short, net 103 orders, 224 baskets, after a verified receipt with an expiry date.',
    );
    expect(E.effectCost({ ordersLost: 1, netOrders: 70, netBaskets: 151 })).toMatch(/^1 other short,/);
  });

  it('names what the other orders become short of: one ingredient, two, more than two, and none given', () => {
    const part = (partId: string, partName: string | null, orders: number) => ({
      partId,
      partName,
      orders,
      baskets: 1,
    });
    const cost = (lostByPart: Parameters<typeof E.effectCost>[0]['lostByPart']) =>
      E.effectCost({ ordersLost: 10, netOrders: 103, netBaskets: 224, lostByPart });
    expect(cost([part('PART004', 'Gingerbread Cookies (10 ct)', 10)])).toBe(
      '10 others short of gingerbread cookies, net 103 orders, 224 baskets, after a verified receipt with an expiry date.',
    );
    expect(
      cost([part('PART004', 'Gingerbread Cookies (10 ct)', 7), part('PART002', 'Peppermint Bark (8 oz)', 3)]),
    ).toMatch(/^10 others short of gingerbread cookies and peppermint bark, net /);
    expect(
      cost([
        part('PART004', 'Gingerbread Cookies (10 ct)', 6),
        part('PART002', 'Peppermint Bark (8 oz)', 3),
        part('PART009', 'Hot Cocoa Mix (6 pk)', 1),
      ]),
    ).toMatch(/^10 others short of gingerbread cookies and 2 other ingredients, net /);
    expect(cost(null)).toMatch(/^10 others short, net /);
    expect(cost(undefined)).toMatch(/^10 others short, net /);
    expect(cost([])).toMatch(/^10 others short, net /);
    expect(cost([part('PART004', null, 10)])).toMatch(/^10 others short of PART004, net /);
  });

  it('promises no readiness for an effect that was not calculated', () => {
    const line = E.effectNotCalculated({
      supplierName: 'Golden Oven Bakery',
      what: '430 candy canes',
      promised: 'Fri 11 Dec',
    });
    expect(line).toContain('430 candy canes, promised Fri 11 Dec.');
    expect(line).toContain('not calculated: more than 12 shipments');
    expect(line).not.toContain('more orders ready');
  });

  it('writes the queue fact and the basket lines', () => {
    expect(E.queueFact(93, 504)).toBe('93 of 504 (92 before it)');
    expect(
      E.lineWords({ basketName: 'Peppermint Lovers Basket', lineNumber: 20, remaining: 1, shipped: 0 }),
    ).toBe('Peppermint Lovers Basket ×1 (line 20)');
    expect(E.ofPercent(185, 276, '67.0%')).toBe('185 of 276 (67.0%)');
  });
});

describe("the shelf life's last day in the evidence's words", () => {
  it('says the last day counts by default, and that a lot must last past the boundary when it is too soon', () => {
    expect(E.boundaryLabel()).toBe('Lots must last to');
    expect(E.boundaryLabel('too_soon')).toBe('Lots must last past');
    expect(E.boundaryLine('Fri 1 Jan 2027', '11 Dec', 21)).toBe(
      'Every lot must last to Fri 1 Jan 2027 (ship date 11 Dec plus 21 days; the last day counts).',
    );
    expect(E.boundaryLine('Fri 1 Jan 2027', '11 Dec', 21, 'too_soon')).toBe(
      'Every lot must last past Fri 1 Jan 2027 (ship date 11 Dec plus 21 days; the last day does not count).',
    );
    expect(E.definitions('11 Dec', 'Fri 1 Jan 2027')).toContain(
      'Too close to expiry to ship: it expires before Fri 1 Jan 2027.',
    );
    expect(E.definitions('11 Dec', 'Fri 1 Jan 2027', 'too_soon')).toContain(
      'Too close to expiry to ship: it expires on or before Fri 1 Jan 2027.',
    );
  });

  it('says the stock of a shelf life blocker must last past the boundary when the last day does not count', () => {
    const b = canes({ partName: 'Peppermint Bark (8 oz)', needed: 1, shortfall: 1, cause: 'shelf_life' });
    expect(E.firstLine(b, figures(), 'Mon 18 Jan 2027', 'too_soon')).toBe(
      'It needs 1 peppermint bark; 0 available at its turn in lots lasting past Mon 18 Jan 2027 (position 93 of 504).',
    );
    expect(E.notLastingLead('Mon 18 Jan 2027', 2)).toBe(
      'Not enough stock lasts to Mon 18 Jan 2027 for 2 more ingredients: ',
    );
    expect(E.notLastingLead('Mon 18 Jan 2027', 2, 'too_soon')).toBe(
      'Not enough stock lasts past Mon 18 Jan 2027 for 2 more ingredients: ',
    );
  });
});

describe('the top of "Why not?"', () => {
  it("titles the order from the board's row as the answer does", () => {
    const row = { customerName: 'Lakeview Supermarket', state: 'short' as const, blockerCount: 1 };
    expect(E.rowTitle({ ...row, primaryBlocker: canes() })).toBe(
      'Lakeview Supermarket: short by 4 packs of candy canes',
    );
    expect(E.rowTitle({ ...row, primaryBlocker: canes(), blockerCount: 2 })).toBe(
      'Lakeview Supermarket: short of 2 ingredients',
    );
    expect(
      E.rowTitle({ ...row, state: 'no_lasting_stock', primaryBlocker: canes({ cause: 'shelf_life' }) }),
    ).toBe('Lakeview Supermarket: stock expires too soon');
  });

  it("asks the rules' question, then what the shipment frees, with this order among the orders due now", () => {
    expect(
      E.askDockQuestion({
        supplierName: 'Prairie Crunch Snacks',
        what: '117 packs of candy canes',
        status: 'expected today',
        single: false,
      }),
    ).toBe(
      "Ask the dock first: have Prairie Crunch Snacks' 117 packs of candy canes, expected today, arrived?",
    );
    const f = { ordersGained: 56, gainedDueNow: 3, ordersLost: 0, dueNow: 3, single: false, thisOrder: true };
    expect(E.askDockFrees(f)).toBe(
      'They free this order, the 2 others due now and 53 later ones, with no ready order lost.',
    );
    expect(E.askDockFrees({ ...f, gainedDueNow: 2, dueNow: 2, ordersGained: 3 })).toBe(
      'They free this order, the other order due now and 1 later one, with no ready order lost.',
    );
    expect(E.askDockFrees({ ...f, gainedDueNow: 1, dueNow: 1, ordersGained: 1 })).toBe(
      'They free this order, with no ready order lost.',
    );
    expect(E.askDockFrees({ ...f, thisOrder: false })).toBe(
      'They free the 3 orders due now and 53 later ones, with no ready order lost.',
    );
    expect(E.askDockFrees({ ...f, gainedDueNow: 2 })).toBe(
      'They free 2 of the 3 orders due now and 54 later ones, with no ready order lost.',
    );
    expect(E.askDockFrees({ ...f, gainedDueNow: 0, thisOrder: false })).toBe(
      'They free 56 later orders, with no ready order lost.',
    );
    // A shipment that makes a ready order short, or frees nothing, has no second sentence.
    expect(E.askDockFrees({ ...f, ordersLost: 1 })).toBeNull();
    expect(E.askDockFrees({ ...f, ordersGained: 0, gainedDueNow: 0 })).toBeNull();
  });
});
