import { describe, expect, it } from 'vitest';
import fixture from '@/devmock/packs.json';
import counted from './packs-counts.json';
import { stepAt } from './packs';
import { INSET_MOST, lossRuns, packsStrip, quantityAt } from './packsStrip';
import { pairPoint, stripWords } from './packsWords';

const LATE = 'd9882c88-e199-4d8b-a7c6-42243814230c';
const TODAY = 'a91f55ee-528e-43a5-9dfc-97b445ea05e6';
type Packs = Parameters<typeof packsStrip>[0];
const late = fixture.shipments.find((s) => s.packs.shipmentId === LATE)!.packs as unknown as Packs;
const today = fixture.shipments.find((s) => s.packs.shipmentId === TODAY)!.packs as unknown as Packs;
const other = counted.packs as unknown as Packs;
const PART = 'Candy Canes (12 ct)';

/** How many ready orders the strip draws as short at a quantity: the bar over it, or none. */
const drawnAt = (p: Packs, q: number) => packsStrip(p)!.bars.find((b) => b.from <= q && q <= b.to)?.lost ?? 0;

describe('the strip of what every quantity costs', () => {
  it.each([
    ['too soon', late],
    ['counts', other],
  ])('draws at every quantity the count of ready orders the answer makes short there (%s)', (_, p) => {
    for (let q = 0; q <= p.fullQuantity; q += 1)
      expect(drawnAt(p, q), `at ${q}`).toBe(stepAt(p.steps as never, q)!.ordersLost);
    // Neighbouring runs of one count are one bar, and no bar is drawn where none are short.
    const { bars, most } = packsStrip(p)!;
    expect(bars.every((b) => b.lost > 0)).toBe(true);
    expect(
      bars.every((b, i) => i === 0 || !(bars[i - 1]!.to + 1 === b.from && bars[i - 1]!.lost === b.lost)),
    ).toBe(true);
    expect(most).toBe(Math.max(...p.steps.map((s) => s.ordersLost)));
  });

  it("holds the default start's boundary: none up to 119, one at 120 and 121, none at 122 and 123, some from 124, 9 at 440", () => {
    expect([119, 120, 121, 122, 123, 124].map((q) => drawnAt(late, q))).toEqual([0, 1, 1, 0, 0, 1]);
    for (let q = 124; q <= 440; q += 1) expect(drawnAt(late, q), `at ${q}`).toBeGreaterThan(0);
    expect(drawnAt(late, 440)).toBe(9);
    expect(packsStrip(late)!.most).toBe(9);
  });

  it('magnifies the last quantity before the first loss up to where the losses never stop, where some between cost none', () => {
    const cells = packsStrip(late)!.inset!;
    expect(cells.map((c) => [c.quantity, c.lost])).toEqual([
      [119, 0],
      [120, 1],
      [121, 1],
      [122, 0],
      [123, 0],
      [124, 1],
    ]);
    expect(cells.length).toBeLessThanOrEqual(INSET_MOST);
    // Where the losses never stop from the first loss on, nothing between costs none again: nothing to magnify.
    expect(packsStrip({ ...late, lossAtEveryQuantityFrom: 120 })!.inset).toBeNull();
    // Where they stop and start again over more quantities than the few hold: nothing magnified either.
    expect(packsStrip({ ...late, lossAtEveryQuantityFrom: 120 + INSET_MOST })!.inset).toBeNull();
  });

  it('draws nothing where no quantity makes a ready order short', () => {
    expect(packsStrip(today)).toBeNull();
    expect(packsStrip({ ...late, fullQuantity: 0 })).toBeNull();
  });

  it('puts a point along the strip at the quantity the slider under it puts there', () => {
    // A strip 460 px wide over a 440-pack slider with a 20 px thumb: one pack a pixel, half a thumb in at either end.
    expect(quantityAt(10, 460, 20, 440)).toBe(0);
    expect(quantityAt(130, 460, 20, 440)).toBe(120);
    expect(quantityAt(450, 460, 20, 440)).toBe(440);
    expect(quantityAt(-40, 460, 20, 440)).toBe(0);
    expect(quantityAt(999, 460, 20, 440)).toBe(440);
    expect(quantityAt(5, 10, 20, 440)).toBe(0);
  });
});

describe('the words of the strip and of the pair', () => {
  it('says the strip in one sentence a reader of words hears, from the runs of the answer', () => {
    const words = (p: Packs) =>
      stripWords({
        firstLoss: p.firstLoss!,
        every: p.lossAtEveryQuantityFrom,
        runs: lossRuns(p),
        full: p.fullQuantity,
        lostAtFull: stepAt(p.steps as never, p.fullQuantity)!.ordersLost,
        partName: PART,
      });
    expect(words(late)).toBe(
      'No ready order becomes short up to 119 packs; one at 120 and 121; none at 122 and 123; at least one from 124 on, and 9 at all 440 packs.',
    );
    expect(words(other)).toBe(
      'No ready order becomes short up to 119 packs; one at 120 and 121; none at 122 and 123; at least one from 124 on, and 10 at all 440 packs.',
    );
    // Runs of different counts, losses that never stop at the whole, and more runs than four.
    expect(
      stripWords({
        firstLoss: 5,
        every: null,
        runs: [
          { from: 5, to: 9, least: 1, most: 3 },
          { from: 10, to: 20, least: 0, most: 0 },
        ],
        full: 20,
        lostAtFull: 0,
        partName: PART,
      }),
    ).toBe('No ready order becomes short up to 4 packs; 1 to 3 at 5 to 9; none at 10 to 20.');
    const many = Array.from({ length: 5 }, (_, i) => ({
      from: 10 + i,
      to: 10 + i,
      least: i % 2,
      most: i % 2,
    }));
    expect(
      stripWords({ firstLoss: 10, every: 15, runs: many, full: 15, lostAtFull: 2, partName: PART }),
    ).toBe(
      'No ready order becomes short up to 9 packs; between 10 and 14 it switches 4 times between none short and some; 2 at all 15 packs.',
    );
    expect(stripWords({ firstLoss: 1, every: 1, runs: [], full: 30, lostAtFull: 2, partName: PART })).toBe(
      'Ready orders become short from the first pack; at least one from 1 on, and 2 at all 30 packs.',
    );
  });

  it('makes the point of the pair only where the two nets are equal and the orders made ready differ', () => {
    const before = stepAt(late.steps as never, 119)!;
    const after = stepAt(late.steps as never, 120)!;
    expect([before.ordersGained, before.ordersLost, after.ordersGained, after.ordersLost]).toEqual([
      58, 0, 59, 1,
    ]);
    expect(pairPoint({ safe: 119, first: 120, before, after, partName: PART })).toBe(
      'At 119 packs 58 orders become ready and none short; at 120, 59 become ready and one short. The total has not changed. Which orders you can pack has.',
    );
    // Nets that differ, or the same orders made ready: nothing is said.
    expect(
      pairPoint({ safe: 119, first: 120, before, after: { ...after, netOrders: 57 }, partName: PART }),
    ).toBeNull();
    expect(pairPoint({ safe: 119, first: 120, before, after: { ...before }, partName: PART })).toBeNull();
    expect(
      pairPoint({
        safe: 1,
        first: 2,
        before: { ordersGained: 1, ordersLost: 0, netOrders: 1 },
        after: { ordersGained: 3, ordersLost: 2, netOrders: 1 },
        partName: PART,
      }),
    ).toBe(
      'At 1 pack 1 order becomes ready and none short; at 2, 3 become ready and 2 short. The total has not changed. Which orders you can pack has.',
    );
  });
});
