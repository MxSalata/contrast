import { describe, expect, it } from 'vitest';
import * as A from './actionWords';
import { decisionSaved, issueDetail, receiptDetail, stillShortLater, zonedDecided } from './afterWords';
import * as P from './words';

describe('the shortage view after an act settles', () => {
  it('says the decision is saved and frees no order by itself, in place of the issue id', () => {
    expect(decisionSaved(120)).toBe(
      'Your decision is saved. The 120 blocked orders stay short at least until packs are recorded.',
    );
    expect(decisionSaved(1)).toBe(
      'Your decision is saved. The blocked order stays short at least until packs are recorded.',
    );
    expect(decisionSaved(0)).toBe('Your decision is saved.');
    expect(decisionSaved(1080)).toContain('The 1,080 blocked orders');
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
