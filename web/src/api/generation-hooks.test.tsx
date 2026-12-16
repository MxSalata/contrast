import { QueryClientProvider } from '@tanstack/react-query';
import { act, renderHook, waitFor } from '@testing-library/react';
import type { ReactNode } from 'react';
import { afterEach, describe, expect, it, vi } from 'vitest';
import { gate, mockApi } from '@/devmock/testing';
import { approveRelease, newAction, previewRelease, workspaceExpired, type GenerationChange } from './client';
import {
  createQueryClient,
  keys,
  useGenerationChange,
  useReady,
  useRelease,
  useReleases,
  useResetting,
  useResetWorkspace,
  useStartAgain,
  useWorkspaceExpired,
  useWorkspaceStart,
} from './hooks';

afterEach(() => vi.unstubAllGlobals());

function setUp() {
  const client = createQueryClient();
  const wrapper = ({ children }: { children: ReactNode }) => (
    <QueryClientProvider client={client}>{children}</QueryClientProvider>
  );
  return { client, wrapper };
}

const pathsOf = (calls: Request[]) => calls.map((r) => `${r.method} ${new URL(r.url).pathname}`);

describe('the page-wide change of generation, through the hooks', () => {
  it('keeps nothing but the start after an expiry, asks nothing more, and starts again only when pressed', async () => {
    const { api, calls } = mockApi();
    const { client, wrapper } = setUp();
    const start = renderHook(() => useWorkspaceStart(), { wrapper });
    await waitFor(() => expect(start.result.current.data?.context.generation).toBe(1));
    const releases = renderHook(() => useReleases(), { wrapper });
    await waitFor(() => expect(releases.result.current.data).toBeDefined());
    const expired = renderHook(() => useWorkspaceExpired(), { wrapper });
    expect(expired.result.current).toBe(false);

    api.expire();
    await act(async () => {
      await releases.result.current.refetch();
    });
    expect(expired.result.current).toBe(true);
    expect(
      client
        .getQueryCache()
        .findAll()
        .map((q) => q.queryKey),
    ).toEqual([keys.start]);
    const asked = calls.length;
    await act(async () => {
      await releases.result.current.refetch();
    });
    expect(calls).toHaveLength(asked);

    const again = renderHook(() => useStartAgain(), { wrapper });
    await act(async () => {
      await again.result.current.mutateAsync();
    });
    expect(workspaceExpired()).toBe(false);
    expect(expired.result.current).toBe(false);
    expect(client.getQueryData(keys.start)).toMatchObject({ created: true, context: { generation: 1 } });
    expect(pathsOf(calls.slice(asked))[0]).toBe('POST /contrast/api/v1/workspace');
  });

  it('says a reset is in flight, then drops the old generation and reads what is on screen again', async () => {
    // The reset's answer waits until the reset has been seen in flight.
    const resetAnswer = gate();
    const { calls } = mockApi({ delayMs: (path) => (path === '/workspace/reset' ? resetAnswer.closed : 0) });
    const { client, wrapper } = setUp();
    const start = renderHook(() => useWorkspaceStart(), { wrapper });
    await waitFor(() => expect(start.result.current.data).toBeDefined());
    const preview = await previewRelease({ selection: 'due_now' });
    await approveRelease(preview.previewToken, newAction());
    const releases = renderHook(() => useReleases(), { wrapper });
    await waitFor(() => expect(releases.result.current.data?.items).toHaveLength(1));

    const heard: GenerationChange[] = [];
    const listener = renderHook(() => useGenerationChange((c) => heard.push(c)), { wrapper });
    const resetting = renderHook(() => useResetting(), { wrapper });
    const reset = renderHook(() => useResetWorkspace(), { wrapper });
    expect(resetting.result.current).toBe(false);
    let done!: Promise<unknown>;
    act(() => {
      done = reset.result.current.mutateAsync(newAction());
    });
    await waitFor(() => expect(resetting.result.current).toBe(true));
    resetAnswer.open();
    await act(async () => {
      await done;
    });
    await waitFor(() => expect(resetting.result.current).toBe(false));
    expect(heard).toMatchObject([{ reason: 'reset', previous: 1, next: 2 }]);
    // The release of the old generation is gone; the list is read again in the new one.
    await waitFor(() => expect(releases.result.current.data?.items).toEqual([]));
    expect(client.getQueryData(keys.start)).toMatchObject({ context: { generation: 2 } });
    expect(pathsOf(calls).filter((p) => p === 'GET /contrast/api/v1/releases').length).toBeGreaterThanOrEqual(
      2,
    );

    // A listener whose component has left the page hears nothing more.
    listener.unmount();
    await act(async () => {
      await reset.result.current.mutateAsync(newAction());
    });
    expect(heard).toHaveLength(1);
  });

  it("never asks for a release of a generation before the page's own", async () => {
    const { calls } = mockApi();
    const { wrapper } = setUp();
    const start = renderHook(() => useWorkspaceStart(), { wrapper });
    await waitFor(() => expect(start.result.current.data).toBeDefined());
    const preview = await previewRelease({ selection: 'due_now' });
    const { release } = await approveRelease(preview.previewToken, newAction());
    const current = renderHook(() => useRelease(release.releaseId), { wrapper });
    await waitFor(() => expect(current.result.current.data?.release.orders).toHaveLength(94));
    // An address kept from before a reset: generation 0 is older than the page's 1, so nothing is asked.
    const asked = calls.length;
    const old = renderHook(() => useRelease('rel-0-1'), { wrapper });
    expect(old.result.current.fetchStatus).toBe('idle');
    expect(calls).toHaveLength(asked);
  });

  it('reads GET /health/ready', async () => {
    mockApi({ changedSwitches: ['CONTRAST_PACKING_ROUTE'] });
    const { wrapper } = setUp();
    const ready = renderHook(() => useReady(), { wrapper });
    await waitFor(() => expect(ready.result.current.data?.state).toBe('ok'));
    const mode = ready.result.current.data!.checks.find((c) => c.id === 'mode');
    expect(mode?.mode?.changedSwitches).toEqual(['CONTRAST_PACKING_ROUTE']);
  });
});
