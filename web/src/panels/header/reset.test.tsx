import { screen, waitFor, within } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { afterEach, describe, expect, it, vi } from 'vitest';
import { approveRelease, getWorkspace, newAction, previewRelease } from '@/api/client';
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

  it('says that another tab or browser reset the workspace first, follows that reset, and offers its own reset again once closed', async () => {
    let first = true;
    const { calls } = renderHeaderPage('#/', {
      before: (path, request) => {
        if (first && path === '/workspace/reset' && request.method === 'POST') {
          first = false;
          return refusal(409, 'generation_ended', 'This workspace was reset.');
        }
        return undefined;
      },
    });
    await screen.findByTestId('board-summary', {}, { timeout: 20_000 });
    const { dialog } = await openConfirmation();
    await user().click(within(dialog).getByRole('button', { name: RESET_IDLE }));
    // The confirmation stays, or comes back once the page has read the workspace again, and says what happened in place
    // of the reset's button; no refusal is shown.
    const said = await screen.findByTestId('header-reset-elsewhere', {}, { timeout: 20_000 });
    expect(said).toHaveTextContent(
      /^This workspace had already been reset, in another tab or browser\. The page now shows it as that reset left it\.$/,
    );
    expect(said).toHaveAttribute('role', 'status');
    const shown = screen.getByRole('dialog', { name: RESET_CONFIRM_TITLE });
    expect(within(shown).queryByTestId('header-reset-error')).toBeNull();
    expect(within(shown).queryByTestId('header-reset-confirm')).toBeNull();
    expect(within(shown).queryByTestId('header-reset-body')).toBeNull();
    // The page reads the workspace again from its start.
    await waitFor(
      () =>
        expect(
          calls.filter((r) => r.method === 'POST' && new URL(r.url).pathname.endsWith('/workspace')).length,
        ).toBeGreaterThanOrEqual(2),
      { timeout: 20_000 },
    );
    await screen.findByTestId('board-summary', {}, { timeout: 20_000 });

    const stays = screen.getByRole('dialog', { name: RESET_CONFIRM_TITLE });
    await user().click(within(stays).getByRole('button', { name: KEEP_WORKING }));
    await waitFor(() => expect(screen.queryByRole('dialog', { name: RESET_CONFIRM_TITLE })).toBeNull(), {
      timeout: 20_000,
    });
    // Opened again, it is the plain confirmation, and its reset goes through.
    const again = await openConfirmation();
    expect(within(again.dialog).queryByTestId('header-reset-elsewhere')).toBeNull();
    expect(within(again.dialog).queryByTestId('header-reset-error')).toBeNull();
    expect(again.dialog).toHaveTextContent(RESET_CONFIRM_BODY);
    await user().click(within(again.dialog).getByRole('button', { name: RESET_IDLE }));
    await waitFor(() => expect(screen.queryByRole('dialog', { name: RESET_CONFIRM_TITLE })).toBeNull(), {
      timeout: 20_000,
    });
    expect(resets(calls)).toHaveLength(2);
  }, 60_000);

  it('keeps the confirmation and says so when a read of the page hears of the reset made elsewhere before its own reset is answered', async () => {
    // The reset is held while another tab's reset has already ended the generation: a read sent meanwhile is refused
    // first, then the reset itself.
    const resetAnswer = gate();
    let holding = false;
    const { calls } = renderHeaderPage('#/', {
      before: async (path, request) => {
        if (path === '/workspace/reset' && request.method === 'POST') {
          holding = true;
          await resetAnswer.closed;
          holding = false;
          return refusal(409, 'generation_ended', 'This workspace was reset.');
        }
        if (holding && request.method === 'GET')
          return refusal(409, 'generation_ended', 'This workspace was reset.');
        return undefined;
      },
    });
    await screen.findByTestId('board-summary', {}, { timeout: 20_000 });
    const { dialog } = await openConfirmation();
    await user().click(within(dialog).getByRole('button', { name: RESET_IDLE }));
    await waitFor(() => expect(holding).toBe(true));
    await getWorkspace().catch(() => undefined);
    // The end the read heard of did not close the confirmation: the reset of this tab is still on its way.
    expect(screen.getByRole('dialog', { name: RESET_CONFIRM_TITLE })).toBeInTheDocument();
    resetAnswer.open();
    const said = await screen.findByTestId('header-reset-elsewhere', {}, { timeout: 20_000 });
    expect(said).toHaveTextContent(
      /^This workspace had already been reset, in another tab or browser\. The page now shows it as that reset left it\.$/,
    );
    const shown = screen.getByRole('dialog', { name: RESET_CONFIRM_TITLE });
    expect(within(shown).queryByTestId('header-reset-error')).toBeNull();
    await screen.findByTestId('board-summary', {}, { timeout: 20_000 });
    const stays = screen.getByRole('dialog', { name: RESET_CONFIRM_TITLE });
    expect(resets(calls)).toHaveLength(1);
    // Closed, it leaves the page as the other tests find it: no "already reset" kept for the next opening.
    await user().click(within(stays).getByRole('button', { name: KEEP_WORKING }));
    await waitFor(() => expect(screen.queryByRole('dialog', { name: RESET_CONFIRM_TITLE })).toBeNull(), {
      timeout: 20_000,
    });
    const again = await openConfirmation();
    expect(within(again.dialog).queryByTestId('header-reset-elsewhere')).toBeNull();
    await user().click(within(again.dialog).getByRole('button', { name: KEEP_WORKING }));
    await waitFor(() => expect(screen.queryByRole('dialog', { name: RESET_CONFIRM_TITLE })).toBeNull(), {
      timeout: 20_000,
    });
  }, 60_000);

  it('closes the confirmation and says nothing of another tab when a read hears of the end its own reset made before that reset is answered', async () => {
    // The reset is held after it has ended the generation on the server: a read sent meanwhile is refused, then the
    // reset itself is answered as made.
    const resetAnswer = gate();
    let holding = false;
    const { calls } = renderHeaderPage('#/', {
      before: async (path, request) => {
        if (path === '/workspace/reset' && request.method === 'POST') {
          holding = true;
          await resetAnswer.closed;
          holding = false;
          return undefined;
        }
        if (holding && request.method === 'GET')
          return refusal(409, 'generation_ended', 'This workspace was reset.');
        return undefined;
      },
    });
    await screen.findByTestId('board-summary', {}, { timeout: 20_000 });
    const { dialog } = await openConfirmation();
    await user().click(within(dialog).getByRole('button', { name: RESET_IDLE }));
    await waitFor(() => expect(holding).toBe(true));
    await getWorkspace().catch(() => undefined);
    resetAnswer.open();
    await waitFor(() => expect(screen.queryByRole('dialog', { name: RESET_CONFIRM_TITLE })).toBeNull(), {
      timeout: 20_000,
    });
    await screen.findByTestId('board-summary', {}, { timeout: 20_000 });
    expect(screen.queryByTestId('header-reset-elsewhere')).toBeNull();
    expect(screen.queryByRole('dialog', { name: RESET_CONFIRM_TITLE })).toBeNull();
    expect(resets(calls)).toHaveLength(1);
    // Opened again, it offers the reset plainly.
    const again = await openConfirmation();
    expect(within(again.dialog).queryByTestId('header-reset-elsewhere')).toBeNull();
    expect(within(again.dialog).getByTestId('header-reset-body')).toBeInTheDocument();
    await user().click(within(again.dialog).getByRole('button', { name: KEEP_WORKING }));
    await waitFor(() => expect(screen.queryByRole('dialog', { name: RESET_CONFIRM_TITLE })).toBeNull(), {
      timeout: 20_000,
    });
  }, 60_000);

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
