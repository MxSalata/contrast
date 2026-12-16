// A visit replaced under an open tab: an answer that names another workspace, with no start or reset of the page's own
// under way, ends the visit the page showed as an expired one does, and nothing more is read or sent for it.
import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest';
import type * as Client from './client';

// Each test takes a fresh client module, so the generation, the workspace and the expiry of one test never reach the next.
let c: typeof Client;
beforeEach(async () => {
  vi.resetModules();
  c = await import('./client');
});
afterEach(() => vi.unstubAllGlobals());

const json = (body: unknown, status = 200) =>
  new Response(JSON.stringify(body), { status, headers: { 'Content-Type': 'application/json' } });
const ctx = (workspaceId: string, generation = 1) => ({
  context: { workspaceId, generation, planId: `pl-${generation}-1` },
});

/** A fetch that answers every request from the workspace `current()` names, and keeps what was asked. */
function serve(current: () => string) {
  const seen: Request[] = [];
  vi.stubGlobal('fetch', async (input: string, init: RequestInit) => {
    const request = new Request(new URL(input, 'http://localhost'), init);
    seen.push(request);
    return json({ ...ctx(current()), items: [], created: false });
  });
  return seen;
}

describe('a visit replaced under an open tab', () => {
  it('is announced once as ended when an answer comes from another workspace of the same generation', async () => {
    const changes: Client.GenerationChange[] = [];
    c.onGenerationChange((change) => changes.push(change));
    let visit = 'v-a-friday';
    const seen = serve(() => visit);
    await c.createWorkspace();
    await c.listReleases();
    expect(changes).toEqual([]);
    // The next day a new tab made a new visit; this tab's next read is answered from it, also at generation 1.
    visit = 'v-b-friday';
    await expect(c.listReleases()).rejects.toSatisfy(c.isStaleAnswer);
    expect(changes).toEqual([{ reason: 'expired', previous: 1, next: null, context: null }]);
    expect(c.workspaceExpired()).toBe(true);
    // Nothing more is read or sent for the old visit: no change reaches the new one.
    const before = seen.length;
    await expect(c.cancelRelease('rel-1-1', c.newAction())).rejects.toBeInstanceOf(c.ApiError);
    await expect(c.listReleases()).rejects.toBeInstanceOf(c.ApiError);
    expect(seen).toHaveLength(before);
    expect(changes).toHaveLength(1);
  });

  it('joins the new visit with Start again, and announces nothing more for its answers', async () => {
    const changes: Client.GenerationChange[] = [];
    c.onGenerationChange((change) => changes.push(change));
    let visit = 'v-a-friday';
    serve(() => visit);
    await c.createWorkspace();
    visit = 'v-b-friday';
    await expect(c.getWorkspace()).rejects.toSatisfy(c.isStaleAnswer);
    await c.startAgain();
    expect(changes.map((x) => x.reason)).toEqual(['expired', 'started']);
    expect(c.workspaceExpired()).toBe(false);
    await c.listReleases();
    await c.getWorkspace();
    expect(changes).toHaveLength(2);
  });

  it('announces nothing for answers of the same workspace', async () => {
    const changes: Client.GenerationChange[] = [];
    c.onGenerationChange((change) => changes.push(change));
    serve(() => 'v-a-friday');
    await c.createWorkspace();
    await c.listReleases();
    await c.getWorkspace();
    expect(changes).toEqual([]);
    expect(c.workspaceExpired()).toBe(false);
  });
});
