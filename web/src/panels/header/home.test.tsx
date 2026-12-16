// The mark and the name in the header: one link home to the board from every view, and back to the top on the board.
import { screen, waitFor } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import axe from 'axe-core';
import { afterEach, describe, expect, it, vi } from 'vitest';
import '@/test/a11y';
import { renderPage } from '@/test/app';
import { onBoard } from './Header';

afterEach(() => {
  vi.unstubAllGlobals();
  window.location.hash = '';
  localStorage.clear();
});

const WAIT = 20_000;
/** The link's name: the words it shows, "Contrast" and "CrunchCo", then where it goes. */
const HOME_LINK = /^Contrast\s*CrunchCo\s*, back to the board$/;

describe('the way home', () => {
  it('is one link holding the mark and the name, whose name begins with the words it shows and then says where it goes', async () => {
    renderPage('#/');
    const home = await screen.findByRole('link', { name: HOME_LINK }, { timeout: WAIT });
    expect(home).toHaveAttribute('href', '#/');
    expect(home).toHaveAttribute('data-testid', 'header-home');
    // No label of its own stands in for what it shows: a reader who says the words on the screen can follow it.
    expect(home).not.toHaveAttribute('aria-label');
    expect(home).not.toHaveAttribute('aria-labelledby');
    // The page's one heading of the first level stays the name, inside the link; the mark is the link's picture only.
    expect(screen.getByRole('heading', { level: 1, name: 'Contrast' }).closest('a')).toBe(home);
    expect(home.querySelector('svg')).toHaveAttribute('aria-hidden', 'true');
    // Where it goes is said, not shown.
    expect(home.querySelector('.app-sr')).toHaveTextContent(', back to the board');
    // axe's check that a name holds the visible words finds nothing on the header.
    const result = await axe.run(screen.getByRole('banner'), {
      runOnly: ['label-content-name-mismatch'],
      resultTypes: ['violations'],
    });
    expect(result.violations.map((v) => v.id)).toEqual([]);
  }, 60_000);

  it('opens the board from another view', async () => {
    const user = userEvent.setup();
    renderPage('#/tasks');
    await screen.findByTestId('tasks-view', {}, { timeout: WAIT });
    await user.click(screen.getByRole('link', { name: HOME_LINK }));
    // The board, at its own address or at the order it selects on a first visit.
    await waitFor(() => expect(onBoard(window.location.hash), window.location.hash).toBe(true));
    await screen.findByTestId('due-card-later', {}, { timeout: WAIT });
    expect(screen.queryByTestId('tasks-view')).toBeNull();
  }, 60_000);

  it('goes back to the top on the board itself, its selected order kept', async () => {
    const user = userEvent.setup();
    renderPage('#/');
    await screen.findByTestId('due-card-later', {}, { timeout: WAIT });
    const scrolled = vi.fn();
    window.scrollTo = scrolled as unknown as typeof window.scrollTo;
    const before = window.location.hash;
    await user.click(screen.getByRole('link', { name: HOME_LINK }));
    expect(scrolled).toHaveBeenCalledWith(expect.objectContaining({ top: 0 }));
    expect(window.location.hash).toBe(before);
  }, 60_000);

  it('knows the board from every other view by its address', () => {
    for (const hash of ['', '#', '#/', '#/?mock=decided', '#/orders/93', '#/orders/93/lots'])
      expect(onBoard(hash), hash).toBe(true);
    for (const hash of ['#/tasks', '#/tasks/82', '#/shortages/se-1-PART001-1', '#/suppliers', '#/humidity'])
      expect(onBoard(hash), hash).toBe(false);
  });
});
