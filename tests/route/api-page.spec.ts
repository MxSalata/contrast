import { test, expect, type APIRequestContext, type BrowserContext, type Page } from '@playwright/test';
import { mkdirSync, readFileSync } from 'node:fs';
import { join } from 'node:path';

// The instance's own API page, through the real gateway. "footer": the board's foot links to it; it opens on the call
// its description names, filled in from the description's examples; one press of Send answers 200 with this
// instance's answer to the judges' guide's request, the reference's lot; the same call stands under Send as a curl
// command with this instance's whole address; a local start says that it asks for no sign-in; a call of another
// method has no Send, and its command carries its method, the change header and the body of its example; every
// request stays on the page's origin and no policy is broken; screenshots at 1280 by 800 in both colour schemes.
// "home link": the mark and the API's name are one link back to the board, one tab stop with the page's focus ring in
// both colour schemes, named in words with no dash, and "Back to Contrast" stays.
// "phone": the page at phone width never scrolls sideways. "fresh visitor": on a demo start, a browser that has
// never opened the board is told beside Send, before any press, that this browser has no session yet, with the link
// to the board; once the board has been opened, Send answers 200.
//
// The expected answer is read by key from the reference calculation's outputs in tests/reference/, and the call's
// title, fields and examples from the description the instance serves, never written into this file.

const pagePath = process.env.CONTRAST_PAGE_PATH || '/contrast/';
const referenceDir = process.env.CONTRAST_REFERENCE_DIR || join(__dirname, '..', 'reference');

// The page's own sentences, as it writes them.
const SEND = 'Send';
const SESSION_NONE = "This page uses this browser's session, and this browser has none yet.";
const UNSENT_METHOD = 'This page sends GET requests only. To make this call, copy the command below.';
const NO_SIGN_IN = 'No sign-in on this install.';

interface Parameter {
  name: string;
  in: string;
  example?: unknown;
  $ref?: string;
}
interface Description {
  info: { title: string; 'x-api-page': { firstCall: string; label: string; app: { name: string; address: string } } };
  paths: Record<string, Record<string, { operationId?: string; summary?: string; parameters?: Parameter[] }>>;
}
interface LotExample {
  label: string;
  example: {
    partId: string;
    quantity: number;
    shipDateForPlanning: string;
    requestedShipDate: string | null;
    result: string;
    lot: { lotId: string } | null;
  };
}

async function description(request: APIRequestContext): Promise<Description> {
  const answer = await request.get('api/v1/openapi.json');
  expect(answer.status(), 'the instance serves its description').toBe(200);
  return (await answer.json()) as Description;
}

/** The call the description's key names, with its path and the parameters that carry an example. */
function firstCall(doc: Description) {
  const id = doc.info['x-api-page'].firstCall;
  for (const [path, item] of Object.entries(doc.paths))
    for (const [method, op] of Object.entries(item))
      if (op.operationId === id)
        return {
          path,
          method,
          summary: op.summary ?? '',
          examples: (op.parameters ?? []).filter((p) => p.example !== undefined).map((p) => [p.name, String(p.example)]),
        };
  throw new Error(`the description has no operation ${id}`);
}

/** Waits until the instance reports itself ready, so a first start still in its stages is not met half made. */
async function expectReady(request: APIRequestContext) {
  await expect
    .poll(async () => (await request.get('api/v1/health/ready').catch(() => null))?.status() ?? 0, {
      timeout: 600_000,
      intervals: [2_000, 5_000],
      message: 'the instance answers ready',
    })
    .toBe(200);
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

async function policyBreaks(page: Page): Promise<string[]> {
  return page.evaluate(() => (window as unknown as { policyBreaks?: string[] }).policyBreaks ?? []);
}

/** The system's colour scheme switched, the page seen to follow it, and a screenshot when a path is given. */
async function shot(page: Page, scheme: 'light' | 'dark', path?: string) {
  await page.emulateMedia({ colorScheme: scheme });
  await expect(page.locator('html')).toHaveAttribute('data-mantine-color-scheme', scheme);
  if (path) await page.screenshot({ path });
}

test('footer', async ({ browser, baseURL }, testInfo) => {
  test.skip(testInfo.project.name === 'phone', 'The page is checked at 1280 by 800 here.');
  test.setTimeout(660_000);
  const out = testInfo.project.outputDir;
  mkdirSync(out, { recursive: true });
  const origin = new URL(baseURL!).origin;
  const context = await browser.newContext({ baseURL, viewport: { width: 1280, height: 800 }, colorScheme: 'light' });
  try {
    const addresses = await watch(context);
    const consoleBreaks: string[] = [];
    context.on('console', (m) => {
      if (/Content Security Policy/i.test(m.text())) consoleBreaks.push(m.text());
    });
    const board = await context.newPage();
    await expectReady(board.request);
    const doc = await description(board.request);
    const call = firstCall(doc);

    // The board, then the link at its foot, which says it is for developers and opens the API page in a new tab, so
    // the board stays as it was in its own.
    await board.goto(pagePath);
    await expect(board.getByTestId('board-summary')).toBeVisible({ timeout: 60_000 });
    const link = board.getByRole('contentinfo').getByRole('link', { name: 'For developers: API (opens a new tab)', exact: true });
    await expect(link).toHaveAttribute('target', '_blank');
    const [page] = await Promise.all([context.waitForEvent('page'), link.click()]);
    await expect(page).toHaveURL(/\/contrast\/api\/v1\/docs\/(#.*)?$/);
    await expect(board.getByTestId('board-summary')).toBeVisible();
    await expect(page.getByRole('heading', { level: 1 })).toHaveText(doc.info.title);
    await expect(page).toHaveTitle(doc.info.title);

    // The first call, filled in from the description's examples.
    const main = page.getByRole('main');
    await expect(main.getByText(doc.info['x-api-page'].label, { exact: true })).toBeVisible();
    await expect(page.getByRole('heading', { level: 2, name: call.summary })).toBeVisible();
    expect(call.examples.length, 'the first call has parameter examples').toBeGreaterThan(0);
    for (const [name, value] of call.examples) await expect(main.getByLabel(name, { exact: false })).toHaveValue(value);
    // The same call as a command to copy, with this instance's own address; and on a local start, no sign-in.
    const asked = new URLSearchParams(call.examples as string[][]).toString();
    await expect(main.getByTestId('curl')).toHaveText(`curl "${origin}/contrast/api/v1${call.path}?${asked}"`);
    await expect(main.locator('.sign-in')).toHaveText(NO_SIGN_IN);
    for (const scheme of ['light', 'dark'] as const) await shot(page, scheme, join(out, `api-page-before-${scheme}-1280x800.png`));
    await shot(page, 'light');

    // One press, and the instance's own answer: the reference's lot for the guide's request.
    const query = Object.fromEntries(call.examples);
    const expected = (JSON.parse(readFileSync(join(referenceDir, 'extras.json'), 'utf8')).lotExamples as LotExample[]).find(
      (e) =>
        e.label === 'friday' &&
        e.example.partId === query.part &&
        String(e.example.quantity) === query.quantity &&
        e.example.shipDateForPlanning === query.shipDate &&
        (e.example.requestedShipDate === null || e.example.requestedShipDate === query.shipDate),
    );
    expect(expected, "the reference works the guide's request").toBeTruthy();
    const answered = page.waitForResponse((r) => new URL(r.url()).pathname === `/contrast/api/v1${call.path}`);
    const send = main.getByRole('button', { name: SEND, exact: true });
    await send.click();
    const answer = await answered;
    expect(answer.request().method()).toBe('GET');
    expect(answer.status()).toBe(200);
    const status = page.getByTestId('status');
    await expect(status).toHaveText(/^200 OK · \d+ ms · [\d.]+ KB · application\/json$/, { timeout: 30_000 });
    const shown = JSON.parse((await page.getByTestId('answer-body').textContent()) ?? '');
    expect(shown.result).toBe(expected!.example.result);
    expect(shown.lot?.lotId ?? null).toBe(expected!.example.lot?.lotId ?? null);
    expect(shown).toEqual(await answer.json());
    // The answer stands in its own box, its long lines wrapped inside it; the example is folded under its heading.
    const box = page.getByTestId('answer-body');
    expect(await box.evaluate((el) => el.scrollWidth - el.clientWidth), 'no line runs past the answer box').toBeLessThanOrEqual(0);
    await expect(page.getByTestId('answer-head')).toHaveText('Answer from this instance');
    await expect(page.getByTestId('example')).not.toHaveAttribute('open', /.*/);
    for (const box of [await send.boundingBox(), await status.boundingBox()]) {
      expect(box, 'Send and the status line are drawn').not.toBeNull();
      expect(box!.y + box!.height, 'inside the first screen').toBeLessThanOrEqual(800);
    }
    for (const scheme of ['light', 'dark'] as const) await shot(page, scheme, join(out, `api-page-answer-${scheme}-1280x800.png`));

    // A call of another method shows its shape and the one line, and no Send.
    const post = page.getByRole('navigation', { name: 'Calls' }).getByRole('link').filter({ hasText: /^POST/ }).first();
    await post.click();
    await expect(main.getByTestId('unsent')).toHaveText(UNSENT_METHOD);
    await expect(main.getByRole('button', { name: SEND, exact: true })).toHaveCount(0);
    await expect(main.getByTestId('curl')).toHaveText(
      new RegExp(`^curl -X POST "${origin}/contrast/api/v1/[^"]+" -H "X-Contrast-Request: 1"`),
    );
    await expect(main.getByText('Changes:', { exact: true })).toBeVisible();
    await expect(main.getByText('Undo:', { exact: true })).toBeVisible();

    // Nothing left the origin, and no policy was broken.
    const elsewhere = addresses.filter((a) => new URL(a.url).origin !== origin);
    expect(elsewhere, 'requests to another origin').toEqual([]);
    expect(await policyBreaks(page), 'policy reports').toEqual([]);
    expect(consoleBreaks, 'policy messages').toEqual([]);
    const fromPage = addresses.filter((a) => a.url.startsWith(`${origin}/contrast/api/v1/`) && a.method !== 'GET');
    expect(
      fromPage.filter((a) => !a.url.endsWith('/contrast/api/v1/workspace')),
      'the only change asked for is the board making its visit',
    ).toEqual([]);
  } finally {
    await context.close();
  }
});

test('phone', async ({ page }, testInfo) => {
  test.skip(testInfo.project.name !== 'phone', 'The page is checked at phone width here.');
  test.setTimeout(660_000);
  await expectReady(page.request);
  await page.goto(`${pagePath}api/v1/docs/`);
  await expect(page.getByRole('button', { name: SEND, exact: true })).toBeVisible({ timeout: 30_000 });
  const out = testInfo.project.outputDir;
  mkdirSync(out, { recursive: true });
  // The phone's own width, then the narrowest width the page is made for.
  for (const width of [page.viewportSize()!.width, 360]) {
    await page.setViewportSize({ width, height: page.viewportSize()!.height });
    const widths = await page.evaluate(() => [document.documentElement.scrollWidth, window.innerWidth]);
    expect(widths[0], `no sideways scroll at ${width} px`).toBeLessThanOrEqual(widths[1]);
    await page.screenshot({ path: join(out, `api-page-phone-${width}.png`) });
  }
});

test('fresh visitor', async ({ browser, baseURL }, testInfo) => {
  test.skip(testInfo.project.name === 'phone', 'The page is checked at desktop width here.');
  test.setTimeout(660_000);
  const out = testInfo.project.outputDir;
  mkdirSync(out, { recursive: true });
  const origin = new URL(baseURL!).origin;
  // The public demo's edge writes the visitor's address itself; a demo start without it reads it from this header.
  const context = await browser.newContext({
    baseURL,
    viewport: { width: 1280, height: 800 },
    extraHTTPHeaders: { 'X-Forwarded-For': '198.51.100.88' },
  });
  try {
    const addresses = await watch(context);
    const page = await context.newPage();
    await expectReady(page.request);
    const doc = await description(page.request);
    const app = doc.info['x-api-page'].app;

    // A browser that has never opened the board: the page's session read answers 401 on a demo start.
    const sessionRead = page.waitForResponse((r) => new URL(r.url()).pathname === '/contrast/api/v1/workspace');
    await page.goto(`${pagePath}api/v1/docs/`);
    const read = await sessionRead;
    test.skip(read.status() !== 401, 'A start that is not a demo has no visitor session to miss.');
    const note = page.getByTestId('session-note');
    await expect(note).toContainText(SESSION_NONE);
    await expect(note).toContainText(`Opening ${app.name} first gives it one:`);
    const link = note.getByRole('link', { name: `Open ${app.name}` });
    await expect(link).toHaveAttribute('href', new URL(app.address, `${origin}/contrast/api/v1/openapi.json`).href);
    await expect(page.getByTestId('status')).toHaveText('');
    await page.screenshot({ path: join(out, 'api-page-fresh-visitor-1280x800.png') });
    expect(
      addresses.filter((a) => a.method !== 'GET'),
      'the page itself starts no visit',
    ).toEqual([]);

    // The board, opened once from the link, gives this browser its visit; then one press answers 200.
    const [board] = await Promise.all([context.waitForEvent('page'), link.click()]);
    await expect(board.getByTestId('board-summary')).toBeVisible({ timeout: 60_000 });
    await board.close();
    await page.bringToFront();
    await page.getByRole('main').getByRole('button', { name: SEND, exact: true }).click();
    await expect(page.getByTestId('status')).toHaveText(/^200 OK · /, { timeout: 30_000 });
    await expect(note).toHaveCount(0);
    await page.screenshot({ path: join(out, 'api-page-fresh-visitor-after-board-1280x800.png') });
    expect(addresses.filter((a) => new URL(a.url).origin !== origin), 'requests to another origin').toEqual([]);
    expect(await policyBreaks(page), 'policy reports').toEqual([]);
  } finally {
    await context.close();
  }
});

test('this instance', async ({ browser, baseURL }, testInfo) => {
  test.skip(testInfo.project.name === 'phone', 'The page is checked at 1280 by 800 here.');
  test.setTimeout(660_000);
  const out = testInfo.project.outputDir;
  mkdirSync(out, { recursive: true });
  const origin = new URL(baseURL!).origin;
  const context = await browser.newContext({
    baseURL,
    viewport: { width: 1280, height: 800 },
    colorScheme: 'light',
    extraHTTPHeaders: { 'X-Forwarded-For': '198.51.100.89' },
  });
  try {
    const addresses = await watch(context);
    const board = await context.newPage();
    await expectReady(board.request);
    // "Next lot to use" for an ingredient other than the one of the description's own example, opened from the board.
    await board.goto(pagePath);
    await expect(board.getByTestId('board-summary')).toBeVisible({ timeout: 60_000 });
    const workspace = await (await board.request.get('api/v1/workspace')).json();
    const exampled = new URLSearchParams(String(workspace.links.lotApiExample).split('?')[1]).get('part');
    const other = (workspace.parts as { partId: string; partName: string }[]).find((p) => p.partId !== exampled)!;
    await board.goto(`${pagePath}#/next-lot?part=${encodeURIComponent(other.partId)}&quantity=1`);
    const view = board.getByRole('dialog', { name: 'Next lot to use' });
    await expect(view.getByTestId('next-lot-request')).toContainText(other.partName, { timeout: 60_000 });
    const asked = addresses.length;
    const [page] = await Promise.all([context.waitForEvent('page'), view.getByTestId('next-lot-api-page').click()]);
    await expect(page).toHaveURL(new RegExp(`/contrast/api/v1/docs/#getNextLot\\?part=${other.partId}&`));
    // The call is sent on arrival: this instance's own answer for that ingredient, under its heading, before the
    // description's example, which is folded after it.
    const body = page.getByTestId('answer-body');
    await expect(body).toContainText(new RegExp(`"partId":\\s*"${other.partId}"`), { timeout: 30_000 });
    await expect(page.getByTestId('answer-head')).toHaveText('Answer from this instance');
    await expect(page.getByTestId('status')).toHaveText(/^200 OK · /);
    const example = page.getByTestId('example');
    expect(await example.getAttribute('open'), 'the example is folded').toBeNull();
    expect(
      await body.evaluate((b, e) => !!(b.compareDocumentPosition(e!) & Node.DOCUMENT_POSITION_FOLLOWING), await example.elementHandle()),
      'the example comes after the answer',
    ).toBe(true);
    await shot(page, 'light', join(out, 'api-page-arrival-1280x800-light.png'));
    await shot(page, 'dark', join(out, 'api-page-arrival-1280x800-dark.png'));
    // The API page asked for nothing but GET requests on the page's own origin.
    const fromPage = addresses.slice(asked);
    expect(fromPage.filter((a) => a.method !== 'GET'), 'the page sends GET requests only').toEqual([]);
    expect(fromPage.filter((a) => new URL(a.url).origin !== origin), 'requests to another origin').toEqual([]);
    expect(await policyBreaks(page), 'policy reports').toEqual([]);
  } finally {
    await context.close();
  }
});

test('home link', async ({ browser, baseURL }, testInfo) => {
  test.skip(testInfo.project.name === 'phone', "The keyboard's way to the mark and the name is checked at 1280 by 800.");
  test.setTimeout(240_000);
  for (const colorScheme of ['light', 'dark'] as const) {
    const context = await browser.newContext({ baseURL, viewport: { width: 1280, height: 800 }, colorScheme });
    try {
      const page = await context.newPage();
      await expectReady(page.request);
      await page.goto(`${pagePath}api/v1/docs/`);
      // The mark and the API's name are one link to the board, named in words with no dash.
      const home = page.getByRole('banner').locator('a.home');
      await expect(home).toHaveCount(1, { timeout: 30_000 });
      await expect(home).toHaveAccessibleName(/^Contrast API\s*, back to Contrast$/);
      await expect(home.locator('img')).toHaveCount(1);
      await expect(home.getByRole('heading', { level: 1 })).toHaveText('Contrast API');
      expect(new URL((await home.getAttribute('href'))!, page.url()).pathname).toBe(pagePath);
      // The keyboard stops on it once, with the page's focus ring, which stands out from the row behind it.
      let stops = 0;
      for (let press = 0; press < 4; press += 1) {
        await page.keyboard.press('Tab');
        if (await home.evaluate((el) => el === document.activeElement || el.contains(document.activeElement))) {
          stops += 1;
          await expect(home, `the first stop inside is the link itself, ${colorScheme}`).toBeFocused();
          const ring = await home.evaluate((el) => {
            const shade = (colour: string) => {
              const [r, g, b] = (colour.match(/[\d.]+/g) ?? []).slice(0, 3).map((v) => {
                const c = Number(v) / 255;
                return c <= 0.03928 ? c / 12.92 : ((c + 0.055) / 1.055) ** 2.4;
              });
              return 0.2126 * r + 0.7152 * g + 0.0722 * b;
            };
            const style = getComputedStyle(el);
            const ring = shade(style.outlineColor);
            const behind = shade(getComputedStyle(el.closest('.top')!).backgroundColor);
            return {
              shown: el.matches(':focus-visible'),
              style: style.outlineStyle,
              width: parseFloat(style.outlineWidth),
              contrast: (Math.max(ring, behind) + 0.05) / (Math.min(ring, behind) + 0.05),
            };
          });
          expect(ring.shown, `the ring is shown for the keyboard, ${colorScheme}`).toBe(true);
          expect(ring.style, `the ring's line, ${colorScheme}`).toBe('solid');
          expect(ring.width, `the ring's width, ${colorScheme}`).toBeGreaterThanOrEqual(2);
          expect(ring.contrast, `the ring against the row, ${colorScheme}`).toBeGreaterThanOrEqual(3);
          await page.screenshot({ path: join(testInfo.project.outputDir, `api-home-focus-${colorScheme}.png`), clip: { x: 0, y: 0, width: 1280, height: 160 } });
        }
      }
      expect(stops, `one tab stop for the mark and the name, ${colorScheme}`).toBe(1);
      // "Back to Contrast" stays; either link opens the board.
      await expect(page.getByRole('banner').getByRole('link', { name: 'Back to Contrast', exact: true })).toBeVisible();
      await home.click();
      await expect(page.getByTestId('board-summary')).toBeVisible({ timeout: 60_000 });
    } finally {
      await context.close();
    }
  }
});
