import { describe, expect, it } from 'vitest';
import * as A from './actionWords';
import {
  NEXT_DECISION,
  NOTHING_SENT_OR_RELEASED,
  askedShipment,
  decidedHint,
  decisionSaved,
  issueDetail,
  nextAct,
  receiptDetail,
  recordReceiptOf,
  sameShipmentDock,
  sameShipmentSupplier,
  serviceNote,
  stillShortLater,
  supplierPacksLine,
  zonedDecided,
} from './afterWords';
import { ACTION_TIME_TITLE } from '@/api/words';
import * as P from './words';

describe('the shortage view after an act settles', () => {
  it('says the decision is saved and frees no order by itself, in place of the issue id', () => {
    // The orders due now first, as the board counts them, then the orders that wait for the part on all dates.
    const canes = 'Candy Canes (12 ct)';
    expect(decisionSaved({ overdue: 0, today: 3, total: 249 }, canes)).toBe(
      'Your decision is saved. The 3 orders due now stay short at least until packs are recorded (249 orders wait for candy canes on all dates).',
    );
    expect(decisionSaved({ overdue: 1, today: 0, total: 1 }, canes)).toBe(
      'Your decision is saved. The order due now stays short at least until packs are recorded.',
    );
    expect(decisionSaved({ overdue: 2, today: 1, total: 3 }, canes)).toBe(
      'Your decision is saved. The 3 orders due now stay short at least until packs are recorded.',
    );
    // None due now: the orders due later, with no count of due-now orders that would read as zero.
    expect(decisionSaved({ overdue: 0, today: 0, total: 193 }, canes)).toBe(
      'Your decision is saved. The 193 orders due later stay short at least until packs are recorded.',
    );
    expect(decisionSaved({ overdue: 0, today: 0, total: 1 }, canes)).toBe(
      'Your decision is saved. The order due later stays short at least until packs are recorded.',
    );
    expect(decisionSaved({ overdue: 0, today: 0, total: 0 }, canes)).toBe('Your decision is saved.');
    expect(decisionSaved({ overdue: 0, today: 1200, total: 1500 }, canes)).toContain(
      'The 1,200 orders due now stay',
    );
    expect(decisionSaved({ overdue: 0, today: 1200, total: 1500 }, canes)).toContain(
      '(1,500 orders wait for candy canes on all dates)',
    );
  });

  it('says a shortage left for later orders only, with no decision asked for in its line', () => {
    expect(stillShortLater('Candy Canes (12 ct)', 193)).toBe(
      'Candy canes: still short for 193 later orders.',
    );
    expect(stillShortLater('Dark Chocolate Santas', 1)).toBe(
      'Dark chocolate Santas: still short for 1 later order.',
    );
    expect(stillShortLater('Candy Canes (12 ct)', 193)).not.toMatch(/Decision needed/);
  });

  it('names each identifier whole in what Details holds', () => {
    const uid = 'B8E55AC9-1C2D-4E5F-8A9B-0C1D2E3F4A5B';
    expect(issueDetail(uid)).toBe(`Issue ${uid}, closed in Supply Chain Orchestrator`);
    expect(receiptDetail('rc-1-1')).toBe('Receipt: rc-1-1');
  });

  it("puts the zone's short name after the time of the answer's own decided sentence", () => {
    const at = '2026-12-11T20:25:00Z';
    expect(
      zonedDecided(
        "Decided 20:25: ask the dock about Prairie Crunch Snacks' 117 packs.",
        at,
        'Europe/London',
      ),
    ).toBe("Decided 20:25 GMT: ask the dock about Prairie Crunch Snacks' 117 packs.");
    expect(
      zonedDecided('Decided 15:25: hold the blocked orders and review tomorrow.', at, 'America/New_York'),
    ).toBe('Decided 15:25 EST: hold the blocked orders and review tomorrow.');
    // A sentence that does not start with the decision's own time is left as it is.
    expect(zonedDecided('Decided 09:00: ask the dock.', at, 'Europe/London')).toBe(
      'Decided 09:00: ask the dock.',
    );
  });
});

describe('the expiry a figure of an undelivered shipment assumes, said beside it', () => {
  it('in the line under the tiles', () => {
    expect(P.resultBasis('117 packs of candy canes', 'Prairie Crunch Snacks')).toBe(
      'If the 117 packs of candy canes from Prairie Crunch Snacks are received, assuming they keep long enough for every order; recording the receipt asks their expiry date.',
    );
  });

  it('under two shipments side by side', () => {
    expect(A.BOTH_BASIS).toBe(
      'Each as if received alone, assuming the packs keep long enough for every order; recording a receipt asks their expiry date.',
    );
  });

  it('under "How many packs are enough?"', () => {
    expect(P.packsBasis('Candy Canes (12 ct)', false)).toBe(
      'Each figure is what that many packs would change if received, assuming they keep long enough for every order; recording the receipt asks their expiry date.',
    );
    expect(P.packsBasis('Candy Canes (12 ct)', true)).toBe(
      "Each figure is what that many packs would change if received, assuming they keep long enough for every order, the shipment's other ingredients received in full; recording the receipt asks their expiry date.",
    );
  });

  it('never says the figure is "after a verified receipt" without the assumption', () => {
    for (const s of [
      P.resultBasis('117 packs', 'X'),
      A.BOTH_BASIS,
      P.packsBasis('Candy Canes (12 ct)', false),
    ])
      expect(s).not.toContain('after a verified receipt');
  });
});

describe('after a decision, the one line and the solid button', () => {
  it('names the act each option leaves to the reader, then what the decision did not do', () => {
    // The act the decision leaves to the reader, with the act of the solid button under it, so the two agree.
    expect(nextAct('ask_dock', 'record-receipt')).toBe(
      'Next: ask the dock yourself, then record the receipt when the shipment is in.',
    );
    expect(nextAct('chase_supplier', 'record-receipt')).toBe(
      'Next: ask the supplier yourself, then record the receipt when the shipment is in.',
    );
    expect(nextAct('ask_dock', 'review-release')).toBe(
      "Next: ask the dock yourself, and review today's release.",
    );
    expect(nextAct('chase_supplier', 'review-release')).toBe(
      "Next: ask the supplier yourself, and review today's release.",
    );
    expect(nextAct('hold_review', 'review-release')).toBe(
      "Next: review today's release, and look at this shortage again tomorrow.",
    );
    expect(nextAct('hold_review', 'record-receipt')).toBe(
      'Next: record the receipt when the shipment is in, and look at this shortage again tomorrow.',
    );
    expect(NOTHING_SENT_OR_RELEASED).toBe('The decision sent no message and released no order.');
  });

  it('speaks of the decision only, so the line stays true once orders are released through Contrast', () => {
    expect(NOTHING_SENT_OR_RELEASED).toMatch(/^The decision /);
    expect(NOTHING_SENT_OR_RELEASED).not.toMatch(/Contrast/);
  });

  it('names the receipt as the packs control names the shipment, with its unit', () => {
    expect(recordReceiptOf("today's 117", 'packs', 117)).toBe("Record receipt of today's 117 packs");
    expect(recordReceiptOf('the late 440', 'packs', 440)).toBe('Record receipt of the late 440 packs');
    expect(recordReceiptOf("Prairie Crunch Snacks' 117", 'packs', 117)).toBe(
      "Record receipt of Prairie Crunch Snacks' 117 packs",
    );
    expect(recordReceiptOf("today's 1", 'packs', 1)).toBe("Record receipt of today's 1 pack");
    expect(recordReceiptOf("today's 1,200", 'toffee', 1200)).toBe("Record receipt of today's 1,200 toffee");
  });

  it("puts what asks for the next decision in the Decided line's explanation, after what its time is", () => {
    expect(decidedHint).toBe(`${ACTION_TIME_TITLE} ${NEXT_DECISION}`);
    expect(decidedHint).toBe(
      "The real time in the warehouse's time zone; the plan is for the snapshot's day. A new decision is asked for after a receipt, the next day's review or a change in the evidence.",
    );
  });
});

describe('two options about one shipment', () => {
  it('say what each act is: the dock first, because it may be in; the supplier if it is not', () => {
    expect(sameShipmentDock('2 days late')).toBe('2 days late: may already be at the dock');
    expect(sameShipmentSupplier(67)).toBe('If not at the dock: ask for a date · 67% on time');
    expect(sameShipmentSupplier(null)).toBe('If not at the dock: ask for a date');
  });
});

describe('"Not here yet": the messages after the dock is asked', () => {
  it("words the supplier's quantities from the packs answer", () => {
    expect(supplierPacksLine({ dueQuantity: 8, freed: 3, dueNow: 3, lastSafe: 119, full: 440 })).toBe(
      'If part of it can come sooner: 8 packs would clear our 3 orders due now, and up to 119 packs no order that is ready now becomes short.',
    );
    // Where no quantity makes a ready order short, the whole shipment is the most.
    expect(supplierPacksLine({ dueQuantity: 8, freed: 3, dueNow: 3, lastSafe: 117, full: 117 })).toBe(
      'If part of it can come sooner: 8 packs would clear our 3 orders due now, and all 117 leave every order that is ready now ready.',
    );
    expect(supplierPacksLine({ dueQuantity: 1, freed: 1, dueNow: 2, lastSafe: 1, full: 40 })).toBe(
      'If part of it can come sooner: 1 pack would free 1 of our 2 orders due now, and up to 1 pack no order that is ready now becomes short.',
    );
    expect(supplierPacksLine({ dueQuantity: 5, freed: 1, dueNow: 1, lastSafe: 9, full: 40 })).toContain(
      'would clear our order due now',
    );
    // Where the first pack already makes a ready order short, no safe quantity is named.
    expect(supplierPacksLine({ dueQuantity: 3, freed: 2, dueNow: 2, lastSafe: 0, full: 40 })).toBe(
      'If part of it can come sooner: 3 packs would clear our 2 orders due now.',
    );
    // Nothing due now freed: no sentence.
    expect(supplierPacksLine({ dueQuantity: null, freed: 0, dueNow: 3, lastSafe: 119, full: 440 })).toBe('');
  });

  it('names the supplier once in its line, whichever shipment the chase option names', () => {
    expect(askedShipment('the late 440', 'Cocoa Ridge Chocolatiers')).toBe('the late 440');
    expect(askedShipment("today's 117", 'Northpole Candy')).toBe("today's 117");
    expect(askedShipment("Cocoa Ridge Chocolatiers' 280", 'Cocoa Ridge Chocolatiers')).toBe('the 280');
    expect(askedShipment("Northpole Candy's 117", 'Northpole Candy')).toBe('the 117');
  });

  it('names the orders due now that stay short for customer service, by store and queue place', () => {
    const three = [
      { customerName: 'Lakeview Supermarket', position: 93 },
      { customerName: 'Main Street Market', position: 92 },
      { customerName: 'Riverbend Pharmacy', position: 95 },
    ];
    expect(serviceNote('Candy Canes (12 ct)', 3, three)).toBe(
      '3 orders due now are short of candy canes and cannot be packed until more arrive: Main Street Market (queue 92), Lakeview Supermarket (queue 93) and Riverbend Pharmacy (queue 95). The packs we expected have not arrived yet.',
    );
    expect(serviceNote('Candy Canes (12 ct)', 1, three.slice(0, 1))).toBe(
      '1 order due now is short of candy canes and cannot be packed until more arrive: Lakeview Supermarket (queue 93). The packs we expected have not arrived yet.',
    );
    // Where the answer lists some of them, how many more there are.
    expect(serviceNote('Candy Canes (12 ct)', 25, three)).toContain(
      'Main Street Market (queue 92), Lakeview Supermarket (queue 93), Riverbend Pharmacy (queue 95) and 22 more.',
    );
    expect(serviceNote('Candy Canes (12 ct)', 0, [])).toBe('');
  });
});
