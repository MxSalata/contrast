import { randomUUID } from 'node:crypto';
import { expect, test, type APIRequestContext, type Response } from '@playwright/test';
import { candyCanesEpisode } from './shortages';

// The line beside an issue the page also shows: the mark, or the two different states with the time each was read.
const ISSUE_AGREEMENT =
  /^(Agrees with this page|Not the same as this page: this page (open, read \d\d:\d\d:\d\d; Supply Chain Orchestrator closed|closed, read \d\d:\d\d:\d\d; Supply Chain Orchestrator open), read \d\d:\d\d:\d\d\.)$/;

// The options' heading once the product has analysed the issue: its issue analysis keeps them.
const OPTIONS_IN_PRODUCT = "Options the rules produce, kept in Supply Chain Orchestrator's issue analysis";

// "In Supply Chain Orchestrator now", on a real start: the quiet line under the contest's tasks keeps the highlighted
// order whole on the first screen; nothing is read from the product until it is opened; then each group shows what
// the product's own route answers, under the product's call or table it was read from; and it closes back to its line.
const pagePath = process.env.CONTRAST_PAGE_PATH || '/contrast/';

test('keeps the highlighted order whole on the first screen with the line under the contest tasks', async ({
  browser,
  baseURL,
}, testInfo) => {
  test.skip(testInfo.project.name === 'phone', 'The first screen is checked at desktop widths.');
  test.setTimeout(120_000);
  for (const [width, height] of [
    [1280, 800],
    [1366, 768],
    [1536, 864],
  ]) {
    const context = await browser.newContext({ baseURL, viewport: { width, height } });
    const page = await context.newPage();
    const workspace = await (await page.request.get('api/v1/workspace')).json();
    await page.goto(pagePath);
    const row = page.locator(`tr[data-order-id="${workspace.startOrderId}"]`);
    await expect(row.getByRole('button', { name: 'Why not?' })).toBeVisible({ timeout: 30_000 });
    const line = page.getByTestId('product-held-open');
    await expect(line).toBeVisible();
    expect(await line.evaluate((el) => !!el.closest('.app-tasks-cell'))).toBe(true);
    const box = await row.boundingBox();
    expect(
      !!box && box.y >= 0 && box.y + box.height <= height && box.x + box.width <= width,
      `the highlighted order's row whole at ${width} by ${height}`,
    ).toBe(true);
    await context.close();
  }
});

test("shows each group as the product's own route answers it, read only when opened", async ({ page }) => {
  test.setTimeout(120_000);
  const asked: string[] = [];
  page.on('request', (r) => {
    if (r.url().includes('/product-held/')) asked.push(`${r.method()} ${new URL(r.url()).pathname}`);
  });
  // The page's own latest answer of each list it compares, so that each agreement line is checked against what the
  // page itself read and drew, not against a later read of the test's own.
  const pageRead = new Map<string, ReturnType<Response['json']>>();
  page.on('response', (r) => {
    const url = new URL(r.url());
    const route = url.pathname.match(/\/api\/v1\/(shortages|tasks|product-held\/(?:kpis|tasks))$/)?.[1];
    if (route && !url.search && r.ok() && r.request().method() === 'GET')
      pageRead.set(route, r.json().catch(() => undefined));
  });
  const readByPage = async (route: string) => {
    const body = await pageRead.get(route);
    expect(body, `the page's own read of ${route}`).toBeTruthy();
    return body;
  };
  await page.goto(pagePath);
  const line = page.getByTestId('product-held-open');
  await expect(line).toBeVisible({ timeout: 30_000 });
  await page.waitForTimeout(1_000);
  expect(asked, 'nothing read before the window opens').toEqual([]);
  await line.click();
  const window = page.getByTestId('product-held');
  await expect(window.getByTestId('product-held-kpis-rows')).toBeVisible({ timeout: 30_000 });
  for (const group of ['kpis', 'issues', 'tasks', 'lots']) {
    const answer = await (await page.request.get(`api/v1/product-held/${group}`)).json();
    expect(answer.failure, `${group} read`).toBeNull();
    const source = window.getByTestId(`product-held-${group}-source`);
    await expect(source).toContainText(`Read from ${answer.readFrom.join(', ')}.`);
    if (group === 'kpis') {
      const onTime = answer.kpis.items.find((k: { name: string }) => k.name === 'ContrastSupplierOnTimeCommitted');
      const counts = `${onTime.rawValue.toLocaleString('en-GB')} of ${onTime.baseValue.toLocaleString('en-GB')}`;
      await expect(window.getByTestId('product-held-kpis-rows')).toContainText(
        `ContrastSupplierOnTimeCommitted${counts} deliveries on time by the promised date`,
      );
      // Whose figures they are, under the heading: the installation's, while the issues and tasks are the workspace's.
      await expect(window.getByTestId('product-held-kpis-whose')).toHaveText(
        "The installation's own figures, the same in every workspace; the issues and tasks below are this workspace's.",
      );
      // Beside the two KPIs the page also counts, the mark where the page's count of the shortages it shows is the
      // same figure, and both figures with their times where it is not; no mark beside the others. Both sides are the
      // page's own latest reads, checked again until the window has drawn them.
      type Kpi = { name: string; read: boolean; rawValue: number | null; value: number | null };
      await expect(async () => {
        const shortages = await readByPage('shortages');
        const kpis = await readByPage('product-held/kpis');
        const counted: Record<string, number> = {
          ContrastPartsShort: shortages.items.filter((s: { state: string }) => s.state !== 'resolved').length,
          ContrastDecisionRequired: shortages.items.filter((s: { decisionRequired: boolean }) => s.decisionRequired)
            .length,
        };
        for (const k of kpis.kpis.items as Kpi[]) {
          const line = window
            .getByTestId('product-held-kpis-rows')
            .locator('li')
            .filter({ has: page.locator('code', { hasText: new RegExp(`^${k.name}$`) }) })
            .getByTestId('product-held-agreement');
          const product = k.rawValue ?? k.value;
          if (!(k.name in counted) || !k.read || product === null || shortages.page.nextCursor !== null)
            expect(await line.allTextContents(), `no line beside ${k.name}`).toEqual([]);
          else if (product === counted[k.name])
            expect(await line.allTextContents(), k.name).toEqual(['Agrees with this page']);
          else
            expect((await line.allTextContents()).join('|'), k.name).toMatch(
              new RegExp(
                `^Not the same as this page: this page ${counted[k.name]}, read \\d\\d:\\d\\d:\\d\\d; Supply Chain Orchestrator ${product}, read \\d\\d:\\d\\d:\\d\\d\\.$`,
              ),
            );
        }
      }).toPass({ timeout: 30_000 });
    }
    // Each issue the product holds by its id, once: in its own row, or, while the product has not returned its record
    // in the minutes after a start, in the line of the waiting issues that says so.
    if (group === 'issues')
      for (const issue of answer.issues.items.filter((i: { uid: string | null }) => i.uid))
        await expect(
          window
            .locator('[data-testid="product-held-issues-rows"] > li, [data-testid="product-held-issues-waiting"] > p')
            .filter({ hasText: issue.uid }),
        ).toHaveCount(1);
    // Each task beside the same task as the page's workflow list holds it: the mark where its state and answer are
    // the same, both with their times where they are not. Both sides are the page's own latest reads.
    if (group === 'tasks') {
      for (const task of answer.tasks.items)
        await expect(window.getByTestId('product-held-tasks-rows')).toContainText(`${task.state} · role ${task.role}`);
      type Task = { taskId: string; state: string; answer: string | null };
      await expect(async () => {
        const list = await readByPage('tasks');
        const held = await readByPage('product-held/tasks');
        for (const task of held.tasks.items as Task[]) {
          const shown = [...list.items, ...list.recent].find((t: Task) => t.taskId === task.taskId);
          if (!shown) continue;
          const line = window.getByTestId(`product-held-task-${task.taskId}`).getByTestId('product-held-agreement');
          if (shown.state === task.state && shown.answer === task.answer)
            expect(await line.allTextContents(), task.taskId).toEqual(['Agrees with this page']);
          else
            expect((await line.allTextContents()).join('|'), task.taskId).toMatch(
              /^Not the same as this page: this page .+, read \d\d:\d\d:\d\d; Supply Chain Orchestrator .+, read \d\d:\d\d:\d\d\.$/,
            );
        }
      }).toPass({ timeout: 30_000 });
    }
    // Every line beside an issue says one of the two things, worked out from both values.
    if (group === 'issues')
      for (const line of await window
        .getByTestId('product-held-issues-rows')
        .getByTestId('product-held-agreement')
        .all())
        await expect(line).toHaveText(ISSUE_AGREEMENT);
    if (group === 'lots' && answer.lots.mirrored && answer.lots.lots === 0)
      await expect(window.getByTestId('product-held-lots-line')).toHaveText(
        "No lot holds a quantity this workspace's releases reserved.",
      );
  }
  await expect(window.getByTestId(/product-held-.*-failure/)).toHaveCount(0);
  expect(asked.every((a) => a.startsWith('GET '))).toBe(true);
  await window.getByRole('button', { name: 'Close' }).click();
  await expect(page.getByTestId('product-held-intro')).toHaveCount(0);
  await expect(line).toBeFocused();
});

/** Puts the workspace back to its first start, so the specs after this one meet it as they expect. */
async function resetWorkspace(request: APIRequestContext) {
  const generation = (await (await request.get('api/v1/workspace')).json()).context.generation as number;
  const reset = await request.post('api/v1/workspace/reset', {
    headers: { 'X-Contrast-Request': '1', 'X-Contrast-Generation': String(generation), 'Idempotency-Key': randomUUID() },
    data: {},
  });
  expect(reset.status(), 'the reset answers 200').toBe(200);
}

// After a decision and after a release, one press opens the window at the group that holds what each left in the
// product: the decision's issue, and the lots the release reserved. Each link is drawn only where the product holds
// that record; Escape gives the focus back to the link.
test('opens at the issue after a decision and at the reserved lots after a release', async ({ page, request }, testInfo) => {
  test.skip(testInfo.project.name === 'phone', 'Once, at the desktop size.');
  test.setTimeout(420_000);
  const episodeId = await candyCanesEpisode(request);
  try {
    await page.goto(`${pagePath}#/shortages/${episodeId}`);
    const dockCard = page
      .getByRole('radiogroup', { name: OPTIONS_IN_PRODUCT, exact: true })
      .getByRole('radio', { name: /^A Ask the dock/ });
    await expect(dockCard).toBeEnabled({ timeout: 200_000 });
    await dockCard.check();
    await page.getByTestId('decide-button').click();
    const area = page.getByTestId('decision-area');
    await expect(area.getByTestId('decided-saved')).toBeVisible({ timeout: 70_000 });
    const decided = await (await request.get(`api/v1/shortages/${episodeId}`)).json();
    const uid: string | null = decided.shortage.decisionIssue.productIssueUid ?? null;
    const seeIssue = area.getByTestId('decided-see-issue');
    if (!uid) await expect(seeIssue).toHaveCount(0);
    else {
      await expect(seeIssue).toHaveText('See the issue in Supply Chain Orchestrator now');
      await expect(page.getByTestId('after-row').getByTestId('decided-see-issue')).toHaveCount(1);
      await seeIssue.click();
      const window = page.getByTestId('product-held');
      await expect(window.getByRole('heading', { name: 'Issues', exact: true })).toBeFocused();
      await expect(window.getByRole('heading', { name: 'Issues', exact: true })).toBeInViewport();
      await expect(window.getByTestId('product-held-issues-source')).toBeVisible({ timeout: 30_000 });
      // Once every group has been drawn, the heading it was opened at is still in view.
      await expect(window.getByTestId('product-held-lots-source')).toBeVisible({ timeout: 30_000 });
      await expect(window.getByRole('heading', { name: 'Issues', exact: true })).toBeInViewport();
      // The decided issue's row says whether the product's issue stands closed as the page's decision does, from both.
      const decidedRow = window.getByTestId('product-held-issues-rows').locator('li').filter({ hasText: uid });
      await expect(decidedRow.getByTestId('product-held-agreement')).toHaveText(ISSUE_AGREEMENT, { timeout: 30_000 });
      await page.keyboard.press('Escape');
      await expect(page.getByTestId('product-held-intro')).toHaveCount(0);
      await expect(seeIssue).toBeFocused();
    }

    const headers = { 'X-Contrast-Request': '1' };
    const preview = await request.post('api/v1/releases/preview', { headers, data: { selection: 'due_now' } });
    expect(preview.status(), 'the release preview answers 200').toBe(200);
    const approve = await request.post('api/v1/releases', {
      headers: { ...headers, 'Idempotency-Key': randomUUID() },
      data: { previewToken: (await preview.json()).previewToken },
    });
    expect(approve.status(), 'the release answers 201').toBe(201);
    const releaseId: string = (await approve.json()).release.releaseId;
    const ready = await (await request.get('api/v1/health/ready')).json();
    const mirror = ready.checks.find((c: { id: string }) => c.id === 'mode')?.mode?.reservationMirror === true;
    const kind: string = (await (await request.get('api/v1/workspace')).json()).context.kind;
    await page.goto(pagePath);
    await page.getByRole('region', { name: 'Orders' }).getByRole('tab', { name: /^Released/ }).click();
    const banner = page.getByTestId('released-banner');
    await expect(banner.getByTestId(`released-line-${releaseId}`)).toBeVisible({ timeout: 30_000 });
    const seeLots = banner.getByTestId('released-see-lots');
    if (!mirror || kind !== 'base') await expect(seeLots).toHaveCount(0);
    else {
      await expect(seeLots).toHaveText('See the reserved lots in Supply Chain Orchestrator now');
      await seeLots.click();
      const window = page.getByTestId('product-held');
      const heading = window.getByRole('heading', { name: 'Lots reserved by releases', exact: true });
      await expect(heading).toBeFocused();
      await expect(heading).toBeInViewport();
      await expect(window.getByTestId('product-held-lots-line')).toBeVisible({ timeout: 30_000 });
      await expect(window.getByTestId('product-held-tasks-source')).toBeVisible({ timeout: 30_000 });
      await expect(window.getByTestId('product-held-kpis-source')).toBeVisible({ timeout: 30_000 });
      await expect(heading).toBeInViewport();
      await expect(heading).toHaveAccessibleDescription(
        (await window.getByTestId('product-held-lots-line').textContent()) ?? '',
      );
      await window.getByRole('button', { name: 'Close' }).click();
      await expect(seeLots).toBeFocused();
    }
  } finally {
    await resetWorkspace(request);
  }
});
