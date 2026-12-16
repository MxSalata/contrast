import { describe, expect, it } from 'vitest';
import { effectLines, holdLines, unknownLines } from './optionWords';

// The net keeps its word on its line: a space that does not break stands between "net" and the figure.

const gingerbread = (orders: number) => [
  { partId: 'PART004', partName: 'Gingerbread Cookies (10 ct)', orders, baskets: orders },
];

describe("the option cards' gains and costs", () => {
  it('give a shipment that costs nothing its gains, the orders due now among them, the net and "none"', () => {
    expect(
      effectLines({ ordersGained: 56, ordersLost: 0, netOrders: 56, gainedDueNow: 3, lostByPart: null }, 3),
    ).toEqual({
      gains: 'if received, 56 more orders ready, the 3 due now among them (net\u00a0+56).',
      costs: 'none.',
    });
  });

  it('name what a costly shipment makes short, in the same place, under either reading of the last day', () => {
    // The late 440 packs as the engine gives them when a lot's last day counts, and when it is too soon.
    for (const [gained, lost, net] of [
      [113, 10, 103],
      [104, 9, 95],
    ]) {
      expect(
        effectLines(
          {
            ordersGained: gained,
            ordersLost: lost,
            netOrders: net,
            gainedDueNow: 3,
            lostByPart: gingerbread(lost),
          },
          3,
        ),
      ).toEqual({
        gains: `if received, ${gained} more orders ready, the 3 due now among them (net\u00a0+${net}).`,
        costs: `${lost} ready orders short of gingerbread cookies.`,
      });
    }
  });

  it('say which orders due now stay blocked, and leave out what the answer does not say', () => {
    expect(
      effectLines({ ordersGained: 4, ordersLost: 1, netOrders: 3, gainedDueNow: 1, lostByPart: null }, 3),
    ).toEqual({
      gains: 'if received, 4 more orders ready, 1 of the 3 due now among them (net\u00a0+3).',
      costs: '1 ready order short; 2 orders due now stay blocked.',
    });
    expect(
      effectLines({ ordersGained: 1, ordersLost: 0, netOrders: 1, gainedDueNow: 1, lostByPart: null }, 2),
    ).toEqual({
      gains: 'if received, 1 more order ready, 1 of the 2 due now among them (net\u00a0+1).',
      costs: 'none; 1 order due now stays blocked.',
    });
    expect(
      effectLines({ ordersGained: 0, ordersLost: 2, netOrders: -2, gainedDueNow: null, lostByPart: null }, 3),
    ).toEqual({ gains: 'if received, no more orders ready (net\u00a0-2).', costs: '2 ready orders short.' });
    expect(
      effectLines({ ordersGained: 7, ordersLost: 0, netOrders: 7, gainedDueNow: 0, lostByPart: null }, 0),
    ).toEqual({ gains: 'if received, 7 more orders ready (net\u00a0+7).', costs: 'none.' });
    expect(
      effectLines({ ordersGained: 7, ordersLost: 0, netOrders: 7, gainedDueNow: 1, lostByPart: null }, 1),
    ).toEqual({
      gains: 'if received, 7 more orders ready, the order due now among them (net\u00a0+7).',
      costs: 'none.',
    });
  });

  it('give holding the orders no gain and the blocked orders as its cost, with the live count or none', () => {
    expect(holdLines({ dueNow: 3, total: 196 })).toEqual({
      gains: 'none (the plan stays as it is).',
      costs: '3 orders due now stay blocked; no ready order lost.',
    });
    expect(holdLines({ dueNow: 1, total: 1 }).costs).toBe(
      '1 order due now stays blocked; no ready order lost.',
    );
    expect(holdLines({ dueNow: 0, total: 12 }).costs).toBe('12 orders stay blocked; no ready order lost.');
    expect(holdLines({ dueNow: 0, total: 0 }).costs).toBe('no ready order lost.');
  });

  it('say no figure for a shipment whose effect is not worked out', () => {
    expect(unknownLines(true)).toEqual({ gains: 'being worked out.', costs: 'being worked out.' });
    expect(unknownLines(false)).toEqual({
      gains: 'not calculated for this shipment.',
      costs: 'not calculated for this shipment.',
    });
  });
});
