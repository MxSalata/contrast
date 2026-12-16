import { screen, within } from '@testing-library/react';
import { afterEach, describe, expect, it, vi } from 'vitest';
import { renderPage } from '@/test/app';

/**
 * The API from the board: a link in the header beside "How this was calculated", and in the next-lot view, beside the
 * address that answers raw JSON, the same call on the API page.
 */

afterEach(() => {
  vi.unstubAllGlobals();
  window.location.hash = '';
  localStorage.clear();
});

describe('the API from the board', () => {
  it('is linked from the header, after "How this was calculated", and opens the API page in a new tab', async () => {
    renderPage();
    await screen.findByTestId('board-summary');
    const line = within(screen.getByRole('banner')).getByTestId('header-workspace');
    const link = within(line).getByRole('link', { name: 'API (opens a new tab)' });
    expect(link).toHaveAttribute('href', '/contrast/api/v1/docs/');
    expect(link).toHaveAttribute('target', '_blank');
    expect(link).toHaveAttribute('rel', 'noopener');
    const how = within(line).getByRole('button', { name: 'How this was calculated' });
    expect(how.compareDocumentPosition(link) & Node.DOCUMENT_POSITION_FOLLOWING).toBeTruthy();
  });

  it('is not linked from the header while the workspace is starting, so no link stands over an empty page', async () => {
    renderPage('#/', { notReadyTimes: 1000 });
    expect(await screen.findByTestId('page-starting', {}, { timeout: 20_000 })).toBeInTheDocument();
    expect(screen.queryByTestId('header-api')).toBeNull();
  });

  it('is offered in the next-lot view as the same call on the API page, beside the address of the answer', async () => {
    renderPage('#/next-lot');
    const line = await screen.findByTestId('next-lot-api', {}, { timeout: 20_000 });
    const links = within(line).getAllByRole('link');
    expect(links).toHaveLength(2);
    expect(links[0].getAttribute('href')).toMatch(/^\/contrast\/api\/v1\/lots\/next\?part=/);
    expect(links[1]).toHaveAccessibleName('Open in the API page (opens a new tab)');
    // The API page opens at the same call, its fields filled with the view's own request.
    const query = links[0].getAttribute('href')!.split('?')[1];
    expect(query).toMatch(/^part=PART\d{3}&quantity=\d+/);
    expect(links[1]).toHaveAttribute('href', `/contrast/api/v1/docs/#getNextLot?${query}`);
    expect(links[1]).toHaveAttribute('target', '_blank');
    expect(links[1]).toHaveAttribute('rel', 'noopener');
  });
});
