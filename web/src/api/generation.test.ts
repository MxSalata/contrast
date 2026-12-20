import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest';
import type * as Client from './client';

// Each test takes a fresh client module, so the generation, the expiry and the listeners of one test never reach the
// next.
let c: typeof Client;
beforeEach(async () => {
  vi.resetModules();
  c = await import('./client');
});
afterEach(() => vi.unstubAllGlobals());

const json = (body: unknown, status = 200) =>
  new Response(JSON.stringify(body), { status, headers: { 'Content-Type': 'application/json' } });
const refusal = (status: number, code: string, message = 'Refused.') =>
  json({ code, message, correlationId: 'c-1' }, status);
const ctx = (generation: number) => ({ context: { generation, planId: `pl-${generation}-1` } });

/** A fetch that answers each request with `answer`, and keeps what was asked. */
function serve(answer: (path: string, request: Request) => Response | Promise<Response>) {
  const seen: Request[] = [];
  vi.stubGlobal('fetch', async (input: string, init: RequestInit) => {
    const request = new Request(new URL(input, 'http://localhost'), init);
    seen.push(request);
    return answer(new URL(request.url).pathname.replace('/contrast/api/v1', ''), request);
  });
  return seen;
}

/** A promise the test settles by hand, for an answer that is still on its way. */
function later<T>() {
  let settle!: (v: T) => void;
  const promise = new Promise<T>((r) => (settle = r));
  return { promise, settle };
}

describe('an expired workspace', () => {
  it('is announced once, after which nothing is asked until the person starts again', async () => {
    const changes: Client.GenerationChange[] = [];
    c.onGenerationChange((change) => changes.push(change));
    let expired = false;
    const seen = serve((path) => {
      if (path === '/workspace' && expired) return json({ created: true, visitorId: null, ...ctx(1) });
      if (expired) return refusal(410, 'workspace_expired', 'This demo workspace has expired.');
      return json(ctx(3));
    });
    await c.getWorkspace();
    expect(c.currentGeneration()).toBe(3);
    expect(c.workspaceExpired()).toBe(false);

    expired = true;
    const first = await c.listReleases().catch((e: unknown) => e);
    expect(first).toMatchObject({ status: 410, code: 'workspace_expired' });
    expect(c.workspaceExpired()).toBe(true);
    expect(changes).toEqual([{ reason: 'expired', previous: 3, next: null, context: null }]);

    // Every call but "Start again" is refused at once, with no request, so no poll reaches the server.
    const asked = seen.length;
    const again = await c.getBoard().catch((e: unknown) => e);
    expect(again).toMatchObject({ status: 410, code: 'workspace_expired' });
    await expect(c.resetWorkspace(c.newAction())).rejects.toMatchObject({ code: 'workspace_expired' });
    await expect(c.createWorkspace()).rejects.toMatchObject({ code: 'workspace_expired' });
    expect(seen).toHaveLength(asked);
    expect(changes).toHaveLength(1);

    const created = await c.startAgain();
    expect(created.context.generation).toBe(1);
    const start = seen.at(-1)!;
    expect([start.method, new URL(start.url).pathname]).toEqual(['POST', '/contrast/api/v1/workspace']);
    expect(start.headers.get('X-Contrast-Generation')).toBeNull();
    expect(start.headers.get('X-Contrast-Request')).toBe('1');
    expect(c.workspaceExpired()).toBe(false);
    expect(changes.at(-1)).toMatchObject({ reason: 'started', previous: 3, next: 1 });
    expect(c.currentGeneration()).toBe(1);
  });

  it('turns a change still on its way into a stale answer that nobody shows', async () => {
    const approval = later<Response>();
    serve((path) => {
      if (path === '/releases') return approval.promise;
      if (path === '/board') return refusal(410, 'workspace_expired');
      return json(ctx(2));
    });
    await c.getWorkspace();
    const approving = c.approveRelease('pv-2-1', c.newAction()).catch((e: unknown) => e);
    // A poll meets the expiry while the approval is still in flight.
    await c.getBoard().catch(() => undefined);
    expect(c.workspaceExpired()).toBe(true);
    approval.settle(json({ ...ctx(2), release: { releaseId: 'rel-2-1' } }, 201));
    const answer = await approving;
    expect(c.isStaleAnswer(answer)).toBe(true);
    expect(answer).toMatchObject({ status: 0, code: 'stale_generation' });
  });
});

describe('a reset', () => {
  it('announces the new generation with its context, and the answers of the old one that arrive late are ignored', async () => {
    const changes: Client.GenerationChange[] = [];
    const off = c.onGenerationChange((change) => changes.push(change));
    const slowRead = later<Response>();
    serve((path) => {
      if (path === '/workspace/reset') return json({ ...ctx(3), previousGeneration: 2 });
      if (path === '/shortages') return slowRead.promise;
      return json(ctx(2));
    });
    await c.getWorkspace();
    const reading = c.listShortages().catch((e: unknown) => e);
    const answer = await c.resetWorkspace(c.newAction());
    expect(answer.context.generation).toBe(3);
    expect(changes).toEqual([
      { reason: 'reset', previous: 2, next: 3, context: { generation: 3, planId: 'pl-3-1' } },
    ]);
    // The read sent before the reset answers with the old generation: not remembered, and marked stale.
    slowRead.settle(json({ ...ctx(2), items: [] }));
    expect(c.isStaleAnswer(await reading)).toBe(true);
    expect(c.currentGeneration()).toBe(3);
    // A repeat of the same reset replays its answer and announces nothing twice.
    await c.resetWorkspace(c.newAction());
    expect(changes).toHaveLength(1);
    off();
  });

  it('made in another tab is announced once, from a change sent with the generation the page holds', async () => {
    const changes: Client.GenerationChange[] = [];
    c.onGenerationChange((change) => changes.push(change));
    const legacy = vi.fn();
    c.setGenerationEndedHandler(legacy);
    serve((path) => {
      if (path === '/workspace') return json(ctx(2));
      return refusal(409, 'generation_ended', 'This workspace was reset.');
    });
    await c.getWorkspace();
    await expect(c.cancelRelease('rel-2-1', c.newAction())).rejects.toMatchObject({
      code: 'generation_ended',
    });
    expect(changes).toEqual([{ reason: 'ended', previous: 2, next: null, context: null }]);
    expect(legacy).toHaveBeenCalledOnce();
    // The same generation refused again announces nothing: asking again cannot go round in a loop.
    await expect(c.startPacking('rel-2-1', c.newAction())).rejects.toMatchObject({
      code: 'generation_ended',
    });
    expect(changes).toHaveLength(1);
  });

  it('made in another tab is announced once when a read answers first with the newer generation', async () => {
    const changes: Client.GenerationChange[] = [];
    c.onGenerationChange((change) => changes.push(change));
    let current = 2;
    const sent: (string | null)[] = [];
    serve((_path, request) => {
      if (request.method !== 'GET') sent.push(request.headers.get('X-Contrast-Generation'));
      return json({ ...ctx(current), items: [] });
    });
    await c.getWorkspace();
    expect(changes).toEqual([]);
    // Another tab resets the workspace; the page's next read is the first to hear of it.
    current = 3;
    await c.listReleases();
    expect(changes).toEqual([
      { reason: 'ended', previous: 2, next: 3, context: { generation: 3, planId: 'pl-3-1' } },
    ]);
    expect(c.currentGeneration()).toBe(3);
    // The next read of the same generation announces nothing more, and the next change carries the new generation.
    await c.getWorkspace();
    expect(changes).toHaveLength(1);
    await c.cancelRelease('rel-3-1', c.newAction());
    expect(sent).toEqual(['3']);
  });

  it("announces nothing extra for the page's own reset, whatever a read meanwhile carries", async () => {
    const changes: Client.GenerationChange[] = [];
    c.onGenerationChange((change) => changes.push(change));
    let current = 2;
    const held = later<Response>();
    serve((path) => {
      if (path === '/workspace/reset') return held.promise;
      return json({ ...ctx(current), items: [] });
    });
    await c.getWorkspace();
    const resetting = c.resetWorkspace(c.newAction());
    current = 3;
    await c.listReleases();
    held.settle(json(ctx(3)));
    await resetting;
    expect(changes.map((x) => x.reason)).toEqual(['reset']);
  });

  it("announces the generation as ended, once, when the page's own reset meets a reset made elsewhere first", async () => {
    const changes: Client.GenerationChange[] = [];
    c.onGenerationChange((change) => changes.push(change));
    const legacy = vi.fn();
    c.setGenerationEndedHandler(legacy);
    let current = 2;
    const held = later<Response>();
    serve((path) => {
      if (path === '/workspace/reset') return held.promise;
      return json({ ...ctx(current), items: [] });
    });
    await c.getWorkspace();
    // Another tab resets first; a read answered while this reset is on its way already carries the newer generation.
    const resetting = c.resetWorkspace(c.newAction()).catch((e: unknown) => e);
    current = 3;
    await c.listReleases();
    expect(changes).toEqual([]);
    held.settle(refusal(409, 'generation_ended', 'This workspace was reset.'));
    expect(await resetting).toMatchObject({ status: 409, code: 'generation_ended' });
    expect(changes).toEqual([{ reason: 'ended', previous: 2, next: null, context: null, ownReset: true }]);
    expect(legacy).toHaveBeenCalledOnce();
  });

  it("does not mark as the page's own reset a refusal of another call made while that reset is on its way", async () => {
    const changes: Client.GenerationChange[] = [];
    c.onGenerationChange((change) => changes.push(change));
    const held = later<Response>();
    serve((path) => {
      if (path === '/workspace/reset') return held.promise;
      if (path === '/workspace') return json(ctx(2));
      return refusal(409, 'generation_ended', 'This workspace was reset.');
    });
    await c.getWorkspace();
    // The reset's own answer then belongs to the generation announced as ended: it is a stale answer nobody shows.
    const resetting = c.resetWorkspace(c.newAction()).catch(() => undefined);
    // The page's own reset has ended generation 2 on the server; a change sent with it meanwhile is refused.
    await expect(c.cancelRelease('rel-2-1', c.newAction())).rejects.toMatchObject({
      code: 'generation_ended',
    });
    held.settle(json(ctx(3)));
    await resetting;
    expect(changes[0]).toEqual({ reason: 'ended', previous: 2, next: null, context: null });
    expect(changes.some((change) => change.ownReset)).toBe(false);
  });

  it("keeps the reset's own refusal generation_ended when a read refused meanwhile announced the end first", async () => {
    const changes: Client.GenerationChange[] = [];
    c.onGenerationChange((change) => changes.push(change));
    const held = later<Response>();
    serve((path) => {
      if (path === '/workspace/reset') return held.promise;
      if (path === '/workspace') return json(ctx(2));
      return refusal(409, 'generation_ended', 'This workspace was reset.');
    });
    await c.getWorkspace();
    const resetting = c.resetWorkspace(c.newAction()).catch((e: unknown) => e);
    await expect(c.listReleases()).rejects.toMatchObject({ code: 'generation_ended' });
    held.settle(refusal(409, 'generation_ended', 'This workspace was reset.'));
    expect(await resetting).toMatchObject({ status: 409, code: 'generation_ended' });
    expect(changes).toEqual([{ reason: 'ended', previous: 2, next: null, context: null }]);
  });

  it('announces a reset made elsewhere once when its refusal of the reset is the first to tell of it', async () => {
    const changes: Client.GenerationChange[] = [];
    c.onGenerationChange((change) => changes.push(change));
    serve((path) => {
      if (path === '/workspace') return json(ctx(2));
      return refusal(409, 'generation_ended', 'This workspace was reset.');
    });
    await c.getWorkspace();
    await expect(c.resetWorkspace(c.newAction())).rejects.toMatchObject({ code: 'generation_ended' });
    expect(changes).toEqual([{ reason: 'ended', previous: 2, next: null, context: null, ownReset: true }]);
  });

  it('asks nothing for an address kept from an older generation, and announces nothing', async () => {
    const changes: Client.GenerationChange[] = [];
    c.onGenerationChange((change) => changes.push(change));
    const seen = serve((path) =>
      path === '/workspace' ? json(ctx(4)) : refusal(409, 'generation_ended', 'Not this generation.'),
    );
    await c.getWorkspace();
    await expect(c.getRelease('rel-2-1')).rejects.toMatchObject({ code: 'stale_generation' });
    await expect(c.getOperation('op-3-7')).rejects.toMatchObject({ code: 'stale_generation' });
    await expect(c.getShortage('se-3-PART001-1')).rejects.toMatchObject({ code: 'stale_generation' });
    expect(seen.map((r) => new URL(r.url).pathname)).toEqual(['/contrast/api/v1/workspace']);
    // A change naming an older id is still sent: the answer refuses it, and that says nothing new either.
    await expect(c.cancelRelease('rel-2-1', c.newAction())).rejects.toMatchObject({
      code: 'generation_ended',
    });
    expect(changes).toEqual([]);
  });

  it("does not read the old generation's shortage again once a reset has answered", async () => {
    let generation = 1;
    const seen = serve((path) =>
      path === '/workspace/reset'
        ? json({ ...ctx(++generation), previousGeneration: generation - 1 })
        : path.startsWith('/shortages/se-1-')
          ? refusal(404, 'not_found', 'No such shortage.')
          : json(ctx(generation)),
    );
    await c.getWorkspace();
    await c.resetWorkspace(c.newAction());
    await expect(c.getShortage('se-1-PART001-1')).rejects.toMatchObject({ code: 'stale_generation' });
    expect(seen.some((r) => new URL(r.url).pathname.includes('/shortages/se-1-'))).toBe(false);
  });
});

describe('the listeners', () => {
  it('run in the order they were registered, and one removed hears nothing more', async () => {
    const heard: string[] = [];
    const offA = c.onGenerationChange(() => heard.push('a'));
    c.onGenerationChange(() => heard.push('b'));
    serve((path) =>
      path === '/workspace/reset' ? json({ ...ctx(heard.length + 2), previousGeneration: 1 }) : json(ctx(1)),
    );
    await c.getWorkspace();
    await c.resetWorkspace(c.newAction());
    offA();
    await c.resetWorkspace(c.newAction());
    expect(heard).toEqual(['a', 'b', 'b']);
  });
});
