import { test, expect, type APIRequestContext, type Browser, type Page } from '@playwright/test';

// The workflow view, in a real browser against a running instance. "view": the header's Workflow entry with the count
// of open tasks the tasks route gives, the list of those tasks, and an open decision task drawn with one button per
// choice of its issue and never the portal's Approve; nothing is pressed. "decide": a choice pressed on the decision
// task, after which the shortage reads decided, the product's task reads Completed with that letter, and the task has
// left the list. "packing": on a fixture with a release, "Mark packing started" pressed on its packing task, after
// which the product's task reads Completed with Started, recorded on the packer's workflow user. "visitors": on the
// public demo, two visitors each see only their own workspace's tasks, and neither is offered the administrator's list.
// Each test reads what it expects from the instance's own routes, never from typed figures. In "view", a role with no
// open task says how its tasks come to exist.

const baseURL = process.env.CONTRAST_BASE_URL || `http://localhost:${process.env.CONTRAST_WEB_PORT || '8080'}/contrast/`;

interface Choice {
  letter: string;
  optionId: string;
  name: string;
}
interface Task {
  taskId: string;
  kind: 'shortage_decision' | 'humidity_decision' | 'packing' | 'inspection';
  title: string;
  subject: string;
  role: string;
  roleLabel: string;
  state: string;
  open: boolean;
  actions: string[];
  answer: string | null;
  userName: string | null;
  belongsTo: { type: string; episodeId?: string; decisionIssueId?: string; releaseId?: string };
  choices: Choice[] | null;
  readOnly: boolean;
}
interface TaskList {
  items: Task[];
  recent: Task[];
  context: { workspaceId: string };
}

// The line under a task's role names the workflow user the product records when Contrast's server answers it; each
// test that answers a task then reads that user on the product's task.
const ROUTED_DECISION_USER = 'contrast_sam';
const ROUTED_PACKING_USER = 'contrast_packer';
const routedDecision = (user: string) =>
  `No personal sign-in is needed. Contrast's server submits your choice as the workflow user ${user}.`;
const routedPacking = (user: string) =>
  `No personal sign-in is needed. Contrast's server records your answer as the workflow user ${user}.`;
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

async function demoMode(request: APIRequestContext): Promise<boolean> {
  const answer = await request.get('api/v1/health/ready');
  const body = await answer.json().catch(() => null);
  const mode = body?.checks?.find((c: { id: string }) => c.id === 'mode')?.mode;
  return mode?.demo === true;
}

// The header's entry: the word, and the count of open tasks, drawn only when there is one. The product may open a task
// at any moment (a humidity decision after a shortage's), and the header follows the tasks route on its own poll, so
// the route and the header are read together until they agree.
async function expectWorkflowCount(page: Page) {
  const entry = page.getByTestId('workflow-entry');
  await expect(entry).toBeVisible({ timeout: 30_000 });
  // The count, with the words a screen reader is given after it.
  // The count is of the open tasks answered on this page: a read-only copy is not one.
  const words = (n: number) => (n === 0 ? '' : `${n} to answer`);
  await expect
    .poll(
      async () => {
        const n = (await tasks(page.request)).items.filter((t) => !t.readOnly).length;
        const count = entry.getByTestId('workflow-count');
        const shown = (await count.count()) ? ((await count.textContent()) ?? '') : '';
        return shown === words(n);
      },
      { message: "the header's count is the tasks route's", timeout: 60_000 },
    )
    .toBe(true);
  // What a person reads under the pointer and a screen reader is given with the entry: what the count holds, each
  // decision by what it is about ("1 task waits for a decision: candy canes."), the rest by kind with the role each is
  // routed to; a read-only copy is neither counted nor named. The entry's name holds the same words while it counts.
  const whose = (items: TaskList['items']) => {
    const mine = items.filter((t) => !t.readOnly);
    const waits = (n: number, one: string, many: string) => `${n} ${n === 1 ? `${one} waits` : `${many} wait`}`;
    const lines: string[] = [];
    const decisions = mine.filter((t) => t.kind === 'shortage_decision' || t.kind === 'humidity_decision');
    const about = [
      ...new Set(
        decisions.map((t) => {
          if (t.kind === 'humidity_decision') return 'the damp spell';
          const short = /^(.+?) short:/.exec(t.title)?.[1];
          if (short) return /^[A-Z][^A-Z]/.test(short) ? short[0]!.toLowerCase() + short.slice(1) : short;
          return /^Shortage of (.+)$/.exec(t.title)?.[1] ?? t.title;
        }),
      ),
    ];
    const listed = about.length <= 1 ? (about[0] ?? '') : `${about.slice(0, -1).join(', ')} and ${about[about.length - 1]}`;
    if (decisions.length) lines.push(`${waits(decisions.length, 'task', 'tasks')} for a decision: ${listed}.`);
    for (const [kind, one, many] of [
      ['packing', 'packing task', 'packing tasks'],
      ['inspection', 'inspection', 'inspections'],
    ] as const) {
      const of = mine.filter((t) => t.kind === kind);
      for (const role of [...new Set(of.map((t) => t.roleLabel))])
        lines.push(`${waits(of.filter((t) => t.roleLabel === role).length, one, many)} for the ${role.toLowerCase()}.`);
    }
    if (!lines.length) lines.push('Nothing to answer on this page.');
    return lines.join(' ');
  };
  // The entry's name says its count once: the word, then what the count holds, with the whole count first where tasks
  // of several kinds wait, so the name holds the entry's visible "Workflow 2".
  const named = (mine: TaskList['items']) => {
    const what = whose(mine);
    return what.startsWith(`${mine.length} `)
      ? `Workflow: ${what}`
      : `Workflow: ${mine.length} ${mine.length === 1 ? 'task waits' : 'tasks wait'} in all. ${what}`;
  };
  await expect
    .poll(
      async () => {
        const mine = (await tasks(page.request)).items.filter((t) => !t.readOnly);
        return (await entry.getAttribute('aria-label')) === (mine.length ? named(mine) : null);
      },
      { message: "the header entry's name says what its count holds", timeout: 60_000 },
    )
    .toBe(true);
  await expect
    .poll(
      async () => {
        const said = await entry.evaluate((el) =>
          (el.getAttribute('aria-describedby') ?? '')
            .split(' ')
            .map((id) => document.getElementById(id)?.textContent ?? '')
            .join(' '),
        );
        return said.startsWith(`${whose((await tasks(page.request)).items)} Contrast's page of the workflow tasks`);
      },
      { message: "the header entry's words say what its count holds", timeout: 60_000 },
    )
    .toBe(true);
}

// The product opens a decision task on a shortage once its analysis has run on a fresh start; wait for one.
async function expectOpenDecision(request: APIRequestContext) {
  await expect
    .poll(async () => (await tasks(request)).items.some((t) => t.kind === 'shortage_decision' && !t.readOnly), {
      message: 'an open decision task on a shortage',
      timeout: 120_000,
    })
    .toBe(true);
}

// The page starts its workspace on the board; the view is then opened by its address.
async function openPage(page: Page, hash: string) {
  await page.goto('./');
  await expect(page.getByTestId('workflow-entry')).toBeVisible({ timeout: 60_000 });
  await page.goto(`./${hash}`);
}

test('view', async ({ page }, testInfo) => {
  test.skip(testInfo.project.name === 'phone', 'The view is checked at desktop width.');
  test.setTimeout(240_000);
  await openPage(page, '#/tasks');
  // Every fixture this test runs on has a shortage awaiting its decision: the view is checked with its decision task.
  await expectOpenDecision(page.request);
  await expectWorkflowCount(page);
  // The count names the decision it holds, and the page's first line says the same, so the badge never reads as the
  // result of the reader's last press.
  await expect(page.getByTestId('workflow-entry')).toHaveAttribute(
    'aria-label',
    /^Workflow: \d+ tasks? waits?( in all\. \d+ tasks? waits?)? for a decision: candy canes/,
  );
  await expect(page.getByTestId('tasks-waiting-for-you')).toHaveText(/^\d+ tasks? waits? for a decision: candy canes/);
  await page.screenshot({ path: testInfo.outputPath('tasks-view.png') });
  await expect(page.getByTestId('tasks-heading')).toHaveText('Workflow tasks', { timeout: 30_000 });
  // One row per open task, in the route's order, read together with the route until the page's poll has caught up,
  // each with the role it is routed to beside the product's role name.
  const rows = page.getByTestId('tasks-open').locator(':scope > li');
  await expect
    .poll(
      async () => {
        const ids = (await tasks(page.request)).items.map((t) => `task-row-${t.taskId}`);
        const shown = await rows.evaluateAll((els) => els.map((e) => e.getAttribute('data-testid')));
        return JSON.stringify(shown) === JSON.stringify(ids);
      },
      { message: "one row per open task, in the tasks route's order", timeout: 60_000 },
    )
    .toBe(true);
  const list = await tasks(page.request);
  for (const t of list.items) {
    await expect(page.getByTestId(`task-row-${t.taskId}`).getByTestId('task-routed')).toHaveText(
      `Routed to: ${t.roleLabel} (${t.role})`,
    );
  }

  // A role with no open task says how its tasks come to exist: on a start with no release, the packer's.
  if (!list.items.some((t) => t.roleLabel === 'Packer')) {
    const filter = page.getByRole('radiogroup', { name: 'Show the open tasks routed to' });
    await filter.getByText('Packer · 0', { exact: true }).click();
    await expect(page.getByTestId('tasks-empty')).toHaveText('No open task is routed to the packer.');
    await expect(page.getByTestId('tasks-empty-how')).toHaveText('Packing tasks appear here after you release orders.');
    await expect(page.getByTestId('tasks-empty-shortage')).toHaveCount(0);
    await page.screenshot({ path: testInfo.outputPath('tasks-packer-empty.png') });
    await filter.getByText(/^All · \d+ open$/).click();
  }
  // An open decision task on a shortage, opened: one card per choice of its issue, by letter, chosen before the one
  // Decide button under them, and never Approve.
  const decision = list.items.find((t) => t.kind === 'shortage_decision' && !t.readOnly);
  expect(decision, 'an open decision task on a shortage').toBeTruthy();
  await page.getByTestId(`task-row-${decision!.taskId}`).getByTestId('task-open').click();
  await expect(page.getByTestId('task-heading')).toHaveText(decision!.title, { timeout: 30_000 });
  await expect(page.getByTestId('task-routed')).toHaveText(
    `Routed to: ${decision!.roleLabel} (${decision!.role}). ${routedDecision(ROUTED_DECISION_USER)}`,
  );
  const group = page.getByRole('radiogroup', { name: `Choose one card, then Decide: it answers task ${decision!.taskId}` });
  await expect(group).toBeVisible({ timeout: 60_000 });
  for (const c of decision!.choices ?? []) await expect(group.getByRole('radio', { name: `${c.letter} · ${c.name}` })).toBeVisible();
  await expect(page.getByTestId('task-decide')).toBeDisabled();
  await expect(page.getByRole('button', { name: /Approve/ })).toHaveCount(0);
});

test('decide', async ({ page }, testInfo) => {
  test.skip(testInfo.project.name === 'phone', 'The test decides once; a second browser would meet it decided.');
  // The page's start, the decision (the server gives it at most 60 seconds) and the reads after it.
  test.setTimeout(300_000);
  await openPage(page, '#/tasks');
  await expectOpenDecision(page.request);
  const before = await tasks(page.request);
  const decision = before.items.find((t) => t.kind === 'shortage_decision' && !t.readOnly);
  expect(decision, 'an open decision task on a shortage').toBeTruthy();
  const choice = (decision!.choices ?? [])[0];
  expect(choice, 'a choice the decision task takes').toBeTruthy();
  await expectWorkflowCount(page);

  await page.goto(`./#/tasks/${encodeURIComponent(decision!.taskId)}`);
  const group = page.getByRole('radiogroup', { name: `Choose one card, then Decide: it answers task ${decision!.taskId}` });
  // Choosing a card decides nothing: the one Decide button under the cards, with the same two sentences as the
  // shortage view's, decides.
  await group.getByRole('radio', { name: `${choice.letter} · ${choice.name}` }).check();
  expect((await tasks(page.request)).items.map((t) => t.taskId), 'a card chosen answers nothing').toContain(decision!.taskId);
  await expect(page.getByTestId('task-decide-note')).toContainText('This records your choice in Supply Chain Orchestrator. Contrast contacts nobody');
  await expect(page.getByTestId('task-decide-note')).toContainText('A decision cannot be taken back.');
  await page.getByTestId('task-decide').click();
  // Being recorded, then done once the product has answered the task.
  const done = page.getByTestId('task-done');
  await expect(done).toBeVisible({ timeout: 120_000 });
  await expect(page.getByTestId('task-done-line')).toContainText(
    `Task ${decision!.taskId} answered ${choice.letter} in Supply Chain Orchestrator.`,
  );
  // The cards stay, greyed, with the chosen one labelled.
  await expect(page.getByTestId(`task-choice-${choice.letter}`).getByTestId('task-your-decision')).toHaveText(/^Your decision, \d\d:\d\d \S+$/);

  // The product's task reads Completed with the letter; the shortage reads the choice decided.
  const after = await task(page.request, decision!.taskId);
  expect(after.open, 'the task is no longer open').toBe(false);
  expect(after.state, "the product's own status").toBe('Completed');
  expect(after.answer, "the product's answer").toBe(choice.letter);
  expect(after.userName, 'the workflow user the product records, as the line under the role names it').toBe(
    ROUTED_DECISION_USER,
  );
  const shortage = await page.request.get(`api/v1/shortages/${encodeURIComponent(decision!.belongsTo.episodeId ?? '')}`);
  expect(shortage.status(), 'the shortage route answers').toBe(200);
  const issue = (await shortage.json()).shortage.decisionIssue;
  expect(issue.state, 'the decision').toBe('decided');
  expect(issue.chosen.optionId, 'the choice').toBe(choice.optionId);
  // The product's issue id is not in the line: it is behind "Details" under it, unchanged.
  if (issue.productIssueUid) {
    await expect(page.getByTestId('task-done-line')).not.toContainText(issue.productIssueUid.slice(0, 8));
    await expect(page.getByTestId('task-done-ids').locator('li')).toHaveText([`Issue ${issue.productIssueUid}, closed in Supply Chain Orchestrator`], { timeout: 30_000 });
  }
  await expectWorkflowCount(page);
  expect((await tasks(page.request)).items.map((t) => t.taskId), 'the decided task is no longer open').not.toContain(
    decision!.taskId,
  );
});

test('packing', async ({ page }, testInfo) => {
  test.skip(testInfo.project.name === 'phone', 'The test starts packing once; a second browser would meet it started.');
  test.setTimeout(300_000);
  await openPage(page, '#/tasks');
  const before = await tasks(page.request);
  const packing = before.items.find((t) => t.kind === 'packing' && !t.readOnly);
  expect(packing, 'an open packing task: a release whose packing has not started').toBeTruthy();
  expect(packing!.actions, "the task's own actions").toEqual(['Started', 'Withdrawn']);

  await page.goto(`./#/tasks/${encodeURIComponent(packing!.taskId)}`);
  const group = page.getByRole('group', { name: `The task's own actions: each button answers task ${packing!.taskId}` });
  await expect(group.getByRole('button')).toHaveText(['Mark packing started', 'Cancel release'], { timeout: 60_000 });
  await expect(page.getByTestId('task-routed')).toHaveText(
    `Routed to: Packer (ContrastPacking). ${routedPacking(ROUTED_PACKING_USER)}`,
  );
  // The task's About names the release in words; its id is behind "Details" under it, unchanged.
  const releaseId = packing!.belongsTo.releaseId ?? '';
  await expect(page.getByTestId('task-about')).toHaveText('Open the packing list of this release');
  await expect(page.getByTestId('task-about-ids').locator('li')).toHaveText([`Release: ${releaseId}`]);
  // It asks once before it acts: "Not yet" sends nothing; "Yes" sends the start.
  await group.getByRole('button', { name: 'Mark packing started' }).click();
  await page.getByTestId('task-start-not-yet').click();
  expect((await task(page.request, packing!.taskId)).open, 'nothing was sent').toBe(true);
  await group.getByRole('button', { name: 'Mark packing started' }).click();
  await page.getByTestId('task-start-yes').click();
  await expect(page.getByTestId('task-done')).toBeVisible({ timeout: 180_000 });
  await expect(page.getByTestId('task-done-line')).toHaveText(
    new RegExp(`^Packing marked started \\d\\d:\\d\\d \\S+\\. ${escape(`Task ${packing!.taskId} answered Started in Supply Chain Orchestrator.`)}$`),
  );

  // The product records the packer's workflow user on the task; the release reads packing started.
  const after = await task(page.request, packing!.taskId);
  expect(after.answer, "the product's answer").toBe('Started');
  expect(after.userName, 'the workflow user the product records, as the line under the role names it').toBe(
    ROUTED_PACKING_USER,
  );
  const release = await page.request.get(`api/v1/releases/${encodeURIComponent(packing!.belongsTo.releaseId ?? '')}`);
  expect(release.status(), 'the release route answers').toBe(200);
  expect((await release.json()).release.packingStartedAt, 'packing started').not.toBeNull();
  await expectWorkflowCount(page);
});

// The public demo's edge writes each visitor's address itself; a demo start without it reads it from this header.
async function visitor(browser: Browser, n: number) {
  const context = await browser.newContext({
    baseURL,
    viewport: { width: 1280, height: 800 },
    extraHTTPHeaders: { 'X-Forwarded-For': `198.51.100.${90 + n}` },
  });
  const page = await context.newPage();
  await openPage(page, '#/tasks');
  // The page makes the visitor's workspace with its first request; the route answers once that request has.
  await expect
    .poll(async () => (await page.request.get('api/v1/workspace')).status(), {
      message: 'the workspace route answers',
      timeout: 60_000,
    })
    .toBe(200);
  const workspace = await page.request.get('api/v1/workspace');
  const workspaceId: string = (await workspace.json()).context.workspaceId;
  return { context, page, workspaceId };
}

test('visitors', async ({ browser, request }, testInfo) => {
  test.skip(testInfo.project.name === 'phone', 'Two browsers at desktop width.');
  test.setTimeout(300_000);
  test.skip(!(await demoMode(request)), "Two visitors need demo mode's visitor workspaces; this start is a local install.");
  const first = await visitor(browser, 1);
  const second = await visitor(browser, 2);
  try {
    expect(first.workspaceId, 'each visitor has a workspace of its own').not.toBe(second.workspaceId);
    for (const v of [first, second]) {
      const list = await tasks(v.page.request);
      expect(list.context.workspaceId, "the tasks of the visitor's own workspace").toBe(v.workspaceId);
      // Every task listed is the visitor's own, by the key that ends its subject as the product holds it.
      for (const t of [...list.items, ...list.recent]) {
        const key = /^.+ \[([^\]]+)\]$/.exec(t.subject)?.[1] ?? '';
        expect(
          key.startsWith(`${v.workspaceId}/`) || key.startsWith(`Contrast packing ${v.workspaceId}/`),
          `task ${t.taskId} belongs to ${v.workspaceId}: ${t.subject}`,
        ).toBe(true);
      }
      await expect(v.page.getByTestId('tasks-heading')).toHaveText('Workflow tasks', { timeout: 30_000 });
      // The product's administrator list is never offered on the demo.
      await expect(v.page.getByTestId('tasks-admin-list')).toHaveCount(0);
      await expectWorkflowCount(v.page);
    }
  } finally {
    await first.context.close();
    await second.context.close();
  }
});
