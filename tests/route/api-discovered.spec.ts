import { test, expect, type BrowserContext, type Page } from '@playwright/test';
import { mkdirSync, readFileSync } from 'node:fs';
import { join } from 'node:path';

// Contrast's API as the instance itself discovers it from the route map, through the real gateway. "discovered": the
// described page's one line leads to the discovered page; there the call for the next lot of one part is found in the
// list, a part is entered, and one press of Send answers 200 with this instance's lot for it, the reference's; the
// discovered page's own line leads back. On a demo start a browser with no visit is first told beside Send that it has
// none, and opens the board once from that line. Every request stays on the page's origin and no policy is broken.
//
// The expected lot is read by key from the reference calculation's outputs in tests/reference/, and the page's words
// for the two lines from the descriptions the instance serves, never written into this file.

const pagePath = process.env.CONTRAST_PAGE_PATH || '/contrast/';
const referenceDir = process.env.CONTRAST_REFERENCE_DIR || join(__dirname, '..', 'reference');

// The page's own sentences, as it writes them.
const SEND = 'Send';
const SESSION_NONE = "This page uses this browser's session, and this browser has none yet.";

interface Key {
  firstCall: string;
  label: string;
  app: { name: string };
  also: { text: string; address: string };
}
interface Description {
  info: { title: string; 'x-api-page': Key };
  paths: Record<string, Record<string, { operationId?: string; parameters?: { name: string; in: string }[] }>>;
}
interface LotExample {
  label: string;
  example: {
    partId: string;
    quantity: number;
    requestedShipDate: string | null;
    result: string;
    lot: { lotId: string } | null;
  };
}

/** Waits until the instance reports itself ready, so a first start still in its stages is not met half made. */
async function expectReady(page: Page) {
  await expect
    .poll(async () => (await page.request.get('api/v1/health/ready').catch(() => null))?.status() ?? 0, {
      timeout: 600_000,
      intervals: [2_000, 5_000],
      message: 'the instance answers ready',
    })
    .toBe(200);
}

async function description(page: Page, path: string): Promise<Description> {
  const answer = await page.request.get(path);
  expect(answer.status(), `the instance serves ${path}`).toBe(200);
  return (await answer.json()) as Description;
}

/** Every address a page asks for, and every policy it breaks, from the first request on. */
async function watch(context: BrowserContext) {
  const addresses: { method: string; url: string }[] = [];
  context.on('request', (r) => addresses.push({ method: r.method(), url: r.url() }));
  await context.addInitScript(() => {
    const seen: string[] = [];
    (window as unknown as { policyBreaks: string[] }).policyBreaks = seen;
    document.addEventListener('securitypolicyviolation', (e) => seen.push(`${e.violatedDirective} ${e.blockedURI}`));
  });
  return addresses;
}

test('discovered', async ({ browser, baseURL }, testInfo) => {
  test.skip(testInfo.project.name === 'phone', 'The page is checked at desktop width here.');
  test.setTimeout(660_000);
  const out = testInfo.project.outputDir;
  mkdirSync(out, { recursive: true });
  const origin = new URL(baseURL!).origin;
  // The public demo's edge writes the visitor's address itself; a demo start without it reads it from this header.
  const context = await browser.newContext({
    baseURL,
    viewport: { width: 1280, height: 800 },
    extraHTTPHeaders: { 'X-Forwarded-For': '198.51.100.89' },
  });
  try {
    const addresses = await watch(context);
    const page = await context.newPage();
    await expectReady(page);
    const described = await description(page, 'api/v1/openapi.json');
    const discovered = await description(page, 'api/v1/discovered/openapi.json');
    const key = discovered.info['x-api-page'];

    // The call, as the instance discovered it: the part in its path, and no other parameter.
    const found = Object.entries(discovered.paths).find(([, item]) => item.get?.operationId === key.firstCall);
    expect(found, 'the discovered description has the first call it names').toBeTruthy();
    const [path, item] = found!;
    expect(path).toBe('/parts/{partId}/next-lot');
    expect(item.get?.parameters).toEqual([expect.objectContaining({ name: 'partId', in: 'path' })]);

    // The described page's one line leads to the discovered page, and that page's one line leads back.
    await page.goto(`${pagePath}api/v1/docs/`);
    await page.getByRole('link', { name: described.info['x-api-page'].also.text, exact: true }).click();
    await expect(page).toHaveURL(/\/contrast\/api\/v1\/discovered\/docs\/(#.*)?$/);
    await expect(page.getByRole('heading', { level: 1 })).toHaveText(discovered.info.title);
    // Its first lines say which call of the described page it leaves out, and its one list of calls takes no heading.
    await expect(page.getByText(/It lists one call fewer than the described page: GET \/openapi\.json/)).toBeVisible();
    await expect(page.getByRole('navigation', { name: 'Calls' }).getByRole('heading')).toHaveCount(0);
    await expect(page.getByRole('link', { name: key.also.text, exact: true })).toHaveAttribute(
      'href',
      new URL(key.also.address, origin).href,
    );

    // The call found in the list, a part entered.
    const example = (JSON.parse(readFileSync(join(referenceDir, 'extras.json'), 'utf8')).lotExamples as LotExample[]).find(
      (e) => e.label === 'friday' && e.example.quantity === 1 && e.example.requestedShipDate === null && e.example.lot,
    );
    expect(example, 'the reference works one unit of a part on the planning date').toBeTruthy();
    const part = example!.example.partId;
    await page
      .getByRole('navigation', { name: 'Calls' })
      .getByRole('link', { name: `GET ${path}`, exact: true })
      .click();
    const main = page.getByRole('main');
    await expect(main.getByText(key.label, { exact: true })).toBeVisible();
    const field = main.getByLabel('partId', { exact: false });
    await expect(field).toHaveValue('');
    await field.fill(part);

    // On a demo start the page says first that this browser has no visit, and the board gives it one.
    const note = page.getByTestId('session-note');
    const session = (await page.request.get('api/v1/workspace')).status();
    if (session === 401) {
      await expect(note).toContainText(SESSION_NONE);
      await expect(page.getByTestId('status')).toHaveText('');
      await page.screenshot({ path: join(out, 'api-discovered-no-visit-1280x800.png') });
      const [board] = await Promise.all([
        context.waitForEvent('page'),
        note.getByRole('link', { name: `Open ${key.app.name}` }).click(),
      ]);
      await expect(board.getByTestId('board-summary')).toBeVisible({ timeout: 60_000 });
      await board.close();
      await page.bringToFront();
    } else {
      await expect(note).toHaveCount(0);
    }

    // One press, and the instance's own answer: the reference's lot for the part.
    const answered = page.waitForResponse(
      (r) => new URL(r.url()).pathname === `/contrast/api/v1/parts/${part}/next-lot`,
    );
    await main.getByRole('button', { name: SEND, exact: true }).click();
    const answer = await answered;
    expect(answer.request().method()).toBe('GET');
    expect(answer.status()).toBe(200);
    await expect(page.getByTestId('status')).toHaveText(/^200 OK · \d+ ms · [\d.]+ KB · application\/json$/, {
      timeout: 30_000,
    });
    const shown = JSON.parse((await page.getByTestId('answer-body').textContent()) ?? '');
    expect(shown.partId).toBe(part);
    expect(shown.result).toBe(example!.example.result);
    expect(shown.lot?.lotId ?? null).toBe(example!.example.lot!.lotId);
    expect(shown).toEqual(await answer.json());
    await page.screenshot({ path: join(out, 'api-discovered-answer-1280x800.png') });

    // Nothing left the origin, no policy was broken, and the page itself changed nothing.
    expect(
      addresses.filter((a) => new URL(a.url).origin !== origin),
      'requests to another origin',
    ).toEqual([]);
    expect(
      await page.evaluate(() => (window as unknown as { policyBreaks?: string[] }).policyBreaks ?? []),
      'policy reports',
    ).toEqual([]);
    expect(
      addresses.filter((a) => a.method !== 'GET' && !a.url.endsWith('/contrast/api/v1/workspace')),
      'the only change asked for is the board making its visit',
    ).toEqual([]);
  } finally {
    await context.close();
  }
});
