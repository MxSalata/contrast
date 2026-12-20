import { test, expect, type APIRequestContext, type Page } from '@playwright/test';
import { existsSync, mkdirSync, readFileSync, writeFileSync } from 'node:fs';
import { randomUUID } from 'node:crypto';
import { join } from 'node:path';

// AC-37 (a) on the page: the candy-cane shortage waits for a decision; then the planning date moves, the evidence the
// proposal rests on changes, and the page keeps the proposal it showed, read only, with "Evidence changed since this
// proposal" and no way to decide on it. "Refresh" then shows the new decision issue, raised through the product's issue
// API, which its first step says, and so without the KPI's raised-by step.
//
// The two titles run as two rows of the harness, on one fresh F1 in test mode. "awaiting decision" leaves the episode,
// its decision issue and a signal's correlation id in the hand-over folder (CONTRAST_ROUTE_HAND). The harness step that
// moves the planning date runs alongside "evidence changed, then refresh": the browser holds no instance credential and
// never calls the hook itself. The page can keep a proposal only while it is open, so that title opens the shortage,
// waits until the page shows the proposal awaiting a decision, then reads the shortage route once with the signal's
// correlation id; the step moves the date only once that request is in the instance's log.

const pagePath = process.env.CONTRAST_PAGE_PATH || '/contrast/';
const referenceDir = process.env.CONTRAST_REFERENCE_DIR || join(__dirname, '..', 'reference');
const handDir = process.env.CONTRAST_ROUTE_HAND || '';

interface Hand { episodeId: string; decisionIssueId: string; signalCorrelationId: string }

// The episode of the Friday snapshot's one shortage, from the shortage route, checked against the reference.
async function shortageEpisode(request: APIRequestContext): Promise<string> {
  const file = join(referenceDir, 'extras.json');
  if (!existsSync(file)) throw new Error(`The reference file ${file} is missing: the route tests read their figures from it.`);
  const friday: { part: string }[] = JSON.parse(readFileSync(file, 'utf8')).shortageFriday;
  const answer = await request.get('api/v1/shortages');
  expect(answer.status(), 'the shortage list answers 200').toBe(200);
  const items: { episodeId: string; partId: string }[] = (await answer.json()).items;
  expect(items.map((s) => s.partId), 'the parts short on Friday').toEqual(friday.map((s) => s.part));
  return items[0].episodeId;
}

// Every install stage is listed by the readiness route, whatever its answer; the loop needs the last stage,
// product_loop, done. The fixture has already waited for readiness, so this is a short, bounded check.
async function expectProductLoopDone(request: APIRequestContext) {
  await expect
    .poll(
      async () => {
        const answer = await request.get('api/v1/health/ready').catch(() => null);
        const body = answer ? await answer.json().catch(() => null) : null;
        const stage = body?.stages?.find((s: { stage: string; state: string }) => s.stage === 'product_loop');
        return stage?.state ?? 'not listed';
      },
      { message: 'install stage product_loop is done', timeout: 30_000 },
    )
    .toBe('done');
}

// The shortage route's decision issue, read as the page reads it.
async function decisionIssue(request: APIRequestContext, episodeId: string, correlationId?: string) {
  const answer = await request.get(`api/v1/shortages/${encodeURIComponent(episodeId)}`, {
    headers: correlationId ? { 'X-Correlation-Id': correlationId } : {},
  });
  expect(answer.status(), 'the shortage route answers 200').toBe(200);
  const body = await answer.json();
  return { issue: body.shortage.decisionIssue as { decisionIssueId: string; state: string; route: string } | null, body };
}

// The page's shortage view, once the decision issue it shows waits for a decision. The product checks its KPI once a
// minute and the analysis follows, so the wait covers a few of its checks.
async function openAwaitingDecision(page: Page, episodeId: string) {
  await page.goto(`${pagePath}#/shortages/${encodeURIComponent(episodeId)}`);
  await expect
    .poll(async () => (await decisionIssue(page.request, episodeId)).issue?.state ?? 'none', {
      message: 'the decision issue waits for a decision',
      timeout: 240_000,
      intervals: [5_000],
    })
    .toBe('awaiting_decision');
  const area = page.getByTestId('decision-area');
  // The option cards can be chosen while the decision is awaited; the Decide button under them waits for a card.
  await expect(area.getByRole('radio', { disabled: false }).first()).toBeVisible({ timeout: 30_000 });
  return area;
}

// The decision issue that follows another: the same issue's next evidence revision.
function successorOf(decisionIssueId: string): string {
  const m = /^(.*-r)(\d+)$/.exec(decisionIssueId);
  expect(m, `a revision at the end of ${decisionIssueId}`).not.toBeNull();
  return `${m![1]}${Number(m![2]) + 1}`;
}

test('awaiting decision', async ({ page }, testInfo) => {
  test.skip(testInfo.project.name === 'phone', 'The loop is walked once, at desktop width.');
  test.setTimeout(300_000);
  expect(handDir, 'the hand-over folder (CONTRAST_ROUTE_HAND)').not.toBe('');

  await expectProductLoopDone(page.request);
  const episodeId = await shortageEpisode(page.request);
  const area = await openAwaitingDecision(page, episodeId);
  const { issue } = await decisionIssue(page.request, episodeId);
  // While the decision is awaited and orders due now are blocked, the state line is joined to the title.
  await expect(page.getByTestId('shortage-title').getByTestId('shortage-state-line')).toHaveText(
    /^[\d,]+ orders? due now blocked\.$/,
  );
  await expect(page.getByTestId('evidence-changed')).toHaveCount(0);
  await expect(area).toBeVisible();
  // The product's first step: the issue raised; how it was raised is named in the product's record.
  await expect(page.getByTestId('product-step-raise')).toContainText('Issue raised');
  await page.getByTestId('product-record-open').click();
  await expect(page.getByTestId('product-place-raise')).toContainText(
    issue!.route === 'kpi' ? 'Issue raised by its Business KPI' : 'Issue created through its issue API',
  );
  await page.getByTestId('product-record-open').click();

  mkdirSync(handDir, { recursive: true });
  const hand: Hand = { episodeId, decisionIssueId: issue!.decisionIssueId, signalCorrelationId: `supersede-${randomUUID().slice(0, 8)}` };
  writeFileSync(join(handDir, 'hand.json'), JSON.stringify(hand));
});

test('evidence changed, then refresh', async ({ page }, testInfo) => {
  test.skip(testInfo.project.name === 'phone', 'The loop is walked once, at desktop width.');
  test.setTimeout(300_000);
  const file = join(handDir, 'hand.json');
  expect(handDir && existsSync(file), 'the hand-over of "awaiting decision" (CONTRAST_ROUTE_HAND/hand.json)').toBeTruthy();
  const hand: Hand = JSON.parse(readFileSync(file, 'utf8'));
  const out = testInfo.project.outputDir;
  mkdirSync(out, { recursive: true });
  await page.setViewportSize({ width: 1280, height: 800 });

  // The page shows the proposal awaiting a decision before the date moves; if the date moved first, a fresh page has
  // nothing to keep and the check cannot be made.
  await expectProductLoopDone(page.request);
  const area = await openAwaitingDecision(page, hand.episodeId);
  const first = await decisionIssue(page.request, hand.episodeId);
  expect(first.issue?.decisionIssueId, 'the decision issue is still the one "awaiting decision" saw; the date moved too early').toBe(hand.decisionIssueId);
  const options: string[] = first.body.evidence.options;
  expect(options.length, 'options shown').toBeGreaterThan(0);

  // The signal: the step moves the planning date once this request is in the instance's log.
  await decisionIssue(page.request, hand.episodeId, hand.signalCorrelationId);

  // The page reads the shortage every few seconds while it waits for a decision, and keeps what it showed.
  const notice = page.getByTestId('evidence-changed');
  await expect(notice).toBeVisible({ timeout: 180_000 });
  await expect(notice).toHaveText('Evidence changed since this proposal');
  for (const id of options) await expect(page.getByTestId(`option-${id}`), `option ${id}, kept`).toBeVisible();
  await expect(area.getByRole('group', { name: 'Decide' }).getByRole('button', { disabled: false }), 'no way to decide on it').toHaveCount(0);
  await expect(area.getByRole('radio', { disabled: false }), 'no card to choose').toHaveCount(0);
  const refresh = page.getByRole('button', { name: 'Refresh', exact: true });
  await expect(refresh).toBeVisible();
  const moved = await decisionIssue(page.request, hand.episodeId);
  expect(moved.issue?.decisionIssueId, 'the instance has moved on to the next decision issue').toBe(successorOf(hand.decisionIssueId));
  await page.screenshot({ path: join(out, 'a-37-evidence-changed.png') });

  // "Refresh": the new decision issue, raised through the issue API, with no raised-by line.
  const reread = page.waitForResponse(
    (r) => r.request().method() === 'GET' && new URL(r.url()).pathname.endsWith(`/api/v1/shortages/${hand.episodeId}`),
    { timeout: 30_000 },
  );
  await refresh.click();
  const answer = await (await reread).json();
  expect(
    { id: answer.shortage.decisionIssue?.decisionIssueId, route: answer.shortage.decisionIssue?.route },
    'the decision issue after Refresh',
  ).toEqual({ id: successorOf(hand.decisionIssueId), route: 'api' });
  await expect(notice).toHaveCount(0);
  await expect(page.getByTestId('raised-by')).toHaveCount(0);
  await expect(page.getByTestId('product-step-raise')).toContainText('Issue raised');
  await page.getByTestId('product-record-open').click();
  await expect(page.getByTestId('product-place-raise')).toContainText('Issue created through its issue API');
  await expect(page.getByTestId('shortage-state-line')).toBeVisible();
});
