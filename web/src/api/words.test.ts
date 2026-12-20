import { describe, expect, it } from 'vitest';
import {
  cancelledTotals,
  dueNowLine,
  effectHeading,
  fixEffectLine,
  fixShipmentLine,
  nextActionWords,
  previewTotals,
  releaseLine,
  releasePacking,
  releasedTotals,
  runOutLine,
  shortageLine,
  summaryLine,
} from './words';
import { fullDateTime, zoneName } from './format';
import * as W from './words';
import * as Drawer from '@/panels/drawer/words';
import * as Evidence from '@/panels/evidence/words';
import * as Header from '@/panels/header/words';
import * as H from '@/panels/humidity/words';
import * as NextLot from '@/panels/nextlot/words';
import * as Packing from '@/panels/packing/words';
import * as Release from '@/panels/release/words';
import * as Shortage from '@/panels/shortage/words';
import * as Strip from '@/panels/strip/words';
import * as Tasks from '@/panels/tasks/words';
import * as Calendar from '@/panels/calendar/words';

const base = {
  partName: 'Candy Canes (12 ct)',
  state: 'decision_required' as const,
  blocked: { overdue: 0, today: 3, total: 249 },
  actionSentence: null,
  resolvedAt: null,
};

describe('the shortage line', () => {
  it('follows the decision issue through its states', () => {
    expect(shortageLine({ ...base, issueState: 'raising' })).toBe(
      'Candy canes short: 3 due now blocked. Decision needed. Supply Chain Orchestrator is raising the issue.',
    );
    expect(shortageLine({ ...base, issueState: null })).toBe(
      'Candy canes short: 3 due now blocked. Decision needed. Open to analyse.',
    );
    expect(shortageLine({ ...base, issueState: 'analysing' })).toBe(
      'Candy canes short: 3 due now blocked. Decision needed. Analysing in Supply Chain Orchestrator.',
    );
    expect(shortageLine({ ...base, issueState: 'awaiting_decision' })).toBe(
      'Candy canes short: 3 due now blocked. Decision needed.',
    );
    expect(shortageLine({ ...base, issueState: 'failed' })).toBe(
      'Candy canes short: 3 due now blocked. Decision needed. The analysis did not finish in Supply Chain ' +
        'Orchestrator. No decision has been made.',
    );
    expect(shortageLine({ ...base, issueState: 'failed', choiceKept: true })).toBe(
      'Candy canes short: 3 due now blocked. Your decision is not confirmed in Supply Chain Orchestrator yet. ' +
        'Contrast keeps it; Try again checks once more.',
    );
    // The choice is recorded in Contrast, so the episode's action is outstanding: the line still never says "Decided"
    // for a decision the product has not confirmed.
    expect(
      shortageLine({
        ...base,
        state: 'action_outstanding',
        actionSentence:
          "Decided 18:19: ask the dock about Cocoa Ridge Chocolatiers' 440 packs of candy canes.",
        issueState: 'failed',
        choiceKept: true,
      }),
    ).toBe(
      'Candy canes short: 3 due now blocked. Your decision is not confirmed in Supply Chain Orchestrator yet. ' +
        'Contrast keeps it; Try again checks once more.',
    );
    expect(
      shortageLine({
        ...base,
        blocked: { overdue: 0, today: 0, total: 249 },
        issueState: 'awaiting_decision',
      }),
    ).toBe('Candy canes short: none due now; 249 orders due later blocked. Decide when you are ready.');
  });

  it('gives the recorded action, and the time a shortage ended', () => {
    const sentence =
      "Decided 09:12: ask the dock about Cocoa Ridge Chocolatiers' 440 candy canes, promised Wed 9 Dec.";
    expect(
      shortageLine({ ...base, state: 'action_outstanding', actionSentence: sentence, issueState: 'decided' }),
    ).toBe(`${sentence} Still short.`);
    // Recorded in Contrast, still being saved in the product: the line says so, as the Decide row does.
    expect(
      shortageLine({
        ...base,
        state: 'action_outstanding',
        actionSentence: sentence,
        issueState: 'deciding',
      }),
    ).toBe('Candy canes short: 3 due now blocked. Saving the decision in Supply Chain Orchestrator.');
    expect(shortageLine({ ...base, state: 'resolved', resolvedAt: '10:03', issueState: 'cancelled' })).toBe(
      'No longer short since 10:03',
    );
  });
});

describe("the shortage's first line on the board", () => {
  const board = { ...base, decided: null };
  it('ends with a short tail in every state, so the line keeps to one line', () => {
    expect(W.boardShortageLine({ ...board, issueState: 'awaiting_decision' })).toBe(
      'Candy canes short: 3 due now blocked. Decision needed.',
    );
    expect(W.boardShortageLine({ ...board, issueState: 'raising' })).toBe(
      'Candy canes short: 3 due now blocked. Checking.',
    );
    expect(W.boardShortageLine({ ...board, issueState: 'analysing' })).toBe(
      'Candy canes short: 3 due now blocked. Analysing.',
    );
    expect(W.boardShortageLine({ ...board, issueState: 'failed' })).toBe(
      'Candy canes short: 3 due now blocked. The analysis did not finish.',
    );
    expect(W.boardShortageLine({ ...board, issueState: 'failed', choiceKept: true })).toBe(
      'Candy canes short: 3 due now blocked. Not confirmed yet: your decision is kept.',
    );
    expect(
      W.boardShortageLine({
        ...board,
        state: 'action_outstanding',
        decided: { optionId: 'ask_dock', time: '18:19' },
        issueState: 'failed',
        choiceKept: true,
      }),
    ).toBe('Candy canes short: 3 due now blocked. Not confirmed yet: your decision is kept.');
    expect(W.boardShortageLine({ ...board, issueState: null })).toBe(
      'Candy canes short: 3 due now blocked. Decision needed. Open to analyse.',
    );
  });

  it('asks calmly for a decision where the shortage blocks no order due now', () => {
    const later = { ...board, blocked: { overdue: 0, today: 0, total: 193 } };
    expect(W.boardShortageLine({ ...later, issueState: 'awaiting_decision' })).toBe(
      'Candy canes short: none due now; 193 orders due later blocked. Decide when you are ready.',
    );
    expect(W.boardShortageLine({ ...later, issueState: 'superseded' })).toBe(
      'Candy canes short: none due now; 193 orders due later blocked. Decide when you are ready.',
    );
    expect(W.boardShortageLine({ ...later, issueState: 'raising' })).toBe(
      'Candy canes short: none due now; 193 orders due later blocked. Checking.',
    );
    expect(W.boardShortageLine({ ...later, issueState: null })).toBe(
      'Candy canes short: none due now; 193 orders due later blocked. Decide when you are ready. Open to analyse.',
    );
  });

  it("names the decision's time and the choice's short name once it is decided", () => {
    const decided = { ...board, state: 'action_outstanding' as const, issueState: 'decided' as const };
    expect(W.boardShortageLine({ ...decided, decided: { optionId: 'ask_dock', time: '20:25' } })).toBe(
      'Candy canes short: 3 due now blocked. Decided 20:25: ask the dock.',
    );
    expect(W.boardShortageLine({ ...decided, decided: { optionId: 'chase_supplier', time: '20:25' } })).toBe(
      'Candy canes short: 3 due now blocked. Decided 20:25: chase the supplier.',
    );
    expect(W.boardShortageLine({ ...decided, decided: { optionId: 'hold_review', time: '09:05' } })).toBe(
      'Candy canes short: 3 due now blocked. Decided 09:05: hold.',
    );
    expect(
      W.boardShortageLine({
        ...decided,
        issueState: 'deciding',
        decided: { optionId: 'ask_dock', time: '20:25' },
      }),
    ).toBe('Candy canes short: 3 due now blocked. Saving the decision.');
    expect(
      W.boardShortageLine({ ...board, state: 'resolved', resolvedAt: '10:03', issueState: 'cancelled' }),
    ).toBe('No longer short since 10:03');
  });
});

describe("a release's packing words", () => {
  it('says a packing task the product did not accept was not sent, never that it is pending', () => {
    expect(releasePacking({ state: 'failed', workflowTaskId: null, startedAt: null })).toBe(
      'Packing task not sent: Supply Chain Orchestrator did not accept it.',
    );
    expect(releasePacking({ state: 'pending', workflowTaskId: null, startedAt: null })).toBe(
      'Packing task pending.',
    );
  });
});

describe('the board words', () => {
  it("names every count in a due card's states, never a bare number", () => {
    expect(W.cardReady(94, 97)).toBe('94 of 97 ready');
    expect(W.cardReady(0, 0)).toBe('No orders left');
    expect(W.cardStates.short(3)).toBe('3 short');
    expect(W.cardStates.no_lasting_stock(56)).toBe('56 whose stock expires too soon');
    expect(W.cardStates.released(1094)).toBe('1,094 released');
    expect(W.cardBaskets(1)).toBe('1 basket');
    expect(W.cardBaskets(1103)).toBe('1,103 baskets');
    for (const words of Object.values(W.cardStates)) expect(words(2)).not.toMatch(/^\d+$/);
  });

  it('writes the summary line with commas and the next actions', () => {
    expect(summaryLine({ openOrders: 1504, ready: 178, short: 144, noLastingStock: 182, released: 0 })).toBe(
      '1,504 open orders: 178 ready, 144 short, 182 whose stock expires too soon, 0 released.',
    );
    expect(nextActionWords('wait_for_lasting_stock', { lastingTo: 'Fri 1 Jan 2027' })).toBe(
      'Needs stock lasting to Fri 1 Jan 2027',
    );
    expect(
      nextActionWords('wait_for_lasting_stock', { lastingTo: 'Fri 1 Jan 2027', lastDay: 'too_soon' }),
    ).toBe('Needs stock lasting past Fri 1 Jan 2027');
    expect(nextActionWords('packing_open', { packingTask: '82' })).toBe(
      'Released; packing task open (task 82)',
    );
    expect(nextActionWords('decide_shortage')).toBe('See the shortage');
  });
});

describe("the Orders region's lines", () => {
  it('begins with today, and counts the orders whose stock expires too soon only when there are any', () => {
    expect(dueNowLine({ ready: 94, open: 97, short: 3, noLastingStock: 0 })).toBe(
      'Due now: 94 of 97 orders ready to pack, 3 short.',
    );
    expect(dueNowLine({ ready: 1094, open: 1100, short: 4, noLastingStock: 2 })).toBe(
      'Due now: 1,094 of 1,100 orders ready to pack, 4 short, 2 whose stock expires too soon.',
    );
    // After a release: the released orders first, out of every order due now; a part that is zero is left out, except
    // the short ones.
    expect(dueNowLine({ ready: 0, open: 3, short: 3, noLastingStock: 0, released: 94 })).toBe(
      'Due now: 94 of 97 orders released, 3 short.',
    );
    expect(dueNowLine({ ready: 4, open: 7, short: 3, noLastingStock: 0, released: 90 })).toBe(
      'Due now: 90 of 97 orders released, 4 ready to release, 3 short.',
    );
    expect(dueNowLine({ ready: 0, open: 3, short: 0, noLastingStock: 3, released: 94 })).toBe(
      'Due now: 94 of 97 orders released, none short, 3 whose stock expires too soon.',
    );
  });

  it('says what the run-out means for the rows under it, with and without a usable count', () => {
    expect(runOutLine('Candy Canes (12 ct)', 89, 70)).toBe(
      'Candy canes run out at position 89: the 70 usable packs are taken. Later orders that need them are short.',
    );
    expect(runOutLine('Candy Canes (12 ct)', 89, null)).toBe(
      'Candy canes run out at position 89. Later orders that need them are short.',
    );
  });

  it('names the time zone once, from the zone the answer gives, with the full moment for the title', () => {
    const at = '2026-12-11T21:09:00Z';
    expect(zoneName(at, 'America/New_York')).toBe('EST');
    expect(zoneName('2026-07-11T21:09:00Z', 'America/New_York')).toBe('EDT');
    expect(fullDateTime(at, 'America/New_York')).toBe('Fri 11 Dec 2026, 16:09 EST');
  });
});

describe("the shortage view's block in two sentences", () => {
  const gingerbread = { partId: 'PART003', partName: 'Gingerbread Cookies (6 pk)', orders: 10, baskets: 16 };
  const effect = { ordersGained: 113, ordersLost: 10, netOrders: 103, netBaskets: 224 };

  it('names the shipment, then its gain, its cost and why the cost falls on those orders', () => {
    expect(
      fixShipmentLine({
        supplierName: 'Cocoa Ridge Chocolatiers',
        what: '440 candy canes',
        promised: 'Wed 9 Dec',
        status: '2 days late',
      }),
    ).toBe('Shipment from Cocoa Ridge Chocolatiers: 440 candy canes, promised Wed 9 Dec, 2 days late.');
    expect(fixEffectLine({ ...effect, lostByPart: [gingerbread] })).toBe(
      'If it is received: 113 more orders become ready, and 10 that are ready now become short of gingerbread ' +
        'cookies, because the gingerbread that keeps long enough for them is now used up by orders ahead of them in ' +
        'the queue. Net: 103 more orders ready, 224 baskets.',
    );
    // The orders ahead are not all newly ready: nothing says the newly ready ones take it.
    expect(fixEffectLine({ ...effect, lostByPart: [gingerbread] })).not.toMatch(/newly ready/);
    expect(effectHeading('Candy Canes (12 ct)')).toBe('If the candy canes are received');
  });

  it('says "the stock" for several ingredients or none named, and leaves a cost of none out with its reason', () => {
    const toffee = { partId: 'PART004', partName: 'Toffee (200 g)', orders: 2, baskets: 3 };
    expect(fixEffectLine({ ...effect, lostByPart: [gingerbread, toffee] })).toBe(
      'If it is received: 113 more orders become ready, and 10 that are ready now become short of gingerbread ' +
        'cookies and toffee, because the stock that keeps long enough for them is now used up by orders ahead of ' +
        'them in the queue. Net: 103 more orders ready, 224 baskets.',
    );
    expect(fixEffectLine({ ...effect, lostByPart: null })).toBe(
      'If it is received: 113 more orders become ready, and 10 that are ready now become short, because the stock ' +
        'that keeps long enough for them is now used up by orders ahead of them in the queue. Net: 103 more orders ' +
        'ready, 224 baskets.',
    );
    expect(fixEffectLine({ ordersGained: 12, ordersLost: 0, netOrders: 12, netBaskets: 30 })).toBe(
      'If it is received: 12 more orders become ready. Net: 12 more orders ready, 30 baskets.',
    );
    expect(
      fixEffectLine({
        ordersGained: 1,
        ordersLost: 1,
        netOrders: 0,
        netBaskets: 2,
        lostByPart: [gingerbread],
      }),
    ).toBe(
      'If it is received: 1 more order becomes ready, and 1 that is ready now becomes short of gingerbread ' +
        'cookies, because the gingerbread that keeps long enough for it is now used up by orders ahead of it in the ' +
        'queue. Net: no more orders ready, 2 baskets.',
    );
    expect(
      fixEffectLine({
        ordersGained: 1,
        ordersLost: 2,
        netOrders: -1,
        netBaskets: -2,
        lostByPart: [gingerbread],
      }),
    ).toMatch(/Net: 1 fewer order ready, -2 baskets\.$/);
  });
});

describe('a release reserves, and says so', () => {
  const totals = { orders: 94, baskets: 116, units: 813, lots: 23 };
  it('says the units will be reserved before approval, are reserved after it, and are not held once cancelled', () => {
    expect(previewTotals(totals)).toBe('94 orders, 116 baskets; 813 units will be reserved from 23 lots');
    expect(previewTotals({ orders: 1, baskets: 1, units: 6, lots: 5 })).toBe(
      '1 order, 1 basket; 6 units will be reserved from 5 lots',
    );
    expect(releaseLine({ releaseId: 'rel-1-1', totals })).toBe(
      'Release rel-1-1: 94 orders released, 116 baskets; 813 units reserved from 23 lots.',
    );
    expect(releasedTotals(totals)).toBe('94 orders released, 116 baskets; 813 units reserved from 23 lots.');
    expect(cancelledTotals(totals)).toBe('94 orders released, 116 baskets, 813 units from 23 lots.');
    // One order, one basket and one lot are said in the singular.
    const one = { orders: 1, baskets: 1, units: 1, lots: 1 };
    expect(releaseLine({ releaseId: 'rel-1-2', totals: one })).toBe(
      'Release rel-1-2: 1 order released, 1 basket; 1 unit reserved from 1 lot.',
    );
    expect(releasedTotals({ ...one, units: 6 })).toBe(
      '1 order released, 1 basket; 6 units reserved from 1 lot.',
    );
    expect(cancelledTotals(one)).toBe('1 order released, 1 basket, 1 unit from 1 lot.');
  });
});

describe('the limits of the product, said as facts of it', () => {
  it("words the three limits as ruled, none of them a state of the product's making", () => {
    expect(W.WHOLE_ORDERS).toBe('Contrast releases whole orders only.');
    expect(W.NO_PACKING_RECORD).toBe('Packing completion and stock use are not recorded.');
    expect(H.VERSION_NOTE).toBe(
      'One inspection task is recorded per damp spell; findings and follow-up are not.',
    );
    expect(Header.PRIORITY_TOOLTIP).toBe(
      'Priority is committed ship date, then date placed. The start can set it to requested ship date, then date placed, instead.',
    );
  });

  it('has no sentence in any words file that speaks of this version or this build', () => {
    const files = {
      W,
      H,
      Header,
      Packing,
      Release,
      Shortage,
      Strip,
      Drawer,
      Evidence,
      NextLot,
      Tasks,
      Calendar,
    };
    const sentences = Object.entries(files).flatMap(([file, words]) =>
      Object.entries(words as Record<string, unknown>).flatMap(([name, value]) => {
        const texts =
          typeof value === 'string'
            ? [value]
            : value && typeof value === 'object'
              ? Object.values(value).filter((v): v is string => typeof v === 'string')
              : [];
        return texts.map((t) => `${file}.${name}: ${t}`);
      }),
    );
    expect(sentences.length).toBeGreaterThan(100);
    expect(
      sentences.filter((s) => /\b(this|a later|the next) (version|build|release of Contrast)\b/i.test(s)),
    ).toEqual([]);
  });
});

describe('a figure of an ingredient after its first mention', () => {
  it('keeps its unit, so a later mention never reads as pieces', () => {
    expect(W.basketsLine({ basketsGained: 240, basketsLost: 16 })).toBe('Baskets: 240 gained, 16 lost.');
    expect(
      Evidence.carries([
        { quantity: 440, partName: 'Candy Canes (12 ct)' },
        { quantity: 1, partName: 'Gingerbread Cookies (10 ct)' },
        { quantity: 60, partName: 'Peppermint Bark (8 oz)' },
      ]),
    ).toBe('440 packs of candy canes, 1 pack of gingerbread cookies, 60 peppermint bark');
    expect(W.unitsShortLine(532, 'Candy Canes (12 ct)')).toBe(
      '532 packs of candy canes short over all blocked orders.',
    );
  });
});

describe("a fix's cost", () => {
  it('says what would become short of the ready orders, never "none short"', () => {
    expect(W.receivedAloneCell(56, 0)).toBe('56 more ready, none become short');
    expect(W.receivedAloneCell(113, 10)).toBe('113 more ready, 10 become short');
    expect(W.receivedAloneCell(4, 1)).toBe('4 more ready, 1 becomes short');
  });
});
