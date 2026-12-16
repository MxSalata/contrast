import { QueryClientProvider } from '@tanstack/react-query';
import { act, renderHook } from '@testing-library/react';
import type { ReactNode } from 'react';
import { afterEach, describe, expect, it, vi } from 'vitest';
import type { ReleaseList, ShortageList } from './types';
import { createQueryClient, keys, useHeldWork } from './hooks';

afterEach(() => vi.restoreAllMocks());

describe('what the page already holds of the shortages and the releases', () => {
  it('follows the cache without asking, without an observer of its own, and logs nothing', async () => {
    const errors = vi.spyOn(console, 'error');
    const fetches = vi.fn(() => Promise.reject(new Error('nothing is asked')));
    vi.stubGlobal('fetch', fetches);
    const client = createQueryClient();
    const wrapper = ({ children }: { children: ReactNode }) => (
      <QueryClientProvider client={client}>{children}</QueryClientProvider>
    );
    const held = renderHook(() => useHeldWork(), { wrapper });
    expect(held.result.current).toEqual({ shortages: undefined, releases: undefined, releasesHeld: false });

    const shortages = { items: [] } as unknown as ShortageList;
    const releases = { items: [] } as unknown as ReleaseList;
    act(() => {
      client.setQueryData(keys.shortages, shortages);
      client.setQueryData(keys.releases, releases);
    });
    expect(held.result.current.shortages).toBe(shortages);
    expect(held.result.current.releases).toBe(releases);

    // The views' own reads are asked again (a receipt, an analysis's end): with no view of them on screen nothing is
    // fetched, no query is left without its function, and the console stays silent.
    await act(async () => {
      await client.invalidateQueries({ queryKey: keys.shortages });
      await client.invalidateQueries({ queryKey: keys.releases });
    });
    for (const key of [keys.shortages, keys.releases])
      expect(client.getQueryCache().find({ queryKey: key })?.getObserversCount()).toBe(0);
    expect(fetches).not.toHaveBeenCalled();
    expect(held.result.current.shortages).toBe(shortages);

    // Another answer.
    const later = { items: [{ episodeId: 'se-1-PART002-1' }] } as unknown as ShortageList;
    act(() => {
      client.setQueryData(keys.shortages, later);
    });
    expect(held.result.current.shortages).toEqual(later);
    held.unmount();
    expect(errors).not.toHaveBeenCalled();
  });
});
