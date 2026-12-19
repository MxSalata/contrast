import { describe, expect, it } from 'vitest';
import type { PacksAt, PacksStep, ShortagePacks } from '@/api/types';
import fixture from '@/devmock/packs.json';
import { stepAt } from './packs';
import { madeShortOf, pairOf } from './packsPair';
import counted from './packs-counts.json';

const LATE = 'd9882c88-e199-4d8b-a7c6-42243814230c';
const TODAY = 'a91f55ee-528e-43a5-9dfc-97b445ea05e6';
const shipments = fixture.shipments as unknown as {
  packs: ShortagePacks['packs'];
  order: ShortagePacks['order'];
  at: PacksAt[];
}[];
const other = counted as unknown as {
  packs: ShortagePacks['packs'];
  order: ShortagePacks['order'];
  at: PacksAt[];
};

/** An answer as the route gives it: the shipment's figures, the marked order and the orders at its fewest. */
const answerOf = (s: {
  packs: ShortagePacks['packs'];
  order: ShortagePacks['order'];
  at: PacksAt[];
}): ShortagePacks =>
  ({
    context: {} as ShortagePacks['context'],
    packs: s.packs,
    order: s.order,
    at: s.at.find((a) => a.quantity === s.order?.fewest) ?? s.at[0],
  }) as ShortagePacks;

const late = answerOf(shipments.find((s) => s.packs.shipmentId === LATE)!);
const today = answerOf(shipments.find((s) => s.packs.shipmentId === TODAY)!);
const counts = answerOf(other);

describe('the pair of quantities set side by side', () => {
  it.each([
    ['the last day too soon', late],
    ['the last day counted', counts],
  ])(
    "is the quantity before the first loss and the first loss, with the answer's own figures (%s)",
    (_, answer) => {
      const first = answer.packs.firstLoss!;
      const pair = pairOf(answer)!;
      expect(pair.safe).toBe(first - 1);
      expect(pair.first).toBe(first);
      expect(pair.safeStep).toEqual(stepAt(answer.packs.steps, first - 1));
      expect(pair.firstStep).toEqual(stepAt(answer.packs.steps, first));
      // What the pair is there to show: none short before it, some at it, and the net the same at both.
      expect(pair.safeStep.ordersLost).toBe(0);
      expect(pair.firstStep.ordersLost).toBeGreaterThan(0);
      expect(pair.firstStep.netOrders).toBe(pair.safeStep.netOrders);
    },
  );

  it('is null where no quantity costs a ready order, where none is first, and where the first pack already does', () => {
    expect(today.packs.firstLoss).toBeNull();
    expect(pairOf(today)).toBeNull();
    expect(pairOf({ ...late, packs: { ...late.packs, firstLoss: null } })).toBeNull();
    const steps: PacksStep[] = late.packs.steps.map((s) => ({ ...s }));
    expect(pairOf({ ...late, packs: { ...late.packs, steps, firstLoss: 1 } })).toBeNull();
  });
});

describe('the order the first loss makes short', () => {
  const at120 = shipments.find((s) => s.packs.shipmentId === LATE)!.at.find((a) => a.quantity === 120)!;

  it('names the one nearest the front of the queue and counts the rest', () => {
    const one = at120.lost.orders[0];
    const three: PacksAt = {
      ...at120,
      lost: {
        total: 7,
        more: 4,
        orders: [
          { ...one, orderId: 'b', position: one.position + 9 },
          { ...one, orderId: 'a', position: one.position - 5 },
          { ...one, orderId: 'c', position: one.position + 2 },
        ],
      },
    };
    const short = madeShortOf(three)!;
    expect(short.order.orderId).toBe('a');
    expect(short.more).toBe(6);
  });

  it.each([
    ['the last day too soon', at120],
    ['the last day counted', other.at.find((a) => a.quantity === 120)!],
  ])("is the answer's one order, with none more (%s)", (_, at) => {
    const short = madeShortOf(at)!;
    expect(short.order).toEqual(at.lost.orders[0]);
    expect(short.more).toBe(at.lost.total - 1);
  });

  it('is null where the quantity makes none short', () => {
    const at6 = shipments.find((s) => s.packs.shipmentId === LATE)!.at.find((a) => a.quantity === 6)!;
    expect(at6.lost.orders).toEqual([]);
    expect(madeShortOf(at6)).toBeNull();
  });
});
