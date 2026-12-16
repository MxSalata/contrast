import { screen, within } from '@testing-library/react';
import { afterEach, describe, expect, it, vi } from 'vitest';
import { renderPage } from '@/test/app';

afterEach(() => {
  vi.unstubAllGlobals();
  window.location.hash = '';
  localStorage.clear();
});

describe("the page's foot", () => {
  it('links to the instance API page after the regions, said to be for developers and opened in a new tab', async () => {
    renderPage();
    await screen.findByTestId('board-summary');
    const foot = screen.getByRole('contentinfo');
    const link = within(foot).getByRole('link', { name: 'For developers: API (opens a new tab)' });
    expect(link).toHaveAttribute('href', '/contrast/api/v1/docs/');
    expect(link).toHaveAttribute('target', '_blank');
    expect(link).toHaveAttribute('rel', 'noopener');
    // After the main region, so the first screen above it keeps its place.
    expect(
      screen.getByRole('main').compareDocumentPosition(foot) & Node.DOCUMENT_POSITION_FOLLOWING,
    ).toBeTruthy();
  });

  it('stands under no empty page: while the workspace is loading or starting there is no foot', async () => {
    renderPage('#/', { notReadyTimes: 1000 });
    expect(await screen.findByTestId('page-starting', {}, { timeout: 20_000 })).toBeInTheDocument();
    expect(screen.queryByRole('contentinfo')).toBeNull();
    expect(screen.queryByRole('link', { name: /API/ })).toBeNull();
  });
});
