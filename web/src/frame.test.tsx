// The page's frame before the workspace answers: the home page's cards at once, the line in the first card that says
// the workspace is being opened, and the starting form and the alert that nothing answers standing in that same card,
// each with its "Try again" live; on a page of its own (a shortage view) the loading line as before.
import { act, configure, getConfig, screen, within } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { afterAll, afterEach, beforeAll, describe, expect, it, vi } from 'vitest';
import * as W from '@/api/words';
import { gate } from '@/devmock/testing';
import { PageFrame } from '@/panels/PageFrame';
import * as F from '@/panels/frameWords';
import { renderPage } from '@/test/app';
import { renderUi } from '@/test/render';

const WAIT = 20_000;
const before = getConfig().asyncUtilTimeout;
beforeAll(() => configure({ asyncUtilTimeout: WAIT }));
afterAll(() => configure({ asyncUtilTimeout: before }));
vi.setConfig({ testTimeout: 60_000 });

afterEach(() => {
  vi.useRealTimers();
  vi.unstubAllGlobals();
  window.location.hash = '';
  localStorage.clear();
});

/** The mock with the start (POST /workspace) held until the test opens the gate. */
function heldStart(hash = '#/') {
  const held = gate();
  const page = renderPage(hash, {
    delayMs: (path, method) => (method === 'POST' && path === '/workspace' ? held.closed : 0),
  });
  return { ...page, open: held.open };
}

const frame = () => screen.getByTestId('page-frame');
const shortagesCard = () => frame().querySelector<HTMLElement>(':scope > .app-shortages')!;

describe('the frame while the workspace is opened', () => {
  it("draws the home page's five cells at once, the placeholders hidden and inert, and gives way to the board", async () => {
    const { open } = heldStart();
    // At once, with nothing answered: the grid of the home page with its five cells, in its own areas.
    expect(frame()).toHaveClass('app-home');
    const cells = [...frame().children].map((c) => c.className);
    expect(cells).toEqual(['app-shortages', 'app-release', 'app-tasks-cell', 'app-orders', 'app-evidence']);
    for (const area of ['app-release', 'app-tasks-cell', 'app-orders', 'app-evidence']) {
      const cell = frame().querySelector(`:scope > .${area}`)!;
      expect(cell, area).toHaveAttribute('aria-hidden', 'true');
      expect(cell, area).toHaveAttribute('inert');
    }
    // The first card holds the state's place, which a screen reader reads.
    expect(shortagesCard()).not.toHaveAttribute('aria-hidden');
    expect(shortagesCard().closest('[inert]')).toBeNull();
    expect(screen.queryByText(W.LOADING)).toBeNull();
    // The line comes after a moment, as a polite status.
    const line = await screen.findByText(F.OPENING);
    expect(line.closest('[role="status"]')).toHaveAttribute('aria-live', 'polite');
    expect(shortagesCard()).toContainElement(line);
    open();
    expect(await screen.findByTestId('board-summary')).toBeInTheDocument();
    expect(screen.queryByTestId('page-frame')).toBeNull();
    expect(screen.queryByText(F.OPENING)).toBeNull();
  });

  it('keeps the line empty for 400 ms, then says the workspace is being opened, and after 5 s that the board comes by itself', () => {
    vi.useFakeTimers();
    renderUi(<PageFrame />);
    const state = screen.getByTestId('page-frame-state');
    const opening = within(state).getByRole('status');
    act(() => void vi.advanceTimersByTime(F.OPENING_AFTER_MS - 1));
    expect(opening.textContent?.trim()).toBe('');
    act(() => void vi.advanceTimersByTime(1));
    expect(opening).toHaveTextContent(F.OPENING);
    expect(opening).not.toHaveTextContent(F.OPENING_MORE);
    act(() => void vi.advanceTimersByTime(F.OPENING_LONG_AFTER_MS - F.OPENING_AFTER_MS - 1));
    expect(opening).not.toHaveTextContent(F.OPENING_MORE);
    act(() => void vi.advanceTimersByTime(1));
    // Read as the two sentences, one after the other.
    expect(opening.textContent?.replace(/\s+/g, ' ').trim()).toBe(F.OPENING_LONG);
    // The words are the starting form's own promise; no duration is named.
    expect(W.STARTING).toContain(F.OPENING_MORE);
    expect(F.OPENING_LONG).not.toMatch(/\d/);
  });
});

describe('the start states inside the frame', () => {
  it("puts the starting form in the frame's first card, and its Try again brings the board", async () => {
    const user = userEvent.setup();
    renderPage('#/', { notReadyTimes: 1 });
    const starting = await screen.findByTestId('page-starting');
    expect(shortagesCard()).toContainElement(starting);
    expect(starting).toHaveTextContent(W.STARTING);
    // The rest of the page's cards are drawn around it.
    expect(frame().querySelector(':scope > .app-orders')).not.toBeNull();
    await user.click(within(starting).getByRole('button', { name: W.TRY_AGAIN }));
    expect(await screen.findByTestId('board-summary')).toBeInTheDocument();
    expect(screen.queryByTestId('page-frame')).toBeNull();
  });

  it("puts the alert that nothing answers in the frame's first card, with a live Try again that brings the board", async () => {
    const user = userEvent.setup();
    renderPage('#/', { noAnswerTimes: 1 });
    const alert = await screen.findByRole('alert');
    expect(shortagesCard()).toContainElement(alert);
    expect(alert).toHaveTextContent(W.NO_ANSWER);
    expect(frame().querySelector(':scope > .app-orders')).not.toBeNull();
    const again = within(alert).getByRole('button', { name: W.TRY_AGAIN });
    expect(again.closest('[inert]')).toBeNull();
    expect(again.closest('[aria-hidden="true"]')).toBeNull();
    again.focus();
    expect(again).toHaveFocus();
    await user.click(again);
    expect(await screen.findByTestId('board-summary')).toBeInTheDocument();
    expect(screen.queryByTestId('page-frame')).toBeNull();
  });

  it('draws the frame for an order on the board', async () => {
    const { open } = heldStart('#/orders/ee05a91c-f442-4a86-847b-0d0cd7c277d9');
    expect(screen.getByTestId('page-frame')).toBeInTheDocument();
    open();
    expect(await screen.findByTestId('board-summary')).toBeInTheDocument();
  });

  it('keeps the loading line, and no frame, on a page of its own', async () => {
    const { open } = heldStart('#/shortages/se-1-PART001-1');
    expect(screen.getByText(W.LOADING)).toBeInTheDocument();
    expect(screen.queryByTestId('page-frame')).toBeNull();
    open();
  });
});
