import { describe, expect, it } from 'vitest';
import type { Context, ScoRun, ScoRunAnswer } from '@/api/types';
import { SCO_BUSY_POLL_MS, SCO_RUN_POLL_MS, scoPollMs } from '@/api/hooks';
import { scoViewOf } from './scoView';

const context = { generation: 2, planId: 'pl-2-1', planRevision: 1 } as Context;

const run = (more: Partial<ScoRun> = {}): ScoRun => ({
  runId: 'sr-2-4f0c2a9b7d1e',
  productRunUid: 'CONTRAST-R-6A1F00000000000000000000',
  templateName: 'ContrastDeliveries',
  kind: 'own',
  state: 'complete',
  productStatus: 'Complete',
  requestedAt: '2026-12-20T14:02:11Z',
  startedAt: '2026-12-20T14:02:13Z',
  endedAt: '2026-12-20T14:02:17Z',
  readAt: '2026-12-20T14:02:18Z',
  elapsedSeconds: 6,
  generation: 2,
  planId: 'pl-2-1',
  failure: null,
  rows: [],
  agreement: 'same_orders',
  recommendedShipmentId: null,
  orderIdsCompared: true,
  ...more,
});

const answer = (more: Partial<ScoRunAnswer> = {}): ScoRunAnswer => ({
  context,
  state: 'idle',
  stale: false,
  staleReason: null,
  untouched: true,
  canStart: true,
  cannotStart: null,
  productAnswered: true,
  run: null,
  baseRun: null,
  ...more,
});

describe('the view of a run of the deliveries in Supply Chain Orchestrator', () => {
  it('is off when the feature is off, or nothing has answered', () => {
    expect(scoViewOf(answer({ state: 'off', canStart: false, cannotStart: 'off' }))).toBe('off');
    expect(scoViewOf(undefined)).toBe('off');
  });

  it('is idle with no run and no run for the untouched snapshot', () => {
    expect(scoViewOf(answer())).toBe('idle');
  });

  it('is base with no run of its own and a complete run for the untouched snapshot', () => {
    expect(scoViewOf(answer({ baseRun: run({ kind: 'base', generation: 1, planId: 'pl-1-1' }) }))).toBe(
      'base',
    );
  });

  it('is queued while the run is requested or queued in the product', () => {
    expect(scoViewOf(answer({ state: 'requested', run: run({ state: 'requested', agreement: null }) }))).toBe(
      'queued',
    );
    expect(scoViewOf(answer({ state: 'queued', run: run({ state: 'queued', agreement: null }) }))).toBe(
      'queued',
    );
  });

  it('is running while the product runs it', () => {
    expect(scoViewOf(answer({ state: 'running', run: run({ state: 'running', agreement: null }) }))).toBe(
      'running',
    );
  });

  it('is complete-same when every changed order matches', () => {
    expect(scoViewOf(answer({ state: 'complete', run: run() }))).toBe('complete-same');
  });

  it('is complete-counts when the counts match and the orders were not compared', () => {
    expect(scoViewOf(answer({ state: 'complete', run: run({ agreement: 'same_counts' }) }))).toBe(
      'complete-counts',
    );
  });

  it('is differs when a row of the run differs', () => {
    expect(scoViewOf(answer({ state: 'complete', run: run({ agreement: 'differs' }) }))).toBe('differs');
  });

  it('is failed for a run that failed or was retired', () => {
    const failure = { code: 'timeout' as const, text: 'the run did not complete within 60 seconds' };
    expect(
      scoViewOf(answer({ state: 'failed', run: run({ state: 'failed', agreement: null, failure }) })),
    ).toBe('failed');
    expect(
      scoViewOf(answer({ state: 'retired', run: run({ state: 'retired', agreement: null, failure }) })),
    ).toBe('failed');
  });

  it('is stale for a complete run made before a release, receipt or reset', () => {
    expect(
      scoViewOf(answer({ state: 'complete', stale: true, staleReason: 'plan_changed', run: run() })),
    ).toBe('stale');
    expect(
      scoViewOf(
        answer({ state: 'complete', stale: true, staleReason: 'reset', run: run({ generation: 1 }) }),
      ),
    ).toBe('stale');
  });

  it('is failed, not stale, for a run a reset retired while it ran', () => {
    const failure = { code: 'reset' as const, text: 'the workspace was reset while the run was going' };
    expect(
      scoViewOf(
        answer({
          state: 'retired',
          stale: true,
          staleReason: 'reset',
          run: run({ generation: 1, state: 'retired', agreement: null, failure }),
        }),
      ),
    ).toBe('failed');
  });

  it('is busy on a press refused as busy, or when the product is busy and no run of this generation stands', () => {
    expect(scoViewOf(answer(), true)).toBe('busy');
    expect(scoViewOf(answer({ canStart: false, cannotStart: 'busy' }))).toBe('busy');
    expect(
      scoViewOf(
        answer({
          canStart: false,
          cannotStart: 'busy',
          stale: true,
          staleReason: 'reset',
          run: run({ generation: 1 }),
        }),
      ),
    ).toBe('busy');
    // A run of this generation is shown as it stands, whoever else keeps the product busy.
    expect(scoViewOf(answer({ state: 'complete', canStart: false, cannotStart: 'busy', run: run() }))).toBe(
      'complete-same',
    );
  });
});

describe('how often the run is read again', () => {
  it('every 2 s while a run goes, or while a run a reset retired still keeps a new one from starting', () => {
    const going = answer({ state: 'queued', run: run({ state: 'queued', agreement: null }) });
    expect(scoPollMs(going)).toBe(SCO_RUN_POLL_MS);
    const failure = { code: 'reset' as const, text: 'the workspace was reset while the run was going' };
    const retired = run({ generation: 1, state: 'retired', agreement: null, failure });
    const after = answer({ state: 'retired', run: retired, canStart: false, cannotStart: 'active' });
    expect(scoPollMs(after)).toBe(SCO_RUN_POLL_MS);
  });

  it('every 15 s while the product is busy, and not on a timer otherwise', () => {
    expect(scoPollMs(answer({ canStart: false, cannotStart: 'busy' }))).toBe(SCO_BUSY_POLL_MS);
    expect(scoPollMs(answer({ state: 'complete', run: run() }))).toBe(false);
    expect(scoPollMs(answer())).toBe(false);
    expect(scoPollMs(undefined)).toBe(false);
  });
});
