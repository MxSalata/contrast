// The filter by state wears the chosen state's mark when closed: its icon, and the state on the control for its colour.
import { screen, within } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { afterEach, describe, expect, it, vi } from 'vitest';
import * as W from '@/api/words';
import { renderPage } from '@/test/app';

afterEach(() => {
  vi.unstubAllGlobals();
  window.location.hash = '';
  localStorage.clear();
});

describe('the filter by state', () => {
  it('shows the chosen state with its icon, and All states with no mark', async () => {
    const user = userEvent.setup();
    renderPage();
    await screen.findByTestId('order-row-93', {}, { timeout: 20_000 });
    const orders = screen.getByRole('region', { name: W.ORDERS });
    const select = within(orders).getByTestId<HTMLSelectElement>('board-state-filter');
    const control = select.closest<HTMLElement>('.board-state-filter')!;
    const icons = () => control.querySelectorAll('svg').length;
    // The chevron of the native select is Mantine's own; the state's icon is the one drawn before the words.
    const chevrons = icons();
    expect(control).not.toHaveAttribute('data-state');

    await user.selectOptions(select, 'short');
    expect(control).toHaveAttribute('data-state', 'short');
    expect(icons()).toBe(chevrons + 1);
    expect(control.querySelector('.tabler-icon-alert-triangle')).not.toBeNull();

    await user.selectOptions(select, 'no_lasting_stock');
    expect(control).toHaveAttribute('data-state', 'no_lasting_stock');
    expect(control.querySelector('.tabler-icon-hourglass-low')).not.toBeNull();
    expect(icons()).toBe(chevrons + 1);

    await user.selectOptions(select, '');
    expect(control).not.toHaveAttribute('data-state');
    expect(icons()).toBe(chevrons);
    // The options keep their words: no mark is put into an option's text.
    expect([...select.options].map((o) => o.textContent)).toEqual([
      expect.any(String),
      W.STATE_WORDS.ready,
      W.STATE_WORDS.short,
      W.STATE_WORDS.no_lasting_stock,
    ]);
  }, 60_000);
});
