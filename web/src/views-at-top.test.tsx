import { screen, waitFor, within } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { afterEach, describe, expect, it, vi } from 'vitest';
import { renderPage } from '@/test/app';

const EPISODE = 'se-1-PART001-1';
/** Long enough for a busy machine; a quiet one answers well before. */
const WAIT = 20_000;

/**
 * jsdom does not scroll: the page's scroll is kept here, moved by scrollTo and read by scrollY, as a browser would, and
 * every call is counted.
 */
function scrollablePage() {
  const page = { y: 0 };
  vi.spyOn(window, 'scrollY', 'get').mockImplementation(() => page.y);
  const scrollTo = vi.fn((x: number | ScrollToOptions, y?: number) => {
    page.y = typeof x === 'number' ? (y ?? 0) : (x.top ?? page.y);
    window.dispatchEvent(new Event('scroll'));
  });
  window.scrollTo = scrollTo as unknown as typeof window.scrollTo;
  /** The reader scrolls the page to `y`. */
  const scrollBy = (y: number) => {
    page.y = y;
    window.dispatchEvent(new Event('scroll'));
  };
  return { page, scrollTo, scrollBy };
}

afterEach(() => {
  vi.restoreAllMocks();
  vi.unstubAllGlobals();
  window.location.hash = '';
  localStorage.clear();
});

describe('a view that replaces the board opens at its top', () => {
  it('opens the shortage view at its top with its heading focused, and "Back to the board" returns the board to where it was', async () => {
    renderPage('#/');
    const { page, scrollBy } = scrollablePage();
    const shortages = await screen.findByRole('region', { name: 'Shortages' }, { timeout: WAIT });
    await screen.findByRole('region', { name: 'Orders' }, { timeout: WAIT });
    scrollBy(900);
    const user = userEvent.setup();
    await user.click(within(shortages).getByRole('link', { name: 'See the shortage' }));
    const heading = await screen.findByTestId('shortage-heading', {}, { timeout: WAIT });
    expect(page.y).toBe(0);
    expect(heading).toHaveFocus();
    expect(heading).toHaveTextContent('Evidence · issue');
    // The reader scrolls the view down to its Decide row, then goes back.
    scrollBy(1400);
    await user.click(screen.getByRole('link', { name: 'Back to the board' }));
    await screen.findByRole('region', { name: 'Orders' }, { timeout: WAIT });
    await waitFor(() => expect(page.y).toBe(900));
    expect(window.location.hash).not.toContain(EPISODE);
  }, 60_000);

  it('opens the shortage view at its top from the "Why not?" panel too', async () => {
    renderPage('#/');
    const { page, scrollBy } = scrollablePage();
    await userEvent.click(await screen.findByRole('link', { name: 'Lakeview Supermarket' }));
    const panel = await screen.findByTestId('evidence-panel', {}, { timeout: WAIT });
    scrollBy(700);
    const user = userEvent.setup();
    const link = await within(panel).findByRole('link', { name: /shortage/i }, { timeout: WAIT });
    await user.click(link);
    const heading = await screen.findByTestId('shortage-heading', {}, { timeout: WAIT });
    expect(page.y).toBe(0);
    expect(heading).toHaveFocus();
  }, 60_000);

  it("opens the next lot's view with its heading focused over the board, which keeps its place when it closes", async () => {
    renderPage('#/');
    const { page, scrollBy, scrollTo } = scrollablePage();
    const row = await screen.findByTestId('contest-task-next-lot', {}, { timeout: WAIT });
    scrollBy(600);
    scrollTo.mockClear();
    const user = userEvent.setup();
    await user.click(row);
    const dialog = await screen.findByRole('dialog', {}, { timeout: WAIT });
    const heading = within(dialog).getByTestId('next-lot-heading');
    await waitFor(() => expect(heading).toHaveFocus());
    // The view scrolls in its own box, from its top; the board under it is not moved.
    expect(dialog.querySelector('.nl-body')?.scrollTop ?? 0).toBe(0);
    await user.click(within(dialog).getByTestId('next-lot-close'));
    await waitFor(() => expect(screen.queryByRole('dialog', { name: 'Next lot to use' })).toBeNull(), {
      timeout: WAIT,
    });
    expect(scrollTo).not.toHaveBeenCalled();
    expect(page.y).toBe(600);
  }, 60_000);

  it('opens the workflow tasks from the header at their top with the heading focused, and "Back to the board" returns the board to where it was', async () => {
    renderPage('#/');
    const { page, scrollBy } = scrollablePage();
    await screen.findByRole('region', { name: 'Orders' }, { timeout: WAIT });
    scrollBy(800);
    const user = userEvent.setup();
    await user.click(screen.getByTestId('workflow-entry'));
    const heading = await screen.findByTestId('tasks-heading', {}, { timeout: WAIT });
    expect(page.y).toBe(0);
    expect(heading).toHaveFocus();
    expect(heading).toHaveTextContent('Workflow tasks');
    scrollBy(300);
    await user.click(screen.getByRole('link', { name: 'Back to the board' }));
    await screen.findByRole('region', { name: 'Orders' }, { timeout: WAIT });
    await waitFor(() => expect(page.y).toBe(800));
  }, 60_000);
});
