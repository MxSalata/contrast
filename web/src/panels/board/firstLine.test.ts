import { afterEach, describe, expect, it, vi } from 'vitest';
import { getShortage } from '@/api/client';
import type { InboundView, ShortageDetail } from '@/api/types';
import * as W from '@/api/words';
import { mockApi } from '@/devmock/testing';
import { actionSentence, leadOf } from '@/panels/shortage/proposal';
import counted from '@/panels/shortage/packs-counts.json';
import {
  actionFor,
  answerBehind,
  boardAction,
  clearsDueNowOf,
  dayName,
  leadAlone,
  lineParts,
  lineText,
  lineWithAction,
  oneDelivery,
  plainForms,
  shipmentName,
  twoDeliveries,
  withOrdersNamed,
} from './firstLine';
import * as B from './words';

const EPISODE = 'se-1-PART001-1';
const FIRST = 'Candy canes short: 3 due now blocked.';

afterEach(() => {
  vi.unstubAllGlobals();
});

/** The Friday shortage of candy canes as the mock answers it (the reference's figures). */
async function friday(): Promise<ShortageDetail> {
  mockApi();
  return getShortage(EPISODE);
}

/** The answer with one shipment changed as a test needs. */
function withShipment(
  d: ShortageDetail,
  id: string,
  change: (s: InboundView) => InboundView,
): ShortageDetail {
  return {
    ...d,
    evidence: {
      ...d.evidence,
      inbound: d.evidence.inbound.map((s) => (s.shipmentId === id ? change(s) : s)),
    },
  };
}

/** The answer with the rules' pick moved to another option. */
const pickOf = (d: ShortageDetail, optionId: string): ShortageDetail => ({
  ...d,
  evidence: { ...d.evidence, rulesPick: optionId as ShortageDetail['evidence']['rulesPick'] },
});

const qty = (d: ShortageDetail, s: InboundView) =>
  s.lines.filter((l) => l.partId === d.shortage.partId).reduce((n, l) => n + l.quantity, 0);

describe("the board's line names the action the rules put first", () => {
  it("asks the dock about today's shipment, the one the view's What to do first names", async () => {
    const d = await friday();
    const lead = leadOf(d)!;
    expect(lead.option.optionId).toBe('ask_dock');
    expect(actionSentence(d)).not.toBeNull();
    // The quantity and the day come from the answer: the shipment the rules ask about is expected on the planning day.
    expect(lead.ship!.eta.slice(0, 10)).toBe(d.context.planningDate);
    expect(boardAction(d)).toBe(`Ask the dock about today's ${qty(d, lead.ship!)} packs.`);
    expect(lineWithAction(`${FIRST} ${W.DECISION_NEEDED}`, boardAction(d))).toBe(
      `${FIRST} Ask the dock about today's ${qty(d, lead.ship!)} packs.`,
    );
  });

  it("chases the supplier about the late shipment, and holds in the option's own words", async () => {
    const d = await friday();
    const chase = pickOf(d, 'chase_supplier');
    const ship = leadOf(chase)!.ship!;
    expect(ship.pastCommitted).toBe(true);
    expect(boardAction(chase)).toBe(`Chase the supplier about the late ${qty(d, ship)} packs.`);
    const hold = pickOf(d, 'hold_review');
    expect(boardAction(hold)).toBe(leadOf(hold)!.option.sentence);
    expect(boardAction(hold)).toBe("Hold the blocked orders until the next day's review.");
  });

  it('names a shipment neither late nor expected today by the day it is expected', async () => {
    const d = await friday();
    const ship = leadOf(d)!.ship!;
    const later = withShipment(d, ship.shipmentId, (s) => ({
      ...s,
      eta: '2026-12-13',
      committed: '2026-12-13',
    }));
    expect(shipmentName(later, leadOf(later)!.ship!)).toBe(`the ${qty(d, ship)} packs expected Sun 13 Dec`);
    const one = withShipment(d, ship.shipmentId, (s) => ({
      ...s,
      lines: s.lines.map((l) => (l.partId === d.shortage.partId ? { ...l, quantity: 1 } : l)),
    }));
    expect(shipmentName(one, leadOf(one)!.ship!)).toBe("today's 1 pack");
  });

  it('gives no action where the view gives none: decided, being saved, analysing, no legal pick', async () => {
    const d = await friday();
    const issue = d.shortage.decisionIssue!;
    for (const state of ['decided', 'deciding'] as const)
      expect(
        boardAction({ ...d, shortage: { ...d.shortage, decisionIssue: { ...issue, state } } }),
      ).toBeNull();
    const options = issue.options.map((o) => (o.optionId === 'ask_dock' ? { ...o, legal: false } : o));
    expect(
      boardAction({ ...d, shortage: { ...d.shortage, decisionIssue: { ...issue, options } } }),
    ).toBeNull();
    expect(
      boardAction({
        ...d,
        shortage: { ...d.shortage, state: 'action_outstanding' } as ShortageDetail['shortage'],
      }),
    ).toBeNull();
    expect(boardAction({ ...d, shortage: { ...d.shortage, decisionIssue: null } })).toBeNull();
  });

  it('changes only a line that ends "Decision needed.": every other state keeps its words', () => {
    const action = "Ask the dock about today's 117 packs.";
    for (const line of [
      `${FIRST} ${W.BOARD_RAISING}`,
      `${FIRST} ${W.BOARD_ANALYSING}`,
      `${FIRST} ${W.DECISION_NEEDED} Open to analyse.`,
      `${FIRST} ${W.BOARD_FAILED}`,
      `${FIRST} ${W.BOARD_CHOICE_KEPT}`,
      `${FIRST} ${W.BOARD_SAVING_DECISION}`,
      `${FIRST} ${W.boardDecided('20:25', 'ask_dock')}`,
      `${FIRST} ${W.STILL_SHORT}`,
      'No longer short since 20:31',
      W.PLANNING_AGAIN,
    ]) {
      expect(lineWithAction(line, action)).toBe(line);
      expect(lineWithAction(line, undefined)).toBe(line);
    }
  });

  it('says "Reading the recommended action..." while the action is on its way, and keeps "Decision needed." without one', () => {
    const line = `${FIRST} ${W.DECISION_NEEDED}`;
    // The wait is named, and the line does not shrink to its first sentence and grow back (on a phone, a line less and a
    // line more under it) before the action.
    expect(lineWithAction(line, undefined)).toBe(`${FIRST} Reading the recommended action...`);
    expect(lineWithAction(line, undefined)).not.toContain(W.BOARD_RAISING);
    expect(lineWithAction(line, undefined)).not.toBe(FIRST);
    expect(lineWithAction(line, null)).toBe(line);
    // For a shortage that blocks no order due now, its calm tail is replaced the same way.
    const later = `Candy canes short: none due now; 193 orders due later blocked. ${W.BOARD_DECIDE_LATER}`;
    const first = 'Candy canes short: none due now; 193 orders due later blocked.';
    expect(lineWithAction(later, 'Ask the dock about the late 440 packs.')).toBe(
      `${first} Ask the dock about the late 440 packs.`,
    );
    expect(lineWithAction(later, undefined)).toBe(`${first} Reading the recommended action...`);
    expect(lineWithAction(later, null)).toBe(later);
    // The wait's words are shorter than any action that replaces them, so they wrap nowhere the action does not.
    expect(B.READING_ACTION.length).toBeLessThan("Ask the dock about today's 1 pack.".length);
  });

  it('waits for the answer, keeps the words when it fails, and reads an answer older than the line again', async () => {
    const d = await friday();
    const listed = d.shortage;
    expect(actionFor(listed, { failed: false })).toBeUndefined();
    expect(actionFor(listed, { failed: true })).toBeNull();
    expect(actionFor(listed, { data: d, failed: false })).toBe(boardAction(d));
    const issue = d.shortage.decisionIssue!;
    const older = {
      ...d,
      shortage: { ...d.shortage, decisionIssue: { ...issue, state: 'analysing' as const } },
    };
    expect(answerBehind(listed, older)).toBe(true);
    expect(actionFor(listed, { data: older, failed: false })).toBeUndefined();
    expect(actionFor(listed, { data: older, failed: true })).toBeNull();
    const failed = {
      ...d,
      shortage: { ...d.shortage, decisionIssue: { ...issue, state: 'failed' as const } },
    };
    expect(answerBehind(listed, failed)).toBe(true);
    // An answer newer than the list (a decision made in the view) is not behind.
    expect(answerBehind(older.shortage, d)).toBe(false);
    const another = {
      ...d,
      shortage: { ...d.shortage, decisionIssue: { ...issue, decisionIssueId: 'other' } },
    };
    expect(answerBehind(listed, another)).toBe(true);
  });
});

/** A delivery's cost as the grey line says it: orders lost from ready, never "short". */
const lostWords = (n: number) => (n === 0 ? 'none lost' : `${n} lost`);

/** The late shipment's effect under the other reading of the 21st day, as a start that counts the last day gives it. */
function otherReadingLate(d: ShortageDetail): ShortageDetail {
  const late = d.evidence.inbound.find((s) => s.pastCommitted)!;
  const step = counted.packs.steps[counted.packs.steps.length - 1];
  expect(counted.packs.shipmentId).toBe(late.shipmentId);
  return withShipment(d, late.shipmentId, (s) => ({
    ...s,
    whatItFrees: { ...s.whatItFrees, ordersGained: step.ordersGained, ordersLost: step.ordersLost },
  }));
}

describe("the board's line opens on the act", () => {
  /** The answer with the orders due now that the rules' shipment frees, and those due now it makes short, as given. */
  const freeing = (d: ShortageDetail, gainedDueNow: number | null, lostDueNow = 0): ShortageDetail => {
    const ship = leadOf(d)!.ship!;
    return withShipment(d, ship.shipmentId, (s) => ({
      ...s,
      whatItFrees: {
        ...s.whatItFrees,
        gainedDueNow,
        ordersLost: lostDueNow,
        lostOrders:
          lostDueNow === 0
            ? s.whatItFrees.lostOrders
            : {
                orders: Array.from({ length: lostDueNow }, (_, i) => ({
                  ...(s.whatItFrees.lostOrders?.orders[0] ?? {}),
                  orderId: `so-lost-${i}`,
                  dueGroup: 'today' as const,
                })),
                more: 0,
              },
      } as InboundView['whatItFrees'],
    }));
  };
  const dueNow = (d: ShortageDetail) =>
    d.shortage.figures.blockedOrders.overdue + d.shortage.figures.blockedOrders.today;

  it('names the ingredient in the act and says the shipment clears every order due now, under both readings', async () => {
    const plain = await friday();
    for (const d of [plain, otherReadingLate(plain)]) {
      const ship = leadOf(d)!.ship!;
      // The reference's figures: today's shipment frees every order due now that the shortage blocks, and costs none.
      expect(ship.whatItFrees.gainedDueNow).toBe(dueNow(d));
      expect(ship.whatItFrees.ordersLost).toBe(0);
      expect(boardAction(d, true)).toBe(`Ask the dock about today's ${qty(d, ship)} packs of candy canes.`);
      expect(clearsDueNowOf(d)).toBe(`They clear all ${dueNow(d)} orders due now.`);
    }
    expect(clearsDueNowOf(plain)).toBe('They clear all 3 orders due now.');
  });

  it('says nothing of clearing where the shipment frees fewer orders due now, costs one, or is not worked out', async () => {
    const d = await friday();
    expect(clearsDueNowOf(freeing(d, dueNow(d) - 1))).toBeNull();
    expect(clearsDueNowOf(freeing(d, null))).toBeNull();
    expect(clearsDueNowOf(freeing(d, dueNow(d), 1))).toBeNull();
    const ship = leadOf(d)!.ship!;
    const notWorkedOut = withShipment(d, ship.shipmentId, (s) => ({
      ...s,
      whatItFrees: { ...s.whatItFrees, computed: false },
    }));
    expect(clearsDueNowOf(notWorkedOut)).toBeNull();
    // Holding names no shipment; a decision in force or being saved is no act to put first here.
    expect(clearsDueNowOf(pickOf(d, 'hold_review'))).toBeNull();
    const issue = d.shortage.decisionIssue!;
    expect(
      clearsDueNowOf({ ...d, shortage: { ...d.shortage, decisionIssue: { ...issue, state: 'deciding' } } }),
    ).toBeNull();
  });

  it('counts one order due now and one pack in the same sentence', async () => {
    const d = await friday();
    const ship = leadOf(d)!.ship!;
    const oneOrder: ShortageDetail = {
      ...freeing(d, 1),
      shortage: {
        ...d.shortage,
        figures: {
          ...d.shortage.figures,
          blockedOrders: { ...d.shortage.figures.blockedOrders, overdue: 0, today: 1 },
        },
      },
    };
    expect(clearsDueNowOf(oneOrder)).toBe('They clear the order due now.');
    const onePack = withShipment(freeing(d, dueNow(d)), ship.shipmentId, (s) => ({
      ...s,
      lines: s.lines.map((l) => (l.partId === d.shortage.partId ? { ...l, quantity: 1 } : l)),
    }));
    expect(clearsDueNowOf(onePack)).toBe(`It clears all ${dueNow(d)} orders due now.`);
    expect(boardAction(onePack, true)).toBe("Ask the dock about today's 1 pack of candy canes.");
  });

  it("names the ingredient after a late shipment as well, and keeps the option's own sentence for holding", async () => {
    const d = await friday();
    const chase = pickOf(d, 'chase_supplier');
    expect(boardAction(chase, true)).toBe(
      `Chase the supplier about the late ${qty(d, leadOf(chase)!.ship!)} packs of candy canes.`,
    );
    const hold = pickOf(d, 'hold_review');
    expect(boardAction(hold, true)).toBe(leadOf(hold)!.option.sentence);
  });
});

describe('the grey line gives both deliveries, the recommended one first', () => {
  it("gives the rules' pick, then the late shipment, each with ready orders lost, under both readings of the 21st day", async () => {
    const plain = await friday();
    for (const d of [plain, otherReadingLate(plain)]) {
      const pick = leadOf(d)!.ship!;
      const late = d.evidence.inbound.find((s) => s.pastCommitted)!;
      const p = pick.whatItFrees;
      const l = late.whatItFrees;
      const both =
        `today's ${qty(d, pick)}: +${p.ordersGained} ready, ${lostWords(p.ordersLost!)}, net +${p.ordersGained! - p.ordersLost!}. ` +
        `Late ${qty(d, late)}: +${l.ordersGained} ready, ${lostWords(l.ordersLost!)}, net +${l.ordersGained! - l.ordersLost!}.`;
      // Where the board's line names the action, the first is the rules' recommendation.
      expect(twoDeliveries(d, true)).toBe(`Recommended, ${both}`);
      // Where it does not (the action on its way, or the issue still checked), the line leads with the shipment.
      expect(twoDeliveries(d)).toBe(`T${both.slice(1)}`);
      for (const line of [twoDeliveries(d, true)!, twoDeliveries(d)!]) {
        // "Short" counts the orders short now in the lines above: never the cost of a delivery here.
        expect(line).not.toMatch(/short/);
        expect(line.indexOf("oday's")).toBeLessThan(line.indexOf('Late'));
      }
    }
    // The reference's figures: the pick costs no ready order, the late shipment some, under either reading.
    const late = (d: ShortageDetail) =>
      d.evidence.inbound.find((s) => s.pastCommitted)!.whatItFrees.ordersLost!;
    expect(leadOf(plain)!.ship!.whatItFrees.ordersLost).toBe(0);
    expect(twoDeliveries(plain, true)).toContain(`, ${lostWords(late(plain))}, `);
    expect(twoDeliveries(otherReadingLate(plain), true)).toContain(
      `, ${lostWords(late(otherReadingLate(plain)))}, `,
    );
  });

  it('says the decision in force once one is made, and the late shipment alone where it is the pick', async () => {
    const d = await friday();
    const pick = leadOf(d)!;
    const decided: ShortageDetail = {
      ...d,
      shortage: {
        ...d.shortage,
        state: 'action_outstanding',
        actionOutstanding: { optionId: 'ask_dock', decidedAt: '2026-12-11T20:25:00Z' },
      } as ShortageDetail['shortage'],
    };
    // The board's line says what was decided, so the decision is named whatever the line's action.
    expect(twoDeliveries(decided)).toMatch(/^Your decision, today's \d+: /);
    expect(twoDeliveries(decided, true)).toMatch(/^Your decision, today's \d+: /);
    // The pick is the late shipment itself: one delivery, in the same form as two.
    const chase = pickOf(d, 'chase_supplier');
    const late = leadOf(chase)!.ship!;
    const l = late.whatItFrees;
    const one = `late ${qty(d, late)}: +${l.ordersGained} ready, ${lostWords(l.ordersLost!)}, net +${l.ordersGained! - l.ordersLost!}.`;
    expect(twoDeliveries(chase)).toBeNull();
    expect(oneDelivery(chase, true)).toBe(`Recommended, ${one}`);
    expect(oneDelivery(chase)).toBe(`L${one.slice(1)}`);
    expect(oneDelivery(otherReadingLate(chase))).toContain(
      `, ${lostWords(otherReadingLate(chase).evidence.inbound.find((s) => s.pastCommitted)!.whatItFrees.ordersLost!)}, `,
    );
    // An option that names no shipment: the late one by its own name, never as the recommendation.
    expect(oneDelivery(pickOf(d, 'hold_review'), true)).toBe(`L${one.slice(1)}`);
    // An effect not worked out: no comparison.
    const notComputed = withShipment(d, pick.ship!.shipmentId, (s) => ({
      ...s,
      whatItFrees: { ...s.whatItFrees, computed: false, ordersGained: null, ordersLost: null },
    }));
    expect(twoDeliveries(notComputed)).toBeNull();
    expect(oneDelivery({ ...d, evidence: { ...d.evidence, inbound: [] } })).toBeNull();
    // Where both would wrap, the one the board leads with alone, in the same words as its half of the two.
    const p = pick.ship!.whatItFrees;
    expect(leadAlone(d, true)).toBe(
      `Recommended, today's ${qty(d, pick.ship!)}: +${p.ordersGained} ready, ${lostWords(p.ordersLost!)}, net +${p.ordersGained! - p.ordersLost!}.`,
    );
    expect(twoDeliveries(d, true)!.startsWith(leadAlone(d, true)!)).toBe(true);
    expect(twoDeliveries(d)!.startsWith(leadAlone(d)!)).toBe(true);
  });

  it('counts one order lost as any other', async () => {
    const d = await friday();
    const late = d.evidence.inbound.find((s) => s.pastCommitted)!;
    const one = withShipment(d, late.shipmentId, (s) => ({
      ...s,
      whatItFrees: { ...s.whatItFrees, ordersGained: 4, ordersLost: 1 },
    }));
    expect(twoDeliveries(one)).toContain(`Late ${qty(d, late)}: +4 ready, 1 lost, net +3.`);
  });
});

describe("the headline's place while the board is read", () => {
  it('names the day the workspace plans', () => {
    expect(dayName('2026-12-11')).toBe('Friday');
    expect(dayName('2026-12-14T00:00:00Z')).toBe('Monday');
  });
});

describe('the grey line in words: what each delivery frees and the ready orders it loses', () => {
  /** The two shipments the line weighs, with their effects, from the answer. */
  const weighed = (d: ShortageDetail) => {
    const pick = leadOf(d)!.ship!;
    const late = d.evidence.inbound.find((s) => s.pastCommitted)!;
    return { pick, late, p: pick.whatItFrees, l: late.whatItFrees };
  };

  it('gives both deliveries in words under both readings of the 21st day, with no net and no label', async () => {
    const plain = await friday();
    for (const d of [plain, otherReadingLate(plain)]) {
      const { pick, late, p, l } = weighed(d);
      // The reference's figures: the pick loses no ready order, the late shipment some, under either reading.
      expect(p.ordersLost).toBe(0);
      expect(l.ordersLost).toBeGreaterThan(1);
      const { both, forms } = plainForms(d);
      expect(both).toBe(true);
      expect(forms.map(lineText)).toEqual([
        `Today's ${qty(d, pick)} packs free ${p.ordersGained} orders, none lost. ` +
          `The late ${qty(d, late)} free ${l.ordersGained}, but lose ${l.ordersLost} ready orders.`,
        `Today's ${qty(d, pick)} free ${p.ordersGained} orders, none lost. ` +
          `The late ${qty(d, late)} free ${l.ordersGained}, lose ${l.ordersLost} ready.`,
      ]);
      for (const form of forms) {
        const words = lineText(form);
        expect(words).not.toMatch(/net|Recommended|Your decision|short/);
        // The cost, from its verb on, is a piece of its own, the one drawn heavier in the short state's colour; "but"
        // stays with the sentence.
        expect(form.filter((piece) => piece.lost).map((piece) => piece.text)).toEqual([
          form === forms[0] ? `lose ${l.ordersLost} ready orders` : `lose ${l.ordersLost} ready`,
        ]);
      }
    }
  });

  it('reads the two readings apart: the late shipment frees and loses its own figures under each', async () => {
    const plain = await friday();
    const other = otherReadingLate(plain);
    const lateOf = (d: ShortageDetail) => weighed(d).l;
    expect(lateOf(other).ordersGained).not.toBe(lateOf(plain).ordersGained);
    expect(lineText(plainForms(plain).forms[0])).toContain(
      `free ${lateOf(plain).ordersGained}, but lose ${lateOf(plain).ordersLost} ready orders.`,
    );
    expect(lineText(plainForms(other).forms[0])).toContain(
      `free ${lateOf(other).ordersGained}, but lose ${lateOf(other).ordersLost} ready orders.`,
    );
  });

  it('says the same once a decision is in force: no label, the decided delivery first', async () => {
    const d = await friday();
    const decided: ShortageDetail = {
      ...d,
      shortage: {
        ...d.shortage,
        state: 'action_outstanding',
        actionOutstanding: { optionId: 'ask_dock', decidedAt: '2026-12-11T20:25:00Z' },
      } as ShortageDetail['shortage'],
    };
    expect(lineText(plainForms(decided).forms[0])).toBe(lineText(plainForms(d).forms[0]));
  });

  it('counts one, none and a lone delivery in the same form', async () => {
    const d = await friday();
    const { late } = weighed(d);
    const one = withShipment(d, late.shipmentId, (s) => ({
      ...s,
      whatItFrees: { ...s.whatItFrees, ordersGained: 1, ordersLost: 1 },
    }));
    expect(lineText(plainForms(one).forms[0])).toMatch(/The late \d+ free 1, but lose 1 ready order\.$/);
    const none = withShipment(d, late.shipmentId, (s) => ({
      ...s,
      whatItFrees: { ...s.whatItFrees, ordersGained: 0, ordersLost: 0 },
    }));
    expect(lineText(plainForms(none).forms[0])).toMatch(/The late \d+ free no orders, none lost\.$/);
    expect(plainForms(none).forms[0].some((piece) => piece.lost)).toBe(false);
    // The late shipment is the pick: one delivery, with its unit and "orders" said in it.
    const chase = pickOf(d, 'chase_supplier');
    const l = weighed(d).l;
    const lone = plainForms(chase);
    expect(lone.both).toBe(false);
    expect(lone.forms.map(lineText)).toEqual([
      `The late ${qty(d, late)} packs free ${l.ordersGained} orders, but lose ${l.ordersLost} ready orders.`,
      `The late ${qty(d, late)} free ${l.ordersGained} orders, lose ${l.ordersLost} ready.`,
    ]);
    // No effect worked out: no words.
    expect(plainForms({ ...d, evidence: { ...d.evidence, inbound: [] } }).forms).toEqual([]);
  });
});

describe("the board's line in two pieces, its first sentence naming the orders", () => {
  it('cuts the line after its first sentence, and keeps a line without one whole', () => {
    const action = "Ask the dock about today's 117 packs.";
    expect(lineParts(`${FIRST} ${action}`)).toEqual({ first: FIRST, rest: action });
    expect(lineParts(`${FIRST} ${W.boardDecided('18:33 EST', 'ask_dock')}`)).toEqual({
      first: FIRST,
      rest: 'Decided 18:33 EST: ask the dock.',
    });
    const later = 'Candy canes short: none due now; 4 orders due later blocked.';
    expect(lineParts(`${later} ${W.DECISION_NEEDED}`)).toEqual({ first: later, rest: W.DECISION_NEEDED });
    for (const whole of ['No longer short since 20:31', W.PLANNING_AGAIN])
      expect(lineParts(whole)).toEqual({ first: whole, rest: '' });
  });

  it('names the orders due now in the first sentence, from the list', async () => {
    const d = await friday();
    const listed = d.shortage;
    const due = listed.figures.blockedOrders.overdue + listed.figures.blockedOrders.today;
    expect(due).toBe(3);
    expect(withOrdersNamed(FIRST, listed)).toBe('Candy canes short: 3 orders due now blocked.');
    const one = {
      ...listed,
      figures: { ...listed.figures, blockedOrders: { overdue: 0, today: 1, total: 5 } },
    };
    expect(withOrdersNamed('Candy canes short: 1 due now blocked.', one)).toBe(
      'Candy canes short: 1 order due now blocked.',
    );
    // Any other first sentence stays as it is.
    const later = 'Candy canes short: none due now; 4 orders due later blocked.';
    expect(withOrdersNamed(later, listed)).toBe(later);
    expect(withOrdersNamed(W.PLANNING_AGAIN, listed)).toBe(W.PLANNING_AGAIN);
  });
});
