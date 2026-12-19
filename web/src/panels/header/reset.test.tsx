import { screen, waitFor, within } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { afterEach, describe, expect, it, vi } from 'vitest';
import { approveRelease, newAction, previewRelease } from '@/api/client';
import { actionTime } from '@/api/format';
import type { AuditList, WorkspaceInfo } from '@/api/types';
import * as W from '@/api/words';
import { gate } from '@/devmock/testing';
import { packingListHref } from '@/routes';
import { refusal, renderHeaderPage } from './test-page';
import {
  DEMO_WORKSPACE,
  KEEP_WORKING,
  RESET_CONFIRM_BODY,
  RESET_CONFIRM_PRODUCT,
  RESET_CONFIRM_TITLE,
  RESET_IDLE,
  resetAt,
} from './words';

afterEach(() => {
  vi.unstubAllGlobals();
  window.location.hash = '';
  localStorage.clear();
});

const user = () => userEvent.setup();
const resets = (calls: Request[]) =>
  calls.filter((r) => r.method === 'POST' && new URL(r.url).pathname.endsWith('/workspace/reset'));

async function openConfirmation() {
  const header = await screen.findByRole('banner');
  const button = await within(header).findByRole('button', { name: RESET_IDLE }, { timeout: 20_000 });
  await user().click(button);
  const dialog = await screen.findByRole('dialog', { name: RESET_CONFIRM_TITLE });
  return { header, button, dialog };
}

describe('the reset of a workspace', () => {
  it('asks first, says "Resetting" with its controls off until the answer, then reads the new generation and shows when it was reset', async () => {
    // The reset's answer waits until "Resetting" has been read.
    const resetAnswer = gate();
    const { api, calls } = renderHeaderPage('#/', {
      delayMs: (path, method) => (path === '/workspace/reset' && method === 'POST' ? resetAnswer.closed : 0),
    });
    await screen.findByTestId('board-summary', {}, { timeout: 20_000 });
    const { header, button, dialog } = await openConfirmation();
    expect(dialog).toHaveTextContent(RESET_CONFIRM_BODY);
    // It names everything a reset removes, receipts among them, and what the product keeps.
    expect(within(dialog).getByTestId('header-reset-body')).toHaveTextContent(
      'Releases, reservations, receipts and decisions made here are removed: the workspace goes back to the snapshot, and its plan is calculated again.',
    );
    expect(within(dialog).getByTestId('header-reset-product')).toHaveTextContent(
      'Supply Chain Orchestrator keeps the earlier issues and tasks, closed.',
    );
    expect(RESET_CONFIRM_PRODUCT).toBe(within(dialog).getByTestId('header-reset-product').textContent);
    // Opening the confirmation sends nothing; only the confirmation does.
    expect(resets(calls)).toHaveLength(0);
    await user().click(within(dialog).getByRole('button', { name: KEEP_WORKING }));
    await waitFor(() => expect(screen.queryByRole('dialog', { name: RESET_CONFIRM_TITLE })).toBeNull(), {
      timeout: 20_000,
    });
    await waitFor(() => expect(button).toHaveFocus());
    expect(resets(calls)).toHaveLength(0);

    const again = await openConfirmation();
    await user().click(within(again.dialog).getByRole('button', { name: RESET_IDLE }));
    // While the answer is awaited: the header's button and the confirmation say "Resetting", and neither can be pressed.
    await waitFor(() => expect(button).toHaveTextContent(W.RESETTING));
    expect(button).toBeDisabled();
    expect(within(again.dialog).getByTestId('header-reset-confirm')).toHaveTextContent(W.RESETTING);
    expect(within(again.dialog).getByRole('button', { name: KEEP_WORKING })).toBeDisabled();
    resetAnswer.open();

    await waitFor(() => expect(screen.queryByRole('dialog', { name: RESET_CONFIRM_TITLE })).toBeNull(), {
      timeout: 20_000,
    });
    await waitFor(() => expect(button).toHaveTextContent(RESET_IDLE));
    expect(button).toBeEnabled();
    await waitFor(() => expect(button).toHaveFocus());
    expect(resets(calls)).toHaveLength(1);
    expect(resets(calls)[0].headers.get('Idempotency-Key')).toBeTruthy();

    // The reset time is the newest reset in the record, in the warehouse's time zone.
    const info: WorkspaceInfo = await (
      await api.handle(new Request('http://localhost/contrast/api/v1/workspace'))
    ).json();
    expect(info.context.generation).toBe(2);
    const audit: AuditList = await (
      await api.handle(new Request('http://localhost/contrast/api/v1/audit?type=workspace_reset'))
    ).json();
    const at = audit.items[0].at;
    expect(await within(header).findByTestId('header-reset-time')).toHaveTextContent(
      resetAt(actionTime(at, info.rules.timeZone)),
    );
    expect(within(header).getByTestId('header-reset-time').textContent).toMatch(
      /^Reset \d\d:\d\d [A-Z]{3,4}$/,
    );
    await waitFor(() => expect(screen.getByTestId('board-summary')).toHaveTextContent('0 released.'));
  }, 60_000);

  it('shows a refusal in its own words, keeps the confirmation open, and sends a new request on the next press', async () => {
    let refuse = true;
    const { calls } = renderHeaderPage('#/', {
      before: (path, request) =>
        refuse && path === '/workspace/reset' && request.method === 'POST'
          ? refusal(429, 'quota_exceeded', 'A limit of this demo has been reached.')
          : undefined,
    });
    await screen.findByTestId('board-summary', {}, { timeout: 20_000 });
    const { header, button, dialog } = await openConfirmation();
    await user().click(within(dialog).getByRole('button', { name: RESET_IDLE }));
    const alert = await within(dialog).findByTestId('header-reset-error');
    expect(alert).toHaveAttribute('role', 'alert');
    expect(alert).toHaveTextContent('A limit of this demo has been reached.');
    expect(button).toHaveTextContent(RESET_IDLE);
    expect(button).toBeEnabled();
    expect(within(header).queryByTestId('header-reset-time')).toBeNull();

    refuse = false;
    await user().click(within(dialog).getByRole('button', { name: RESET_IDLE }));
    await waitFor(() => expect(screen.queryByRole('dialog', { name: RESET_CONFIRM_TITLE })).toBeNull(), {
      timeout: 20_000,
    });
    const [first, second] = resets(calls);
    expect(second.headers.get('Idempotency-Key')).not.toBe(first.headers.get('Idempotency-Key'));
    expect(await within(header).findByTestId('header-reset-time')).toBeInTheDocument();
  });

  it('says plainly that reset is not available where the installation does not have it yet', async () => {
    renderHeaderPage('#/', {
      before: (path, request) =>
        path === '/workspace/reset' && request.method === 'POST'
          ? refusal(404, 'not_found', 'Nothing by that name in this workspace.')
          : undefined,
    });
    await screen.findByTestId('board-summary', {}, { timeout: 20_000 });
    const { dialog } = await openConfirmation();
    await user().click(within(dialog).getByRole('button', { name: RESET_IDLE }));
    const alert = await within(dialog).findByTestId('header-reset-error');
    expect(alert).toHaveTextContent(/^Reset is not available on this installation yet\.$/);
    expect(dialog).not.toHaveTextContent('Nothing by that name');
  });

  it('says so when the reset got no answer, and sends the same request again when pressed again', async () => {
    let silent = true;
    const { calls } = renderHeaderPage('#/', {
      before: (path, request) => {
        if (silent && path === '/workspace/reset' && request.method === 'POST')
          return Promise.reject(new TypeError('Failed to fetch'));
        return undefined;
      },
    });
    await screen.findByTestId('board-summary', {}, { timeout: 20_000 });
    const { dialog } = await openConfirmation();
    await user().click(within(dialog).getByRole('button', { name: RESET_IDLE }));
    // No answer is no refusal: the workspace, read again, says it was not reset, and the reset is offered again.
    expect(await within(dialog).findByTestId('header-reset-lost', {}, { timeout: 20_000 })).toHaveTextContent(
      'No answer came and the workspace was not reset: you can reset it again.',
    );
    expect(within(dialog).queryByTestId('header-reset-error')).toBeNull();

    silent = false;
    await user().click(within(dialog).getByRole('button', { name: RESET_IDLE }));
    await waitFor(() => expect(screen.queryByRole('dialog', { name: RESET_CONFIRM_TITLE })).toBeNull(), {
      timeout: 20_000,
    });
    const [first, second] = resets(calls);
    expect(second.headers.get('Idempotency-Key')).toBe(first.headers.get('Idempotency-Key'));
  });

  it('pressed from an open packing list address, returns to the board on the new generation', async () => {
    renderHeaderPage();
    await screen.findByTestId('board-summary', {}, { timeout: 20_000 });
    const preview = await previewRelease({ selection: 'due_now' });
    const { release } = await approveRelease(preview.previewToken, newAction());
    window.location.hash = packingListHref(release.releaseId);
    await waitFor(() => expect(window.location.hash).toBe(`#/releases/${release.releaseId}/packing`));

    const { dialog } = await openConfirmation();
    await user().click(within(dialog).getByRole('button', { name: RESET_IDLE }));
    await waitFor(() => expect(window.location.hash).toBe('#/'));
    await waitFor(() => expect(screen.getByTestId('board-summary')).toHaveTextContent('0 released.'));
  });

  it("in a visitor's workspace, keeps the demo label and adds the reset time beside it", async () => {
    renderHeaderPage('#/', { workspace: 'visitor' });
    await screen.findByTestId('board-summary', {}, { timeout: 20_000 });
    const { header, button, dialog } = await openConfirmation();
    await user().click(within(dialog).getByRole('button', { name: RESET_IDLE }));
    await waitFor(() => expect(screen.queryByRole('dialog', { name: RESET_CONFIRM_TITLE })).toBeNull(), {
      timeout: 20_000,
    });
    const line = within(header).getByTestId('header-workspace');
    expect(await within(line).findByTestId('header-reset-time')).toHaveTextContent(
      /^Reset \d\d:\d\d [A-Z]{3,4}$/,
    );
    expect(within(line).getByTestId('header-demo')).toHaveTextContent(DEMO_WORKSPACE);
    expect(within(line).getByTestId('header-reset')).toBe(button);
    await waitFor(() => expect(button).toHaveFocus());
  });
});
