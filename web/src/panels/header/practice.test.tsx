import { act, screen, waitFor, within } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { afterEach, describe, expect, it, vi } from 'vitest';
import type { WorkspaceInfo } from '@/api/types';
import * as W from '@/api/words';
import { practiceText } from './Header';
import { renderHeaderPage } from './test-page';
import { LIMITS, LIMITS_LEAD, PRACTICE_LINE, PRACTICE_LINE_READ_ONLY, RESET_IDLE } from './words';

afterEach(() => {
  vi.unstubAllGlobals();
  window.location.hash = '';
  localStorage.clear();
  Object.defineProperty(window, 'scrollY', { value: 0, configurable: true });
});

describe("the header's second line", () => {
  for (const scheme of ['light', 'dark'] as const) {
    it(`says in one plain line that this is a demonstration on sample data, that nothing pressed reaches a real warehouse and that Reset puts it all back, in the ${scheme} theme`, async () => {
      localStorage.setItem('mantine-color-scheme-value', scheme);
      renderHeaderPage();
      const header = await screen.findByRole('banner');
      const line = await within(header).findByTestId('header-practice');
      await waitFor(() =>
        expect(document.documentElement).toHaveAttribute('data-mantine-color-scheme', scheme),
      );
      await waitFor(() =>
        expect(line).toHaveTextContent(
          /^Demonstration on sample data\. Nothing you press reaches a real warehouse\. Reset puts it all back\.$/,
        ),
      );
      expect(PRACTICE_LINE).toBe(line.textContent);
      // The reset the line names is there, beside it.
      expect(await within(header).findByRole('button', { name: RESET_IDLE })).toBeInTheDocument();
      // The limits are not the second thing a newcomer reads: none of them is on the line.
      for (const limit of W.LIMITS) expect(header).not.toHaveTextContent(limit);
      // The line replaces the one before it: no word of it is left.
      expect(header).not.toHaveTextContent(/Practice data:|treats .* as today|Times of your own actions/);
    });
  }

  it('draws the line sentence by sentence, each with the space before it, and leaves none out until the row is measured too narrow', async () => {
    renderHeaderPage();
    const header = await screen.findByRole('banner');
    const line = await within(header).findByTestId('header-practice');
    await waitFor(() => expect(line.querySelectorAll('[data-sentence]')).toHaveLength(3));
    const sentences = [...line.querySelectorAll('[data-sentence]')];
    expect(sentences.map((sentence) => sentence.textContent)).toEqual([
      'Demonstration on sample data.',
      ' Nothing you press reaches a real warehouse.',
      ' Reset puts it all back.',
    ]);
    for (const sentence of sentences) expect(sentence).not.toHaveAttribute('data-left-out');
  });

  it('names no reset where the workspace is read only, since it has none', async () => {
    renderHeaderPage('#/', { workspace: 'shared' });
    const header = await screen.findByRole('banner');
    const line = await within(header).findByTestId('header-practice');
    await waitFor(() => expect(line).toHaveTextContent(PRACTICE_LINE_READ_ONLY));
    expect(line).not.toHaveTextContent('Reset');
    expect(within(header).queryByRole('button', { name: RESET_IDLE })).toBeNull();
  });

  it("takes the read-only line from the workspace's own answer", () => {
    const info = (readOnly: boolean) => ({ context: { readOnly } }) as unknown as WorkspaceInfo;
    expect(practiceText(info(false))).toBe(PRACTICE_LINE);
    expect(practiceText(info(true))).toBe(PRACTICE_LINE_READ_ONLY);
    // Plain and short: three sentences at most, no figure and no date, so it holds on any start and any day.
    for (const line of [PRACTICE_LINE, PRACTICE_LINE_READ_ONLY]) {
      expect(line).not.toMatch(/\d/);
      expect(line.split('. ').length).toBeLessThanOrEqual(3);
    }
  });

  it('opens the three limits from "Limits", one press away, and closes them with Escape', async () => {
    renderHeaderPage();
    const header = await screen.findByRole('banner');
    await within(header).findByTestId('header-practice');
    const control = within(header).getByRole('button', { name: LIMITS });
    expect(control).toHaveAttribute('aria-expanded', 'false');
    const user = userEvent.setup();
    await user.click(control);
    const list = await screen.findByTestId('header-limits-list');
    expect(control).toHaveAttribute('aria-expanded', 'true');
    expect(list).toHaveTextContent(LIMITS_LEAD);
    expect(
      within(list)
        .getAllByRole('listitem')
        .map((li) => li.textContent),
    ).toEqual([...W.LIMITS]);
    await user.keyboard('{Escape}');
    await waitFor(() => expect(screen.queryByTestId('header-limits-list')).toBeNull());
  });

  it('marks the header while the page is scrolled, so its lower edge fades into the page, and not at the top', async () => {
    renderHeaderPage();
    const header = await screen.findByRole('banner');
    expect(header).not.toHaveAttribute('data-scrolled');
    act(() => {
      Object.defineProperty(window, 'scrollY', { value: 400, configurable: true });
      window.dispatchEvent(new Event('scroll'));
    });
    expect(header).toHaveAttribute('data-scrolled', 'true');
    act(() => {
      Object.defineProperty(window, 'scrollY', { value: 0, configurable: true });
      window.dispatchEvent(new Event('scroll'));
    });
    expect(header).not.toHaveAttribute('data-scrolled');
  });
});
