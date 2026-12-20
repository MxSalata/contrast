import { readFileSync } from 'node:fs';
import { resolve } from 'node:path';
import { screen, waitFor, within } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { afterEach, describe, expect, it, vi } from 'vitest';
import type { ProductHeld, ProductHeldTask, TaskList } from '@/api/types';
import type { MockOptions } from '@/devmock/api';
import { axeViolations } from '@/test/a11y';
import { renderPage } from '@/test/app';
import { renderUi } from '@/test/render';
import { RECEIPTS_AGAIN_MS, ReceivedLots, receiptsAgainMs } from './ProductHeldWindow';
import * as P from './words';

afterEach(() => {
  vi.unstubAllGlobals();
  window.localStorage.clear();
  window.location.hash = '';
});

const heldCalls = (calls: Request[]) =>
  calls.filter((r) => new URL(r.url).pathname.includes('/product-held/'));

async function openWindow(options: MockOptions = {}) {
  const user = userEvent.setup();
  const page = renderPage('#/', options);
  const line = await screen.findByTestId('product-held-open');
  await user.click(line);
  const window = await screen.findByTestId('product-held');
  return { ...page, user, line, window };
}

describe('In Supply Chain Orchestrator now', () => {
  it('is one quiet line under the contest tasks, and reads nothing until it is opened', async () => {
    const user = userEvent.setup();
    const { calls } = renderPage('#/');
    const line = await screen.findByTestId('product-held-open');
    expect(line).toHaveTextContent(`${P.LINE}${P.LINE_SUB}`);
    // Its second line names the five groups it opens to, the received lots among them.
    expect(P.LINE_SUB).toBe('Its own KPIs, issues, tasks and lots, read live');
    expect(line.closest('.app-tasks-cell')).not.toBeNull();
    await screen.findByTestId('board-summary');
    expect(heldCalls(calls)).toEqual([]);
    expect(screen.queryByTestId('product-held-intro')).toBeNull();
    await user.click(line);
    await screen.findByTestId('product-held-kpis-rows');
    expect(
      heldCalls(calls)
        .map((r) => new URL(r.url).pathname.split('/').pop())
        .sort(),
    ).toEqual(['issues', 'kpis', 'lots', 'receipts', 'tasks']);
    expect(heldCalls(calls).every((r) => r.method === 'GET')).toBe(true);
  });

  it("shows each group under the product's own call or table, with the KPI's two counts and never a percentage", async () => {
    const { window } = await openWindow();
    expect(within(window).getByTestId('product-held-intro')).toHaveTextContent(P.INTRO);
    const kpis = await within(window).findByTestId('product-held-kpis-rows');
    expect(kpis).toHaveTextContent(
      'ContrastSupplierOnTimeCommitted994 of 1,667 deliveries on time by the promised date',
    );
    expect(kpis).toHaveTextContent(
      'ContrastSupplierOnTimeRequested1,381 of 1,667 deliveries on time by the date asked',
    );
    expect(kpis).toHaveTextContent(
      /ContrastDecisionRequired\d+ ingredients? needs? a decision · raises an issue for each/,
    );
    expect(kpis.textContent).not.toMatch(/%/);
    // Whose figures they are: the installation's, while the issues and tasks below are the workspace's.
    expect(within(window).getByTestId('product-held-kpis-whose')).toHaveTextContent(
      "The installation's own figures, the same in every workspace; the issues and tasks below are this workspace's.",
    );
    expect(within(window).queryByTestId('product-held-decision-kpi-whose')).toBeNull();
    expect(within(window).getByTestId('product-held-kpis-source')).toHaveTextContent(
      /^Read from GET scbi\/v1\/kpi\/definitions, GET scbi\/v1\/kpi\/values\/\{name\}\. Read \d\d:\d\d:\d\d$/,
    );
    const issues = await within(window).findByTestId('product-held-issues-rows');
    expect(issues).toHaveTextContent(
      /workflow · raised by KPI ContrastDecisionRequired · on Product PART001/,
    );
    expect(issues).toHaveTextContent(/analysis workflow/);
    expect(within(window).getByTestId('product-held-issues-source')).toHaveTextContent(
      /^Read from GET scdata\/v1\/issues\/\{uid\}\./,
    );
    const tasks = await within(window).findByTestId('product-held-tasks-rows');
    expect(tasks).toHaveTextContent(/role ContrastDecisions/);
    expect(tasks).toHaveTextContent(/short: decide what to do/);
    expect(tasks.textContent).not.toMatch(/\[/);
    expect(within(window).getByTestId('product-held-tasks-source')).toHaveTextContent(
      /^Read from EnsLib_Workflow\.TaskResponse\./,
    );
    expect(await within(window).findByTestId('product-held-lots-line')).toHaveTextContent(P.NO_LOTS);
    expect(within(window).getByTestId('product-held-lots-source')).toHaveTextContent(
      /^Read from SC_Data\.ProductInventory\./,
    );
    expect(within(window).queryAllByTestId(/-failure$/)).toEqual([]);
  });

  it('after a release, counts the lots and units the release reserved, and lists the packing task', async () => {
    const { window } = await openWindow({ startReleased: true, handoffMs: 0 });
    const line = await within(window).findByTestId('product-held-lots-line');
    expect(line).toHaveTextContent(/^\d+ lots hold [\d,]+ units reserved\.$/);
    const [, lots, units] = /^(\d+) lots hold ([\d,]+) units/.exec(line.textContent ?? '') ?? [];
    expect(within(window).getByTestId('product-held-lots-contrast')).toHaveTextContent(
      `Contrast's own reservations on the product's lots: ${lots} lots, ${units} units.`,
    );
    expect(within(window).getByText(P.showLots(Number(lots)))).toBeInTheDocument();
    expect(await within(window).findByTestId('product-held-tasks-rows')).toHaveTextContent(
      /role ContrastPacking/,
    );
  });

  it("says in a practice workspace that the KPIs are the installation's, and how an issue and a task come to be here", async () => {
    // A visitor's workspace as the demo makes it: no issue until its shortage is analysed.
    const { window } = await openWindow({ workspace: 'visitor', issueOnAnalyse: true });
    await within(window).findByTestId('product-held-kpis-rows');
    expect(within(window).getByTestId('product-held-kpis-whose')).toHaveTextContent(
      "The installation's own figures, the same in every workspace, so a decision here does not change them; the issues and tasks below are this workspace's.",
    );
    // The decision KPI says where its count comes from, where it stands.
    const decision = within(window).getByTestId('product-held-decision-kpi-whose');
    expect(decision.closest('li')).toHaveTextContent(
      /^ContrastDecisionRequired\d+ ingredients? needs? a decision/,
    );
    expect(decision).toHaveTextContent("counted in the warehouse's own workspace, not this one");
    expect(within(window).getAllByTestId('product-held-decision-kpi-whose')).toHaveLength(1);
    // Before any shortage is opened, the empty issues and tasks say how to fill them.
    expect(await within(window).findByTestId('product-held-no-issues')).toHaveTextContent(
      'This workspace has no issue in Supply Chain Orchestrator yet. Open a shortage, and its issue shows here.',
    );
    expect(await within(window).findByTestId('product-held-no-tasks')).toHaveTextContent(
      'No task of this workspace is open or was completed in the last 24 hours. Open a shortage, and its decision task shows here once the product has analysed it.',
    );
  });

  it('marks each KPI, issue and task the page also shows that agrees with it, and only those', async () => {
    const { window } = await openWindow();
    const kpis = await within(window).findByTestId('product-held-kpis-rows');
    const row = (name: string) =>
      [...kpis.querySelectorAll('li')].find((li) => li.querySelector('code')?.textContent === name)!;
    // The page's own counts of the shortages it shows, as GET /shortages gives them.
    for (const name of ['ContrastPartsShort', 'ContrastDecisionRequired'])
      await waitFor(() =>
        expect(within(row(name)).getByTestId('product-held-agreement')).toHaveTextContent(
          /^Agrees with this page$/,
        ),
      );
    for (const name of ['ContrastSupplierOnTimeCommitted', 'ContrastDampHours'])
      expect(within(row(name)).queryByTestId('product-held-agreement')).toBeNull();
    const issues = await within(window).findByTestId('product-held-issues-rows');
    await waitFor(() =>
      expect(within(issues).getAllByTestId('product-held-agreement')[0]).toHaveTextContent(
        /^Agrees with this page$/,
      ),
    );
    const tasks = await within(window).findByTestId('product-held-tasks-rows');
    await waitFor(() =>
      expect(within(tasks).getAllByTestId('product-held-agreement')[0]).toHaveTextContent(
        /^Agrees with this page$/,
      ),
    );
    expect(within(window).queryAllByText(/Not the same as this page/)).toEqual([]);
  });

  it("does not compare the installation's KPIs with a practice workspace's page, and says so", async () => {
    const { window } = await openWindow({ workspace: 'visitor' });
    const kpis = await within(window).findByTestId('product-held-kpis-rows');
    const lines = within(kpis).getAllByTestId('product-held-agreement');
    expect(lines).toHaveLength(2);
    for (const line of lines) {
      expect(line).toHaveTextContent(P.KPI_NOT_COMPARED);
      expect(line).toHaveAttribute('data-agreement', 'not-compared');
    }
    expect(within(kpis).queryByText(P.AGREES)).toBeNull();
  });

  it('says in a practice workspace that its releases reserve nothing in the product', async () => {
    const { window } = await openWindow({ workspace: 'visitor' });
    await waitFor(() =>
      expect(within(window).getByTestId('product-held-lots')).toHaveTextContent(P.PRACTICE),
    );
  });

  it('says why a group could not be read, in one line, while the others still show', async () => {
    const { window } = await openWindow({ productHeld: { kpis: 'no_answer', issues: 'refused' } });
    expect(await within(window).findByTestId('product-held-kpis-failure')).toHaveTextContent(
      'Supply Chain Orchestrator did not answer within 5 seconds.',
    );
    expect(await within(window).findByTestId('product-held-issues-failure')).toHaveTextContent(
      'Supply Chain Orchestrator refused this read.',
    );
    // A refused read of the issues shows each issue's earlier record as earlier, never as read now.
    const issues = within(window).getByTestId('product-held-issues-rows');
    expect(issues).toHaveTextContent(/workflow · raised by KPI ContrastDecisionRequired/);
    expect(issues).toHaveTextContent(/Not read now; as read at \d\d:\d\d:\d\d\./);
    expect(within(window).queryByTestId('product-held-kpis-rows')).toBeNull();
    expect(await within(window).findByTestId('product-held-tasks-rows')).toBeInTheDocument();
    expect(await within(window).findByTestId('product-held-lots-line')).toBeInTheDocument();
  });

  it('says when Contrast could not read a group, or its own route failed', async () => {
    const { window } = await openWindow({ productHeld: { tasks: 'not_read', lots: 'error' } });
    expect(await within(window).findByTestId('product-held-tasks-failure')).toHaveTextContent(
      'Contrast could not read this from Supply Chain Orchestrator.',
    );
    expect(await within(window).findByTestId('product-held-lots-failure')).toHaveTextContent(
      /^This could not be read: .+/,
    );
    expect(await within(window).findByTestId('product-held-kpis-rows')).toBeInTheDocument();
    expect(await within(window).findByTestId('product-held-issues-rows')).toBeInTheDocument();
  });

  it('reads every group again on Read again, and closes back to its line', async () => {
    const { window, user, calls, line } = await openWindow();
    await within(window).findByTestId('product-held-lots-line');
    await waitFor(() => expect(within(window).getByTestId('product-held-again')).toBeEnabled());
    const before = heldCalls(calls).length;
    await user.click(within(window).getByTestId('product-held-again'));
    await waitFor(() => expect(heldCalls(calls).length).toBe(before + 5));
    await user.click(within(window).getByRole('button', { name: P.CLOSE }));
    await waitFor(() => expect(screen.queryByTestId('product-held-intro')).toBeNull());
    await waitFor(() => expect(line).toHaveFocus());
  });

  it("names a decision task's answer beside its letter, with the choice's name the workflow tasks give", async () => {
    const { window, calls, api } = await openWindow({ startState: 'decided' });
    const rows = await within(window).findByTestId('product-held-tasks-rows');
    const list = (await (
      await api.handle(new Request('http://localhost/contrast/api/v1/tasks'))
    ).json()) as TaskList;
    const decided = list.recent.find((t) => t.kind === 'shortage_decision' && t.answer);
    expect(decided, 'a decision task answered in the mock').toBeTruthy();
    const choice = decided!.choices?.find((c) => c.letter === decided!.answer);
    expect(choice, "the answer is one of the task's choices").toBeTruthy();
    await waitFor(() =>
      expect(within(rows).getByTestId(`product-held-task-${decided!.taskId}`)).toHaveTextContent(
        `answered ${choice!.letter} (${choice!.name})`,
      ),
    );
    expect(calls.some((r) => new URL(r.url).pathname.endsWith('/tasks') && r.method === 'GET')).toBe(true);
  });

  for (const scheme of ['light', 'dark'] as const)
    it(`has no axe violation open, in the ${scheme} theme`, async () => {
      window.localStorage.setItem('mantine-color-scheme-value', scheme);
      const { window: drawer } = await openWindow({ startReleased: true, handoffMs: 0 });
      await within(drawer).findByTestId('product-held-lots-line');
      await within(drawer).findByTestId('product-held-kpis-rows');
      expect(document.documentElement.getAttribute('data-mantine-color-scheme')).toBe(scheme);
      expect(await axeViolations()).toEqual([]);
    });

  it("draws in both themes with the theme's own colours only", () => {
    const css = readFileSync(resolve(__dirname, 'product.css'), 'utf8');
    expect(css).not.toMatch(/#[0-9a-f]{3,8}\b|rgb\(|hsl\(/i);
    expect(css).toMatch(/var\(--mantine-color-dimmed\)/);
  });
});

describe('the words of a KPI', () => {
  const kpi = (
    name: string,
    valueType: string,
    value: number,
    rawValue: number,
    baseValue: number | null,
  ) => ({
    name,
    issueKpi: false,
    valueType,
    read: true,
    value,
    rawValue,
    baseValue,
  });
  it('gives a percentage as its two counts and a count with what it counts', () => {
    expect(P.kpiFigure(kpi('ContrastSupplierOnTimeCommitted', 'percentage', 60, 994, 1667))).toBe(
      '994 of 1,667 deliveries on time by the promised date',
    );
    expect(P.kpiFigure(kpi('ContrastOther', 'percentage', 60, 994, 1667))).toBe('994 of 1,667');
    expect(P.kpiFigure(kpi('ContrastPartsShort', 'raw', 1, 1, null))).toBe(
      "1 ingredient short in the warehouse's plan",
    );
    expect(P.kpiFigure(kpi('ContrastDampHours', 'raw', 11, 11, null))).toBe(
      '11 hours in the newest damp spell',
    );
    expect(P.kpiFigure({ ...kpi('ContrastDampSpell', 'raw', 1, 1, null), read: false })).toBe(
      'Its value was not read.',
    );
  });
});

describe('the words of an issue', () => {
  const issue = {
    decisionIssueId: 'di-1-PART001-1-r1',
    about: 'shortage' as const,
    state: 'awaiting_decision',
    uid: 'U-1',
    status: 'workflow',
    resolutionType: null,
    triggerType: 'KPI',
    triggerObjectId: 'ContrastDecisionRequired',
    impactedObjectType: 'Product',
    impactedObjectId: 'PART001',
    processName: 'Contrast.BP.ShortageAnalysis',
    analysisStatus: 'workflow',
    workflowTaskId: '8',
    readAt: '2026-12-11T15:41:07Z',
    answered: true,
  };
  it('says how the product holds it, or why it shows no record', () => {
    expect(P.issueLine(issue)).toBe('workflow · raised by KPI ContrastDecisionRequired · on Product PART001');
    expect(P.issueSecond(issue)).toBe('analysis workflow · by Contrast.BP.ShortageAnalysis · task 8');
    expect(P.issueLine({ ...issue, status: 'closed', resolutionType: 'bpl' })).toMatch(/^closed \(bpl\) · /);
    expect(P.issueLine({ ...issue, uid: null })).toBe(
      'Being raised: Supply Chain Orchestrator does not hold it yet.',
    );
    expect(P.issueLine({ ...issue, answered: false, status: null })).toBe(
      'Supply Chain Orchestrator did not answer for this issue.',
    );
    expect(P.issueLine({ ...issue, status: null })).toBe(
      'Supply Chain Orchestrator gave no record of this issue just now. Read again in a minute.',
    );
    expect(P.issueLine({ ...issue, status: null }, true)).toBe(
      'Supply Chain Orchestrator gave no record of this issue.',
    );
    expect(P.olderRead('22:00:10')).toBe('Not read now; as read at 22:00:10.');
  });
});

describe("the words of a task's answer", () => {
  const shortage = [
    { letter: 'A', optionId: 'ask_dock', name: 'Ask the dock' },
    { letter: 'B', optionId: 'chase_supplier', name: 'Chase the supplier' },
    { letter: 'C', optionId: 'hold_review', name: 'Hold and review tomorrow' },
  ];
  const humidity = [
    { letter: 'A', optionId: 'inspect', name: 'Inspect' },
    { letter: 'B', optionId: 'dismiss', name: 'Dismiss' },
  ];
  const task: ProductHeldTask = {
    taskId: '4',
    kind: 'shortage_decision',
    title: 'Candy canes short: decide what to do',
    state: 'Completed',
    open: false,
    role: 'ContrastDecisions',
    answer: 'A',
    userName: null,
    createdAt: '2026-12-11T15:41:07Z',
    completedAt: '2026-12-11T15:42:07Z',
  };
  it('names every option of a decision beside its letter', () => {
    for (const c of [...shortage, ...humidity])
      expect(P.answeredLine(c.letter, c === humidity[0] || c === humidity[1] ? humidity : shortage)).toBe(
        `answered ${c.letter} (${c.name})`,
      );
    expect(P.taskLine(task, shortage)).toBe('Completed · role ContrastDecisions · answered A (Ask the dock)');
  });
  it('says any other answer as the product records it, and a letter whose choice is not known alone', () => {
    expect(P.answeredLine('Started', null)).toBe('answered Started');
    expect(P.answeredLine('Withdrawn', [])).toBe('answered Withdrawn');
    expect(P.answeredLine('D', shortage)).toBe('answered D');
    expect(P.taskLine(task)).toBe('Completed · role ContrastDecisions · answered A');
    expect(P.taskLine({ ...task, open: true, state: 'Unassigned', answer: null }, shortage)).toBe(
      'Unassigned · role ContrastDecisions',
    );
  });
});

describe('In Supply Chain Orchestrator now, in the minutes after a start or a reset', () => {
  /**
   * The page's mock, with the issues answer changed as `change` says (as the product answers before its records exist)
   * and the tasks as `tasks` says (none, unless given).
   */
  function issuesAs(
    change: (item: Record<string, unknown>, k: number) => Record<string, unknown>,
    tasks: (items: ProductHeldTask[]) => ProductHeldTask[] = () => [],
  ) {
    const inner = globalThis.fetch;
    const reads: string[] = [];
    vi.stubGlobal('fetch', async (input: RequestInfo | URL, init?: RequestInit) => {
      const answer = await inner(input, init);
      const url = new URL(
        typeof input === 'string' || input instanceof URL ? String(input) : input.url,
        'http://x',
      );
      if (!url.pathname.endsWith('/product-held/issues') && !url.pathname.endsWith('/product-held/tasks'))
        return answer;
      reads.push(url.pathname.split('/').pop()!);
      const body = await answer.json();
      if (body.issues) body.issues.items = body.issues.items.map(change);
      if (body.tasks) body.tasks.items = tasks(body.tasks.items);
      return new Response(JSON.stringify(body), {
        status: 200,
        headers: { 'Content-Type': 'application/json' },
      });
    });
    return reads;
  }

  it('says once that the product is still analysing its issues, never "no record" or "no task", and how it reads again', async () => {
    const user = userEvent.setup();
    renderPage('#/');
    const line = await screen.findByTestId('product-held-open');
    issuesAs((i) => ({ ...i, uid: i.uid ?? 'ISS-1', status: null, analysisStatus: null, answered: true }));
    await user.click(line);
    const waiting = await screen.findByTestId('product-held-issues-waiting');
    const issues = screen.getByTestId('product-held-issues');
    expect(waiting).toHaveTextContent(
      /Supply Chain Orchestrator is still analysing (this issue|these \d+ issues)\./,
    );
    expect(issues.textContent!.split('still analysing').length - 1).toBe(1);
    expect(issues).not.toHaveTextContent('gave no record');
    expect(waiting).toHaveTextContent(P.readsAgain(10));
    expect(screen.getByTestId('product-held-tasks')).toHaveTextContent(P.NO_TASK_YET);
    expect(screen.getByTestId('product-held-tasks')).not.toHaveTextContent(P.NO_TASKS);
    expect(P.stillAnalysing(1)).toBe('Supply Chain Orchestrator is still analysing this issue.');
    expect(P.stillAnalysing(2)).toBe('Supply Chain Orchestrator is still analysing these 2 issues.');
    expect(P.readsAgain(10)).toBe(
      'This window reads its issues and tasks again every 10 seconds until each issue has its record and its decision task.',
    );
  });

  it('says once that issues are still being raised, where the product does not hold them yet', async () => {
    const user = userEvent.setup();
    renderPage('#/');
    const line = await screen.findByTestId('product-held-open');
    issuesAs((i) => ({ ...i, uid: null, status: null, answered: true }));
    await user.click(line);
    const waiting = await screen.findByTestId('product-held-issues-waiting');
    expect(waiting.textContent!.split('Being raised').length - 1).toBe(1);
    expect(screen.queryByTestId('product-held-issues-rows')).toBeNull();
    expect(P.stillRaising(1)).toBe('Being raised: Supply Chain Orchestrator does not hold this issue yet.');
    expect(P.stillRaising(2)).toBe(
      'Being raised: Supply Chain Orchestrator does not hold these 2 issues yet.',
    );
  });

  it('reads the issues and tasks again by themselves every 10 seconds while an issue has no record, and not after', async () => {
    vi.useFakeTimers({ shouldAdvanceTime: true });
    try {
      const user = userEvent.setup({ advanceTimers: vi.advanceTimersByTime });
      renderPage('#/');
      const line = await screen.findByTestId('product-held-open');
      let analysed = false;
      const reads = issuesAs((i) => ({
        ...i,
        uid: i.uid ?? 'ISS-1',
        status: analysed ? (i.status ?? 'workflow') : null,
        workflowTaskId: analysed ? (i.workflowTaskId ?? '4') : null,
        answered: true,
      }));
      await user.click(line);
      await screen.findByTestId('product-held-issues-waiting');
      const first = reads.length;
      await vi.advanceTimersByTimeAsync(10_500);
      await waitFor(() => expect(reads.length).toBeGreaterThanOrEqual(first + 2));
      expect(reads.slice(first).sort()).toEqual(['issues', 'tasks']);
      // Once each issue has its record, the window stops reading by itself.
      analysed = true;
      await vi.advanceTimersByTimeAsync(10_500);
      await waitFor(() => expect(screen.queryByTestId('product-held-issues-waiting')).toBeNull());
      const settled = reads.length;
      await vi.advanceTimersByTimeAsync(25_000);
      expect(reads.length).toBe(settled);
    } finally {
      vi.useRealTimers();
    }
  });

  /** An open decision task of the kind an issue about `about` gets, as the product lists it. */
  const decisionTask = (taskId: string, about: string): ProductHeldTask => ({
    taskId,
    kind: about === 'humidity' ? 'humidity_decision' : 'shortage_decision',
    title:
      about === 'humidity'
        ? 'Damp spell: inspect the stock or dismiss'
        : 'Candy canes short: decide what to do',
    state: 'Unassigned',
    open: true,
    role: 'ContrastDecisions',
    answer: null,
    userName: null,
    createdAt: '2026-12-11T12:00:00Z',
    completedAt: null,
  });

  it('never says an issue is still analysed once its decision task is listed: it says its record has not come back yet', async () => {
    const user = userEvent.setup();
    renderPage('#/');
    const line = await screen.findByTestId('product-held-open');
    const abouts: string[] = [];
    issuesAs(
      (i, k) => {
        abouts[k] = String(i.about);
        return { ...i, uid: i.uid ?? `ISS-${k}`, status: null, analysisStatus: null, answered: true };
      },
      () => abouts.map((about, k) => decisionTask(String(4 + k), about)),
    );
    await user.click(line);
    await waitFor(() => expect(screen.getByTestId('product-held-tasks-rows')).toBeInTheDocument());
    const waiting = await screen.findByTestId('product-held-issues-waiting');
    await waitFor(() =>
      expect(waiting).toHaveTextContent(
        /Supply Chain Orchestrator has not returned (this issue's record|the records of these \d+ issues) yet\./,
      ),
    );
    expect(screen.getByTestId('product-held-issues')).not.toHaveTextContent('still analysing');
    expect(screen.getByTestId('product-held-tasks')).not.toHaveTextContent(P.NO_TASK_YET);
    expect(P.recordNotYet(1)).toBe("Supply Chain Orchestrator has not returned this issue's record yet.");
    expect(P.recordNotYet(2)).toBe(
      'Supply Chain Orchestrator has not returned the records of these 2 issues yet.',
    );
  });

  it('after a reset, says there is no decision task yet while its issues have records but no task, and reads again until the tasks come', async () => {
    vi.useFakeTimers({ shouldAdvanceTime: true });
    try {
      const user = userEvent.setup({ advanceTimers: vi.advanceTimersByTime });
      renderPage('#/');
      const line = await screen.findByTestId('product-held-open');
      let listed = false;
      const abouts: string[] = [];
      const reads = issuesAs(
        (i, k) => {
          abouts[k] = String(i.about);
          return {
            ...i,
            uid: i.uid ?? `ISS-${k}`,
            state: 'analysing',
            status: 'open',
            resolutionType: null,
            analysisStatus: 'created',
            workflowTaskId: null,
            answered: true,
          };
        },
        () => (listed ? abouts.map((about, k) => decisionTask(String(4 + k), about)) : []),
      );
      await user.click(line);
      const tasks = screen.getByTestId('product-held-tasks');
      await waitFor(() => expect(tasks).toHaveTextContent(P.NO_TASK_YET));
      expect(tasks).not.toHaveTextContent(P.NO_TASKS);
      expect(screen.getByTestId('product-held-issues-rows')).toHaveTextContent('analysis created');
      expect(screen.getByTestId('product-held-issues-waiting')).toHaveTextContent(P.readsAgain(10));
      const first = reads.length;
      await vi.advanceTimersByTimeAsync(10_500);
      await waitFor(() => expect(reads.length).toBeGreaterThanOrEqual(first + 2));
      // Once each issue's decision task is listed, the tasks show and the window stops reading by itself.
      listed = true;
      await vi.advanceTimersByTimeAsync(10_500);
      await waitFor(() => expect(screen.getByTestId('product-held-tasks-rows')).toBeInTheDocument());
      await waitFor(() => expect(screen.queryByTestId('product-held-issues-waiting')).toBeNull());
      await vi.advanceTimersByTimeAsync(10_500);
      const settled = reads.length;
      await vi.advanceTimersByTimeAsync(25_000);
      expect(reads.length).toBe(settled);
    } finally {
      vi.useRealTimers();
    }
  });
});

describe('the lots received at the dock', () => {
  type Receipts = NonNullable<ProductHeld['receipts']>;
  type Item = Receipts['items'][number];
  const item = (change: Partial<Item> = {}): Item => ({
    uid: 'contrast-rc-1-1-PART001',
    productId: 'PART001',
    partName: 'Candy Canes (12 ct)',
    quantity: 117,
    expiryDate: '2028-12-31',
    reserved: 8,
    state: 'written',
    message: null,
    again: false,
    ...change,
  });
  const answer = (receipts: Partial<Receipts>): ProductHeld =>
    ({
      group: 'receipts',
      readFrom: ['SC_Data.ProductInventory'],
      readAt: '2026-12-11T15:00:00Z',
      failure: null,
      receipts: { mirrored: true, why: null, lots: 1, units: 117, items: [item()], ...receipts },
    }) as unknown as ProductHeld;
  const shown = (a: ProductHeld) => {
    const view = renderUi(<ReceivedLots answer={a} summaryId="summary" />);
    return { ...view, text: document.body.textContent };
  };

  it("words each state of a received lot, from the answer's figures", () => {
    const row = 'contrast-rc-1-1-PART001 PART001 · 117 units · expires Sun 31 Dec 2028 · 8 reserved';
    let view = shown(answer({}));
    expect(screen.getByTestId('product-held-receipts-line')).toHaveTextContent(
      '1 received lot holds 117 units.',
    );
    expect(screen.getByTestId('product-held-receipts-line')).toHaveAttribute('id', 'summary');
    expect(screen.getByTestId('product-held-receipt-contrast-rc-1-1-PART001')).toHaveTextContent(
      `${row}${P.IN_ITS_INVENTORY}`,
    );
    expect(P.IN_ITS_INVENTORY).toBe('In its inventory');
    view.unmount();
    view = shown(answer({ lots: 0, units: 0, items: [item({ state: 'adding' })] }));
    expect(screen.getByTestId('product-held-receipt-state')).toHaveTextContent(
      'Being added: Supply Chain Orchestrator does not hold this lot yet.',
    );
    view.unmount();
    view = shown(answer({ items: [item({ state: 'removing' })] }));
    expect(screen.getByTestId('product-held-receipt-state')).toHaveTextContent(
      'Being removed: a reset took this receipt out of the plan.',
    );
    view.unmount();
    view = shown(
      answer({ lots: 0, units: 0, items: [item({ state: 'failed', message: '503 Busy', again: true })] }),
    );
    expect(screen.getByTestId('product-held-receipt-state')).toHaveTextContent(
      'Not added yet: 503 Busy. Contrast tries again.',
    );
    view.unmount();
    view = shown(
      answer({ lots: 0, units: 0, items: [item({ state: 'failed', message: '503 Busy', again: false })] }),
    );
    expect(screen.getByTestId('product-held-receipt-state')).toHaveTextContent('Not added: 503 Busy.');
    view.unmount();
    view = shown(answer({ lots: 0, units: 0, items: [] }));
    expect(screen.getByTestId('product-held-receipts-line')).toHaveTextContent(
      "No lot of this workspace's receipts is in Supply Chain Orchestrator.",
    );
    view.unmount();
    view = shown(answer({ mirrored: false, why: 'practice', lots: 0, units: 0, items: [] }));
    expect(document.body).toHaveTextContent(
      "Receipts in a practice workspace stay in Contrast: only the warehouse's own workspace adds lots to Supply Chain Orchestrator.",
    );
    view.unmount();
    view = shown(answer({ mirrored: false, why: 'off', lots: 0, units: 0, items: [] }));
    expect(document.body).toHaveTextContent(
      'This installation does not write receipts to Supply Chain Orchestrator.',
    );
    view.unmount();
  });

  it('is read again every 10 seconds while a lot is being added or removed, and not otherwise', () => {
    expect(RECEIPTS_AGAIN_MS).toBe(10_000);
    expect(receiptsAgainMs(answer({ items: [item({ state: 'adding' })] }))).toBe(10_000);
    expect(receiptsAgainMs(answer({ items: [item(), item({ uid: 'b', state: 'removing' })] }))).toBe(10_000);
    expect(receiptsAgainMs(answer({ items: [item()] }))).toBe(false);
    expect(receiptsAgainMs(answer({ items: [item({ state: 'failed', message: 'x', again: true })] }))).toBe(
      false,
    );
    expect(receiptsAgainMs(answer({ items: [] }))).toBe(false);
    expect(receiptsAgainMs(undefined)).toBe(false);
  });

  it('keeps the state words in one polite live region, and an equal read leaves their text as it was', () => {
    const first = answer({ items: [item({ state: 'adding' })] });
    const view = renderUi(<ReceivedLots answer={first} summaryId="summary" />);
    const rows = screen.getByTestId('product-held-receipts-rows');
    expect(rows).toHaveAttribute('aria-live', 'polite');
    const words = screen.getByTestId('product-held-receipt-state').firstChild;
    view.rerender(<ReceivedLots answer={structuredClone(first)} summaryId="summary" />);
    expect(screen.getByTestId('product-held-receipt-state').firstChild).toBe(words);
    view.rerender(<ReceivedLots answer={answer({ items: [item()] })} summaryId="summary" />);
    expect(screen.getByTestId('product-held-receipt-state')).toHaveTextContent(P.IN_ITS_INVENTORY);
  });
});
