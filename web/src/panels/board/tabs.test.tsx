// The board's tabs: Home and End choose a tab as the arrows do, each tab's name is the words and count it shows, and
// on a phone its short name keeps the four tabs whole across the screen.
import { render, screen, waitFor, within } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { afterEach, describe, expect, it, vi } from 'vitest';
import { App } from '@/App';
import { createQueryClient } from '@/api/hooks';
import * as W from '@/api/words';
import { mockApi } from '@/devmock/testing';
import * as B from './words';

afterEach(() => {
  vi.restoreAllMocks();
  window.location.hash = '';
  localStorage.clear();
});

const TABS = ['due_now', 'next_7_days', 'later', 'released'] as const;

/** The page on the development mock; on a phone's width when `phone` is set. */
async function renderBoard({ phone = false } = {}) {
  if (phone) {
    const real = window.matchMedia;
    vi.spyOn(window, 'matchMedia').mockImplementation((query: string) => ({
      ...real(query),
      matches: query === '(max-width: 36em)',
      media: query,
    }));
  }
  mockApi();
  window.scrollTo = () => {};
  render(<App client={createQueryClient()} />);
  const list = await screen.findByRole('tablist', { name: 'Board tabs' }, { timeout: 20_000 });
  // The counts are drawn once the board's first answer is in.
  await waitFor(() => expect(within(list).getAllByRole('tab')[0]).toHaveTextContent(/\d$/), {
    timeout: 20_000,
  });
  return list;
}

const tab = (list: HTMLElement, key: (typeof TABS)[number]) => within(list).getByTestId(`board-tab-${key}`);

describe("the board's tabs", () => {
  it('choose the first tab with Home and the last with End, as the arrows choose the next', async () => {
    const user = userEvent.setup();
    const list = await renderBoard();
    await user.click(tab(list, 'later'));
    expect(tab(list, 'later')).toHaveAttribute('aria-selected', 'true');
    await user.keyboard('{End}');
    expect(tab(list, 'released')).toHaveFocus();
    expect(tab(list, 'released')).toHaveAttribute('aria-selected', 'true');
    await user.keyboard('{Home}');
    expect(tab(list, 'due_now')).toHaveFocus();
    expect(tab(list, 'due_now')).toHaveAttribute('aria-selected', 'true');
    expect(tab(list, 'released')).toHaveAttribute('aria-selected', 'false');
    // The arrows still choose as they did.
    await user.keyboard('{ArrowRight}');
    expect(tab(list, 'next_7_days')).toHaveFocus();
    expect(tab(list, 'next_7_days')).toHaveAttribute('aria-selected', 'true');
  }, 60_000);

  it('are each named by the words and the count they show', async () => {
    const list = await renderBoard();
    for (const key of TABS) {
      const t = tab(list, key);
      expect(t).not.toHaveAttribute('aria-label');
      expect(t.textContent).toMatch(new RegExp(`^${W.TAB_WORDS[key]} \\d[\\d,]*$`));
      expect(t).toHaveAccessibleName(t.textContent!);
    }
  }, 60_000);

  it('show their short names on a phone, each with its count, and keep whole names that hold what they show', async () => {
    const list = await renderBoard({ phone: true });
    expect(TABS.map((key) => B.TAB_SHORT[key])).toEqual(['Now', '7 days', 'Later', 'Released']);
    for (const key of TABS) {
      const t = tab(list, key);
      const figure = /\d[\d,]*$/.exec(t.textContent ?? '')?.[0];
      expect(t.textContent).toBe(`${B.TAB_SHORT[key]} ${figure}`);
      expect(t).toHaveAccessibleName(`${W.TAB_WORDS[key]} ${figure}`);
      expect(`${W.TAB_WORDS[key]} ${figure}`.toLowerCase()).toContain(t.textContent!.toLowerCase());
    }
  }, 60_000);
});
