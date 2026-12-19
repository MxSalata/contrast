import { QueryClientProvider } from '@tanstack/react-query';
import { screen, within } from '@testing-library/react';
import { afterEach, describe, expect, it, vi } from 'vitest';
import { getBoard, getShortage } from '@/api/client';
import { count, unitsName } from '@/api/format';
import { createQueryClient, keys } from '@/api/hooks';
import type { BoardResponse, InboundView, ShortageDetail, ShortagePacks } from '@/api/types';
import { mockApi } from '@/devmock/testing';
import { axeViolations } from '@/test/a11y';
import { renderUi } from '@/test/render';
import * as M from './compareWords';
import { FixBlock } from './FixBlock';
import { gainedDueNowOf, inboundStatusInSentence } from './inbound';
import { controlShipment } from './packsWords';
import { leadOf } from './proposal';
import * as O from './showOneWords';
import counted from './packs-counts.json';

const EPISODE = 'se-1-PART001-1';
/** The late shipment, 440 packs of candy canes from Cocoa Ridge Chocolatiers. */
const LATE = 'd9882c88-e199-4d8b-a7c6-42243814230c';
const WAIT = { timeout: 5_000 };

afterEach(() => {
  vi.unstubAllGlobals();
  localStorage.clear();
});

/** What a real start answered for the late shipment under CONTRAST_SHELF_LIFE_LAST_DAY=counts. */
const other = counted as unknown as { packs: ShortagePacks['packs']; at: ShortagePacks['at'][] };

/** The late shipment's effect as the other reading of the 21st day gives it, from that reading's answer at 440. */
function underCounts(detail: ShortageDetail) {
  const ship = detail.evidence.inbound.find((s) => s.shipmentId === LATE)!;
  const at = other.at.find((a) => a.quantity === other.packs.fullQuantity)!;
  ship.whatItFrees = {
    ...ship.whatItFrees,
    ordersGained: at.ordersGained,
    gainedDueNow: at.gainedDueNow,
    ordersLost: at.ordersLost,
    netOrders: at.netOrders,
    lostByPart: at.lostByPart,
    lostOrders: {
      total: at.lost.total,
      more: at.lost.more,
      orders: at.lost.orders.map((o) => ({
        orderId: o.orderId,
        position: o.position,
        customerName: o.customerName,
        committedShipDate: o.committedShipDate,
        dueGroup: o.dueGroup,
        remainingBaskets: o.remainingBaskets,
        shortOf: o.shortOf.map((p) => ({ partId: p.partId, partName: p.partName })),
      })),
    },
  };
}

async function show(change?: (detail: ShortageDetail) => void) {
  mockApi();
  const detail = await getShortage(EPISODE);
  const board = (await getBoard()) as BoardResponse;
  change?.(detail);
  const client = createQueryClient();
  client.setQueryData(keys.board('due_now'), { pages: [board], pageParams: [null] });
  const view = renderUi(
    <QueryClientProvider client={client}>
      <FixBlock detail={detail} worklistUrl={null} timeZone="Europe/London" />
    </QueryClientProvider>,
  );
  await screen.findByTestId('shortage-result', {}, WAIT);
  return { ...view, detail, board };
}

const qtyOf = (d: ShortageDetail, s: InboundView) =>
  s.lines.filter((l) => l.partId === d.shortage.partId).reduce((n, l) => n + l.quantity, 0);
const signed = (n: number) => (n > 0 ? `+${count(n)}` : n < 0 ? `-${count(-n)}` : '0');

/** A row's cells as a reader of the table meets them: its header's two lines, then each figure's words. */
function rowOf(row: HTMLElement) {
  const header = within(row).getByRole('rowheader');
  return {
    name: header.querySelector('.cmp-name-main')!.textContent,
    sub: header.querySelector('.cmp-name-sub')!.textContent,
    cells: within(row)
      .getAllByRole('cell')
      .map((c) => c.querySelector('.cmp-fig')?.textContent ?? ''),
  };
}

describe('the deliveries compared in one table', () => {
  for (const [reading, change] of [
    ['the default reading of the 21st day', undefined],
    ['the other reading of the 21st day', underCounts],
  ] as const) {
    it(`gives each delivery one row, the rules' pick first, every figure from the answer, under ${reading}`, async () => {
      const { detail, board, container } = await show(change);
      const table = screen.getByRole('table', { name: M.CMP_CAPTION });
      expect(screen.getAllByRole('table')).toHaveLength(1);
      expect(screen.getByTestId('compare-table')).toBe(table);
      // The heads: "All dates" over the last three columns, then one head per column.
      const heads = within(table).getAllByRole('columnheader');
      expect(heads.map((h) => h.textContent)).toEqual([
        'All dates',
        'Delivery',
        'Due now, ready',
        'Become ready',
        'Become short',
        'Net',
      ]);
      expect(heads[0]).toHaveAttribute('scope', 'colgroup');
      expect(heads[0]).toHaveAttribute('colspan', '3');
      for (const h of heads.slice(1)) expect(h).toHaveAttribute('scope', 'col');

      const lead = leadOf(detail)!;
      const pick = lead.ship!;
      const late = detail.evidence.inbound.find((s) => s.shipmentId === LATE)!;
      expect(pick.shipmentId).not.toBe(LATE);
      const rows = within(table).getAllByRole('row').slice(2);
      expect(rows).toHaveLength(2);
      expect(rows[0]).toBe(screen.getByTestId('result-lead'));
      expect(rows[1]).toBe(screen.getByTestId('result-shown'));
      const unit = unitsName(detail.shortage.partName);
      const name = (s: InboundView) => {
        const n = controlShipment(detail, s);
        return `${n.charAt(0).toUpperCase()}${n.slice(1)} ${unit}`;
      };
      const readyNow = board.summary.dueNow.ready.orders;
      for (const [row, ship, tag] of [
        [rows[0], pick, ' · recommended by the rules'],
        [rows[1], late, ''],
      ] as const) {
        const e = ship.whatItFrees;
        const r = rowOf(row);
        expect(r.name).toBe(name(ship));
        expect(r.sub).toBe(
          `${ship.supplierName}, ${inboundStatusInSentence(ship, detail.context.planningDate)}${tag}`,
        );
        const lostDueNow = (e.lostOrders?.orders ?? []).filter(
          (o) => o.dueGroup === 'overdue' || o.dueGroup === 'today',
        ).length;
        const after = readyNow + gainedDueNowOf(ship)! - lostDueNow;
        // A reader of words hears the due now cell as two counts.
        expect(within(row).getAllByRole('cell')[0]).toHaveTextContent(
          `${count(readyNow)} now, ${count(after)} after the receipt`,
        );
        expect(r.cells).toEqual([
          `${count(readyNow)}${count(after)}`,
          `+${count(e.ordersGained!)}`,
          e.ordersLost === 0 ? 'none' : count(e.ordersLost!),
          signed(e.ordersGained! - e.ordersLost!),
        ]);
      }
      // The rules' own shipment is named as the packs control names it, and the late one after it.
      expect(rowOf(rows[0]).name).toBe(`Today's ${count(qtyOf(detail, pick))} packs`);
      expect(rowOf(rows[1]).name).toBe(`The late ${count(qtyOf(detail, late))} packs`);
      // The late row's cost is the heaviest figure, in the short state's colour, and "Show me one" stands under it.
      const lost = within(screen.getByTestId('result-lost'));
      const figure = screen.getByTestId('result-lost').querySelector('.cmp-fig')!;
      expect(figure).toHaveAttribute('data-state', 'short');
      expect(figure).toHaveClass('cmp-lost');
      const button = lost.getByRole('button', { name: O.showMeOneName(late.whatItFrees.ordersLost!) });
      expect(button).toHaveTextContent(O.SHOW_ME_ONE);
      expect(button).toHaveAttribute('aria-expanded', 'false');
      expect(figure.compareDocumentPosition(button) & Node.DOCUMENT_POSITION_FOLLOWING).toBeTruthy();
      // The rules' own makes none short: no button, no warning.
      expect(within(screen.getByTestId('lead-lost')).queryByRole('button')).toBeNull();
      expect(screen.getByTestId('lead-lost').querySelector('[data-state="short"]')).toBeNull();
      // The orders made ready carry the ready state.
      expect(screen.getByTestId('result-gained').querySelector('.cmp-fig')).toHaveAttribute(
        'data-state',
        'ready',
      );
      // The table's box is no scroll area while the table fits.
      expect(table.parentElement).not.toHaveAttribute('tabindex');
      expect(table.parentElement).not.toHaveAttribute('role');
      expect(await axeViolations(container)).toEqual([]);
    });
  }

  it('gives one row where the rules lead with the shipment picked in the picture, with its own line under it', async () => {
    const { detail } = await show((d) => {
      d.evidence.rulesPick = 'chase_supplier';
    });
    const late = detail.evidence.inbound.find((s) => s.shipmentId === LATE)!;
    const table = screen.getByRole('table', { name: M.CMP_CAPTION });
    const rows = within(table).getAllByRole('row').slice(2);
    expect(rows).toHaveLength(1);
    expect(screen.queryByTestId('result-lead')).toBeNull();
    expect(rowOf(rows[0]).sub).toMatch(/ · recommended by the rules$/);
    expect(within(rows[0]).getByRole('button', { name: /^Show me one/ })).toBeInTheDocument();
    expect(screen.getByTestId('result-basis')).toHaveTextContent(
      `If the ${count(qtyOf(detail, late))} packs of candy canes from ${late.supplierName} are received`,
    );
  });

  it('marks the decided shipment as the decision, not the recommendation', async () => {
    await show((d) => {
      d.shortage.state = 'action_outstanding';
      d.shortage.decisionIssue!.state = 'decided';
      d.shortage.actionOutstanding = {
        optionId: 'ask_dock',
        decidedAt: '2026-12-11T22:24:00Z',
        sentence: 'ask the dock',
      } as ShortageDetail['shortage']['actionOutstanding'];
    });
    const lead = screen.getByTestId('result-lead-caption');
    expect(lead.querySelector('.cmp-name-sub')).toHaveTextContent(/ · your decision$/);
    expect(
      screen.getByTestId('result-shown-caption').querySelector('.cmp-name-sub')!.textContent,
    ).not.toMatch(/ · /);
  });
});
