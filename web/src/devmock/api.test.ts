import { describe, expect, it } from 'vitest';
import { createMockApi } from './api';

const get = async (api: ReturnType<typeof createMockApi>, path: string) => {
  const r = await api.handle(new Request(`http://localhost/contrast/api/v1${path}`));
  return { status: r.status, body: await r.json() };
};
const post = async (api: ReturnType<typeof createMockApi>, path: string, body: unknown, key = true) => {
  const headers: Record<string, string> = { 'X-Contrast-Request': '1', 'Content-Type': 'application/json' };
  if (key) headers['Idempotency-Key'] = '6b0c9e1a-1f2d-4c3b-9a8e-7d6c5b4a3f21';
  const r = await api.handle(
    new Request(`http://localhost/contrast/api/v1${path}`, {
      method: 'POST',
      headers,
      body: JSON.stringify(body),
    }),
  );
  return { status: r.status, body: await r.json() };
};

describe('the development mock', () => {
  it("answers See Monday's look at the next working day as the reference counts it, recording nothing", async () => {
    const r = await get(createMockApi(), '/days/next');
    expect(r.status).toBe(200);
    const { today, next, becomeShort, recorded } = r.body;
    expect([today.date, today.due, today.ready, today.short]).toEqual(['2026-12-11', 97, 94, 3]);
    expect([next.date, next.due, next.ready, next.short]).toEqual(['2026-12-14', 140, 117, 23]);
    expect(becomeShort.orders).toBe(11);
    expect(becomeShort.parts.map((p: { partId: string }) => p.partId)).toEqual(['PART004']);
    expect(recorded).toBe(false);
  });

  it('gives each order the state the reference gives it, and the same totals by due group', () => {
    const api = createMockApi();
    const ref = api.reference;
    const s = api.summary();
    const all = ref.fridayStates.all;
    expect(s.openOrders).toBe(ref.orders.length);
    for (const state of ['ready', 'short', 'no_lasting_stock'] as const) {
      expect(s.byState[state].orders).toBe(all[state].orders);
      expect(s.byState[state].baskets).toBe(all[state].baskets);
    }
    const group = (g: string) => s.dueGroups.find((x) => x.group === g)!;
    expect(group('overdue').ready.orders).toBe(ref.fridayStates.overdue.ready.orders);
    expect(group('today').short.orders).toBe(ref.fridayStates.today.short.orders);
    expect(group('next_7_days').short.orders).toBe(ref.fridayStates.next7Days.short.orders);
    expect(group('later').no_lasting_stock.orders).toBe(ref.fridayStates.later.no_lasting_stock.orders);
  });

  it('lists the reference shortage with its blocked orders and units short', async () => {
    const api = createMockApi();
    const { body } = await get(api, '/shortages');
    const part = api.reference.shortParts[0];
    expect(body.items).toHaveLength(api.reference.shortParts.length);
    expect(body.items[0].partName).toBe(part.name);
    expect(body.items[0].figures.blockedOrders.total).toBe(part.ordersBlocked);
    expect(body.items[0].figures.unitsShort).toBe(part.unitsShort);
  });

  it('names the shipment whose receipt frees the orders due now with none short as the rules pick, with its effect from the reference', async () => {
    const api = createMockApi();
    const { body } = await get(api, '/shortages/se-1-PART001-1');
    const ask = body.shortage.decisionIssue.options[0];
    expect(body.evidence.rulesPick).toBe('ask_dock');
    const ship = body.evidence.inbound.find((s: { shipmentId: string }) => s.shipmentId === ask.shipmentId);
    const effect = api.reference.effects.find((e) => e.shipmentId === ask.shipmentId)!;
    expect(ship.whatItFrees.ordersGained).toBe(effect.ordersGained);
    expect(ship.whatItFrees.netBaskets).toBe(effect.netBaskets);
    expect(ask.shipmentId).toBe('a91f55ee-528e-43a5-9dfc-97b445ea05e6');
    expect([ship.whatItFrees.gainedDueNow, ship.whatItFrees.ordersLost]).toEqual([3, 0]);
    expect(ask.sentence).toBe(
      'Ask the dock whether a shipment of the part has arrived. Asking commits to nothing; receiving it is a separate step.',
    );
    expect(body.evidence.inbound[0].pastCommitted).toBe(true);
    expect(body.evidence.blockedOrdersByGroup.today.map((r: { orderId: string }) => r.orderId)).toContain(
      api.reference.demonstrationOrderId,
    );
  });

  it('previews and releases the first three orders as the reference releases them', async () => {
    const api = createMockApi();
    const ids = api.reference.firstThree.orderIds;
    const p = await post(api, '/releases/preview', { orderIds: ids }, false);
    expect(p.status).toBe(200);
    expect(p.body.totals.orders).toBe(3);
    expect(p.body.totals.lots).toBe(api.reference.firstThree.lots);
    expect(p.body.totals.units).toBe(api.reference.firstThree.units);
    const a = await post(api, '/releases', { previewToken: p.body.previewToken });
    expect(a.status).toBe(201);
    expect(a.body.release.releaseId).toBe('rel-1-1');
    expect(api.summary().byState.ready.orders).toBe(api.reference.firstThree.counts.ready.orders);
  });

  it('refuses a change without its header or key, and a decision on a state that cannot take one', async () => {
    const api = createMockApi({ startState: 'analysing', analysisMs: 60_000 });
    const noHeader = await api.handle(
      new Request('http://localhost/contrast/api/v1/releases/preview', { method: 'POST', body: '{}' }),
    );
    expect(noHeader.status).toBe(403);
    const noKey = await post(api, '/shortages/se-1-PART001-1/decide', {}, false);
    expect(noKey.body.code).toBe('idempotency_key_required');
    const early = await post(api, '/shortages/se-1-PART001-1/decide', {
      decisionIssueId: 'di-1-PART001-1-r1',
      evidenceRevision: 1,
      optionId: 'ask_dock',
    });
    expect(early.body.code).toBe('invalid_state');
  });
});

describe("the development mock's start in each state of the shortage's decision issue", () => {
  it('starts decided, with "Ask the dock" chosen and the action outstanding', async () => {
    const api = createMockApi({ startState: 'decided' });
    const { body } = await get(api, '/shortages/se-1-PART001-1');
    expect(body.shortage.decisionIssue.state).toBe('decided');
    expect(body.shortage.state).toBe('action_outstanding');
    expect(body.shortage.actionOutstanding.optionId).toBe('ask_dock');
    expect(body.shortage.actionOutstanding.sentence).toMatch(/^Decided \d\d:\d\d: ask the dock about /);
  });

  it('starts failed holding a choice the product did not take, when asked', async () => {
    const api = createMockApi({ startState: 'failed', failedWithChoice: true });
    const { body } = await get(api, '/shortages/se-1-PART001-1');
    expect(body.shortage.state).toBe('decision_required');
    expect(body.shortage.decisionIssue.state).toBe('failed');
    expect(body.shortage.decisionIssue.chosen.optionId).toBe('ask_dock');
    expect(body.shortage.actionOutstanding).toBeNull();
  });

  it('starts failed and stays failed, and starts analysing and stays so while the analysis lasts', async () => {
    let clock = Date.parse('2026-12-11T20:00:00Z');
    const failed = createMockApi({ startState: 'failed', analysisMs: 10, now: () => clock });
    const analysing = createMockApi({ startState: 'analysing', analysisMs: 60_000, now: () => clock });
    clock += 30_000;
    expect((await get(failed, '/shortages/se-1-PART001-1')).body.shortage.decisionIssue.state).toBe('failed');
    expect((await get(analysing, '/shortages/se-1-PART001-1')).body.shortage.decisionIssue.state).toBe(
      'analysing',
    );
  });
});

describe("the development mock's packing task sent again", () => {
  it('fails the first hand-off when asked, refuses to send a task that is not failed, and sends a failed one', async () => {
    let clock = Date.parse('2026-12-11T20:00:00Z');
    const api = createMockApi({ packingFailures: 1, handoffMs: 100, now: () => clock });
    // Each change with a key of its own.
    const post = async (path: string, body: unknown) => {
      const r = await api.handle(
        new Request(`http://localhost/contrast/api/v1${path}`, {
          method: 'POST',
          headers: {
            'X-Contrast-Request': '1',
            'Content-Type': 'application/json',
            'Idempotency-Key': crypto.randomUUID(),
          },
          body: JSON.stringify(body),
        }),
      );
      return { status: r.status, body: await r.json() };
    };
    await post('/workspace', {});
    const preview = await post('/releases/preview', { selection: 'due_now' });
    const approved = await post('/releases', { previewToken: preview.body.previewToken });
    const id = approved.body.release.releaseId as string;
    const early = await post(`/releases/${id}/packing/send`, {});
    expect(early.status).toBe(409);
    expect(early.body.code).toBe('invalid_state');
    expect(early.body.details).toEqual({ state: 'pending', allowed: ['failed'] });
    clock += 200;
    expect((await get(api, `/releases/${id}`)).body.release.packingTask.state).toBe('failed');
    const sent = await post(`/releases/${id}/packing/send`, {});
    expect(sent.status).toBe(202);
    expect(sent.body.operation.kind).toBe('handoff');
    expect((await get(api, `/releases/${id}`)).body.release.packingTask.state).toBe('pending');
    clock += 200;
    expect((await get(api, `/releases/${id}`)).body.release.packingTask.state).toBe('open');
  });
});

describe("the development mock's retry of a failed decision", () => {
  const SHORTAGE = '/shortages/se-1-PART001-1';
  /** A mock started with the decision failed, its clock, and a POST with a key of its own each time. */
  function failedMock(retry?: 'succeeds' | 'fails' | 'refused' | 'missing') {
    const clock = { t: Date.parse('2026-12-11T20:00:00Z') };
    const api = createMockApi({ startState: 'failed', analysisMs: 100, retry, now: () => clock.t });
    const send = async (path: string, body: unknown, key: string = crypto.randomUUID()) => {
      const r = await api.handle(
        new Request(`http://localhost/contrast/api/v1${path}`, {
          method: 'POST',
          headers: { 'X-Contrast-Request': '1', 'Content-Type': 'application/json', 'Idempotency-Key': key },
          body: JSON.stringify(body),
        }),
      );
      return { status: r.status, body: await r.json(), replayed: r.headers.get('Idempotency-Replayed') };
    };
    return { api, clock, send };
  }
  const issueOf = async (api: ReturnType<typeof createMockApi>) =>
    (await get(api, SHORTAGE)).body.shortage.decisionIssue;

  it('raises and analyses the failed issue again under a fresh operation that ends when a decision is awaited', async () => {
    const { api, clock, send } = failedMock();
    const issue = await issueOf(api);
    const body = { decisionIssueId: issue.decisionIssueId, evidenceRevision: issue.evidenceRevision };
    const key = crypto.randomUUID();
    const first = await send(`${SHORTAGE}/retry`, body, key);
    expect(first.status).toBe(202);
    expect(first.body.operation).toMatchObject({ kind: 'analysis', state: 'running', step: 'raising' });
    const again = await send(`${SHORTAGE}/retry`, body, key);
    expect(again.replayed).toBe('true');
    expect(again.body).toEqual(first.body);
    expect((await issueOf(api)).state).toBe('raising');
    const busy = await send(`${SHORTAGE}/retry`, body);
    expect(busy.status).toBe(409);
    expect(busy.body.details).toEqual({ state: 'raising' });
    expect(busy.body.message).toBe(
      'This decision is being raised and analysed already, so it is not tried again.',
    );
    clock.t += 250;
    expect((await issueOf(api)).state).toBe('awaiting_decision');
    const op = await get(api, `/operations/${first.body.operation.operationId}`);
    expect(op.body.operation.state).toBe('succeeded');
  });

  it('fails the new attempt with the sentence of what failed, and the issue reads failed again', async () => {
    const { api, clock, send } = failedMock('fails');
    const issue = await issueOf(api);
    const answer = await send(`${SHORTAGE}/retry`, {
      decisionIssueId: issue.decisionIssueId,
      evidenceRevision: issue.evidenceRevision,
    });
    clock.t += 150;
    expect((await issueOf(api)).state).toBe('failed');
    const op = await get(api, `/operations/${answer.body.operation.operationId}`);
    expect(op.body.operation.state).toBe('failed');
    expect(op.body.operation.error.message).toBe(
      "Supply Chain Orchestrator's analysis did not finish in time; try again.",
    );
  });

  it("refuses in the product route's words and changes nothing, or answers 404 as an older installation", async () => {
    const refused = failedMock('refused');
    const issue = await issueOf(refused.api);
    const body = { decisionIssueId: issue.decisionIssueId, evidenceRevision: issue.evidenceRevision };
    const no = await refused.send(`${SHORTAGE}/retry`, body);
    expect(no.status).toBe(502);
    expect(no.body.message).toBe(
      'Supply Chain Orchestrator did not answer when its issue was read, so nothing was tried again. Try again in a moment.',
    );
    expect((await issueOf(refused.api)).state).toBe('failed');
    const older = failedMock('missing');
    const missing = await older.send(`${SHORTAGE}/retry`, body);
    expect(missing.status).toBe(404);
    expect(missing.body.code).toBe('not_found');
    expect((await issueOf(older.api)).state).toBe('failed');
  });
});

describe("the development mock's packing task id that comes later", () => {
  it('opens the task without its workflow task id, then gives the id when it arrives', async () => {
    let clock = Date.parse('2026-12-11T20:00:00Z');
    const api = createMockApi({ handoffMs: 100, packingTaskIdMs: 1_000, now: () => clock });
    const send = async (path: string, body: unknown) => {
      const r = await api.handle(
        new Request(`http://localhost/contrast/api/v1${path}`, {
          method: 'POST',
          headers: {
            'X-Contrast-Request': '1',
            'Content-Type': 'application/json',
            'Idempotency-Key': crypto.randomUUID(),
          },
          body: JSON.stringify(body),
        }),
      );
      return { status: r.status, body: await r.json() };
    };
    await send('/workspace', {});
    const preview = await send('/releases/preview', { selection: 'due_now' });
    const approved = await send('/releases', { previewToken: preview.body.previewToken });
    const id = approved.body.release.releaseId as string;
    clock += 200;
    expect((await get(api, `/releases/${id}`)).body.release.packingTask).toMatchObject({
      state: 'open',
      workflowTaskId: null,
    });
    clock += 1_000;
    expect((await get(api, `/releases/${id}`)).body.release.packingTask).toMatchObject({
      state: 'open',
      workflowTaskId: '101',
    });
  });
});

describe("the development mock's decided sentence", () => {
  it.each([
    [
      'ask_dock',
      "ask the dock about Prairie Crunch Snacks' 117 packs of candy canes, promised Sun 13 Dec, expected Fri 11 Dec.",
    ],
    [
      'chase_supplier',
      'chase Cocoa Ridge Chocolatiers for a firm date for 440 packs of candy canes, promised Wed 9 Dec.',
    ],
    ['hold_review', 'hold the blocked orders and review tomorrow.'],
  ] as const)('says what was decided for %s, never that it was done', async (optionId, words) => {
    const api = createMockApi({ decisionMs: 0 });
    const decided = await post(api, '/shortages/se-1-PART001-1/decide', {
      decisionIssueId: 'di-1-PART001-1-r1',
      evidenceRevision: 1,
      optionId,
    });
    expect(decided.status).toBeLessThan(300);
    let sentence: string | null = null;
    for (let i = 0; i < 50 && sentence === null; i++) {
      const { body } = await get(api, '/shortages/se-1-PART001-1');
      sentence = body.shortage.actionOutstanding?.sentence ?? null;
      if (sentence === null) await new Promise((done) => setTimeout(done, 20));
    }
    expect(sentence).toMatch(/^Decided \d\d:\d\d: /);
    expect(sentence!.replace(/^Decided \d\d:\d\d: /, '')).toBe(words);
  });
});

describe("the development mock's figures under the board", () => {
  it('ranks the late deliveries by supplier with all suppliers last, and reads the product its own two figures', async () => {
    const api = createMockApi({ now: () => Date.parse('2026-12-11T14:00:00Z') });
    const { body } = await get(api, '/board?tab=due_now');
    const sl = body.figures.find((f: { id: string }) => f.id === 'supplier_on_time');
    const ref = api.reference.strip.supplier_on_time;
    const rows = sl.bySupplier.rows as { rank: number | null; supplierId: string | null }[];
    expect(rows.map((r) => r.rank)).toEqual(rows.map((_, i) => i + 1));
    expect(sl.bySupplier.all.rank).toBeNull();
    expect(sl.bySupplier.all.supplierId).toBeNull();
    expect(sl.bySupplier.inTransit).toBe(sl.bySupplier.all.inTransit);
    expect(sl.secondary.label).toBe('Supplier on time (promised date)');
    // The board's answer always carries the run-out: here the Friday's candy canes, at position 89.
    expect(body.runOut).toEqual([
      expect.objectContaining({ partId: 'PART001', position: 89, usableUnits: 70 }),
    ]);
    expect(sl.product.value).toBe(Math.ceil((100 * ref.numerator) / ref.denominator));
    expect(sl.product.reason).toBeNull();
    expect(Date.parse(sl.product.readAt)).toBe(Date.parse('2026-12-11T14:00:00Z'));
    const stock = body.figures.find((f: { id: string }) => f.id === 'stock_inside_window');
    expect(stock.lots).toBe(api.reference.strip.stock_inside_window.lots);
    expect(stock.lotsExpireBy).toBe(api.reference.strip.stock_inside_window.to);
    const other = body.figures.find((f: { id: string }) => f.id === 'orders_past_committed');
    expect([other.bySupplier, other.product, other.lots, other.lotsExpireBy]).toEqual([
      null,
      null,
      null,
      null,
    ]);
  });

  it("gives the reason the product's figures could not be read, and the dashboard's address when one is set", async () => {
    const api = createMockApi({ productFigure: 'not_posted', biDashboard: '/contrast/bi/viewer' });
    const board = await get(api, '/board?tab=due_now');
    const sl = board.body.figures.find((f: { id: string }) => f.id === 'supplier_on_time');
    expect(sl.product).toEqual({ value: null, readAt: null, reason: 'not_posted' });
    const info = await get(api, '/workspace');
    expect(info.body.links.biDashboard).toBe('/contrast/bi/viewer');
    const plain = await get(createMockApi(), '/workspace');
    expect(plain.body.links.biDashboard).toBeNull();
  });

  it("gives the worklist's address when one is set, and none otherwise", async () => {
    const info = await get(createMockApi({ worklist: '/product/worklist' }), '/workspace');
    expect(info.body.links.worklist).toBe('/product/worklist');
    const plain = await get(createMockApi(), '/workspace');
    expect(plain.body.links.worklist).toBeNull();
  });

  it("marks a visitor's decision issue simulated only when visitors' issues are simulated", async () => {
    const issueOf = async (api: ReturnType<typeof createMockApi>) => {
      const list = await get(api, '/shortages');
      const detail = await get(api, `/shortages/${list.body.items[0].episodeId}`);
      return detail.body.shortage.decisionIssue;
    };
    const simulated = await issueOf(createMockApi({ workspace: 'visitor', visitorIssues: 'simulated' }));
    expect(simulated.simulated).toBe(true);
    expect(simulated.productIssueUid).toBeNull();
    expect((await issueOf(createMockApi({ workspace: 'visitor' }))).simulated).toBe(false);
    expect((await issueOf(createMockApi({ visitorIssues: 'simulated' }))).simulated).toBe(false);
  });
});

describe("the development mock's humidity", () => {
  it('answers no humidity on the workspace until a state is named, and the replay on the weather route', async () => {
    const api = createMockApi();
    expect((await get(api, '/workspace')).body.humidity).toBeNull();
    const weather = await get(api, '/weather/status');
    expect(weather.status).toBe(200);
    expect(weather.body.source).toBe('fixture');
    expect(weather.body.episode.state).toBe('active');
    expect(weather.body.humidityDecision.state).toBe('awaiting_decision');
    const named = createMockApi({ humidity: 'live_stale' });
    const status = (await get(named, '/workspace')).body.humidity;
    expect(status.source).toBe('live');
    expect(status.freshness).toBe('stale');
    expect(status.context).toBeUndefined();
  });

  it('decides the inspection once in the base workspace, and refuses it in a visitor workspace', async () => {
    const api = createMockApi({ humidity: 'replay' });
    const id = (await get(api, '/weather/status')).body.humidityDecision.decisionIssueId as string;
    const path = `/weather/decisions/${encodeURIComponent(id)}/decide`;
    expect((await post(api, path, { optionId: 'inspect' })).status).toBe(202);
    expect((await get(api, '/weather/status')).body.humidityDecision.state).toBe('deciding');
    const again = await post(api, path, { optionId: 'dismiss' }, true);
    expect([200, 202, 409]).toContain(again.status);
    expect((await post(api, '/weather/decisions/di-1-PART001-1-r1/decide', {})).status).toBe(400);
    const visitor = createMockApi({ workspace: 'visitor', humidity: 'replay' });
    const refused = await post(visitor, path, { optionId: 'inspect' });
    expect(refused.status).toBe(403);
    expect(refused.body.code).toBe('read_only');
  });
});

describe("the development mock's proposal", () => {
  const detailOf = async (api: ReturnType<typeof createMockApi>) => {
    const list = await get(api, '/shortages');
    return (await get(api, `/shortages/${encodeURIComponent(list.body.items[0].episodeId)}`)).body;
  };

  it('gives the rules proposal its reasons, each citing its facts, with no model by default', async () => {
    const api = createMockApi();
    const { shortage, evidence } = await detailOf(api);
    const p = evidence.proposal;
    expect([p.source, p.aiMode, p.fallbackReason, p.provider, p.model]).toEqual([
      'rules',
      'rules',
      'no_key',
      null,
      null,
    ]);
    const ship = evidence.inbound.find(
      (s: { shipmentId: string }) => `shipment:${s.shipmentId}` === p.lines[0].factIds[0],
    );
    expect(ship.shipmentId).toBe('a91f55ee-528e-43a5-9dfc-97b445ea05e6');
    expect(p.lines).toEqual([
      { text: p.rendered[0], factIds: [`shipment:${ship.shipmentId}`, `effect:${ship.shipmentId}`] },
      { text: p.rendered[1], factIds: [`effect:${ship.shipmentId}`] },
    ]);
    expect(p.sentenceIds).toEqual(['pick_ask_dock_frees_due_now', 'effect_net']);
    // The rule said as a reason: the shipment whose receipt makes the orders due now ready with none becoming short.
    expect(p.rendered[0]).toBe(
      'Shipment a91f55ee from Prairie Crunch Snacks (117 packs of candy canes), expected Fri 11 Dec, would make the 3 orders due now ready with none becoming short, so the dock is asked about it first.',
    );
    expect(p.rendered.join(' ')).not.toMatch(/committed|do not compare|past its promised date/);
    // What receiving it would change.
    expect(p.rendered[1]).toBe(
      'If the Prairie Crunch Snacks shipment is received with an expiry date: 56 more orders ready, none become short; net 56 orders and 121 baskets.',
    );
    // The supplier is chased about the overdue shipment with the most packs.
    const options0 = shortage.decisionIssue?.options ?? [];
    expect(options0.map((o: { shipmentId: string | null }) => o.shipmentId)).toEqual([
      'a91f55ee-528e-43a5-9dfc-97b445ea05e6',
      'd9882c88-e199-4d8b-a7c6-42243814230c',
      null,
    ]);
    // The rules' order of the options is as before; each option that names a shipment carries its effect here.
    expect(p.ranking).toEqual(['ask_dock', 'chase_supplier', 'hold_review']);
    const options = shortage.decisionIssue?.options ?? [];
    for (const o of options) {
      if (o.shipmentId === null) expect(o.effect).toBeNull();
      else {
        const { lostOrders: _lostOrders, ...frees } = evidence.inbound.find(
          (s: { shipmentId: string }) => s.shipmentId === o.shipmentId,
        ).whatItFrees;
        expect(o.effect).toEqual(frees);
      }
    }
    // As a default start of the installation answers it: Rules mode for want of a key, the preference live.
    expect((await get(api, '/workspace')).body.ai).toEqual({
      effectiveMode: 'rules',
      fallbackReason: 'no_key',
      preference: 'live',
    });
  });

  it.each([
    ['no_key', ['rules', 'no_key', 'live']],
    ['model', ['live', null, 'live']],
    ['budget_spent', ['rules', 'budget_spent', 'live']],
    ['switched_off', ['rules', 'switched_off', 'live']],
  ] as const)(
    'answers the %s state on the demo, whose preference is live, as the installation does',
    async (state, ai) => {
      const api = createMockApi({ proposal: state, workspace: 'visitor' });
      const info = (await get(api, '/workspace')).body.ai;
      expect([info.effectiveMode, info.fallbackReason, info.preference]).toEqual([...ai]);
    },
  );

  it.each([
    ['model', ['model', 'live', null, 'openai'], ['live', null, 'live']],
    ['timeout', ['rules', 'live', 'timeout', 'openai'], ['live', null, 'live']],
    ['budget_spent', ['rules', 'rules', 'budget_spent', null], ['rules', 'budget_spent', 'live']],
    ['model_not_priced', ['rules', 'rules', 'model_not_priced', null], ['rules', 'model_not_priced', 'live']],
  ] as const)('answers the %s state on the proposal and on the workspace', async (state, made, ai) => {
    const api = createMockApi({ proposal: state });
    const p = (await detailOf(api)).evidence.proposal;
    expect([p.source, p.aiMode, p.fallbackReason, p.provider]).toEqual([...made]);
    const info = (await get(api, '/workspace')).body.ai;
    expect([info.effectiveMode, info.fallbackReason, info.preference]).toEqual([...ai]);
  });
});

describe("the development mock's decision loop", () => {
  const firstShortage = async (api: ReturnType<typeof createMockApi>) => {
    const list = await get(api, '/shortages');
    return list.body.items[0];
  };

  it('raises the issue by the Business KPI in the base workspace and through the issue API elsewhere', async () => {
    const base = createMockApi({ startState: 'raising', analysisMs: 60_000 });
    const raised = (await firstShortage(base)).decisionIssue;
    expect(raised.route).toBe('kpi');
    expect(raised.state).toBe('raising');
    expect(raised.productIssueUid).toBeNull();
    const visitor = createMockApi({ workspace: 'visitor' });
    expect((await firstShortage(visitor)).decisionIssue.route).toBe('api');
    const named = createMockApi({ issueRoute: 'api' });
    expect((await firstShortage(named)).decisionIssue.route).toBe('api');
  });

  it('sends the three fields of a decision asked for again, null by default', async () => {
    const plain = await firstShortage(createMockApi());
    expect([plain.lastTrigger, plain.resolvedPlanId, plain.previousAction]).toEqual([null, null, null]);
    for (const trigger of ['receipt', 'next_day_review', 'evidence_changed'] as const) {
      const s = await firstShortage(createMockApi({ episodeAfter: trigger }));
      expect(s.lastTrigger).toBe(trigger);
      expect(s.resolvedPlanId).toBeNull();
      expect(s.previousAction.optionId).toBe('ask_dock');
      expect(s.previousAction.sentence).toMatch(
        /^Decided \d\d:\d\d: ask the dock about Prairie Crunch Snacks' 117 packs of candy canes, promised Sun 13 Dec, expected Fri 11 Dec\.$/,
      );
    }
    const resolved = await firstShortage(createMockApi({ episodeAfter: 'resolved' }));
    expect(resolved.state).toBe('resolved');
    expect(resolved.resolvedPlanId).toBe('pl-1-7');
    expect(resolved.resolvedAt).not.toBeNull();
    expect(resolved.lastTrigger).toBeNull();
  });

  it('replaces the first decision issue with a second raised through the issue API when the evidence changes', async () => {
    const api = createMockApi({ analysisMs: 60_000 });
    const before = (await firstShortage(api)).decisionIssue;
    expect(before.decisionIssueId).toMatch(/-r1$/);
    expect(before.state).toBe('awaiting_decision');
    api.supersede();
    const after = (await firstShortage(api)).decisionIssue;
    expect(after.decisionIssueId).toMatch(/-r2$/);
    expect(after.decisionIssueId).not.toBe(before.decisionIssueId);
    expect([after.state, after.route, after.productIssueUid]).toEqual(['raising', 'api', null]);
  });
});

describe("the development mock's humidity figure", () => {
  it("gives the board's humidity figure the damp spell's hours once a humidity state is named, and none before", async () => {
    const figure = async (api: ReturnType<typeof createMockApi>) =>
      (await get(api, '/board?tab=due_now')).body.figures.find((f: { id: string }) => f.id === 'humidity');
    const plain = await figure(createMockApi());
    expect([plain.value, plain.formula]).toEqual([null, 'no readings']);
    const api = createMockApi({ humidity: 'replay' });
    const spell = (await get(api, '/workspace')).body.humidity.episode;
    const named = await figure(api);
    expect(named.value).toBe(spell.hours);
    expect(named.formula).toBe(
      `Hours of the newest exposure episode (fixture replay, ${spell.exposureEpisodeId})`,
    );
    const dry = await figure(createMockApi({ humidity: 'replay_dry' }));
    expect(dry.value, 'readings with no spell are 0 hours, not "no readings"').toBe(0);
    expect(dry.formula).toBe('Hours of the newest exposure episode (fixture replay, none in the window)');
    for (const state of ['no_readings', 'off'] as const) {
      const none = await figure(createMockApi({ humidity: state }));
      expect([none.value, none.formula], state).toEqual([null, 'no readings']);
    }
  });
});

describe('"Try again" on a failed humidity decision', () => {
  const ID = 'dh-1-ex-fixture-2026121103';
  it('refuses another decision in the body, a decision that has not failed and a stale revision, then tries it again', async () => {
    const waiting = createMockApi({ humidity: 'replay' });
    const notFailed = await post(waiting, `/weather/decisions/${ID}/retry`, {
      decisionIssueId: ID,
      evidenceRevision: 1,
    });
    expect([notFailed.status, notFailed.body.code]).toEqual([409, 'invalid_state']);
    const api = createMockApi({ humidity: 'replay', humidityDecision: 'failed', analysisMs: 10 });
    const status = (await get(api, '/weather/status')).body.humidityDecision;
    expect([status.decisionIssueId, status.state, status.chosen]).toEqual([ID, 'failed', null]);
    const other = await post(api, `/weather/decisions/${ID}/retry`, {
      decisionIssueId: 'dh-1-other',
      evidenceRevision: 1,
    });
    expect([other.status, other.body.message]).toEqual([
      400,
      'The decision named in the body is not the one in the address.',
    ]);
    const stale = await post(api, `/weather/decisions/${ID}/retry`, {
      decisionIssueId: ID,
      evidenceRevision: 2,
    });
    expect([stale.status, stale.body.code]).toEqual([409, 'stale_evidence']);
    const accepted = await post(api, `/weather/decisions/${ID}/retry`, {
      decisionIssueId: ID,
      evidenceRevision: 1,
    });
    expect(accepted.status).toBe(202);
    expect([accepted.body.operation.kind, accepted.body.operation.step]).toEqual(['analysis', 'raising']);
    expect((await get(api, '/weather/status')).body.humidityDecision.state).toBe('raising');
    await new Promise((r) => setTimeout(r, 60));
    expect((await get(api, '/weather/status')).body.humidityDecision.state).toBe('awaiting_decision');
    const op = await get(api, `/operations/${accepted.body.operation.operationId}`);
    expect(op.body.operation.state).toBe('succeeded');
  });

  it('answers 404 as an installation without the route does', async () => {
    const api = createMockApi({ humidity: 'replay', humidityDecision: 'failed', retry: 'missing' });
    const r = await post(api, `/weather/decisions/${ID}/retry`, { decisionIssueId: ID, evidenceRevision: 1 });
    expect([r.status, r.body.message]).toEqual([404, 'Nothing by that name in this workspace.']);
  });
});
