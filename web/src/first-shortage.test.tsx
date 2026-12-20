// The address that opens on the comparison, #/shortages, on the development mock: while the workspace is opened and
// while the shortage list is read, the home page's frame stands with its first card's line, never an empty page; once
// the list is in, the address is replaced by the first shortage's own, whose view opens with the two deliveries
// compared, and Back does not come back to it. A workspace with no shortage, and a list that cannot be read, land on
// the board.
import { screen, waitFor, within } from '@testing-library/react';
import { afterEach, describe, expect, it, vi } from 'vitest';
import { keys } from '@/api/hooks';
import type { ShortageList } from '@/api/types';
import { gate } from '@/devmock/testing';
import { firstShortageAddress, OPENING_SHORTAGE } from '@/panels/FirstShortage';
import * as F from '@/panels/frameWords';
import { renderPage } from '@/test/app';

const WAIT = { timeout: 20_000 };
vi.setConfig({ testTimeout: 60_000 });

afterEach(() => {
  window.location.hash = '';
  localStorage.clear();
});

/**
 * What the page's main region holds: the frame, then the shortage view (its own loading line first, then the table),
 * never nothing and nothing else.
 */
function shown(): string {
  const main = document.querySelector('main');
  if (screen.queryByTestId('compare-table')) return 'view';
  if (screen.queryByTestId('page-frame')) return 'frame';
  if (main?.querySelector('.app-shortage-view')?.textContent?.trim()) return 'view loading';
  const text = main?.textContent?.replace(/\s+/g, ' ').trim();
  return text ? `other: ${text.slice(0, 80)}` : 'empty';
}

describe('firstShortageAddress', () => {
  it("is the first listed shortage's own address, encoded, and the board when none is listed", () => {
    expect(firstShortageAddress([{ episodeId: 'se-1-PART001-1' }, { episodeId: 'se-1-PART004-1' }])).toBe(
      '/shortages/se-1-PART001-1',
    );
    expect(firstShortageAddress([{ episodeId: 'a b/c' }])).toBe('/shortages/a%20b%2Fc');
    expect(firstShortageAddress([])).toBe('/');
    expect(firstShortageAddress(undefined)).toBe('/');
  });
});

describe('#/shortages', () => {
  it("shows the frame while the workspace and then the list are read, then becomes the first shortage's address", async () => {
    const start = gate();
    const list = gate();
    const { client } = renderPage('#/shortages', {
      delayMs: (path, method) =>
        method === 'POST' && path === '/workspace'
          ? start.closed
          : method === 'GET' && path === '/shortages'
            ? list.closed
            : 0,
    });
    const seen = new Set<string>([shown()]);
    const watch = new MutationObserver(() => seen.add(shown()));
    watch.observe(document.body, { childList: true, subtree: true, characterData: true });
    // The workspace is being opened: the frame and its own opening line.
    expect(await screen.findByText(F.OPENING, undefined, WAIT)).toBeInTheDocument();
    expect(window.location.hash).toBe('#/shortages');
    start.open();
    // The workspace is open and the list is not in: the frame stays, its first card naming the shortage.
    const line = await screen.findByTestId('first-shortage-opening', undefined, WAIT);
    expect(line).toHaveAttribute('role', 'status');
    expect(within(screen.getByTestId('page-frame-state')).getByText(OPENING_SHORTAGE)).toBeInTheDocument();
    expect(screen.queryByText(F.OPENING)).toBeNull();
    expect(window.location.hash).toBe('#/shortages');
    list.open();
    // The list is in: the address is the first shortage's, and its view opens on the comparison.
    expect(await screen.findByTestId('compare-table', undefined, WAIT)).toBeInTheDocument();
    const first = client.getQueryData<ShortageList>(keys.shortages)?.items[0]?.episodeId;
    expect(first).toBeTruthy();
    expect(window.location.hash).toBe(`#/shortages/${encodeURIComponent(first!)}`);
    expect(screen.queryByTestId('page-frame')).toBeNull();
    watch.disconnect();
    expect([...seen].filter((s) => s === 'empty' || s.startsWith('other'))).toEqual([]);
  });

  it('replaces its own entry, so Back leaves the shortage view for the page before it', async () => {
    window.location.hash = '#/';
    const before = window.history.length;
    renderPage('#/shortages');
    expect(await screen.findByTestId('compare-table', undefined, WAIT)).toBeInTheDocument();
    // One entry was added for #/shortages, and the shortage's address took its place rather than adding another.
    expect(window.history.length).toBe(before + 1);
    expect(window.location.hash).toMatch(/^#\/shortages\/se-/);
  });

  it('lands on the board when the workspace has no shortage', async () => {
    renderPage('#/shortages', { shortageParts: [] });
    await waitFor(() => expect(window.location.hash).toBe('#/'), WAIT);
    expect(await screen.findByTestId('board-summary', undefined, WAIT)).toBeInTheDocument();
    expect(screen.queryByTestId('compare-table')).toBeNull();
  });

  it('lands on the board when the list cannot be read', async () => {
    renderPage('#/shortages', { failing: ['/shortages'] });
    await waitFor(() => expect(window.location.hash).toBe('#/'), WAIT);
    expect(await screen.findByTestId('board-summary', undefined, WAIT)).toBeInTheDocument();
  });
});
