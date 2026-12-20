import { test, expect, type Page } from '@playwright/test';
import { randomUUID } from 'node:crypto';
import { join } from 'node:path';

// States that need nobody read calm, in light and dark, through the real gateway at desktop width: the run-out row's
// place is the same pill in both schemes (the page's ground, the text's colour and the short state's edge), the demo
// workspace's tag is a filled tag in both, a packing task waiting to start takes the neutral slate while a decision
// waiting keeps the attention colour (the header's count too), and a tour taken to its end is offered again. The
// packing task needs a release: on a start with none the spec releases today's orders due now as the page's Release
// region does, and at its end puts the workspace back to its first start, so the start is left as it was found.

const pagePath = process.env.CONTRAST_PAGE_PATH || '/contrast/';
const api = (route: string) => `${pagePath}api/v1${route}`;
const SCHEMES = ['light', 'dark'] as const;
type Scheme = (typeof SCHEMES)[number];

test.beforeEach(({}, info) => {
  test.skip(info.project.name !== 'desktop', 'the board as a table, at a desk');
  test.setTimeout(240_000);
});

/** The page in a colour scheme, opened at an address under the page. */
async function openIn(page: Page, scheme: Scheme, hash = '') {
  await page.emulateMedia({ colorScheme: scheme });
  await page.addInitScript((s) => {
    try {
      localStorage.setItem('mantine-color-scheme-value', s);
    } catch {
      // A page without storage keeps the system's scheme, which emulateMedia set.
    }
  }, scheme);
  await page.goto(`${pagePath}${hash}`);
  await expect(page.locator('html')).toHaveAttribute('data-mantine-color-scheme', scheme, { timeout: 60_000 });
}

/** Today's orders due now released, by the two calls the page's Release region makes. */
async function releaseDueNow(page: Page) {
  const preview = await page.request.post(api('/releases/preview'), {
    headers: { 'X-Contrast-Request': '1' },
    data: { selection: 'due_now' },
  });
  expect(preview.status(), 'the preview of the release').toBe(200);
  const approved = await page.request.post(api('/releases'), {
    headers: { 'X-Contrast-Request': '1', 'Idempotency-Key': randomUUID() },
    data: { previewToken: (await preview.json()).previewToken },
  });
  expect(approved.status(), 'the release is approved').toBe(201);
}

/** The workspace put back to its first start. */
async function resetTheWorkspace(page: Page) {
  const now = await page.request.get(api('/workspace'));
  expect(now.status(), 'GET /workspace answers 200').toBe(200);
  const generation = (await now.json()).context.generation as number;
  const reset = await page.request.post(api('/workspace/reset'), {
    headers: { 'X-Contrast-Request': '1', 'X-Contrast-Generation': String(generation), 'Idempotency-Key': randomUUID() },
    data: {},
  });
  expect(reset.status(), 'the reset answers 200').toBe(200);
}

test("draws the run-out row's place and the demo tag as the same pill in light and dark", async ({ page }, info) => {
  for (const scheme of SCHEMES) {
    await openIn(page, scheme);
    const line = page.locator('tr.board-run-out').first();
    await line.waitFor({ timeout: 90_000 });
    await line.scrollIntoViewIfNeeded();
    const m = await line.evaluate((tr) => {
      const pill = getComputedStyle(tr.querySelector('.board-break-pill')!);
      // The page's own ground and text colours, as the scheme's tokens resolve them.
      const probe = document.createElement('span');
      probe.style.background = 'var(--mantine-color-body)';
      probe.style.color = 'var(--mantine-color-text)';
      document.body.append(probe);
      const body = { backgroundColor: getComputedStyle(probe).backgroundColor, color: getComputedStyle(probe).color };
      probe.remove();
      const demo = document.querySelector('[data-testid="header-demo"]');
      const banner = document.querySelector('header');
      return {
        pillGround: pill.backgroundColor,
        pillWords: pill.color,
        pillEdge: `${pill.borderTopStyle} ${pill.borderTopWidth}`,
        bodyGround: body.backgroundColor,
        bodyWords: body.color,
        rowHeight: tr.getBoundingClientRect().height,
        demoGround: demo ? getComputedStyle(demo).backgroundColor : null,
        headerGround: banner ? getComputedStyle(banner).backgroundColor : null,
      };
    });
    info.annotations.push({ type: `run-out ${scheme}`, description: JSON.stringify(m) });
    // The same treatment in both schemes: the page's ground, the text's colour, an edge.
    expect(m.pillGround).toBe(m.bodyGround);
    expect(m.pillWords).toBe(m.bodyWords);
    expect(m.pillEdge).toBe('solid 1px');
    expect(m.rowHeight).toBeLessThanOrEqual(25);
    // On a demo start the tag is filled in both schemes: its ground is neither clear nor the header's own.
    if (m.demoGround !== null) {
      expect(m.demoGround).not.toBe('rgba(0, 0, 0, 0)');
      expect(m.demoGround).not.toBe(m.headerGround);
    }
    await line.screenshot({ path: join(info.outputDir, `run-out-${scheme}.png`) });
    await page.getByRole('banner').first().screenshot({ path: join(info.outputDir, `header-${scheme}.png`) });
  }
});

test('draws a packing task waiting to start in the neutral slate and a decision waiting in the attention colour', async ({
  page,
}, info) => {
  await page.goto(pagePath);
  const held = await page.request.get(api('/releases'));
  expect(held.status(), 'GET /releases answers 200').toBe(200);
  const released = ((await held.json()).items as { state: string }[]).some((r) => r.state === 'released');
  if (!released) await releaseDueNow(page);
  try {
    // The product opens the release's packing task on its own minute.
    await expect
      .poll(
        async () => {
          const tasks = await page.request.get(api('/tasks'));
          return ((await tasks.json()).items as { kind: string; open: boolean }[]).some(
            (t) => t.kind === 'packing' && t.open,
          );
        },
        { timeout: 150_000, intervals: [3_000] },
      )
      .toBe(true);
    for (const scheme of SCHEMES) {
      await openIn(page, scheme, '#/tasks');
      const list = page.getByTestId('tasks-open');
      const packing = list.getByTestId('task-state').filter({ hasText: 'Waiting to start' }).first();
      await expect(packing).toBeVisible({ timeout: 60_000 });
      await expect(packing).toHaveAttribute('data-state', 'neutral');
      const deciding = list.getByTestId('task-state').filter({ hasText: 'Waiting for a decision' });
      const decisions = await deciding.count();
      for (let i = 0; i < decisions; i++) await expect(deciding.nth(i)).toHaveAttribute('data-state', 'short');
      // The header's count is in the attention colour while a decision waits, and in the slate otherwise.
      await expect(page.getByTestId('workflow-count')).toHaveAttribute(
        'data-state',
        decisions > 0 ? 'short' : 'neutral',
      );
      info.annotations.push({ type: `workflow ${scheme}`, description: `${decisions} decisions waiting` });
      await page.screenshot({ path: join(info.outputDir, `workflow-${scheme}.png`) });
    }
  } finally {
    if (!released) await resetTheWorkspace(page);
  }
});

test('offers the tour again once it has been taken to its end, keeping the header on its lines', async ({
  page,
}, info) => {
  await openIn(page, 'dark');
  await page.locator('tr.board-run-out').first().waitFor({ timeout: 90_000 });
  const before = await page.getByRole('banner').first().boundingBox();
  await page.evaluate(() =>
    localStorage.setItem(
      'contrast:tour:main:v1',
      JSON.stringify({ version: 1, route: 'quick', at: null, completed: ['route'], dismissed: true }),
    ),
  );
  for (const scheme of SCHEMES) {
    await openIn(page, scheme);
    await page.locator('tr.board-run-out').first().waitFor({ timeout: 90_000 });
    await expect(page.getByTestId('header-tour')).toHaveText('Take the tour again');
    const after = await page.getByRole('banner').first().boundingBox();
    expect(after!.height).toBeLessThanOrEqual(before!.height + 0.5);
    await page.getByRole('banner').first().screenshot({ path: join(info.outputDir, `tour-again-${scheme}.png`) });
  }
});
