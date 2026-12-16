import { expect, test } from '@playwright/test';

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
