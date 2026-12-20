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
import { FRESH_LINE, FRESH_STARTING } from '@/startRefusedWords';
import { DEMO_FULL, demoFull, refuseStarts } from '@/test/refuseStarts';
import { STARTING_AGAIN } from './words';

afterEach(() => {
  vi.unstubAllGlobals();
  window.location.hash = '';
  localStorage.clear();
});

const pause = (ms: number) => act(() => new Promise((done) => setTimeout(done, ms)));
const starts = (calls: Request[]) =>
  calls.filter((r) => r.method === 'POST' && new URL(r.url).pathname.endsWith('/workspace'));

/** The notice on its own, after the workspace's next answer was a 410: the page's own fresh start goes at once. */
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
  it('is not shown on a 410: the page starts a fresh workspace by itself, and the board and header come back with one quiet line', async () => {
    const user = userEvent.setup();
    const { api, calls } = renderHeaderPage('#/', { workspace: 'visitor' });
    await screen.findByTestId('board-summary', {}, { timeout: 20_000 });
    // The first visit has marked the start order, as it does long before any workspace expires.
    await waitFor(() => expect(localStorage.getItem('contrast.board.selectedOrder')).not.toBeNull(), {
      timeout: 20_000,
    });
    const before = starts(calls).length;
    api.expire();
    await user.click(
      within(screen.getByRole('region', { name: 'Orders' })).getByRole('tab', { name: /^Released\b/ }),
    );
    const header = await screen.findByRole('banner', {}, { timeout: 20_000 });
    expect(
      await within(header).findByRole('list', { name: W.RULES_IN_FORCE }, { timeout: 20_000 }),
    ).toBeInTheDocument();
    expect(await screen.findByTestId('fresh-workspace')).toHaveTextContent(FRESH_LINE);
    expect(screen.queryByTestId('workspace-expired')).toBeNull();
    // One start, made by the page itself, and nothing more.
    expect(starts(calls)).toHaveLength(before + 1);
    await pause(600);
    expect(starts(calls)).toHaveLength(before + 1);
    expect(window.location.hash).toBe('#/');
  });

  it('stands with Start again, and starts nothing by itself, when the workspace is gone again within a minute of its own fresh start', async () => {
    const user = userEvent.setup();
    const { api, calls } = renderHeaderPage('#/', { workspace: 'visitor' });
    await screen.findByTestId('board-summary', {}, { timeout: 20_000 });
    const before = starts(calls).length;
    api.expire();
    await user.click(
      within(screen.getByRole('region', { name: 'Orders' })).getByRole('tab', { name: /^Released\b/ }),
    );
    await screen.findByTestId('fresh-workspace', {}, { timeout: 20_000 });
    expect(starts(calls)).toHaveLength(before + 1);
    // Gone again at once: the notice stands, and no second start goes by itself.
    api.expire();
    await user.click(
      within(await screen.findByRole('region', { name: 'Orders' }, { timeout: 20_000 })).getByRole('tab', {
        name: /^Released\b/,
      }),
    );
    const notice = await screen.findByTestId('workspace-expired', {}, { timeout: 20_000 });
    expect(notice).toHaveTextContent(W.EXPIRED_NOTICE);
    // The line about the earlier fresh workspace is gone with it.
    expect(screen.queryByTestId('fresh-workspace')).toBeNull();
    await pause(600);
    expect(starts(calls)).toHaveLength(before + 1);
    expect(screen.queryByTestId('start-again-error')).toBeNull();
    await user.click(within(notice).getByRole('button', { name: W.START_AGAIN }));
    expect(await screen.findByTestId('board-summary', {}, { timeout: 20_000 })).toBeInTheDocument();
    expect(starts(calls)).toHaveLength(before + 2);
  });

  it('says only that a fresh workspace is being made while its own start runs, and ends the expiry when it answers', async () => {
    // The new workspace's answer waits until the words said meanwhile have been read.
    const startAnswer = gate();
    const { calls } = await renderExpired({
      delayMs: (path, method) => (path === '/workspace' && method === 'POST' ? startAnswer.closed : 0),
    });
    expect(await screen.findByRole('status')).toHaveTextContent(FRESH_STARTING);
    expect(screen.queryByTestId('workspace-expired')).toBeNull();
    expect(screen.queryByRole('button', { name: W.START_AGAIN })).toBeNull();
    expect(starts(calls)).toHaveLength(1);
    // Each try runs axe over the whole page, which takes seconds on a busy machine.
    await waitFor(async () => expect(await axeViolations()).toEqual([]), { timeout: 20_000 });
    startAnswer.open();
    await waitFor(() => expect(workspaceExpired()).toBe(false));
    expect(starts(calls)).toHaveLength(1);
  });

  it('stands, in its true words with the refusal in the answer\'s own, only when the fresh start is refused; "Start again" says it runs and ends the expiry', async () => {
    const user = userEvent.setup();
    // The page's own start is refused because the demo is full; the press's start waits until its words have been read.
    const startAnswer = gate();
    const mock = mockApi({
      delayMs: (path, method) => (path === '/workspace' && method === 'POST' ? startAnswer.closed : 0),
    });
    mock.api.expire();
    await getWorkspace().catch(() => undefined);
    const refused = refuseStarts(1, demoFull);
    render(
      <MantineProvider>
        <QueryClientProvider client={createQueryClient()}>
          <ExpiredNotice />
        </QueryClientProvider>
      </MantineProvider>,
    );
    const notice = await screen.findByTestId('workspace-expired');
    expect(notice).toHaveTextContent(
      'This demo workspace is no longer here: each one lasts 24 hours at most, and a clean restart of the demo ends them all. Nothing you did is kept.',
    );
    expect(screen.getByTestId('start-again-error')).toHaveTextContent(DEMO_FULL);
    expect(screen.getByTestId('start-again-status')).toBeEmptyDOMElement();
    // Nothing more is sent by itself.
    await pause(300);
    expect(refused.starts).toBe(1);
    await waitFor(async () => expect(await axeViolations()).toEqual([]), { timeout: 20_000 });

    await user.click(within(notice).getByRole('button', { name: W.START_AGAIN }));
    expect(await screen.findByTestId('start-again-status')).toHaveTextContent(STARTING_AGAIN);
    expect(within(notice).getByRole('button', { name: W.START_AGAIN })).toBeDisabled();
    startAnswer.open();
    await waitFor(() => expect(workspaceExpired()).toBe(false));
    expect(refused.starts).toBe(2);
  });

  it("says why the fresh start was refused, in the answer's words, and lets the person press Start again", async () => {
    const user = userEvent.setup();
    // POST /workspace first answers that the application is not ready, then makes the workspace.
    const { calls } = await renderExpired({ notReadyTimes: 1 });
    const error = await screen.findByTestId('start-again-error');
    expect(error).toHaveAttribute('role', 'alert');
    expect(error).toHaveTextContent('The application is not ready.');
    expect(screen.getByTestId('start-again-status')).toBeEmptyDOMElement();
    const button = screen.getByRole('button', { name: W.START_AGAIN });
    expect(button).toBeEnabled();
    expect(workspaceExpired()).toBe(true);

    await user.click(button);
    await waitFor(() => expect(workspaceExpired()).toBe(false));
    expect(screen.queryByTestId('start-again-error')).toBeNull();
    expect(starts(calls)).toHaveLength(2);
  });
});
