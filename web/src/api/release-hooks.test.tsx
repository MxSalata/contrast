import { QueryClientProvider } from '@tanstack/react-query';
import { act, renderHook, waitFor } from '@testing-library/react';
import type { ReactNode } from 'react';
import { afterEach, describe, expect, it, vi } from 'vitest';
import { mockApi } from '@/devmock/testing';
import { useReadPlanAgain } from '@/panels/board/plan';
import { approveRelease, isOperationAnswer, newAction, previewRelease } from './client';
import {
  createQueryClient,
  useApprove,
  useAudit,
  useCancelRelease,
  useImportReport,
  useOperation,
  useRefreshPlan,
  useResetWorkspace,
  useStartPacking,
} from './hooks';

afterEach(() => vi.unstubAllGlobals());

function wrapper() {
  const client = createQueryClient();
  return ({ children }: { children: ReactNode }) => (
    <QueryClientProvider client={client}>{children}</QueryClientProvider>
  );
}

async function releaseDueNow() {
  const preview = await previewRelease({ selection: 'due_now' });
  return approveRelease(preview.previewToken, newAction());
}

describe('the hooks of the release, the packing list and the drawer', () => {
  it('starts packing and follows the operation until packing has started', async () => {
    const { api, calls } = mockApi({ packingStartMs: 30 });
    await releaseDueNow();
    api.setPacking('rel-1-1', 'open', '41');
    const wrap = wrapper();
    const start = renderHook(() => useStartPacking('rel-1-1'), { wrapper: wrap });
    let operationId = '';
    await act(async () => {
      const answer = await start.result.current.mutateAsync(newAction());
      if (isOperationAnswer(answer)) operationId = answer.operation.operationId;
    });
    expect(operationId).toMatch(/^op-1-\d+$/);
    const follow = renderHook(() => useOperation(operationId), { wrapper: wrap });
    // The operation is read again once a second: the wait leaves room for a slow machine.
    await waitFor(() => expect(follow.result.current.data?.operation.state).toBe('succeeded'), {
      timeout: 20_000,
    });
    expect(calls.filter((c) => c.url.endsWith(`/operations/${operationId}`)).length).toBeGreaterThanOrEqual(
      1,
    );
    const release = await (
      await api.handle(new Request('http://localhost/contrast/api/v1/releases/rel-1-1'))
    ).json();
    expect(release.release.packingStartedAt).not.toBeNull();
  });

  it('reads no operation while none is named', async () => {
    const { calls } = mockApi();
    const follow = renderHook(() => useOperation(null), { wrapper: wrapper() });
    await waitFor(() => expect(calls.length).toBeGreaterThan(0));
    expect(follow.result.current.fetchStatus).toBe('idle');
    expect(calls.some((c) => c.url.includes('/operations/'))).toBe(false);
  });

  it('cancels a release and reads its audit item, and reads the import report', async () => {
    mockApi();
    await releaseDueNow();
    const wrap = wrapper();
    const cancel = renderHook(() => useCancelRelease('rel-1-1'), { wrapper: wrap });
    await act(async () => {
      const answer = await cancel.result.current.mutateAsync({ action: newAction(), reason: 'Wrong day' });
      expect(answer.release.state).toBe('cancelled');
    });
    const audit = renderHook(() => useAudit({ type: 'release_cancelled' }), { wrapper: wrap });
    await waitFor(() => expect(audit.result.current.data?.items).toHaveLength(1));
    expect(audit.result.current.data!.items[0].subject).toEqual({ type: 'release', id: 'rel-1-1' });
    const report = renderHook(() => useImportReport(), { wrapper: wrap });
    await waitFor(() => expect(report.result.current.data?.report.snapshotMatch).toBe(true));
  });

  it('refreshes the plan and resets the workspace to its next generation', async () => {
    mockApi();
    const wrap = wrapper();
    const refresh = renderHook(() => useRefreshPlan(), { wrapper: wrap });
    const reset = renderHook(() => useResetWorkspace(), { wrapper: wrap });
    await act(async () => {
      expect((await refresh.result.current.mutateAsync()).published).toBe(false);
      const answer = await reset.result.current.mutateAsync(newAction());
      expect(answer.context.generation).toBe(answer.previousGeneration + 1);
    });
  });

  it("marks the next lot's answers and each shortage to be read again after an approval, a cancel and a new plan", async () => {
    mockApi();
    const inner = globalThis.fetch;
    // The mock's plan does not move on a refresh; here the answer says a new plan was published.
    vi.stubGlobal('fetch', async (input: RequestInfo | URL, init?: RequestInit) => {
      const answer = await inner(input, init);
      const url = typeof input === 'string' || input instanceof URL ? String(input) : input.url;
      if (!url.endsWith('/plan/refresh')) return answer;
      const body = await answer.json();
      return new Response(JSON.stringify({ ...body, published: true }), {
        status: answer.status,
        headers: answer.headers,
      });
    });
    const client = createQueryClient();
    const wrap = ({ children }: { children: ReactNode }) => (
      <QueryClientProvider client={client}>{children}</QueryClientProvider>
    );
    const nextLot = ['next-lot', 'PART004', 1, '2026-12-11'];
    const shortage = ['shortage', 'se-1-PART001-1'];
    const seed = () => {
      client.setQueryData(nextLot, { seeded: true });
      client.setQueryData(shortage, { seeded: true });
      expect(client.getQueryState(nextLot)?.isInvalidated).toBe(false);
      expect(client.getQueryState(shortage)?.isInvalidated).toBe(false);
    };
    const marked = () => {
      expect(client.getQueryState(nextLot)?.isInvalidated).toBe(true);
      expect(client.getQueryState(shortage)?.isInvalidated).toBe(true);
    };
    const approve = renderHook(() => useApprove(), { wrapper: wrap });
    const cancel = renderHook(() => useCancelRelease('rel-1-1'), { wrapper: wrap });
    const refresh = renderHook(() => useRefreshPlan(), { wrapper: wrap });
    seed();
    const preview = await previewRelease({ selection: 'due_now' });
    await act(async () => {
      await approve.result.current.mutateAsync({ previewToken: preview.previewToken, action: newAction() });
    });
    marked();
    seed();
    await act(async () => {
      await cancel.result.current.mutateAsync({ action: newAction() });
    });
    marked();
    seed();
    await act(async () => {
      expect((await refresh.result.current.mutateAsync()).published).toBe(true);
    });
    marked();
    // The evidence panel's answer from a newer plan than the board's reads the same again.
    const planAgain = renderHook(() => useReadPlanAgain(), { wrapper: wrap });
    seed();
    act(() => planAgain.result.current());
    marked();
  });
});
