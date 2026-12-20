import { test, expect, type APIRequestContext, type Page } from '@playwright/test';
import { randomUUID } from 'node:crypto';

// One workspace open in two windows side by side, through the real gateway (on an installation every browser reads the
// one workspace, so two windows are two tabs of it, each drawn as if in front). Tab A resets the workspace from the header
// and then a release of every ready order due now is made beside it; tab B is left alone the whole time. Tab B must
// never show a board with no orders, never get a server error from any read, and must move on by itself to the plan
// that is current: after the reset and after the release, within the time of the page's regular read of the workflow
// tasks (every 30 seconds) and a margin. The plan ids are read from the routes' own answers, never written here. The
// test changes the workspace (a reset and a release), so it runs on an instance of its own; it starts from whatever
// generation and plan it finds, so the same instance serves it in each engine.

const pagePath = process.env.CONTRAST_PAGE_PATH || '/contrast/';
const FOLLOW_MS = 45_000;

interface Context { workspaceId: string; generation: number; planId: string }

const apiPath = (route: string) => `${pagePath}api/v1${route}`;

async function context(request: APIRequestContext): Promise<Context> {
  const answer = await request.get(apiPath('/workspace'));
  expect(answer.status(), 'GET /workspace answers 200').toBe(200);
  return (await answer.json()).context;
}

/** The board's plan line is that of the plan `planId`: it says when the plan was calculated and holds its id. */
async function expectPlan(page: Page, planId: string, timeout: number) {
  await expect(page.getByTestId('board-plan')).toHaveAttribute('data-plan', planId, { timeout });
  await expect(page.getByTestId('board-plan')).toHaveText(/^Calculated \d\d:\d\d warehouse time \(\S+\)$/);
}

/** The page's headline as it is now, or "" while it is not drawn. */
const headline = (page: Page) =>
  page.getByTestId('board-due-now').first().textContent({ timeout: 1_000 }).then((t) => t ?? '', () => '');

test('a tab left alone follows a reset and a release made beside it', async ({ browser, baseURL }, testInfo) => {
  test.skip(testInfo.project.name === 'phone', 'two tabs side by side, at desktop width');
  test.setTimeout(240_000);
  const windowA = await browser.newContext({ baseURL, viewport: { width: 1280, height: 800 } });
  const windowB = await browser.newContext({ baseURL, viewport: { width: 1280, height: 800 } });
  try {
    const a = await windowA.newPage();
    const b = await windowB.newPage();
    const faults: string[] = [];
    // Every read tab B makes answers, and none with a server error: a read while the other tab resets waits for the new
    // plan, or at worst says the workspace is busy, which the page asks again by itself.
    b.on('response', (r) => {
      if (new URL(r.url()).pathname.includes('/api/v1/') && r.status() >= 500 && r.status() !== 503)
        faults.push(`${r.status()} ${r.request().method()} ${new URL(r.url()).pathname}`);
    });
    b.on('pageerror', (e) => faults.push(`page error: ${e.message}`));

    const before = await context(a.request);
    await a.goto(pagePath);
    await b.goto(pagePath);
    await expectPlan(a, before.planId, 120_000);
    await expectPlan(b, before.planId, 120_000);

    // Tab B's headline, every quarter of a second, until the test ends: it never says there is nothing due now.
    const seen = new Set<string>();
    let watching = true;
    const watch = (async () => {
      while (watching) {
        const text = await headline(b);
        if (text) seen.add(text);
        await b.waitForTimeout(250);
      }
    })();

    // Tab A resets the workspace from the header, and its board shows the new generation's first plan.
    await a.getByTestId('header-reset').click();
    await a.getByTestId('header-reset-confirm').click();
    const reset = `pl-${before.generation + 1}-1`;
    await expectPlan(a, reset, 120_000);
    expect((await context(a.request)).planId, 'the reset published the new generation\'s first plan').toBe(reset);
    // Tab B, untouched, follows.
    await expectPlan(b, reset, FOLLOW_MS);

    // A release of every ready order due now, made beside the two tabs.
    const headers = { 'X-Contrast-Request': '1', 'X-Contrast-Generation': String(before.generation + 1) };
    const preview = await a.request.post(apiPath('/releases/preview'), { headers, data: { selection: 'due_now' } });
    expect(preview.status(), 'the release preview answers 200').toBe(200);
    const token = (await preview.json()).previewToken;
    const release = await a.request.post(apiPath('/releases'), {
      headers: { ...headers, 'Idempotency-Key': randomUUID() },
      data: { previewToken: token },
    });
    expect(release.status(), 'the release answers 201').toBe(201);
    const released = (await release.json()).context.planId as string;
    expect(released, 'the release made a later plan').not.toBe(reset);
    // Tab B, still untouched, moves on to the plan the release made.
    await expectPlan(b, released, FOLLOW_MS);

    watching = false;
    await watch;
    const empty = [...seen].filter((t) => /Due now: 0 of 0\b/.test(t));
    expect(empty, 'tab B never showed a board with no orders due now').toEqual([]);
    expect(faults, 'tab B got no server error and no page error').toEqual([]);
  } finally {
    await windowA.close();
    await windowB.close();
  }
});

// A reset pressed in a tab that has not yet heard of a reset made beside it (another tab, another browser): the server
// refuses it as made for a generation that has ended, and the tab says so in the confirmation, follows the reset that
// was made, and never resets the workspace a second time.
const RESET_ELSEWHERE =
  'This workspace had already been reset, in another tab or browser. The page now shows it as that reset left it.';

test('a reset pressed after a reset made beside it says so, and the tab follows that reset', async ({ page }, testInfo) => {
  test.skip(testInfo.project.name === 'phone', 'the header at desktop width');
  test.setTimeout(240_000);
  const before = await context(page.request);
  await page.goto(pagePath);
  await expectPlan(page, before.planId, 120_000);
  // The reset beside the tab is made, as another tab would make it, at the moment the tab's own reset is on its way:
  // the tab's request is held until that reset has answered, then sent on. So the tab cannot have heard of it first,
  // and it resets holding the generation before.
  let beside = 0;
  await page.route('**/api/v1/workspace/reset', async (route) => {
    if (route.request().method() === 'POST') {
      const made = await page.request.post(apiPath('/workspace/reset'), {
        headers: { 'X-Contrast-Request': '1', 'Idempotency-Key': randomUUID() },
        data: {},
      });
      beside = made.status();
    }
    await route.continue();
  });
  await page.getByTestId('header-reset').click();
  const refused = page.waitForResponse((r) => r.url().endsWith('/api/v1/workspace/reset') && r.request().method() === 'POST');
  await page.getByTestId('header-reset-confirm').click();
  expect((await refused).status(), "the tab's reset is refused: the generation it holds has ended").toBe(409);
  expect(beside, 'the reset beside the tab answers 200').toBe(200);
  await page.unroute('**/api/v1/workspace/reset');
  const dialog = page.getByRole('dialog', { name: 'Reset this workspace?' });
  await expect(dialog.getByTestId('header-reset-elsewhere')).toHaveText(RESET_ELSEWHERE, { timeout: 30_000 });
  await expect(dialog.getByTestId('header-reset-error')).toHaveCount(0);
  await expect(dialog.getByTestId('header-reset-confirm')).toHaveCount(0);
  // The tab shows the plan the reset beside it made, long before its regular reads would have found it.
  await expectPlan(page, `pl-${before.generation + 1}-1`, 20_000);
  await dialog.getByRole('button', { name: 'Keep working' }).click();
  await expect(dialog).toHaveCount(0);
  expect((await context(page.request)).generation, 'the workspace was reset once, not twice').toBe(before.generation + 1);
});
