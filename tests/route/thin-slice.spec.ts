import { test, expect, type APIRequestContext } from '@playwright/test';
import { mkdirSync, writeFileSync } from 'node:fs';
import { join } from 'node:path';
import { AFTER_DECISION, BOARD_SHORT_FIRST_PATTERN, boardDecidedPattern } from './page-words';

// The options' heading once the product has analysed the issue: its issue analysis keeps them.
const OPTIONS_IN_PRODUCT = "Options the rules produce, kept in Supply Chain Orchestrator's issue analysis";

// S-1: the plain page driven once in a browser, on a warm F1 or on the README's start after first-screen.spec.ts. Open
// the page; open the candy-cane shortage; wait for the proposal; decide "Ask the dock"; tick the orders at positions 1
// to 3, then preview and approve them; reload. The page must still show the decision, the workspace's first release
// with 3 orders released, and 3 fewer orders ready than before the release (the board's own count, which the reading of
// the shelf life's last day sets), read in the page's order of Shortages, Release, Orders. Screenshots of the decided
// shortage, the release and the page after the reload, and the decide call's correlation id, are saved under fixed
// names in the run's output folder for the harness to keep.
//
// The test makes the decision itself. On a fixture where the shortage has been decided already, "Ask the dock" is
// never offered and the test fails, so it cannot pass on a decision that something else made.
//
// This browser holds no product credential and never asks for one: the decision is read back as "decided" through the
// application's own shortage route, a state recorded only once the product reports the issue closed by the option
// chosen.

// The candy canes' shortage, as the shortages route names it now. A reset starts a new generation, whose shortages and
// releases carry its number in their ids (se-N-PART001-1, rel-N-1), and a fixture may have been reset by an earlier
// spec, so the id is read from the route rather than written here.
const CANDY_CANES = 'PART001';

async function candyCanesEpisode(request: APIRequestContext): Promise<string> {
  let id = '';
  await expect
    .poll(
      async () => {
        const answer = await request.get('api/v1/shortages').catch(() => null);
        if (!answer || answer.status() !== 200) return `the shortages route answers ${answer?.status() ?? 'nothing'}`;
        const items: { episodeId: string; partId: string }[] = (await answer.json()).items;
        id = items.find((s) => s.partId === CANDY_CANES)?.episodeId ?? '';
        return id ? 'found' : 'no candy canes shortage listed yet';
      },
      { message: "the candy canes' shortage in the shortages route", timeout: 60_000, intervals: [1_000] },
    )
    .toBe('found');
  return id;
}

// Every install stage is listed by the readiness route, whatever its answer; the test needs the last stage,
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

test('plain page walk', async ({ page }, testInfo) => {
  test.skip(testInfo.project.name === 'phone', 'The test decides the shortage once; a second browser would meet it already decided.');
  // The page's start, the analysis (the server gives it at most 120 seconds), the decision (at most 60 seconds), the
  // release and a reload fit well inside six minutes.
  test.setTimeout(360_000);

  const out = testInfo.project.outputDir;
  mkdirSync(out, { recursive: true });

  await expectProductLoopDone(page.request);
  const episodeId = await candyCanesEpisode(page.request);
  const generation = /^se-(\d+)-/.exec(episodeId)?.[1];
  expect(generation, `the generation in the shortage's id ${episodeId}`).toBeTruthy();
  await page.goto('./');

  const shortages = page.getByRole('region', { name: 'Shortages' });
  const open = shortages.getByTestId(`shortage-${episodeId}`).getByRole('link', { name: 'See the shortage' });
  // The list shows once the page has started its workspace and read the shortages.
  await expect(open).toBeVisible({ timeout: 30_000 });
  await open.click();

  // The product's analysis must finish within 120 seconds of its first call, or the server ends it as failed; ten
  // seconds more cover the page's next read of the shortage.
  const analysisWait = 130_000;
  await expect(page.getByTestId('proposal-source')).toHaveText('Ranked by rules', { timeout: analysisWait });

  // The option cards can be chosen only while the decision issue awaits a decision, so this also shows the analysis
  // reached that state on this screen. Choosing a card decides nothing: the one Decide button under the cards, which
  // then names the chosen option, makes the decision.
  const decisionArea = page.getByTestId('decision-area');
  const dockCard = page
    .getByRole('radiogroup', { name: OPTIONS_IN_PRODUCT, exact: true })
    .getByRole('radio', { name: /^A Ask the dock/ });
  await expect(dockCard).toBeEnabled({ timeout: analysisWait });
  await dockCard.check();
  const askTheDock = page.getByTestId('decide-button');
  await expect(askTheDock).toHaveAccessibleName('Decide: ask the dock');
  await expect(askTheDock).toBeEnabled();

  const decideAnswer = page.waitForResponse(
    (r) => r.request().method() === 'POST' && new URL(r.url()).pathname.endsWith(`/shortages/${episodeId}/decide`),
    // The decide call answers at once with an operation; the product is told afterwards.
    { timeout: 30_000 },
  );
  await askTheDock.click();
  const answer = await decideAnswer;
  expect(answer.status(), 'Decide answers 202 with an operation').toBe(202);
  const body = await answer.json();
  expect(body.operation.kind).toBe('decision');
  const correlationId = answer.headers()['x-correlation-id'];
  expect(correlationId).toMatch(/^c-[0-9a-f]{24}$/);
  expect(body.operation.correlationId).toBe(correlationId);
  writeFileSync(join(out, 's-1-decide-correlation-id.txt'), `${correlationId}\n`);

  // The product must record the choice within 60 seconds of the first attempt, or the server ends the decision as
  // failed; ten seconds more cover the page's next read.
  await expect(decisionArea).toContainText(/Decided \d\d:\d\d \S+: ask the dock/, { timeout: 70_000 });
  // The decision is stated once, in the product's sentence; the page's own line after it says that nothing was sent.
  await expect(decisionArea.getByTestId('next-line')).toContainText('The decision sent no message');
  await expect(decisionArea.getByTestId('next-line')).not.toContainText('Decided');
  await page.screenshot({ path: join(out, 's-1-decided.png'), fullPage: true });

  // The view's own link back, not the header's mark, whose name ends with the same words.
  await page.getByRole('link', { name: 'Back to the board', exact: true }).click();

  // The home page shows Shortages, Release and Orders in that order. The orders are ticked in Orders, then previewed
  // and approved in Release.
  const release = page.getByRole('region', { name: 'Release' });
  const orders = page.getByRole('region', { name: 'Orders' });
  // The board's rows show once the page has read the board again; the ready orders from queue position 1 stand folded
  // on the Due now tab, so "Show them" opens them before the first ones are ticked.
  await orders.getByRole('button', { name: 'Show them' }).first().click({ timeout: 30_000 });
  await expect(orders.getByTestId('select-order-1')).toBeVisible({ timeout: 30_000 });
  // The orders ready before the release, as the board's answer counts them.
  const boardBefore = await page.request.get('api/v1/board');
  expect(boardBefore.status(), 'the board answers 200 before the release').toBe(200);
  const readyBefore = ((await boardBefore.json()) as { summary: { byState: { ready: { orders: number } } } }).summary
    .byState.ready.orders;
  for (const position of [1, 2, 3]) {
    await orders.getByTestId(`select-order-${position}`).check();
  }
  // With orders ticked, the Release region says that only they go into the preview.
  await expect(release.getByTestId('release-hint')).toHaveText('Only the 3 ticked orders are in this preview. Nothing is released yet.');
  // The ticked orders' own button names them; today's button then names all of today's orders.
  await expect(release.getByRole('button', { name: /^Review all of today's release/ })).toBeVisible();
  await release.getByRole('button', { name: 'Review only the ticked orders (3)', exact: true }).click();
  // The preview and the approval each answer in one call; the wait covers that call and the page's reads after it.
  const preview = release.getByTestId('release-preview');
  // The review says the units will be reserved; the approval reserves them.
  await expect(preview).toContainText('3 orders, 3 baskets; 20 units will be reserved from 12 lots', { timeout: 30_000 });
  await release.getByRole('button', { name: 'Release these 3 orders', exact: true }).click();
  const released = release.getByTestId(`release-rel-${generation}-1`);
  await expect(released).toContainText('3 orders released', { timeout: 30_000 });
  await expect(released).toContainText(/3 orders released, [\d,]+ baskets?; [\d,]+ units reserved from [\d,]+ lots?\./);
  await page.screenshot({ path: join(out, 'a-22-release.png'), fullPage: true });

  await page.reload();
  // After the reload the shortage line, the release and the board's counts come from fresh reads.
  // The board's line keeps to the short form of the decision, the decision first; the shortage view gives it in full.
  await expect(shortages.getByTestId(`shortage-line-${episodeId}`)).toHaveText(
    new RegExp(`^${boardDecidedPattern('ask_dock')} Candy canes ${BOARD_SHORT_FIRST_PATTERN}$`),
    { timeout: 30_000 },
  );
  await expect(released).toContainText('3 orders released', { timeout: 30_000 });
  await expect(orders.getByTestId('board-summary')).toContainText(`${readyBefore - 3} ready`, { timeout: 30_000 });
  await page.screenshot({ path: join(out, 's-1-after-reload.png'), fullPage: true });

  const reread = await page.request.get(`api/v1/shortages/${episodeId}`);
  expect(reread.status(), 'the shortage route answers after the reload').toBe(200);
  const detail = await reread.json();
  expect(detail.shortage.state).toBe('action_outstanding');
  expect(detail.shortage.decisionIssue.state, 'recorded only once the product reports the issue closed by option A').toBe('decided');
  expect(detail.shortage.decisionIssue.chosen.optionId).toBe('ask_dock');

  // Opened again after the release, the shortage's line after the decision still holds: it speaks of the decision,
  // which sent nothing and released nothing, never of the release made since.
  await open.click();
  await expect(decisionArea.getByTestId('next-line')).toHaveText(`${AFTER_DECISION.askDock} ${AFTER_DECISION.nothingSent}`, {
    timeout: 30_000,
  });
});
