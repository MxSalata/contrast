// A returning visitor whose demo workspace is gone (the demo was restarted, or the visit went unused for 24 hours): the
// browser still sends the old visit's cookie, the start is answered with a new visit, and the page opens on the board
// with one quiet line saying so, which the person can dismiss. A first visit, a visit still there and a local install
// show no line.
import { render, screen, waitFor, within } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { afterEach, describe, expect, it, vi } from 'vitest';
import { App } from '@/App';
import { createQueryClient } from '@/api/hooks';
import {
  dismissFresh,
  freshWorkspace,
  noteOwnStart,
  noteStart,
  OWN_START_AGAIN_MS,
  ownStartLately,
  VISITOR_KEY,
} from '@/api/visit';
import type { WorkspaceCreated } from '@/api/types';
import { mockApi } from '@/devmock/testing';
import { axeViolations } from '@/test/a11y';

afterEach(() => {
  vi.unstubAllGlobals();
  window.location.hash = '';
  localStorage.clear();
});

const WAIT = 20_000;
const LINE =
  'Your earlier demo workspace was no longer here, so this is a fresh one. Nothing from before is kept.';

/** The whole page, its start answered as the demo answers it: a visit `created` or not, for visitor `visitorId`. */
function demoPage(created: boolean, visitorId: string | null, hash = '#/') {
  mockApi();
  const inner = globalThis.fetch;
  vi.stubGlobal('fetch', async (input: RequestInfo | URL, init?: RequestInit) => {
    const r = await inner(input, init);
    if (!(String(input).endsWith('/workspace') && (init?.method ?? 'GET').toUpperCase() === 'POST')) return r;
    const body = (await r.json()) as Record<string, unknown>;
    return new Response(JSON.stringify({ ...body, created, visitorId }), {
      status: created ? 201 : 200,
      headers: r.headers,
    });
  });
  document.documentElement.lang = 'en-GB';
  document.title = 'Contrast';
  window.scrollTo = () => {};
  window.location.hash = hash;
  render(<App client={createQueryClient()} />);
}

describe('a returning visitor whose workspace is gone', () => {
  it('opens on the board with one quiet line, with no press, and the line goes when dismissed', async () => {
    const user = userEvent.setup();
    localStorage.setItem(VISITOR_KEY, 'a1a1a1a1a1a1a1a1');
    demoPage(true, 'b2b2b2b2b2b2b2b2');
    expect(await screen.findByTestId('board-summary', {}, { timeout: WAIT })).toBeInTheDocument();
    const line = await screen.findByTestId('fresh-workspace');
    expect(line).toHaveTextContent(LINE);
    expect(screen.getByTestId('fresh-workspace-status')).toHaveAttribute('role', 'status');
    expect(screen.queryByTestId('workspace-expired')).toBeNull();
    expect(screen.queryByRole('button', { name: 'Start again' })).toBeNull();
    expect(localStorage.getItem(VISITOR_KEY)).toBe('b2b2b2b2b2b2b2b2');
    // Each try runs axe over the whole page, the line on it, which takes seconds on a busy machine.
    await waitFor(async () => expect(await axeViolations()).toEqual([]), { timeout: 20_000 });
    await user.click(within(line).getByRole('button', { name: 'Dismiss' }));
    expect(screen.queryByTestId('fresh-workspace')).toBeNull();
    expect(screen.getByTestId('board-summary')).toBeInTheDocument();
  }, 60_000);

  it('keeps the address the visitor asked for, which a fresh workspace also has', async () => {
    localStorage.setItem(VISITOR_KEY, 'a1a1a1a1a1a1a1a1');
    demoPage(true, 'b2b2b2b2b2b2b2b2', '#/tasks');
    expect(await screen.findByTestId('fresh-workspace', {}, { timeout: WAIT })).toHaveTextContent(LINE);
    expect(window.location.hash).toBe('#/tasks');
  }, 60_000);

  it("never takes an answer from the browser's own store, where an earlier visit's answer would name the old workspace", async () => {
    mockApi();
    const inner = globalThis.fetch;
    const caches: (RequestCache | undefined)[] = [];
    vi.stubGlobal('fetch', (input: RequestInfo | URL, init?: RequestInit) => {
      caches.push(init?.cache);
      return inner(input, init);
    });
    window.scrollTo = () => {};
    window.location.hash = '#/';
    render(<App client={createQueryClient()} />);
    expect(await screen.findByTestId('board-summary', {}, { timeout: WAIT })).toBeInTheDocument();
    expect(caches.length).toBeGreaterThan(3);
    expect(new Set(caches)).toEqual(new Set(['no-store']));
  }, 60_000);

  it('shows no line on a first visit, nor when the visit is still there', async () => {
    demoPage(true, 'b2b2b2b2b2b2b2b2');
    expect(await screen.findByTestId('board-summary', {}, { timeout: WAIT })).toBeInTheDocument();
    expect(screen.getByTestId('fresh-workspace-status')).toBeEmptyDOMElement();
    expect(localStorage.getItem(VISITOR_KEY)).toBe('b2b2b2b2b2b2b2b2');
  }, 60_000);
});

describe('what the browser remembers of its visit', () => {
  const answer = (created: boolean, visitorId: string | null) =>
    ({ created, visitorId, context: {} }) as unknown as WorkspaceCreated;

  it('shows the line only for a new visit that follows another, or one the page started because its workspace was gone', () => {
    const client = createQueryClient();
    noteStart(client, answer(true, 'a1'), false);
    expect(freshWorkspace(client)).toBe(false);
    noteStart(client, answer(false, 'a1'), false);
    expect(freshWorkspace(client)).toBe(false);
    noteStart(client, answer(true, 'b2'), false);
    expect(freshWorkspace(client)).toBe(true);
    dismissFresh(client);
    expect(freshWorkspace(client)).toBe(false);
    // A start the page sent because its workspace was gone, answered with a new visit.
    noteStart(client, answer(true, 'c3'), true);
    expect(freshWorkspace(client)).toBe(true);
    dismissFresh(client);
    // The visit the cookie names, joined again: not a fresh one.
    noteStart(client, answer(false, 'c3'), true);
    expect(freshWorkspace(client)).toBe(false);
    // Each page load holds its own line.
    expect(freshWorkspace(createQueryClient())).toBe(false);
  });

  it("holds back a second start by itself for a minute after the page's own", () => {
    const client = createQueryClient();
    expect(ownStartLately(client, 1_000)).toBe(false);
    noteOwnStart(client, 1_000);
    expect(ownStartLately(client, 1_000 + OWN_START_AGAIN_MS - 1)).toBe(true);
    expect(ownStartLately(client, 1_000 + OWN_START_AGAIN_MS)).toBe(false);
    expect(ownStartLately(createQueryClient(), 1_000)).toBe(false);
  });

  it('keeps nothing on a local install, which answers with no visitor', () => {
    const client = createQueryClient();
    noteStart(client, answer(false, null), false);
    expect(localStorage.getItem(VISITOR_KEY)).toBeNull();
    expect(freshWorkspace(client)).toBe(false);
  });
});
