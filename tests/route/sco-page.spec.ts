import { randomUUID } from 'node:crypto';
import { expect, test, type APIRequestContext } from '@playwright/test';
import { candyCanesEpisode } from './shortages';

// "Would Supply Chain Orchestrator agree?" on a real start: from a fresh generation, the shortage view of the candy
// canes offers to try both deliveries of its table in Supply Chain Orchestrator, saying under its heading what a press
// does before it is pressed; a press asks the product for the run, and within 45 seconds each delivery's row shows the
// run's figures beside Contrast's plan with a sentence saying whether they agree.
// Today's 117 packs make 56 orders ready and none short, the late 440 make 104 ready and 9 short, in the run as in the
// plan; the run's id in the product is in its inspect panel. The table of the two deliveries above stays as it was.
// The workspace is read and reset through the page's own requests once the page has opened, so with the visitor's own
// cookie, and every request comes from an address kept for documentation (X-Forwarded-For, as the demo's edge writes
// it): its reads and reset hold on a demo start, where each fresh visitor gets its own workspace, as on a plain start.
// The complete state reads at a glance: one line says it is complete, led by a tick, and a screen reader is told it
// once; each column's figures start under their heading; the run's recommendation stands on a line of its own. A
// picture of the panel in dark and light is kept under the run's output.

const pagePath = process.env.CONTRAST_PAGE_PATH || '/contrast/';
const TODAYS_117 = 'a91f55ee-528e-43a5-9dfc-97b445ea05e6';
const LATE_440 = 'd9882c88-e199-4d8b-a7c6-42243814230c';

test.use({ extraHTTPHeaders: { 'X-Forwarded-For': `198.51.100.${150 + (process.pid % 40)}` } });

async function reset(request: APIRequestContext) {
  const now = await request.get('api/v1/workspace');
  expect(now.status(), 'GET /workspace answers 200').toBe(200);
  const generation = (await now.json()).context.generation as number;
  const answer = await request.post('api/v1/workspace/reset', {
    headers: { 'X-Contrast-Request': '1', 'X-Contrast-Generation': String(generation), 'Idempotency-Key': randomUUID() },
    data: {},
  });
  expect(answer.status(), 'the reset answers 200').toBe(200);
}

test('both deliveries tried in Supply Chain Orchestrator agree with the plan, row by row', async ({ page }, testInfo) => {
  test.setTimeout(300_000);
  await page.goto(pagePath);
  await expect(page.getByTestId('board-summary')).toBeVisible({ timeout: 120_000 });
  await reset(page.request);
  const episodeId = await candyCanesEpisode(page.request);
  await page.goto(pagePath);
  await page
    .getByRole('region', { name: 'Shortages' })
    .getByTestId(`shortage-${episodeId}`)
    .getByRole('link', { name: 'See the shortage' })
    .click();
  await expect(page.getByTestId('compare-table')).toBeVisible({ timeout: 120_000 });
  const panel = page.getByTestId('sco-run');
  await expect(panel).toBeVisible({ timeout: 60_000 });
  await expect(panel).toContainText('Would Supply Chain Orchestrator agree?');
  // What a press does, said once before it is pressed, and still there after the run.
  const what =
    'Supply Chain Orchestrator makes a snapshot per delivery, receives the delivery in that snapshot and nowhere else, ' +
    'and runs the same rule there. Your stock is not touched.';
  await expect(panel.getByTestId('sco-what')).toHaveText(what);
  await panel.scrollIntoViewIfNeeded();
  await page.screenshot({ path: test.info().outputPath('sco-before.png') });
  const start = panel.getByTestId('sco-start');
  await expect(start).toBeEnabled({ timeout: 60_000 });
  await start.click();
  // A run of this generation, complete: never the stale run of an earlier one, nor the run for the untouched snapshot.
  await expect(panel).toHaveAttribute('data-view', 'complete-same', { timeout: 45_000 });
  await expect(panel.getByTestId(`sco-agreement-${LATE_440}`)).toBeVisible({ timeout: 45_000 });
  await expect(panel.getByTestId(`sco-cell-run-${TODAYS_117}`)).toHaveText('+56 ready, none short');
  await expect(panel.getByTestId(`sco-cell-run-${LATE_440}`)).toHaveText('+104 ready, 9 short');
  await expect(panel.getByTestId(`sco-cell-contrast-${TODAYS_117}`)).toHaveText('+56 ready, none short');
  await expect(panel.getByTestId(`sco-cell-contrast-${LATE_440}`)).toHaveText('+104 ready, 9 short');
  await expect(panel.getByTestId('sco-cell-run-neither')).toHaveText('no change');
  // On a phone as on a desktop, the run's own column stands inside the table's box and the screen, never beside them.
  const box = await panel.locator('.sco-wrap').boundingBox();
  const screenWidth = page.viewportSize()!.width;
  for (const id of [TODAYS_117, LATE_440, 'neither']) {
    const cell = await panel.getByTestId(`sco-cell-run-${id}`).boundingBox();
    expect(cell!.x + cell!.width, `the run's cell of ${id} ends inside the table's box`).toBeLessThanOrEqual(
      box!.x + box!.width + 1,
    );
    expect(cell!.x + cell!.width, `and inside the screen`).toBeLessThanOrEqual(screenWidth + 1);
  }
  await expect(panel.getByTestId(`sco-agreement-${LATE_440}`)).toContainText(
    'the same 104 made ready and the same 9 ready orders made short.',
  );
  // Said once: the note under the figures says whose each part is, not again what a run does.
  await expect(panel.getByTestId('sco-what')).toHaveText(what);
  await expect(panel.getByTestId('sco-note')).not.toContainText('snapshot per delivery');
  await page.screenshot({ path: test.info().outputPath('sco-after.png') });
  // Complete once, with a tick, to the eye and to a screen reader: the status region that announced it is drawn as the
  // panel's status line, and no second copy of the sentence is drawn.
  const status = panel.getByTestId('sco-live');
  await expect(status).toHaveText(/^Complete in Supply Chain Orchestrator after \d+\ss$/);
  await expect(status).toHaveAttribute('role', 'status');
  await expect(status.locator('svg.sco-done-icon')).toHaveCount(1);
  await expect(panel.getByTestId('sco-status')).toHaveCount(0);
  const lines = await panel.evaluate((el) =>
    [...el.querySelectorAll('*')]
      .filter((n) => [...n.childNodes].some((c) => c.nodeType === 3 && /^Complete in Supply Chain Orchestrator/.test(c.textContent ?? '')))
      .map((n) => n.getBoundingClientRect().width > 2),
  );
  expect(lines, 'one complete line, and it is seen').toEqual([true]);
  expect(await panel.innerText(), 'complete once in the text of the panel').toMatch(/^(?![\s\S]*Complete in[\s\S]*Complete in)/);
  // Each column's cells start where its heading starts.
  const lefts = await panel.locator('.sco-table').evaluate((table) =>
    [...table.querySelectorAll('tr')].map((row) => [...row.children].map((c) => Math.round(c.getBoundingClientRect().left))),
  );
  for (const row of lefts.slice(1)) {
    expect(row.slice(1), 'the figures start under their headings').toEqual(lefts[0].slice(1));
  }
  // The recommendation is a line of its own under the sentences, one line wherever the panel is wide enough.
  const recommended = await panel.getByTestId('sco-recommended').boundingBox();
  const lastAgreement = await panel.getByTestId(`sco-agreement-${LATE_440}`).boundingBox();
  expect(recommended!.y, 'the recommendation stands under the sentences').toBeGreaterThanOrEqual(
    lastAgreement!.y + lastAgreement!.height,
  );
  if (screenWidth >= 1024) expect(recommended!.height, 'on one line').toBeLessThan(40);
  for (const colorScheme of ['dark', 'light'] as const) {
    await page.emulateMedia({ colorScheme });
    // The header's switch, where it is on the screen (a phone keeps it under More, and follows the device).
    const scheme = page.getByText(colorScheme === 'dark' ? 'Dark' : 'Light', { exact: true }).first();
    if (await scheme.isVisible()) await scheme.click();
    await panel.scrollIntoViewIfNeeded();
    await panel.screenshot({ path: testInfo.outputPath(`sco-complete-${colorScheme}.png`) });
  }
  await panel.getByTestId('sco-inspect-open').click();
  // The product names the run with an id of its own.
  await expect(panel.getByTestId('sco-run-id')).toHaveText(/^[0-9A-F]{8}-[0-9A-F]{4}-[0-9A-F]{4}-[0-9A-F]{4}-[0-9A-F]{12}$/);
  // The table of the two deliveries above is the plan's, and stands.
  await expect(page.getByTestId('compare-table')).toBeVisible();
  await expect(page.getByTestId('result-lost')).toBeVisible();
});
