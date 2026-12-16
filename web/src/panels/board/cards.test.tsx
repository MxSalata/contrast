import { readFileSync } from 'node:fs';
import { join } from 'node:path';
import { render, screen, within } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { afterEach, describe, expect, it, vi } from 'vitest';
import { App } from '@/App';
import { createQueryClient } from '@/api/hooks';
import * as W from '@/api/words';
import { mockApi } from '@/devmock/testing';
import { foldRows } from './fold';

/**
 * The board on a phone: each order a card whose every fact carries its column's name, and a tick box a finger can
 * press.
 */

afterEach(() => {
  vi.unstubAllGlobals();
  window.location.hash = '';
  localStorage.clear();
});

function renderPage() {
  const mock = mockApi();
  document.documentElement.lang = 'en-GB';
  window.scrollTo = () => {};
  localStorage.setItem('contrast.board.selectedOrder', 'an-earlier-visit');
  render(<App client={createQueryClient()} />);
  return mock;
}

const css = (file: string) => readFileSync(join(process.cwd(), 'src', file), 'utf8').replace(/\s+/g, ' ');

describe("an order's card on a phone", () => {
  it("gives every fact its column's name and the tick box a label a finger can press", async () => {
    renderPage();
    const row = await screen.findByTestId('order-row-93', undefined, { timeout: 20_000 });
    const labels = [...row.querySelectorAll('td[data-label]')].map((td) => td.getAttribute('data-label'));
    expect(labels).toEqual(['Queue', 'Baskets', 'Committed ship date', 'Blocking ingredient', 'Next action']);
    for (const label of labels) expect(W.COLUMNS).toContain(label);
    // A ready order's blocking ingredient is "None": its card leaves the line out.
    // The first ready order on the first screen, after the run-out line (those before it are folded).
    const ready = screen.getByTestId('order-row-90');
    expect(ready).toHaveTextContent(W.STATE_WORDS.ready);
    expect(ready.querySelector('.board-col-blocking')).toHaveAttribute('data-none');
    expect(row.querySelector('.board-col-blocking')).not.toHaveAttribute('data-none');
    // The tick box sits in a label of its own: a tap anywhere in the label ticks it.
    const user = userEvent.setup();
    const tick = within(ready).getByRole('checkbox');
    const label = tick.closest('label.board-tick');
    expect(label).not.toBeNull();
    expect(tick).not.toBeChecked();
    await user.click(label!);
    expect(tick).toBeChecked();
  });

  it("draws the card from the table only at a phone's width, each fact named before it", () => {
    const sheet = css('panels/board/board.css');
    const phone = sheet.slice(sheet.indexOf('@media (max-width: 36em) { .app-orders .app-scroll'));
    expect(phone).toContain('.app-board tbody tr[data-order-id] { display: grid;');
    // Two lines: the store, its state and its place in the queue; then its baskets and the day it is due.
    expect(phone).toContain("'select store store state queue' 'select baskets date date date'");
    // A ready order's next action, the release, is not repeated on every card.
    expect(phone).toContain(
      ".app-board tbody tr[data-order-id] > .board-col-next[data-next='release_today'] { display: none; }",
    );
    expect(phone).toContain(
      ".app-board tbody tr[data-order-id] > td[data-label]::before { content: attr(data-label) ' ';",
    );
    expect(phone).toContain(
      '.app-board tbody tr[data-order-id] > .board-col-blocking[data-none] { display: none; }',
    );
  });

  it('folds the ready run from the first card on a phone, and keeps three rows above it elsewhere', () => {
    const rows = [...Array(9).keys()].map(
      (i) => ({ orderId: `o${i + 1}`, position: i + 1, state: i < 8 ? 'ready' : 'short' }) as never,
    );
    const kinds = (kept?: number) =>
      foldRows(rows, { open: false, selectedOrderId: null, kept }).map((l) =>
        l.kind === 'fold' ? `fold ${l.count}` : l.kind,
      );
    expect(kinds()).toEqual(['row', 'row', 'row', 'fold 5', 'row']);
    expect(kinds(0)).toEqual(['fold 8', 'row']);
  });

  it("makes whatever is pressed a finger's height where the main pointer is a finger", () => {
    const sheet = css('app.css');
    const touch = sheet.slice(sheet.indexOf('@media (pointer: coarse) {'));
    expect(touch).toMatch(/:root \.mantine-Button-root,[^{]*\{ min-height: 44px; \}/);
    expect(touch).toMatch(
      /:root \.mantine-ActionIcon-root, :root \.mantine-CloseButton-root \{ min-width: 44px; min-height: 44px; \}/,
    );
    expect(touch).toMatch(/\.board-tick \{ display: grid; place-items: center; width: 44px; height: 44px;/);
  });
});
