// The packing list's address once the workspace has expired: the page makes a fresh workspace by itself, and only when
// that is refused shows the notice. The client keeps the expiry for the whole page, so this case has a file of its own.
import { MantineProvider } from '@mantine/core';
import { QueryClientProvider } from '@tanstack/react-query';
import { render, screen, waitFor } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { afterEach, expect, it, vi } from 'vitest';
import { approveRelease, createWorkspace, newAction, previewRelease } from '@/api/client';
import { createQueryClient, useWorkspaceExpired } from '@/api/hooks';
import { ExpiredPage } from '@/ExpiredPage';
import { mockApi } from '@/devmock/testing';
import { theme } from '@/kit/theme';
import { DEMO_FULL, demoFull, refuseStarts } from '@/test/refuseStarts';
import { PackingList } from './index';

afterEach(() => vi.unstubAllGlobals());

/** The list as the page holds it: while the workspace has expired, the page is the notice alone. */
function Page({ releaseId }: { releaseId: string }) {
  return useWorkspaceExpired() ? <ExpiredPage /> : <PackingList releaseId={releaseId} />;
}

it('makes a fresh workspace by itself in place of an open list, where the old release is not', async () => {
  const { api } = mockApi();
  await createWorkspace();
  const preview = await previewRelease({ selection: 'due_now' });
  const { release } = await approveRelease(preview.previewToken, newAction());
  render(
    <MantineProvider theme={theme}>
      <QueryClientProvider client={createQueryClient()}>
        <Page releaseId={release.releaseId} />
      </QueryClientProvider>
    </MantineProvider>,
  );
  await screen.findByTestId('packing-totals', {}, { timeout: 20_000 });
  // The workspace expires while the list is open; the list's next read meets the 410, and the page starts a fresh
  // workspace with no press.
  api.expire();
  await waitFor(
    () =>
      expect(screen.getByTestId('packing-gone')).toHaveTextContent(
        `Release ${release.releaseId} is not in this workspace.`,
      ),
    { timeout: 20_000 },
  );
  expect(screen.queryByTestId('workspace-expired')).toBeNull();
}, 60_000);

it('shows only the notice in place of an open list when the fresh workspace cannot be made, and asks nothing more until "Start again"', async () => {
  const { api, calls } = mockApi();
  await createWorkspace();
  const preview = await previewRelease({ selection: 'due_now' });
  const { release } = await approveRelease(preview.previewToken, newAction());
  render(
    <MantineProvider theme={theme}>
      <QueryClientProvider client={createQueryClient()}>
        <Page releaseId={release.releaseId} />
      </QueryClientProvider>
    </MantineProvider>,
  );
  await screen.findByTestId('packing-totals', {}, { timeout: 20_000 });
  // The workspace expires while the list is open; the list's next read (it reads again while the packing task is
  // pending) meets the 410, and the page's own fresh start is refused because the demo is full.
  refuseStarts(1, demoFull);
  api.expire();
  expect(await screen.findByTestId('workspace-expired', {}, { timeout: 9000 })).toHaveTextContent(
    'This demo workspace is no longer here: each one lasts 24 hours at most, and a clean restart of the demo ends them all. Nothing you did is kept.',
  );
  expect(await screen.findByTestId('start-again-error')).toHaveTextContent(DEMO_FULL);
  expect(screen.queryByTestId('packing-list')).toBeNull();
  const asked = calls.length;
  await new Promise((done) => setTimeout(done, 300));
  expect(calls.length).toBe(asked);

  // "Start again" is the way back: a new workspace, where the old release is not.
  await userEvent.click(screen.getByRole('button', { name: 'Start again' }));
  await waitFor(() =>
    expect(screen.getByTestId('packing-gone')).toHaveTextContent(
      `Release ${release.releaseId} is not in this workspace.`,
    ),
  );
}, 60_000);
