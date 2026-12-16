import { MantineProvider } from '@mantine/core';
import { QueryClientProvider } from '@tanstack/react-query';
import { act, render, screen, waitFor, within } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { afterEach, describe, expect, it, vi } from 'vitest';
import { getWorkspace, workspaceExpired } from '@/api/client';
import { createQueryClient } from '@/api/hooks';
import * as W from '@/api/words';
import type { MockOptions } from '@/devmock/api';
import { gate, mockApi } from '@/devmock/testing';
import { axeViolations } from '@/test/a11y';
import { ExpiredNotice } from './ExpiredNotice';
import { renderHeaderPage } from './test-page';
import { STARTING_AGAIN } from './words';

afterEach(() => {
  vi.unstubAllGlobals();
  window.location.hash = '';
  localStorage.clear();
});

const pause = (ms: number) => act(() => new Promise((done) => setTimeout(done, ms)));
const starts = (calls: Request[]) =>
  calls.filter((r) => r.method === 'POST' && new URL(r.url).pathname.endsWith('/workspace'));

/** The notice on its own, after the workspace's next answer was a 410. */
async function renderExpired(options: MockOptions = {}) {
  const mock = mockApi(options);
  mock.api.expire();
  await getWorkspace().catch(() => undefined);
  expect(workspaceExpired()).toBe(true);
  render(
    <MantineProvider>
      <QueryClientProvider client={createQueryClient()}>
        <ExpiredNotice />
      </QueryClientProvider>
    </MantineProvider>,
  );
  return mock;
}

describe('the expired notice', () => {
  it('appears in place of the whole page on a 410, and "Start again" pressed by the person brings the board and header back', async () => {
    const user = userEvent.setup();
    const { api, calls } = renderHeaderPage('#/', { workspace: 'visitor' });
    await screen.findByTestId('board-summary', {}, { timeout: 20_000 });
    // The first visit has selected the start order, as it does long before any workspace expires.
    await waitFor(() => expect(window.location.hash).toMatch(/^#\/orders\//), { timeout: 20_000 });
    api.expire();
    await user.click(
      within(screen.getByRole('region', { name: 'Orders' })).getByRole('tab', { name: /^Released\b/ }),
    );
    const notice = await screen.findByTestId('workspace-expired');
    expect(notice).toHaveTextContent(W.EXPIRED_NOTICE);
    expect(screen.queryByRole('banner')).toBeNull();
    // The page never starts again by itself.
    const before = starts(calls).length;
    await pause(600);
    expect(starts(calls)).toHaveLength(before);

    await user.click(within(notice).getByRole('button', { name: W.START_AGAIN }));
    const header = await screen.findByRole('banner', {}, { timeout: 20_000 });
    expect(
      await within(header).findByRole('list', { name: W.RULES_IN_FORCE }, { timeout: 20_000 }),
    ).toBeInTheDocument();
    expect(screen.queryByTestId('workspace-expired')).toBeNull();
    expect(starts(calls)).toHaveLength(before + 1);
    expect(window.location.hash).toBe('#/');
  });

  it('says the new workspace is being made while "Start again" runs, and ends the expiry when it answers', async () => {
    const user = userEvent.setup();
    // The new workspace's answer waits until the words said meanwhile have been read.
    const startAnswer = gate();
    const { calls } = await renderExpired({
      delayMs: (path, method) => (path === '/workspace' && method === 'POST' ? startAnswer.closed : 0),
    });
    const notice = screen.getByTestId('workspace-expired');
    expect(notice).toHaveTextContent(W.EXPIRED_NOTICE);
    expect(screen.getByTestId('start-again-status')).toBeEmptyDOMElement();
    await pause(300);
    expect(starts(calls)).toHaveLength(0);
    // Each try runs axe over the whole page, which takes seconds on a busy machine.
    await waitFor(async () => expect(await axeViolations()).toEqual([]), { timeout: 20_000 });

    await user.click(within(notice).getByRole('button', { name: W.START_AGAIN }));
    expect(await screen.findByRole('status')).toHaveTextContent(STARTING_AGAIN);
    expect(within(notice).getByRole('button', { name: W.START_AGAIN })).toBeDisabled();
    startAnswer.open();
    await waitFor(() => expect(workspaceExpired()).toBe(false));
    expect(starts(calls)).toHaveLength(1);
  });

  it('says why "Start again" was refused, in the answer\'s words, and lets the person press it again', async () => {
    const user = userEvent.setup();
    // POST /workspace first answers that the application is not ready, then makes the workspace.
    const { calls } = await renderExpired({ notReadyTimes: 1 });
    const button = screen.getByRole('button', { name: W.START_AGAIN });
    await user.click(button);
    const error = await screen.findByTestId('start-again-error');
    expect(error).toHaveAttribute('role', 'alert');
    expect(error).toHaveTextContent('The application is not ready.');
    expect(screen.getByTestId('start-again-status')).toBeEmptyDOMElement();
    expect(button).toBeEnabled();
    expect(workspaceExpired()).toBe(true);

    await user.click(button);
    await waitFor(() => expect(workspaceExpired()).toBe(false));
    expect(screen.queryByTestId('start-again-error')).toBeNull();
    expect(starts(calls)).toHaveLength(2);
  });
});
