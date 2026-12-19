// The packing list when something does not go to plan: a start still on its way when the list is left, a cancel asked
// for meanwhile, an operation that can no longer be read, the workspace's rules not answering, a reset under way, and
// where focus goes when the list opens or turns into a sentence.
import { Button, MantineProvider } from '@mantine/core';
import { QueryClientProvider, type QueryClient } from '@tanstack/react-query';
import { act, render, screen, waitFor } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { afterEach, describe, expect, it, vi } from 'vitest';
import { approveRelease, createWorkspace, newAction, previewRelease } from '@/api/client';
import { createQueryClient, useResetWorkspace } from '@/api/hooks';
import type { MockOptions } from '@/devmock/api';
import { mockApi } from '@/devmock/testing';
import { theme } from '@/kit/theme';
import { PackingList } from './index';

afterEach(() => {
  vi.useRealTimers();
  vi.unstubAllGlobals();
});

const API = '/contrast/api/v1';
const pathOf = (r: Request) => new URL(r.url).pathname;
const startCalls = (calls: Request[]) =>
  calls.filter((r) => r.method === 'POST' && pathOf(r).endsWith('/packing/start'));

async function released(options: MockOptions = {}) {
  const mock = mockApi({ packingStartMs: 50, ...options });
  await createWorkspace();
  const preview = await previewRelease({ selection: 'due_now' });
  const { release } = await approveRelease(preview.previewToken, newAction());
  mock.api.setPacking(release.releaseId, 'open', '82');
  return { ...mock, release };
}

/** Answers the requests `when` picks with `answer` (still counted in `calls`), and passes the rest to the mock. */
function around(calls: Request[], when: (r: Request) => boolean, answer: (r: Request) => Promise<Response>) {
  const inner = globalThis.fetch;
  vi.stubGlobal('fetch', (input: RequestInfo | URL, init?: RequestInit) => {
    const url =
      typeof input === 'string' || input instanceof URL
        ? new URL(String(input), 'http://localhost')
        : input.url;
    const request = new Request(url, init);
    if (!when(request)) return inner(input, init);
    calls.push(request.clone());
    return answer(request);
  });
}

function ResetNow() {
  const reset = useResetWorkspace();
  return <Button onClick={() => reset.mutate(newAction())}>Reset now</Button>;
}

/** The list in one page that can leave it and come back, with the page's own reads kept meanwhile. */
function page(releaseId: string) {
  const client = createQueryClient();
  const ui = (shown: boolean, c: QueryClient) => (
    <MantineProvider theme={theme}>
      <QueryClientProvider client={c}>
        <ResetNow />
        {shown ? <PackingList releaseId={releaseId} /> : <p>The board</p>}
      </QueryClientProvider>
    </MantineProvider>
  );
  const view = render(ui(true, client));
  return {
    leave: () => view.rerender(ui(false, client)),
    back: () => view.rerender(ui(true, client)),
  };
}

describe('a packing start still on its way', () => {
  it('is followed again when the list is left and opened again, and no second start is offered or sent', async () => {
    const { calls, release } = await released({ packingStartOutcome: 'unanswered' });
    const user = userEvent.setup();
    const p = page(release.releaseId);
    await user.click(
      await screen.findByRole('button', { name: 'Mark packing started' }, { timeout: 20_000 }),
    );
    await user.click(screen.getByRole('button', { name: 'Yes, mark packing started' }));
    await screen.findByTestId('packing-start-pending');
    p.leave();
    await screen.findByText('The board');
    p.back();
    expect(await screen.findByTestId('packing-start-pending', {}, { timeout: 20_000 })).toBeInTheDocument();
    expect(screen.queryByRole('button', { name: 'Mark packing started' })).toBeNull();
    expect(startCalls(calls)).toHaveLength(1);
  }, 60_000);

  it('keeps "Cancel release" off, so the two changes are never sent together', async () => {
    const { release } = await released({ packingStartOutcome: 'unanswered' });
    const user = userEvent.setup();
    page(release.releaseId);
    const cancel = await screen.findByRole('button', { name: 'Cancel release' }, { timeout: 20_000 });
    expect(cancel).toBeEnabled();
    await user.click(screen.getByRole('button', { name: 'Mark packing started' }));
    await user.click(screen.getByRole('button', { name: 'Yes, mark packing started' }));
    await screen.findByTestId('packing-start-pending');
    expect(screen.getByRole('button', { name: 'Cancel release' })).toBeDisabled();
  }, 60_000);

  it('stops asking about an operation that answers 404', async () => {
    vi.useFakeTimers({ shouldAdvanceTime: true });
    const { calls, release } = await released();
    around(
      calls,
      (r) => r.method === 'GET' && pathOf(r).startsWith(`${API}/operations/`),
      async () =>
        new Response(JSON.stringify({ code: 'not_found', message: 'No operation has this id.' }), {
          status: 404,
          headers: { 'Content-Type': 'application/json' },
        }),
    );
    const user = userEvent.setup({ advanceTimers: vi.advanceTimersByTime });
    page(release.releaseId);
    await user.click(
      await screen.findByRole('button', { name: 'Mark packing started' }, { timeout: 20_000 }),
    );
    await user.click(screen.getByRole('button', { name: 'Yes, mark packing started' }));
    const polled = () => calls.filter((r) => pathOf(r).startsWith(`${API}/operations/`)).length;
    await waitFor(() => expect(polled()).toBeGreaterThan(0));
    const asked = polled();
    await act(() => vi.advanceTimersByTimeAsync(5_000));
    expect(polled()).toBe(asked);
  }, 60_000);
});

describe('the rest of the list', () => {
  it('shows the words and "Try again" when the workspace\'s rules do not come, and the list once they do', async () => {
    const { calls, release } = await released();
    let down = true;
    around(
      calls,
      (r) => down && r.method === 'GET' && pathOf(r) === `${API}/workspace`,
      () => Promise.reject(new TypeError('Failed to fetch')),
    );
    const user = userEvent.setup();
    page(release.releaseId);
    const again = await screen.findByRole('button', { name: 'Try again' }, { timeout: 20_000 });
    expect(screen.getByRole('alert')).toHaveTextContent('Contrast is not answering just now');
    down = false;
    await user.click(again);
    expect(await screen.findByTestId('packing-totals', {}, { timeout: 20_000 })).toBeInTheDocument();
  }, 60_000);

  it('moves focus to its heading when it opens', async () => {
    const { release } = await released();
    page(release.releaseId);
    await screen.findByTestId('packing-totals', {}, { timeout: 20_000 });
    await waitFor(() => expect(screen.getByRole('heading', { name: 'Packing list' })).toHaveFocus());
  }, 60_000);

  it('keeps "Cancel release" off while the workspace is being reset', async () => {
    const { calls, release } = await released();
    around(
      calls,
      (r) => r.method === 'POST' && pathOf(r) === `${API}/workspace/reset`,
      () => new Promise<Response>(() => {}),
    );
    const user = userEvent.setup();
    page(release.releaseId);
    const cancel = await screen.findByRole('button', { name: 'Cancel release' }, { timeout: 20_000 });
    expect(cancel).toBeEnabled();
    await user.click(screen.getByRole('button', { name: 'Reset now' }));
    await waitFor(() => expect(screen.getByRole('button', { name: 'Cancel release' })).toBeDisabled());
  }, 60_000);
});
