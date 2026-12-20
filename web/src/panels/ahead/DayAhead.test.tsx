import { Drawer } from '@mantine/core';
import { screen, waitFor, within } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { afterEach, describe, expect, it, vi } from 'vitest';
import type { DayAheadResponse } from '@/api/types';
import { dayAheadReference as referenceAnswer } from '@/devmock/dayAhead';
import { axeViolations } from '@/test/a11y';
import { renderPage } from '@/test/app';
import { renderUi } from '@/test/render';
import { DayAheadView } from './DayAhead';

afterEach(() => {
  vi.unstubAllGlobals();
  window.location.hash = '';
  localStorage.clear();
});

/** Counts the page's calls by path and answers GET /days/next itself, as the server would, or with a failure. */
function watchCalls(fail: { now: boolean }) {
  const calls = new Map<string, number>();
  const inner = globalThis.fetch;
  vi.stubGlobal('fetch', async (input: RequestInfo | URL, init?: RequestInit) => {
    const request =
      typeof input === 'string' || input instanceof URL
        ? new Request(new URL(String(input), 'http://localhost'), init)
        : new Request(input, init);
    const path = new URL(request.url).pathname.replace('/contrast/api/v1', '');
    calls.set(path, (calls.get(path) ?? 0) + 1);
    if (path === '/days/next') {
      if (fail.now) {
        return new Response(
          JSON.stringify({ code: 'server_error', message: 'x', correlationId: 'c-1', details: {} }),
          {
            status: 500,
            headers: { 'Content-Type': 'application/json; charset=utf-8' },
          },
        );
      }
      const board = await (await inner(new Request('http://localhost/contrast/api/v1/board'))).json();
      return new Response(JSON.stringify(referenceAnswer(board.context)), {
        status: 200,
        headers: { 'Content-Type': 'application/json; charset=utf-8' },
      });
    }
    return inner(input, init);
  });
  return calls;
}

describe('the reference answer for the untouched data', () => {
  it('holds the figures the reference gives for Friday and Monday', () => {
    const a = referenceAnswer({} as DayAheadResponse['context']);
    expect([a.today.date, a.today.due, a.today.ready, a.today.short]).toEqual(['2026-12-11', 97, 94, 3]);
    expect([a.next.date, a.next.due, a.next.ready, a.next.short]).toEqual(['2026-12-14', 140, 117, 23]);
    expect(a.becomeShort.orders).toBe(11);
    expect(a.becomeShort.parts).toEqual([
      { partId: 'PART004', partName: 'Gingerbread Cookies (10 ct)', orders: 11 },
    ]);
  });
});

describe('See Monday', () => {
  it('opens the next working day from the right column, asked for only when pressed, and closes back to the link', async () => {
    renderPage('#/');
    const calls = watchCalls({ now: false });
    const link = await screen.findByTestId('day-ahead-open', {}, { timeout: 20_000 });
    expect(link).toHaveTextContent('See Monday');
    expect(link).toHaveAttribute('aria-haspopup', 'dialog');
    // In the right column's cell, under the contest's tasks: not on the first card.
    expect(link.closest('.app-tasks-cell')).not.toBeNull();
    expect(calls.get('/days/next') ?? 0).toBe(0);
    await userEvent.click(link);
    const sheet = await screen.findByTestId('day-ahead-table', {}, { timeout: 10_000 });
    expect(calls.get('/days/next')).toBe(1);
    const today = within(screen.getByTestId('day-ahead-row-today'));
    const next = within(screen.getByTestId('day-ahead-row-next'));
    expect(today.getByRole('rowheader')).toHaveTextContent('Friday 11 December (today)');
    expect(next.getByRole('rowheader')).toHaveTextContent('Monday 14 December, nothing received');
    expect(today.getAllByRole('cell').map((c) => c.textContent)).toEqual(['97', '94', '3']);
    expect(next.getAllByRole('cell').map((c) => c.textContent)).toEqual(['140', '117', '23']);
    expect(
      within(sheet)
        .getAllByRole('columnheader')
        .map((c) => c.textContent),
    ).toEqual(['Day', 'Due', 'Ready', 'Short']);
    expect(screen.getByTestId('day-ahead-cost')).toHaveTextContent(
      "Waiting until Monday costs 11 of today's ready orders their gingerbread cookies; Monday's row also counts the 43 more orders that fall due by then. Nothing here is recorded; the snapshot stays Friday 11 December.",
    );
    expect(screen.getByRole('dialog')).toHaveAccessibleName('Monday 14 December, before anything arrives');
    expect(await axeViolations(screen.getByTestId('day-ahead'))).toEqual([]);
    await userEvent.keyboard('{Escape}');
    await waitFor(() => expect(screen.queryByTestId('day-ahead-table')).toBeNull());
    await waitFor(() => expect(link).toHaveFocus());
    // Opened again, it asks again: the answer is never kept.
    await userEvent.click(link);
    await screen.findByTestId('day-ahead-table', {}, { timeout: 10_000 });
    expect(calls.get('/days/next')).toBe(2);
  }, 60_000);

  it('says so when the answer does not come, and asks again on Try again', async () => {
    renderPage('#/');
    const fail = { now: true };
    const calls = watchCalls(fail);
    await userEvent.click(await screen.findByTestId('day-ahead-open', {}, { timeout: 20_000 }));
    const error = await screen.findByTestId('day-ahead-error', {}, { timeout: 10_000 });
    expect(error).toHaveTextContent('The next working day could not be worked out just now.');
    expect(screen.getByRole('dialog')).toHaveAccessibleName('Monday 14 December, before anything arrives');
    fail.now = false;
    await userEvent.click(within(error).getByRole('button', { name: 'Try again' }));
    await screen.findByTestId('day-ahead-table', {}, { timeout: 10_000 });
    expect(calls.get('/days/next')).toBe(2);
  }, 60_000);
});

describe('the sheet on a workspace that released', () => {
  it("adds the released column when a day has released orders, and the figures stay the answer's", () => {
    const a = referenceAnswer({} as DayAheadResponse['context']);
    const released: DayAheadResponse = {
      ...a,
      today: { ...a.today, ready: 91, released: 3 },
      next: { ...a.next, ready: 114, released: 3 },
    };
    renderUi(
      <Drawer.Root opened onClose={() => {}}>
        <Drawer.Content>
          <DayAheadView answer={released} />
        </Drawer.Content>
      </Drawer.Root>,
    );
    expect(screen.getAllByRole('columnheader').map((c) => c.textContent)).toEqual([
      'Day',
      'Due',
      'Ready',
      'Short',
      'Released',
    ]);
    const today = within(screen.getByTestId('day-ahead-row-today'));
    expect(today.getAllByRole('cell').map((c) => c.textContent)).toEqual(['97', '91', '3', '3']);
  });
});
