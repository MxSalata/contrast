// A packing task's form at #/tasks/<id> on the development data: the release around it, the task's own two actions as
// buttons named for what they do, the start sent through the packing list's own call and followed until the product has
// answered, the cancel through the release's own dialog, a task answered elsewhere, a refusal, an inspection task with
// its one button, the demo's shared view with no button, and the places that name a packing or inspection task linking to it.
import { screen, waitFor, within } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { afterEach, describe, expect, it, vi } from 'vitest';
import { getRelease, listTasks } from '@/api/client';
import { count } from '@/api/format';
import { gate } from '@/devmock/testing';
import { renderPage } from '@/test/app';

afterEach(() => {
  vi.unstubAllGlobals();
  window.location.hash = '';
  localStorage.clear();
});

const WAIT = 20_000;
const RELEASE = 'rel-1-1';
const ROUTED =
  "Routed to: Packer (ContrastPacking). No personal sign-in is needed. Contrast's server records your answer as the workflow user contrast_packer.";
const RELEASED = { startReleased: true, handoffMs: 0 } as const;

/** What a "Details" disclosure holds, one line per identifier. */
const idsIn = (details: HTMLElement) => [...details.querySelectorAll('li')].map((li) => li.textContent);

/** The posts to one of the release's routes. */
const posts = (calls: Request[], tail: string) =>
  calls.filter((r) => r.method === 'POST' && r.url.endsWith(`/releases/${RELEASE}${tail}`));

describe("a packing task's form", () => {
  it("draws the release around it and the task's own two actions, named for what they do", async () => {
    renderPage('#/tasks/101', RELEASED);
    const group = await screen.findByRole(
      'group',
      { name: "The task's own actions: each button answers task 101" },
      { timeout: WAIT },
    );
    expect(
      within(group)
        .getAllByRole('button')
        .map((b) => b.textContent),
    ).toEqual(['Mark packing started', 'Cancel release']);
    // Beside each button, the action the product records on the task; under it, what the press does.
    const start = within(group).getByRole('button', { name: 'Mark packing started' });
    expect(start).toHaveAccessibleDescription(
      'Task action: Started Once packing is marked started, the release cannot be cancelled.',
    );
    const cancel = within(group).getByRole('button', { name: 'Cancel release' });
    const { release } = await getRelease(RELEASE);
    expect(cancel).toHaveAccessibleDescription(
      `Task action: Withdrawn Cancelling the release withdraws this task. The release's dialog asks first; its ${release.totals.orders} orders return to the board in their plan state.`,
    );
    expect(screen.getByTestId('task-routed')).toHaveTextContent(ROUTED);
    expect(screen.getByTestId('task-state')).toHaveTextContent('Waiting to start');
    // Waiting to start is the task's normal course, so its pill takes the neutral slate, not the attention colour.
    expect(screen.getByTestId('task-state')).toHaveAttribute('data-state', 'neutral');
    // The release in four figures, its totals by ingredient, and its whole packing list.
    const figures = screen.getByTestId('task-release-figures');
    expect(
      within(figures)
        .getAllByRole('definition')
        .map((d) => d.textContent),
    ).toEqual(
      [release.totals.orders, release.totals.baskets, release.totals.units, release.totals.lots].map(count),
    );
    expect(
      within(figures)
        .getAllByRole('term')
        .map((d) => d.textContent),
    ).toEqual(['Orders', 'Baskets', 'Units reserved', 'Lots to pick from']);
    const parts = screen.getByRole('table', { name: 'Totals for the release' });
    // One row per ingredient and the total, under the header row.
    expect(within(parts).getAllByRole('row')).toHaveLength(release.perPart.length + 2);
    expect(screen.getByTestId('task-open-packing-list')).toHaveAttribute(
      'href',
      `#/releases/${RELEASE}/packing`,
    );
    // The task's About names the release in words; its id is behind Details, whole.
    expect(screen.getByTestId('task-about')).toHaveTextContent('Open the packing list of this release');
    expect(screen.getByTestId('task-about').textContent).not.toContain(RELEASE);
    expect(idsIn(screen.getByTestId('task-about-ids'))).toEqual([`Release: ${RELEASE}`]);
    // Never the portal's Approve.
    expect(screen.queryByRole('button', { name: /Approve/ })).toBeNull();
  }, 60_000);

  it('marks packing started through the packing list’s own call, shows it being recorded, then done', async () => {
    const user = userEvent.setup();
    const held = gate();
    let armed = false;
    const { calls } = renderPage('#/tasks/101', {
      ...RELEASED,
      answerDelayMs: (path, method) => (armed && method === 'GET' && path === '/tasks/101' ? held.closed : 0),
    });
    const start = await screen.findByRole('button', { name: 'Mark packing started' }, { timeout: WAIT });
    armed = true;
    await user.click(start);
    await user.click(screen.getByRole('button', { name: 'Yes, mark packing started' }));
    await waitFor(() => expect(posts(calls, '/packing/start')).toHaveLength(1));
    // From the press: being recorded, with the time it was pressed, and the cancel off.
    const strip = await screen.findByTestId('task-recording', {}, { timeout: WAIT });
    expect(strip).toHaveTextContent(
      /^Mark packing started, pressed \d\d:\d\d [A-Z]+\. Supply Chain Orchestrator is recording Started on task 101\. Cancel release is off until it answers\.$/,
    );
    await waitFor(() => expect(screen.getByTestId('task-live')).toHaveFocus());
    expect(screen.queryByRole('button', { name: 'Cancel release' })).toBeNull();
    expect(screen.getByTestId('task-state')).toHaveTextContent('Being recorded');
    // Once the task has answered again: done, with the task's answer as the product holds it.
    held.open();
    const done = await screen.findByTestId('task-done', {}, { timeout: WAIT });
    expect(screen.getByTestId('task-done-line')).toHaveTextContent(
      /^Packing marked started \d\d:\d\d [A-Z]+\. Task 101 answered Started in Supply Chain Orchestrator\.$/,
    );
    expect(screen.queryByTestId('task-elsewhere')).toBeNull();
    expect(within(done).getByRole('link', { name: 'Open the packing list of this release' })).toHaveAttribute(
      'href',
      `#/releases/${RELEASE}/packing`,
    );
    expect(screen.getByTestId('task-state')).toHaveTextContent('Done');
    // Done, the release's id is still behind the About's Details, and in no sentence.
    expect(screen.getByTestId('task-done-line').textContent).not.toContain(RELEASE);
    expect(idsIn(screen.getByTestId('task-about-ids'))).toEqual([`Release: ${RELEASE}`]);
    expect(posts(calls, '/packing/start')).toHaveLength(1);
  }, 60_000);

  it("withdraws the task through the release's own cancel dialog", async () => {
    const user = userEvent.setup();
    const { calls } = renderPage('#/tasks/101', RELEASED);
    await user.click(await screen.findByRole('button', { name: 'Cancel release' }, { timeout: WAIT }));
    const dialog = await screen.findByRole('dialog', { name: 'Cancel this release' });
    expect(posts(calls, '/cancel')).toHaveLength(0);
    await user.click(within(dialog).getByRole('button', { name: 'Cancel release' }));
    await waitFor(() => expect(posts(calls, '/cancel')).toHaveLength(1));
    const ended = await screen.findByTestId('task-ended', {}, { timeout: WAIT });
    expect(ended).toHaveTextContent(
      new RegExp(
        `^The release was cancelled at \\d\\d:\\d\\d [A-Z]+\\. Task 101 answered Withdrawn in Supply Chain Orchestrator\\.`,
      ),
    );
    // The cancelled release's id is behind the ended strip's Details, whole, and not in its sentence.
    expect(within(ended).getByTestId('task-ended-line').textContent).not.toContain(RELEASE);
    expect(idsIn(within(ended).getByTestId('task-ended-ids'))).toEqual([`Release: ${RELEASE}`]);
    expect(screen.getByTestId('task-state')).toHaveTextContent('Withdrawn');
    expect(screen.queryByRole('button', { name: 'Mark packing started' })).toBeNull();
    expect(posts(calls, '/packing/start')).toHaveLength(0);
    // A cancelled release reserves nothing: its units are no longer called reserved.
    await waitFor(() =>
      expect(
        within(screen.getByTestId('task-release-figures'))
          .getAllByRole('term')
          .map((d) => d.textContent),
      ).toEqual(['Orders', 'Baskets', 'Units', 'Lots to pick from']),
    );
  }, 60_000);

  it('shows a task answered elsewhere while the form was open as done, with no press from here', async () => {
    const { api, calls } = renderPage('#/tasks/101', RELEASED);
    await screen.findByRole('button', { name: 'Mark packing started' }, { timeout: WAIT });
    api.setPacking(RELEASE, 'started', '101');
    const elsewhere = await screen.findByTestId('task-elsewhere', {}, { timeout: WAIT });
    expect(elsewhere).toHaveTextContent(
      'Answered elsewhere It was answered while this page was open; nothing was sent from here.',
    );
    expect(screen.getByTestId('task-done-line')).toHaveTextContent(/Task 101 answered Started/);
    expect(screen.queryByRole('button', { name: 'Mark packing started' })).toBeNull();
    expect(posts(calls, '/packing/start')).toHaveLength(0);
  }, 60_000);

  it("shows a start that failed in the operation's own words, with the actions back", async () => {
    const user = userEvent.setup();
    renderPage('#/tasks/101', { ...RELEASED, packingStartOutcome: 'failed' });
    await user.click(await screen.findByRole('button', { name: 'Mark packing started' }, { timeout: WAIT }));
    await user.click(screen.getByRole('button', { name: 'Yes, mark packing started' }));
    const refused = await screen.findByTestId('task-refused', {}, { timeout: WAIT });
    expect(refused).toHaveAttribute('role', 'alert');
    expect(refused.textContent).not.toBe('');
    expect(screen.getByRole('button', { name: 'Mark packing started' })).toBeEnabled();
    expect(screen.getByTestId('task-state')).toHaveTextContent('Waiting to start');
  }, 60_000);
});

describe('an inspection task', () => {
  it('shows its one button, Mark inspected, in place of a line saying it stays open in the product', async () => {
    const user = userEvent.setup();
    renderPage('#/tasks/83');
    await user.click(await screen.findByRole('radio', { name: 'A · Inspect' }, { timeout: WAIT }));
    await user.click(screen.getByRole('button', { name: 'Decide: inspect' }));
    await screen.findByTestId('task-done', {}, { timeout: WAIT });
    // The inspection task opens once the choice to inspect is recorded, which can come after its task reads answered.
    await waitFor(async () => expect((await listTasks()).items.map((t) => t.taskId)).toContain('90'), {
      timeout: WAIT,
    });
    window.location.hash = '#/tasks/90';
    const button = await screen.findByTestId('task-mark-inspected', {}, { timeout: WAIT });
    expect(button).toHaveTextContent('Mark inspected');
    expect(screen.queryByTestId('task-in-product')).toBeNull();
    expect(screen.getByTestId('task-eyebrow')).toHaveTextContent(
      'Inspection · task 90 in Supply Chain Orchestrator',
    );
    // Where it is routed: its own role, and no line that the record names nobody, since its form names contrast_sam.
    expect(screen.getByTestId('task-routed')).toHaveTextContent(
      /^Routed to: Warehouse manager \(ContrastInspectors\)\.$/,
    );
    expect(screen.getByTestId('task-around')).toHaveTextContent(/^Damp spell at /);
    expect(
      within(screen.getByTestId('task-view'))
        .getAllByRole('button')
        .map((b) => b.textContent),
    ).toEqual(['Mark inspected', 'The task as the product holds it']);
    await user.click(screen.getByTestId('task-fold-button'));
    expect(screen.getByTestId('task-actions')).toHaveTextContent('Done, Withdrawn');
  }, 60_000);
});

describe("the demo's shared view", () => {
  it('shows a decision task with its choices and no button, and says so once', async () => {
    renderPage('#/tasks/82', { workspace: 'shared' });
    const line = await screen.findByTestId('task-read-only', {}, { timeout: WAIT });
    expect(line).toHaveTextContent('Read only: workflow tasks are answered in your own demo workspace.');
    expect(screen.getAllByText(/workflow tasks are answered in your own demo workspace/)).toHaveLength(1);
    const choices = screen.getByTestId('task-read-only-choices');
    expect(within(choices).getByRole('heading', { name: 'The choices task 82 takes' })).toBeInTheDocument();
    expect(within(choices).queryAllByRole('button')).toEqual([]);
    expect(screen.getByTestId('task-routed')).toHaveTextContent(
      /^Routed to: Warehouse manager \(ContrastDecisions\)\.$/,
    );
    expect(
      within(screen.getByTestId('task-view'))
        .getAllByRole('button')
        .map((b) => b.textContent),
    ).toEqual(['The task as the product holds it']);
  }, 60_000);

  it('shows a packing task with no button, and says so once', async () => {
    renderPage('#/tasks/101', { workspace: 'shared', ...RELEASED });
    const line = await screen.findByTestId('task-read-only', {}, { timeout: WAIT });
    expect(line).toHaveTextContent('Read only: workflow tasks are answered in your own demo workspace.');
    expect(screen.getAllByText(/workflow tasks are answered in your own demo workspace/)).toHaveLength(1);
    expect(screen.queryByRole('button', { name: 'Mark packing started' })).toBeNull();
    expect(screen.queryByRole('button', { name: 'Cancel release' })).toBeNull();
  }, 60_000);
});

describe('the places that name a packing or inspection task', () => {
  it("link the released banner's packing task to the workflow view, in the same words", async () => {
    const user = userEvent.setup();
    renderPage('#/', RELEASED);
    await user.click(await screen.findByTestId('board-tab-released', {}, { timeout: WAIT }));
    const link = await screen.findByTestId(`released-task-${RELEASE}`, {}, { timeout: WAIT });
    expect(link).toHaveTextContent('Packing task 101');
    expect(link).toHaveAttribute('href', '#/tasks/101');
    expect(screen.getByTestId(`released-packing-${RELEASE}`)).toHaveTextContent(
      /^Packing task 101 is open in Supply Chain Orchestrator's worklist, for ContrastPacking\.$/,
    );
    await user.click(link);
    await screen.findByRole('button', { name: 'Mark packing started' }, { timeout: WAIT });
  }, 60_000);

  it("link the packing list's state line to the task", async () => {
    renderPage(`#/releases/${RELEASE}/packing`, RELEASED);
    const link = await screen.findByTestId('packing-task-link', {}, { timeout: WAIT });
    expect(link).toHaveTextContent('task 101');
    expect(link).toHaveAttribute('href', '#/tasks/101');
    expect(screen.getByTestId('packing-state')).toHaveTextContent('Released; packing task open (task 101)');
  }, 60_000);

  it("link the humidity alert's inspection task, once the workflow tasks name it, in the same words", async () => {
    const user = userEvent.setup();
    const { client } = renderPage('#/humidity');
    await user.click(await screen.findByRole('radio', { name: 'Inspect' }, { timeout: WAIT }));
    await user.click(screen.getByRole('button', { name: 'Decide: inspect' }));
    await screen.findByTestId('humidity-decision-task', {}, { timeout: WAIT });
    await waitFor(
      async () => {
        await client.invalidateQueries({ queryKey: ['tasks'] });
        expect(screen.getByTestId('humidity-inspection-task')).toHaveAttribute('href', '#/tasks/90');
      },
      { timeout: WAIT },
    );
    expect(screen.getByTestId('humidity-inspection-task')).toHaveTextContent('an inspection task');
    expect(screen.getByTestId('humidity-asked')).toHaveTextContent(
      "Saved on decision task 83, and an inspection task was sent to Supply Chain Orchestrator's worklist.",
    );
  }, 60_000);
});
