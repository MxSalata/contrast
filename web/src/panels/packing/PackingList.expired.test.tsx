// The packing list's address once the workspace has expired. The client keeps the expiry for the whole page, so this
// case has a file of its own.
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
import { PackingList } from './index';

afterEach(() => vi.unstubAllGlobals());

/** The list as the page holds it: while the workspace has expired, the page is the notice alone. */
function Page({ releaseId }: { releaseId: string }) {
  return useWorkspaceExpired() ? <ExpiredPage /> : <PackingList releaseId={releaseId} />;
}

it('shows only the expired notice in place of an open list, and asks nothing more until "Start again"', async () => {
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
  // pending) meets the 410.
  api.expire();
  expect(await screen.findByTestId('workspace-expired', {}, { timeout: 9000 })).toHaveTextContent(
    'This demo workspace has expired after 24 hours without use. Nothing you did is kept.',
  );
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
