// The grey line under a shortage once packs of its ingredient have been received: the receipt first, then what the
// delivery still on its way frees on top of it and the ready orders it leaves short. Without the receipt named, the
// delivery's new figures (smaller than before the receipt, since the received packs already freed orders) would read as
// a change with no reason. Every quantity, day and figure comes from the shortage's own answer.
import { count, dateOf, packSize, sentenceDate, unitsName } from '@/api/format';
import type { ShortageDetail } from '@/api/types';
import type { LinePiece } from './firstLine';
import * as B from './words';

type Receipt = ShortageDetail['evidence']['receipts'][number];

/** The last receipt of the shortage's ingredient recorded in this workspace, with its quantity of it; null where none. */
export function lastReceiptOf(detail: ShortageDetail): { receipt: Receipt; quantity: number } | null {
  const partId = detail.shortage.partId;
  const held = detail.evidence.receipts.filter((r) => r.lines.some((l) => l.partId === partId));
  const receipt = held.at(-1);
  if (!receipt) return null;
  const quantity = receipt.lines.filter((l) => l.partId === partId).reduce((n, l) => n + l.quantity, 0);
  return quantity > 0 ? { receipt, quantity } : null;
}

const lowerFirst = (s: string) => s.charAt(0).toLowerCase() + s.slice(1);

/**
 * The receipt as the line opens: "With today's 117 packs received, " where it was received on the planning date, else
 * "With the 117 packs received Thu 10 Dec, "; with the unit where `units` is set.
 */
function receivedOpening(detail: ShortageDetail, receipt: Receipt, quantity: number, units: boolean): string {
  const name = detail.shortage.partName;
  const unit = quantity === 1 && packSize(name) !== null ? 'pack' : unitsName(name);
  const what = units ? `${count(quantity)} ${unit}` : count(quantity);
  const planningDate = detail.context.planningDate;
  return dateOf(receipt.receivedDate) === planningDate
    ? B.withTodaysReceived(what)
    : B.withReceivedOn(what, sentenceDate(receipt.receivedDate, planningDate));
}

/**
 * The grey line after a receipt, longest form first, where the shortage's answer holds a receipt of its ingredient:
 * "With today's 117 packs received, the late 440 packs free 48 more orders, but leave 9 ready orders short.", then
 * "With today's 117 received, the late 440 free 48 more, leave 9 ready short.". `deliveryName` names the delivery on its
 * way as the line's plain form does ("The late 440 packs", or "The late 440" without the unit), `quantity` is its
 * quantity of the ingredient and `effect` what its receipt would change. Null where no receipt of the ingredient is in
 * the answer, so the line keeps its plain form.
 */
export function receivedForms(
  detail: ShortageDetail,
  deliveryName: (units: boolean) => string,
  quantity: number,
  effect: { gained: number; lost: number },
): LinePiece[][] | null {
  const last = lastReceiptOf(detail);
  if (!last) return null;
  const form = (short: boolean): LinePiece[] => {
    const head =
      receivedOpening(detail, last.receipt, last.quantity, !short) +
      `${lowerFirst(deliveryName(!short))} ${B.freesMore(quantity, effect.gained, !short)}`;
    if (effect.lost === 0) return [{ text: `${head}, ${B.NONE_LOST}.` }];
    // The cost from its verb on, drawn apart: "but " stays with the sentence, "leave 9 ready orders short" is the cost.
    return [
      { text: `${head}, ${short ? '' : B.BUT_LEAVE.slice(0, B.BUT_LEAVE.lastIndexOf(B.LEAVE))}` },
      {
        text: `${B.LEAVE}${short ? B.readyLeftShortShort(effect.lost) : B.readyOrdersLeftShort(effect.lost)}`,
        lost: true,
      },
      { text: '.' },
    ];
  };
  return [form(false), form(true)];
}
