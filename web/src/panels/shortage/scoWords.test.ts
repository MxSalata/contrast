import { describe, expect, it } from 'vitest';
import * as R from './recordWords';
import * as S from './scoWords';

/** Every sentence the run's words can make: each constant, each record's values, each function on sample values. */
function everySentence(): string[] {
  const sample: Record<string, unknown[][]> = {
    queued: [[0], [12]],
    running: [[4]],
    complete: [[6]],
    notAnswering: [['14:02']],
    cell: [
      [56, 0],
      [104, 9],
      [0, 0],
    ],
    sameOrders: [
      [56, 0],
      [104, 9],
      [12, 1],
    ],
    differs: [['+104 ready, 8 short', '+104 ready, 9 short']],
    firstDiffering: [['SO-000123']],
    rowFailed: [['the product left this delivery out of its report.']],
    recommended: [["Today's 117 packs"]],
    baseShown: [['14:02']],
    busy: [['14:02']],
    inspectHeading: [['14:02:18']],
    receivedLot: [['117 packs', '2028-12-06']],
    callLine: [['CONTRAST-R-6A1F00000000000000000000']],
    jumpName: [[true], [false]],
  };
  const out: string[] = [];
  for (const [name, value] of Object.entries(S)) {
    if (typeof value === 'string') out.push(value);
    else if (typeof value === 'function') {
      const calls = sample[name];
      expect(calls, `sample values for ${name}`).toBeDefined();
      for (const args of calls!) out.push((value as (...a: unknown[]) => string)(...args));
    } else out.push(...Object.values(value as Record<string, string>));
  }
  return out;
}

describe('the words of the run in Supply Chain Orchestrator', () => {
  it('no em dash', () => {
    for (const s of everySentence()) expect(s).not.toMatch(/[\u2013\u2014]/);
  });

  it('no forbidden word', () => {
    // The product tries, runs, stores and makes snapshots; it never finds, catches or decides, and copies nothing.
    for (const s of everySentence()) {
      expect(s).not.toMatch(/\bfound\b/i);
      expect(s).not.toMatch(/\bcaught\b/i);
      expect(s).not.toMatch(/\bdecided by\b/i);
      expect(s).not.toMatch(/\bcop(y|ies|ied)\b/i);
    }
  });

  it('product named in full', () => {
    const all = everySentence();
    for (const s of all) {
      expect(s).not.toMatch(/\bSCO\b/);
      for (const m of s.matchAll(/Orchestrator/g)) {
        expect(s.slice(0, m.index), s).toMatch(/Supply Chain $/);
      }
    }
    for (const s of [
      S.LEAD,
      S.WHAT_A_RUN_DOES,
      S.START_TWO,
      S.START_ONE,
      S.STARTING,
      S.COL_RUN,
      S.BUSY_NONE,
      S.FAILED_LEAD,
    ]) {
      expect(s).toContain('Supply Chain Orchestrator');
    }
    expect(S.running(4)).toBe('Running in Supply Chain Orchestrator, 4\u00a0s');
    expect(S.complete(6)).toBe('Complete in Supply Chain Orchestrator after 6\u00a0s');
    expect(S.callLine('CONTRAST-R-6A1F')).toBe('GET /api/SC/scsam/v1/scenarioanalysis/CONTRAST-R-6A1F');
  });

  it('cell wording', () => {
    expect(S.cell(56, 0)).toBe('+56 ready, none short');
    expect(S.cell(104, 9)).toBe('+104 ready, 9 short');
    expect(S.cell(0, 0)).toBe('no change');
    expect(S.cell(0, 2)).toBe('+0 ready, 2 short');
  });

  it('sameOrders wording', () => {
    expect(S.sameOrders(56, 0)).toBe('Every changed order matches: the same 56 made ready.');
    expect(S.sameOrders(104, 9)).toBe(
      'Every changed order matches: the same 104 made ready and the same 9 ready orders made short.',
    );
    expect(S.sameOrders(12, 1)).toBe(
      'Every changed order matches: the same 12 made ready and the same 1 ready order made short.',
    );
  });

  it('says how long a queued run can wait, and why a row or a run was not tried', () => {
    expect(S.queued(12)).toContain('up to about 30\u00a0s');
    expect(S.FAILED_LEAD + S.FAILED_REASON.timeout).toBe(
      'The run did not complete in Supply Chain Orchestrator: it took longer than the time allowed.',
    );
    expect(S.FAILED_LEAD + S.FAILED_REASON.start_refused).toBe(
      'The run did not complete in Supply Chain Orchestrator: the run could not be started.',
    );
    expect(S.rowFailed(S.ROW_REASON.no_option)).toBe(
      'Not tried in the run: the product left this delivery out of its report.',
    );
    expect(Object.keys(S.FAILED_REASON).sort()).toEqual(
      [
        'expired',
        'no_option',
        'product_failed',
        'reset',
        'result_unreadable',
        'start_refused',
        'timeout',
      ].sort(),
    );
    expect(S.differs(S.cell(104, 8), S.cell(104, 9))).toBe(
      "The run differs: +104 ready, 8 short in the run, +104 ready, 9 short in Contrast's plan.",
    );
  });
});

describe("the run's row in the product's record", () => {
  it('names the template, the run and its status', () => {
    expect(R.ROW_RUN).toBe('Scenario analysis');
    expect(R.runRow('CONTRAST-R-6A1F', 'Complete')).toBe('ContrastDeliveries, run CONTRAST-R-6A1F: Complete');
  });
});
