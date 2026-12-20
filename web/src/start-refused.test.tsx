// A start refused with 429: a busy demo (the edge's plain sentence or the application's rate limit) is waited out as
// long as Retry-After says, 10 seconds when it names none, three times more with a growing pause, each wait counted
// down in one sentence over no grey placeholders, then the page says the demo is still busy and offers Try again; no
// part of the page, no return to the tab and no return of the network sends the start meanwhile. The hourly limit's
// own sentence shows only when the answer is that limit.
import { act, fireEvent, render, screen, waitFor, within } from '@testing-library/react';
import { afterEach, describe, expect, it, vi } from 'vitest';
import { App } from '@/App';
import { ApiError } from '@/api/client';
import {
  createQueryClient,
  START_BUSY_MAX_MS,
  START_BUSY_TRIES,
  START_BUSY_WAIT_MS,
  startBusyWaitMs,
  startRefusal,
} from '@/api/hooks';
import { mockApi } from '@/devmock/testing';
import { axeViolations } from '@/test/a11y';
import { BUSY_GAVE_UP, BUSY_NOW, busyIn } from './startRefusedWords';

afterEach(() => {
  vi.useRealTimers();
  vi.unstubAllGlobals();
  window.location.hash = '';
  localStorage.clear();
});

const EDGE_BUSY = 'Too many requests from your address: wait a few seconds and try again.';
const HOURLY = 'Too many new visits came from your address in the last hour; wait an hour and try again.';

type Sent = { path: string; method: string; at: number }[];
type Answer = (path: string, method: string) => Promise<Response | null> | Response | null;

/** The whole page on the development data, `first` asked before the mock; returns the requests sent, with times. */
function pageWith(first: Answer) {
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
    sent.push({ path, method, at: Date.now() });
    return (await first(path, method)) ?? inner(input, init);
  });
  document.documentElement.lang = 'en-GB';
  document.title = 'Contrast';
  window.scrollTo = () => {};
  window.location.hash = '#/';
  render(<App client={createQueryClient()} />);
  return sent;
}

const plain = (status: number, text: string, headers: Record<string, string> = {}) =>
  new Response(text, { status, headers: { 'Content-Type': 'text/plain; charset=utf-8', ...headers } });

const json = (status: number, body: unknown, headers: Record<string, string> = {}) =>
  new Response(JSON.stringify(body), { status, headers: { 'Content-Type': 'application/json', ...headers } });

const edgeBusy = (retryAfter?: number) =>
  plain(429, `${EDGE_BUSY}\n`, retryAfter === undefined ? {} : { 'Retry-After': String(retryAfter) });

const starts = (sent: Sent) => sent.filter((r) => r.path === '/workspace' && r.method === 'POST');

async function step(ms: number) {
  await act(() => vi.advanceTimersByTimeAsync(ms));
}

/**
 * The element of `testId` once it is on the page, the clock moved on 100 ms at a time meanwhile (the timers are fake
 * throughout, so the waits of the test itself are counted on the same clock as the page's).
 */
async function until(testId: string, most = 30_000): Promise<HTMLElement> {
  for (let t = 0; t <= most; t += 100) {
    const found = screen.queryByTestId(testId);
    if (found) return found;
    await step(100);
  }
  throw new Error(`${testId} never came.`);
}

const card = () => screen.getByTestId('start-refused');
const line = () => screen.getByTestId('start-refused-line').textContent;
const heard = () => screen.getByTestId('start-refused-status').textContent;

const refusal = (status: number, code: string, details: Record<string, unknown> | null = null) =>
  new ApiError({ status, code, message: 'x', correlationId: null, details, retryAfter: null });

describe('the schedule of a busy start', () => {
  it('waits as long as Retry-After says, 10 seconds when it names none, doubling up to a minute, never under Retry-After', () => {
    expect(START_BUSY_WAIT_MS).toBe(10_000);
    expect(START_BUSY_MAX_MS).toBe(60_000);
    expect(START_BUSY_TRIES).toBe(3);
    expect([1, 2, 3, 4].map((n) => startBusyWaitMs(n, null))).toEqual([10_000, 20_000, 40_000, 60_000]);
    expect([1, 2, 3, 4].map((n) => startBusyWaitMs(n, 10))).toEqual([10_000, 20_000, 40_000, 60_000]);
    expect([1, 2, 3].map((n) => startBusyWaitMs(n, 2))).toEqual([2_000, 4_000, 8_000]);
    expect(startBusyWaitMs(3, 45)).toBe(60_000);
    expect(startBusyWaitMs(1, 90)).toBe(90_000);
    expect(startBusyWaitMs(3, 90)).toBe(90_000);
  });

  it('calls a 429 busy unless the answer names a limit of the demo, and nothing else a refusal', () => {
    expect(startRefusal(refusal(429, 'rate_limited'))).toBe('busy');
    expect(startRefusal(refusal(429, 'quota_exceeded', { limit: 'new_visitors', value: 10 }))).toBe('limit');
    expect(startRefusal(refusal(429, 'quota_exceeded', { limit: 'visitors', value: 60 }))).toBe('limit');
    expect(startRefusal(refusal(503, 'not_ready'))).toBeNull();
    expect(startRefusal(refusal(409, 'workspace_busy'))).toBeNull();
    expect(startRefusal(new Error('x'))).toBeNull();
    expect(startRefusal(null)).toBeNull();
  });
});

describe('a start the edge refuses as busy', () => {
  it('counts each wait down in one sentence, sends the start four times in all, then says the demo is still busy and offers Try again', async () => {
    vi.useFakeTimers();
    let busy = true;
    const sent = pageWith((path, method) =>
      path === '/workspace' && method === 'POST' && busy ? edgeBusy(10) : null,
    );
    expect(await until('start-refused')).toHaveAttribute('data-state', 'wait');
    // One true sentence, over no frame of grey placeholders, and never the edge's own words.
    expect(line()).toBe(busyIn(10));
    expect(screen.queryByTestId('page-frame')).toBeNull();
    expect(document.querySelector('.mantine-Skeleton-root')).toBeNull();
    expect(document.body).not.toHaveTextContent('wait a few seconds');
    expect(document.body).not.toHaveTextContent('wait an hour');
    // The status a screen reader hears says the wait once; the countdown is not read out each second.
    const status = screen.getByTestId('start-refused-status');
    expect(status).toHaveAttribute('role', 'status');
    expect(status).toHaveAttribute('aria-live', 'polite');
    expect(heard()).toBe(busyIn(10));
    expect(screen.getByTestId('start-refused-line')).toHaveAttribute('aria-hidden', 'true');
    await step(1_100);
    expect(line()).toBe(busyIn(9));
    expect(heard()).toBe(busyIn(10));
    await step(7_000);
    expect(line()).toBe(busyIn(2));
    expect(starts(sent)).toHaveLength(1);
    await step(2_000);
    expect(starts(sent)).toHaveLength(2);
    // The second wait is twice the first, the third twice that.
    expect(line()).toBe(busyIn(20));
    expect(heard()).toBe(busyIn(20));
    await step(20_000);
    expect(starts(sent)).toHaveLength(3);
    expect(line()).toBe(busyIn(40));
    await step(40_000);
    expect(starts(sent)).toHaveLength(4);
    expect(card()).toHaveAttribute('data-state', 'gave-up');
    expect(line()).toBe(BUSY_GAVE_UP);
    expect(heard()).toBe(BUSY_GAVE_UP);
    // Try again stays off until the last refusal's Retry-After has passed.
    const again = within(card()).getByRole('button', { name: 'Try again' });
    expect(again).toBeDisabled();
    await step(10_100);
    expect(again).toBeEnabled();
    const at = starts(sent).map((r) => r.at);
    expect(at[1] - at[0]).toBeGreaterThanOrEqual(10_000);
    expect(at[2] - at[1]).toBeGreaterThanOrEqual(20_000);
    expect(at[3] - at[2]).toBeGreaterThanOrEqual(40_000);
    expect(at[3] - at[0]).toBeLessThan(75_000);
    // Nothing sends the start again by itself now: not time, not the tab coming back, not the network coming back.
    await step(120_000);
    act(() => {
      document.dispatchEvent(new Event('visibilitychange'));
      window.dispatchEvent(new Event('focus'));
      window.dispatchEvent(new Event('online'));
    });
    await step(60_000);
    expect(starts(sent)).toHaveLength(4);
    // Try again sends one start, says the try is on its way, and the board comes once the demo answers.
    busy = false;
    act(() => void fireEvent.click(within(card()).getByRole('button', { name: 'Try again' })));
    expect(await until('board-summary')).toBeInTheDocument();
    expect(starts(sent)).toHaveLength(5);
    expect(screen.queryByTestId('start-refused')).toBeNull();
  }, 60_000);

  it('passes the accessibility check while it counts down', async () => {
    vi.useFakeTimers();
    pageWith((path, method) => (path === '/workspace' && method === 'POST' ? edgeBusy(30) : null));
    expect(await until('start-refused')).toHaveAttribute('data-state', 'wait');
    // axe keeps its own timers: the clock goes back to real time, and the start's next try is never reached.
    vi.useRealTimers();
    await waitFor(async () => expect(await axeViolations()).toEqual([]), { timeout: 20_000 });
  }, 60_000);

  it('waits 10 seconds when the refusal names no Retry-After', async () => {
    vi.useFakeTimers();
    const sent = pageWith((path, method) => (path === '/workspace' && method === 'POST' ? edgeBusy() : null));
    await until('start-refused');
    expect(line()).toBe(busyIn(10));
    await step(9_000);
    expect(starts(sent)).toHaveLength(1);
    await step(1_500);
    expect(starts(sent)).toHaveLength(2);
  }, 60_000);

  it('draws the board by itself after two refusals, the countdown first', async () => {
    vi.useFakeTimers();
    let refusals = 2;
    const sent = pageWith((path, method) =>
      path === '/workspace' && method === 'POST' && refusals-- > 0 ? edgeBusy(2) : null,
    );
    await until('start-refused');
    expect(line()).toBe(busyIn(2));
    await step(2_100);
    expect(line()).toBe(busyIn(4));
    await step(4_100);
    expect(await until('board-summary')).toBeInTheDocument();
    expect(starts(sent)).toHaveLength(3);
    expect(screen.queryByTestId('start-refused')).toBeNull();
  }, 60_000);

  it('says the try is on its way once the countdown ends and the answer has not come', async () => {
    vi.useFakeTimers();
    let n = 0;
    let release!: () => void;
    const held = new Promise<void>((done) => (release = done));
    pageWith(async (path, method) => {
      if (path !== '/workspace' || method !== 'POST') return null;
      n += 1;
      if (n === 1) return edgeBusy(2);
      await held;
      return null;
    });
    await until('start-refused');
    await step(2_300);
    expect(line()).toBe(BUSY_NOW);
    release();
    expect(await until('board-summary')).toBeInTheDocument();
  }, 60_000);
});

describe('a start the application refuses', () => {
  it('shows the busy sentence for its rate limit, not its own words', async () => {
    vi.useFakeTimers();
    pageWith((path, method) =>
      path === '/workspace' && method === 'POST'
        ? json(
            429,
            {
              code: 'rate_limited',
              message: 'Too many requests; wait a moment.',
              correlationId: 'c-000000000000000000000001',
              details: { limit: 120, windowSeconds: 60 },
            },
            { 'Retry-After': '7' },
          )
        : null,
    );
    await until('start-refused');
    expect(line()).toBe(busyIn(7));
    expect(document.body).not.toHaveTextContent('wait a moment');
  }, 60_000);

  it("shows the hourly limit's own sentence when the answer is that limit, with Try again kept off for the hour and no countdown, and does not ask again by itself", async () => {
    vi.useFakeTimers();
    const sent = pageWith((path, method) =>
      path === '/workspace' && method === 'POST'
        ? json(
            429,
            {
              code: 'quota_exceeded',
              message: HOURLY,
              correlationId: 'c-000000000000000000000001',
              details: { limit: 'new_visitors', value: 10 },
            },
            { 'Retry-After': '3600' },
          )
        : null,
    );
    await until('start-refused');
    expect(card()).toHaveAttribute('data-state', 'limit');
    expect(line()).toBe(HOURLY);
    expect(heard()).toBe(HOURLY);
    expect(document.querySelector('.mantine-Skeleton-root')).toBeNull();
    await step(180_000);
    expect(starts(sent)).toHaveLength(1);
    // Try again is there, and stays off for the hour the answer names, which a screen reader hears with it.
    expect(within(card()).getByRole('button', { name: 'Try again' })).toBeDisabled();
    expect(within(card()).getByRole('button', { name: 'Try again' })).toHaveAccessibleDescription(HOURLY);
    vi.useRealTimers();
    await waitFor(async () => expect(await axeViolations()).toEqual([]), { timeout: 20_000 });
  }, 60_000);
});
