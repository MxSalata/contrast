import { cleanup, screen, waitFor, within } from '@testing-library/react';
import { readFileSync } from 'node:fs';
import { join } from 'node:path';
import userEvent from '@testing-library/user-event';
import { QueryClient, QueryClientProvider } from '@tanstack/react-query';
import { describe, expect, it, vi } from 'vitest';
import { cellDate, count, percent } from '@/api/format';
import { axeViolations } from '@/test/a11y';
import { renderUi } from '@/test/render';
import type { BoardFigures } from './boardFigures';
import * as F from './fixture';
import { SupplierList } from './SupplierList';
import * as S from './words';

const s = F.extras.fridayStrip.supplier_on_time;
const reference = F.board.suppliers;
const tenths = (n: number, d: number) => Math.floor((2000 * n + d) / (2 * d));
const late = (n: number, d: number) =>
  `${count(n)} (${percent({ numerator: n, denominator: d, tenths: tenths(n, d) })})`;

function show(board: BoardFigures = F.ready()) {
  const onClose = vi.fn();
  const onRetry = vi.fn();
  renderUi(<SupplierList opened onClose={onClose} board={board} timeZone={F.TIME_ZONE} onRetry={onRetry} />);
  return { onClose, onRetry, dialog: screen.getByRole('dialog', { name: 'Late deliveries by supplier' }) };
}

const rowTexts = () =>
  within(screen.getByRole('table', { name: 'Late deliveries by supplier' }))
    .getAllByRole('row')
    .slice(1)
    .map((r) => [...r.querySelectorAll('td')].map((td) => td.textContent?.trim()));

describe('the supplier list', () => {
  it("holds the reference's six suppliers, most often late against the promised date first, then all suppliers", async () => {
    const { dialog } = show();
    expect(dialog).toHaveTextContent('Suppliers · from the supplied delivery history');
    const [first, last] = F.board.suppliersDateRange;
    expect(screen.getByTestId('supplier-list-subtitle')).toHaveTextContent(
      'The 6 suppliers, ranked by the share of deliveries late against the date the supplier promised, most often ' +
        `late first. Delivered shipments from ${cellDate(first)} to ${cellDate(last)}.`,
    );
    expect(
      within(dialog)
        .getAllByRole('columnheader')
        .map((h) => h.textContent),
    ).toEqual([...S.SUPPLIER_COLUMNS]);

    // The reference's rows, ranked by the share late against the promised date as an exact fraction.
    // Each with its undelivered shipments past their promised date, from the reference's own flags.
    const overdue = (id: string | null) =>
      F.board.inbound.filter((x) => (id === null || x.supplierId === id) && x.pastCommitted).length;
    const suppliers = reference
      .filter((r) => r.supplierId !== 'ALL')
      .map((r) => ({
        ...r,
        lateC: r.delivered - r.onTimeVsCommitted,
        lateR: r.delivered - r.onTimeVsRequested,
      }))
      .sort((a, b) => b.lateC / b.delivered - a.lateC / a.delivered);
    const all = reference.find((r) => r.supplierId === 'ALL')!;
    const allLate = all.delivered - all.onTimeVsCommitted;
    // The first line answers the task from the all-suppliers row, and names the first row, the most often late, with
    // both of its figures: late against the date it promised, and against the date we asked for.
    const share = (n: number, d: number) => percent({ numerator: n, denominator: d, tenths: tenths(n, d) });
    const worst = suppliers[0];
    expect(screen.getByTestId('supplier-list-first-line')).toHaveTextContent(
      `${share(allLate, all.delivered)} of deliveries arrived after the supplier's promised date. Most often late: ` +
        `${worst.supplier}, ${share(worst.lateC, worst.delivered)} after the date it promised, ` +
        `${share(worst.lateR, worst.delivered)} after the date we asked for.`,
    );
    expect(rowTexts()).toEqual([
      ...suppliers.map((r, i) => [
        String(i + 1),
        r.supplier,
        count(r.delivered),
        late(r.lateC, r.delivered),
        late(r.lateR, r.delivered),
        count(overdue(r.supplierId)),
      ]),
      [
        '',
        'All suppliers',
        count(all.delivered),
        `${late(allLate, all.delivered)}4 in 10 late`,
        late(all.delivered - all.onTimeVsRequested, all.delivered),
        count(overdue(null)),
      ],
    ]);
    // The supplier ranked last against the promised date has the most shipments past that date still on the way.
    expect(screen.getByTestId('supplier-overdue-SUP-0003')).toHaveTextContent(/^8$/);
    expect(screen.getByTestId('supplier-row-all-overdue')).toHaveTextContent(/^22$/);
    expect(screen.getByTestId('supplier-row-all-late-in-ten')).toHaveTextContent('4 in 10 late');
    expect(screen.getByTestId(`supplier-row-${suppliers[0].supplierId}`)).toHaveTextContent(
      'North Pole Confections',
    );
    // The All suppliers row of the drawing: 673 of 1,667 late against the promised date.
    expect(screen.getByTestId('supplier-row-all')).toHaveTextContent('673 (40.4%)');
    expect(all.delivered).toBe(s.denominator);
    expect(await axeViolations(dialog)).toEqual([]);
  });

  it('names the most often late with its one figure where the answer has no share against the date we asked for', () => {
    const list = F.suppliersList();
    const [first, ...rest] = list.rows;
    const none = { ...first.lateRequested, tenths: null };
    show(F.ready({ bySupplier: { ...list, rows: [{ ...first, lateRequested: none }, ...rest] } }));
    expect(screen.getByTestId('supplier-list-first-line')).toHaveTextContent(
      `${percent(list.all.lateCommitted)} of deliveries arrived after the supplier's promised date. Most often late: ` +
        `${first.supplierName}, ${percent(first.lateCommitted)}.`,
    );
    expect(S.allLateLine('12.5%', { name: 'A supplier', share: '30.0%', requested: null })).toBe(
      "12.5% of deliveries arrived after the supplier's promised date. Most often late: A supplier, 30.0%.",
    );
    expect(S.allLateLine('12.5%', null)).toBe(
      "12.5% of deliveries arrived after the supplier's promised date.",
    );
  });

  it('keeps the order the answer gives: the page ranks nothing', () => {
    const list = F.suppliersList();
    show(F.ready({ bySupplier: { ...list, rows: [...list.rows].reverse() } }));
    expect(rowTexts().map((r) => r[1])).toEqual([
      ...[...list.rows].reverse().map((r) => r.supplierName),
      'All suppliers',
    ]);
  });

  it('says what late and on time mean, and what is not counted', () => {
    show();
    const meanings = screen.getByTestId('supplier-list-meanings');
    expect([...meanings.querySelectorAll('dt')].map((d) => d.textContent)).toEqual([
      'Late against the promised date',
      'Late against the date we asked for',
      'On time',
      'Overdue, not yet delivered',
    ]);
    expect(meanings).toHaveTextContent(
      'delivered on that date or before it. A delivery on the day itself is on time.',
    );
    expect(meanings).toHaveTextContent(
      'on its way, not received yet, and past the date the supplier promised to deliver, on the planning date.',
    );
    expect(screen.getByTestId('supplier-list-foot')).toHaveTextContent(
      'The ranking counts delivered shipments only. Of the shipments still on the way, the last column counts ' +
        'those past the date the supplier promised. Each delivery is judged against the two dates on its own record.',
    );
  });

  it('counts the shipments still on the way when the answer carries the count', () => {
    show(F.ready({ bySupplier: { ...F.suppliersList(), inTransit: 110 } }));
    expect(screen.getByTestId('supplier-list-foot')).toHaveTextContent(
      'The ranking counts delivered shipments only. Of the 110 still on the way, the last column counts those past ' +
        'the date the supplier promised.',
    );
  });

  it('shows 0 for a supplier with no overdue shipment, and leaves the cell empty when the answer has no count', () => {
    const list = F.suppliersList();
    const [first, second, ...rest] = list.rows;
    const { overdueShipments: _dropped, ...withoutCount } = second;
    show(
      F.ready({ bySupplier: { ...list, rows: [{ ...first, overdueShipments: 0 }, withoutCount, ...rest] } }),
    );
    expect(screen.getByTestId(`supplier-overdue-${first.supplierId}`)).toHaveTextContent(/^0$/);
    expect(screen.getByTestId(`supplier-overdue-${second.supplierId}`)).toHaveTextContent(/^$/);
  });

  it('moves the focus to its heading when it opens, so a screen reader starts at its first line', async () => {
    show();
    await waitFor(() => expect(screen.getByTestId('supplier-list-heading')).toHaveFocus());
    expect(screen.getByTestId('supplier-list-heading')).toHaveTextContent(S.LATE_DELIVERIES_BY_SUPPLIER);
  });

  it('has one Close, at the top of its title bar, a target of at least 44 px that never shrinks', () => {
    show();
    const close = screen.getByRole('button', { name: S.CLOSE });
    expect(close).toBe(screen.getByTestId('supplier-list-close'));
    const heading = screen.getByTestId('supplier-list-heading');
    // In the title bar beside the heading, before the list's first line.
    expect(heading.closest('.sl-header')).toContainElement(close);
    expect(
      close.compareDocumentPosition(screen.getByTestId('supplier-list-first-line')) &
        Node.DOCUMENT_POSITION_FOLLOWING,
    ).toBeTruthy();
    const css = readFileSync(join(process.cwd(), 'src/panels/strip/strip.css'), 'utf8');
    const rule = /\.sl-header \.sl-close \{([^}]*)\}/.exec(css)![1];
    expect(rule).toContain('min-height: 44px;');
    expect(rule).toContain('min-width: 44px;');
    expect(rule).toContain('flex-shrink: 0;');
  });

  it('is as wide as its table on a wide screen: the sentences around it take its width and never widen it', () => {
    show();
    const content = screen.getByTestId('supplier-list-first-line').closest('.mantine-Modal-content')!;
    // The rule's frame is the dialog's inner frame, the window's parent.
    expect(content.parentElement).toHaveClass('sl-content');
    // The table's box is a direct child of the body; every other child is laid out to the window's width.
    expect(content.querySelector('.sl-body > .app-scroll')).toContainElement(
      screen.getByRole('table', { name: 'Late deliveries by supplier' }),
    );
    const css = readFileSync(join(process.cwd(), 'src/panels/strip/strip.css'), 'utf8').replace(/\s+/g, ' ');
    const rule = /:root \.sl-content > \.mantine-Modal-content \{([^}]*)\}/.exec(css)![1];
    expect(rule).toContain('width: fit-content;');
    expect(rule).toContain('min-width: min(1080px, calc(100vw - 32px));');
    expect(rule).toContain('max-width: calc(100vw - 32px);');
    expect(css).toContain('.sl-header, .sl-body > :not(.app-scroll), .sl-foot { contain: inline-size; }');
  });

  it('names where its figures come from in its last line: the shipments, and the two Business KPIs on the cube', () => {
    show();
    const line =
      "Contrast counts these figures from Supply Chain Orchestrator's supply shipment records. Supply Chain " +
      'Orchestrator scores the same two figures with two Business KPIs, ContrastSupplierOnTimeCommitted and ' +
      'ContrastSupplierOnTimeRequested, on its cube SupplyShipmentCube.';
    expect(screen.getByTestId('supplier-list-sources')).toHaveTextContent(line);
    // The same when the product's own figures are not on the page: the KPIs are named either way.
    cleanup();
    show(F.ready({ product: 'absent' }));
    expect(screen.queryByTestId('supplier-list-product')).toBeNull();
    expect(screen.getByTestId('supplier-list-sources')).toHaveTextContent(line);
  });

  it('closes on Close and on Escape', async () => {
    const user = userEvent.setup();
    const { onClose } = show();
    await user.click(screen.getByTestId('supplier-list-close'));
    await user.keyboard('{Escape}');
    expect(onClose).toHaveBeenCalledTimes(2);
  });
});

describe("Supply Chain Orchestrator's own figures", () => {
  const read = (n: number) => F.productRead(n, s.denominator);
  const promised = read(s.secondNumerator);

  it('names them as its Business KPIs, rounded up, with the time they were read', () => {
    show();
    expect(screen.getByTestId('supplier-list-product')).toHaveTextContent(
      "Supply Chain Orchestrator's own Business KPIs: 60% delivered by the promised date, 83% by the date we " +
        'asked. Read at 13:59 EST. Supply Chain Orchestrator shows whole percentages; Contrast shows one decimal.',
    );
  });

  it('says which one could not be read, and why, when only one was read', () => {
    const notPosted = { value: null, readAt: null, reason: 'not_posted' as const };
    show(F.ready({ product: { promised, asked: notPosted } }));
    expect(screen.getByTestId('supplier-list-product')).toHaveTextContent(
      "Supply Chain Orchestrator's own Business KPIs: 60% delivered by the promised date. Read at 13:59 EST. The " +
        'figure by the date we asked could not be read: the Business KPI is not set up in Supply Chain ' +
        'Orchestrator yet. Supply Chain Orchestrator shows whole percentages; Contrast shows one decimal.',
    );
  });

  it('says why when neither could be read, once for one reason and by figure for two', () => {
    const noAnswer = { value: null, readAt: null, reason: 'no_answer' as const };
    const error = { value: null, readAt: null, reason: 'product_error' as const };
    expect(S.productLine(noAnswer, noAnswer, F.TIME_ZONE)).toBe(
      "Supply Chain Orchestrator's own Business KPIs for the same two figures could not be read: Supply Chain " +
        'Orchestrator did not answer in time.',
    );
    show(F.ready({ product: { promised: noAnswer, asked: error } }));
    expect(screen.getByTestId('supplier-list-product')).toHaveTextContent(
      "Supply Chain Orchestrator's own Business KPIs for the same two figures could not be read: by the promised " +
        'date, Supply Chain Orchestrator did not answer in time; by the date we asked, Supply Chain Orchestrator ' +
        'answered with an error.',
    );
    const none = { value: null, readAt: null, reason: 'no_deliveries' as const };
    expect(S.productLine(none, none, F.TIME_ZONE)).toMatch(/there are no delivered shipments to count\.$/);
  });

  it('reads a reason it does not know as an error, never as "undefined"', () => {
    const unknown = { value: null, readAt: null, reason: 'rate_limited' as unknown as S.ProductReason };
    const line = S.productLine(unknown, unknown, F.TIME_ZONE);
    expect(line).not.toContain('undefined');
    expect(line).toBe(
      "Supply Chain Orchestrator's own Business KPIs for the same two figures could not be read: Supply Chain " +
        'Orchestrator answered with an error.',
    );
  });

  it('shows the later time when the two were read in different minutes', () => {
    const later = F.productRead(s.numerator, s.denominator, '2026-12-11T19:01:00Z');
    expect(S.productLine(promised, later, F.TIME_ZONE)).toContain('Read at 14:01 EST.');
  });

  it('is not drawn while the answer does not carry them', () => {
    show(F.ready({ product: 'absent' }));
    expect(screen.queryByTestId('supplier-list-product')).toBeNull();
  });
});

describe('the list before it can be shown', () => {
  it('says so when the answer has no list yet', () => {
    const { dialog } = show(F.ready({ bySupplier: null }));
    expect(within(dialog).getByTestId('supplier-list-not-built')).toHaveTextContent(S.SUPPLIERS_NOT_BUILT);
    expect(within(dialog).queryByRole('table')).toBeNull();
  });

  it('says when no supplier has a delivered shipment', () => {
    show(F.ready({ bySupplier: { ...F.suppliersList(), rows: [] } }));
    expect(screen.getByTestId('supplier-list-empty')).toHaveTextContent(S.NO_SUPPLIERS);
  });

  it('says it is loading', () => {
    show({ state: 'loading' });
    expect(screen.getByRole('status')).toHaveTextContent("Loading the suppliers' deliveries");
  });

  it('offers Try again when the board could not be read', async () => {
    const user = userEvent.setup();
    const { onRetry } = show({ state: 'error', message: 'The server could not answer.' });
    expect(screen.getByRole('alert')).toHaveTextContent('The server could not answer.');
    await user.click(screen.getByRole('button', { name: 'Try again' }));
    expect(onRetry).toHaveBeenCalledTimes(1);
  });
});

describe('the supplier list on a phone', () => {
  it('puts the share late against the promised date straight after the supplier, in the head and in every row', () => {
    show();
    const wide = rowTexts();
    cleanup();
    const real = window.matchMedia;
    const media = vi.spyOn(window, 'matchMedia').mockImplementation((query: string) => ({
      ...real(query),
      matches: query === '(max-width: 36em)',
      media: query,
    }));
    try {
      const { dialog } = show();
      expect(
        within(dialog)
          .getAllByRole('columnheader')
          .map((h) => h.textContent),
      ).toEqual([
        'Rank',
        'Supplier',
        'Late against the promised date',
        'Delivered',
        'Late against the date we asked for',
        'Overdue, not yet delivered',
      ]);
      // The same cells, the late share moved before the count delivered.
      expect(rowTexts()).toEqual(wide.map((r) => [r[0], r[1], r[3], r[2], r[4], r[5]]));
    } finally {
      media.mockRestore();
    }
  });
});

describe('the supplier list as blocks on a phone', () => {
  it("names every figure of every row by its column, for the named lines a phone draws, and leaves the supplier's name unnamed", () => {
    const { dialog } = show();
    const heads = within(dialog)
      .getAllByRole('columnheader')
      .map((h) => h.textContent);
    const rows = within(screen.getByRole('table', { name: 'Late deliveries by supplier' }))
      .getAllByRole('row')
      .slice(1);
    expect(rows.length).toBeGreaterThan(1);
    for (const row of rows) {
      const cells = [...row.querySelectorAll('td')];
      expect(cells.map((td) => td.getAttribute('data-label'))).toEqual(
        heads.map((h, i) => (i === 1 ? null : h)),
      );
    }
  });

  it('is never wider than the phone: on a phone the table asks for no width of its own', () => {
    const minWidth = (dialog: HTMLElement) =>
      dialog
        .querySelector<HTMLElement>('[style*="--table-min-width"]')
        ?.style.getPropertyValue('--table-min-width') ?? '';
    // Wider than a phone it asks for the width of its six columns.
    expect(minWidth(show().dialog)).toMatch(/[1-9]/);
    cleanup();
    const real = window.matchMedia;
    const media = vi.spyOn(window, 'matchMedia').mockImplementation((query: string) => ({
      ...real(query),
      matches: query === '(max-width: 36em)',
      media: query,
    }));
    try {
      expect(minWidth(show().dialog)).not.toMatch(/[1-9]/);
    } finally {
      media.mockRestore();
    }
  });
});

describe("the supplier list's blocks in its stylesheet", () => {
  const sheet = readFileSync(join(process.cwd(), 'src', 'panels/strip/strip.css'), 'utf8').replace(
    /\s+/g,
    ' ',
  );
  const at = sheet.lastIndexOf('@media (max-width: 36em) {');

  it("draws each supplier as a block only at a phone's width, each figure named before it", () => {
    const phone = sheet.slice(at);
    expect(phone).toContain('.sl-table tbody tr { display: grid;');
    expect(phone).toContain('.sl-table tbody td[data-label]::before { content: attr(data-label);');
    // The column names stay for a screen reader, out of sight.
    expect(phone).toContain('.sl-table thead { position: absolute;');
    // None of these rules is written outside the phone's width.
    expect(sheet.slice(0, at)).not.toContain('td[data-label]::before');
  });
});

describe("the supplier list's columns", () => {
  it("sets every figure column's heading over its figures: single figures centred, the late counts and bars together", () => {
    show();
    const table = screen.getByRole('table', { name: 'Late deliveries by supplier' });
    const heads = [...table.querySelectorAll('thead th')];
    for (const tr of [...table.querySelectorAll('tbody tr')]) {
      // Each cell carries its heading's own class, so a heading and its column's figures share one alignment.
      [...tr.querySelectorAll('td')].forEach((td, i) => {
        expect(td.classList.contains('sl-num'), `${heads[i].textContent}: centred alike`).toBe(
          heads[i].classList.contains('sl-num'),
        );
        expect(td.classList.contains('sl-fig'), `${heads[i].textContent}: started alike`).toBe(
          heads[i].classList.contains('sl-fig'),
        );
      });
    }
    expect(heads.filter((h) => h.classList.contains('sl-num')).map((h) => h.textContent)).toEqual([
      'Rank',
      'Delivered',
      'Overdue, not yet delivered',
    ]);
    const sheet = readFileSync(join(process.cwd(), 'src', 'panels/strip/strip.css'), 'utf8').replace(
      /\s+/g,
      ' ',
    );
    expect(sheet).toContain('.sl-table .sl-num { text-align: center;');
    expect(sheet).toContain('.sl-table .sl-fig { text-align: start; }');
  });
});

describe("a supplier's record", () => {
  const list = F.suppliersList();
  const row = list.rows[0];
  const id = row.supplierId!;
  // An answer in the API's own shape, with exactly as many shipments of each kind as the row counts.
  const shipment = (n: number, late: { asked: number; promised: number } | null) => ({
    shipmentId: `${String(n).padStart(8, '0')}-0000-4000-8000-000000000000`,
    lines: [{ partId: 'PART004', partName: 'Gingerbread Cookies (10 ct)', quantity: 10 + n }],
    requested: '2026-12-05',
    committed: '2026-12-04',
    delivered: late ? '2026-12-03' : null,
    daysLateRequested: late ? late.asked : null,
    daysLateCommitted: late ? late.promised : null,
    daysOverdue: late ? null : 7,
  });
  const deliveries = Array.from({ length: row.delivered }, (_, i) =>
    shipment(i + 100, {
      promised: i < row.lateCommitted.numerator ? 1 + (i % 3) : 0,
      asked: i < row.lateRequested.numerator ? 1 : 0,
    }),
  );
  const overdue = Array.from({ length: row.overdueShipments ?? 0 }, (_, i) => shipment(i + 1, null));
  const answer = {
    context: {
      workspaceId: 'base',
      kind: 'base',
      scenario: 'friday',
      state: 'active',
      generation: 1,
      revision: 0,
      planId: 'pl-1-1',
      planRevision: 1,
      planningDate: '2026-12-11',
      rulesHash: 'a'.repeat(64),
      snapshotId: 'crunchco-2026-12-11',
      readOnly: false,
      expiresAt: null,
    },
    supplier: row,
    overdue,
    deliveries,
    deliveriesTotal: deliveries.length,
    rule: 'same_day_on_time',
  };

  function stub(status = 200) {
    const asked: string[] = [];
    vi.stubGlobal('fetch', async (input: RequestInfo | URL) => {
      asked.push(String(input));
      return new Response(
        JSON.stringify(
          status === 200
            ? answer
            : {
                code: 'not_found',
                message: "No supplier with this id in the current plan's list of late deliveries.",
                correlationId: 'c-1',
              },
        ),
        {
          status,
          headers: { 'Content-Type': 'application/json' },
        },
      );
    });
    return asked;
  }

  function showRecord() {
    const client = new QueryClient({ defaultOptions: { queries: { retry: false } } });
    const onClose = vi.fn();
    renderUi(
      <QueryClientProvider client={client}>
        <SupplierList opened onClose={onClose} board={F.ready()} timeZone={F.TIME_ZONE} onRetry={vi.fn()} />
      </QueryClientProvider>,
    );
    return { onClose, dialog: screen.getByRole('dialog', { name: 'Late deliveries by supplier' }) };
  }

  it("opens from the supplier's name, a button named for what it opens, and its totals are the row's", async () => {
    const asked = stub();
    const user = userEvent.setup();
    const { dialog } = showRecord();
    const open = within(dialog).getByRole('button', { name: `${row.supplierName}: its deliveries` });
    expect(open).toHaveTextContent(row.supplierName);
    // The All suppliers row is no supplier: it opens nothing.
    expect(within(screen.getByTestId('supplier-row-all')).queryByRole('button')).toBeNull();
    await user.click(open);
    await screen.findByTestId('supplier-record-deliveries-table');
    expect(asked.some((u) => u.endsWith(`/suppliers/${id}/deliveries`))).toBe(true);
    expect(screen.getByTestId('supplier-record-heading')).toHaveTextContent(row.supplierName);
    expect(screen.getByTestId('supplier-record-heading')).toHaveFocus();
    expect(screen.getByTestId('supplier-record-delivered')).toHaveTextContent(count(row.delivered));
    expect(screen.getByTestId('supplier-record-late-promised')).toHaveTextContent(
      `${count(row.lateCommitted.numerator)} (${percent(row.lateCommitted)})`,
    );
    expect(screen.getByTestId('supplier-record-late-asked')).toHaveTextContent(
      `${count(row.lateRequested.numerator)} (${percent(row.lateRequested)})`,
    );
    expect(screen.getByTestId('supplier-record-overdue')).toHaveTextContent(count(row.overdueShipments!));
    // The record's rows add up to the row pressed.
    const delivered = within(screen.getByTestId('supplier-record-deliveries-table'))
      .getAllByRole('row')
      .slice(1);
    expect(delivered).toHaveLength(row.delivered);
    const lateBy = (label: string) =>
      delivered.filter(
        (r) => r.querySelector(`td[data-label="${label}"]`)?.getAttribute('data-late') === 'true',
      ).length;
    expect(lateBy('Against the promised date')).toBe(row.lateCommitted.numerator);
    expect(lateBy('Against the date we asked for')).toBe(row.lateRequested.numerator);
    const late = within(screen.getByTestId('supplier-record-overdue-table')).getAllByRole('row').slice(1);
    expect(late).toHaveLength(row.overdueShipments!);
    expect(late[0]).toHaveTextContent('7 days');
    expect(delivered[0]).toHaveTextContent('00000100');
    expect(delivered[0]).toHaveTextContent('110 × Gingerbread Cookies (10 ct)');
    expect(delivered[0]).toHaveTextContent('1 day late');
    expect(delivered[delivered.length - 1]).toHaveTextContent(/on time.*on time/);
    expect(screen.getByTestId('supplier-record-foot')).toHaveTextContent(
      'a delivery on the day itself on time.',
    );
    expect(await axeViolations(dialog)).toEqual([]);
    vi.unstubAllGlobals();
  });

  it('goes back to the ranking with the focus on the name that opened it, and Escape closes the window', async () => {
    stub();
    const user = userEvent.setup();
    const { onClose } = showRecord();
    await user.click(screen.getByTestId(`supplier-open-${id}`));
    await screen.findByTestId('supplier-record-deliveries-table');
    expect(screen.queryByTestId('supplier-list-foot')).toBeNull();
    await user.click(screen.getByTestId('supplier-record-back'));
    expect(screen.queryByTestId('supplier-record')).toBeNull();
    expect(screen.getByTestId(`supplier-open-${id}`)).toHaveFocus();
    await user.keyboard('{Enter}');
    await screen.findByTestId('supplier-record-heading');
    await user.keyboard('{Escape}');
    expect(onClose).toHaveBeenCalledTimes(1);
    vi.unstubAllGlobals();
  });

  it('says why when the record could not be read, and offers to read it again', async () => {
    stub(404);
    const user = userEvent.setup();
    showRecord();
    await user.click(screen.getByTestId(`supplier-open-${id}`));
    const alert = await screen.findByRole('alert');
    expect(alert).toHaveTextContent("The supplier's shipments could not be read: ");
    expect(within(alert).getByRole('button', { name: 'Try again' })).toBeVisible();
    vi.unstubAllGlobals();
  });

  it('words each delivery against its date, and says how many are listed when the answer holds fewer', () => {
    expect(S.againstDate(0)).toBe('on time');
    expect(S.againstDate(1)).toBe('1 day late');
    expect(S.againstDate(12)).toBe('12 days late');
    expect(S.daysOverdue(1)).toBe('1 day');
    expect(S.carriedLine(1200, 'PART099', null)).toBe('1,200 × PART099');
    expect(S.recordFoot(400, 412)).toMatch(/The newest 400 of 412 deliveries are listed\.$/);
    expect(S.recordFoot(304, 304)).not.toMatch(/listed/);
  });
});
