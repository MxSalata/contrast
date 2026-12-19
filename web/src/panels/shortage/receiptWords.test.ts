import { describe, expect, it } from 'vitest';
import type { ReceiptPreview, ReceiptPreviewLine } from '@/api/types';
import { boardShortageLine, decidedBeforeReceipt } from '@/api/words';
import { createMockApi } from '@/devmock/api';
import { receiptReference } from '@/devmock/receipts';
import * as R from './receiptWords';

const PLANNING = '2026-12-11';
const ref = receiptReference();

async function previewOf(expiryDate: string): Promise<ReceiptPreview> {
  const api = createMockApi();
  const r = await api.handle(
    new Request('http://localhost/contrast/api/v1/receipts/preview', {
      method: 'POST',
      headers: { 'X-Contrast-Request': '1' },
      body: JSON.stringify({
        shipmentId: ref.shipments.a91f55ee.id,
        lines: [{ partId: 'PART001', quantity: 117, expiryDate }],
      }),
    }),
  );
  return (await r.json()) as ReceiptPreview;
}

const line = (c: Partial<ReceiptPreviewLine>): ReceiptPreviewLine => ({
  partId: 'PART001',
  partName: 'Candy Canes (12 ct)',
  quantity: 117,
  shipped: 117,
  expiryDate: '2027-01-02',
  unitsPicked: 90,
  waitingOrders: 249,
  waitingDueNow: 3,
  suitedOrders: 10,
  suitedDueNow: 3,
  gainedUsingLot: 10,
  earliestBoundary: '2027-01-01',
  everyOrderFrom: '2027-02-15',
  expiredOnArrival: false,
  ...c,
});

describe("the receipt's words", () => {
  it('says what each date suits, in each of its forms', () => {
    expect(R.suitSentence(line({}), PLANNING)).toBe(
      'Packs expiring Sat 2 Jan 2027 keep long enough for 10 of the 249 orders waiting for candy canes, the 3 due now among them; the other 239 need packs that keep longer.',
    );
    expect(R.suitSentence(line({ expiryDate: '2027-01-01', suitedOrders: 3 }), PLANNING)).toBe(
      'Packs expiring Fri 1 Jan 2027 keep long enough only for the 3 waiting orders due now; the other 246 ship later and need packs that keep longer.',
    );
    expect(
      R.suitSentence(line({ expiryDate: '2026-12-31', suitedOrders: 0, suitedDueNow: 0 }), PLANNING),
    ).toBe(
      'Packs expiring Thu 31 Dec 2026 keep long enough for none of the 249 orders waiting for candy canes: the earliest needs packs that keep until Fri 1 Jan 2027.',
    );
    expect(R.suitSentence(line({ expiryDate: '2028-12-31', suitedOrders: 249 }), PLANNING)).toBe(
      'Packs expiring Sun 31 Dec 2028 keep long enough for all 249 orders waiting for candy canes.',
    );
    expect(R.suitSentence(line({ expiryDate: '2026-12-01', expiredOnArrival: true }), PLANNING)).toBe(
      'These packs expired before Fri 11 Dec 2026, the planning date: no order can use them.',
    );
    expect(
      R.suitSentence(
        line({
          partName: 'Peppermint Bark',
          expiryDate: '2027-03-31',
          waitingOrders: 59,
          waitingDueNow: 0,
          suitedOrders: 59,
          suitedDueNow: 0,
        }),
        PLANNING,
      ),
    ).toBe(
      'Peppermint bark expiring Wed 31 Mar 2027 keeps long enough for all 59 orders waiting for peppermint bark.',
    );
  });

  it('agrees with an ingredient that comes without packs, in the guide and the preview', () => {
    const guide = {
      stockLots: 6,
      stockExpiredLots: 1,
      stockEarliestExpiry: '2026-12-27',
      stockLatestExpiry: '2027-01-30',
      dueNowFrom: '2027-01-01',
      everyOrderFrom: '2027-02-10',
      waitingOrders: 54,
      waitingDueNow: 1,
    };
    expect(R.guideLines('Peppermint Bark (8 oz)', guide, PLANNING)).toEqual([
      'Peppermint bark in stock expires from Sun 27 Dec 2026 to Sat 30 Jan 2027 (6 lots), and 1 lot already expired.',
      'The 1 order due now needs peppermint bark that keeps until at least Fri 1 Jan 2027; all 54 orders waiting for peppermint bark, until Wed 10 Feb 2027.',
      "A lot can go in an order only if it keeps until at least 21 days after the order's ship date.",
      'If the peppermint bark carries different dates, enter the earliest.',
    ]);
    expect(R.guideLines('Chocolate Covered Pretzels (8 oz)', guide, PLANNING)[0]).toBe(
      'Chocolate covered pretzels in stock expire from Sun 27 Dec 2026 to Sat 30 Jan 2027 (6 lots), and 1 lot already expired.',
    );
    expect(R.guideLines('Chocolate Covered Pretzels (8 oz)', guide, PLANNING)[3]).toBe(
      'If the chocolate covered pretzels carry different dates, enter the earliest.',
    );
    expect(R.guideLines('Candy Canes (12 ct)', guide, PLANNING)[3]).toBe(
      'If the packs carry different dates, enter the earliest.',
    );
    const bark = { partName: 'Peppermint Bark (8 oz)', waitingOrders: 54, waitingDueNow: 0, suitedDueNow: 0 };
    expect(R.suitSentence(line({ ...bark, suitedOrders: 10 }), PLANNING)).toBe(
      'Peppermint bark expiring Sat 2 Jan 2027 keeps long enough for 10 of the 54 orders waiting for peppermint bark; the other 44 need peppermint bark that keeps longer.',
    );
    expect(
      R.suitSentence(line({ ...bark, expiryDate: '2026-12-01', expiredOnArrival: true }), PLANNING),
    ).toBe('This peppermint bark expired before Fri 11 Dec 2026, the planning date: no order can use it.');
    expect(R.overShipment('Peppermint Bark (8 oz)', 70)).toBe(
      'More than this shipment lists (70 peppermint bark): record 70; the extra peppermint bark is not on this shipment.',
    );
  });

  it('names the due-now orders first, and says why orders that cannot use the packs become ready', async () => {
    // The date that suits the orders due now only: their boundary, or the day after when the last day is too soon.
    const p = await previewOf(receiptReference().scenarios.a91_due_now_only.lines[0].expiryDate);
    expect(R.gainSentence(p)).toBe(
      'Received with this date, the 117 packs of candy canes make 39 more orders ready: the 3 due now first, Main Street Market, Lakeview Supermarket and Riverbend Pharmacy, then 36 due later.',
    );
    expect(R.cannotUseSentence(p)).toBe(
      'The other 36 cannot use these packs: they become ready because orders ahead of them take these packs, which expire first, and leave the stock that keeps longer for them.',
    );
    expect(R.comparisonSentence(p)).toBe(
      "The table's figure assumed packs that keep long enough for every order. This one uses the date you entered.",
    );
    const all = await previewOf('2028-12-31');
    expect(R.cannotUseSentence(all)).toBeNull();
    expect(R.comparisonSentence(all)).toBeNull();
  });

  it('counts the due-now orders past three, says when all are due later, and when nothing changes', async () => {
    const p = await previewOf('2028-12-31');
    const later = { ...p, change: { ...p.change, gainedDueNow: 0 } };
    expect(R.gainSentence(later)).toBe(
      'Received with this date, the 117 packs of candy canes make 56 more orders ready, all due later.',
    );
    const many = { ...p, change: { ...p.change, gainedDueNow: 5 } };
    expect(R.gainSentence(many)).toBe(
      'Received with this date, the 117 packs of candy canes make 56 more orders ready: the 5 due now first, then 51 due later.',
    );
    const none = await previewOf('2026-12-31');
    expect(R.previewSentences(none, PLANNING)).toEqual([
      'Packs expiring Thu 31 Dec 2026 keep long enough for none of the 249 orders waiting for candy canes: the earliest needs packs that keep until Fri 1 Jan 2027.',
      R.NOTHING_CHANGES,
    ]);
    expect(R.recordLabel(none)).toBe('Record anyway');
    expect(R.recordLabel(p)).toBe('Record receipt');
  });

  it('says "every ready order stays ready" apart from the shortage the receipt opens for orders already waiting', async () => {
    const p = await previewOf('2028-12-31');
    const santas = (ordersBlocked: number, dueNowBlocked: number) => ({
      partId: 'PART008',
      partName: 'Dark Chocolate Santas',
      ordersBlocked,
      dueNowBlocked,
    });
    const opening = (opened: ReturnType<typeof santas>[]) => ({
      ...p.change,
      ordersLost: 0,
      shortages: { ...p.change.shortages, opened },
    });
    // Two sentences with different subjects: the ready orders, then the orders already waiting.
    expect(R.noneShortButOpens(opening([santas(15, 0)]))).toEqual([
      'Every order that is ready now stays ready.',
      'Separately, 15 orders already waiting would also lack dark chocolate Santas: a new shortage opens, none due now.',
    ]);
    expect(R.NONE_BECOMES_SHORT).toBe('Every order that is ready now stays ready.');
    // Where the receipt opens no shortage, the cost stands alone, in the same words.
    expect(R.noneShortButOpens(opening([]))).toBeNull();
    expect(R.previewSentences({ ...p, change: opening([]) }, PLANNING)).toContain(R.NONE_BECOMES_SHORT);
    // One order, and orders due now among them.
    expect(R.noneShortButOpens(opening([santas(1, 1)]))).toEqual([
      'Every order that is ready now stays ready.',
      'Separately, 1 order already waiting would also lack dark chocolate Santas: a new shortage opens, 1 due now.',
    ]);
    // The preview of the 117 packs, as the mock answers it from the reference under the reading the tree holds: where it
    // opens a shortage, the ready orders' sentence and then the waiting orders' sentence, each on its own; where it
    // opens none, the ready orders' sentence alone. Never one joined sentence.
    const opened = ref.scenarios.a91_suits_every_order.shortAfter.find((x) => x.partId === 'PART008');
    const sentences = R.previewSentences(p, PLANNING);
    const at = sentences.indexOf(R.NONE_BECOMES_SHORT);
    expect(at).toBeGreaterThanOrEqual(0);
    expect(sentences.filter((x) => /chocolate Santas/i.test(x) && /ready now/.test(x))).toEqual([]);
    if (opened) {
      expect(sentences[at + 1]).toBe(
        `Separately, ${opened.ordersBlocked} orders already waiting would also lack dark chocolate Santas: a new shortage opens, none due now.`,
      );
      expect(sentences[at + 1]).toMatch(new RegExp(`^Separately, ${opened.ordersBlocked} `));
    } else {
      expect(sentences.filter((x) => /chocolate Santas/i.test(x))).toEqual([]);
    }
    // The cost's own sentence where it stands alone.
    expect(R.costSentence(p.change)).toBe(R.NONE_BECOMES_SHORT);
    const one = santas(1, 1);
    // Where ready orders do become short, or two shortages open, each shortage keeps its own sentence.
    expect(R.noneShortButOpens({ ...p.change, ordersLost: 1 })).toBeNull();
    const two = {
      ...p.change,
      shortages: { ...p.change.shortages, opened: [one, { ...one, partId: 'PART004' }] },
    };
    expect(R.noneShortButOpens(two)).toBeNull();
  });

  it('still says the shortage a receipt closes where it says the one it opens', async () => {
    const p = await previewOf('2028-12-31');
    const santas = {
      partId: 'PART008',
      partName: 'Dark Chocolate Santas',
      ordersBlocked: 15,
      dueNowBlocked: 0,
    };
    const canes = { partId: 'PART001', partName: 'Candy Canes (12 ct)', ordersBlocked: 0, dueNowBlocked: 0 };
    const change = {
      ...p.change,
      ordersLost: 0,
      shortages: { ...p.change.shortages, closed: [canes], opened: [santas] },
    };
    const closing = R.shortageSentences({ ...p, change })[0];
    expect(closing).toMatch(/candy.cane.* would close/i);
    const sentences = R.previewSentences({ ...p, change }, PLANNING);
    expect(sentences).toContain(closing);
    for (const x of R.noneShortButOpens(change)!) expect(sentences).toContain(x);
    // The opened shortage is said once, in the waiting orders' sentence.
    expect(sentences.filter((x) => /chocolate Santas/i.test(x))).toHaveLength(1);
  });

  it('words one order made short with "it", and its due-now count', async () => {
    const p = await previewOf('2028-12-31');
    const one = {
      ...p.change,
      ordersLost: 1,
      netOrders: 55,
      netBaskets: 120,
      lostByDueGroup: { overdue: 0, today: 1, next_7_days: 0, later: 0, total: 1 },
      lostByPart: [{ partId: 'PART004', partName: 'Gingerbread Cookies', orders: 1, baskets: 1 }],
    };
    expect(R.costSentence(one)).toBe(
      '1 that is ready now becomes short of gingerbread cookies, 1 due now, because the gingerbread that keeps long enough for it is now used up by orders ahead of it in the queue. Net: 55 more orders ready, 120 baskets.',
    );
  });

  it('says a lowered or left-out line is no longer expected here, with the count only where it is more than one', () => {
    const canes = 'Candy Canes (12 ct)';
    expect(R.restNotExpected(canes, 117, 116, true)).toBe(
      'This shipment is recorded once: the other pack of candy canes will no longer be expected here.',
    );
    expect(R.restNotExpected(canes, 117, 100, true)).toBe(
      'This shipment is recorded once: the other 17 packs of candy canes will no longer be expected here.',
    );
    expect(R.restNotExpected('Chocolate Covered Pretzels', 60, 0, false)).toBe(
      'This shipment is recorded once: the 60 units of chocolate covered pretzels will no longer be expected here.',
    );
    // An ingredient whose name gives no count is counted in units, never as pieces.
    expect(R.restNotExpected('Peppermint Bark (8 oz)', 440, 70, true)).toBe(
      'This shipment is recorded once: the other 370 units of peppermint bark will no longer be expected here.',
    );
    expect(R.restNotExpected('Peppermint Bark (8 oz)', 70, 69, true)).toBe(
      'This shipment is recorded once: the other unit of peppermint bark will no longer be expected here.',
    );
    expect(R.restNotExpected(canes, 117, 0, false)).toBe(
      'This shipment is recorded once: the 117 packs of candy canes will no longer be expected here.',
    );
  });

  it('writes the lines after the receipt as ruled', () => {
    expect(
      boardShortageLine({
        partName: 'Candy Canes (12 ct)',
        state: 'decision_required',
        blocked: { overdue: 0, today: 0, total: 193 },
        issueState: 'raising',
        decided: null,
        resolvedAt: null,
      }),
    ).toBe('Candy canes short: none due now; 193 orders due later blocked. Checking.');
    expect(decidedBeforeReceipt('10:12', 'ask_dock')).toBe(
      'Decided 10:12, before the receipt: ask the dock.',
    );
  });
});

describe("the receipt's confirmation", () => {
  it('says what became short of the orders that were ready, never "none short"', () => {
    const receipt = {
      receiptId: 'rc-1-1',
      lines: [
        { partId: 'PART001', partName: 'Candy Canes (12 ct)', quantity: 117, expiryDate: '2028-12-31' },
      ],
    } as unknown as Parameters<typeof R.recordedLine>[0];
    const change = (ordersGained: number, ordersLost: number) =>
      ({ ordersGained, ordersLost }) as unknown as Parameters<typeof R.recordedLine>[1];
    const tail =
      'Recorded for planning in this workspace only: nothing is released, and no lot or shipment record in Supply Chain Orchestrator changes.';
    expect(R.recordedLine(receipt, change(56, 0), '10:42 GMT')).toBe(
      'Recorded at 10:42 GMT: 117 packs of candy canes, expiring Sun 31 Dec 2028. The plan was made again: ' +
        `56 more orders ready, and no order that was ready became short. ${tail}`,
    );
    expect(R.recordedLine(receipt, change(113, 10), '10:42 GMT')).toContain(
      ': 113 more orders ready, and 10 that were ready became short. ',
    );
    expect(R.recordedLine(receipt, change(3, 1), '10:42 GMT')).toContain(
      ': 3 more orders ready, and 1 that was ready became short. ',
    );
  });
});

describe('the identifiers after a receipt', () => {
  it('keeps the receipt id out of the received line and the time with its zone in the refusal', () => {
    const receipt = {
      receiptId: 'rc-1-1',
      supplierName: 'Prairie Crunch Snacks',
      receivedDate: '2026-12-11',
      label: null,
      lines: [
        { partId: 'PART001', partName: 'Candy Canes (12 ct)', quantity: 117, expiryDate: '2028-12-31' },
      ],
    } as unknown as Parameters<typeof R.receivedLine>[0];
    expect(R.receivedLine(receipt, receipt.lines[0])).toBe(
      'Prairie Crunch Snacks, 117 packs of candy canes, expiring Sun 31 Dec 2028, received Fri 11 Dec 2026',
    );
    expect(R.alreadyReceived('10:42 GMT')).toBe(
      'This shipment was received at 10:42 GMT. A shipment is received once in a workspace; the board already counts it.',
    );
  });
});

describe("the receipt's confirmation where Contrast adds the lot to the product's inventory", () => {
  const receipt = (lines: number) =>
    ({
      receiptId: 'rc-1-1',
      lines: Array.from({ length: lines }, (_, i) => ({
        partId: `PART00${i + 1}`,
        partName: 'Candy Canes (12 ct)',
        quantity: 117,
        expiryDate: '2028-12-31',
      })),
    }) as unknown as Parameters<typeof R.recordedLine>[0];
  const change = { ordersGained: 56, ordersLost: 0 } as unknown as Parameters<typeof R.recordedLine>[1];
  const today =
    'Recorded for planning in this workspace only: nothing is released, and no lot or shipment record in Supply Chain Orchestrator changes.';

  it('ends with the lot being added where the answer says the receipt writes, and keeps the sentence of today otherwise', () => {
    const adding = R.recordedLine(receipt(1), change, '10:42 GMT', true);
    expect(adding).toBe(
      'Recorded at 10:42 GMT: 117 packs of candy canes, expiring Sun 31 Dec 2028. The plan was made again: ' +
        "56 more orders ready, and no order that was ready became short. Nothing is released. Contrast is adding the packs to Supply Chain Orchestrator's inventory as a lot.",
    );
    expect(adding).not.toContain(today);
    expect(R.recordedLine(receipt(1), change, '10:42 GMT', false).endsWith(` ${today}`)).toBe(true);
    expect(R.recordedLine(receipt(1), change, '10:42 GMT')).toBe(
      R.recordedLine(receipt(1), change, '10:42 GMT', false),
    );
    expect(R.recordedLine(receipt(2), change, '10:42 GMT', true)).toMatch(
      /Contrast is adding the packs to Supply Chain Orchestrator's inventory as lots\.$/,
    );
  });

  it('says in the preview that recording adds the packs as a lot, and that a reset takes it out', () => {
    expect(R.addsToProduct(1)).toBe(
      "Recording also adds these packs to Supply Chain Orchestrator's inventory as a lot. A reset of this workspace takes the lot out again.",
    );
    expect(R.addsToProduct(2)).toBe(
      "Recording also adds these packs to Supply Chain Orchestrator's inventory, one lot for each line. A reset of this workspace takes the lots out again.",
    );
  });
});
