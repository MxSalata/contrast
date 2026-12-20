import { QueryClientProvider } from '@tanstack/react-query';
import { screen } from '@testing-library/react';
import { afterEach, describe, expect, it, vi } from 'vitest';
import { currentGeneration, getWorkspace, newAction, resetWorkspace } from '@/api/client';
import { createQueryClient } from '@/api/hooks';
import * as W from '@/api/words';
import { mockApi } from '@/devmock/testing';
import { renderUi } from '@/test/render';
import { ShortagePanel } from './ShortagePanel';

// In a file of its own: the reset below moves the client's generation on for every later test in the same file.
afterEach(() => vi.unstubAllGlobals());

describe('the shortage view at an address from before a reset', () => {
  it('says the shortage is not in the current plan, offers no Try again and asks for nothing', async () => {
    const { calls } = mockApi();
    await getWorkspace();
    await resetWorkspace(newAction());
    expect(currentGeneration()).toBe(2);
    renderUi(
      <QueryClientProvider client={createQueryClient()}>
        <ShortagePanel episodeId="se-1-PART001-1" />
      </QueryClientProvider>,
    );
    const alert = await screen.findByTestId('shortage-not-in-plan');
    expect(alert).toHaveTextContent(W.NO_SUCH_SHORTAGE);
    expect(alert).not.toHaveTextContent(W.NO_ANSWER);
    // Asking again changes nothing, so Try again is not offered; the view's Back to the board is the way on.
    expect(screen.queryByRole('button', { name: W.TRY_AGAIN })).toBeNull();
    expect(screen.getByTestId('back-to-board')).toHaveAttribute('href', expect.stringMatching(/^#\//));
    expect(calls.some((r) => new URL(r.url).pathname.includes('/shortages/se-1-'))).toBe(false);
  });
});

describe('the shortage view at an address that names no shortage of this workspace', () => {
  it("gives the server's words with no Try again, and one Back to the board", async () => {
    mockApi();
    renderUi(
      <QueryClientProvider client={createQueryClient()}>
        <ShortagePanel episodeId="se-1-PART999-1" />
      </QueryClientProvider>,
    );
    const alert = await screen.findByTestId('shortage-not-found', {}, { timeout: 10_000 });
    expect(alert).toHaveTextContent('No shortage has this id in this workspace.');
    expect(screen.queryByRole('button', { name: W.TRY_AGAIN })).toBeNull();
    expect(screen.getAllByText(W.BACK_TO_BOARD)).toHaveLength(1);
    expect(screen.queryByTestId('back-to-board-end')).toBeNull();
  });
});
