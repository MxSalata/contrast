// The two lots of the scan preview and what the packing list's scan bar says of them, from a next-lot answer: the lot
// to use first, the later lot whose scan is refused, and the refusal in the scan bar's own sentence (its answerWords).
// Also the reader's newest release that stands, whose packing list the link under the next lot's row opens instead.
import type { PickAnswer } from '@/api/picks';
import type { LotView, NextLotResponse, Release } from '@/api/types';
import { answerWords } from '@/panels/packing/ScanBar';

/** The day of a lot's expiry, as a scan's answer names it. */
const day = (expiry: string) => expiry.slice(0, 10);

/**
 * The two lots of the preview from a next-lot answer: the lot to use first, and the first lot after it in the answer's
 * lots that may ship that has free units and expires on a later day (the test the server's list of lots to try uses).
 * `use` is null where no lot may ship; `later` is null where no such later lot is there.
 */
export function previewLots(answer: NextLotResponse): { use: LotView | null; later: LotView | null } {
  const use = answer.lot && answer.lot.expiry ? answer.lot : null;
  if (!use) return { use: null, later: null };
  const later =
    answer.candidates.find(
      (l) => l.lotId !== use.lotId && l.freeQuantity > 0 && !!l.expiry && day(l.expiry) > day(use.expiry!),
    ) ?? null;
  return { use, later };
}

/**
 * What the scan bar says when a scan of `later` is refused because `use` expires first: its own sentence, from the
 * two lots as such a refusal names them.
 */
export function laterRefused(use: LotView, later: LotView, partName: string, planningDate: string): string {
  const lot = (l: LotView) => ({
    lotId: l.lotId,
    partId: l.partId,
    partName,
    expiry: l.expiry ? day(l.expiry) : null,
    status: l.status,
  });
  // The fields of a refusal the sentence is made from; nothing is sent, so the answer has no context or trace.
  const refusal = {
    result: 'refused',
    reason: 'earlier_lot_first',
    pick: null,
    order: null,
    lot: lot(later),
    useLot: lot(use),
  } as unknown as PickAnswer;
  return answerWords(refusal, null, planningDate);
}

/** The newest release that stands (not cancelled), or null. */
export function standingRelease(items: Release[] | undefined): Release | null {
  const standing = (items ?? []).filter((r) => r.state === 'released');
  standing.sort((a, b) => b.approvedAt.localeCompare(a.approvedAt));
  return standing[0] ?? null;
}
