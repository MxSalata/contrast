import { afterEach, describe, expect, it, vi } from 'vitest';
import { getShortage } from '@/api/client';
import type { PacksStep } from '@/api/types';
import { mockApi } from '@/devmock/testing';
import fixture from '@/devmock/packs.json';
import { dueNowFreed } from './packs';
import counted from './packs-counts.json';
import {
  captionKind,
  centreOf,
  NUMBER_GAP,
  PAIR_GAP,
  placeTrack,
  stopKind,
  trackStops,
  type TrackStop,
} from './packsTrack';

const LATE = 'd9882c88-e199-4d8b-a7c6-42243814230c';
const TODAY = 'a91f55ee-528e-43a5-9dfc-97b445ea05e6';
type Answer = Parameters<typeof trackStops>[0];
const late = fixture.shipments.find((s) => s.packs.shipmentId === LATE)! as unknown as Answer;
const today = fixture.shipments.find((s) => s.packs.shipmentId === TODAY)! as unknown as Answer;
const other = counted as unknown as Answer;
/** The late 440 under each reading of the 21st day: the start's default, too soon, and counts. */
const READINGS: [string, Answer][] = [
  ['too soon', late],
  ['counts', other],
];

afterEach(() => vi.unstubAllGlobals());

/** The orders due now short of candy canes, as the development data's shortage counts them. */
async function shortDueNow(): Promise<number> {
  mockApi();
  const blocked = (await getShortage('se-1-PART001-1')).shortage.figures.blockedOrders;
  return blocked.overdue + blocked.today;
}

const step = (steps: PacksStep[], q: number) => steps.find((s) => s.from <= q && q <= s.to)!;

describe('the marks on the track', () => {
  it.each(READINGS)('marks the late 440 at the answer’s four quantities (%s)', async (_, answer) => {
    const n = await shortDueNow();
    const due = dueNowFreed(answer.packs.steps)!;
    const first = answer.packs.firstLoss!;
    const stops = trackStops(answer, n);
    expect(stops.map(stopKind)).toEqual(['due', 'safe', 'loss', 'whole']);
    expect(stops.map((s) => s.quantity)).toEqual([due.quantity, first - 1, first, answer.packs.fullQuantity]);
    // What the captions are measured against: the orders due now the first mark frees, of those short, and the ready
    // orders the first loss makes short, each read from the answer.
    expect(stops[0]).toMatchObject({ freed: due.freed, shortDueNow: n });
    expect(stops[2]!.lost).toBe(step(answer.packs.steps, first).ordersLost);
    expect(stops.map(captionKind)).toEqual(['due', null, 'loss', 'whole']);
  });

  it('marks today’s 117 at the fewest that free the orders due now and at the whole, with no loss', async () => {
    const n = await shortDueNow();
    expect(today.packs.firstLoss).toBeNull();
    const stops = trackStops(today, n);
    expect(stops.map(stopKind)).toEqual(['due', 'whole']);
    expect(stops.map((s) => s.quantity)).toEqual([
      dueNowFreed(today.packs.steps)!.quantity,
      today.packs.fullQuantity,
    ]);
  });

  it('makes one mark of two kinds on one quantity, and sorts a fewest above the first loss after it', () => {
    const at = (from: number, to: number, gainedDueNow: number, ordersLost: number): PacksStep =>
      ({ from, to, gainedDueNow, ordersLost, ordersGained: gainedDueNow, netOrders: 0 }) as PacksStep;
    // The orders due now are all freed only at the first loss: one mark, known by the loss.
    const same = trackStops(
      { packs: { fullQuantity: 50, firstLoss: 30, steps: [at(0, 29, 0, 0), at(30, 50, 2, 1)] } },
      2,
    );
    expect(same.map((s) => [s.quantity, s.kinds])).toEqual([
      [29, ['safe']],
      [30, ['loss', 'due']],
      [50, ['whole']],
    ]);
    expect(captionKind(same[1]!)).toBe('loss');
    // They are freed only above it: the fewest sorts after the loss.
    const above = trackStops(
      {
        packs: {
          fullQuantity: 50,
          firstLoss: 10,
          steps: [at(0, 9, 0, 0), at(10, 39, 0, 1), at(40, 50, 1, 1)],
        },
      },
      1,
    );
    expect(above.map((s) => [s.quantity, stopKind(s)])).toEqual([
      [9, 'safe'],
      [10, 'loss'],
      [40, 'due'],
      [50, 'whole'],
    ]);
    // A shipment that frees nothing: the whole alone.
    expect(trackStops({ packs: { fullQuantity: 20, firstLoss: null, steps: [at(0, 20, 0, 0)] } }, 0)).toEqual(
      [{ quantity: 20, kinds: ['whole'] }],
    );
  });
});

describe('where the marks stand', () => {
  const stops = trackStops(late, 3);
  const words = [24, 32, 32, 32];

  it('centres each mark where the browser draws the thumb at its quantity', () => {
    const placed = placeTrack({
      stops,
      full: 440,
      width: 699,
      thumb: 20,
      numberWidths: words,
      captionWidths: [130, null, 210, 110],
      gap: 12,
    });
    for (const s of placed.stops) expect(s.centre).toBeCloseTo(10 + (s.quantity / 440) * 679, 1);
    expect(centreOf(0, 440, 699, 20)).toBe(10);
    expect(centreOf(440, 440, 699, 20)).toBe(689);
    expect(placed.mode).toBe('positioned');
    const [due, safe, loss, whole] = placed.stops as (TrackStop & { numberLeft: number; centre: number })[];
    // 119 and 120 either side of the middle of their two marks, PAIR_GAP apart.
    const middle = (safe!.centre + loss!.centre) / 2;
    expect(safe!.numberLeft + 32).toBeCloseTo(middle - PAIR_GAP / 2, 5);
    expect(loss!.numberLeft).toBeCloseTo(middle + PAIR_GAP / 2, 5);
    // The 8 centred on its mark; the whole kept inside the track's right end.
    expect(due!.numberLeft).toBeCloseTo(due!.centre - 12, 5);
    expect(whole!.numberLeft).toBe(699 - 32);
    // Captions: the first mark's centred and kept inside the left end, the loss's just after its mark, the whole's
    // ending under it.
    expect(placed.stops.map((s) => s.captionLeft)).toEqual([0, null, loss!.centre + 2, 699 - 110]);
  });

  it('folds the captions into a legend where two would overlap, and keeps the numbers', () => {
    const placed = placeTrack({
      stops,
      full: 440,
      width: 328,
      thumb: 20,
      numberWidths: words,
      captionWidths: [130, null, 210, 110],
      gap: 12,
    });
    expect(placed.mode).toBe('legend');
  });

  it('falls back to the worded buttons where two numbers would overlap', () => {
    const placed = placeTrack({
      stops,
      full: 440,
      width: 120,
      thumb: 20,
      numberWidths: words,
      captionWidths: [130, null, 210, 110],
      gap: 12,
    });
    expect(placed.mode).toBe('buttons');
    // A number wider than the room left before the next one, NUMBER_GAP apart at the least.
    const tight = placeTrack({
      stops: [
        { quantity: 10, kinds: ['due'] },
        { quantity: 30, kinds: ['whole'] },
      ],
      full: 30,
      width: 100,
      thumb: 20,
      numberWidths: [40, 40],
      captionWidths: [null, null],
      gap: 12,
    });
    expect(tight.stops[1]!.numberLeft - (tight.stops[0]!.numberLeft + 40)).toBeLessThan(NUMBER_GAP);
    expect(tight.mode).toBe('buttons');
  });

  it('draws the worded buttons on a track with no width yet', () => {
    expect(
      placeTrack({
        stops,
        full: 440,
        width: 0,
        thumb: 20,
        numberWidths: words,
        captionWidths: [1, null, 1, 1],
        gap: 12,
      }).mode,
    ).toBe('buttons');
  });
});
