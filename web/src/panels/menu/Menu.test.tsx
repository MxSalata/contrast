// The menu: every view of the page in one list, opened from the header's "Menu" button, the view open now marked, and
// each entry opening what the page's own control for it opens.
import { render, screen, waitFor, within } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { afterEach, describe, expect, it, vi } from 'vitest';
import { App } from '@/App';
import { createQueryClient } from '@/api/hooks';
import * as W from '@/api/words';
import { mockApi } from '@/devmock/testing';
import { FOLDED_HEADER } from '@/panels/header/Header';
import { MORE } from '@/panels/header/words';
import { axeViolations } from '@/test/a11y';
import { renderPage } from '@/test/app';
import { placeOf, shortageNote } from './Menu';
import { resetMenu } from './store';
import * as M from './words';

afterEach(() => {
  vi.unstubAllGlobals();
  resetMenu();
  window.location.hash = '';
  localStorage.clear();
});

const WAIT = 20_000;

/** The menu opened from its button; the navigation it shows. */
async function openMenu(user: ReturnType<typeof userEvent.setup>) {
  await user.click(await screen.findByTestId('menu-button', {}, { timeout: WAIT }));
  return screen.findByRole('navigation', { name: M.MENU_NAV });
}
const current = (nav: HTMLElement) =>
  [...nav.querySelectorAll('[aria-current]')].map(
    (el) => el.querySelector('.menu-name')?.firstChild?.textContent,
  );

describe('which entry is the view open now', () => {
  it('reads it from the address and the board view', () => {
    expect(placeOf('/', 'table')).toBe('board');
    expect(placeOf('/', null)).toBe('board');
    expect(placeOf('/orders/ORD-1', 'table')).toBe('board');
    expect(placeOf('/', 'calendar')).toBe('calendar');
    expect(placeOf('/shortages/EP-1', 'table')).toBe('shortage');
    expect(placeOf('/tasks', null)).toBe('workflow');
    expect(placeOf('/tasks/12', null)).toBe('workflow');
    expect(placeOf('/suppliers', 'table')).toBe('suppliers');
    expect(placeOf('/next-lot', 'table')).toBe('next-lot');
    expect(placeOf('/humidity', 'table')).toBe('humidity');
    expect(placeOf('/dashboard', 'table')).toBe('dashboard');
    expect(placeOf('/releases/rel-1-1/packing', null)).toBeNull();
  });
});

describe("the shortage's state under its entry", () => {
  it('says the words the page says for it', () => {
    expect(shortageNote(undefined)).toBeNull();
    expect(shortageNote([])).toBeNull();
    expect(
      shortageNote([{ state: 'decision_required', decisionIssue: { state: 'awaiting_decision' } }]),
    ).toBe(M.DECISION_NEEDED);
    expect(shortageNote([{ state: 'action_outstanding', decisionIssue: { state: 'decided' } }])).toBe(
      M.DECIDED,
    );
    // While the choice is being saved the shortage's line asks for no decision and says no "Decided" yet: no state.
    expect(shortageNote([{ state: 'action_outstanding', decisionIssue: { state: 'deciding' } }])).toBeNull();
    expect(shortageNote([{ state: 'decision_required', decisionIssue: { state: 'deciding' } }])).toBeNull();
    // A failed save that kept the choice, or that was answered in the worklist, asks for no decision either; a failed
    // analysis with nothing chosen still needs the decision, as the shortage's line says.
    const failed = (why: { chosen: unknown; failureCause: string | null }) =>
      shortageNote([{ state: 'decision_required', decisionIssue: { state: 'failed', ...why } }]);
    expect(failed({ chosen: { optionId: 'A' }, failureCause: null })).toBeNull();
    expect(failed({ chosen: null, failureCause: 'worklist' })).toBeNull();
    expect(failed({ chosen: null, failureCause: null })).toBe(M.DECISION_NEEDED);
    expect(shortageNote([{ state: 'resolved', decisionIssue: null }])).toBe(M.NO_LONGER_SHORT);
  });
});

describe('the menu', () => {
  it('lists every view in its groups, marks the board, and says the shortage, workflow and humidity states', async () => {
    renderPage('#/', { humidity: 'replay' });
    const user = userEvent.setup();
    const button = await screen.findByTestId('menu-button', {}, { timeout: WAIT });
    // At a desk's width the button is at the start of the header's second line.
    expect(screen.getByTestId('header-limits').firstElementChild).toBe(button);
    expect(button).toHaveAttribute('aria-expanded', 'false');
    const nav = await openMenu(user);
    expect(button).toHaveAttribute('aria-expanded', 'true');
    const names = [...nav.querySelectorAll('.menu-name')].map((el) => el.firstChild?.textContent);
    expect(names).toEqual([
      M.BOARD,
      M.SHORTAGE,
      'Workflow',
      'Calendar',
      'Late deliveries by supplier',
      'Next lot to use',
      'Humidity alerts',
      'Dashboard',
      W.HOW_CALCULATED,
      'API',
      W.TAKE_THE_TOUR,
    ]);
    expect(within(nav).getByRole('list', { name: W.CONTEST_TASKS })).toBeInTheDocument();
    expect(within(nav).getByRole('list', { name: M.HELP })).toBeInTheDocument();
    expect(current(nav)).toEqual([M.BOARD]);
    expect(screen.getByTestId('menu-board')).toHaveAttribute('aria-current', 'true');
    await waitFor(() => expect(screen.getByTestId('menu-shortage-state')).toBeInTheDocument(), {
      timeout: WAIT,
    });
    expect([M.DECISION_NEEDED, M.DECIDED, M.NO_LONGER_SHORT]).toContain(
      screen.getByTestId('menu-shortage-state').textContent,
    );
    // The humidity's live state, in the header chip's own words less their first.
    await waitFor(() =>
      expect(screen.getByTestId('menu-humidity-state').textContent).toBe('damp spell, 11 hours (replay)'),
    );
    expect(screen.getByTestId('menu-humidity')).toHaveAttribute('href', '#/humidity');
    expect(screen.getByTestId('menu-suppliers')).toHaveAttribute('href', '#/suppliers');
    expect(screen.getByTestId('menu-next-lot')).toHaveAttribute('href', '#/next-lot');
    expect(screen.getByTestId('menu-workflow')).toHaveAttribute('href', '#/tasks');
    const api = screen.getByTestId('menu-api');
    expect(api).toHaveAttribute('target', '_blank');
    expect(api).toHaveAttribute('rel', 'noopener');
    // The workflow count is the header entry's count.
    const count = await screen.findByTestId('workflow-count', {}, { timeout: WAIT });
    await waitFor(() =>
      expect(screen.getByTestId('menu-workflow-count').textContent).toBe(count.textContent),
    );
    expect(await axeViolations(nav)).toEqual([]);
  }, 60_000);

  it("opens the calendar as the board's own switch does, and marks it", async () => {
    renderPage('#/');
    const user = userEvent.setup();
    const group = await screen.findByRole('group', { name: 'Order view' }, { timeout: WAIT });
    await openMenu(user);
    await user.click(screen.getByTestId('menu-calendar'));
    await waitFor(() =>
      expect(within(group).getByRole('button', { name: 'Calendar' })).toHaveAttribute('aria-pressed', 'true'),
    );
    await waitFor(() => expect(screen.queryByRole('navigation', { name: M.MENU_NAV })).toBeNull());
    // The calendar opens no dialog of its own, so the focus is back on the menu's button.
    await waitFor(() => expect(screen.getByTestId('menu-button')).toHaveFocus());
    expect(current(await openMenu(user))).toEqual(['Calendar']);
    // The board's entry turns it back to the table.
    await user.click(screen.getByTestId('menu-board'));
    await waitFor(() =>
      expect(within(group).getByRole('button', { name: 'Table' })).toHaveAttribute('aria-pressed', 'true'),
    );
  }, 60_000);

  it('opens the shortage from another view and marks it there', async () => {
    renderPage('#/tasks');
    const user = userEvent.setup();
    expect(current(await openMenu(user))).toEqual(['Workflow']);
    await user.click(screen.getByTestId('menu-shortage'));
    await waitFor(() => expect(window.location.hash).toMatch(/^#\/shortages\/.+/), { timeout: WAIT });
    await waitFor(() => expect(screen.queryByRole('navigation', { name: M.MENU_NAV })).toBeNull());
    expect(current(await openMenu(user))).toEqual([M.SHORTAGE]);
    // From there the calendar opens the board first, then turns it to the calendar.
    await user.click(screen.getByTestId('menu-calendar'));
    const group = await screen.findByRole('group', { name: 'Order view' }, { timeout: WAIT });
    await waitFor(() =>
      expect(within(group).getByRole('button', { name: 'Calendar' })).toHaveAttribute('aria-pressed', 'true'),
    );
  }, 60_000);

  it('opens "How this was calculated" as the header\'s button does', async () => {
    renderPage('#/');
    const user = userEvent.setup();
    await screen.findByTestId('header-how', {}, { timeout: WAIT });
    await openMenu(user);
    await user.click(screen.getByTestId('menu-how'));
    expect(
      await screen.findByRole('dialog', { name: W.HOW_CALCULATED }, { timeout: WAIT }),
    ).toBeInTheDocument();
    expect(screen.getByTestId('header-how')).toHaveAttribute('aria-expanded', 'true');
  }, 60_000);

  it('opens the tour as its button does', async () => {
    renderPage('#/');
    const user = userEvent.setup();
    await screen.findByTestId('header-tour', {}, { timeout: WAIT });
    await openMenu(user);
    await user.click(screen.getByTestId('menu-tour'));
    expect(await screen.findByRole('region', { name: 'Tour' }, { timeout: WAIT })).toBeInTheDocument();
  }, 60_000);

  it('closes on Escape and gives the focus back to its button', async () => {
    renderPage('#/');
    const user = userEvent.setup();
    await openMenu(user);
    await user.keyboard('{Escape}');
    await waitFor(() => expect(screen.queryByRole('navigation', { name: M.MENU_NAV })).toBeNull());
    await waitFor(() => expect(screen.getByTestId('menu-button')).toHaveFocus());
    expect(screen.getByTestId('menu-button')).toHaveAttribute('aria-expanded', 'false');
  }, 60_000);
});

describe('the menu on a phone', () => {
  it('is the first thing the open "More" shows', async () => {
    vi.stubGlobal('matchMedia', (query: string) => ({
      matches: query === FOLDED_HEADER,
      media: query,
      onchange: null,
      addListener: () => {},
      removeListener: () => {},
      addEventListener: () => {},
      removeEventListener: () => {},
      dispatchEvent: () => false,
    }));
    mockApi();
    document.documentElement.lang = 'en-GB';
    window.scrollTo = () => {};
    render(<App client={createQueryClient()} />);
    const user = userEvent.setup();
    const more = await screen.findByRole('button', { name: MORE }, { timeout: WAIT });
    // Folded, the button is not drawn until "More" is opened.
    expect(screen.queryByTestId('menu-button')).toBeNull();
    await user.click(more);
    const button = await screen.findByTestId('menu-button');
    // Right after "More" in the header's row: the first thing its open part shows.
    expect(more.nextElementSibling).toBe(button.parentElement);
    await user.click(button);
    expect(await screen.findByRole('navigation', { name: M.MENU_NAV })).toBeInTheDocument();
  }, 60_000);
});
