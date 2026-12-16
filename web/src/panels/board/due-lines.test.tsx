// The due boxes' state lines: every state the group holds, in its words, its icon and its colour, as a figure, a bar
// of the states' shares and one caption line.
import { readFileSync } from 'node:fs';
import { join } from 'node:path';
import { screen, within } from '@testing-library/react';
import { afterEach, describe, expect, it, vi } from 'vitest';
import type { BoardResponse } from '@/api/types';
import { createMockApi } from '@/devmock/api';
import { renderPage } from '@/test/app';
import { renderUi } from '@/test/render';
import { DueCards } from './BoardSummary';

afterEach(() => {
  vi.unstubAllGlobals();
  window.location.hash = '';
  localStorage.clear();
});

const css = (file: string) => readFileSync(join(process.cwd(), 'src', file), 'utf8');

/** The declarations of the rule that starts with `selector {`. */
function rule(sheet: string, selector: string): string {
  const at = sheet.indexOf(`${selector} {`);
  expect(at, `${selector} has a rule`).toBeGreaterThanOrEqual(0);
  return sheet.slice(at, sheet.indexOf('}', at));
}

describe("the due boxes' state lines", () => {
  it('keeps every state, in its words and state: ready in the figure, the others in one caption line', async () => {
    renderPage('#/');
    const later = await screen.findByTestId('due-card-later', {}, { timeout: 20_000 });
    const figure = within(later).getByTestId('due-card-later-headline');
    expect(figure).toHaveTextContent('43 of 323 ready');
    expect([...figure.querySelectorAll('.board-card-num')].map((n) => n.textContent)).toEqual(['43', '323']);
    const ready = within(figure).getByText('ready');
    expect(ready).toHaveAttribute('data-state', 'ready');
    expect(ready.querySelector('svg')).not.toBeNull();
    const row = later.querySelector('.board-card-states')!;
    expect(row).toHaveTextContent('88 short · 192 whose stock expires too soon · 642 open baskets');
    const lines = [...row.querySelectorAll('.board-card-state')];
    expect(lines.map((l) => l.getAttribute('data-state'))).toEqual(['short', 'no_lasting_stock']);
    for (const line of lines) expect(line.querySelector('svg')).not.toBeNull();
  }, 60_000);

  it("draws each state's share of the group's orders as one piece of the bar, and hides the bar from a reader of words", async () => {
    renderPage('#/');
    const later = await screen.findByTestId('due-card-later', {}, { timeout: 20_000 });
    const bar = later.querySelector('.board-card-bar')!;
    expect(bar).toHaveAttribute('aria-hidden', 'true');
    expect(
      [...bar.children].map((c) => [c.getAttribute('data-state'), (c as HTMLElement).style.flexGrow]),
    ).toEqual([
      ['ready', '43'],
      ['short', '88'],
      ['no_lasting_stock', '192'],
    ]);
    const sheet = css('panels/board/board.css');
    expect(rule(sheet, '.board-card-bar')).toContain('height: 6px');
    for (const state of ['ready', 'short', 'no_lasting_stock', 'released'])
      expect(rule(sheet, `[data-state='${state}'].board-card-share`)).toContain(
        `background: var(--kit-state-${state}-bd)`,
      );
  }, 60_000);

  // The mock's board, with the box of the orders due now as the route leaves it: every order released, or some open.
  async function dueNowBox(dueNow: (orders: number, baskets: number) => BoardResponse['summary']['dueNow']) {
    const api = createMockApi();
    const r = await api.handle(new Request('http://localhost/contrast/api/v1/board'));
    const answer = (await r.json()) as BoardResponse;
    const { orders, baskets } = answer.summary.dueNow;
    answer.summary.dueNow = dueNow(orders, baskets);
    renderUi(<DueCards answer={answer} />);
    const box = screen.getByTestId('due-card-due_now');
    return { box, row: box.querySelector('.board-card-states')!, orders, baskets };
  }
  const none = { orders: 0, baskets: 0 };

  it('leads with the released orders once every order is released, and says none is left, with no dot after it', async () => {
    const { box, row, orders } = await dueNowBox((orders, baskets) => ({
      orders,
      baskets,
      ready: none,
      short: none,
      no_lasting_stock: none,
      released: { orders, baskets },
    }));
    const figure = within(box).getByTestId('due-card-due_now-headline');
    expect(figure).toHaveTextContent(`${orders} released`);
    expect(figure).toHaveAttribute('data-figure', 'released');
    expect([...figure.querySelectorAll('.board-card-num')].map((n) => n.textContent)).toEqual([
      String(orders),
    ]);
    // The released word carries its state and its icon, as the ready word does before a release.
    const word = within(figure).getByText('released');
    expect(word).toHaveAttribute('data-state', 'released');
    expect(word.querySelector('svg')).not.toBeNull();
    expect(row.textContent).toBe('No orders left');
    expect(row.querySelectorAll('.board-card-dot')).toHaveLength(0);
    expect(row.querySelector('.board-card-baskets')).toBeNull();
  });

  it('leads with the released orders after a release, never "0 of 3 ready", and says what is still short', async () => {
    const { box, row, orders } = await dueNowBox((orders, baskets) => ({
      orders,
      baskets,
      ready: none,
      short: { orders: 3, baskets: 4 },
      no_lasting_stock: none,
      released: { orders: orders - 3, baskets: baskets - 4 },
    }));
    const figure = within(box).getByTestId('due-card-due_now-headline');
    expect(figure).toHaveTextContent(`${orders - 3} released`);
    expect(figure).not.toHaveTextContent(/\bof\b/);
    expect(figure).not.toHaveTextContent('ready');
    expect(row.textContent).toBe('3 still short · 4 open baskets');
    expect(row.querySelectorAll('.board-card-dot')).toHaveLength(1);
    const state = row.querySelector('.board-card-state')!;
    expect(state).toHaveAttribute('data-state', 'short');
    expect(state.querySelector('svg')).not.toBeNull();
  });

  it('names the orders ready to release after a receipt, then those still short and those whose stock expires too soon', async () => {
    const { row } = await dueNowBox((orders, baskets) => ({
      orders,
      baskets,
      ready: { orders: 3, baskets: 4 },
      short: { orders: 2, baskets: 2 },
      no_lasting_stock: { orders: 1, baskets: 1 },
      released: { orders: orders - 6, baskets: baskets - 7 },
    }));
    expect(row.textContent).toBe('3 ready · 2 still short · 1 whose stock expires too soon · 7 open baskets');
    expect([...row.querySelectorAll('.board-card-state')].map((l) => l.getAttribute('data-state'))).toEqual([
      'ready',
      'short',
      'no_lasting_stock',
    ]);
  });

  it('keeps the ready figure out of every open order before any release', async () => {
    const { box, row, orders } = await dueNowBox((orders, baskets) => ({
      orders,
      baskets,
      ready: { orders: orders - 3, baskets: baskets - 4 },
      short: { orders: 3, baskets: 4 },
      no_lasting_stock: none,
      released: none,
    }));
    const figure = within(box).getByTestId('due-card-due_now-headline');
    expect(figure).toHaveTextContent(`${orders - 3} of ${orders} ready`);
    expect(figure).toHaveAttribute('data-figure', 'ready');
    expect(row.textContent).toMatch(/^3 short · \d+ open baskets$/);
  });

  it('gives the three boxes the same width beside the right column', () => {
    const beside = rule(css('app.css'), '.app-home:has(> .app-evidence) .board-cards');
    expect(beside).toContain('grid-template-columns: repeat(3, minmax(0, 1fr))');
  });
});
