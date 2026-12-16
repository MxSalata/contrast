// "Start here" on the order the tour follows is a button: pressed with the pointer or the keyboard, it opens that
// order's window, as its "Why not?" does.
import { screen, waitFor } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { afterEach, describe, expect, it, vi } from 'vitest';
import * as W from '@/api/words';
import { renderPage } from '@/test/app';

// jsdom does not scroll, so it has no scrollIntoView for the page to call.
if (!Element.prototype.scrollIntoView) Element.prototype.scrollIntoView = () => {};

afterEach(() => {
  vi.unstubAllGlobals();
  window.location.hash = '';
  localStorage.clear();
});

describe('"Start here"', () => {
  it("is a button that opens the order's window when pressed", async () => {
    const user = userEvent.setup();
    renderPage('#/');
    const start = await screen.findByTestId('start-here', {}, { timeout: 20_000 });
    await waitFor(() => expect(start).toHaveAttribute('data-shown', 'true'), { timeout: 20_000 });
    expect(start.tagName).toBe('BUTTON');
    expect(start).toHaveAttribute('type', 'button');
    expect(start).toHaveAccessibleName(W.START_HERE);
    expect(start).toHaveAccessibleDescription(W.START_HERE_TITLE);
    // On a first visit the order is selected and its window is not open.
    expect(document.querySelector('.evidence-window')).toBeNull();
    await user.click(start);
    await waitFor(() => expect(document.querySelector('.evidence-window')).not.toBeNull(), {
      timeout: 20_000,
    });
    // The window is the order's own: its row is the one selected.
    expect(start.closest('tr')).toHaveAttribute('aria-selected', 'true');
  }, 60_000);

  it('opens the window from the keyboard: Enter on the focused button', async () => {
    const user = userEvent.setup();
    renderPage('#/');
    const start = await screen.findByTestId('start-here', {}, { timeout: 20_000 });
    await waitFor(() => expect(start).toHaveAttribute('data-shown', 'true'), { timeout: 20_000 });
    expect(start).toHaveAttribute('tabindex', '0');
    expect(document.querySelector('.evidence-window')).toBeNull();
    start.focus();
    await user.keyboard('{Enter}');
    await waitFor(() => expect(document.querySelector('.evidence-window')).not.toBeNull(), {
      timeout: 20_000,
    });
  }, 60_000);
});
