// An inspection task's form at #/tasks/<id> on the development data: after the choice to inspect, the task's one button,
// "Mark inspected", with what a press records and the product's own way to answer it; pressed, the task answered Done
// by the workflow user contrast_sam, as the product's facts then say; and a task answered elsewhere while its page is
// open.
import { screen, waitFor, within } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { afterEach, describe, expect, it, vi } from 'vitest';
import { listTasks, markInspected, newAction } from '@/api/client';
import { renderPage } from '@/test/app';

afterEach(() => {
  window.location.hash = '';
  localStorage.clear();
  vi.unstubAllGlobals();
});

const WAIT = 20_000;
const INSPECTION = '90';
const ROUTED = 'Routed to: Warehouse manager (ContrastInspectors).';

/** The damp spell's decision chosen inspect on its task's page, then the inspection task's page opened. */
async function openInspection() {
  const user = userEvent.setup();
  renderPage('#/tasks/83');
  await user.click(await screen.findByRole('radio', { name: 'A · Inspect' }, { timeout: WAIT }));
  await user.click(screen.getByRole('button', { name: 'Decide: inspect' }));
  await screen.findByTestId('task-done', {}, { timeout: WAIT });
  // The inspection task opens once the choice to inspect is recorded, which can come after its task reads answered.
  await waitFor(async () => expect((await listTasks()).items.map((t) => t.taskId)).toContain(INSPECTION), {
    timeout: WAIT,
  });
  window.location.hash = `#/tasks/${INSPECTION}`;
  return user;
}

describe("an inspection task's form", () => {
  it('offers Mark inspected, which answers the task Done as contrast_sam', async () => {
    const user = await openInspection();
    const section = await screen.findByRole(
      'region',
      { name: `Answer task ${INSPECTION} once the stock is inspected` },
      { timeout: WAIT },
    );
    expect(
      within(section)
        .getAllByRole('button')
        .map((b) => b.textContent),
    ).toEqual(['Mark inspected']);
    expect(screen.getByTestId('task-action-Done')).toHaveTextContent(
      `Records Done on task ${INSPECTION} in Supply Chain Orchestrator, as the workflow user contrast_sam. It cannot be taken back.`,
    );
    expect(screen.getByTestId('task-inbox-line')).toHaveTextContent(
      "It can also be answered in Supply Chain Orchestrator's own Workflow inbox.",
    );
    expect(screen.getByTestId('task-routed').textContent).toBe(ROUTED);
    expect(screen.getByTestId('task-around')).toHaveTextContent(/^Damp spell at /);
    expect(screen.queryByTestId('task-in-product')).toBeNull();

    await user.click(within(section).getByRole('button', { name: 'Mark inspected' }));
    const line = await screen.findByTestId('task-done-line', {}, { timeout: WAIT });
    expect(line.textContent).toMatch(
      new RegExp(
        `^Marked inspected \\d\\d:\\d\\d \\S+\\. Task ${INSPECTION} answered Done in Supply Chain Orchestrator\\.$`,
      ),
    );
    expect(screen.getByTestId('task-answer')).toHaveTextContent('Done');
    expect(screen.getByTestId('task-facts')).toHaveTextContent('the workflow user contrast_sam');
    expect(screen.queryByRole('button', { name: 'Mark inspected' })).toBeNull();
    expect(screen.queryByTestId('task-elsewhere')).toBeNull();
    const answered = (await listTasks()).recent.find((t) => t.taskId === INSPECTION);
    expect(answered).toMatchObject({
      open: false,
      state: 'Completed',
      answer: 'Done',
      userName: 'contrast_sam',
    });
  }, 60_000);

  it('says a task answered elsewhere while its page is open', async () => {
    await openInspection();
    await screen.findByRole('button', { name: 'Mark inspected' }, { timeout: WAIT });
    await markInspected(INSPECTION, newAction());
    const done = await screen.findByTestId('task-done', {}, { timeout: WAIT });
    expect(within(done).getByTestId('task-elsewhere')).toBeInTheDocument();
    expect(screen.queryByRole('button', { name: 'Mark inspected' })).toBeNull();
  }, 60_000);

  it("names no press of the page's own for a task answered by another workflow user", async () => {
    await openInspection();
    await screen.findByRole('button', { name: 'Mark inspected' }, { timeout: WAIT });
    // The product's own Workflow inbox records whoever signs in there: the task's reads give that user.
    const handle = globalThis.fetch;
    vi.stubGlobal('fetch', async (input: RequestInfo | URL, init?: RequestInit) => {
      const answer = await handle(input, init);
      const url = typeof input === 'string' || input instanceof URL ? String(input) : input.url;
      if (!url.includes('/tasks')) return answer;
      const text = (await answer.text()).replaceAll('"userName":"contrast_sam"', '"userName":"SuperUser"');
      return new Response(text, { status: answer.status, headers: answer.headers });
    });
    await markInspected(INSPECTION, newAction());
    const done = await screen.findByTestId('task-done', {}, { timeout: WAIT });
    expect(within(done).getByTestId('task-done-line').textContent).toBe(
      `Task ${INSPECTION} answered Done in Supply Chain Orchestrator.`,
    );
    expect(screen.getByTestId('task-facts')).toHaveTextContent('the workflow user SuperUser');
  }, 60_000);
});
