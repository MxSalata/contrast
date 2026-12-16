import { QueryClientProvider } from '@tanstack/react-query';
import { act, renderHook, waitFor } from '@testing-library/react';
import type { ReactNode } from 'react';
import { afterEach, describe, expect, it, vi } from 'vitest';
import { gate, mockApi } from '@/devmock/testing';
import { approveRelease, newAction, previewRelease } from './client';
import { createQueryClient, keys, useRelease, useReleases, useWorkspaceStart } from './hooks';
import type { ReleaseEnvelope, ReleaseList } from './types';

afterEach(() => vi.unstubAllGlobals());

/**
 * The page and the mock, with one read that can be held: the next GET of `path` is taken by the mock at once (it reads
 * the release as it stands then), and its answer waits until the test opens the gate.
 */
function setUp() {
  let held: { path: string; taken: () => void; late: Promise<void> } | null = null;
  const { api, calls } = mockApi({
    answerDelayMs: (path, method) => {
      if (!held || method !== 'GET' || path !== held.path) return 0;
      const { taken, late } = held;
      held = null;
      taken();
      return late;
    },
  });
  const client = createQueryClient();
  const wrapper = ({ children }: { children: ReactNode }) => (
    <QueryClientProvider client={client}>{children}</QueryClientProvider>
  );
  /** Holds the answer of the next read of `path`; resolves once the mock has taken that read. */
  const holdNext = (path: string) => {
    const taken = gate();
    const late = gate();
    held = { path, taken: taken.open, late: late.closed };
    return { taken: taken.closed, answer: late.open };
  };
  return { api, calls, client, wrapper, holdNext };
}

/** The page started, with today's release approved and its packing task still being made. */
async function approved(wrapper: ({ children }: { children: ReactNode }) => ReactNode) {
  const start = renderHook(() => useWorkspaceStart(), { wrapper });
  await waitFor(() => expect(start.result.current.data).toBeDefined());
  const preview = await previewRelease({ selection: 'due_now' });
  const { release } = await approveRelease(preview.previewToken, newAction());
  return release.releaseId;
}

const taskOf = (e: ReleaseEnvelope | undefined) => e?.release.packingTask.state;
const listedTaskOf = (l: ReleaseList | undefined, releaseId: string) =>
  l?.items.find((r) => r.releaseId === releaseId)?.packingTask.state;

describe('an answer that arrives after a newer one', () => {
  it("never takes a release's own read back to the standing before a list read asked later", async () => {
    const { api, client, wrapper, holdNext } = setUp();
    const releaseId = await approved(wrapper);
    const seen: (string | undefined)[] = [];
    const detail = renderHook(
      () => {
        const q = useRelease(releaseId);
        seen.push(taskOf(q.data));
        return q;
      },
      { wrapper },
    );
    const list = renderHook(() => useReleases(), { wrapper });
    await waitFor(() => expect(taskOf(detail.result.current.data)).toBe('pending'));
    await waitFor(() => expect(listedTaskOf(list.result.current.data, releaseId)).toBe('pending'));

    // The release's read is asked first and taken while the task is still being made; its answer is held.
    const slow = holdNext(`/releases/${releaseId}`);
    let detailRead!: Promise<unknown>;
    act(() => {
      detailRead = client.refetchQueries({ queryKey: keys.release(releaseId) }, { cancelRefetch: false });
    });
    await slow.taken;
    // The product opens the task; the list, asked after the release's read, is answered first and says so.
    api.setPacking(releaseId, 'open', '41');
    await act(() => client.refetchQueries({ queryKey: keys.releases }, { cancelRefetch: false }));
    expect(listedTaskOf(client.getQueryData<ReleaseList>(keys.releases), releaseId)).toBe('open');
    await waitFor(() => expect(taskOf(detail.result.current.data)).toBe('open'));

    // The release's own answer, asked before the list's, arrives last: the page keeps the newer standing.
    slow.answer();
    await act(() => detailRead);
    expect(taskOf(client.getQueryData<ReleaseEnvelope>(keys.release(releaseId)))).toBe('open');
    await waitFor(() => expect(taskOf(detail.result.current.data)).toBe('open'));
    expect(seen.slice(seen.indexOf('open'))).not.toContain('pending');
    // What the late answer carries beside its standing is kept: the manifest is still the release's.
    expect(detail.result.current.data?.release.orders).toHaveLength(94);
  });

  it("never takes the list back to the standing before a release's own read asked later", async () => {
    const { api, client, wrapper, holdNext } = setUp();
    const releaseId = await approved(wrapper);
    // The list as a view that has left the page holds it (the board while the packing list is open): it is still read
    // again after the reader's own action, and nothing it shows stops that read.
    const first = renderHook(() => useReleases(), { wrapper });
    await waitFor(() => expect(listedTaskOf(first.result.current.data, releaseId)).toBe('pending'));
    first.unmount();

    // The list's read is asked first and taken while the task is still being made; its answer is held.
    const slow = holdNext('/releases');
    let listRead!: Promise<unknown>;
    act(() => {
      listRead = client.refetchQueries({ queryKey: keys.releases, type: 'all' }, { cancelRefetch: false });
    });
    await slow.taken;
    // The product opens the task; the release's own read, asked after the list's, is answered first and says so.
    api.setPacking(releaseId, 'open', '41');
    const detail = renderHook(() => useRelease(releaseId), { wrapper });
    await waitFor(() => expect(taskOf(detail.result.current.data)).toBe('open'));
    expect(listedTaskOf(client.getQueryData<ReleaseList>(keys.releases), releaseId)).toBe('open');

    // The list's answer, asked before the release's read, arrives last: the list keeps the newer standing.
    slow.answer();
    await act(() => listRead);
    expect(listedTaskOf(client.getQueryData<ReleaseList>(keys.releases), releaseId)).toBe('open');
    const again = renderHook(() => useReleases(), { wrapper });
    expect(listedTaskOf(again.result.current.data, releaseId)).toBe('open');
  });

  it('takes a late answer whole when nothing newer was written meanwhile', async () => {
    const { api, client, wrapper, holdNext } = setUp();
    const releaseId = await approved(wrapper);
    const detail = renderHook(() => useRelease(releaseId), { wrapper });
    await waitFor(() => expect(taskOf(detail.result.current.data)).toBe('pending'));
    api.setPacking(releaseId, 'open', '41');
    const slow = holdNext(`/releases/${releaseId}`);
    let detailRead!: Promise<unknown>;
    act(() => {
      detailRead = client.refetchQueries({ queryKey: keys.release(releaseId) }, { cancelRefetch: false });
    });
    await slow.taken;
    slow.answer();
    await act(() => detailRead);
    expect(taskOf(client.getQueryData<ReleaseEnvelope>(keys.release(releaseId)))).toBe('open');
    await waitFor(() => expect(taskOf(detail.result.current.data)).toBe('open'));
  });
});
