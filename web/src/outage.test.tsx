// The page while it cannot reach Contrast: one line under the header, after a grace of 3 seconds, for reads that fail at
// the network, with a gateway's 502, 503 or 504, or with the web server's own 404 page, kept per read; one loop that
// asks a safe read until Contrast answers, then "Updating." until what is on screen has been read again; never the
// workspace's start, never a press's failure.
import { act, fireEvent, render, screen, waitFor, within } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { useState } from 'react';
import { afterEach, describe, expect, it, vi } from 'vitest';
import { App } from '@/App';
import { QueryClientProvider, useQuery, type QueryClient } from '@tanstack/react-query';
import { ApiError } from '@/api/client';
import { createQueryClient } from '@/api/hooks';
import { useReachLine } from '@/api/reach';
import { gate, mockApi } from '@/devmock/testing';

afterEach(() => {
  vi.useRealTimers();
  vi.unstubAllGlobals();
  window.location.hash = '';
  localStorage.clear();
});

const WAIT = 20_000;
const CANNOT_REACH = 'This page cannot reach Contrast just now. It shows what it last read and keeps trying.';
const UPDATING = 'Updating.';
const EDGE_DOWN = 'The demo is not answering just now: try again in a minute.';
const LAKEVIEW = 'ee05a91c-f442-4a86-847b-0d0cd7c277d9';

type Sent = { path: string; method: string; at: number; cid: string | null }[];
type Pick = (
  path: string,
  method: string,
  pass: () => Promise<Response>,
) => Promise<Response> | Response | null;

/**
 * The whole page on the development data at `hash`, with `pick` asked first for every request: what it answers is the
 * answer (`pass` sends the request on to the development data), and null passes it on. Returns the requests sent.
 */
function pageWith(pick: Pick, hash = '#/') {
  mockApi();
  const inner = globalThis.fetch;
  const sent: Sent = [];
  vi.stubGlobal('fetch', async (input: RequestInfo | URL, init?: RequestInit) => {
    const url = new URL(
      typeof input === 'string' || input instanceof URL ? String(input) : input.url,
      'http://localhost',
    );
    const path = url.pathname.replace('/contrast/api/v1', '');
    const method = (init?.method ?? 'GET').toUpperCase();
    sent.push({ path, method, at: Date.now(), cid: new Headers(init?.headers).get('X-Correlation-Id') });
    return (await pick(path, method, () => inner(input, init))) ?? inner(input, init);
  });
  document.documentElement.lang = 'en-GB';
  window.scrollTo = () => {};
  window.location.hash = hash;
  client = createQueryClient();
  render(<App client={client} />);
  return sent;
}

/** The store of answers of the page last opened. */
let client: QueryClient;

/** The workflow tasks asked again, as their poll does, while the board shows what it last read. */
const readTasksAgain = () => act(async () => void client.invalidateQueries({ queryKey: ['tasks'] }));

type Kind = 'network' | 404 | 502 | 503 | 504;

/**
 * A failure of one kind: a connection that fails, a gateway's page, the edge's own sentence with Retry-After, or the
 * web server's own 404 page, which answers every call once Contrast is uninstalled from the instance.
 */
function failure(kind: Kind): Response {
  if (kind === 'network') throw new TypeError('Failed to fetch');
  if (kind === 503)
    return new Response(`${EDGE_DOWN}\n`, {
      status: 503,
      headers: { 'Content-Type': 'text/plain; charset=utf-8', 'Retry-After': '30' },
    });
  return new Response('<html><body>Gateway</body></html>', {
    status: kind,
    headers: { 'Content-Type': 'text/html' },
  });
}

/** Every text the line has shown, with its moment, from now on; '' for an empty line. */
function watchLine() {
  const seen: { text: string; at: number }[] = [];
  const now = () => screen.getByTestId('reach-line').textContent ?? '';
  const note = () => {
    const text = now();
    if (seen.length === 0 || seen[seen.length - 1].text !== text) seen.push({ text, at: Date.now() });
  };
  note();
  const watch = new MutationObserver(note);
  watch.observe(document.body, { childList: true, subtree: true, characterData: true });
  return { seen, now, stop: () => watch.disconnect() };
}

const starts = (sent: Sent) => sent.filter((r) => r.path === '/workspace' && r.method === 'POST');

async function step(ms: number) {
  await act(() => vi.advanceTimersByTimeAsync(ms));
}

describe('a read that fails once', () => {
  it('shows no line when it answers on its retry', async () => {
    vi.useFakeTimers({ shouldAdvanceTime: true });
    const user = userEvent.setup({ advanceTimers: vi.advanceTimersByTime });
    let refusals = 0;
    pageWith((path, method) =>
      path === '/board' && method === 'GET' && refusals-- > 0 ? failure('network') : null,
    );
    expect(await screen.findByTestId('board-summary', {}, { timeout: WAIT })).toBeInTheDocument();
    const line = watchLine();
    refusals = 1;
    await user.click(screen.getByRole('tab', { name: /^Next 7 days\b/ }));
    for (let i = 0; i < 20; i += 1) await step(500);
    line.stop();
    expect(line.seen.map((s) => s.text)).toEqual(['']);
    expect(screen.queryByTestId('board-error')).toBeNull();
  }, 60_000);
});

describe('an outage of every request', () => {
  const kinds: Kind[] = ['network', 404, 502, 503, 504];
  // A failure the read asks again within the grace leaves no line after a short outage. The edge's 503 asks for 30
  // seconds first, and a 404 is not asked again by the read: the web server's own page says Contrast is not there.
  const askedAgainSoon = (kind: Kind) => kind !== 503 && kind !== 404;
  const lengths = [2, 20, 60];
  for (const kind of kinds)
    for (const seconds of lengths)
      it(`with ${kind === 'network' ? 'failed connections' : kind} for ${seconds} s: ${
        seconds === 2 && askedAgainSoon(kind) ? 'no line' : 'the line, then the page by itself'
      }, and never the start`, async () => {
        vi.useFakeTimers({ shouldAdvanceTime: true });
        const down = { from: Infinity, until: -Infinity };
        const sent = pageWith(() =>
          Date.now() >= down.from && Date.now() < down.until ? failure(kind) : null,
        );
        expect(await screen.findByTestId('board-summary', {}, { timeout: WAIT })).toBeInTheDocument();
        const line = watchLine();
        down.from = Date.now();
        down.until = down.from + seconds * 1000;
        // A read that the outage meets: the tasks' (the header's count), asked again as their poll does.
        await readTasksAgain();
        let keptWhileDown = true;
        for (let t = 0; t < seconds * 1000 + 45_000; t += 500) {
          await step(500);
          if (Date.now() < down.until && !screen.queryByTestId('board-summary')) keptWhileDown = false;
          if (Date.now() > down.until + 1_000 && line.now() === '' && line.seen.length > 1) break;
        }
        line.stop();
        const texts = line.seen.map((s) => s.text);
        // What the page last read stays on it.
        expect(keptWhileDown).toBe(true);
        // The loop and the reads never send the workspace's start.
        expect(starts(sent)).toHaveLength(1);
        expect(line.now()).toBe('');
        if (seconds === 2 && askedAgainSoon(kind)) {
          expect(texts).toEqual(['']);
          return;
        }
        const shown = line.seen.find((s) => s.text === CANNOT_REACH);
        expect(shown).toBeDefined();
        // Never before the grace of 3 seconds.
        expect(shown!.at - down.from).toBeGreaterThanOrEqual(3_000);
        expect(texts.every((t) => t === '' || t === CANNOT_REACH || t === UPDATING)).toBe(true);
        // Gone by itself once Contrast answers: within the loop's beat, or the edge's Retry-After of 30 seconds. Not
        // before the outage ends; on a slow machine the line may go in the very millisecond it ends, so the two stamps
        // may be equal.
        const gone = line.seen[line.seen.length - 1].at;
        expect(gone).toBeGreaterThanOrEqual(down.until);
        expect(gone - Math.max(down.until, shown!.at)).toBeLessThanOrEqual(kind === 503 ? 33_000 : 9_000);
        expect(screen.getByTestId('board-summary')).toBeInTheDocument();
      }, 120_000);
});

describe('the line follows each read on its own', () => {
  it('keeps the line when a read sent before the outage answers late', async () => {
    vi.useFakeTimers({ shouldAdvanceTime: true });
    const user = userEvent.setup({ advanceTimers: vi.advanceTimersByTime });
    const late = gate();
    let held = false;
    const down = { on: false };
    pageWith((path, method, pass) => {
      // The page's first read of its tasks is sent before the outage and answered after it began.
      if (path === '/tasks' && method === 'GET' && !held) {
        held = true;
        return late.closed.then(pass);
      }
      return down.on && method === 'GET' ? failure('network') : null;
    });
    expect(await screen.findByTestId('board-summary', {}, { timeout: WAIT })).toBeInTheDocument();
    expect(held).toBe(true);
    down.on = true;
    await user.click(screen.getByRole('tab', { name: /^Next 7 days\b/ }));
    for (let i = 0; i < 8; i += 1) await step(500);
    expect(screen.getByTestId('reach-line')).toHaveTextContent(CANNOT_REACH);
    late.open();
    for (let i = 0; i < 4; i += 1) await step(500);
    expect(screen.getByTestId('reach-line')).toHaveTextContent(CANNOT_REACH);
    down.on = false;
    for (let i = 0; i < 20 && screen.getByTestId('reach-line').textContent !== ''; i += 1) await step(500);
    expect(screen.getByTestId('reach-line')).toHaveTextContent(/^$/);
  }, 60_000);

  it("drops a panel's failure when the panel closes", async () => {
    vi.useFakeTimers({ shouldAdvanceTime: true });
    const down = { on: false };
    pageWith(
      (path, method) =>
        down.on && method === 'GET' && path.startsWith('/orders/') ? failure('network') : null,
      `#/orders/${LAKEVIEW}`,
    );
    await waitFor(() => expect(client.getQueryData(['evidence', 'order', LAKEVIEW])).toBeDefined(), {
      timeout: WAIT,
    });
    // The order's evidence is read again and fails: only that panel's read fails.
    down.on = true;
    await act(async () => void client.invalidateQueries({ queryKey: ['evidence'] }));
    for (let i = 0; i < 10; i += 1) await step(500);
    expect(screen.getByTestId('reach-line')).toHaveTextContent(CANNOT_REACH);
    const line = watchLine();
    await act(async () => {
      window.location.hash = '#/';
    });
    await step(500);
    line.stop();
    expect(screen.getByTestId('reach-line')).toHaveTextContent(/^$/);
    expect(screen.getByTestId('reach-line')).not.toHaveAttribute('role');
    // Gone at once, with nothing read again.
    expect(line.seen.map((s) => s.text)).not.toContain(UPDATING);
  }, 60_000);

  it('drops the failure of a read switched off where it is shown, and asks nothing more for it', async () => {
    vi.useFakeTimers({ shouldAdvanceTime: true });
    // The safe read answers at once; every other read here is the test's own.
    const asked: number[] = [];
    vi.stubGlobal('fetch', async (input: RequestInfo | URL, init?: RequestInit) => {
      const url = typeof input === 'string' || input instanceof URL ? String(input) : input.url;
      if (url.endsWith('/workspace') && (init?.method ?? 'GET') === 'GET') asked.push(Date.now());
      return new Response('{}', { status: 200, headers: { 'Content-Type': 'application/json' } });
    });
    const down = { on: true };
    let healthyReads = 0;
    const refused = () =>
      new ApiError({
        status: 0,
        code: 'no_answer',
        message: 'Failed to fetch',
        correlationId: null,
        details: null,
        retryAfter: null,
      });
    function Shown() {
      const [on, setOn] = useState(true);
      useQuery({
        queryKey: ['switched-off'],
        queryFn: async () => {
          if (down.on) throw refused();
          return 1;
        },
        enabled: on,
        retry: false,
      });
      useQuery({ queryKey: ['healthy'], queryFn: async () => (healthyReads += 1), retry: false });
      const line = useReachLine();
      return (
        <>
          <p data-testid="line">{line ?? ''}</p>
          <button type="button" onClick={() => setOn(false)}>
            Off
          </button>
        </>
      );
    }
    client = createQueryClient();
    render(
      <QueryClientProvider client={client}>
        <Shown />
      </QueryClientProvider>,
    );
    for (let i = 0; i < 8; i += 1) await step(500);
    expect(screen.getByTestId('line')).toHaveTextContent('unreachable');
    // The read is switched off while what shows it stays, and Contrast answers again.
    await act(async () => void fireEvent.click(screen.getByRole('button', { name: 'Off' })));
    down.on = false;
    const readsBefore = healthyReads;
    const askedBefore = asked.length;
    for (let i = 0; i < 120; i += 1) await step(500);
    expect(screen.getByTestId('line')).toHaveTextContent(/^$/);
    // The loop stopped: no safe read every few seconds, and the healthy read is not asked again over and over.
    expect(asked.length - askedBefore).toBeLessThanOrEqual(1);
    expect(healthyReads - readsBefore).toBeLessThanOrEqual(1);
  }, 120_000);

  it('says Updating. until the reads made again have answered, then goes', async () => {
    vi.useFakeTimers({ shouldAdvanceTime: true });
    const user = userEvent.setup({ advanceTimers: vi.advanceTimersByTime });
    const after = gate();
    const state = { down: false, holding: false };
    pageWith((path, method, pass) => {
      if (state.down && method === 'GET') return failure('network');
      if (state.holding && path === '/board' && method === 'GET') return after.closed.then(pass);
      return null;
    });
    expect(await screen.findByTestId('board-summary', {}, { timeout: WAIT })).toBeInTheDocument();
    state.down = true;
    await user.click(screen.getByRole('tab', { name: /^Next 7 days\b/ }));
    for (let i = 0; i < 40; i += 1) await step(500);
    const line = screen.getByTestId('reach-line');
    expect(line).toHaveTextContent(CANNOT_REACH);
    expect(line).toHaveAttribute('role', 'status');
    expect(line).toHaveAttribute('aria-live', 'polite');
    // Contrast answers again, but the board's reads are held: the loop's answer makes the page read again.
    state.down = false;
    state.holding = true;
    for (let i = 0; i < 16 && line.textContent !== UPDATING; i += 1) await step(500);
    expect(line).toHaveTextContent(UPDATING);
    after.open();
    for (let i = 0; i < 10 && line.textContent !== ''; i += 1) await step(500);
    expect(line).toHaveTextContent(/^$/);
    expect(screen.queryByTestId('board-error')).toBeNull();
  }, 60_000);
});

describe('the loop', () => {
  it('asks one safe read about every 5 seconds, follows Retry-After, and never sends the start', async () => {
    vi.useFakeTimers({ shouldAdvanceTime: true });
    const user = userEvent.setup({ advanceTimers: vi.advanceTimersByTime });
    const down = { kind: null as Kind | null };
    const sent = pageWith(() => (down.kind ? failure(down.kind) : null));
    expect(await screen.findByTestId('board-summary', {}, { timeout: WAIT })).toBeInTheDocument();
    const from = sent.length;
    down.kind = 'network';
    await user.click(screen.getByRole('tab', { name: /^Next 7 days\b/ }));
    for (let i = 0; i < 60; i += 1) await step(500);
    // The loop's tries each carry a correlation id of their own; the page's reads share the page load's.
    const pageLoad = sent[0].cid;
    const probes = () =>
      sent.slice(from).filter((r) => r.path === '/workspace' && r.method === 'GET' && r.cid !== pageLoad);
    const beat = probes().map((r) => r.at);
    expect(beat.length).toBeGreaterThanOrEqual(4);
    for (let i = 1; i < beat.length; i += 1) {
      expect(beat[i] - beat[i - 1]).toBeGreaterThanOrEqual(4_400);
      expect(beat[i] - beat[i - 1]).toBeLessThanOrEqual(5_600);
    }
    // The edge's own answer asks for 30 seconds: the loop waits that long.
    down.kind = 503;
    const before = probes().length;
    for (let i = 0; i < 100; i += 1) await step(500);
    const edgeBeat = probes()
      .slice(before)
      .map((r) => r.at);
    expect(edgeBeat.length).toBeGreaterThanOrEqual(2);
    for (let i = 1; i < edgeBeat.length; i += 1)
      expect(edgeBeat[i] - edgeBeat[i - 1]).toBeGreaterThanOrEqual(29_400);
    expect(starts(sent)).toHaveLength(1);
  }, 120_000);

  it('keeps asking when a read answers and fails again while a try is still on its way', async () => {
    vi.useFakeTimers({ shouldAdvanceTime: true });
    // The safe read: the first try is held until the test fails it; later ones fail while Contrast is down.
    const asked: number[] = [];
    const down = { on: true };
    let failFirst: () => void = () => {};
    vi.stubGlobal('fetch', async (input: RequestInfo | URL, init?: RequestInit) => {
      const url = typeof input === 'string' || input instanceof URL ? String(input) : input.url;
      if (url.endsWith('/workspace') && (init?.method ?? 'GET') === 'GET') {
        asked.push(Date.now());
        if (asked.length === 1)
          return new Promise<Response>((_, reject) => {
            failFirst = () => reject(new TypeError('Failed to fetch'));
          });
        if (down.on) throw new TypeError('Failed to fetch');
      }
      return new Response('{}', { status: 200, headers: { 'Content-Type': 'application/json' } });
    });
    const refused = () =>
      new ApiError({
        status: 0,
        code: 'no_answer',
        message: 'Failed to fetch',
        correlationId: null,
        details: null,
        retryAfter: null,
      });
    function Shown() {
      useQuery({
        queryKey: ['flaky'],
        queryFn: async () => {
          if (down.on) throw refused();
          return 1;
        },
        retry: false,
      });
      return <p data-testid="line">{useReachLine() ?? ''}</p>;
    }
    client = createQueryClient();
    render(
      <QueryClientProvider client={client}>
        <Shown />
      </QueryClientProvider>,
    );
    // The line shows after the grace, and the loop's first try is sent and held.
    for (let i = 0; i < 20 && asked.length === 0; i += 1) await step(500);
    expect(screen.getByTestId('line')).toHaveTextContent('unreachable');
    expect(asked).toHaveLength(1);
    // While it is held, the read answers (the line goes), then fails again until the line is back.
    down.on = false;
    await act(async () => void (await client.refetchQueries({ queryKey: ['flaky'] })));
    await step(100);
    expect(screen.getByTestId('line')).toHaveTextContent(/^$/);
    down.on = true;
    await act(async () => void (await client.refetchQueries({ queryKey: ['flaky'] })));
    for (let i = 0; i < 8; i += 1) await step(500);
    expect(screen.getByTestId('line')).toHaveTextContent('unreachable');
    // The held try fails now: it belongs to the earlier spell, and the loop goes on asking for this one.
    await act(async () => failFirst());
    for (let i = 0; i < 60; i += 1) await step(500);
    expect(screen.getByTestId('line')).toHaveTextContent('unreachable');
    expect(asked.length).toBeGreaterThanOrEqual(4);
  }, 120_000);
});

describe('a press while reads fail', () => {
  it("shows the press's own words and no line when its answer is a gateway's page", async () => {
    const user = userEvent.setup();
    let gateway = false;
    pageWith((path, method, pass) =>
      gateway && path === '/releases' && method === 'POST'
        ? pass().then(
            () =>
              new Response('<html><body>Bad gateway</body></html>', {
                status: 502,
                headers: { 'Content-Type': 'text/html' },
              }),
          )
        : null,
    );
    await waitFor(
      () =>
        expect(screen.getByTestId('board-due-now')).toHaveTextContent(
          'Due now: 94 of 97 orders ready to pack, 3 short.',
        ),
      { timeout: WAIT },
    );
    const line = watchLine();
    gateway = true;
    await user.click(
      within(screen.getByRole('region', { name: 'Release' })).getByRole('button', {
        name: /^Review today's release/,
      }),
    );
    const review = await screen.findByRole('dialog', { name: 'Release review' }, { timeout: WAIT });
    await user.click(within(review).getByRole('button', { name: /^Release these [\d,]+ orders$/ }));
    expect(
      await screen.findByText('No answer came, but the orders are released.', {}, { timeout: WAIT }),
    ).toBeInTheDocument();
    await new Promise((done) => setTimeout(done, 4_000));
    line.stop();
    expect(line.seen.map((s) => s.text)).toEqual(['']);
  }, 60_000);
});
