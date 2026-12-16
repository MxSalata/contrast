import { readFileSync } from 'node:fs';
import { join } from 'node:path';
import { act, render, screen, within } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { afterEach, describe, expect, it, vi } from 'vitest';
import { App } from '@/App';
import { createQueryClient } from '@/api/hooks';
import * as W from '@/api/words';
import { mockApi } from '@/devmock/testing';
import { FOLDED_HEADER } from '@/panels/header/Header';
import { MORE } from '@/panels/header/words';

/**
 * The header on a phone: folded to one row (the way home, the workflow tasks and "More"), with the rest of it behind
 * "More".
 */

afterEach(() => {
  vi.unstubAllGlobals();
  window.location.hash = '';
  localStorage.clear();
});

/** The window answers the media queries given as a phone would, and every other one with no. */
function onAPhone(...queries: string[]) {
  vi.stubGlobal('matchMedia', (query: string) => ({
    matches: queries.includes(query),
    media: query,
    onchange: null,
    addListener: () => {},
    removeListener: () => {},
    addEventListener: () => {},
    removeEventListener: () => {},
    dispatchEvent: () => false,
  }));
}

function renderPage() {
  const mock = mockApi();
  document.documentElement.lang = 'en-GB';
  window.scrollTo = () => {};
  localStorage.setItem('contrast.board.selectedOrder', 'an-earlier-visit');
  render(<App client={createQueryClient()} />);
  return mock;
}

const css = (file: string) => readFileSync(join(process.cwd(), 'src', file), 'utf8').replace(/\s+/g, ' ');

describe('the header on a phone', () => {
  it('is folded to one row, and "More" opens the rest and closes it again', async () => {
    onAPhone(FOLDED_HEADER);
    renderPage();
    const user = userEvent.setup();
    const more = await screen.findByRole('button', { name: MORE }, { timeout: 20_000 });
    const header = screen.getByRole('banner');
    expect(header).toHaveAttribute('data-folded', 'closed');
    expect(more).toHaveAttribute('aria-expanded', 'false');
    // Folded, one line still says that the figures are sample data, in the open line's own words, and which day
    // counts as today.
    expect(await within(header).findByTestId('header-practice-short')).toHaveTextContent(
      /^Demonstration on sample data · today is Fri 11 Dec$/,
    );
    // Where the line wraps beside the tour's button, the day stays on one line.
    expect(within(header).getByTestId('header-practice-short').textContent).toContain('Fri\u00a011\u00a0Dec');
    // What it opens is the header's own second part, which it names.
    expect(document.getElementById(more.getAttribute('aria-controls') ?? '')).toBe(
      within(header).getByTestId('header-limits'),
    );
    await user.click(more);
    expect(header).toHaveAttribute('data-folded', 'open');
    expect(more).toHaveAttribute('aria-expanded', 'true');
    // Open, the whole practice line stands in its place, and begins with the folded line's words.
    expect(within(header).queryByTestId('header-practice-short')).toBeNull();
    expect(within(header).getByTestId('header-practice').textContent).toMatch(
      /^Demonstration on sample data\. /,
    );
    await user.keyboard('{Escape}');
    expect(header).toHaveAttribute('data-folded', 'closed');
    // Opened again, it closes by itself when the reader goes to another view.
    await user.click(more);
    expect(header).toHaveAttribute('data-folded', 'open');
    act(() => {
      window.dispatchEvent(new HashChangeEvent('hashchange'));
    });
    expect(header).toHaveAttribute('data-folded', 'closed');
  });

  it('hides the rules, the humidity and the second line while folded, and keeps the marked tour button', () => {
    const sheet = css('panels/header/header.css');
    expect(sheet).toContain(
      ".app-header[data-folded='closed'] :is(.header-rules, .header-humidity, .header-limits), .app-header[data-folded='closed'] .header-tour:not(:has([data-marked])) { display: none; }",
    );
  });

  it('is whole, with no "More", where the screen is wider and taller than a phone', async () => {
    renderPage();
    await screen.findByRole('list', { name: W.RULES_IN_FORCE }, { timeout: 20_000 });
    expect(screen.getByRole('banner')).not.toHaveAttribute('data-folded');
    expect(screen.queryByTestId('header-practice-short')).toBeNull();
    expect(screen.queryByRole('button', { name: MORE })).toBeNull();
  });
});

describe('the header at 1280 wide', () => {
  it('stands its items closer under 1366 wide, so the rules keep two rows of two in every engine', () => {
    // At 1280 the two widest rules side by side fit with under 2 px to spare at the items' 16 px apart, and Firefox's
    // wider name, humidity and tour put them on three rows; 10 px apart leaves room in each engine (the first screen's
    // route spec measures it in Chromium, Firefox and WebKit).
    const sheet = css('panels/header/header.css');
    expect(sheet).toContain('@media (max-width: 85.3125em) { .header-row { column-gap: 10px; } }');
    expect(sheet).toContain(
      '.header-row { display: flex; flex-wrap: wrap; align-items: center; gap: 6px 16px; }',
    );
  });
});
