import { afterEach, describe, expect, it, vi } from 'vitest';
import { getShortage } from '@/api/client';
import type { InboundView, ShortageDetail } from '@/api/types';
import { mockApi } from '@/devmock/testing';
import { firstLateShipment } from '@/panels/shortage/FixBlock';
import { lineText } from './firstLine';
import { lastReceiptOf, receivedForms } from './receivedLine';
import * as B from './words';

const EPISODE = 'se-1-PART001-1';

afterEach(() => {
  vi.unstubAllGlobals();
});

const qty = (d: ShortageDetail, s: InboundView) =>
  s.lines.filter((l) => l.partId === d.shortage.partId).reduce((n, l) => n + l.quantity, 0);

/**
 * The Friday shortage of candy canes as the mock answers it, after the receipt of today's shipment: that shipment is
 * no longer on its way, the answer holds its receipt, and the late shipment's effect is the one worked out on top of
 * it (the figures given, as an instance answers them after the receipt).
 */
async function afterReceipt(
  effect: { gained: number; lost: number },
  receivedDate?: string,
): Promise<{ d: ShortageDetail; late: InboundView; received: number }> {
  mockApi();
  const friday = await getShortage(EPISODE);
  const today = friday.evidence.inbound.find((s) => s.eta.slice(0, 10) === friday.context.planningDate)!;
  const received = qty(friday, today);
  const inbound = friday.evidence.inbound
    .filter((s) => s.shipmentId !== today.shipmentId)
    .map((s) =>
      s.pastCommitted
        ? {
            ...s,
            whatItFrees: { ...s.whatItFrees, ordersGained: effect.gained, ordersLost: effect.lost },
          }
        : s,
    );
  const d: ShortageDetail = {
    ...friday,
    evidence: {
      ...friday.evidence,
      inbound,
      receipts: [
        {
          receiptId: 'rc-1-1',
          kind: 'dock',
          shipmentId: today.shipmentId,
          supplierName: today.supplierName,
          receivedDate: receivedDate ?? friday.context.planningDate,
          recordedAt: `${friday.context.planningDate}T15:00:00Z`,
          label: null,
          lines: today.lines.map((l) => ({
            lotId: `rc-1-1.${l.partId}`,
            partId: l.partId,
            partName: friday.shortage.partName,
            quantity: l.quantity,
            expiryDate: '2028-12-31',
          })),
        },
      ],
    },
  };
  return { d, late: firstLateShipment(d)!, received };
}

/** The late shipment as the line's plain form names it: "The late 440 packs", or "The late 440". */
const lateName = (d: ShortageDetail, late: InboundView) => (units: boolean) =>
  B.lateDelivery(units ? `${qty(d, late)} packs` : String(qty(d, late)));

describe('the grey line after a receipt', () => {
  it("says the receipt first, so the late shipment's new figures read as on top of it", async () => {
    const { d, late, received } = await afterReceipt({ gained: 48, lost: 9 });
    expect(received).toBe(117);
    expect(qty(d, late)).toBe(440);
    const forms = receivedForms(d, lateName(d, late), qty(d, late), { gained: 48, lost: 9 })!;
    expect(forms.map(lineText)).toEqual([
      "With today's 117 packs received, the late 440 packs free 48 more orders, but leave 9 ready orders short.",
      "With today's 117 received, the late 440 free 48 more, leave 9 ready short.",
    ]);
    // The cost is drawn apart, from its verb on; "but" stays with the sentence before it.
    expect(forms[0].filter((p) => p.lost).map((p) => p.text)).toEqual(['leave 9 ready orders short']);
    expect(forms[1].filter((p) => p.lost).map((p) => p.text)).toEqual(['leave 9 ready short']);
  });

  it('takes every figure from the answer', async () => {
    const { d, late } = await afterReceipt({ gained: 1, lost: 1 });
    const forms = receivedForms(d, lateName(d, late), qty(d, late), { gained: 1, lost: 1 })!;
    expect(lineText(forms[0])).toBe(
      "With today's 117 packs received, the late 440 packs free 1 more order, but leave 1 ready order short.",
    );
  });

  it('names the day of a receipt made on another day, and says none is lost where none is', async () => {
    const { d, late } = await afterReceipt({ gained: 30, lost: 0 }, '2026-12-10');
    expect(d.context.planningDate).toBe('2026-12-11');
    const forms = receivedForms(d, lateName(d, late), qty(d, late), { gained: 30, lost: 0 })!;
    expect(forms.map(lineText)).toEqual([
      'With the 117 packs received Thu 10 Dec, the late 440 packs free 30 more orders, none lost.',
      'With the 117 received Thu 10 Dec, the late 440 free 30 more, none lost.',
    ]);
    expect(forms[0].some((p) => p.lost)).toBe(false);
  });

  it('keeps the plain form where the answer holds no receipt of the ingredient', async () => {
    mockApi();
    const d = await getShortage(EPISODE);
    expect(d.evidence.receipts).toEqual([]);
    expect(lastReceiptOf(d)).toBeNull();
    const late = firstLateShipment(d)!;
    expect(receivedForms(d, lateName(d, late), qty(d, late), { gained: 104, lost: 9 })).toBeNull();
  });
});
