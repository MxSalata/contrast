// The cancel's dialog, opened and closed by the page around it: each opening has its own form, and the cancel's answer
// closes only the opening that sent it.
import { MantineProvider } from '@mantine/core';
import { QueryClientProvider } from '@tanstack/react-query';
import { render, screen, waitFor, within } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { useState } from 'react';
import { afterEach, describe, expect, it, vi } from 'vitest';
import { approveRelease, createWorkspace, newAction, previewRelease } from '@/api/client';
import { createQueryClient } from '@/api/hooks';
import type { Release } from '@/api/types';
import { gate, mockApi } from '@/devmock/testing';
import { theme } from '@/kit/theme';
import { CancelReleaseDialog } from './CancelReleaseDialog';

afterEach(() => vi.unstubAllGlobals());

const WAIT = 10_000;

function Opener({ release }: { release: Release }) {
  const [opened, setOpened] = useState(false);
  return (
    <>
      <button type="button" onClick={() => setOpened(true)}>
        Open
      </button>
      <CancelReleaseDialog release={release} opened={opened} onClose={() => setOpened(false)} />
    </>
  );
}

describe('the cancel dialog', () => {
  it('closes only the opening whose cancel was answered, and draws a new form at each opening', async () => {
    const answer = gate();
    let holding = false;
    mockApi({
      answerDelayMs: (path, method) =>
        holding && method === 'POST' && path.endsWith('/cancel') ? answer.closed : 0,
    });
    await createWorkspace();
    const preview = await previewRelease({ selection: 'due_now' });
    const { release } = await approveRelease(preview.previewToken, newAction());
    const user = userEvent.setup();
    render(
      <MantineProvider theme={theme}>
        <QueryClientProvider client={createQueryClient()}>
          <Opener release={release} />
        </QueryClientProvider>
      </MantineProvider>,
    );
    const open = async () => {
      await user.click(screen.getByRole('button', { name: 'Open' }));
      return screen.findByRole('dialog', { name: 'Cancel this release' }, { timeout: WAIT });
    };
    let dialog = await open();
    await user.type(within(dialog).getByTestId('cancel-reason'), 'first');
    holding = true;
    await user.click(within(dialog).getByRole('button', { name: 'Cancel release' }));
    await user.click(within(dialog).getByRole('button', { name: 'Keep the release' }));
    // Opened again inside the fade: a new form, with nothing typed.
    dialog = await open();
    await waitFor(() => expect(within(dialog).getByTestId('cancel-reason')).toHaveValue(''), {
      timeout: WAIT,
    });
    // The first opening's answer arrives: the second opening stays.
    answer.open();
    await new Promise((done) => setTimeout(done, 500));
    expect(screen.getByRole('dialog', { name: 'Cancel this release' })).toBeInTheDocument();
    expect(
      within(screen.getByRole('dialog', { name: 'Cancel this release' })).getByTestId('cancel-reason'),
    ).toHaveValue('');
  }, 30_000);
});
