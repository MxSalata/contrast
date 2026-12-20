import { test, expect, type APIRequestContext } from '@playwright/test';
import { randomUUID } from 'node:crypto';
import { mkdirSync, writeFileSync } from 'node:fs';
import { join } from 'node:path';
import { candyCanesEpisode } from './shortages';
import { DOCK_BRIEF, dockBrief } from './page-words';

// "Not here yet": after "Ask the dock" is decided, beside "Record receipt" and "Copy a message for the dock", a second
// way forward for the answer no. On a fresh start of its own the test decides "Ask the dock", opens it, and holds what
// it offers to the routes' own answers: today's release with the board's count, which opens the board's review; a
// message for the supplier of the shipment the chase option names, with the packs that clear the orders due now and
// the last quantity before a ready order becomes short, from that shipment's packs answer; and a note for customer
// service naming the orders due now that stay short. Opening it and copying from it send nothing.

// The words the page shows, held here.
const WORDS = {
  toggle: 'Not here yet',
  heading: 'If the dock says the shipment is not here yet',
  intro: 'What you can do now. Opening this recorded nothing, and Contrast contacts nobody.',
  release: 'Release the orders that are ready: they do not wait for this shipment.',
  service: 'Tell customer service which orders due now stay short.',
  copyService: 'Copy a note for customer service',
} as const;

const OPTIONS_IN_PRODUCT = "Options the rules produce, kept in Supply Chain Orchestrator's issue analysis";

/** The workspace put back to its first start, so the shortage waits for a decision whatever ran before on this start. */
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

interface Step {
  from: number;
  to: number;
  gainedDueNow: number;
}

/** The fewest units that free the most orders due now any quantity frees, as the page reads the packs answer. */
function dueNowFreed(steps: Step[]): { quantity: number; freed: number } | null {
  const most = steps.reduce((n, s) => Math.max(n, s.gainedDueNow), 0);
  if (most === 0) return null;
  return { quantity: steps.find((s) => s.gainedDueNow === most)!.from, freed: most };
}

const count = (n: number) => n.toLocaleString('en-US');
const packs = (n: number) => `${count(n)} ${n === 1 ? 'pack' : 'packs'}`;

// The decision loop needs the last install stage, product_loop, done; the start has already waited for readiness.
async function expectProductLoopDone(request: APIRequestContext) {
  await expect
    .poll(
      async () => {
        const answer = await request.get('api/v1/health/ready').catch(() => null);
        const body = answer ? await answer.json().catch(() => null) : null;
        return body?.stages?.find((s: { stage: string; state: string }) => s.stage === 'product_loop')?.state ?? 'not listed';
      },
      { message: 'install stage product_loop is done', timeout: 30_000 },
    )
    .toBe('done');
}

let episodeId = '';
test.beforeEach(async ({ request }, testInfo) => {
  test.skip(testInfo.project.name !== 'desktop', 'The test decides the shortage on a start of its own, once.');
  await expectProductLoopDone(request);
  await reset(request);
  episodeId = await candyCanesEpisode(request);
});
// The next spec on the same start finds the workspace as a first start leaves it.
test.afterEach(async ({ request }, testInfo) => {
  if (testInfo.project.name === 'desktop') await reset(request);
});

test('not here yet: what to do when the dock says no', async ({ page, browserName }, testInfo) => {
  test.setTimeout(300_000);
  const out = testInfo.project.outputDir;
  mkdirSync(out, { recursive: true });
  await page.goto('./');
  const open = page
    .getByRole('region', { name: 'Shortages' })
    .getByTestId(`shortage-${episodeId}`)
    .getByRole('link', { name: 'See the shortage' });
  await expect(open).toBeVisible({ timeout: 30_000 });
  await open.click();
  const dockCard = page
    .getByRole('radiogroup', { name: OPTIONS_IN_PRODUCT, exact: true })
    .getByRole('radio', { name: /^A Ask the dock/ });
  await expect(dockCard).toBeEnabled({ timeout: 150_000 });
  await dockCard.check();
  // Before the decision it is not offered.
  await expect(page.getByTestId('not-here-yet')).toHaveCount(0);
  await page.getByTestId('decide-button').click();
  const area = page.getByTestId('decision-area');
  await expect(area).toContainText(/Decided \d\d:\d\d \S+: ask the dock/, { timeout: 70_000 });

  // Beside the receipt and the dock's message, shut.
  const row = area.getByTestId('after-row');
  const toggle = row.getByRole('button', { name: WORDS.toggle, exact: true });
  await expect(toggle).toBeVisible();
  await expect(toggle).toHaveAttribute('aria-expanded', 'false');
  await expect(row.getByTestId('next-step')).toHaveText(/^Record receipt of /);
  await expect(row.getByTestId('dock-brief-copy')).toHaveText(DOCK_BRIEF.copyForDock);
  await expect(toggle).toHaveAttribute('data-variant', 'default');
  await expect(page.getByTestId('not-here-panel')).toHaveCount(0);
  // The result and the next step still come into view together, and the decision is still said once.
  expect((await page.locator('.sh-panel').innerText()).match(/Decided \d\d:\d\d/g) ?? [], 'one line says Decided').toHaveLength(1);

  // What the routes answer, for every figure the panel shows.
  const detail = await (await page.request.get(`api/v1/shortages/${episodeId}`)).json();
  const info = await (await page.request.get('api/v1/workspace')).json();
  const board = await (await page.request.get('api/v1/board?tab=due_now')).json();
  const partId: string = detail.shortage.partId;
  const partName: string = detail.shortage.partName;
  const blocked = detail.shortage.figures.blockedOrders;
  const dueNow: number = blocked.overdue + blocked.today;
  const chase = detail.shortage.decisionIssue.options.find((o: { optionId: string }) => o.optionId === 'chase_supplier');
  const ship = detail.evidence.inbound.find((s: { shipmentId: string }) => s.shipmentId === chase.shipmentId);
  const packsQuery = new URLSearchParams({ shipmentId: ship.shipmentId });
  if (info.startOrderId) packsQuery.set('orderId', info.startOrderId);
  const packsAnswer = await (await page.request.get(`api/v1/shortages/${episodeId}/packs?${packsQuery}`)).json();
  const sweep = packsAnswer.packs;

  const posts = { count: 0 };
  const countPost = (r: { method: () => string }) => void (r.method() === 'POST' && (posts.count += 1));
  page.on('request', countPost);
  await toggle.click();
  await expect(toggle).toHaveAttribute('aria-expanded', 'true');
  const panel = page.getByTestId('not-here-panel');
  await expect(panel).toBeVisible();
  await expect(panel.getByRole('heading', { name: WORDS.heading, exact: true })).toBeVisible();
  await expect(panel.getByTestId('not-here-intro')).toHaveText(WORDS.intro);

  // 1. Today's release, with the board's own count.
  const orders: number = board.summary.todaysRelease.orders;
  expect(orders, "today's release counts the ready orders").toBeGreaterThan(0);
  await expect(panel.getByTestId('not-here-release')).toContainText(WORDS.release);
  const review = panel.getByTestId('not-here-release-review');
  await expect(review).toHaveText(`Review today's release (${count(orders)} orders)`);

  // 2. The supplier's message, every figure from the routes.
  const quantity = ship.lines
    .filter((l: { partId: string }) => l.partId === partId)
    .reduce((n: number, l: { quantity: number }) => n + l.quantity, 0);
  const purchaseOrders = [
    ...new Set(ship.lines.map((l: { purchaseOrderId?: string | null }) => l.purchaseOrderId).filter(Boolean)),
  ] as string[];
  const facts = {
    optionId: 'chase_supplier' as const,
    shipmentId: ship.shipmentId,
    purchaseOrders,
    supplierName: ship.supplierName,
    quantity,
    partName,
    committed: ship.committed,
    eta: ship.eta,
    pastCommitted: ship.pastCommitted,
  };
  const shelfLife =
    dueNow > 0
      ? { days: info.rules.shelfLifeDays, lastDay: info.rules.shelfLifeLastDay, keepTo: info.rules.boundaryForPlanningDate }
      : null;
  const head = dockBrief({ ...facts, shelfLife: null });
  const shelf = dockBrief({ ...facts, shelfLife }).slice(head.length).trim();
  const due = dueNowFreed(sweep.steps);
  const lastSafe: number = sweep.firstLoss === null ? sweep.fullQuantity : sweep.firstLoss - 1;
  expect(due, 'the packs answer frees the orders due now').not.toBeNull();
  const cleared =
    due!.freed >= dueNow
      ? dueNow === 1
        ? 'clear our order due now'
        : `clear our ${count(dueNow)} orders due now`
      : `free ${count(due!.freed)} of our ${count(dueNow)} orders due now`;
  const safe =
    lastSafe >= sweep.fullQuantity
      ? `, and all ${count(sweep.fullQuantity)} leave every order that is ready now ready`
      : lastSafe >= 1
        ? `, and up to ${packs(lastSafe)} no order that is ready now becomes short`
        : '';
  const packsLine = `If part of it can come sooner: ${packs(due!.quantity)} would ${cleared}${safe}.`;
  const wantedSupplier = [head, packsLine, shelf].filter(Boolean).join(' ');
  const supplier = panel.getByTestId('not-here-supplier');
  const late = ship.pastCommitted ? `the late ${count(quantity)}` : null;
  if (late)
    await expect(supplier).toContainText(
      `Ask ${ship.supplierName} about ${late} packs: when they come, and how many would help now.`,
    );
  const readsClipboard = browserName === 'chromium';
  if (readsClipboard) await page.context().grantPermissions(['clipboard-read', 'clipboard-write']);
  await supplier.getByRole('button', { name: DOCK_BRIEF.copyForSupplier, exact: true }).click();
  await expect(supplier.getByTestId('not-here-supplier-message-status')).toHaveText(DOCK_BRIEF.copied);
  await expect(supplier.getByRole('textbox', { name: 'The message' })).toHaveValue(wantedSupplier);
  if (readsClipboard) expect(await page.evaluate(() => navigator.clipboard.readText())).toBe(wantedSupplier);

  // 3. The note for customer service: the orders due now that stay short, by store and queue place.
  const shortNow: { customerName: string; position: number }[] = [
    ...(detail.evidence.blockedOrdersByGroup.overdue ?? []),
    ...(detail.evidence.blockedOrdersByGroup.today ?? []),
  ].sort((a, b) => a.position - b.position);
  expect(shortNow.length, 'the answer lists the orders due now that are short').toBe(dueNow);
  const names = shortNow.map((o) => `${o.customerName} (queue ${count(o.position)})`);
  const list = names.length === 1 ? names[0] : `${names.slice(0, -1).join(', ')} and ${names[names.length - 1]}`;
  const short = partName.replace(/\s*\([^)]*\)\s*$/, '').trim().toLowerCase();
  const wantedNote = `${dueNow === 1 ? '1 order due now is short' : `${count(dueNow)} orders due now are short`} of ${short} and cannot be packed until more arrive: ${list}. The packs we expected have not arrived yet.`;
  const service = panel.getByTestId('not-here-service');
  await expect(service).toContainText(WORDS.service);
  await service.getByRole('button', { name: WORDS.copyService, exact: true }).click();
  await expect(service.getByTestId('not-here-service-note-status')).toHaveText(DOCK_BRIEF.copied);
  await expect(service.getByRole('textbox', { name: 'The note' })).toHaveValue(wantedNote);
  page.off('request', countPost);
  expect(posts.count, 'opening it and copying from it send nothing').toBe(0);
  writeFileSync(join(out, 'not-here-yet.txt'), `${wantedSupplier}\n\n${wantedNote}\n`);
  await panel.screenshot({ path: join(out, 'not-here-yet-panel.png') });
  await page.screenshot({ path: join(out, 'not-here-yet-1280.png') });
  await page.emulateMedia({ colorScheme: 'dark' });
  await page.screenshot({ path: join(out, 'not-here-yet-1280-dark.png') });
  await page.emulateMedia({ colorScheme: 'light' });

  // Nothing was recorded by any of it: the decision stands, and nothing is released.
  const after = await (await page.request.get(`api/v1/shortages/${episodeId}`)).json();
  expect(after.shortage.state).toBe('action_outstanding');
  const releasesBefore = (await (await page.request.get('api/v1/releases')).json()).items.length;

  // The release opens the board's own review of today's release, with the focus given back to its button on close.
  await review.click();
  const dialog = page.getByRole('dialog');
  await expect(dialog).toBeVisible({ timeout: 15_000 });
  await expect(dialog.getByTestId('release-review-totals')).toBeVisible();
  await page.screenshot({ path: join(out, 'not-here-yet-review.png') });
  await page.keyboard.press('Escape');
  await expect(dialog).toHaveCount(0);
  await expect(page.getByTestId('review-today')).toBeFocused();
  expect((await (await page.request.get('api/v1/releases')).json()).items.length, 'nothing was released').toBe(releasesBefore);
});
