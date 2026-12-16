// A first read that has had no answer for a minute: the board, the evidence and the shortage view say they are still
// waiting, keep asking by themselves, and offer Try again in place of a loading form with nothing to press.
import { act, render, screen, within } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { afterEach, describe, expect, it, vi } from 'vitest';
import { App } from '@/App';
import { FIRST_READ_ANSWER_MS } from '@/api/client';
import { createQueryClient } from '@/api/hooks';
import { mockApi } from '@/devmock/testing';

afterEach(() => {
  vi.useRealTimers();
  vi.unstubAllGlobals();
  window.location.hash = '';
  localStorage.clear();
});

const STILL = 'Still waiting for Contrast to answer. The page keeps asking by itself.';

/** The whole page at `hash`, with every read of `path` never answered while `hang.on` holds; returns those reads. */
function pageHanging(hash: string, path: string) {
  mockApi();
  const inner = globalThis.fetch;
  const hang = { on: true, asked: 0 };
  vi.stubGlobal('fetch', (input: RequestInfo | URL, init?: RequestInit) => {
    const url = new URL(
      typeof input === 'string' || input instanceof URL ? String(input) : input.url,
      'http://localhost',
    );
    if (url.pathname.replace('/contrast/api/v1', '') === path && (init?.method ?? 'GET') === 'GET') {
      hang.asked += 1;
      if (hang.on) return new Promise<Response>(() => {});
    }
    return inner(input, init);
  });
  window.scrollTo = () => {};
  window.location.hash = hash;
  render(<App client={createQueryClient()} />);
  return hang;
}

async function pastFirstWait() {
  await act(() => vi.advanceTimersByTimeAsync(FIRST_READ_ANSWER_MS + 1_000));
}

describe('a first read with no answer for a minute', () => {
  it('draws "still waiting" with Try again on the board, and the board once Try again is answered', async () => {
    vi.useFakeTimers({ shouldAdvanceTime: true });
    const user = userEvent.setup({ advanceTimers: vi.advanceTimersByTime });
    const hang = pageHanging('#/', '/board');
    expect(await screen.findByTestId('board-loading')).toBeInTheDocument();
    expect(screen.queryByTestId('board-still-waiting')).toBeNull();
    await pastFirstWait();
    const still = await screen.findByTestId('board-still-waiting');
    expect(still).toHaveTextContent(STILL);
    expect(still).toHaveAttribute('role', 'status');
    expect(screen.queryByTestId('board-loading')).toBeNull();
    // It keeps asking by itself, and Try again asks at once.
    const asked = hang.asked;
    expect(asked).toBeGreaterThanOrEqual(2);
    hang.on = false;
    await user.click(within(still).getByRole('button', { name: 'Try again' }));
    expect(await screen.findByTestId('board-summary')).toBeInTheDocument();
    expect(hang.asked).toBeGreaterThan(asked);
  }, 60_000);

  it("draws it on an order's evidence", async () => {
    vi.useFakeTimers({ shouldAdvanceTime: true });
    pageHanging('#/orders/93', '/orders/93/evidence');
    expect(await screen.findByTestId('evidence-loading')).toBeInTheDocument();
    await pastFirstWait();
    const still = await screen.findByTestId('evidence-still-waiting');
    expect(still).toHaveTextContent(STILL);
    expect(within(still).getByRole('button', { name: 'Try again' })).toBeInTheDocument();
  }, 60_000);

  it('draws it on the shortage view', async () => {
    vi.useFakeTimers({ shouldAdvanceTime: true });
    pageHanging('#/shortages/se-1-PART001-1', '/shortages/se-1-PART001-1');
    await screen.findByTestId('shortage-heading');
    await pastFirstWait();
    const still = await screen.findByTestId('shortage-still-waiting');
    expect(still).toHaveTextContent(STILL);
    expect(within(still).getByRole('button', { name: 'Try again' })).toBeInTheDocument();
  }, 60_000);
});
