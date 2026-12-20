// The tasks the reader answers on this page, counted apart from those the product answers: the header's count and its
// tooltip, the tasks page's line, "View" on a task this page cannot answer, and the reads again after the reader's own
// action.
import { render, screen, waitFor, within } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { afterEach, describe, expect, it, vi } from 'vitest';
import { App } from '@/App';
import { listTasks } from '@/api/client';
import { createQueryClient } from '@/api/hooks';
import type { Task } from '@/api/types';
import { mockApi } from '@/devmock/testing';
import { inspectionTask } from '@/devmock/tasks';
import { orderColumns } from '@/panels/packing/PackingList';
import { StartAsk } from '@/panels/packing/StartAsk';
import { renderPage } from '@/test/app';
import { renderUi } from '@/test/render';
import * as T from './words';

afterEach(() => {
  vi.unstubAllGlobals();
  window.location.hash = '';
  localStorage.clear();
});

const task = (kind: Task['kind'], readOnly = false) =>
  ({ kind, readOnly }) as Pick<Task, 'kind' | 'readOnly'>;

/**
 * The whole page at `hash` on the development mock, its open tasks as the mock gives them with an inspection task, which
 * the product answers and returns read-only, and a copy of the first task returned read-only, as a shared view's are.
 */
function pageWithUnanswerable(hash: string) {
  mockApi();
  const inner = globalThis.fetch;
  vi.stubGlobal('fetch', async (input: RequestInfo | URL, init?: RequestInit) => {
    const answer = await inner(input, init);
    const address = typeof input === 'string' || input instanceof URL ? String(input) : input.url;
    const method = (init?.method ?? (input instanceof Request ? input.method : 'GET')).toUpperCase();
    if (method !== 'GET' || !new URL(address, 'http://localhost').pathname.endsWith('/tasks') || !answer.ok)
      return answer;
    const body = (await answer.json()) as { items: Task[] };
    const spell = {
      workspaceId: 'base',
      episodeId: 'he-1',
      hours: 11,
      peak: 81,
      place: 'the dry store',
      createdAt: Date.now(),
      correlationId: 'c-inspect',
    };
    const items = [
      ...body.items,
      { ...inspectionTask(spell, 'di-humidity', Date.now()), taskId: '9001' },
      { ...body.items[0]!, taskId: '9002', readOnly: true },
    ];
    const headers = new Headers(answer.headers);
    headers.delete('content-length');
    return new Response(JSON.stringify({ ...body, items }), { status: answer.status, headers });
  });
  window.scrollTo = () => {};
  window.location.hash = hash;
  render(<App client={createQueryClient()} />);
}

describe('the tasks waiting for the reader', () => {
  it('take an inspection this page answers, and leave out every read-only copy', () => {
    expect(T.answerable(task('shortage_decision'))).toBe(true);
    expect(T.answerable(task('humidity_decision'))).toBe(true);
    expect(T.answerable(task('packing'))).toBe(true);
    expect(T.answerable(task('inspection'))).toBe(true);
    expect(T.answerable(task('inspection', true))).toBe(false);
    expect(T.answerable(task('packing', true))).toBe(false);
    const decision = {
      kind: 'shortage_decision',
      readOnly: false,
      roleLabel: 'Warehouse manager',
      title: 'Candy canes short: 3 due now blocked',
    } as const;
    const packing = {
      kind: 'packing',
      readOnly: false,
      roleLabel: 'Packer',
      title: 'Pack release 4',
    } as const;
    expect(T.waitingLine([decision, packing, packing], 1)).toBe(
      '1 task waits for a decision: candy canes. 2 packing tasks wait for the packer. 1 more is answered in Supply Chain Orchestrator; this page shows it.',
    );
    expect(T.waitingLine([decision], 0)).toBe('1 task waits for a decision: candy canes.');
    expect(T.workflowHint([])).toMatch(/^Nothing to answer on this page\. /);
  });

  it("are the header's count, said with its words, and the tasks page's line", async () => {
    renderPage('#/tasks');
    const line = await screen.findByTestId('tasks-waiting-for-you', {}, { timeout: 20_000 });
    const all = await listTasks();
    const mine = all.items.filter(T.answerable).length;
    // In the header's own words, and with the open tasks this page shows without answering them, so the two
    // figures add up.
    expect(line).toHaveTextContent(T.waitingLine(all.items, all.items.length - mine));
    expect(line).toHaveTextContent(/^\d+ tasks? waits? for a decision: candy canes/);
    await waitFor(() => expect(screen.getByTestId('workflow-count')).toHaveTextContent(String(mine)));
    expect(screen.getByTestId('workflow-count')).toHaveTextContent(`${mine} to answer`);
  }, 60_000);

  it("leave a read-only inspection and a read-only task out of the header's count and the tasks page's line", async () => {
    pageWithUnanswerable('#/tasks');
    await screen.findByTestId('task-row-9001', {}, { timeout: 20_000 });
    const all = await listTasks();
    const mine = all.items.filter(T.answerable).length;
    expect(all.items.map((t) => t.taskId)).toEqual(expect.arrayContaining(['9001', '9002']));
    expect(mine).toBeGreaterThan(0);
    expect(mine).toBeLessThanOrEqual(all.items.length - 2);
    await waitFor(() =>
      expect(screen.getByTestId('workflow-count')).toHaveTextContent(new RegExp(`^${mine}\\D`)),
    );
    const others = all.items.length - mine;
    expect(screen.getByTestId('tasks-waiting-for-you')).toHaveTextContent(T.waitingLine(all.items, others));
    expect(screen.getByTestId('tasks-waiting-for-you')).toHaveTextContent(
      new RegExp(
        `^\\d+ tasks? waits? for a decision: .+\\. ${others} more are answered in Supply Chain Orchestrator; this page shows them\\.$`,
      ),
    );
  }, 60_000);

  it('says on an inspection, which the product returns read-only, who answers it and where', async () => {
    pageWithUnanswerable('#/tasks');
    const row = await screen.findByTestId('task-row-9001', {}, { timeout: 20_000 });
    expect(within(row).getByTestId('task-answered-in')).toHaveTextContent(
      'The warehouse manager answers it in Supply Chain Orchestrator',
    );
    expect(within(row).getByTestId('task-open')).toHaveTextContent('View');
    // A read-only copy of a task this page answers elsewhere is viewed, and is not said to be answered in the product.
    const copy = screen.getByTestId('task-row-9002');
    expect(within(copy).getByTestId('task-open')).toHaveTextContent('View');
    expect(within(copy).queryByTestId('task-answered-in')).toBeNull();
  }, 60_000);

  it('opens a task this page cannot answer with "View", saying who answers it and where', () => {
    const inspection = {
      taskId: '91',
      title: 'Inspect after the damp spell',
      roleLabel: 'Warehouse manager',
    };
    expect(T.openTaskName(inspection, 'Waiting for the inspection', T.VIEW_TASK)).toBe(
      'View task 91: Inspect after the damp spell, Waiting for the inspection',
    );
    expect(T.openTaskName(inspection, 'Waiting')).toBe('Open task 91: Inspect after the damp spell, Waiting');
    expect(T.answeredIn(inspection as Pick<Task, 'roleLabel'>)).toBe(
      'The warehouse manager answers it in Supply Chain Orchestrator',
    );
  });
});

describe('"Mark packing started"', () => {
  it('asks once before it acts, and "Not yet" sends nothing', async () => {
    const start = vi.fn();
    renderUi(
      <StartAsk
        onStart={start}
        testId="t"
        button={(ask, off) => (
          <button type="button" onClick={ask} disabled={off}>
            Mark packing started
          </button>
        )}
      />,
    );
    await userEvent.click(screen.getByRole('button', { name: 'Mark packing started' }));
    expect(start).not.toHaveBeenCalled();
    const ask = screen.getByRole('group', {
      name: 'Mark packing started? After this, the release cannot be cancelled.',
    });
    expect(within(ask).getByRole('button', { name: 'Yes, mark packing started' })).toHaveFocus();
    await userEvent.click(within(ask).getByRole('button', { name: 'Not yet' }));
    expect(start).not.toHaveBeenCalled();
    expect(screen.getByRole('button', { name: 'Mark packing started' })).toHaveFocus();
    await userEvent.click(screen.getByRole('button', { name: 'Mark packing started' }));
    await userEvent.click(screen.getByRole('button', { name: 'Yes, mark packing started' }));
    expect(start).toHaveBeenCalledTimes(1);
  });
});

describe("the packing list's orders on a large screen", () => {
  it('are cut into three runs in queue order with about as many lines each', () => {
    const orders = Array.from({ length: 30 }, (_, i) => ({
      position: i + 1,
      picks: new Array((i % 4) + 1).fill(0),
    }));
    const runs = orderColumns(orders, 3);
    expect(runs).toHaveLength(3);
    expect(runs.flat().map((o) => o.position)).toEqual(orders.map((o) => o.position));
    const lines = runs.map((r) => r.reduce((n, o) => n + 1 + o.picks.length, 0));
    expect(Math.max(...lines) - Math.min(...lines)).toBeLessThanOrEqual(8);
    expect(orderColumns(orders.slice(0, 2), 3).flat()).toHaveLength(2);
    expect(orderColumns([], 3)).toEqual([[]]);
  });
});
