import { act, screen, waitFor, within } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { afterEach, describe, expect, it, vi } from 'vitest';
import { approveRelease, newAction, previewRelease } from '@/api/client';
import { gate } from '@/devmock/testing';
import { renderPage } from '@/test/app';
import { DEMO_FULL, demoFull, refuseStarts } from '@/test/refuseStarts';
import { packingListHref } from '@/routes';

afterEach(() => {
  vi.unstubAllGlobals();
  window.location.hash = '';
  localStorage.clear();
});

const pause = (ms: number) => act(() => new Promise((done) => setTimeout(done, ms)));

describe('a change of generation on the whole page', () => {
  it('returns to the board when the workspace is reset from an open packing list address', async () => {
    const { calls } = renderPage();
    await screen.findByTestId('board-summary');
    const preview = await previewRelease({ selection: 'due_now' });
    const { release } = await approveRelease(preview.previewToken, newAction());
    window.location.hash = packingListHref(release.releaseId);
    await waitFor(() => expect(window.location.hash).toBe(`#/releases/${release.releaseId}/packing`));
    await screen.findByTestId('packing-totals', {}, { timeout: 8000 });

    // Reset as a person does: the header's button, then its confirmation.
    const asked = calls.length;
    const user = userEvent.setup();
    await user.click(screen.getByRole('button', { name: 'Reset this workspace' }));
    const confirm = await screen.findByRole('dialog', { name: 'Reset this workspace?' });
    await user.click(within(confirm).getByRole('button', { name: 'Reset this workspace' }));
    await waitFor(() => expect(window.location.hash).toBe('#/'), { timeout: 8000 });
    await waitFor(() => expect(screen.queryByTestId('packing-list')).toBeNull());
    // The new generation is read afresh: no release stands, and the board counts nothing released.
    expect(
      await screen.findByText(
        'No release yet. To release only some orders, tick them first.',
        {},
        { timeout: 8000 },
      ),
    ).toBeInTheDocument();
    await waitFor(() => expect(screen.getByTestId('board-summary')).toHaveTextContent('0 released.'));
    const after = calls.slice(asked).map((r) => new URL(r.url).pathname);
    expect(after).toContain('/contrast/api/v1/releases');
    expect(after).toContain('/contrast/api/v1/board');
  }, 60_000);

  it('shows only the notice when the workspace expires while an approval is in flight and the fresh start is refused, and reads nothing until "Start again"', async () => {
    const user = userEvent.setup();
    // The approval is made at once; its answer is held until the workspace has expired and the notice is shown.
    const approvalAnswer = gate();
    const { api, calls } = renderPage('#/', {
      answerDelayMs: (path, method) =>
        path === '/releases' && method === 'POST' ? approvalAnswer.closed : 0,
    });
    const release = await screen.findByRole('region', { name: 'Release' });
    await user.click(
      await within(release).findByRole('button', { name: "Review today's release (94 orders)" }),
    );
    const approve = await within(release).findByRole('button', { name: /^Release these [\d,]+ orders$/ });
    await user.click(approve);

    // While the approval waits for its answer, the workspace expires and the next read meets the 410; the fresh start the
    // page then sends by itself is refused, because the demo is full.
    refuseStarts(1, demoFull);
    api.expire();
    await user.click(
      within(screen.getByRole('region', { name: 'Orders' })).getByRole('tab', { name: /^Released\b/ }),
    );
    const notice = await screen.findByTestId('workspace-expired');
    expect(notice).toHaveTextContent(
      'This demo workspace is no longer here: each one lasts 24 hours at most, and a clean restart of the demo ends them all. Nothing you did is kept.',
    );
    expect(screen.getByTestId('start-again-error')).toHaveTextContent(DEMO_FULL);
    expect(screen.queryByRole('region')).toBeNull();
    expect(screen.queryByRole('banner')).toBeNull();
    expect(window.location.hash).toBe('#/');
    approvalAnswer.open();

    // The approval's late answer, a 201 for the generation that has ended, is ignored: no release line is painted,
    // and nothing more is asked while the notice stands.
    await pause(700);
    const asked = calls.length;
    await pause(1200);
    expect(calls).toHaveLength(asked);
    expect(screen.queryByText(/^Release these [\d,]+ orders$/)).toBeNull();
    expect(screen.queryByTestId('release-rel-1-1')).toBeNull();
    expect(screen.queryByText(/orders released/)).toBeNull();

    await user.click(within(notice).getByRole('button', { name: 'Start again' }));
    expect(await screen.findByTestId('board-summary', {}, { timeout: 8000 })).toHaveTextContent(
      '0 released.',
    );
    expect(screen.queryByTestId('workspace-expired')).toBeNull();
    const startedWith = calls.slice(asked)[0];
    expect([startedWith.method, new URL(startedWith.url).pathname]).toEqual([
      'POST',
      '/contrast/api/v1/workspace',
    ]);
    expect(
      await screen.findByText('No release yet. To release only some orders, tick them first.'),
    ).toBeInTheDocument();
  });

  it('says why the fresh start and "Start again" did not work, and leaves the notice in place', async () => {
    const user = userEvent.setup();
    const { api } = renderPage('#/', { delayMs: () => 0 });
    await screen.findByTestId('board-summary');
    // POST /workspace is not answering: the page's own start shows its words, and so does each press.
    const sent = refuseStarts(2, () => new Response('<html>Bad Gateway</html>', { status: 502 }));
    api.expire();
    await user.click(
      within(screen.getByRole('region', { name: 'Orders' })).getByRole('tab', { name: /^Released\b/ }),
    );
    const notice = await screen.findByTestId('workspace-expired');
    expect(await screen.findByTestId('start-again-error')).toHaveTextContent(
      'Contrast is not answering just now: give it a minute and try again.',
    );
    await user.click(within(notice).getByRole('button', { name: 'Start again' }));
    await waitFor(() => expect(sent.starts).toBe(2));
    expect(await screen.findByTestId('start-again-error')).toHaveTextContent(
      'Contrast is not answering just now: give it a minute and try again.',
    );
    expect(screen.getByTestId('workspace-expired')).toBeInTheDocument();
  });
});
