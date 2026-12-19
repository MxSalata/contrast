// The two quantities set side by side under the packs control's figures: the last before the first ready order becomes
// short, and the first that makes one short. Every figure comes from the answer; nothing here holds one.
import type { PacksAt, PacksStep, ShortagePacks } from '@/api/types';
import { canCompare, stepAt } from './packs';

/** The last quantity that costs no ready order and the first that does, each with its figures from the answer. */
export type PacksPair = { safe: number; first: number; safeStep: PacksStep; firstStep: PacksStep };

/**
 * The pair, where the answer has one: a first quantity that makes a ready order short, after at least one pack that
 * does not, at the stop "Compare" goes to. Null where no quantity costs a ready order, where the first pack already
 * does, or where the answer lacks the figures of either quantity.
 */
export function pairOf(answer: ShortagePacks): PacksPair | null {
  const first = answer.packs.firstLoss;
  if (first === null || first - 1 < 1 || !canCompare(answer)) return null;
  const safeStep = stepAt(answer.packs.steps, first - 1);
  const firstStep = stepAt(answer.packs.steps, first);
  if (!safeStep || !firstStep) return null;
  return { safe: first - 1, first, safeStep, firstStep };
}

type Lost = PacksAt['lost']['orders'][number];

/**
 * The order to name of those a quantity makes short: the one nearest the front of the queue, and how many more it makes
 * short besides (the answer's whole count, not only those its list holds). Null where it makes none short.
 */
export function madeShortOf(at: PacksAt): { order: Lost; more: number } | null {
  const orders = at.lost.orders;
  if (orders.length === 0) return null;
  const order = orders.reduce((a, b) => (b.position < a.position ? b : a));
  return { order, more: Math.max(at.lost.total - 1, 0) };
}
