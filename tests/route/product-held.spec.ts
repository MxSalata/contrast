import { randomUUID } from 'node:crypto';
import { expect, test, type APIRequestContext } from '@playwright/test';
import { candyCanesEpisode } from './shortages';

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
    if (group === 'tasks')
      for (const task of answer.tasks.items)
        await expect(window.getByTestId('product-held-tasks-rows')).toContainText(`${task.state} · role ${task.role}`);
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
      .getByRole('radiogroup', { name: 'Options the rules produce' })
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
