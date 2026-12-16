import { expect, test, type APIRequestContext } from '@playwright/test';

// "In Supply Chain Orchestrator now" after a decision, on a real start: a choice is pressed on the open decision task,
// as Sam would, and once the product has completed the task the window names its answer beside its letter, with the
// name of the choice the tasks route gives ("answered A (Ask the dock)"). It decides once, so it needs a start of its
// own where the shortage is not decided yet. Every word it expects is read from the instance's own routes.
const pagePath = process.env.CONTRAST_PAGE_PATH || '/contrast/';

interface Choice {
  letter: string;
  optionId: string;
  name: string;
}
interface Task {
  taskId: string;
  kind: string;
  state: string;
  open: boolean;
  role: string;
  answer: string | null;
  choices: Choice[] | null;
  readOnly: boolean;
}
interface TaskList {
  items: Task[];
  recent: Task[];
}

async function tasks(request: APIRequestContext): Promise<TaskList> {
  const answer = await request.get('api/v1/tasks');
  expect(answer.status(), 'the tasks route answers').toBe(200);
  return (await answer.json()) as TaskList;
}

test("names a decision task's answer beside its letter once the product has completed it", async ({
  page,
}, testInfo) => {
  test.skip(testInfo.project.name === 'phone', 'The test decides once; a second browser would meet it decided.');
  // The page's start, the issue's analysis, the decision (the server gives it at most 60 seconds) and the reads after it.
  test.setTimeout(300_000);
  await page.goto(pagePath);
  await expect(page.getByTestId('workflow-entry')).toBeVisible({ timeout: 60_000 });
  // The product opens a decision task on a shortage once its analysis has run on a fresh start.
  await expect
    .poll(async () => (await tasks(page.request)).items.some((t) => t.kind === 'shortage_decision' && !t.readOnly), {
      message: 'an open decision task on a shortage',
      timeout: 120_000,
    })
    .toBe(true);
  const decision = (await tasks(page.request)).items.find((t) => t.kind === 'shortage_decision' && !t.readOnly)!;
  const choice = (decision.choices ?? [])[0];
  expect(choice, 'a choice the decision task takes').toBeTruthy();

  await page.goto(`${pagePath}#/tasks/${encodeURIComponent(decision.taskId)}`);
  const group = page.getByRole('radiogroup', { name: `Choose one card, then Decide: it answers task ${decision.taskId}` });
  await group.getByRole('radio', { name: `${choice.letter} · ${choice.name}` }).check();
  await page.getByTestId('task-decide').click();
  await expect(page.getByTestId('task-done')).toBeVisible({ timeout: 120_000 });

  // The product's own record of the task: completed, answered with the letter.
  const held = await (await page.request.get('api/v1/product-held/tasks')).json();
  const record = held.tasks.items.find((t: Task) => t.taskId === decision.taskId);
  expect(record, "the task in the product's worklist").toBeTruthy();
  expect(record.answer, "the product's answer").toBe(choice.letter);

  await page.goto(pagePath);
  const line = page.getByTestId('product-held-open');
  await expect(line).toBeVisible({ timeout: 30_000 });
  await line.click();
  const window = page.getByTestId('product-held');
  const row = window.getByTestId(`product-held-task-${decision.taskId}`);
  const words = `${record.state} · role ${record.role} · answered ${choice.letter} (${choice.name})`;
  await expect(row).toContainText(words, { timeout: 30_000 });
  await expect(window.getByTestId(/product-held-.*-failure/)).toHaveCount(0);
});
