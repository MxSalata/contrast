// The strip over the slider of "How many packs are enough?": for every quantity of the shipment, how many orders that are
// ready now become short, drawn from the runs of equal figures the packs answer already holds, and the few quantities
// around the first loss that the strip is too thin to show on a phone, magnified beside it. Nothing here asks the
// instance again: every figure is the answer's own.
import type { PacksStep } from '@/api/types';

/** A run of quantities at which the same number of ready orders become short, more than none. */
export type StripBar = { from: number; to: number; lost: number };

/** One quantity of the magnified few, and how many ready orders it makes short. */
export type InsetCell = { quantity: number; lost: number };

/** What the strip draws: its bars, the most any quantity makes short, and the magnified few where there are any. */
export type Strip = { bars: StripBar[]; most: number; inset: InsetCell[] | null };

/** The most quantities the magnified few hold: the last before the first loss up to where the losses never stop. */
export const INSET_MOST = 8;

type PacksOfAnswer = {
  fullQuantity: number;
  firstLoss: number | null;
  lossAtEveryQuantityFrom: number | null;
  steps: Pick<PacksStep, 'from' | 'to' | 'ordersLost'>[];
};

/**
 * The strip of one shipment's answer, or null where no quantity makes a ready order short (a flat strip says nothing
 * the sentence under the control does not). Neighbouring runs with the same count are one bar. The magnified few run
 * from the last quantity before the first loss to the first from which some ready order is short at every quantity,
 * where there is a quantity between them that makes none short again and they are at most `INSET_MOST`.
 */
export function packsStrip(p: PacksOfAnswer): Strip | null {
  const { fullQuantity: full, firstLoss: first, lossAtEveryQuantityFrom: every, steps } = p;
  if (first === null || full <= 0) return null;
  const bars: StripBar[] = [];
  for (const s of steps) {
    if (s.ordersLost <= 0 || s.to < 0 || s.from > full) continue;
    const run = { from: Math.max(s.from, 0), to: Math.min(s.to, full), lost: s.ordersLost };
    const last = bars[bars.length - 1];
    if (last && last.lost === run.lost && last.to + 1 === run.from) last.to = run.to;
    else bars.push(run);
  }
  if (bars.length === 0) return null;
  const most = bars.reduce((n, b) => Math.max(n, b.lost), 0);
  const lostAt = (q: number) => steps.find((s) => s.from <= q && q <= s.to)?.ordersLost ?? 0;
  let inset: InsetCell[] | null = null;
  if (every !== null && first >= 1 && every > first && every - first + 2 <= INSET_MOST) {
    const cells = Array.from({ length: every - first + 2 }, (_, i) => first - 1 + i).map((quantity) => ({
      quantity,
      lost: lostAt(quantity),
    }));
    if (cells.some((c, i) => i > 1 && c.lost === 0)) inset = cells;
  }
  return { bars, most, inset };
}

/** A run of quantities with ready orders short (from `least` to `most` of them), or with none. */
export type LossRun = { from: number; to: number; least: number; most: number };

/**
 * The runs of the strip from the first loss up to (not including) the first quantity from which some ready order is
 * short at every quantity, or up to the whole shipment where there is none: each run either makes none short or makes
 * some short at every quantity it holds, for the words a reader of words hears in place of the strip.
 */
export function lossRuns(p: PacksOfAnswer): LossRun[] {
  const { fullQuantity: full, firstLoss: first, lossAtEveryQuantityFrom: every, steps } = p;
  if (first === null) return [];
  const end = (every ?? full + 1) - 1;
  const runs: LossRun[] = [];
  for (const s of steps) {
    const from = Math.max(s.from, first);
    const to = Math.min(s.to, end);
    if (from > to) continue;
    const last = runs[runs.length - 1];
    if (last && last.to + 1 === from && (last.most === 0) === (s.ordersLost === 0)) {
      last.to = to;
      last.least = Math.min(last.least, s.ordersLost);
      last.most = Math.max(last.most, s.ordersLost);
    } else runs.push({ from, to, least: s.ordersLost, most: s.ordersLost });
  }
  return runs;
}

/** The quantity under a point along the strip, as the slider under it puts quantities (half a thumb in at either end). */
export function quantityAt(x: number, width: number, thumb: number, full: number): number {
  const span = width - thumb;
  if (span <= 0 || full <= 0) return 0;
  return Math.min(Math.max(Math.round(((x - thumb / 2) / span) * full), 0), full);
}
