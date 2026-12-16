import { focusManager, QueryClientProvider, useQuery } from '@tanstack/react-query';
import { act, render, waitFor } from '@testing-library/react';
import { afterEach, describe, expect, it } from 'vitest';
import { createQueryClient } from './hooks';

/**
 * A board left in a tab that is not in front reads again when the tab comes back to the front, so a decision made in
 * another tab meanwhile shows on it too.
 */

afterEach(() => focusManager.setFocused(undefined));

function Shown({ read, staleTime }: { read: () => Promise<number>; staleTime?: number }) {
  // A read that names no time of its own keeps the page's: fresh for ten seconds.
  const q = useQuery({
    queryKey: ['shown', staleTime ?? 'default'],
    queryFn: read,
    ...(staleTime === undefined ? {} : { staleTime }),
  });
  return <p>{q.data}</p>;
}

function show(staleTime?: number) {
  let reads = 0;
  const read = () => Promise.resolve((reads += 1));
  render(
    <QueryClientProvider client={createQueryClient()}>
      <Shown read={read} staleTime={staleTime} />
    </QueryClientProvider>,
  );
  return () => reads;
}

/** The tab goes behind another, then comes back to the front. */
const toTheFrontAgain = () =>
  act(() => {
    focusManager.setFocused(false);
    focusManager.setFocused(true);
  });

describe('a tab that comes back to the front', () => {
  it('reads again what it shows, once that is no longer fresh', async () => {
    const reads = show(0);
    await waitFor(() => expect(reads()).toBe(1));
    toTheFrontAgain();
    await waitFor(() => expect(reads()).toBe(2));
  });

  it('does not read again what it read under ten seconds ago, nor what is read once for good', async () => {
    const fresh = show();
    const once = show(Infinity);
    await waitFor(() => expect(fresh() + once()).toBe(2));
    toTheFrontAgain();
    await new Promise((resolve) => setTimeout(resolve, 50));
    expect(fresh()).toBe(1);
    expect(once()).toBe(1);
  });
});
