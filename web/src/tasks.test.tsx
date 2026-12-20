// The workflow view on the development data: the list of the workspace's workflow tasks at #/tasks, one task at
// #/tasks/<id>, and the header's entry with its count of open tasks, all from GET /tasks and GET /tasks/{taskId}.
import { screen, waitFor, within } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { afterEach, describe, expect, it, vi } from 'vitest';
import { gate } from '@/devmock/testing';
import { renderPage } from '@/test/app';
import { taskToken, waitsForDecision } from '@/panels/tasks';

afterEach(() => {
  vi.unstubAllGlobals();
  window.location.hash = '';
  localStorage.clear();
});

const WAIT = 20_000;
const EPISODE = 'se-1-PART001-1';
const SIMULATED =
  "This demo simulates the product's issues for visitors, so no workflow task is open: decisions are made in the shortage view.";

/** The rows of the open tasks, in the order the list draws them. */
const openRows = () =>
  within(screen.getByTestId('tasks-open'))
    .getAllByRole('listitem')
    .map((row) => row.getAttribute('data-testid'));

describe('the list of workflow tasks', () => {
  it('lists the open tasks, decisions first, each with its state, what it belongs to and the role it is routed to', async () => {
    renderPage('#/tasks');
    const list = await screen.findByTestId('tasks-open', {}, { timeout: WAIT });
    expect(openRows()).toEqual(['task-row-82', 'task-row-83']);
    const shortage = within(list).getByTestId('task-row-82');
    expect(shortage).toHaveAttribute('data-shown', 'waiting');
    expect(within(shortage).getByTestId('task-kind')).toHaveTextContent('Decision');
    expect(shortage).toHaveTextContent('Candy canes short: 3 due now blocked');
    expect(within(shortage).getByTestId('task-state')).toHaveTextContent('Waiting for a decision');
    expect(within(shortage).getByTestId('task-state')).toHaveAttribute('data-state', 'short');
    expect(within(shortage).getByTestId('task-routed')).toHaveTextContent(
      'Routed to: Warehouse manager (ContrastDecisions)',
    );
    expect(shortage).toHaveTextContent('3 choices');
    expect(shortage).toHaveTextContent('task 82');
    expect(within(shortage).getByTestId('task-waiting')).toHaveTextContent(/^waiting /);
    expect(within(shortage).getByRole('link', { name: 'Shortage' })).toHaveAttribute(
      'href',
      `#/shortages/${EPISODE}`,
    );
    // The link that opens the task names it and its state, starting with the words it shows.
    expect(
      within(shortage).getByRole('link', {
        name: 'Open task 82: Candy canes short: 3 due now blocked, Waiting for a decision',
      }),
    ).toHaveAttribute('href', '#/tasks/82');
    const spell = within(list).getByTestId('task-row-83');
    expect(spell).toHaveTextContent('Damp spell of 11 hours, peak 86%: inspect or dismiss');
    expect(within(spell).getByRole('link', { name: 'Humidity alert' })).toHaveAttribute('href', '#/humidity');
    expect(within(spell).getByTestId('task-routed')).toHaveTextContent(
      'Routed to: Warehouse manager (ContrastInspection)',
    );
    expect(screen.getByTestId('tasks-answered-fold')).toHaveTextContent(
      'Answered in the last 24 hours0 answered',
    );
    // Nothing on the list answers a task: every control is a link, the filter or the fold.
    expect(
      within(screen.getByTestId('tasks-view'))
        .getAllByRole('button')
        .map((b) => b.textContent),
    ).toEqual(['Answered in the last 24 hours0 answered']);
  }, 60_000);

  it('after a decision and a release, lists the packing task open, folds the answered decision, and filters by role', async () => {
    const user = userEvent.setup();
    renderPage('#/tasks', { startState: 'decided', startReleased: true, handoffMs: 0 });
    await screen.findByTestId('task-row-101', {}, { timeout: WAIT });
    expect(openRows()).toEqual(['task-row-83', 'task-row-101']);
    const packing = screen.getByTestId('task-row-101');
    expect(within(packing).getByTestId('task-kind')).toHaveTextContent('Packing');
    expect(packing).toHaveTextContent('Pack release rel-1-1: 94 orders, 116 baskets');
    expect(packing).toHaveTextContent('Started or Withdrawn');
    expect(within(packing).getByTestId('task-state')).toHaveTextContent('Waiting to start');
    expect(within(packing).getByTestId('task-routed')).toHaveTextContent(
      'Routed to: Packer (ContrastPacking)',
    );
    expect(within(packing).getByRole('link', { name: /^Release$/ })).toHaveAttribute(
      'href',
      '#/releases/rel-1-1/packing',
    );
    // The answered decision waits in the fold until it is opened.
    const fold = screen.getByTestId('tasks-answered-fold');
    expect(fold).toHaveAttribute('aria-expanded', 'false');
    expect(fold).toHaveTextContent('1 answered');
    expect(screen.queryByTestId('task-row-82')).toBeNull();
    await user.click(fold);
    expect(fold).toHaveAttribute('aria-expanded', 'true');
    const decided = screen.getByTestId('task-row-82');
    expect(decided).toHaveAttribute('data-shown', 'done');
    expect(within(decided).getByTestId('task-state')).toHaveTextContent('Done');
    expect(within(decided).getByTestId('task-state')).toHaveAttribute('data-state', 'ready');
    expect(decided).toHaveTextContent(/Answer: [ABC], Ask the dock/);
    expect(decided).toHaveTextContent(/answered \d\d:\d\d/);
    // The filter counts the open tasks of each role and shows only those.
    const filter = screen.getByRole('radiogroup', { name: 'Show the open tasks routed to' });
    expect(within(filter).getByRole('radio', { name: 'All · 2 open' })).toBeChecked();
    await user.click(within(filter).getByRole('radio', { name: 'Packer · 1' }));
    expect(openRows()).toEqual(['task-row-101']);
    expect(screen.queryByTestId('task-row-82')).toBeNull();
    await user.click(within(filter).getByRole('radio', { name: 'Warehouse manager · 1' }));
    expect(openRows()).toEqual(['task-row-83']);
    expect(screen.getByTestId('task-row-82')).toBeInTheDocument();
  }, 60_000);

  it('says so in one sentence when no task is open', async () => {
    renderPage('#/tasks', { workspace: 'visitor', startState: 'decided' });
    await screen.findByTestId('tasks-answered-fold', {}, { timeout: WAIT });
    expect(screen.getByTestId('tasks-empty')).toHaveTextContent(
      /^No workflow task is open for this workspace in Supply Chain Orchestrator\.$/,
    );
    expect(screen.queryByTestId('tasks-open')).toBeNull();
    // Under it, how tasks come to exist; the shortage is decided, so no decision waits to make one.
    expect(screen.getByTestId('tasks-empty-how')).toHaveTextContent(
      /^A decision task appears here once a shortage is analysed, and a packing task after you release orders\.$/,
    );
    expect(screen.queryByTestId('tasks-empty-shortage')).toBeNull();
    // Each role's empty list says how its own tasks come.
    const user = userEvent.setup();
    const filter = screen.getByRole('radiogroup', { name: 'Show the open tasks routed to' });
    await user.click(within(filter).getByRole('radio', { name: 'Packer · 0' }));
    expect(screen.getByTestId('tasks-empty')).toHaveTextContent(/^No open task is routed to the packer\.$/);
    expect(screen.getByTestId('tasks-empty-how')).toHaveTextContent(
      /^Packing tasks appear here after you release orders\.$/,
    );
    await user.click(within(filter).getByRole('radio', { name: 'Warehouse manager · 0' }));
    expect(screen.getByTestId('tasks-empty-how')).toHaveTextContent(
      /^A decision task appears here once a shortage is analysed\.$/,
    );
    // A visitor's demo gives no administrator list.
    expect(screen.queryByTestId('tasks-admin-list')).toBeNull();
  }, 60_000);

  it('says why none is open where the demo simulates the issues, opened directly or from the board', async () => {
    renderPage('#/tasks', { workspace: 'visitor', visitorIssues: 'simulated' });
    await waitFor(() => expect(screen.getByTestId('tasks-empty')).toHaveTextContent(SIMULATED), {
      timeout: WAIT,
    });
    expect(screen.queryByTestId('tasks-open')).toBeNull();
    // The shortage waits for its decision: the way to it is under the sentence, which already says where decisions are
    // made, with no second sentence.
    expect(screen.getByTestId('tasks-empty-shortage')).toHaveAttribute('href', `#/shortages/${EPISODE}`);
    expect(screen.getByTestId('tasks-empty-shortage')).toHaveTextContent(/^See the shortage$/);
    expect(screen.queryByTestId('tasks-empty-how')).toBeNull();
    // A release still opens a packing task there: the Packer's empty list says how it comes.
    const user = userEvent.setup();
    const filter = screen.getByRole('radiogroup', { name: 'Show the open tasks routed to' });
    await user.click(within(filter).getByRole('radio', { name: 'Packer · 0' }));
    expect(screen.getByTestId('tasks-empty-how')).toHaveTextContent(
      /^Packing tasks appear here after you release orders\.$/,
    );
    await user.click(within(filter).getByRole('radio', { name: 'Warehouse manager · 0' }));
    expect(screen.queryByTestId('tasks-empty-how')).toBeNull();
    await user.click(within(filter).getByRole('radio', { name: 'All · 0 open' }));
    // From the board, by the header's entry, the same sentence.
    window.location.hash = '#/';
    await screen.findByTestId(`shortage-line-${EPISODE}`, {}, { timeout: WAIT });
    await userEvent.setup().click(screen.getByTestId('workflow-entry'));
    expect(await screen.findByTestId('tasks-empty', {}, { timeout: WAIT })).toHaveTextContent(SIMULATED);
  }, 60_000);

  it("links to the product's own list at its foot on an installation that gives its address", async () => {
    renderPage('#/tasks', { worklist: '/csp/healthshare/sc/EnsPortal.WFWorklist.zen' });
    const foot = await screen.findByTestId('tasks-admin-list', {}, { timeout: WAIT });
    expect(foot).toHaveTextContent(/^For a developer: the same tasks in the product's own list, /);
    const link = within(foot).getByRole('link', { name: /the Management Portal's Workflow Worklist/ });
    expect(link).toHaveAttribute('href', '/csp/healthshare/sc/EnsPortal.WFWorklist.zen');
    expect(link).toHaveAttribute('target', '_blank');
    expect(link).toHaveAccessibleDescription(/sign in as SuperUser/);
  }, 60_000);

  it('asks again every 5 seconds while the view is open', async () => {
    const { calls } = renderPage('#/tasks');
    await screen.findByTestId('tasks-open', {}, { timeout: WAIT });
    const asked = () => calls.filter((r) => new URL(r.url).pathname.endsWith('/tasks')).length;
    const before = asked();
    await waitFor(() => expect(asked()).toBeGreaterThan(before), { timeout: 7_000, interval: 250 });
  }, 60_000);

  it("shows a task being recorded from the reader's own choice, and asks again after it until it is answered", async () => {
    const user = userEvent.setup();
    const held = gate();
    let armed = false;
    renderPage(`#/shortages/${EPISODE}`, {
      decisionMs: 60_000,
      answerDelayMs: (path, method) => (armed && method === 'GET' && path === '/tasks' ? held.closed : 0),
    });
    await waitFor(() => expect(screen.getByTestId('workflow-count')).toHaveTextContent('2'), {
      timeout: WAIT,
    });
    const area = await screen.findByTestId('decision-area', {}, { timeout: WAIT });
    await user.click(await within(area).findByRole('radio', { name: /Ask the dock/ }, { timeout: WAIT }));
    const ask = within(area).getByRole('button', { name: 'Decide: ask the dock' });
    armed = true;
    await user.click(ask);
    await user.click(screen.getByTestId('workflow-entry'));
    const row = await screen.findByTestId('task-row-82', {}, { timeout: WAIT });
    await waitFor(() => expect(within(row).getByTestId('task-state')).toHaveTextContent('Being recorded'), {
      timeout: WAIT,
    });
    expect(within(row).getByTestId('task-state')).toHaveAttribute('data-state', 'released');
    // The count does not drop until the product has answered the task.
    expect(screen.getByTestId('workflow-count')).toHaveTextContent('2');
    held.open();
    await waitFor(() => expect(openRows()).toEqual(['task-row-83']), { timeout: WAIT });
    expect(screen.getByTestId('workflow-count')).toHaveTextContent('1');
    expect(screen.getByTestId('tasks-answered-fold')).toHaveTextContent('1 answered');
  }, 60_000);
});

describe("the header's entry", () => {
  it('counts the open tasks on every view, and marks itself on the workflow view', async () => {
    renderPage('#/');
    await waitFor(() => expect(screen.getByTestId('workflow-count')).toHaveTextContent('2 to answer'), {
      timeout: WAIT,
    });
    // Two decisions wait, so the count takes the attention colour.
    expect(screen.getByTestId('workflow-count')).toHaveAttribute('data-state', 'short');
    const entry = screen.getByRole('link', {
      name: /^Workflow: 2 tasks wait for a decision: candy canes/,
    });
    expect(entry).toHaveAttribute('href', '#/tasks');
    expect(entry).not.toHaveAttribute('aria-current');
    expect(entry).toHaveAccessibleDescription(
      /workflow tasks Supply Chain Orchestrator holds for this workspace/,
    );
    await userEvent.setup().click(entry);
    await screen.findByTestId('tasks-view', {}, { timeout: WAIT });
    expect(screen.getByTestId('workflow-entry')).toHaveAttribute('aria-current', 'page');
  }, 60_000);

  it('takes the attention colour while a task waits for a decision, and the slate otherwise', () => {
    expect(waitsForDecision({ kind: 'shortage_decision', open: true })).toBe(true);
    expect(waitsForDecision({ kind: 'humidity_decision', open: true })).toBe(true);
    expect(waitsForDecision({ kind: 'shortage_decision', open: false })).toBe(false);
    expect(waitsForDecision({ kind: 'packing', open: true })).toBe(false);
    expect(waitsForDecision({ kind: 'inspection', open: true })).toBe(false);
    expect(taskToken('waiting', 'shortage_decision')).toBe('short');
    expect(taskToken('waiting', 'packing')).toBe('neutral');
    expect(taskToken('waiting', 'inspection')).toBe('neutral');
    expect(taskToken('ended', 'packing')).toBe('neutral');
    expect(taskToken('done', 'packing')).toBe('ready');
  });

  it('draws no count when no task is open', async () => {
    renderPage('#/tasks', { workspace: 'visitor', visitorIssues: 'simulated' });
    await screen.findByTestId('tasks-empty', {}, { timeout: WAIT });
    expect(screen.getByRole('link', { name: 'Workflow' })).toBe(screen.getByTestId('workflow-entry'));
    expect(screen.queryByTestId('workflow-count')).toBeNull();
  }, 60_000);
});

describe('one task at its own address', () => {
  it("opens directly with the task's title focused, its state, the role it is routed to, its choices and its facts", async () => {
    renderPage('#/tasks/82');
    const heading = await screen.findByTestId('task-heading', {}, { timeout: WAIT });
    expect(heading).toHaveTextContent('Candy canes short: 3 due now blocked');
    await waitFor(() => expect(heading).toHaveFocus());
    expect(screen.getByTestId('task-eyebrow')).toHaveTextContent(
      'Decision · task 82 in Supply Chain Orchestrator',
    );
    expect(screen.getByTestId('task-state')).toHaveTextContent('Waiting for a decision');
    expect(screen.getByTestId('task-routed')).toHaveTextContent(
      "Routed to: Warehouse manager (ContrastDecisions). No personal sign-in is needed. Contrast's server submits your choice as the workflow user contrast_sam.",
    );
    expect(screen.getByTestId('task-product-status')).toHaveTextContent('Unassigned');
    expect(screen.getByTestId('task-answered')).toHaveTextContent('Not yet');
    expect(screen.getByTestId('task-about')).toHaveAttribute('href', `#/shortages/${EPISODE}`);
    const view = screen.getByTestId('task-view');
    // Its choices are the issue's three cards, then one Decide button, then the fold of the task as the product holds it.
    expect(
      within(view)
        .getAllByRole('radio')
        .map((b) => b.getAttribute('aria-label')),
    ).toEqual(['A · Ask the dock', 'B · Chase the supplier', 'C · Hold and review tomorrow']);
    expect(
      within(view)
        .getAllByRole('button')
        .map((b) => b.textContent),
    ).toEqual(['Decide', 'The task as the product holds it']);
    expect(within(view).getByRole('link', { name: 'All workflow tasks' })).toHaveAttribute('href', '#/tasks');
    expect(within(view).getByRole('link', { name: 'Back to the board' })).toBeInTheDocument();
  }, 60_000);

  it('shows an answered task with its answer and the workflow user the product recorded', async () => {
    const { api } = renderPage('#/tasks/101', { startReleased: true, handoffMs: 0 });
    await screen.findByTestId('task-heading', {}, { timeout: WAIT });
    expect(screen.getByTestId('task-routed')).toHaveTextContent('Routed to: Packer (ContrastPacking).');
    api.setPacking('rel-1-1', 'started', '101');
    await waitFor(() => expect(screen.getByTestId('task-state')).toHaveTextContent('Done'), {
      timeout: 10_000,
    });
    expect(screen.getByTestId('task-answer')).toHaveTextContent('Started');
    expect(screen.getByTestId('task-facts')).toHaveTextContent('the workflow user contrast_packer');
    expect(screen.getByTestId('task-product-status')).toHaveTextContent('Completed');
  }, 60_000);

  it('says that a number names no task of this workspace, in the instance words', async () => {
    renderPage('#/tasks/999');
    const heading = await screen.findByRole('heading', { name: 'No such workflow task' }, { timeout: WAIT });
    await waitFor(() => expect(heading).toHaveFocus());
    expect(screen.getByRole('alert')).toHaveTextContent(
      'There is no workflow task by that number in this workspace.',
    );
  }, 60_000);

  it('goes back to the list with the focus on the row of the task it showed', async () => {
    const user = userEvent.setup();
    renderPage('#/tasks');
    await screen.findByTestId('task-row-83', {}, { timeout: WAIT });
    await user.click(within(screen.getByTestId('task-row-83')).getByTestId('task-open'));
    await screen.findByTestId('task-heading', {}, { timeout: WAIT });
    await user.click(screen.getByRole('link', { name: 'All workflow tasks' }));
    const row = await screen.findByTestId('task-row-83', {}, { timeout: WAIT });
    await waitFor(() => expect(within(row).getByTestId('task-open')).toHaveFocus());
  }, 60_000);
});
