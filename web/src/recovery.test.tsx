// The page recovers by itself from a passing failure: the workspace's start keeps asking for a minute, as long after
// each failure as its Retry-After says; after a failure that does not prove nothing was made it first looks for the
// visit with a safe read and uses one it finds; reads ask again after a refused connection and wait as long as the
// answer's Retry-After says; a refusal in plain text shows its own sentence.
import { act, render, screen, within } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { afterEach, describe, expect, it, vi } from 'vitest';
import { App } from '@/App';
import { ApiError, CHANGE_ANSWER_MS } from '@/api/client';
import { createQueryClient, keys, RETRY_AFTER_MAX_MS } from '@/api/hooks';
import type { WorkspaceCreated } from '@/api/types';
import { mockApi } from '@/devmock/testing';

afterEach(() => {
  vi.useRealTimers();
  vi.unstubAllGlobals();
  window.location.hash = '';
  localStorage.clear();
});

const WAIT = 20_000;
const EDGE_DOWN = 'The demo is not answering just now: try again in a minute.';

type Answer = (path: string, method: string) => Promise<Response> | Response | null;

/**
 * The whole page on the development data, with `first` asked before the mock for every request: what it answers is the
 * answer, and null passes the request on. Returns the requests the page sent, in order, with their times.
 */
function pageWith(first: Answer) {
  mockApi();
  const inner = globalThis.fetch;
  const sent: { path: string; method: string; at: number }[] = [];
  vi.stubGlobal('fetch', async (input: RequestInfo | URL, init?: RequestInit) => {
    const url = new URL(
      typeof input === 'string' || input instanceof URL ? String(input) : input.url,
      'http://localhost',
    );
    const path = url.pathname.replace('/contrast/api/v1', '');
    const method = (init?.method ?? 'GET').toUpperCase();
    sent.push({ path, method, at: Date.now() });
    return (await first(path, method)) ?? inner(input, init);
  });
  document.documentElement.lang = 'en-GB';
  window.scrollTo = () => {};
  window.location.hash = '#/';
  render(<App client={createQueryClient()} />);
  return sent;
}

const plain = (status: number, text: string, headers: Record<string, string> = {}) =>
  new Response(text, { status, headers: { 'Content-Type': 'text/plain; charset=utf-8', ...headers } });

const starts = (sent: { path: string; method: string; at: number }[]) =>
  sent.filter((r) => r.path === '/workspace' && r.method === 'POST');

const statusPolls = (sent: { path: string; method: string; at: number }[]) =>
  sent.filter((r) => r.path === '/workspace' && r.method === 'GET');

const json = (status: number, body: unknown) =>
  new Response(JSON.stringify(body), { status, headers: { 'Content-Type': 'application/json' } });

const NO_VISITOR = {
  code: 'visitor_required',
  message: 'Open the demo page first to get a workspace.',
  correlationId: 'c-000000000000000000000001',
};

describe('the first load after a passing failure', () => {
  it("asks for the workspace again by itself after the edge's 503, as long after as its Retry-After says, says the edge's sentence meanwhile, and draws the board with no press", async () => {
    vi.useFakeTimers({ shouldAdvanceTime: true });
    let refusals = 1;
    const sent = pageWith((path, method) =>
      path === '/workspace' && method === 'POST' && refusals-- > 0
        ? plain(503, EDGE_DOWN, { 'Retry-After': '30' })
        : null,
    );
    // Meanwhile the edge's own sentence, never the installer's "give it a minute".
    const alert = await screen.findByRole('alert', {}, { timeout: WAIT });
    expect(alert).toHaveTextContent(EDGE_DOWN);
    expect(alert).not.toHaveTextContent('give it a minute');
    await act(() => vi.advanceTimersByTimeAsync(31_000));
    expect(await screen.findByTestId('board-summary', {}, { timeout: WAIT })).toBeInTheDocument();
    expect(starts(sent)).toHaveLength(2);
    expect(starts(sent)[1].at - starts(sent)[0].at).toBeGreaterThanOrEqual(29_900);
    // The edge's answer proves nothing was made: the start is sent again with no look for a visit first.
    expect(statusPolls(sent).every((r) => r.at > starts(sent)[1].at)).toBe(true);
  }, 60_000);

  it('asks for the workspace again by itself after a refused connection, with no look for a visit first', async () => {
    let refusals = 2;
    const sent = pageWith((path, method) => {
      if (path === '/workspace' && method === 'POST' && refusals-- > 0)
        throw new TypeError('Failed to fetch');
      return null;
    });
    expect(await screen.findByTestId('board-summary', {}, { timeout: WAIT })).toBeInTheDocument();
    expect(starts(sent)).toHaveLength(3);
    expect(statusPolls(sent).every((r) => r.at >= starts(sent)[2].at)).toBe(true);
  }, 60_000);

  it('keeps asking for at least a minute after refused connections, with growing waits, then leaves Try again', async () => {
    vi.useFakeTimers({ shouldAdvanceTime: true });
    const sent = pageWith((path, method) => {
      if (path === '/workspace' && method === 'POST') throw new TypeError('Failed to fetch');
      return null;
    });
    await act(() => vi.advanceTimersByTimeAsync(70_000));
    const alert = await screen.findByRole('alert', {}, { timeout: WAIT });
    expect(within(alert).getByRole('button', { name: 'Try again' })).toBeInTheDocument();
    const at = starts(sent).map((r) => r.at);
    const waits = at.slice(1).map((t, i) => t - at[i]);
    // 2, 4 and 8 seconds, then 10 each time, each with a little room for a slow machine.
    expect(waits[0]).toBeGreaterThanOrEqual(1_900);
    expect(waits[1]).toBeGreaterThanOrEqual(3_900);
    expect(waits[2]).toBeGreaterThanOrEqual(7_900);
    expect(waits.slice(3).every((w) => w >= 9_900 && w <= 10_500)).toBe(true);
    expect(at[at.length - 1] - at[0]).toBeGreaterThanOrEqual(60_000);
    // Then nothing more by itself.
    const asked = at.length;
    await act(() => vi.advanceTimersByTimeAsync(60_000));
    expect(starts(sent)).toHaveLength(asked);
  }, 60_000);

  it('keeps asking through a restart of 50 seconds and draws the board with no press', async () => {
    vi.useFakeTimers({ shouldAdvanceTime: true });
    const until = Date.now() + 50_000;
    const sent = pageWith((path, method) => {
      if (path === '/workspace' && method === 'POST' && Date.now() < until)
        throw new TypeError('Failed to fetch');
      return null;
    });
    await act(() => vi.advanceTimersByTimeAsync(62_000));
    expect(await screen.findByTestId('board-summary', {}, { timeout: WAIT })).toBeInTheDocument();
    expect(starts(sent).length).toBeGreaterThanOrEqual(6);
  }, 60_000);
});

describe('a start whose answer was lost', () => {
  it('looks for the visit after a start with no answer in its wait, and uses the one it finds: nothing is created again', async () => {
    vi.useFakeTimers({ shouldAdvanceTime: true });
    let first = true;
    const sent = pageWith((path, method) => {
      if (path === '/workspace' && method === 'POST' && first) {
        first = false;
        return new Promise<Response>(() => {});
      }
      return null;
    });
    await act(() => vi.advanceTimersByTimeAsync(CHANGE_ANSWER_MS + 3_000));
    expect(await screen.findByTestId('board-summary', {}, { timeout: WAIT })).toBeInTheDocument();
    expect(starts(sent)).toHaveLength(1);
    expect(statusPolls(sent)[0].at).toBeGreaterThan(starts(sent)[0].at);
    expect(screen.queryByTestId('workspace-expired')).toBeNull();
  }, 60_000);

  it("uses the visit the safe read finds after a gateway's 502, and creates nothing", async () => {
    let gateway = 1;
    const sent = pageWith((path, method) =>
      path === '/workspace' && method === 'POST' && gateway-- > 0 ? plain(502, 'Bad gateway') : null,
    );
    expect(await screen.findByTestId('board-summary', {}, { timeout: WAIT })).toBeInTheDocument();
    expect(starts(sent)).toHaveLength(1);
    const order = sent.filter((r) => r.path === '/workspace').map((r) => r.method);
    expect(order.slice(0, 2)).toEqual(['POST', 'GET']);
  }, 60_000);

  it('sends the start again only when the safe read says this browser has no visit', async () => {
    let gateway = 1;
    let noVisit = 1;
    const sent = pageWith((path, method) => {
      if (path === '/workspace' && method === 'POST' && gateway-- > 0) return plain(504, 'Gateway timeout');
      if (path === '/workspace' && method === 'GET' && noVisit-- > 0) return json(401, NO_VISITOR);
      return null;
    });
    expect(await screen.findByTestId('board-summary', {}, { timeout: WAIT })).toBeInTheDocument();
    const order = sent.filter((r) => r.path === '/workspace').map((r) => r.method);
    expect(order.slice(0, 3)).toEqual(['POST', 'GET', 'POST']);
    expect(starts(sent)).toHaveLength(2);
    // The safe read's "no visitor" is its answer, not the end of the page's visit.
    expect(screen.queryByTestId('workspace-expired')).toBeNull();
  }, 60_000);
});

describe('a read after a passing failure', () => {
  it('asks the board again by itself after a refused connection, and draws it with no press', async () => {
    let refusals = 1;
    const sent = pageWith((path, method) => {
      if (path === '/board' && method === 'GET' && refusals-- > 0) throw new TypeError('Failed to fetch');
      return null;
    });
    expect(await screen.findByTestId('board-summary', {}, { timeout: WAIT })).toBeInTheDocument();
    expect(sent.filter((r) => r.path === '/board').length).toBeGreaterThanOrEqual(2);
    expect(screen.queryByTestId('board-error')).toBeNull();
  }, 60_000);

  it('waits as long as Retry-After says before asking again, up to 30 seconds', () => {
    const retryDelay = createQueryClient().getDefaultOptions().queries!.retryDelay as (
      n: number,
      e: unknown,
    ) => number;
    const limited = (retryAfter: number | null) =>
      new ApiError({
        status: 429,
        code: 'rate_limited',
        message: 'Too many requests from your address: wait a few seconds and try again.',
        correlationId: null,
        details: null,
        retryAfter,
      });
    expect(retryDelay(0, limited(3))).toBe(3_000);
    expect(retryDelay(1, limited(3))).toBe(3_000);
    expect(retryDelay(0, limited(45))).toBe(RETRY_AFTER_MAX_MS);
    expect(RETRY_AFTER_MAX_MS).toBe(30_000);
    expect(retryDelay(0, limited(null))).toBe(1_000);
    expect(retryDelay(1, limited(null))).toBe(2_000);
  });

  it('asks a rate-limited read again after its Retry-After, and draws the board', async () => {
    let refusals = 1;
    const sent = pageWith((path, method) =>
      path === '/board' && method === 'GET' && refusals-- > 0
        ? plain(429, 'Too many requests from your address: wait a few seconds and try again.', {
            'Retry-After': '2',
          })
        : null,
    );
    expect(await screen.findByTestId('board-summary', {}, { timeout: WAIT })).toBeInTheDocument();
    const boards = sent.filter((r) => r.path === '/board');
    expect(boards[1].at - boards[0].at).toBeGreaterThanOrEqual(1_900);
  }, 60_000);
});

describe('a visit replaced under an open tab', () => {
  it('joins the new visit by itself when a read answers from another workspace, with nothing of the old one kept', async () => {
    let replaced = false;
    const NEWER = 'v-0123456789abcdef-friday';
    // The day after, a new tab made a new visit: every answer to this tab now comes from that visit's workspace, at the
    // same generation.
    mockApi();
    const inner = globalThis.fetch;
    let starts = 0;
    vi.stubGlobal('fetch', async (input: RequestInfo | URL, init?: RequestInit) => {
      if ((init?.method ?? 'GET').toUpperCase() === 'POST' && String(input).endsWith('/workspace'))
        starts += 1;
      const r = await inner(input, init);
      if (!replaced || !(r.headers.get('Content-Type') ?? '').includes('json')) return r;
      const body = JSON.parse(await r.text(), (key, value) => (key === 'workspaceId' ? NEWER : value));
      return new Response(JSON.stringify(body), { status: r.status, headers: r.headers });
    });
    const user = userEvent.setup();
    window.scrollTo = () => {};
    window.location.hash = '#/';
    const client = createQueryClient();
    render(<App client={client} />);
    expect(await screen.findByTestId('board-summary', {}, { timeout: WAIT })).toBeInTheDocument();
    const old = client.getQueryData<WorkspaceCreated>(keys.start)?.context.workspaceId;
    expect(old).toBeTruthy();
    expect(old).not.toBe(NEWER);
    replaced = true;
    await user.click(screen.getByRole('tab', { name: /^Next 7 days\b/ }));
    // The old visit is left at once, and the page asks by itself for the visit the cookie names.
    await vi.waitFor(() => expect(starts).toBe(2), { timeout: WAIT });
    expect(await screen.findByTestId('board-summary', {}, { timeout: WAIT })).toBeInTheDocument();
    expect(screen.queryByTestId('workspace-expired')).toBeNull();
    expect(screen.queryByRole('button', { name: 'Start again' })).toBeNull();
    // The visit joined is the newer tab's own, not a fresh one, so no line says so.
    expect(screen.queryByTestId('fresh-workspace')).toBeNull();
    // Everything the page holds now was read from the newer visit's workspace: nothing of the old one is kept.
    const held = client
      .getQueryCache()
      .getAll()
      .map((q) => (q.state.data as { context?: { workspaceId?: unknown } } | undefined)?.context?.workspaceId)
      .filter((id) => id !== undefined);
    expect(client.getQueryData<WorkspaceCreated>(keys.start)?.context.workspaceId).toBe(NEWER);
    expect(new Set(held)).toEqual(new Set([NEWER]));
  }, 60_000);
});
