import { MantineProvider } from '@mantine/core';
import { render, screen, within } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { describe, expect, it } from 'vitest';
import * as W from '@/api/words';
import { SignInLine, type ViewerSignIn } from '@/SignInLine';
import { WORKLIST_OTHER_PAGES, worklistSignInAs, worklistSignInWith } from '@/signInWords';
import { axeViolations } from '@/test/a11y';
import { renderPage } from '@/test/app';

const WAIT = 20_000;
const SIGN_IN: ViewerSignIn = { userName: 'contrast_worklist', password: 'test-only-pw-11' };

/** A link to the worklist with the line under it, as the page draws them. */
function renderLink(signIn: ViewerSignIn | null) {
  return render(
    <MantineProvider>
      <p data-testid="foot">
        <a href="/csp/sc/EnsPortal.WFWorklist.zen" target="_blank" rel="noopener" aria-describedby="line">
          the worklist
        </a>
        .
        <SignInLine id="line" account="worklist" testId="worklist-sign-in" signIn={signIn} />
      </p>
    </MantineProvider>,
  );
}

describe("the worklist's own sign-in under its link", () => {
  it('names the user limited to the worklist, with the password folded away until it is asked for', async () => {
    renderLink(SIGN_IN);
    const link = screen.getByRole('link', { name: 'the worklist' });
    expect(link).toHaveAccessibleDescription(worklistSignInAs('contrast_worklist'));
    expect(worklistSignInAs('contrast_worklist')).toBe(
      "Opens the product's sign-in page: sign in as contrast_worklist, a user limited to the worklist, which lists the open tasks.",
    );
    const toggle = screen.getByRole('button', { name: 'Show the sign-in' });
    expect(toggle).toHaveAttribute('aria-expanded', 'false');
    const box = document.getElementById(toggle.getAttribute('aria-controls') ?? '');
    expect(box).not.toBeNull();
    // Folded: no password, no Show and no Copy anywhere in the document.
    expect(document.body).not.toHaveTextContent('test-only-pw-11');
    expect(screen.queryByTestId('worklist-sign-in-open-password')).toBeNull();
    expect(screen.queryByRole('button', { name: W.SHOW_PASSWORD })).toBeNull();
    expect(screen.queryByRole('button', { name: W.COPY_PASSWORD })).toBeNull();
    expect(screen.getByTestId('foot')).not.toHaveTextContent(WORKLIST_OTHER_PAGES);
    expect(await axeViolations(screen.getByTestId('foot'))).toEqual([]);
  });

  it('unfolds by the keyboard to the user, the password as dots, Show and Copy, and folds again', async () => {
    const user = userEvent.setup();
    renderLink(SIGN_IN);
    const toggle = screen.getByRole('button', { name: 'Show the sign-in' });
    toggle.focus();
    await user.keyboard('{Enter}');
    expect(toggle).toHaveAttribute('aria-expanded', 'true');
    expect(toggle).toHaveAccessibleName('Hide the sign-in');
    const open = screen.getByTestId('worklist-sign-in-open');
    expect(document.getElementById(toggle.getAttribute('aria-controls') ?? '')).toContainElement(open);
    expect(open).toHaveTextContent(worklistSignInWith('contrast_worklist'));
    expect(worklistSignInWith('contrast_worklist')).toBe(
      'The worklist asks you to sign in: user contrast_worklist, with this password.',
    );
    // Signed in as that user, the product's other pages refuse it until Logout: the unfolded line says so.
    const otherPages = screen.getByTestId('worklist-sign-in-other-pages');
    expect(document.getElementById(toggle.getAttribute('aria-controls') ?? '')).toContainElement(otherPages);
    expect(otherPages).toHaveTextContent(WORKLIST_OTHER_PAGES);
    expect(WORKLIST_OTHER_PAGES).toBe(
      "The product's other pages refuse this user or ask for another sign-in: press Logout at the top of the worklist, then sign in as SuperUser.",
    );
    const password = screen.getByTestId('worklist-sign-in-open-password');
    expect(password).toHaveTextContent(W.PASSWORD_DOTS);
    expect(password).toHaveAccessibleName(W.PASSWORD_HIDDEN);
    expect(open).not.toHaveTextContent('test-only-pw-11');
    // The link is still described by the short line alone, never by the password.
    expect(screen.getByRole('link', { name: 'the worklist' })).toHaveAccessibleDescription(
      worklistSignInAs('contrast_worklist'),
    );
    await user.click(within(open).getByRole('button', { name: W.SHOW_PASSWORD }));
    expect(password).toHaveTextContent('test-only-pw-11');
    await user.click(within(open).getByRole('button', { name: W.COPY_PASSWORD }));
    expect(await navigator.clipboard.readText()).toBe('test-only-pw-11');
    expect(screen.getByTestId('worklist-sign-in-open-copied')).toHaveTextContent(W.COPIED);
    expect(await axeViolations(screen.getByTestId('foot'))).toEqual([]);
    toggle.focus();
    await user.keyboard('{Enter}');
    expect(toggle).toHaveAttribute('aria-expanded', 'false');
    expect(toggle).toHaveAccessibleName('Show the sign-in');
    expect(screen.queryByTestId('worklist-sign-in-open')).toBeNull();
    expect(screen.queryByTestId('worklist-sign-in-other-pages')).toBeNull();
  });

  it("keeps the administrator's line where the answer gives no sign-in for the worklist", () => {
    renderLink(null);
    expect(screen.getByRole('link', { name: 'the worklist' })).toHaveAccessibleDescription(
      W.SIGN_IN_AS_ADMINISTRATOR,
    );
    expect(screen.queryByRole('button', { name: 'Show the sign-in' })).toBeNull();
    expect(screen.getByTestId('foot')).not.toHaveTextContent('contrast_worklist');
  });

  it("reads the sign-in from the workspace's answer under the tasks view's link to the worklist", async () => {
    const user = userEvent.setup();
    renderPage('#/tasks', {
      worklist: '/csp/sc/EnsPortal.WFWorklist.zen',
      worklistPassword: 'test-only-pw-12',
    });
    const foot = await screen.findByTestId('tasks-admin-list', {}, { timeout: WAIT });
    const link = within(foot).getByRole('link', { name: /the Management Portal's Workflow Worklist/ });
    await within(foot).findByRole('button', { name: 'Show the sign-in' }, { timeout: WAIT });
    expect(link).toHaveAccessibleDescription(worklistSignInAs('contrast_worklist'));
    await user.click(within(foot).getByRole('button', { name: 'Show the sign-in' }));
    await user.click(within(foot).getByRole('button', { name: W.SHOW_PASSWORD }));
    expect(within(foot).getByTestId('tasks-admin-sign-in-open-password')).toHaveTextContent(
      'test-only-pw-12',
    );
  }, 60_000);

  it('gives no worklist sign-in where the answer has none, as on the demo', async () => {
    renderPage('#/tasks', { worklist: '/csp/sc/EnsPortal.WFWorklist.zen' });
    const foot = await screen.findByTestId('tasks-admin-list', {}, { timeout: WAIT });
    expect(
      within(foot).getByRole('link', { name: /the Management Portal's Workflow Worklist/ }),
    ).toHaveAccessibleDescription(W.SIGN_IN_AS_ADMINISTRATOR);
    expect(within(foot).queryByRole('button', { name: 'Show the sign-in' })).toBeNull();
  }, 60_000);
});
