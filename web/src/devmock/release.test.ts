import { createHash } from 'node:crypto';
import { readFileSync } from 'node:fs';
import { resolve } from 'node:path';
import { describe, expect, it } from 'vitest';
import extrasText from '../../../tests/reference/extras.json?raw';
import { createMockApi, SUPPLIED_FILES, type MockOptions } from './api';

/** The supplied files, read from the repository as the installation reads them. */
const DATASET = resolve(process.cwd(), '..', 'data', 'dataset');

type Api = ReturnType<typeof createMockApi>;

let keys = 0;
const nextKey = () => `00000000-0000-4000-8000-${String(++keys).padStart(12, '0')}`;

async function send(
  api: Api,
  method: string,
  path: string,
  body?: unknown,
  headers: Record<string, string> = {},
) {
  const h: Record<string, string> = { ...headers };
  if (method === 'POST') {
    h['X-Contrast-Request'] = '1';
    h['Content-Type'] = 'application/json';
  }
  const r = await api.handle(
    new Request(`http://localhost/contrast/api/v1${path}`, {
      method,
      headers: h,
      body: body === undefined ? undefined : JSON.stringify(body),
    }),
  );
  return { status: r.status, headers: r.headers, body: await r.json() };
}
const get = (api: Api, path: string) => send(api, 'GET', path);
const change = (api: Api, path: string, body: unknown = {}, key: string | null = nextKey()) =>
  send(api, 'POST', path, body, key ? { 'Idempotency-Key': key } : {});

/** Previews every order due now and approves the preview: the release of the 94 ready orders due now. */
async function releaseDueNow(api: Api) {
  const p = await change(api, '/releases/preview', { selection: 'due_now' }, null);
  const a = await change(api, '/releases', { previewToken: p.body.previewToken });
  expect(a.status).toBe(201);
  return { preview: p.body, release: a.body.release };
}

/** A mock whose clock the test moves. */
function clocked(options: MockOptions = {}) {
  let t = Date.UTC(2026, 11, 11, 14, 0, 0);
  const api = createMockApi({ now: () => t, ...options });
  return { api, advance: (ms: number) => (t += ms) };
}

describe("the mock's release of the orders due now", () => {
  const extras = JSON.parse(extrasText);
  const after = extras.afterReleaseOfDueNow;
  const takes: Record<
    string,
    { units: number; lotCount: number; lots: { lotId: string; quantity: number }[] }
  > = extras.dueNowReleaseTakes;

  it('lists the picks of the 94 ready orders due now as the reference takes them, part by part and lot by lot', async () => {
    const api = createMockApi();
    await releaseDueNow(api);
    const { status, body } = await get(api, '/releases/rel-1-1');
    expect(status).toBe(200);
    const release = body.release;
    expect(release.totals).toEqual({
      orders: after.releasedOrders,
      baskets: after.releasedBaskets,
      units: Object.values(after.reservedUnitsByPart as Record<string, number>).reduce((n, u) => n + u, 0),
      lots: after.reservedLots,
    });
    expect(release.orders).toHaveLength(after.releasedOrders);
    const ids = new Set(release.orders.map((o: { orderId: string }) => o.orderId));
    for (const x of after.excluded as { orderId: string }[]) expect(ids.has(x.orderId)).toBe(false);
    const positions = release.orders.map((o: { position: number }) => o.position);
    expect(positions).toEqual([...positions].sort((a, b) => a - b));

    // Every lot each part takes, summed over the manifest's picks, is the reference's take of that lot.
    const byLot = new Map<string, number>();
    for (const o of release.orders)
      for (const k of o.picks as { partId: string; lotId: string; quantity: number }[])
        byLot.set(`${k.partId} ${k.lotId}`, (byLot.get(`${k.partId} ${k.lotId}`) ?? 0) + k.quantity);
    const expected = new Map<string, number>();
    for (const [part, take] of Object.entries(takes))
      for (const lot of take.lots) expected.set(`${part} ${lot.lotId}`, lot.quantity);
    expect(byLot).toEqual(expected);

    for (const p of release.perPart as { partId: string; units: number; lots: number }[]) {
      expect(p.units).toBe(takes[p.partId].units);
      expect(p.units).toBe(after.reservedUnitsByPart[p.partId]);
      expect(p.lots).toBe(takes[p.partId].lotCount);
    }
    expect(release.perPart.map((p: { partId: string }) => p.partId)).toEqual(Object.keys(takes).sort());
    expect(release.packingStartedAt).toBeNull();
  });

  it('gives the preview the same manifest, and leaves the manifest out of the release list', async () => {
    const api = createMockApi();
    const { preview, release } = await releaseDueNow(api);
    expect(preview.totals).toEqual(release.totals);
    expect(preview.perPart).toEqual(release.perPart);
    expect(preview.orders).toEqual(release.orders);
    const list = await get(api, '/releases');
    expect(list.body.items[0].releaseId).toBe('rel-1-1');
    expect(list.body.items[0].orders).toBeUndefined();
    expect(list.body.items[0].packingStartedAt).toBeNull();
  });
});

describe("the mock's approval refusals", () => {
  it('answers 409 preview_expired for an unknown preview and for one past its time', async () => {
    const { api, advance } = clocked();
    const unknown = await change(api, '/releases', { previewToken: 'pv-1-99' });
    expect([unknown.status, unknown.body.code]).toEqual([409, 'preview_expired']);
    const p = await change(api, '/releases/preview', { selection: 'due_now' }, null);
    advance(901_000);
    const late = await change(api, '/releases', { previewToken: p.body.previewToken });
    expect([late.status, late.body.code]).toEqual([409, 'preview_expired']);
    expect((await get(api, '/releases')).body.items).toEqual([]);
  });

  it('answers 409 stale_preview for a preview already approved, and for one whose orders changed', async () => {
    const api = createMockApi();
    const p = await change(api, '/releases/preview', { selection: 'due_now' }, null);
    api.staleApproval([
      { orderId: p.body.orders[0].orderId, change: 'state_changed', before: 'ready', after: 'short' },
    ]);
    const changed = await change(api, '/releases', { previewToken: p.body.previewToken });
    expect([changed.status, changed.body.code]).toEqual([409, 'stale_preview']);
    expect(changed.body.details.changes[0].change).toBe('state_changed');
    api.staleApproval(null);
    expect((await change(api, '/releases', { previewToken: p.body.previewToken })).status).toBe(201);
    const again = await change(api, '/releases', { previewToken: p.body.previewToken });
    expect([again.status, again.body.code, again.body.details]).toEqual([
      409,
      'stale_preview',
      { previewState: 'used' },
    ]);
  });

  it('replays an approval sent again with the same key, so one release exists', async () => {
    const api = createMockApi();
    const p = await change(api, '/releases/preview', { selection: 'due_now' }, null);
    const key = nextKey();
    const first = await change(api, '/releases', { previewToken: p.body.previewToken }, key);
    const repeat = await change(api, '/releases', { previewToken: p.body.previewToken }, key);
    expect(repeat.status).toBe(201);
    expect(repeat.headers.get('Idempotency-Replayed')).toBe('true');
    expect(repeat.body).toEqual(first.body);
    expect((await get(api, '/releases')).body.items).toHaveLength(1);
    const other = await change(api, '/releases', { previewToken: 'pv-1-2' }, key);
    expect(other.body.code).toBe('idempotency_conflict');
  });
});

describe("the mock's cancel and packing start", () => {
  it('cancels a release before packing, makes its orders ready again, and refuses a second cancel', async () => {
    const api = createMockApi();
    await releaseDueNow(api);
    expect(api.summary().byState.released.orders).toBe(94);
    const c = await change(api, '/releases/rel-1-1/cancel', { reason: 'Wrong day' });
    expect(c.status).toBe(200);
    expect(c.body.release.state).toBe('cancelled');
    expect(c.body.release.packingTask.state).toBe('cancelled');
    expect(c.body.release.cancelledAt).not.toBeNull();
    expect(api.summary().byState.released.orders).toBe(0);
    const again = await change(api, '/releases/rel-1-1/cancel', {});
    expect([again.status, again.body.code, again.body.details]).toEqual([
      409,
      'invalid_state',
      { state: 'cancelled' },
    ]);
    expect((await change(api, '/releases/rel-1-9/cancel', {})).status).toBe(404);
  });

  it('refuses a cancel once packing has started', async () => {
    const api = createMockApi();
    await releaseDueNow(api);
    api.setPacking('rel-1-1', 'started', '41');
    const c = await change(api, '/releases/rel-1-1/cancel', {});
    expect([c.status, c.body.code]).toEqual([409, 'cancel_refused']);
  });

  it('refuses a start while the packing task is pending, and stops it while the production is stopped', async () => {
    const api = createMockApi();
    await releaseDueNow(api);
    const pending = await change(api, '/releases/rel-1-1/packing/start');
    expect([pending.status, pending.body.code, pending.body.details]).toEqual([
      409,
      'invalid_state',
      { state: 'pending' },
    ]);
    api.setPacking('rel-1-1', 'open', '41');
    api.stopProduction(true);
    const stopped = await change(api, '/releases/rel-1-1/packing/start');
    expect([stopped.status, stopped.body.code]).toEqual([503, 'production_stopped']);
    expect(stopped.headers.get('Retry-After')).toBe('5');
    api.stopProduction(false);
    expect((await change(api, '/releases/rel-1-1/packing/start')).status).toBe(202);
  });

  it('answers a start with an operation that ends with packing started, and refuses a start after that', async () => {
    const { api, advance } = clocked({ packingStartMs: 2000 });
    await releaseDueNow(api);
    api.setPacking('rel-1-1', 'open', '41');
    const s = await change(api, '/releases/rel-1-1/packing/start');
    expect(s.status).toBe(202);
    expect(s.headers.get('Location')).toBe(`/contrast/api/v1/operations/${s.body.operation.operationId}`);
    expect(s.body.operation.subject).toEqual({ type: 'packing_task', id: 'pk-1-1' });
    const running = await get(api, `/operations/${s.body.operation.operationId}`);
    expect(running.body.operation.state).toBe('running');
    advance(2000);
    const done = await get(api, `/operations/${s.body.operation.operationId}`);
    expect(done.body.operation.state).toBe('succeeded');
    const r = (await get(api, '/releases/rel-1-1')).body.release;
    expect(r.packingTask.state).toBe('started');
    expect(r.packingStartedAt).toBe('2026-12-11T14:00:02Z');
    const again = await change(api, '/releases/rel-1-1/packing/start');
    expect([again.status, again.body.details]).toEqual([409, { state: 'started' }]);
    expect(api.audit()[0]).toMatchObject({
      type: 'packing_started',
      subject: { type: 'packing_task', id: 'pk-1-1' },
    });
  });

  it('can leave a start unanswered or let it fail, and leaves packing not started either way', async () => {
    for (const outcome of ['unanswered', 'failed'] as const) {
      const { api, advance } = clocked({ packingStartOutcome: outcome });
      await releaseDueNow(api);
      api.setPacking('rel-1-1', 'open', '41');
      const s = await change(api, '/releases/rel-1-1/packing/start');
      advance(60_000);
      const op = (await get(api, `/operations/${s.body.operation.operationId}`)).body.operation;
      expect(op.state).toBe(outcome === 'failed' ? 'failed' : 'running');
      if (outcome === 'failed') expect(op.error.code).toBe('product_call_failed');
      expect((await get(api, '/releases/rel-1-1')).body.release.packingStartedAt).toBeNull();
    }
  });

  it('answers 200 with the release at once on the table route', async () => {
    const api = createMockApi({ packingRoute: 'table' });
    await releaseDueNow(api);
    api.setPacking('rel-1-1', 'open', '41');
    const s = await change(api, '/releases/rel-1-1/packing/start');
    expect(s.status).toBe(200);
    expect(s.body.release.packingTask.state).toBe('started');
    expect(s.body.release.packingStartedAt).not.toBeNull();
  });

  it('records a packing start that arrived after the cancel as refused late work', async () => {
    const api = createMockApi();
    await releaseDueNow(api);
    await change(api, '/releases/rel-1-1/cancel', {});
    api.latePackingStart('rel-1-1', Date.UTC(2026, 11, 11, 15, 21, 0));
    const a = await get(api, '/audit?type=late_work_refused');
    expect(a.body.items).toHaveLength(1);
    expect(a.body.items[0]).toMatchObject({
      type: 'late_work_refused',
      at: '2026-12-11T15:21:00Z',
      actor: 'local',
      subject: { type: 'packing_task', id: 'pk-1-1' },
      summary: { kind: 'packing_started', releaseId: 'rel-1-1', generation: 1 },
    });
    expect((await get(api, '/releases/rel-1-1')).body.release.state).toBe('cancelled');
    const bySubject = await get(api, '/audit?subject=rel-1-1');
    expect(bySubject.body.items.map((x: { type: string }) => x.type)).toEqual([
      'release_cancelled',
      'release_approved',
    ]);
    expect(() => api.latePackingStart('rel-1-9')).toThrow();
  });
});

describe("the mock's workspace: reset, expiry, refresh and the import report", () => {
  it('starts the next generation on a reset, replays a repeat of it, and ends the old ids', async () => {
    const api = createMockApi();
    await releaseDueNow(api);
    const key = nextKey();
    const r = await change(api, '/workspace/reset', {}, key);
    expect(r.status).toBe(200);
    expect(r.body.previousGeneration).toBe(1);
    expect(r.body.context.generation).toBe(2);
    expect(r.body.cleanupOperation.kind).toBe('reset');
    const repeat = await send(
      api,
      'POST',
      '/workspace/reset',
      {},
      {
        'Idempotency-Key': key,
        'X-Contrast-Generation': '1',
      },
    );
    expect(repeat.body).toEqual(r.body);
    expect(repeat.headers.get('Idempotency-Replayed')).toBe('true');
    expect(api.summary().byState.released.orders).toBe(0);
    expect((await get(api, '/releases')).body.items).toEqual([]);
    expect((await get(api, '/releases/rel-1-1')).body.code).toBe('generation_ended');
    const late = await send(
      api,
      'POST',
      '/releases/preview',
      { selection: 'due_now' },
      { 'X-Contrast-Generation': '1' },
    );
    expect([late.status, late.body.code]).toEqual([409, 'generation_ended']);
    const shortages = (await get(api, '/shortages')).body.items;
    expect(shortages[0].episodeId).toMatch(/^se-2-/);
    expect((await releaseDueNow(api)).release.releaseId).toBe('rel-2-1');
    expect((await change(api, '/workspace/reset', {})).status).toBe(200);
  });

  it('answers 410 workspace_expired on every read once the workspace expired, until a new one is made', async () => {
    const api = createMockApi();
    const { release } = await releaseDueNow(api);
    api.expire();
    for (const path of ['/workspace', '/board', '/releases', `/releases/${release.releaseId}`, '/audit']) {
      const r = await get(api, path);
      expect([r.status, r.body.code]).toEqual([410, 'workspace_expired']);
    }
    const made = await change(api, '/workspace', {}, null);
    expect(made.body.created).toBe(true);
    expect((await get(api, '/board')).status).toBe(200);
  });

  it('refreshes the plan with or without a key, and finds nothing to publish', async () => {
    const api = createMockApi();
    const plain = await change(api, '/plan/refresh', {}, null);
    expect(plain.body.published).toBe(false);
    expect(plain.body.previousPlanId).toBeNull();
    const op = await get(api, `/operations/${plain.body.operationId}`);
    expect([op.body.operation.kind, op.body.operation.state]).toEqual(['plan_refresh', 'succeeded']);
    expect((await change(api, '/plan/refresh', {})).status).toBe(200);
  });

  it('reports every supplied file as loaded, with the rows and checksums of the files themselves', async () => {
    const api = createMockApi();
    const { status, body } = await get(api, '/import/report');
    expect(status).toBe(200);
    const sums = new Map(
      readFileSync(resolve(DATASET, 'SHA256SUMS'), 'utf8')
        .trim()
        .split('\n')
        .map((line) => line.trim().split(/\s+/).reverse() as [string, string]),
    );
    expect(body.report.files.map((f: { file: string }) => f.file)).toEqual(SUPPLIED_FILES.map((f) => f.file));
    expect(new Set(sums.keys())).toEqual(new Set(SUPPLIED_FILES.map((f) => f.file)));
    for (const f of body.report.files) {
      const data = readFileSync(resolve(DATASET, f.file));
      const lines = data
        .toString('utf8')
        .split(/\r?\n/)
        .filter((l) => l !== '');
      expect(f.dataRows).toBe(lines.length - 1);
      expect(f.tableRows).toBe(f.dataRows);
      expect(f.sha256).toBe(createHash('sha256').update(data).digest('hex'));
      expect(f.expectedSha256).toBe(sums.get(f.file));
    }
    expect(body.report.checks.map((c: { id: string; result: string }) => [c.id, c.result])).toEqual([
      ['IC-01', 'passed'],
      ['IC-02', 'passed'],
    ]);
    expect([body.report.errors, body.report.snapshotMatch]).toEqual([0, true]);
  });

  it("names each packing task in the API's form, pk-<generation>-<n>", async () => {
    const api = createMockApi();
    const { release } = await releaseDueNow(api);
    expect(release.packingTask.packingTaskId).toMatch(/^pk-[0-9]+-[0-9]+$/);
    expect(release.packingTask.packingTaskId).toBe('pk-1-1');
  });

  it('answers GET /health/ready with every stage done, and names the switches away from their defaults', async () => {
    const plain = await get(createMockApi(), '/health/ready');
    expect([plain.status, plain.body.state]).toEqual([200, 'ok']);
    expect(plain.body.stages.every((s: { state: string }) => s.state === 'done')).toBe(true);
    const mode = (b: typeof plain.body) => b.checks.find((c: { id: string }) => c.id === 'mode').mode;
    expect(mode(plain.body).changedSwitches).toEqual([]);
    const changed = await get(
      createMockApi({ changedSwitches: ['CONTRAST_PACKING_ROUTE'] }),
      '/health/ready',
    );
    expect(mode(changed.body).changedSwitches).toEqual(['CONTRAST_PACKING_ROUTE']);
  });

  it('agrees with itself: a numbered packing task means the workflow route, and a switch named moves its route', async () => {
    const mode = (b: { checks: { id: string; mode?: unknown }[] }) =>
      b.checks.find((c) => c.id === 'mode')!.mode as {
        packingRoute: string;
        issueRoute: string;
        visitorIssues: string;
        changedSwitches: string[];
      };
    // The defaults: the workflow route, whose packing task gets the product's number, and no switch named.
    const plain = createMockApi({ handoffMs: 0 });
    const { release } = await releaseDueNow(plain);
    expect(release.packingTask.state).toBe('pending');
    const ready = mode((await get(plain, '/health/ready')).body);
    expect([ready.packingRoute, ready.issueRoute, ready.visitorIssues, ready.changedSwitches]).toEqual([
      'workflow',
      'kpi',
      'product',
      [],
    ]);
    const after = (await get(plain, `/releases/${release.releaseId}`)).body.release;
    expect(after.packingTask.workflowTaskId).toMatch(/^\d+$/);

    // The packing switch named: the table route, with no product task number.
    const table = createMockApi({ changedSwitches: ['CONTRAST_PACKING_ROUTE'], handoffMs: 0 });
    const kept = await releaseDueNow(table);
    expect(mode((await get(table, '/health/ready')).body).packingRoute).toBe('table');
    const keptAfter = (await get(table, `/releases/${kept.release.releaseId}`)).body.release;
    expect(keptAfter.packingTask.workflowTaskId).toBeNull();

    // A route away from its default names its switch.
    for (const [options, name] of [
      [{ packingRoute: 'table' }, 'CONTRAST_PACKING_ROUTE'],
      [{ issueRoute: 'api' }, 'CONTRAST_ISSUE_ROUTE'],
      [{ visitorIssues: 'simulated' }, 'CONTRAST_VISITOR_ISSUES'],
      [{ humidity: 'replay_api' }, 'CONTRAST_HUMIDITY_ROUTE'],
    ] as const)
      expect(mode((await get(createMockApi(options), '/health/ready')).body).changedSwitches).toEqual([name]);
  });
});

describe("the mock's packing list names the baskets, and its other workspaces", () => {
  it("names each released order's baskets, whose quantities add up to the order's baskets", async () => {
    const api = createMockApi();
    const { release } = await releaseDueNow(api);
    const one = await get(api, `/releases/${release.releaseId}`);
    const orders: {
      baskets: number;
      lines: { basketId: string; basketName: string; quantity: number }[];
    }[] = one.body.release.orders;
    const products = new Map(
      readFileSync(resolve(DATASET, 'products.csv'), 'utf8')
        .trim()
        .split(/\r?\n/)
        .slice(1)
        .map((l) => l.split(',') as [string, string]),
    );
    expect(orders.length).toBe(release.totals.orders);
    for (const o of orders) {
      expect(o.lines.reduce((n, l) => n + l.quantity, 0)).toBe(o.baskets);
      for (const l of o.lines) expect(l.basketName).toBe(products.get(l.basketId));
    }
    expect(orders.some((o) => o.lines.length > 1)).toBe(true);
  });

  it('creates the packing task a moment after the approval when asked, at once on the table route', async () => {
    const { api, advance } = clocked({ handoffMs: 2000 });
    const { release } = await releaseDueNow(api);
    expect(release.packingTask.state).toBe('pending');
    advance(1999);
    expect((await get(api, `/releases/${release.releaseId}`)).body.release.packingTask.state).toBe('pending');
    advance(1);
    const open = (await get(api, `/releases/${release.releaseId}`)).body.release.packingTask;
    expect([open.state, typeof open.workflowTaskId]).toEqual(['open', 'string']);
    const table = clocked({ handoffMs: 2000, packingRoute: 'table' });
    const t = await releaseDueNow(table.api);
    const task = (await get(table.api, `/releases/${t.release.releaseId}`)).body.release.packingTask;
    expect([task.state, task.workflowTaskId]).toEqual(['open', null]);
  });

  it("answers as a visitor's workspace or the shared view, and refuses a release past the limit", async () => {
    const visitor = createMockApi({ workspace: 'visitor', releaseLimit: 1 });
    const started = await change(visitor, '/workspace', {}, null);
    expect([started.body.context.kind, started.body.context.readOnly]).toEqual(['visitor', false]);
    expect(started.body.context.expiresAt).not.toBeNull();
    const ready = visitor.reference.orders.filter((o) => o.state === 'ready').map((o) => o.id);
    const first = await change(visitor, '/releases/preview', { orderIds: [ready[0]] }, null);
    const approved = await change(visitor, '/releases', { previewToken: first.body.previewToken });
    expect([approved.status, approved.body.release.approvedBy]).toEqual([201, 'visitor']);
    const p = await change(visitor, '/releases/preview', { orderIds: [ready[1]] }, null);
    const refused = await change(visitor, '/releases', { previewToken: p.body.previewToken });
    expect([refused.status, refused.body.code, refused.body.details.limit]).toEqual([
      429,
      'quota_exceeded',
      1,
    ]);
    const shared = await get(createMockApi({ workspace: 'shared' }), '/workspace');
    expect([shared.body.context.readOnly, shared.body.mode]).toEqual([true, 'demo']);
  });
});
