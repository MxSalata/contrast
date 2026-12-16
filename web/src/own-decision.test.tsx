// The board and the shortage view after the reader's own decision, before either is read again: from the answer to his
// choice they say the decision is being saved, and nothing on them asks for it or marks the order to start with.
import { screen, waitFor, within } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { afterEach, describe, expect, it, vi } from 'vitest';
import { gate } from '@/devmock/testing';
import { renderPage } from '@/test/app';

afterEach(() => {
  vi.unstubAllGlobals();
  window.location.hash = '';
  localStorage.clear();
});

const WAIT = 20_000;
const EPISODE = 'se-1-PART001-1';

/** Every read of the shortage and the board held while armed, as a slow instance answers them. */
function slowReads() {
  let armed = false;
  const held = gate();
  return {
    arm: () => (armed = true),
    open: held.open,
    answerDelayMs: (path: string, method: string) =>
      armed && method === 'GET' && /^\/(shortages|board)/.test(path) ? held.closed : 0,
  };
}

describe("the page after the reader's own decision, before it is read again", () => {
  it('says the decision is being saved and no longer marks the order to start with', async () => {
    const user = userEvent.setup();
    const slow = slowReads();
    renderPage('#/', { answerDelayMs: slow.answerDelayMs });
    await screen.findByTestId('board-summary', {}, { timeout: WAIT });
    await waitFor(() => expect(screen.getByTestId('start-here')).toBeVisible(), { timeout: WAIT });
    await user.click(
      within(screen.getByTestId(`shortage-${EPISODE}`)).getByRole('link', { name: 'See the shortage' }),
    );
    const area = await screen.findByTestId('decision-area', {}, { timeout: WAIT });
    // Choosing the card decides nothing: the button under the cards does.
    await user.click(await within(area).findByRole('radio', { name: /Ask the dock/ }, { timeout: WAIT }));
    const ask = within(area).getByRole('button', { name: 'Decide: ask the dock' });
    slow.arm();
    await user.click(ask);
    // The view under it: the choice is being saved; the steps in the product and the link to Decide say nothing older.
    await waitFor(() => expect(screen.queryByTestId('fix-decide')).toBeNull(), { timeout: WAIT });
    expect(screen.getByTestId('product-step-task')).toHaveTextContent('Saving the decision');
    expect(screen.getByRole('main')).not.toHaveTextContent(/waiting for the decision|Decision needed/);
    await user.click(screen.getByTestId('back-to-board'));
    const line = await screen.findByTestId(`shortage-line-${EPISODE}`, {}, { timeout: WAIT });
    expect(line).toHaveTextContent('Candy canes short: 3 orders due now blocked. Saving the decision.');
    expect(screen.getByRole('main')).not.toHaveTextContent(/Decision needed/);
    expect(screen.queryByTestId('start-here')).toBeNull();
    slow.open();
    await waitFor(
      () =>
        expect(line).toHaveTextContent(
          /^Decided \d\d:\d\d \S+: ask the dock\. Candy canes short: 3 orders due now blocked\.$/,
        ),
      {
        timeout: WAIT,
      },
    );
  }, 60_000);
});
