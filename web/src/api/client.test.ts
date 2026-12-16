import { afterEach, describe, expect, it, vi } from 'vitest';
import {
  ApiError,
  CHANGE_ANSWER_MS,
  boundReads,
  FIRST_READ_ANSWER_MS,
  isFirstReadUnanswered,
  READ_ANSWER_MS,
  cancelRelease,
  correlationId,
  getImportReport,
  getOperation,
  getReady,
  getShortage,
  getWorkspace,
  isOperationAnswer,
  listAudit,
  newAction,
  refreshPlan,
  resetWorkspace,
  setGenerationEndedHandler,
  startPacking,
  uuid4,
} from './client';
import type { PackingStartAnswer } from './types';

afterEach(() => vi.unstubAllGlobals());

describe('the client', () => {
  it('makes lower-case version 4 keys and correlation ids of the agreed form', () => {
    for (let i = 0; i < 50; i++) {
      expect(uuid4()).toMatch(/^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/);
      expect(correlationId()).toMatch(/^c-[0-9a-f]{24}$/);
    }
    const a = newAction();
    expect(a.idempotencyKey).not.toBe(newAction().idempotencyKey);
  });

  it('throws the answer as an ApiError with its message, and reads everything again when a generation ended', async () => {
    const ended = vi.fn();
    setGenerationEndedHandler(ended);
    vi.stubGlobal(
      'fetch',
      async () =>
        new Response(
          JSON.stringify({
            code: 'generation_ended',
            message: 'This workspace was reset.',
            correlationId: 'c-1',
          }),
          {
            status: 409,
            headers: { 'Content-Type': 'application/json' },
          },
        ),
    );
    const error = await getShortage('se-1-PART001-1').catch((e: unknown) => e);
    expect(error).toBeInstanceOf(ApiError);
    expect((error as ApiError).message).toBe('This workspace was reset.');
    expect((error as ApiError).code).toBe('generation_ended');
    expect(ended).toHaveBeenCalledOnce();
  });

  it("takes a gateway's 5xx with a JSON body that is not Contrast's own as no answer, and Contrast's own 5xx as its answer", async () => {
    vi.stubGlobal(
      'fetch',
      async () =>
        new Response(JSON.stringify({ error: 'Bad Gateway' }), {
          status: 502,
          headers: { 'Content-Type': 'application/json' },
        }),
    );
    const gateway = await getWorkspace().catch((e: unknown) => e);
    expect(gateway).toBeInstanceOf(ApiError);
    expect((gateway as ApiError).code).toBe('no_answer');
    expect((gateway as ApiError).status).toBe(502);
    vi.stubGlobal(
      'fetch',
      async () =>
        new Response(
          JSON.stringify({
            code: 'production_stopped',
            message: 'The production is stopped.',
            correlationId: 'c-2',
          }),
          { status: 503, headers: { 'Content-Type': 'application/json' } },
        ),
    );
    const own = await getWorkspace().catch((e: unknown) => e);
    expect(own).toBeInstanceOf(ApiError);
    expect((own as ApiError).code).toBe('production_stopped');
    expect((own as ApiError).message).toBe('The production is stopped.');
  });

  it('reads on the page origin under /contrast/api/v1 with no change headers on a read', async () => {
    const seen: Request[] = [];
    vi.stubGlobal('fetch', async (input: string, init: RequestInit) => {
      seen.push(new Request(new URL(input, 'http://localhost'), init));
      return new Response('{"items":[]}', { status: 200 });
    });
    await getShortage('se-1-PART001-1');
    expect(new URL(seen[0].url).pathname).toBe('/contrast/api/v1/shortages/se-1-PART001-1');
    expect(seen[0].headers.get('X-Contrast-Request')).toBeNull();
    expect(seen[0].headers.get('Idempotency-Key')).toBeNull();
    expect(seen[0].headers.get('X-Correlation-Id')).toMatch(/^c-[0-9a-f]{24}$/);
  });

  it('gives up a change that has no answer after a while, as nothing answering, and a read after an action after its own shorter wait', async () => {
    vi.useFakeTimers();
    try {
      const signals: (AbortSignal | null | undefined)[] = [];
      // A server that never answers: the request ends only when the page gives it up.
      vi.stubGlobal('fetch', (_input: string, init: RequestInit) => {
        signals.push(init.signal);
        return new Promise<Response>((_, fail) =>
          init.signal?.addEventListener('abort', () => fail(new DOMException('gave up', 'AbortError'))),
        );
      });
      const reset = resetWorkspace(newAction());
      const outcome = expect(reset).rejects.toMatchObject({ status: 0, code: 'no_answer' });
      await vi.advanceTimersByTimeAsync(CHANGE_ANSWER_MS - 1);
      expect(signals[0]?.aborted).toBe(false);
      await vi.advanceTimersByTimeAsync(1);
      await outcome;
      // A page's first reads wait longer than a change, and one with no answer then is to be asked again.
      boundReads(false);
      const first = getShortage('se-1-PART001-1');
      const firstOutcome = expect(first).rejects.toMatchObject({ status: 0, code: 'first_read_unanswered' });
      expect(FIRST_READ_ANSWER_MS).toBeGreaterThan(CHANGE_ANSWER_MS);
      await vi.advanceTimersByTimeAsync(FIRST_READ_ANSWER_MS - 1);
      expect(signals[1]?.aborted).toBe(false);
      await vi.advanceTimersByTimeAsync(1);
      await firstOutcome;
      expect(isFirstReadUnanswered(await first.catch((e: unknown) => e))).toBe(true);
      // After the reader's own action a read waits less than a change, and is given up too: the part waiting for it
      // then offers to read it again.
      boundReads();
      const read = getShortage('se-1-PART001-1');
      const readOutcome = expect(read).rejects.toMatchObject({ status: 0, code: 'no_answer' });
      expect(READ_ANSWER_MS).toBeLessThan(CHANGE_ANSWER_MS);
      await vi.advanceTimersByTimeAsync(READ_ANSWER_MS - 1);
      expect(signals[2]?.aborted).toBe(false);
      await vi.advanceTimersByTimeAsync(1);
      await readOutcome;
      boundReads(false);
    } finally {
      vi.useRealTimers();
    }
  });
});

describe('the changes and reads added for the release, the packing list and the drawer', () => {
  const answers = (body: unknown, status = 200) => {
    const seen: Request[] = [];
    vi.stubGlobal('fetch', async (input: string, init: RequestInit) => {
      seen.push(new Request(new URL(input, 'http://localhost'), init));
      return new Response(JSON.stringify(body), { status, headers: { 'Content-Type': 'application/json' } });
    });
    return seen;
  };
  const context = { generation: 3 };

  it('sends each keyed change with its key, its correlation id, the change header and the generation', async () => {
    const seen = answers({
      context,
      release: {},
      previousGeneration: 2,
      cleanupOperation: {},
      published: false,
    });
    // The generation the page saw last is the one every change carries.
    await getWorkspace();
    const actions = [newAction(), newAction(), newAction()];
    await cancelRelease('rel-3-1', actions[0], 'Wrong day');
    await startPacking('rel-3-1', actions[1]);
    await resetWorkspace(actions[2]);
    const changes = seen.slice(1);
    expect(changes.map((r) => [r.method, new URL(r.url).pathname])).toEqual([
      ['POST', '/contrast/api/v1/releases/rel-3-1/cancel'],
      ['POST', '/contrast/api/v1/releases/rel-3-1/packing/start'],
      ['POST', '/contrast/api/v1/workspace/reset'],
    ]);
    changes.forEach((r, i) => {
      expect(r.headers.get('Idempotency-Key')).toBe(actions[i].idempotencyKey);
      expect(r.headers.get('X-Correlation-Id')).toBe(actions[i].correlationId);
      expect(r.headers.get('X-Contrast-Request')).toBe('1');
      expect(r.headers.get('X-Contrast-Generation')).toBe('3');
    });
    expect(await changes[0].json()).toEqual({ reason: 'Wrong day' });
    expect(await changes[1].json()).toEqual({});
  });

  it('asks for the plan again with no key, its own correlation id, the change header and the generation', async () => {
    const seen = answers({ context, published: false });
    await getWorkspace();
    await refreshPlan();
    await refreshPlan();
    const [first, second] = seen.slice(1);
    expect(new URL(first.url).pathname).toBe('/contrast/api/v1/plan/refresh');
    expect(first.method).toBe('POST');
    expect(first.headers.get('Idempotency-Key')).toBeNull();
    expect(first.headers.get('X-Contrast-Request')).toBe('1');
    expect(first.headers.get('X-Contrast-Generation')).toBe('3');
    expect(first.headers.get('X-Correlation-Id')).toMatch(/^c-[0-9a-f]{24}$/);
    expect(second.headers.get('X-Correlation-Id')).not.toBe(first.headers.get('X-Correlation-Id'));
    expect(await first.json()).toEqual({});
  });

  it('reads GET /health/ready and takes its 503 answer, in the same shape, as an answer', async () => {
    const body = {
      state: 'not_ready',
      version: '1.0.0',
      checkedAt: '2026-12-11T09:00:00Z',
      stages: [],
      checks: [],
    };
    const seen = answers(body, 503);
    expect(await getReady()).toEqual(body);
    expect(new URL(seen[0].url).pathname).toBe('/contrast/api/v1/health/ready');
    expect(seen[0].method).toBe('GET');
  });

  it('cancels with an empty body when no reason is given', async () => {
    const seen = answers({ context, release: {} });
    await cancelRelease('rel-1-1', newAction());
    expect(await seen[0].json()).toEqual({});
  });

  it('tells a packing start that answered with an operation from one that answered with the release', () => {
    const op = { context, operation: { operationId: 'op-1-4' } } as unknown as PackingStartAnswer;
    const rel = { context, release: { releaseId: 'rel-1-1' } } as unknown as PackingStartAnswer;
    expect(isOperationAnswer(op)).toBe(true);
    expect(isOperationAnswer(rel)).toBe(false);
  });

  it('reads an operation, the audit by type and subject, and the import report with no change headers', async () => {
    const seen = answers({ context, items: [], page: { limit: 50, nextCursor: null, total: 0 } });
    await getOperation('op-3-4');
    await listAudit({ type: 'late_work_refused', subject: 'pt-1-1' });
    await listAudit();
    await getImportReport();
    const urls = seen.map((r) => new URL(r.url));
    expect(urls.map((u) => u.pathname)).toEqual([
      '/contrast/api/v1/operations/op-3-4',
      '/contrast/api/v1/audit',
      '/contrast/api/v1/audit',
      '/contrast/api/v1/import/report',
    ]);
    expect(urls[1].searchParams.get('type')).toBe('late_work_refused');
    expect(urls[1].searchParams.get('subject')).toBe('pt-1-1');
    expect(urls[2].search).toBe('');
    for (const r of seen) {
      expect(r.method).toBe('GET');
      expect(r.headers.get('X-Contrast-Request')).toBeNull();
      expect(r.headers.get('Idempotency-Key')).toBeNull();
    }
  });
});
