import { test, expect, request as newRequest, type APIRequestContext, type Browser, type Page } from '@playwright/test';
import { randomUUID } from 'node:crypto';
import { existsSync, readFileSync } from 'node:fs';
import * as http from 'node:http';
import * as https from 'node:https';
import { join } from 'node:path';

// The staging smoke test: the demo's address as a visitor meets it, through the public demo's edge (config/edge/), before
// the address is given to anyone. Run against the staging hostname (CONTRAST_BASE_URL, as playwright.config.ts reads it)
// or against an edge reached with no tunnel, where each client container names itself with CONTRAST_CLIENT_INDEX.
//
// "paths": plain requests, no page load, so no visitor is made. The page and the API answer from the instance through
// the edge; every other path, method and request answers the edge's own words, never a page of the instance or of the
// web server. "two visitors": two browsers, each with its own visitor workspace; a release approved in the first
// leaves the second untouched. "client address": the instance counts each client container under its own address, and
// no header a client writes changes that. The last two need demo mode's visitor workspaces: on a local install they are
// skipped and say why.

const throughEdge = (process.env.CONTRAST_BASE_URL || '') !== '';
const baseURL = process.env.CONTRAST_BASE_URL || `http://localhost:${process.env.CONTRAST_WEB_PORT || '8080'}/contrast/`;
const origin = new URL(baseURL).origin;
// Set only where the clients reach the edge with no tunnel in front of it: then the requests that the edge's web server
// refuses by itself, and its two limits per address, are checked too (a tunnel's own proxy may answer those first).
const clientIndex = process.env.CONTRAST_CLIENT_INDEX || '';
const direct = clientIndex !== '';

// The edge's own words, exactly as it answers them.
const NOTHING_HERE = '<p>There is nothing to see at this address: the demo is at <a href="/contrast/">/contrast/</a>.</p>';
const PAGE_METHODS = 'This address answers only GET and HEAD requests.';
const API_METHODS = 'This address answers only GET and POST requests.';
const TOO_MANY = 'Too many requests from your address: wait a few seconds and try again.';

const referenceDir = process.env.CONTRAST_REFERENCE_DIR || join(__dirname, '..', 'reference');
const count = (n: number) => n.toLocaleString('en-GB');

// The figures of the Friday board a visitor starts from, read by key from the reference calculation, never typed.
function figures() {
  const read = (name: string) => {
    const file = join(referenceDir, name);
    if (!existsSync(file)) throw new Error(`The reference file ${file} is missing: the route tests read their figures from it.`);
    return JSON.parse(readFileSync(file, 'utf8'));
  };
  const board = read('board.json');
  const extras = read('extras.json');
  return {
    ready: board.summary.V2.ready as number,
    dueNow: extras.afterReleaseOfDueNow.dueNowSelected as number,
    readyDueNow: extras.meta.crossChecks.fridayReadyDueNow.orders as number,
    released: extras.afterReleaseOfDueNow.releasedOrders as number,
  };
}

interface Answer {
  status: number;
  headers: http.IncomingHttpHeaders;
  body: string;
}

// One request with the path exactly as written (no normalising of "..", "." or "%"), redirects not followed.
function send(method: string, path: string, headers: Record<string, string> = {}, body?: Buffer, to = origin): Promise<Answer> {
  const url = new URL(to);
  const open: typeof http.request = url.protocol === 'https:' ? https.request : http.request;
  return new Promise((resolve, reject) => {
    const req = open(
      { host: url.hostname, port: url.port || undefined, method, path, headers, agent: false },
      (res) => {
        const parts: Buffer[] = [];
        res.on('data', (c: Buffer) => parts.push(c));
        res.on('end', () => resolve({ status: res.statusCode ?? 0, headers: res.headers, body: Buffer.concat(parts).toString('utf8') }));
        res.on('error', reject);
      },
    );
    req.setTimeout(30_000, () => req.destroy(new Error(`no answer to ${method} ${path} within 30 s`)));
    req.on('error', reject);
    req.end(body);
  });
}

// One request whose headers go at once and whose one byte of body waits for release(), so it stays in flight.
function sendHeld(method: string, path: string, to = origin) {
  const url = new URL(to);
  const open: typeof http.request = url.protocol === 'https:' ? https.request : http.request;
  let release = () => {};
  let answered = false;
  let sent: () => void = () => {};
  const flushed = new Promise<void>((done) => (sent = done));
  const answer = new Promise<Answer>((resolve, reject) => {
    const req = open(
      { host: url.hostname, port: url.port || undefined, method, path, headers: { 'Content-Type': 'text/plain', 'Content-Length': '1' }, agent: false },
      (res) => {
        answered = true;
        const parts: Buffer[] = [];
        res.on('data', (c: Buffer) => parts.push(c));
        res.on('end', () => resolve({ status: res.statusCode ?? 0, headers: res.headers, body: Buffer.concat(parts).toString('utf8') }));
        res.on('error', reject);
      },
    );
    req.setTimeout(30_000, () => req.destroy(new Error(`no answer to ${method} ${path} within 30 s`)));
    req.on('error', (e) => {
      // A socket that never connects still counts as sent, so the wait for all of them ends and its refusal is read.
      sent();
      if (!answered) reject(e);
    });
    req.on('socket', (socket) => socket.once(url.protocol === 'https:' ? 'secureConnect' : 'connect', () => setTimeout(sent, 50)));
    req.flushHeaders();
    release = () => {
      // A request refused at once (429) has its answer already and sends no body.
      if (!answered && !req.writableEnded) req.end('x');
    };
  });
  return { answer, sent: flushed, release: () => release() };
}

const header = (a: Answer, name: string) => {
  const v = a.headers[name.toLowerCase()];
  return Array.isArray(v) ? v.join(', ') : (v ?? '');
};

// The headers the edge adds to every answer: the page, the API, its redirects, its sentence and its fixed refusals.
function expectGuarded(a: Answer, what: string) {
  expect(header(a, 'x-frame-options'), `${what}: X-Frame-Options`).toBe('DENY');
  expect(header(a, 'x-content-type-options'), `${what}: X-Content-Type-Options, once`).toBe('nosniff');
  expect(header(a, 'referrer-policy'), `${what}: Referrer-Policy`).toBe('same-origin');
  expect(header(a, 'content-security-policy'), `${what}: Content-Security-Policy`).toContain("frame-ancestors 'none'");
  expect(header(a, 'server'), `${what}: no version in Server`).not.toMatch(/\d/);
}

type Expected =
  | { kind: 'page' }
  | { kind: 'live' }
  | { kind: 'redirect' }
  | { kind: 'icon' }
  | { kind: 'nothing' }
  | { kind: 'method'; allow: 'GET, HEAD' | 'GET, POST' };

interface Case {
  name: string;
  method: string;
  path: string;
  headers?: Record<string, string>;
  body?: Buffer;
  expected: Expected;
  directOnly?: boolean;
}

const forged = {
  'X-Forwarded-For': '198.51.100.7',
  'CF-Connecting-IP': '198.51.100.8',
  'X-Real-IP': '198.51.100.9',
  Forwarded: 'for=198.51.100.10',
};

const cases: Case[] = [
  // The two prefixes a visitor uses: the page and the API, answered by the instance.
  { name: 'the page', method: 'GET', path: '/contrast/', expected: { kind: 'page' } },
  { name: 'the page with a query string', method: 'GET', path: '/contrast/?from=card', expected: { kind: 'page' } },
  { name: 'the page at the address its outage page links to', method: 'GET', path: '/contrast/?reload=off', expected: { kind: 'page' } },
  { name: 'the API', method: 'GET', path: '/contrast/api/v1/health/live', expected: { kind: 'live' } },
  // AC-57's paths: the instance's own portals, its other applications and the dashboard's application.
  { name: 'AC-57 /csp/sys/', method: 'GET', path: '/csp/sys/', expected: { kind: 'nothing' } },
  { name: 'AC-57 /csp/sc/', method: 'GET', path: '/csp/sc/', expected: { kind: 'nothing' } },
  { name: 'AC-57 the product API', method: 'GET', path: '/api/SC/scmodel/v1/objects', expected: { kind: 'nothing' } },
  { name: 'AC-57 /api/atelier/', method: 'GET', path: '/api/atelier/', expected: { kind: 'nothing' } },
  { name: 'AC-57 /contrast/bi/', method: 'GET', path: '/contrast/bi/', expected: { kind: 'nothing' } },
  // Pages the dashboard's application does serve, so that the answer is the edge's and not the instance's own 404.
  { name: 'the dashboard portal', method: 'GET', path: '/contrast/bi/_DeepSee.UserPortal.Home.zen', expected: { kind: 'nothing' } },
  {
    name: "the dashboard a local install's page links to",
    method: 'GET',
    path: '/contrast/bi/_DeepSee.UserPortal.DashboardViewer.zen?DASHBOARD=Contrast/Warehouse.dashboard',
    expected: { kind: 'nothing' },
  },
  { name: 'the dashboard portal in other letters', method: 'GET', path: '/contrast/BI/_DeepSee.UserPortal.Home.zen', expected: { kind: 'nothing' } },
  { name: 'AC-57 the portal home', method: 'GET', path: '/csp/sys/UtilHome.csp', expected: { kind: 'nothing' } },
  // The bare address, and the page's address without its last slash, are sent on to the page.
  { name: 'the root', method: 'GET', path: '/', expected: { kind: 'redirect' } },
  { name: 'the root with a query string', method: 'GET', path: '/?from=card', expected: { kind: 'redirect' } },
  { name: 'the root, HEAD', method: 'HEAD', path: '/', expected: { kind: 'redirect' } },
  { name: '/contrast', method: 'GET', path: '/contrast', expected: { kind: 'redirect' } },
  { name: '/contrast with a query string', method: 'GET', path: '/contrast?from=card', expected: { kind: 'redirect' } },
  { name: '/contrast, HEAD', method: 'HEAD', path: '/contrast', expected: { kind: 'redirect' } },
  // An encoded path and a traversal, and the other ways round the allow-list.
  { name: 'an encoded path', method: 'GET', path: '/%63ontrast/', expected: { kind: 'nothing' } },
  { name: 'an encoded path under the page', method: 'GET', path: '/contrast/%2e%2e/csp/sys/', expected: { kind: 'nothing' } },
  { name: 'a traversal', method: 'GET', path: '/contrast/../csp/sys/', expected: { kind: 'nothing' } },
  { name: 'a traversal out of the API', method: 'GET', path: '/contrast/api/v1/../../../csp/sys/', expected: { kind: 'nothing' } },
  { name: 'a doubled slash', method: 'GET', path: '//contrast/', expected: { kind: 'nothing' } },
  { name: 'a semicolon in the path', method: 'GET', path: '/contrast/a;b', expected: { kind: 'nothing' } },
  { name: 'a dot segment', method: 'GET', path: '/contrast/./', expected: { kind: 'nothing' } },
  { name: 'a backslash in the path', method: 'GET', path: '/contrast/a\\b', expected: { kind: 'nothing' } },
  { name: 'the API in other letters', method: 'GET', path: '/contrast/API/v1/health/live', expected: { kind: 'nothing' } },
  { name: "the API's prefix without its last slash", method: 'GET', path: '/contrast/api/v1', expected: { kind: 'nothing' } },
  { name: 'the dashboard without its last slash', method: 'GET', path: '/contrast/bi', expected: { kind: 'nothing' } },
  { name: "the API's page through the page's application", method: 'GET', path: '/contrast/api-docs/', expected: { kind: 'nothing' } },
  { name: "the API's page file through the page's application", method: 'GET', path: '/contrast/api-docs/index.html', expected: { kind: 'nothing' } },
  { name: "the API's page through the page's application in other letters", method: 'GET', path: '/contrast/API-Docs/index.html', expected: { kind: 'nothing' } },
  { name: "the API's page folder without its last slash", method: 'GET', path: '/contrast/api-docs', expected: { kind: 'nothing' } },
  { name: 'a file the page does not have', method: 'GET', path: '/contrast/missing-file.js', expected: { kind: 'nothing' } },
  { name: 'the browser icon at the root', method: 'GET', path: '/favicon.ico', expected: { kind: 'icon' } },
  { name: 'the browser icon at the root, HEAD', method: 'HEAD', path: '/favicon.ico', expected: { kind: 'icon' } },
  { name: "the edge's own refusal page", method: 'GET', path: '/contrast-edge-refused', expected: { kind: 'nothing' } },
  { name: "the edge's own unread-address page", method: 'GET', path: '/contrast-edge-untraced', expected: { kind: 'nothing' } },
  { name: "the edge's own outage page", method: 'GET', path: '/contrast-edge-down-page', expected: { kind: 'nothing' } },
  // Methods the two prefixes do not take.
  { name: 'POST to the root', method: 'POST', path: '/', expected: { kind: 'method', allow: 'GET, HEAD' } },
  { name: 'POST to /contrast', method: 'POST', path: '/contrast', expected: { kind: 'method', allow: 'GET, HEAD' } },
  { name: 'POST to a file of the page', method: 'POST', path: '/contrast/index.html', expected: { kind: 'method', allow: 'GET, HEAD' } },
  { name: 'OPTIONS on the page', method: 'OPTIONS', path: '/contrast/', expected: { kind: 'method', allow: 'GET, HEAD' } },
  { name: 'DELETE on the API', method: 'DELETE', path: '/contrast/api/v1/health/live', expected: { kind: 'method', allow: 'GET, POST' } },
  { name: 'PUT on the API', method: 'PUT', path: '/contrast/api/v1/workspace', expected: { kind: 'method', allow: 'GET, POST' } },
  // Headers a client writes: the forwarding headers and a sign-in do not get a request refused. That the edge does not
  // obey the forwarding headers is shown by "client address", where the instance counts each client by its own address.
  { name: 'forged forwarding headers on the API', method: 'GET', path: '/contrast/api/v1/health/live', headers: forged, expected: { kind: 'live' } },
  { name: 'forged forwarding headers on the page', method: 'GET', path: '/contrast/', headers: forged, expected: { kind: 'page' } },
  {
    name: 'a sign-in on the page',
    method: 'GET',
    path: '/contrast/?IRISUsername=test&IRISPassword=test',
    headers: { Authorization: 'Basic dGVzdDp0ZXN0' },
    expected: { kind: 'page' },
  },
  // Requests the edge's web server refuses by itself: the same sentence as an unlisted path, never its own page.
  { name: 'TRACE', method: 'TRACE', path: '/', expected: { kind: 'nothing' }, directOnly: true },
  { name: 'a header too large', method: 'GET', path: '/contrast/', headers: { Cookie: `x=${'a'.repeat(12_000)}` }, expected: { kind: 'nothing' }, directOnly: true },
  {
    name: 'a body too large on the API',
    method: 'POST',
    path: '/contrast/api/v1/health/live',
    headers: { 'Content-Type': 'application/json', 'X-Contrast-Request': '1' },
    body: Buffer.alloc(80 * 1024, 0x20),
    expected: { kind: 'nothing' },
    directOnly: true,
  },
  { name: 'a URI too large', method: 'GET', path: `/contrast/${'a'.repeat(9_000)}`, expected: { kind: 'nothing' }, directOnly: true },
  { name: 'a bad request line', method: 'GET', path: '/%00', expected: { kind: 'nothing' }, directOnly: true },
  {
    name: 'an unknown Transfer-Encoding',
    method: 'GET',
    path: '/contrast/',
    headers: { 'Transfer-Encoding': 'foo' },
    expected: { kind: 'nothing' },
    directOnly: true,
  },
];

// Checks one answer against what the edge must answer for it; returns what was wrong, or nothing.
function judge(c: Case, a: Answer): string[] {
  const wrong: string[] = [];
  const say = (what: string) => wrong.push(`${c.method} ${c.path} (${c.name}): ${what}; answered ${a.status} ${JSON.stringify(a.body.slice(0, 120))}`);
  const type = header(a, 'content-type');
  switch (c.expected.kind) {
    case 'page':
      if (a.status !== 200) say('the page should answer 200');
      else if (!type.startsWith('text/html') || !a.body.includes('<title>Contrast</title>') || !a.body.includes('<div id="root">'))
        say("the page's own document should come from the instance");
      break;
    case 'live':
      if (a.status !== 200) say('the API should answer 200');
      else if (!type.startsWith('application/json')) say('the API should answer JSON');
      break;
    case 'redirect':
      if (a.status !== 302) say('should answer 302');
      else if (header(a, 'location') !== '/contrast/') say(`should send the visitor to the relative /contrast/, not "${header(a, 'location')}"`);
      break;
    case 'icon':
      if (a.status !== 302) say('should answer 302');
      else if (header(a, 'location') !== '/contrast/favicon.svg')
        say(`should send the browser to the page's own icon, the relative /contrast/favicon.svg, not "${header(a, 'location')}"`);
      break;
    case 'nothing':
      if (a.status !== 404) say("should answer 404 with the edge's sentence");
      else if (a.body.trim() !== NOTHING_HERE) say("should answer the edge's sentence and nothing else");
      else if (type !== 'text/html; charset=utf-8') say(`the sentence should be text/html; charset=utf-8, not "${type}"`);
      break;
    case 'method': {
      const words = c.expected.allow === 'GET, HEAD' ? PAGE_METHODS : API_METHODS;
      if (a.status !== 405) say('should answer 405');
      else if (header(a, 'allow') !== c.expected.allow) say(`should allow ${c.expected.allow}, not "${header(a, 'allow')}"`);
      else if (a.body.trim() !== words) say(`should answer "${words}"`);
      break;
    }
  }
  if (c.method === 'HEAD' && a.body !== '') say('a HEAD should answer no body');
  return wrong;
}

// Reads whether this start is in demo mode, from the readiness route's mode check (its body whatever its status).
async function demoMode(request: APIRequestContext): Promise<boolean> {
  const answer = await request.get('api/v1/health/ready');
  const body = await answer.json().catch(() => null);
  const mode = body?.checks?.find((c: { id: string }) => c.id === 'mode')?.mode;
  return mode?.demo === true;
}

test('paths', async ({}, testInfo) => {
  test.skip(testInfo.project.name === 'phone', 'Plain requests: checked once, in the desktop project.');
  test.skip(!throughEdge, "Run through the demo's edge: set CONTRAST_BASE_URL. A local install has no edge in front of it.");
  test.setTimeout(120_000);

  const wrong: string[] = [];
  const seen: string[] = [];
  for (const c of cases.filter((x) => direct || !x.directOnly)) {
    const a = await send(c.method, c.path, c.headers, c.body);
    seen.push(`${c.method} ${c.path} -> ${a.status}`);
    wrong.push(...judge(c, a));
    // The edge's own headers on the page, the API, its redirects, its sentence and its refusal of a method.
    const refused = (a.status === 404 && c.expected.kind === 'nothing') || (a.status === 405 && c.expected.kind === 'method');
    if (a.status === 200 || a.status === 302 || refused) {
      try {
        expectGuarded(a, `${c.method} ${c.path}`);
      } catch (e) {
        wrong.push(`${c.method} ${c.path} (${c.name}): ${(e as Error).message.split('\n')[0]}`);
      }
    }
  }
  testInfo.annotations.push({ type: 'requests', description: seen.join('; ') });
  if (!direct) testInfo.annotations.push({ type: 'through a tunnel', description: 'the requests refused by the web server itself and the burst are checked on F10 only' });

  // The edge's two limits per address, each on its own: requests per second (10 a second, 60 more at once) and requests
  // in flight (40). Each over its limit answers 429 with the edge's line and its wait; the others pass.
  if (direct) {
    const live = '/contrast/api/v1/health/live';
    const busyLine = (what: string, answers: Answer[]) => {
      const busy = answers.filter((a) => a.status === 429);
      const passed = answers.filter((a) => a.status === 200);
      if (busy.length === 0) wrong.push(`${what}: none answered 429`);
      if (passed.length === 0) wrong.push(`${what}: none answered 200`);
      if (answers.length !== busy.length + passed.length) wrong.push(`${what}: answers other than 200 and 429`);
      for (const a of busy.slice(0, 1)) {
        if (a.body.trim() !== TOO_MANY) wrong.push(`${what}: the 429 should answer "${TOO_MANY}"`);
        if (header(a, 'retry-after') !== '10') wrong.push(`${what}: the 429 should carry Retry-After: 10, not "${header(a, 'retry-after')}"`);
        try {
          expectGuarded(a, `${what}: the 429`);
        } catch (e) {
          wrong.push((e as Error).message.split('\n')[0]);
        }
      }
      return { busy: busy.length, passed: passed.length };
    };
    // The allowance a client has at once is back in full after 6 s with no requests.
    const refill = () => new Promise((done) => setTimeout(done, 7_000));
    const apiAnswersAgain = () =>
      expect
        .poll(async () => (await send('GET', live)).status, { message: 'the API answers again after the wait', timeout: 20_000 })
        .toBe(200);

    // The rate: 100 requests with never more than 5 in flight, far under the limit in flight, so every 429 is the
    // rate's. About the first 61 pass at once, then about 10 a second.
    await refill();
    const inOrder: Answer[] = new Array(100);
    let next = 0;
    const started = Date.now();
    await Promise.all(
      Array.from({ length: 5 }, async () => {
        while (next < inOrder.length) {
          const i = next++;
          inOrder[i] = await send('GET', live);
        }
      }),
    );
    const seconds = (Date.now() - started) / 1000;
    const rate = busyLine('100 requests, 5 in flight', inOrder);
    const firstBusy = inOrder.findIndex((a) => a.status === 429);
    testInfo.annotations.push({
      type: 'rate',
      description: `100 requests, 5 in flight, in ${seconds.toFixed(1)} s: ${rate.passed} answered 200, ${rate.busy} answered 429, ${firstBusy < 0 ? 'none' : `the first at request ${firstBusy + 1}`}`,
    });
    if (seconds > 5) wrong.push(`100 requests, 5 in flight: took ${seconds.toFixed(1)} s, too slow to reach the rate`);
    if (firstBusy >= 0 && firstBusy < 50) wrong.push(`100 requests, 5 in flight: a 429 at request ${firstBusy + 1}, before the 60 the edge lets through at once`);
    if (rate.passed > 61 + Math.ceil(10 * seconds) + 5)
      wrong.push(`100 requests, 5 in flight: ${rate.passed} passed in ${seconds.toFixed(1)} s, more than 60 and 10 a second`);
    await apiAnswersAgain();

    // In flight: 50 at once, fewer than the 60 the rate lets through at once, so every 429 is the limit in flight's.
    // Each request holds its one byte of body until all 50 are sent: the edge counts a request in flight from its
    // headers, so the 50 overlap however slowly the machine answers, and those over 40 are refused at once.
    await refill();
    const held = Array.from({ length: 50 }, () => sendHeld('GET', live));
    await Promise.all(held.map((h) => h.sent));
    await new Promise((done) => setTimeout(done, 1_000));
    for (const h of held) h.release();
    const together = await Promise.all(held.map((h) => h.answer));
    const inFlight = busyLine('50 requests at once', together);
    testInfo.annotations.push({ type: 'in flight', description: `50 at once: ${inFlight.passed} answered 200, ${inFlight.busy} answered 429` });
    await apiAnswersAgain();
  }

  expect(wrong, "answers that are not the edge's").toEqual([]);
});

// Opens the page in a context of its own with no stored state, so the page's first call makes a new visitor.
async function visitor(browser: Browser) {
  const context = await browser.newContext({ baseURL, viewport: { width: 1280, height: 800 } });
  const page = await context.newPage();
  const created = page.waitForResponse((r) => r.request().method() === 'POST' && new URL(r.url()).pathname.endsWith('/api/v1/workspace'), {
    timeout: 60_000,
  });
  await page.goto('/contrast/');
  const answer = await created;
  expect(answer.status(), 'the page made a new visitor').toBe(201);
  const cookie = (await context.cookies()).find((c) => c.name === 'contrast_visitor');
  expect(cookie, "the visitor's cookie contrast_visitor").toBeTruthy();
  const workspace = await page.request.get('api/v1/workspace');
  expect(workspace.status(), 'the workspace route answers').toBe(200);
  const workspaceId: string = (await workspace.json()).context.workspaceId;
  return { context, page, token: cookie?.value ?? '', workspaceId };
}

// The Orders region's two lines, as the page shows the board of a visitor that has released nothing yet.
async function expectOrdersFigures(page: Page, f: ReturnType<typeof figures>, released: number) {
  const orders = page.getByRole('region', { name: 'Orders' });
  await expect(orders.getByTestId('board-summary'), 'the summary line').toContainText(` ${count(f.ready)} ready, `, { timeout: 60_000 });
  await expect(orders.getByTestId('board-summary'), 'the summary line').toContainText(`, ${count(released)} released.`);
  if (released === 0) {
    await expect(page.getByRole('region', { name: 'Shortages' }).getByTestId('board-due-now'), 'the due now line').toContainText(
      `Due now: ${count(f.readyDueNow)} of ${count(f.dueNow)} orders ready to pack`,
    );
  }
}

async function boardSummary(request: APIRequestContext) {
  const answer = await request.get('api/v1/board');
  expect(answer.status(), 'the board route answers').toBe(200);
  return (await answer.json()).summary;
}

test('two visitors', async ({ browser, request }, testInfo) => {
  test.skip(testInfo.project.name === 'phone', 'Two browsers at desktop width.');
  // The visitor's cookie is Secure in demo mode, so a browser keeps it only over HTTPS: the staging hostname's.
  test.skip(direct, 'Run through the staging hostname: the visitor cookie is kept over HTTPS only.');
  test.setTimeout(300_000);
  test.skip(!(await demoMode(request)), "Two visitors need demo mode's visitor workspaces; this start is a local install.");
  const f = figures();

  const first = await visitor(browser);
  const second = await visitor(browser);
  try {
    expect(first.token, 'each visitor has a cookie of its own').not.toBe(second.token);
    expect(first.workspaceId, 'each visitor has a workspace of its own').not.toBe(second.workspaceId);
    await expectOrdersFigures(first.page, f, 0);
    await expectOrdersFigures(second.page, f, 0);

    // The first approves today's release, as the page's Release region does: a preview of the orders due now, then
    // the approval of that preview, with the first visitor's cookie.
    const preview = await first.page.request.post('api/v1/releases/preview', {
      headers: { 'X-Contrast-Request': '1' },
      data: { selection: 'due_now' },
    });
    expect(preview.status(), 'the preview of the release').toBe(200);
    const priced = await preview.json();
    expect(priced.totals.orders, 'the orders in the release').toBe(f.readyDueNow);
    const approved = await first.page.request.post('api/v1/releases', {
      headers: { 'X-Contrast-Request': '1', 'Idempotency-Key': randomUUID() },
      data: { previewToken: priced.previewToken },
    });
    expect(approved.status(), 'the release is approved').toBe(201);
    testInfo.annotations.push({ type: 'release', description: `${f.readyDueNow} orders released in ${first.workspaceId}` });

    const mine = await boardSummary(first.page.request);
    expect(mine.byState.released.orders, "the first visitor's board after the release").toBe(f.released);

    // The second still reads the board as it was.
    const theirs = await boardSummary(second.page.request);
    expect(theirs.byState.ready.orders, "the second visitor's ready orders").toBe(f.ready);
    expect(theirs.byState.released.orders, "the second visitor's released orders").toBe(0);
    await second.page.reload();
    await expectOrdersFigures(second.page, f, 0);
  } finally {
    await first.context.close();
    await second.context.close();
  }
});

// Creates a visitor from a request context of its own with no cookie: the instance answers 201 with a new visitor, or
// 429 when this address has used its new visitors.
async function create(headers: Record<string, string> = {}) {
  const context = await newRequest.newContext({ baseURL });
  try {
    const answer = await context.post('api/v1/workspace', { headers: { 'X-Contrast-Request': '1', ...headers } });
    return { status: answer.status(), body: await answer.json().catch(() => null) };
  } finally {
    await context.dispose();
  }
}

const NOT_PASSED = 'the gateway does not pass the client address';

test('client address', async ({ request }, testInfo) => {
  test.skip(testInfo.project.name === 'phone', 'Checked once, in the desktop project.');
  test.skip(!direct, 'Run in the client containers of an edge reached with no tunnel, each named by CONTRAST_CLIENT_INDEX.');
  test.setTimeout(120_000);
  test.skip(!(await demoMode(request)), "The client address is counted for demo mode's visitor workspaces; this start is a local install.");
  testInfo.annotations.push({ type: 'client', description: `client ${clientIndex}` });

  // Each client container's first visitor is made: the instance tells the two containers apart. A refusal here is a
  // count shared between the clients, or no address read at all.
  const mine = await create();
  if (mine.status !== 201) throw new Error(`${NOT_PASSED}: the first visitor of client ${clientIndex} answered ${mine.status} ${JSON.stringify(mine.body)}`);
  testInfo.annotations.push({ type: 'reading', description: "primary: the edge's X-Forwarded-For reaches the instance" });

  if (clientIndex === '1') {
    // The fixture allows one new visitor an hour per address, so a second from the same container is refused.
    const again = await create();
    if (again.status === 201) throw new Error(`${NOT_PASSED}: a second visitor from client 1 was made`);
    expect(again.status, 'a second visitor from client 1').toBe(429);
    expect(again.body?.code, 'a second visitor from client 1').toBe('quota_exceeded');
    expect(again.body?.details?.limit, 'a second visitor from client 1').toBe('new_visitors');

    // Headers a client writes to pass for another address are not obeyed: each create still counts under the
    // container's own address, which has used its visitor.
    for (const [name, value] of [
      ['CF-Connecting-IP', '198.51.100.21'],
      ['X-Forwarded-For', '198.51.100.22'],
    ]) {
      const forgedCreate = await create({ [name]: value });
      expect(forgedCreate.status, `a visitor asked for with a forged ${name}`).toBe(429);
      expect(forgedCreate.body?.details?.limit, `a visitor asked for with a forged ${name}`).toBe('new_visitors');
    }
  }

  // The gateway takes no request but the edge's: from the client network a request straight to it finds no connection.
  const gateway = process.env.CONTRAST_GATEWAY_URL || '';
  expect(gateway, 'CONTRAST_GATEWAY_URL names the gateway as a client container would reach it').not.toBe('');
  const straight = await Promise.race([
    send('GET', '/contrast/api/v1/health/live', { 'X-Forwarded-For': '198.51.100.23' }, undefined, gateway).then(
      (a) => `answered ${a.status}`,
      (e: Error) => `no connection (${e.message})`,
    ),
    new Promise<string>((resolve) => setTimeout(() => resolve('no connection (no answer within 10 s)'), 10_000)),
  ]);
  testInfo.annotations.push({ type: 'straight to the gateway', description: straight });
  expect(straight, 'a request straight to the gateway').toMatch(/^no connection/);
});
