import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest';
import {
  ApiError,
  approveRelease,
  BUSY_WAITS_MS,
  isBusy,
  newAction,
  previewRelease,
  recordReceipt,
} from './client';
import { BUSY_READ_TRIES, createQueryClient, RETRY_AFTER_MAX_MS } from './hooks';

/**
 * A busy workspace passes by itself: a change answered "the workspace is busy" made nothing and is sent again by the
 * page, the same action with the same key, and a read answered so is asked again, before the reader is shown anything.
 */

const busy = (retryAfter?: string) =>
  new Response(
    JSON.stringify({
      code: 'workspace_busy',
      message: 'The workspace is busy; try again.',
      correlationId: 'c-0',
    }),
    {
      status: 503,
      headers: { 'Content-Type': 'application/json', ...(retryAfter ? { 'Retry-After': retryAfter } : {}) },
    },
  );
const ok = (body: unknown) =>
  new Response(JSON.stringify(body), { status: 200, headers: { 'Content-Type': 'application/json' } });

/** Answers the first `times` requests busy, then with `body`; keeps every request. */
function serve(times: number, body: unknown, retryAfter?: string) {
  const sent: Request[] = [];
  vi.stubGlobal('fetch', (input: RequestInfo | URL, init?: RequestInit) => {
    sent.push(new Request(new URL(String(input), 'http://localhost'), init));
    return Promise.resolve(sent.length <= times ? busy(retryAfter) : ok(body));
  });
  return sent;
}

beforeEach(() => {
  vi.useFakeTimers();
});
afterEach(() => {
  vi.useRealTimers();
  vi.unstubAllGlobals();
});

describe('a change answered that the workspace is busy', () => {
  it('is sent again by itself after 1 and 2 seconds, and its answer is the one the reader gets', async () => {
    const sent = serve(2, { previewToken: 'p-1' });
    const answer = previewRelease({ selection: 'due_now' });
    await vi.advanceTimersByTimeAsync(0);
    expect(sent).toHaveLength(1);
    await vi.advanceTimersByTimeAsync(BUSY_WAITS_MS[0] - 1);
    expect(sent).toHaveLength(1);
    await vi.advanceTimersByTimeAsync(1);
    expect(sent).toHaveLength(2);
    await vi.advanceTimersByTimeAsync(BUSY_WAITS_MS[1]);
    expect(sent).toHaveLength(3);
    await expect(answer).resolves.toEqual({ previewToken: 'p-1' });
  });

  it('goes again with the same key and the same correlation id', async () => {
    const sent = serve(1, { release: { releaseId: 'rel-1-1' } });
    const answer = approveRelease('p-1', newAction());
    await vi.advanceTimersByTimeAsync(BUSY_WAITS_MS[0]);
    await answer;
    expect(sent).toHaveLength(2);
    expect(sent[0].headers.get('Idempotency-Key')).toBeTruthy();
    expect(sent[1].headers.get('Idempotency-Key')).toBe(sent[0].headers.get('Idempotency-Key'));
    expect(sent[1].headers.get('X-Correlation-Id')).toBe(sent[0].headers.get('X-Correlation-Id'));
  });

  it('waits as long as the answer names, never longer than the longest wait of its own', async () => {
    const sent = serve(1, { previewToken: 'p-1' }, '3');
    const answer = previewRelease({ selection: 'due_now' });
    await vi.advanceTimersByTimeAsync(2_999);
    expect(sent).toHaveLength(1);
    await vi.advanceTimersByTimeAsync(1);
    expect(sent).toHaveLength(2);
    await answer;
    const slow = serve(1, { previewToken: 'p-2' }, '60');
    const second = previewRelease({ selection: 'due_now' });
    await vi.advanceTimersByTimeAsync(BUSY_WAITS_MS[BUSY_WAITS_MS.length - 1]);
    expect(slow).toHaveLength(2);
    await second;
  });

  it('is shown as busy only after three more tries', async () => {
    const sent = serve(99, {});
    const answer = previewRelease({ selection: 'due_now' }).catch((e: unknown) => e);
    await vi.advanceTimersByTimeAsync(BUSY_WAITS_MS.reduce((a, b) => a + b, 0) + 1_000);
    const error = await answer;
    expect(sent).toHaveLength(1 + BUSY_WAITS_MS.length);
    expect(isBusy(error)).toBe(true);
    expect((error as ApiError).message).toBe('The workspace is busy; try again.');
  });

  it('leaves a receipt to its dialog, which tries again in its own way', async () => {
    const sent = serve(99, {});
    const answer = recordReceipt({ shipmentId: 's-1', lines: [] } as never, newAction()).catch(
      (e: unknown) => e,
    );
    await vi.advanceTimersByTimeAsync(10_000);
    expect(isBusy(await answer)).toBe(true);
    expect(sent).toHaveLength(1);
  });

  it('is not taken for the conflict of the same name, which is shown at once', () => {
    const conflict = new ApiError({
      status: 409,
      code: 'workspace_busy',
      message: 'The workspace is busy with another change; try again.',
      correlationId: null,
      details: null,
      retryAfter: null,
    });
    expect(isBusy(conflict)).toBe(false);
  });
});

describe('a read answered that the workspace is busy', () => {
  it('is asked four more times, 1, 2, 4 and 8 seconds apart or as long as the answer names if that is longer', () => {
    const options = createQueryClient().getDefaultOptions().queries!;
    const retry = options.retry as (n: number, e: unknown) => boolean;
    const delay = options.retryDelay as (n: number, e: unknown) => number;
    const error = (retryAfter: number | null) =>
      new ApiError({
        status: 503,
        code: 'workspace_busy',
        message: 'The workspace is busy; try again.',
        correlationId: null,
        details: null,
        retryAfter,
      });
    expect(BUSY_READ_TRIES).toBe(4);
    expect([0, 1, 2, 3, 4].map((n) => retry(n, error(null)))).toEqual([true, true, true, true, false]);
    expect([0, 1, 2, 3].map((n) => delay(n, error(null)))).toEqual([1_000, 2_000, 4_000, 8_000]);
    expect([0, 1, 2, 3].map((n) => delay(n, error(1)))).toEqual([1_000, 2_000, 4_000, 8_000]);
    expect(delay(0, error(5))).toBe(5_000);
    expect(delay(0, error(120))).toBe(RETRY_AFTER_MAX_MS);
  });
});
