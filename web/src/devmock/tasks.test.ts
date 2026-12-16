// The development data's workflow tasks, as GET /tasks and GET /tasks/{taskId} answer them: made from the state the
// other routes keep, so a choice, a release, packing started, a cancel and the choice to inspect each move them.
import { describe, expect, it } from 'vitest';
import type { ShortageDetail, Task, TaskList } from '@/api/types';
import { createMockApi, type MockOptions } from './api';

type Api = ReturnType<typeof createMockApi>;

const EPISODE = 'se-1-PART001-1';
/** Every field a task carries, and no other, as the API's description lists them. */
const TASK_FIELDS = [
  'actions',
  'answer',
  'belongsTo',
  'choices',
  'completedAt',
  'createdAt',
  'kind',
  'message',
  'open',
  'readOnly',
  'role',
  'roleLabel',
  'state',
  'subject',
  'taskId',
  'title',
  'userName',
];

let keys = 0;
const nextKey = () => `00000000-0000-4000-8000-${String(++keys).padStart(12, '0')}`;

async function send(api: Api, method: string, path: string, body?: unknown) {
  const headers: Record<string, string> = {};
  if (method === 'POST') {
    headers['X-Contrast-Request'] = '1';
    headers['Content-Type'] = 'application/json';
    headers['Idempotency-Key'] = nextKey();
  }
  const r = await api.handle(
    new Request(`http://localhost/contrast/api/v1${path}`, {
      method,
      headers,
      body: body === undefined ? undefined : JSON.stringify(body),
    }),
  );
  return { status: r.status, body: (await r.json()) as unknown };
}

const tasksOf = async (api: Api) => (await send(api, 'GET', '/tasks')).body as TaskList;
const ids = (list: Task[]) => list.map((t) => t.taskId);
const pause = (ms: number) => new Promise((done) => setTimeout(done, ms));
const mock = (options: MockOptions = {}) => createMockApi({ analysisMs: 1, decisionMs: 1, ...options });

describe('the workflow tasks of the development data', () => {
  it('holds the shortage decision and the damp spell decision open on a first start, in the order of the kinds', async () => {
    const api = mock();
    const list = await tasksOf(api);
    expect(ids(list.items)).toEqual(['82', '83']);
    expect(list.recent).toEqual([]);
    expect(list.context.workspaceId).toBe('base');
    for (const t of list.items) expect(Object.keys(t).sort()).toEqual(TASK_FIELDS);
    const [shortage, spell] = list.items;
    expect(shortage).toMatchObject({
      kind: 'shortage_decision',
      title: 'Candy canes short: 3 due now blocked',
      subject: 'Candy canes short: decide what to do [base/di-1-PART001-1-r1]',
      role: 'ContrastDecisions',
      roleLabel: 'Warehouse manager',
      state: 'Unassigned',
      open: true,
      actions: [],
      answer: null,
      userName: null,
      completedAt: null,
      belongsTo: {
        type: 'decision_issue',
        decisionIssueId: 'di-1-PART001-1-r1',
        episodeId: EPISODE,
        evidenceRevision: 1,
      },
      readOnly: false,
    });
    expect(shortage.message).toMatch(/^Decide on Contrast's page: .*#\/shortages\/se-1-PART001-1\n/);
    expect(shortage.message).toMatch(/\ncid c-[0-9a-f]{24}$/);
    // Four lines, as the product's task gives them: where to decide, what the task is for, the proposal's first
    // reason, and the correlation id.
    const lines = shortage.message.split('\n');
    expect(lines).toHaveLength(4);
    expect(lines[1]).toBe(
      'This task shows that a decision waits: Contrast completes it with the choice made on its page. An answer ' +
        'given here ends the task and records no decision.',
    );
    const proposal = (await send(api, 'GET', `/shortages/${EPISODE}`)).body as ShortageDetail;
    expect(lines[2]).toBe(proposal.evidence.proposal!.rendered[0]);
    // The choices are the decision's legal options in letter order, as the shortage gives them.
    const detail = (await send(api, 'GET', `/shortages/${EPISODE}`)).body as ShortageDetail;
    const legal = detail.shortage
      .decisionIssue!.options.filter((o) => o.legal)
      .map((o) => [o.letter, o.optionId])
      .sort();
    expect(shortage.choices!.map((c) => [c.letter, c.optionId])).toEqual(legal);
    expect(shortage.choices!.map((c) => c.name)).toEqual(
      expect.arrayContaining(['Ask the dock', 'Chase the supplier', 'Hold and review tomorrow']),
    );
    expect(spell).toMatchObject({
      kind: 'humidity_decision',
      title: 'Damp spell of 11 hours, peak 86%: inspect or dismiss',
      subject: 'Damp spell: inspect the stock or dismiss [base/dh-1-ex-fixture-2026121103]',
      role: 'ContrastInspection',
      roleLabel: 'Warehouse manager',
      open: true,
      actions: [],
      choices: [
        { letter: 'A', optionId: 'inspect', name: 'Inspect' },
        { letter: 'B', optionId: 'dismiss', name: 'Dismiss' },
      ],
      belongsTo: { type: 'humidity_decision' },
      readOnly: false,
    });
    const spellLines = spell.message.split('\n');
    expect(spellLines).toHaveLength(4);
    expect(spellLines[1]).toMatch(
      /^Decide on Contrast's page whether .* \(the humidity alert on the board\)\.$/,
    );
    expect(spellLines[2]).toBe(lines[1]);
    expect(spellLines[3]).toMatch(/^cid c-[0-9a-f]{24}$/);
  });

  it("completes the shortage's decision task with the letter once the choice is sent", async () => {
    const api = mock();
    const detail = (await send(api, 'GET', `/shortages/${EPISODE}`)).body as ShortageDetail;
    const issue = detail.shortage.decisionIssue!;
    const answer = await send(api, 'POST', `/shortages/${EPISODE}/decide`, {
      decisionIssueId: issue.decisionIssueId,
      evidenceRevision: issue.evidenceRevision,
      optionId: 'chase_supplier',
      comment: '',
    });
    expect(answer.status).toBe(202);
    const list = await tasksOf(api);
    expect(ids(list.items)).toEqual(['83']);
    expect(list.recent).toHaveLength(1);
    expect(list.recent[0]).toMatchObject({
      taskId: '82',
      state: 'Completed',
      open: false,
      answer: issue.options.find((o) => o.optionId === 'chase_supplier')!.letter,
      userName: null,
    });
    expect(list.recent[0].completedAt).toMatch(/^\d{4}-\d\d-\d\dT\d\d:\d\d:\d\dZ$/);
  });

  it("gives a failed issue's task answered in the product's worklist, closed with Approve, where the issue had a task", async () => {
    const answered = await send(
      mock({ startState: 'failed', failedWithChoice: true, failureCause: 'worklist' }),
      'GET',
      '/tasks/82',
    );
    expect(answered.status).toBe(200);
    expect(answered.body).toMatchObject({
      task: { taskId: '82', state: 'Completed', open: false, answer: 'Approve' },
    });
    // A failed analysis opened no task: there is none to answer.
    const none = await send(mock({ startState: 'failed', failureCause: 'worklist' }), 'GET', '/tasks/82');
    expect(none.status).toBe(404);
  });

  it('opens the packing task after a release, and completes it Started, or Withdrawn by a cancel, as the packer', async () => {
    const started = mock({ startReleased: true, handoffMs: 0 });
    const open = await tasksOf(started);
    expect(ids(open.items)).toEqual(['82', '83', '101']);
    expect(open.items[2]).toMatchObject({
      kind: 'packing',
      title: 'Pack release rel-1-1: 94 orders, 116 baskets',
      subject: 'Pack release rel-1-1: 94 orders, 116 baskets [Contrast packing base/pk-1-1]',
      role: 'ContrastPacking',
      roleLabel: 'Packer',
      state: 'Unassigned',
      actions: ['Started', 'Withdrawn'],
      belongsTo: { type: 'release', releaseId: 'rel-1-1', packingTaskId: 'pk-1-1' },
      choices: null,
      readOnly: false,
    });
    started.setPacking('rel-1-1', 'started', '101');
    const after = await tasksOf(started);
    expect(ids(after.items)).toEqual(['82', '83']);
    expect(after.recent[0]).toMatchObject({
      taskId: '101',
      state: 'Completed',
      answer: 'Started',
      userName: 'contrast_packer',
    });

    const cancelled = mock({ startReleased: true, handoffMs: 0 });
    await tasksOf(cancelled);
    expect((await send(cancelled, 'POST', '/releases/rel-1-1/cancel', { reason: 'test' })).status).toBe(200);
    expect((await tasksOf(cancelled)).recent[0]).toMatchObject({
      taskId: '101',
      answer: 'Withdrawn',
      userName: 'contrast_packer',
    });
  });

  it('opens the inspection task after the choice to inspect, in its own role, answerable and with its own two actions', async () => {
    const api = mock();
    const spell = (await tasksOf(api)).items.find((t) => t.kind === 'humidity_decision')!;
    const belongs = spell.belongsTo;
    if (belongs.type !== 'humidity_decision') throw new Error('The damp spell task belongs to its decision.');
    const id = belongs.decisionIssueId;
    expect((await send(api, 'POST', `/weather/decisions/${id}/decide`, { optionId: 'inspect' })).status).toBe(
      202,
    );
    await pause(20);
    const list = await tasksOf(api);
    expect(ids(list.items)).toEqual(['82', '90']);
    expect(list.items[1]).toMatchObject({
      kind: 'inspection',
      title: 'Inspect the stock after the damp spell of 11 hours, peak 86%',
      subject: `Inspect stock at CrunchCo Distribution Center [${spell.subject.replace(/^.*\[(.*)\]$/, '$1')}]`,
      role: 'ContrastInspectors',
      roleLabel: 'Warehouse manager',
      open: true,
      actions: ['Done', 'Withdrawn'],
      choices: null,
      readOnly: false,
    });
    expect(list.recent[0]).toMatchObject({ taskId: '83', answer: 'A', state: 'Completed' });
  });

  it('answers one task by its number, and a number of no task of the workspace as the instance does', async () => {
    const api = mock();
    const one = await send(api, 'GET', '/tasks/82');
    expect(one.status).toBe(200);
    expect(one.body).toMatchObject({
      task: { taskId: '82', kind: 'shortage_decision' },
      context: { workspaceId: 'base' },
    });
    const none = await send(api, 'GET', '/tasks/999');
    expect(none.status).toBe(404);
    expect(none.body).toMatchObject({
      code: 'not_found',
      message: 'There is no workflow task by that number in this workspace.',
    });
  });

  it("shows a visitor no task of the installation's damp spell, and none at all where the issues are simulated", async () => {
    const visitor = await tasksOf(mock({ workspace: 'visitor' }));
    expect(visitor.items.map((t) => t.kind)).toEqual(['shortage_decision']);
    const simulated = await tasksOf(mock({ workspace: 'visitor', visitorIssues: 'simulated' }));
    expect(simulated.items).toEqual([]);
    expect(simulated.recent).toEqual([]);
  });

  it('holds no packing task where packing is kept in Contrast', async () => {
    const api = mock({ startReleased: true, handoffMs: 0, packingRoute: 'table' });
    expect((await tasksOf(api)).items.map((t) => t.kind)).not.toContain('packing');
  });
});
