import { describe, expect, it } from 'vitest';
import * as V from './viewWords';

const PRAIRIE = {
  supplierName: 'Prairie Crunch Snacks',
  what: '117 packs of candy canes',
  single: false,
  status: 'expected today',
};

describe("the words of the shortage view's frame", () => {
  it('asks the advice as a question built from the option and its shipment', () => {
    expect(V.adviceQuestion({ optionId: 'ask_dock', sentence: 'unused', shipment: PRAIRIE })).toBe(
      "Ask the dock first: have Prairie Crunch Snacks' 117 packs of candy canes, expected today, arrived?",
    );
    expect(
      V.adviceQuestion({
        optionId: 'ask_dock',
        sentence: '',
        shipment: { ...PRAIRIE, what: '1 pack of candy canes', single: true },
      }),
    ).toBe("Ask the dock first: has Prairie Crunch Snacks' 1 pack of candy canes, expected today, arrived?");
    expect(
      V.adviceQuestion({
        optionId: 'chase_supplier',
        sentence: '',
        shipment: {
          supplierName: 'Cocoa Ridge Chocolatiers',
          what: '440 packs of candy canes',
          single: false,
          status: '2 days late',
        },
      }),
    ).toBe(
      'Ask Cocoa Ridge Chocolatiers first: when will their 440 packs of candy canes, 2 days late, arrive?',
    );
    expect(
      V.adviceQuestion({
        optionId: 'hold_review',
        sentence: "Hold the blocked orders until the next day's review.",
        shipment: null,
      }),
    ).toBe("Hold the blocked orders until the next day's review.");
  });

  it('says the aim in two short sentences, with the figures it is given', () => {
    const aim = (otherNet: number, otherLost: number) =>
      V.adviceAim({ single: false, freed: 3, dueNow: 3, other: 'the late 440', otherNet, otherLost });
    // The figures of a default start and of a start that counts the shelf life's last day.
    expect(aim(95, 9)).toBe(
      'They free all 3 orders due now with none lost. The late 440 free more overall (net +95) but lose 9 ready orders.',
    );
    expect(aim(103, 10)).toBe(
      'They free all 3 orders due now with none lost. The late 440 free more overall (net +103) but lose 10 ready orders.',
    );
    expect(
      V.adviceAim({ single: false, freed: 2, dueNow: 3, other: "today's 440", otherNet: 5, otherLost: 1 }),
    ).toBe(
      "They free 2 of the 3 orders due now with none lost. Today's 440 free more overall (net +5) but lose 1 ready order.",
    );
    expect(
      V.adviceAim({ single: true, freed: 1, dueNow: 1, other: 'the late 440', otherNet: 5, otherLost: 2 }),
    ).toMatch(/^It frees the order due now with none lost\. /);
  });

  it('says what the shipment frees alone where no other frees more', () => {
    expect(V.adviceAlone({ single: false, freed: 3, dueNow: 3, later: 53 })).toBe(
      'They free all 3 orders due now and 53 later ones, with none lost.',
    );
    expect(V.adviceAlone({ single: false, freed: 3, dueNow: 3, later: 1 })).toBe(
      'They free all 3 orders due now and 1 later one, with none lost.',
    );
    expect(V.adviceAlone({ single: false, freed: 3, dueNow: 3, later: 0 })).toBe(
      'They free all 3 orders due now, with none lost.',
    );
  });

  it('joins the state line to the title and names the four headings', () => {
    expect(V.titleWithState('Candy Canes (12 ct)', 3)).toBe('Candy canes: short. 3 orders due now blocked.');
    expect(V.dueNowBlocked(1)).toBe('1 order due now blocked.');
    expect(V.foldShipments('Candy Canes (12 ct)', 11)).toBe('Every undelivered shipment of candy canes (11)');
    expect([V.FOLD_STOCK, V.FOLD_FIGURES, V.FOLD_RANKED]).toEqual([
      'Stock on hand and incoming deliveries',
      'The shortage in figures',
      'How the options were ranked',
    ]);
    expect(V.jumpShipments(11)).toBe('Shipments (11)');
  });

  it('captions the tiles of the shipment the view leads with', () => {
    expect(V.leadCaption({ name: "today's 117", units: 'packs', single: false, decided: false })).toBe(
      "If today's 117 packs are received (recommended by the rules)",
    );
    expect(V.leadCaption({ name: 'the late 440', units: 'packs', single: false, decided: true })).toBe(
      'If the late 440 packs are received (your decision)',
    );
  });

  it("gives an option card's dates, or how late it is with the supplier's share on time", () => {
    expect(V.optionDates({ expected: 'today', promised: 'Sun 13 Dec', late: 0, onTime: null })).toBe(
      'Expected today · promised Sun 13 Dec',
    );
    expect(V.optionDates({ expected: 'Sun 13 Dec', promised: 'Sun 13 Dec', late: 0, onTime: null })).toBe(
      'Promised Sun 13 Dec',
    );
    expect(V.optionDates({ expected: null, promised: 'Sun 13 Dec', late: 0, onTime: null })).toBe(
      'Promised Sun 13 Dec',
    );
    expect(V.optionDates({ expected: 'Tue 8 Dec', promised: 'Wed 9 Dec', late: 2, onTime: 67 })).toBe(
      '2 days late · 67% on time',
    );
    expect(V.optionDates({ expected: 'Tue 8 Dec', promised: 'Wed 9 Dec', late: 1, onTime: null })).toBe(
      '1 day late',
    );
  });

  it("names the supplier in the record under the shipments' table", () => {
    expect(
      V.supplierRecord('Cocoa Ridge Chocolatiers', {
        committed: { numerator: 185, denominator: 276, text: '67.0%' },
        requested: { numerator: 247, denominator: 276, text: '89.5%' },
      }),
    ).toBe(
      "Cocoa Ridge Chocolatiers' record: 185 of 276 on time by the date promised (67.0%), 247 of 276 by the date we asked (89.5%).",
    );
  });
});
