// The development build's console stays quiet on the board and in the shortage view: no part is redrawn in the middle
// of another's drawing, and no read is set up without the function that asks for it.
import { screen, waitFor } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { afterEach, describe, expect, it, vi } from 'vitest';
import { renderPage } from '@/test/app';

afterEach(() => {
  vi.restoreAllMocks();
  vi.unstubAllGlobals();
  window.location.hash = '';
  localStorage.clear();
});

const WAIT = 20_000;
const LOUD = [/Cannot update a component .* while rendering a different component/, /No queryFn was passed/];

/** Every console error the test's page printed that is one of the two the development build used to print. */
function loud() {
  const spy = vi.spyOn(console, 'error');
  return () =>
    spy.mock.calls
      .map((args) => args.map(String).join(' '))
      .filter((line) => LOUD.some((re) => re.test(line)));
}

describe("the development build's console", () => {
  it('says nothing of a part redrawn while another draws, as the board and its figures answer', async () => {
    const heard = loud();
    renderPage('#/');
    expect(await screen.findByTestId('board-summary', {}, { timeout: WAIT })).toBeInTheDocument();
    await screen.findByTestId('shortage-line-se-1-PART001-1', {}, { timeout: WAIT });
    expect(heard()).toEqual([]);
  }, 60_000);

  it('says nothing of a read with no function in the shortage view, through a decision', async () => {
    const user = userEvent.setup();
    const heard = loud();
    renderPage('#/shortages/se-1-PART001-1');
    await user.click(await screen.findByRole('radio', { name: /Ask the dock/ }, { timeout: WAIT }));
    await user.click(screen.getByRole('button', { name: 'Decide: ask the dock' }));
    await waitFor(() => expect(screen.getByTestId('decided-line')).toHaveTextContent(/^Decided/), {
      timeout: WAIT,
    });
    expect(heard()).toEqual([]);
  }, 60_000);
});
