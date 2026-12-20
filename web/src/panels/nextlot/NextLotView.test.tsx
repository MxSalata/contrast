import { screen, waitFor, within } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { readFileSync } from 'node:fs';
import { join } from 'node:path';
import { afterEach, describe, expect, it, vi } from 'vitest';
import { axeViolations } from '@/test/a11y';
import { renderPage } from '@/test/app';
import { exampleIngredient } from './request';
import { daysInMonth, shipDateOf } from './ShipDateInput';
import * as N from './words';

afterEach(() => {
  vi.unstubAllGlobals();
  window.location.hash = '';
  localStorage.clear();
});

const view = () => screen.findByRole('dialog', { name: 'Next lot to use' });
const text = (id: string) => screen.getByTestId(id).textContent;
const answered = () =>
  waitFor(() => expect(screen.getByTestId('next-lot-answer')).toBeInTheDocument(), { timeout: 20_000 });

describe('the next lot to use', () => {
  it("answers the judges' guide's case in its first three lines: gingerbread cookies, one unit, 11 December", async () => {
    renderPage('#/next-lot?part=PART004&quantity=1&shipDate=2026-12-11');
    const dialog = await view();
    await answered();
    expect(text('next-lot-request')).toBe('Gingerbread Cookies (10 ct) · 1 unit · ship Fri 11 Dec 2026');
    expect(text('next-lot-line')).toBe('Use lot 7c6c1fec next: expires 4 Jan 2027, 93 units free in it.');
    expect(screen.getByTestId('next-lot-line')).not.toHaveAttribute('title');
    expect(text('next-lot-why')).toBe(
      'First to expire among the lots that last past 1 Jan 2027 (Shelf life: 21 days, last day does not count). ' +
        'Those lots hold 233 units free in all.',
    );
    // The lots passed over, first to expire first, each with the lots view's words for its reason.
    const rows = within(screen.getByTestId('next-lot-passed-over')).getAllByRole('row').slice(1);
    expect(rows.map((r) => within(r).getAllByRole('cell').at(-1)?.textContent)).toEqual([
      'Expired',
      'Too close to expiry to ship',
      'Too close to expiry to ship',
      'Too close to expiry to ship',
      'Too close to expiry to ship',
    ]);
    expect(within(rows[0]).getByRole('rowheader').textContent).toBe('30 Nov 2026 dfed08d5');
    // An expired lot's units are not free: they read as expired.
    expect(within(rows[0]).getAllByRole('cell')[1].textContent).toBe('320 expired');
    expect(within(rows[1]).getAllByRole('cell')[1].textContent).toBe('30');
    expect(screen.queryByTestId('next-lot-free-means')).toBeNull();
    expect(screen.queryByTestId('next-lot-empty')).toBeNull();
    expect(within(dialog).getByTestId('next-lot-answer')).toHaveAttribute('data-result', 'covered');
    expect(await axeViolations(dialog)).toEqual([]);
  }, 60_000);

  it('with no next-lot example in the workspace answer, opens on the first ingredient no open shortage names, one unit and the planning date, with the focus on its heading', async () => {
    renderPage('#/next-lot');
    await view();
    await waitFor(() => expect(screen.getByTestId('next-lot-heading')).toHaveFocus());
    await answered();
    // Candy canes, first in the list, are named by the open shortage: the view opens on the next ingredient.
    expect(text('next-lot-request')).toBe('Peppermint Bark (8 oz) · 1 unit · ship Fri 11 Dec 2026');
    expect(text('next-lot-line')).toBe('Use lot 1c9129bd next: expires 2 Jan 2027, 1,560 units free in it.');
    expect(screen.queryByTestId('next-lot-free-means')).toBeNull();
    const select = screen.getByRole('combobox', { name: 'Ingredient' });
    expect(select).toHaveValue('PART002');
    // The list is in the workspace answer's order.
    const options = within(select).getAllByRole('option');
    expect(options).toHaveLength(16);
    expect(options.slice(0, 3).map((o) => o.textContent)).toEqual([
      'Candy Canes (12 ct)',
      'Peppermint Bark (8 oz)',
      'Butter Sugar Cookies (12 ct)',
    ]);
    expect(screen.getByRole('spinbutton', { name: 'Quantity' })).toHaveValue(1);
    // The ship date in three lists, the month by its name, in every locale.
    expect(screen.getByRole('group', { name: 'Ship date' })).toBeInTheDocument();
    expect(screen.getByRole('combobox', { name: 'Ship date: day' })).toHaveValue('11');
    expect(screen.getByRole('combobox', { name: 'Ship date: month' })).toHaveDisplayValue('Dec');
    expect(screen.getByRole('combobox', { name: 'Ship date: year' })).toHaveValue('2026');
  });

  /** The workspace's answer without its list of ingredients, and the start order's evidence refused when asked. */
  function withoutIngredientList({ evidenceRefused = false, evidenceEmpty = false } = {}) {
    const inner = globalThis.fetch;
    vi.stubGlobal('fetch', async (input: RequestInfo | URL, init?: RequestInit) => {
      const url = typeof input === 'string' || input instanceof URL ? String(input) : input.url;
      const path = new URL(url, 'http://localhost').pathname;
      const method = (init?.method ?? 'GET').toUpperCase();
      // An order the workspace does not hold: the mock refuses it as not found.
      if (method === 'GET' && evidenceRefused && /\/orders\/[^/]+\/evidence$/.test(path))
        return inner(url.replace(/\/orders\/[^/]+\/evidence/, '/orders/not-an-order/evidence'), init);
      const answer = await inner(input, init);
      if (method === 'GET' && evidenceEmpty && /\/orders\/[^/]+\/evidence$/.test(path)) {
        const body = await answer.json();
        return new Response(JSON.stringify({ ...body, parts: [] }), {
          status: answer.status,
          headers: answer.headers,
        });
      }
      if (method !== 'GET' || !path.endsWith('/workspace')) return answer;
      const { parts: _parts, ...info } = await answer.json();
      return new Response(JSON.stringify(info), { status: answer.status, headers: answer.headers });
    });
  }

  it("opens on the start order's ingredients when the workspace lists none and nothing has read that order yet", async () => {
    renderPage('#/next-lot');
    withoutIngredientList();
    await view();
    await answered();
    expect(text('next-lot-request')).toMatch(/· 1 unit · ship Fri 11 Dec 2026$/);
    expect(screen.getByRole('combobox', { name: 'Ingredient' })).not.toHaveValue('PART001');
  }, 60_000);

  it("says why there are no ingredients to choose from when the start order's evidence is refused", async () => {
    renderPage('#/next-lot');
    withoutIngredientList({ evidenceRefused: true });
    await view();
    const alert = await screen.findByTestId('next-lot-error', {}, { timeout: 20_000 });
    expect(alert).toHaveAttribute('role', 'alert');
    expect(within(alert).getByRole('button', { name: 'Try again' })).toBeInTheDocument();
  }, 60_000);

  it('says so when neither the workspace nor the start order names an ingredient, rather than load for ever', async () => {
    renderPage('#/next-lot');
    withoutIngredientList({ evidenceEmpty: true });
    await view();
    expect(await screen.findByTestId('next-lot-no-ingredients', {}, { timeout: 20_000 })).toHaveTextContent(
      'No ingredient is listed for this workspace.',
    );
    expect(screen.queryByTestId('next-lot-loading')).toBeNull();
  }, 60_000);

  it('says how the free units agree with the board for an ingredient an open shortage names', async () => {
    renderPage('#/next-lot?part=PART001&quantity=1&shipDate=2026-12-11');
    await view();
    await answered();
    expect(text('next-lot-line')).toBe('Use lot 179458b8 next: expires 14 Jan 2028, 10 units free in it.');
    const line = await screen.findByTestId('next-lot-free-means', {}, { timeout: 20_000 });
    expect(line.textContent).toBe(
      'Free means not reserved by a release. ' +
        "Today's plan uses all 70 usable candy canes by queue position 89; later orders that need them are short.",
    );
    // Its one empty lot is counted on a folded line, and not listed with the others.
    expect(screen.queryByTestId('next-lot-passed-over')).toBeNull();
    expect(screen.queryByTestId('next-lot-none-passed-over')).toBeNull();
    const empty = screen.getByTestId('next-lot-empty');
    expect(empty.tagName).toBe('DETAILS');
    expect(empty).not.toHaveAttribute('open');
    expect(within(empty).getByText('1 empty lot').tagName).toBe('SUMMARY');
    expect(within(empty).getByRole('listitem').textContent).toMatch(/^Lot 3a96c0df, /);
    expect(await axeViolations(await view())).toEqual([]);
  });

  it('lists the lots in the order to use, with the units from each, when one lot is not enough', async () => {
    renderPage('#/next-lot?part=PART004&quantity=100');
    await view();
    await answered();
    expect(text('next-lot-line')).toBe('Use 2 lots, in this order:');
    expect(
      within(screen.getByTestId('next-lot-picks'))
        .getAllByRole('listitem')
        .map((li) => li.textContent),
    ).toEqual([
      'Lot 7c6c1fec: 93 units from it, expires 4 Jan 2027',
      'Lot 258f96f8: 7 units from it, expires 14 Jan 2027',
    ]);
  });

  it('says how many units the lots that may still ship hold when they are not enough', async () => {
    renderPage('#/next-lot?part=PART001&quantity=71');
    await view();
    await answered();
    expect(screen.getByTestId('next-lot-answer')).toHaveAttribute('data-result', 'not_enough');
    expect(text('next-lot-line')).toBe(
      'Not enough: the lots that may still ship hold 70 units, 1 short of 71.',
    );
    expect(text('next-lot-why')).toBe(
      'A lot may still ship if it lasts past 1 Jan 2027 (Shelf life: 21 days, last day does not count).',
    );
  });

  it('says plainly when no lot may still ship, and why', async () => {
    renderPage('#/next-lot?part=PART002&quantity=1&shipDate=2027-01-20');
    await view();
    await answered();
    expect(screen.getByTestId('next-lot-answer')).toHaveAttribute('data-result', 'none_free');
    expect(text('next-lot-line')).toBe(
      'No lot may still ship for this request: 6 lots too close to expiry to ship.',
    );
    expect(text('next-lot-request')).toMatch(/ · 1 unit · ship Wed 20 Jan 2027$/);
  });

  it('asks again for the ingredient chosen, names the request in the address, and never changes it by itself', async () => {
    const user = userEvent.setup();
    renderPage('#/next-lot');
    await view();
    await answered();
    await user.selectOptions(screen.getByRole('combobox', { name: 'Ingredient' }), 'PART004');
    await waitFor(() => expect(text('next-lot-request')).toMatch(/^Gingerbread Cookies \(10 ct\) · 1 unit/), {
      timeout: 20_000,
    });
    expect(window.location.hash).toBe('#/next-lot?part=PART004&quantity=1&shipDate=2026-12-11');
    expect(screen.getByRole('combobox', { name: 'Ingredient' })).toHaveValue('PART004');
  });

  it('keeps the focus in the quantity while a number of several digits is typed, each accepted figure asked', async () => {
    const user = userEvent.setup();
    renderPage('#/next-lot?part=PART004&quantity=1&shipDate=2026-12-11');
    await view();
    await answered();
    const quantity = screen.getByRole('spinbutton', { name: 'Quantity' });
    await user.click(quantity);
    await user.keyboard('{Backspace}125');
    expect(screen.getByRole('spinbutton', { name: 'Quantity' })).toHaveFocus();
    expect(screen.getByRole('spinbutton', { name: 'Quantity' })).toHaveValue(125);
    await waitFor(() =>
      expect(window.location.hash).toBe('#/next-lot?part=PART004&quantity=125&shipDate=2026-12-11'),
    );
    await waitFor(() => expect(text('next-lot-request')).toMatch(/· 125 units ·/), { timeout: 20_000 });
    expect(screen.getByRole('spinbutton', { name: 'Quantity' })).toHaveFocus();
  }, 60_000);

  it("takes the ship date by day, month name and year, never in the order of the browser's locale", async () => {
    const user = userEvent.setup();
    renderPage('#/next-lot?part=PART004&quantity=1&shipDate=2026-12-11');
    await view();
    await answered();
    expect(document.querySelector('input[type="date"]')).toBeNull();
    // The years from the planning date's to ten after it, as far as the route answers.
    const years = within(screen.getByRole('combobox', { name: 'Ship date: year' })).getAllByRole('option');
    expect(years.map((o) => o.textContent)).toEqual(Array.from({ length: 11 }, (_, i) => String(2026 + i)));
    await user.selectOptions(screen.getByRole('combobox', { name: 'Ship date: month' }), 'Jan');
    await user.selectOptions(screen.getByRole('combobox', { name: 'Ship date: year' }), '2027');
    await waitFor(() =>
      expect(window.location.hash).toBe('#/next-lot?part=PART004&quantity=1&shipDate=2027-01-11'),
    );
    await waitFor(() => expect(text('next-lot-request')).toMatch(/ · ship Mon 11 Jan 2027$/), {
      timeout: 20_000,
    });
    await user.selectOptions(screen.getByRole('combobox', { name: 'Ship date: day' }), '31');
    await waitFor(() => expect(window.location.hash).toMatch(/shipDate=2027-01-31$/));
    // February has no 31st: the month's last day is asked, never 3 March.
    await user.selectOptions(screen.getByRole('combobox', { name: 'Ship date: month' }), 'Feb');
    await waitFor(() => expect(window.location.hash).toMatch(/shipDate=2027-02-28$/));
    expect(screen.getByRole('combobox', { name: 'Ship date: day' })).toHaveValue('28');
    expect(
      within(screen.getByRole('combobox', { name: 'Ship date: day' })).getAllByRole('option'),
    ).toHaveLength(28);
  }, 60_000);

  it("gives a month's last day for a day the month does not have", () => {
    expect(shipDateOf(2028, 2, 31)).toBe('2028-02-29');
    expect(shipDateOf(2026, 12, 11)).toBe('2026-12-11');
    expect(daysInMonth(2027, 2)).toBe(28);
  });

  it('has one Close, at the top of its title bar, a target of at least 44 px', async () => {
    renderPage('#/next-lot?part=PART004&quantity=1&shipDate=2026-12-11');
    const dialog = await view();
    const close = within(dialog).getByRole('button', { name: 'Close' });
    expect(close).toBe(screen.getByTestId('next-lot-close'));
    expect(screen.getByTestId('next-lot-heading').closest('.nl-header')).toContainElement(close);
    const css = readFileSync(join(process.cwd(), 'src/panels/nextlot/nextlot.css'), 'utf8');
    const rule = /\.nl-header \.nl-close \{([^}]*)\}/.exec(css)![1];
    expect(rule).toContain('min-height: 44px;');
    expect(rule).toContain('min-width: 44px;');
  }, 60_000);

  it('closes to the board when the view was opened at its own address, also after the request was changed', async () => {
    const user = userEvent.setup();
    const before = window.history.length;
    // A later visit: the board then selects no order by itself, so the address it closes to stays as it was left.
    localStorage.setItem('contrast.board.selectedOrder', 'an-earlier-visit');
    renderPage('#/next-lot?part=PART004&quantity=1&shipDate=2026-12-11');
    await view();
    await answered();
    await user.selectOptions(screen.getByRole('combobox', { name: 'Ingredient' }), 'PART002');
    await waitFor(() => expect(window.location.hash).toMatch(/^#\/next-lot\?part=PART002&/));
    await user.click(screen.getByTestId('next-lot-close'));
    await waitFor(() => expect(window.location.hash).toBe('#/'));
    await waitFor(() => expect(screen.queryByRole('dialog', { name: 'Next lot to use' })).toBeNull());
    // Close went forward to the board, never back out of the page.
    expect(window.history.length).toBeGreaterThan(before);
  }, 60_000);

  it('closes back to where it was opened from within the page (its contest task), also after the request was changed', async () => {
    const user = userEvent.setup();
    renderPage('#/');
    // A first visit marks the start order on the board, which keeps its own address.
    await waitFor(() => expect(localStorage.getItem('contrast.board.selectedOrder')).not.toBeNull(), {
      timeout: 20_000,
    });
    const opener = window.location.hash;
    expect(opener).toBe('#/');
    await user.click(screen.getByTestId('contest-task-next-lot'));
    await screen.findByRole('dialog', { name: 'Next lot to use' }, { timeout: 20_000 });
    await answered();
    await user.selectOptions(screen.getByRole('combobox', { name: 'Ingredient' }), 'PART004');
    await waitFor(() => expect(window.location.hash).toMatch(/^#\/next-lot\?part=PART004&/), {
      timeout: 20_000,
    });
    await user.click(screen.getByTestId('next-lot-close'));
    await waitFor(() => expect(screen.queryByRole('dialog', { name: 'Next lot to use' })).toBeNull(), {
      timeout: 20_000,
    });
    expect(window.location.hash).toBe(opener);
  }, 60_000);

  it('gives the same request as an address of the API, which opens in a new tab', async () => {
    renderPage('#/next-lot?part=PART004&quantity=1&shipDate=2026-12-11');
    await view();
    const link = await screen.findByRole('link', {
      name: '/contrast/api/v1/lots/next?part=PART004&quantity=1&shipDate=2026-12-11 (opens a new tab)',
    });
    expect(link).toHaveAttribute('target', '_blank');
    expect(link).toHaveAttribute(
      'href',
      '/contrast/api/v1/lots/next?part=PART004&quantity=1&shipDate=2026-12-11',
    );
  });

  it("says why an ingredient has no answer, with the answer's own words", async () => {
    renderPage('#/next-lot?part=PART006&quantity=1');
    await view();
    const error = await screen.findByTestId('next-lot-error', {}, { timeout: 20_000 });
    expect(error.textContent).toContain('The development data lists no lots for this part.');
  });
});

describe("the next lot's words for the shelf life's last day", () => {
  it('say "last to" with the default and "last past" when the workspace says the last day is too soon', async () => {
    const N = await import('./words');
    expect(N.whyFirst('2027-01-01', 21, 233)).toMatch(
      /^First to expire among the lots that last to 1 Jan 2027 \(Shelf life: 21 days, last day counts\)\. /,
    );
    expect(N.whyFirst('2027-01-01', 21, 233, 'too_soon')).toMatch(
      /^First to expire among the lots that last past 1 Jan 2027 \(Shelf life: 21 days, last day does not count\)\. /,
    );
    expect(N.lastTo('2027-01-01', 21, 'too_soon')).toBe(
      'A lot may still ship if it lasts past 1 Jan 2027 (Shelf life: 21 days, last day does not count).',
    );
  });
});

/** Each answer of the API that the test changes, by its path's end, before the page reads it. */
function changeAnswers(change: Record<string, (body: Record<string, unknown>) => Record<string, unknown>>) {
  const inner = globalThis.fetch;
  vi.stubGlobal('fetch', async (input: RequestInfo | URL, init?: RequestInit) => {
    const url = typeof input === 'string' || input instanceof URL ? String(input) : input.url;
    const path = new URL(url, 'http://localhost').pathname;
    const answer = await inner(input, init);
    const end = Object.keys(change).find((k) => path.endsWith(k));
    if ((init?.method ?? 'GET').toUpperCase() !== 'GET' || !end || !answer.ok) return answer;
    const body = change[end](await answer.json());
    return new Response(JSON.stringify(body), { status: answer.status, headers: answer.headers });
  });
}

/** The instance's own next-lot example, as its workspace answer gives it: the parameter of the workspace route. */
function instanceExample(): string {
  const source = readFileSync(join(process.cwd(), '../src/Contrast/API/Workspace.cls'), 'utf8');
  const found = /Parameter LOTAPIEXAMPLE = "([^"]+)";/.exec(source);
  expect(found, 'the workspace route names its next-lot example').toBeTruthy();
  return found![1];
}

/** An ingredient's name in the reference calculation's data. */
function referenceName(partId: string): string {
  const board = JSON.parse(readFileSync(join(process.cwd(), '../tests/reference/board.json'), 'utf8')) as {
    parts: { part: string; name: string }[];
  };
  return board.parts.find((p) => p.part === partId)!.name;
}

describe("the ingredient the view opens on, from the workspace's own next-lot example", () => {
  const withExample = (example: string) =>
    changeAnswers({
      '/workspace': (info) => ({ ...info, links: { ...(info.links as object), lotApiExample: example } }),
    });

  it("opens on the ingredient of the instance's next-lot example, read from the workspace answer", async () => {
    const example = instanceExample();
    const part = new URLSearchParams(example.split('?')[1]).get('part')!;
    renderPage('#/next-lot');
    withExample(example);
    await view();
    await answered();
    const name = referenceName(part);
    expect(name).toMatch(/^Gingerbread Cookies/);
    expect(text('next-lot-request')).toBe(`${name} · 1 unit · ship Fri 11 Dec 2026`);
    expect(screen.getByRole('combobox', { name: 'Ingredient' })).toHaveValue(part);
  }, 60_000);

  it('opens on the ingredient another example names, so the choice is read from the answer and not held in the page', async () => {
    renderPage('#/next-lot');
    withExample('/contrast/api/v1/lots/next?part=PART007&quantity=1');
    await view();
    await answered();
    expect(text('next-lot-request')).toBe(`${referenceName('PART007')} · 1 unit · ship Fri 11 Dec 2026`);
  }, 60_000);

  it('keeps the first ingredient no open shortage names where the example is empty or names an ingredient not listed', async () => {
    for (const example of ['', '/contrast/api/v1/lots/next?part=NOT-LISTED&quantity=1']) {
      const { unmount } = renderPage('#/next-lot');
      withExample(example);
      await view();
      await answered();
      expect(text('next-lot-request'), example).toBe(
        'Peppermint Bark (8 oz) · 1 unit · ship Fri 11 Dec 2026',
      );
      unmount();
      vi.unstubAllGlobals();
    }
  }, 60_000);

  it('reads the ingredient from the query of the example, and nothing from an example without one', () => {
    expect(exampleIngredient('/contrast/api/v1/lots/next?part=PART004&quantity=1')).toBe('PART004');
    expect(exampleIngredient('/contrast/api/v1/lots/next?quantity=1&part=PART009')).toBe('PART009');
    expect(exampleIngredient('/contrast/api/v1/lots/next?quantity=1')).toBeNull();
    expect(exampleIngredient('/contrast/api/v1/lots/next')).toBeNull();
    expect(exampleIngredient('')).toBeNull();
    expect(exampleIngredient(null)).toBeNull();
    expect(exampleIngredient(undefined)).toBeNull();
  });
});

describe("both readings of the shelf life's last day, a row each", () => {
  /** The reference's lot example of a request on the Friday data with nothing released. */
  function example(partId: string, quantity: number) {
    const extras = JSON.parse(
      readFileSync(join(process.cwd(), '../tests/reference/extras.json'), 'utf8'),
    ) as {
      lotExamples: {
        label: string;
        example: {
          partId: string;
          quantity: number;
          requestedShipDate: string | null;
          boundary: string;
          candidates: { lotId: string; expiry: string; freeQuantity: number }[];
          skipped: { lotId: string; expiry: string; status: string }[];
        };
      }[];
    };
    return extras.lotExamples.find(
      (e) =>
        e.label === 'friday' &&
        e.example.partId === partId &&
        e.example.quantity === quantity &&
        e.example.requestedShipDate === null,
    )!.example;
  }

  /**
   * The answer of an instance started with the last day counting, from the development workspace's, where it is too
   * soon: the lots of its other reading become the answer's own, and the answer's own the other reading's.
   */
  function underCounts() {
    changeAnswers({
      '/workspace': (info) => ({
        ...info,
        rules: { ...(info.rules as object), shelfLifeLastDay: 'counts' },
      }),
      '/lots/next': (answer) => {
        const other = answer.otherReading as Record<string, unknown> | null;
        if (!other) return answer;
        const keys = ['result', 'lot', 'picks', 'freeEligibleUnits', 'shortfall'] as const;
        const own = Object.fromEntries(keys.map((k) => [k, answer[k]]));
        return {
          ...answer,
          ...Object.fromEntries(keys.map((k) => [k, other[k]])),
          shelfLifeLastDay: other.shelfLifeLastDay,
          otherReading: { ...own, shelfLifeLastDay: answer.shelfLifeLastDay },
        };
      },
    });
  }

  /** The table's rows as read: the reading's name with its mark, the lots with theirs, and the expiry. */
  const rows = () =>
    within(screen.getByTestId('next-lot-readings'))
      .getAllByRole('row')
      .slice(1)
      .map((r) =>
        [within(r).getByRole('rowheader'), ...within(r).getAllByRole('cell')].map((c) => c.textContent),
      );

  for (const reading of ['counts', 'too_soon'] as const)
    it(`gives the gingerbread lot of each reading on its own row, ${reading === 'counts' ? 'the last day counting' : 'the last day too soon'}`, async () => {
      renderPage('#/next-lot?part=PART004&quantity=1&shipDate=2026-12-11');
      if (reading === 'counts') underCounts();
      const dialog = await view();
      await answered();
      // When the last day is too soon, as the development workspace reads it, the lot on it is passed over for the next
      // candidate; when it counts, the lot on it is first.
      const { boundary, candidates, skipped } = example('PART004', 1);
      const [next] = candidates;
      const onTheDay = skipped.find((l) => l.expiry.slice(0, 10) === boundary.slice(0, 10))!;
      expect(onTheDay.status).toBe('shelf_life_too_short');
      const mine = reading === 'counts' ? onTheDay : next;
      expect(text('next-lot-line')).toContain(`Use lot ${mine.lotId.slice(0, 8)} next`);
      const table = screen.getByTestId('next-lot-readings');
      expect(screen.getByRole('heading', { name: 'Each reading of the 21st day' })).toBeInTheDocument();
      expect(table).toHaveAccessibleName('Each reading of the 21st day');
      expect(rows()).toEqual([
        [
          `Last day counts${reading === 'counts' ? ' in force' : ''}`,
          `${onTheDay.lotId.slice(0, 8)} expires on the 21st day`,
          N.expiryDate(onTheDay.expiry),
        ],
        [
          `Last day does not count${reading === 'too_soon' ? ' in force' : ''}`,
          next.lotId.slice(0, 8),
          N.expiryDate(next.expiry),
        ],
      ]);
      // The mark of the reading in force is on the answer's own reading, and on no other row.
      expect(screen.getByTestId(`next-lot-reading-${reading}`)).toHaveAttribute('data-in-force', 'true');
      expect(screen.getAllByTestId('next-lot-in-force')).toHaveLength(1);
      expect(
        within(screen.getByTestId(`next-lot-reading-${reading}`)).getByTestId('next-lot-in-force'),
      ).toBeInTheDocument();
      expect(screen.getAllByTestId('next-lot-on-the-day')).toHaveLength(1);
      // The rule in force is the line above the table, so each lot is read with its rule.
      expect(text('next-lot-why')).toContain(
        reading === 'counts' ? 'last day counts' : 'last day does not count',
      );
      expect(await axeViolations(dialog)).toEqual([]);
    }, 60_000);

  it('gives nothing more where both readings take the same lots', async () => {
    renderPage('#/next-lot?part=PART002&quantity=1&shipDate=2026-12-11');
    await view();
    await answered();
    expect(screen.queryByTestId('next-lot-readings')).toBeNull();
    expect(screen.queryByText(/^Each reading of/)).toBeNull();
  }, 60_000);

  it('lists each lot of a reading that takes several, the first one expiring first', async () => {
    renderPage('#/next-lot?part=PART004&quantity=100&shipDate=2026-12-11');
    await view();
    await answered();
    const [counts, tooSoon] = rows();
    // The mark follows the lot that expires on the 21st day, never the last lot of the cell. The development workspace
    // reads the last day as too soon, so that reading is in force.
    expect(counts).toEqual([
      'Last day counts',
      'd205327a expires on the 21st day, 7c6c1fec',
      '1 Jan 2027 first',
    ]);
    expect(screen.getAllByTestId('next-lot-on-the-day')).toHaveLength(1);
    expect(tooSoon[0]).toBe('Last day does not count in force');
    expect(tooSoon[1]).toMatch(/^7c6c1fec, [0-9a-f]{8}$/);
    expect(tooSoon[2]).toBe('4 Jan 2027 first');
  }, 60_000);

  it('words what each reading takes and the day as an ordinal', () => {
    const lot = { lotId: '7c6c1fec-05e8-4c04-864c-c1be8d6d942e' };
    expect(N.readingLots({ result: 'covered', lot, picks: [lot], shortfall: 0 })).toBe('7c6c1fec');
    expect(
      N.readingLots({
        result: 'covered',
        lot,
        picks: [lot, { lotId: '258f96f8-0007-4008-9ec4-00623a2778ea' }],
        shortfall: 0,
      }),
    ).toBe('7c6c1fec, 258f96f8');
    expect(
      N.readingLotItems({ result: 'not_enough', lot, picks: [], shortfall: 67 }).map((i) => [
        i.lot?.lotId,
        i.text,
      ]),
    ).toEqual([
      [lot.lotId, '7c6c1fec'],
      [undefined, ', 67 short'],
    ]);
    expect(N.readingLots({ result: 'not_enough', lot, picks: [], shortfall: 67 })).toBe('7c6c1fec, 67 short');
    expect(N.readingLots({ result: 'none_free', lot: null, picks: [], shortfall: 4 })).toBe(
      'No lot may still ship',
    );
    expect([1, 2, 3, 4, 11, 12, 13, 21, 22, 23, 101, 111, 112].map(N.ordinal)).toEqual([
      '1st',
      '2nd',
      '3rd',
      '4th',
      '11th',
      '12th',
      '13th',
      '21st',
      '22nd',
      '23rd',
      '101st',
      '111th',
      '112th',
    ]);
    expect(N.readingsHeading(14)).toBe('Each reading of the 14th day');
    expect(N.onTheLastDay(21)).toBe('expires on the 21st day');
  });
});
