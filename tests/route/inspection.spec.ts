import { test, expect, type APIRequestContext, type Page } from '@playwright/test';
import { randomUUID } from 'node:crypto';

// The inspection task answered on its own page, in a real browser against a running instance of one's own. "inspected":
// the damp spell's decision chosen inspect through its route (unless it is chosen already), then the inspection task's
// page shows the one button "Mark inspected" with what a press records, and the decision task it follows reads
// answered by the workflow user contrast_sam. Pressed, the page says the product is recording Done, then that the task
// is done, and the product's task reads Completed with Done and contrast_sam, as the page's facts say. Every figure is
// read from the instance's own routes, never typed.

interface Task {
  taskId: string;
  kind: 'shortage_decision' | 'humidity_decision' | 'packing' | 'inspection';
  role: string;
  roleLabel: string;
  state: string;
  open: boolean;
  actions: string[];
  answer: string | null;
  userName: string | null;
  belongsTo: { type: string; decisionIssueId?: string };
  readOnly: boolean;
}
interface TaskList {
  items: Task[];
  recent: Task[];
}
interface HumidityDecision {
  decisionIssueId: string;
  state: string;
  chosen: { optionId: string } | null;
}

const escape = (s: string) => s.replace(/[.*+?^${}()|[\]\\]/g, '\\$&');

async function tasks(request: APIRequestContext): Promise<TaskList> {
  const answer = await request.get('api/v1/tasks');
  expect(answer.status(), 'the tasks route answers').toBe(200);
  return (await answer.json()) as TaskList;
}

async function task(request: APIRequestContext, taskId: string): Promise<Task> {
  const answer = await request.get(`api/v1/tasks/${encodeURIComponent(taskId)}`);
  expect(answer.status(), `the task route answers for task ${taskId}`).toBe(200);
  return ((await answer.json()) as { task: Task }).task;
}

async function humidityDecision(request: APIRequestContext): Promise<HumidityDecision | null> {
  const answer = await request.get('api/v1/weather/status');
  expect(answer.status(), 'the weather status answers').toBe(200);
  return ((await answer.json()) as { humidityDecision: HumidityDecision | null }).humidityDecision;
}

async function demoMode(request: APIRequestContext): Promise<boolean> {
  const answer = await request.get('api/v1/health/ready');
  const body = await answer.json().catch(() => null);
  const mode = body?.checks?.find((c: { id: string }) => c.id === 'mode')?.mode;
  return mode?.demo === true;
}

// The page starts its workspace on the board; the task is then opened by its address.
async function openTask(page: Page, taskId: string) {
  await page.goto('./');
  await expect(page.getByTestId('workflow-entry')).toBeVisible({ timeout: 60_000 });
  await page.goto(`./#/tasks/${encodeURIComponent(taskId)}`);
}

test('inspected', async ({ page }, testInfo) => {
  test.skip(testInfo.project.name === 'phone', 'The test answers the task once; a second browser would meet it answered.');
  test.skip(await demoMode(page.request), "On the demo the inspection belongs to the installation; this needs a start of one's own.");
  // The damp spell's decision (its analysis and the product's minute), the inspection task's sending and the answer.
  test.setTimeout(420_000);
  const request = page.request;

  // The damp spell's decision awaits its choice on a fresh start; it is chosen inspect, as the humidity alert does.
  let decision: HumidityDecision | null = null;
  await expect
    .poll(
      async () => {
        decision = await humidityDecision(request);
        return decision?.state === 'awaiting_decision' || decision?.chosen?.optionId === 'inspect';
      },
      { message: 'the damp spell awaits its choice, or is chosen inspect', timeout: 180_000 },
    )
    .toBe(true);
  const id = decision!.decisionIssueId;
  if (decision!.state === 'awaiting_decision') {
    const chosen = await request.post(`api/v1/weather/decisions/${encodeURIComponent(id)}/decide`, {
      headers: { 'X-Contrast-Request': '1', 'Idempotency-Key': randomUUID() },
      data: { optionId: 'inspect' },
    });
    expect(chosen.status(), 'the choice inspect is accepted').toBe(202);
  }

  // The inspection task is sent once the decision is recorded: open, in its own role, answerable from the page.
  let inspection: Task | undefined;
  await expect
    .poll(
      async () => {
        inspection = (await tasks(request)).items.find(
          (t) => t.kind === 'inspection' && t.belongsTo.decisionIssueId === id,
        );
        return !!inspection;
      },
      { message: 'the inspection task of the damp spell is open', timeout: 180_000 },
    )
    .toBe(true);
  expect(inspection!.role, 'its own role').toBe('ContrastInspectors');
  expect(inspection!.actions, 'its own two actions').toEqual(['Done', 'Withdrawn']);
  expect(inspection!.readOnly, 'answerable from the page').toBe(false);

  // The decision task it follows: answered A by the workflow user Contrast answers for.
  const decided = (await tasks(request)).recent.find(
    (t) => t.kind === 'humidity_decision' && t.belongsTo.decisionIssueId === id,
  );
  expect(decided, "the damp spell's decision task is among those answered lately").toBeTruthy();
  expect(`${decided!.answer} ${decided!.userName}`, 'answered A by contrast_sam').toBe('A contrast_sam');
  await openTask(page, decided!.taskId);
  await expect(page.getByTestId('task-facts')).toContainText(`the workflow user contrast_sam`, { timeout: 60_000 });

  const n = inspection!.taskId;
  await page.goto(`./#/tasks/${encodeURIComponent(n)}`);
  await expect(page.getByTestId('task-routed')).toHaveText(
    `Routed to: ${inspection!.roleLabel} (ContrastInspectors).`,
    { timeout: 60_000 },
  );
  const section = page.getByRole('region', { name: `Answer task ${n} once the stock is inspected` });
  await expect(section).toBeVisible();
  const button = section.getByRole('button', { name: 'Mark inspected' });
  await expect(button).toBeEnabled();
  await expect(page.getByTestId('task-action-Done')).toContainText(
    `Records Done on task ${n} in Supply Chain Orchestrator, as the workflow user contrast_sam. It cannot be taken back.`,
  );
  await expect(page.getByTestId('task-inbox-line')).toHaveText(
    "It can also be answered in Supply Chain Orchestrator's own Workflow inbox.",
  );
  expect((await task(request, n)).open, 'looking answers nothing').toBe(true);

  await button.click();
  await expect(page.getByTestId('task-done')).toBeVisible({ timeout: 120_000 });
  await expect(page.getByTestId('task-done-line')).toHaveText(
    new RegExp(`^Marked inspected \\d\\d:\\d\\d \\S+\\. ${escape(`Task ${n} answered Done in Supply Chain Orchestrator.`)}$`),
  );
  await expect(page.getByTestId('task-answer')).toHaveText('Done');
  await expect(page.getByTestId('task-facts')).toContainText('the workflow user contrast_sam');

  const after = await task(request, n);
  expect(`${after.open} ${after.state} ${after.answer} ${after.userName}`, "the product's record of the task").toBe(
    'false Completed Done contrast_sam',
  );
  await expect(page.getByRole('button', { name: 'Mark inspected' })).toHaveCount(0);
});
