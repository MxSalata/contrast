import { QueryClientProvider } from '@tanstack/react-query';
import { renderHook, waitFor } from '@testing-library/react';
import type { ReactNode } from 'react';
import { afterEach, describe, expect, it, vi } from 'vitest';
import { mockApi } from '@/devmock/testing';
import { getBoard, getOrderEvidence, getPart } from './client';
import { createQueryClient, useBoard, useOrderEvidence, usePart } from './hooks';

afterEach(() => vi.unstubAllGlobals());

function wrapper() {
  const client = createQueryClient();
  return ({ children }: { children: ReactNode }) => (
    <QueryClientProvider client={client}>{children}</QueryClientProvider>
  );
}

describe('the evidence reads', () => {
  it('reads an order and a part at their routes, and sends around only without a cursor', async () => {
    const { calls } = mockApi();
    await getOrderEvidence('ee05a91c-f442-4a86-847b-0d0cd7c277d9');
    await getPart('PART001');
    await getBoard({ tab: 'due_now', around: 'ee05a91c-f442-4a86-847b-0d0cd7c277d9', limit: 5 });
    await getBoard({ tab: 'due_now', around: 'ee05a91c-f442-4a86-847b-0d0cd7c277d9', cursor: '5' });
    const urls = calls.map((c) => new URL(c.url));
    expect(urls[0].pathname).toBe('/contrast/api/v1/orders/ee05a91c-f442-4a86-847b-0d0cd7c277d9/evidence');
    expect(urls[1].pathname).toBe('/contrast/api/v1/parts/PART001');
    expect(urls[2].searchParams.get('around')).toBe('ee05a91c-f442-4a86-847b-0d0cd7c277d9');
    expect(urls[3].searchParams.get('around')).toBeNull();
    expect(urls[3].searchParams.get('cursor')).toBe('5');
  });

  it('reads nothing while no order or part is selected', async () => {
    const { calls } = mockApi();
    const order = renderHook(() => useOrderEvidence(null), { wrapper: wrapper() });
    const part = renderHook(() => usePart(null), { wrapper: wrapper() });
    await waitFor(() => expect(calls.length).toBeGreaterThan(0));
    expect(order.result.current.fetchStatus).toBe('idle');
    expect(part.result.current.fetchStatus).toBe('idle');
    expect(calls.some((c) => /\/orders\/|\/parts\//.test(c.url))).toBe(false);
  });

  it("keeps each order's answer to that order, so a change of selection never shows the earlier order's answer", async () => {
    const { api } = mockApi();
    const [a, b] = api.rows().filter((r) => r.state === 'short');
    const { result, rerender } = renderHook(({ id }) => useOrderEvidence(id), {
      wrapper: wrapper(),
      initialProps: { id: a.orderId },
    });
    await waitFor(() => expect(result.current.data?.order.orderId).toBe(a.orderId));
    rerender({ id: b.orderId });
    expect(result.current.data?.order.orderId ?? b.orderId).toBe(b.orderId);
    await waitFor(() => expect(result.current.data?.order.orderId).toBe(b.orderId));
  });

  it('reads the board page around an order', async () => {
    const { api } = mockApi();
    const id = api.reference.demonstrationOrderId;
    const { result } = renderHook(() => useBoard('due_now', id), { wrapper: wrapper() });
    await waitFor(() => expect(result.current.data).toBeDefined());
    const items = result.current.data!.pages[0].items;
    expect(items[2].orderId).toBe(id);
    expect(items[2].expiryBoundary).toBe(api.reference.orders.find((o) => o.id === id)!.expiryBoundary);
  });
});
