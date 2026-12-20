// The board's first card on a visitor's workspace whose shortage was made with no analysis started for it (the demo
// with no room when the workspace was made): the board asks for the analysis by itself a few seconds after the card
// shows "Open to analyse.", says "Working out the advice." while it waits, and leads with the act once the analysis is
// done, with nothing pressed. In the base workspace it asks nothing, and at the visitor's own limit it stops.
import { screen, waitFor } from '@testing-library/react';
import { afterEach, describe, expect, it, vi } from 'vitest';
import { renderPage } from '@/test/app';
import { OPEN_TO_ANALYSE, WORKING_OUT_ADVICE } from './askAhead';

const WAIT = 20_000;
const EPISODE = 'se-1-PART001-1';

afterEach(() => {
  vi.unstubAllGlobals();
});

const isAnalyse = (c: Request) => c.method === 'POST' && new URL(c.url).pathname.endsWith('/analyse');
const lineOf = () => screen.getByTestId(`shortage-line-${EPISODE}`);
const pause = (ms: number) => new Promise((resolve) => setTimeout(resolve, ms));

/** Every text the element shows, on each change from now until stopped. */
function watch(get: () => Element | null) {
  const seen: string[] = [];
  const take = () => {
    const text = get()?.textContent ?? '';
    if (seen[seen.length - 1] !== text) seen.push(text);
  };
  take();
  const observer = new MutationObserver(take);
  observer.observe(document.body, { subtree: true, childList: true, characterData: true, attributes: true });
  return { seen, stop: () => observer.disconnect() };
}

/**
 * Puts a stand-in in front of the development data's fetch (after the page is rendered, which installs it) for
 * POST /shortages/{episodeId}/analyse: each such request waits `waitMs`, then gets `answer()` or, with none, the
 * development data's own answer. Returns the count of such requests so far.
 */
function inFrontOfAnalyse(waitMs: number, answer?: () => Response) {
  const inner = globalThis.fetch;
  const seen = { count: 0 };
  vi.stubGlobal('fetch', async (input: RequestInfo | URL, init?: RequestInit) => {
    const url = typeof input === 'string' || input instanceof URL ? String(input) : input.url;
    const method = (init?.method ?? (input instanceof Request ? input.method : 'GET')).toUpperCase();
    if (method !== 'POST' || !url.endsWith('/analyse')) return inner(input, init);
    seen.count += 1;
    await pause(waitMs);
    return answer ? answer() : inner(input, init);
  });
  return seen;
}

describe("the board's first card with no analysis started", () => {
  it('asks once by itself, says it is working out the advice, and leads with the act with nothing pressed', async () => {
    const { calls, api } = renderPage('#/', { workspace: 'visitor', issueOnAnalyse: true, analysisMs: 400 });
    const analyses = inFrontOfAnalyse(1_500);
    const line = await screen.findByTestId(`shortage-line-${EPISODE}`, {}, { timeout: WAIT });
    expect(line).toHaveTextContent(OPEN_TO_ANALYSE);
    expect(api.analysesOf(EPISODE)).toBe(0);
    const texts = watch(() => document.querySelector(`[data-testid="shortage-line-${EPISODE}"]`));
    await waitFor(() => expect(lineOf()).toHaveTextContent(WORKING_OUT_ADVICE), { timeout: WAIT });
    expect(analyses.count).toBe(1);
    await waitFor(() => expect(lineOf()).toHaveAttribute('data-act', 'first'), { timeout: WAIT });
    texts.stop();
    expect(api.analysesOf(EPISODE)).toBe(1);
    expect(calls.filter(isAnalyse)).toHaveLength(1);
    // "Open to analyse." never comes back once the board has asked.
    const asked = texts.seen.findIndex((t) => t.endsWith(WORKING_OUT_ADVICE));
    expect(asked).toBeGreaterThanOrEqual(0);
    expect(texts.seen.slice(asked).filter((t) => t.includes(OPEN_TO_ANALYSE))).toEqual([]);
  }, 60_000);

  it('asks nothing in the base workspace', async () => {
    const { calls } = renderPage('#/', { issueOnAnalyse: true, analysisMs: 400 });
    await screen.findByTestId(`shortage-line-${EPISODE}`, {}, { timeout: WAIT });
    await pause(5_000);
    expect(calls.filter(isAnalyse)).toHaveLength(0);
  }, 60_000);

  it('stops at the visitor\'s own limit, and the card says "Open to analyse." again', async () => {
    renderPage('#/', { workspace: 'visitor', issueOnAnalyse: true, analysisMs: 400 });
    const refusals = inFrontOfAnalyse(
      1_000,
      () =>
        new Response(
          JSON.stringify({
            code: 'quota_exceeded',
            message: 'This demo workspace has reached its limit of open issues.',
            correlationId: 'c-1',
            details: { limit: 'open_issues' },
          }),
          { status: 429, headers: { 'Content-Type': 'application/problem+json', 'Retry-After': '300' } },
        ),
    );
    const line = await screen.findByTestId(`shortage-line-${EPISODE}`, {}, { timeout: WAIT });
    expect(line).toHaveTextContent(OPEN_TO_ANALYSE);
    await waitFor(() => expect(lineOf()).toHaveTextContent(WORKING_OUT_ADVICE), { timeout: WAIT });
    await waitFor(() => expect(lineOf()).toHaveTextContent(OPEN_TO_ANALYSE), { timeout: WAIT });
    expect(refusals.count).toBe(1);
    await pause(9_000);
    expect(refusals.count).toBe(1);
    expect(lineOf()).toHaveTextContent(OPEN_TO_ANALYSE);
  }, 60_000);
  it('reads the shortage again where the answer it kept has no issue, so the act still comes', async () => {
    const { api } = renderPage('#/', { workspace: 'visitor', issueOnAnalyse: true, analysisMs: 400 });
    // The shortage's answer as read before the analysis, served once more for the first read after the analysis was
    // asked: the answer then lags the list, as when the list is read again before the shortage on a busy instance.
    const inner = globalThis.fetch;
    let before: string | null = null;
    let lagOnce = false;
    let served = 0;
    vi.stubGlobal('fetch', async (input: RequestInfo | URL, init?: RequestInit) => {
      const url = typeof input === 'string' || input instanceof URL ? String(input) : input.url;
      const method = (init?.method ?? (input instanceof Request ? input.method : 'GET')).toUpperCase();
      const path = new URL(url, 'http://localhost').pathname;
      if (method === 'POST' && path.endsWith('/analyse')) {
        const answer = await inner(input, init);
        lagOnce = before !== null;
        return answer;
      }
      if (method === 'GET' && path.endsWith(`/shortages/${EPISODE}`)) {
        if (lagOnce && before !== null) {
          lagOnce = false;
          served += 1;
          return new Response(before, { status: 200, headers: { 'Content-Type': 'application/json' } });
        }
        const answer = await inner(input, init);
        if (before === null) before = await answer.clone().text();
        return answer;
      }
      return inner(input, init);
    });
    await screen.findByTestId(`shortage-line-${EPISODE}`, {}, { timeout: WAIT });
    await waitFor(() => expect(lineOf()).toHaveAttribute('data-act', 'first'), { timeout: WAIT });
    expect(served).toBe(1);
    expect(api.analysesOf(EPISODE)).toBe(1);
  }, 60_000);
});
