import { QueryClientProvider } from '@tanstack/react-query';
import { screen, waitFor, within } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { afterEach, describe, expect, it, vi } from 'vitest';
import { createWorkspace, getBoard, getShortage } from '@/api/client';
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
import { SCO_HEAD_ID } from './scoJump';
import * as SW from './scoWords';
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
      // The late row's cost is the heaviest figure, in the short state's colour, and "Why this order?" stands under it.
      const lost = within(screen.getByTestId('result-lost'));
      const figure = screen.getByTestId('result-lost').querySelector('.cmp-fig')!;
      expect(figure).toHaveAttribute('data-state', 'short');
      expect(figure).toHaveClass('cmp-lost');
      const button = lost.getByRole('button', {
        name: O.whyThisOrderName(
          late.whatItFrees.ordersLost!,
          late.whatItFrees.lostOrders!.orders[0].customerName,
        ),
      });
      expect(button).toHaveTextContent(O.WHY_THIS_ORDER);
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
    expect(within(rows[0]).getByRole('button', { name: /^Why this order\?/ })).toBeInTheDocument();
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

  /** The view once the decision named is in force, its action outstanding. */
  const decided = (optionId: string) => (d: ShortageDetail) => {
    d.shortage.state = 'action_outstanding';
    d.shortage.decisionIssue!.state = 'decided';
    d.shortage.actionOutstanding = {
      optionId,
      decidedAt: '2026-12-11T22:24:00Z',
      sentence: optionId,
    } as ShortageDetail['shortage']['actionOutstanding'];
  };

  it("keeps both deliveries after a decision for the late shipment, the rules' pick first and the decision marked", async () => {
    const { detail, container } = await show(decided('chase_supplier'));
    const pick = leadOf({ ...detail, shortage: { ...detail.shortage, actionOutstanding: null } })!.ship!;
    expect(pick.shipmentId).not.toBe(LATE);
    const table = screen.getByRole('table', { name: M.CMP_CAPTION });
    const rows = within(table).getAllByRole('row').slice(2);
    expect(rows).toHaveLength(2);
    expect(rows[0]).toBe(screen.getByTestId('result-lead'));
    expect(rows[1]).toBe(screen.getByTestId('result-shown'));
    expect(rowOf(rows[0]).name).toMatch(new RegExp(`^Today's ${count(qtyOf(detail, pick))} `));
    expect(rowOf(rows[0]).sub).toMatch(/ · recommended by the rules$/);
    expect(rowOf(rows[1]).sub).toMatch(/ · your decision$/);
    // The mark at the side goes with the decision in force.
    expect(rows[0]).not.toHaveClass('cmp-lead');
    expect(rows[1]).toHaveClass('cmp-lead');
    expect(screen.getByTestId('shortage-result')).toHaveClass('cmp-two');
    expect(within(rows[1]).getByRole('button', { name: /^Why this order\?/ })).toBeInTheDocument();
    expect(await axeViolations(container)).toEqual([]);
  });

  it("keeps both deliveries after a decision that names no shipment, the rules' pick first and marked", async () => {
    const { detail } = await show(decided('hold_review'));
    const hold = detail.shortage.decisionIssue!.options.find((o) => o.optionId === 'hold_review')!;
    expect(hold.shipmentId ?? null).toBeNull();
    const rows = within(screen.getByRole('table', { name: M.CMP_CAPTION }))
      .getAllByRole('row')
      .slice(2);
    expect(rows).toHaveLength(2);
    expect(rows[0]).toBe(screen.getByTestId('result-lead'));
    expect(rowOf(rows[0]).sub).toMatch(/ · recommended by the rules$/);
    expect(rowOf(rows[1]).sub).not.toMatch(/ · /);
    expect(rows[0]).toHaveClass('cmp-lead');
    expect(rows[1]).not.toHaveClass('cmp-lead');
  });
});

describe('the link down to Would Supply Chain Orchestrator agree?', () => {
  /** The view with the run in Supply Chain Orchestrator on (the mock's runs) or off, the workspace's context read. */
  async function withRun(on: boolean) {
    const { calls } = mockApi(on ? { scoRuns: { stepMs: 10 } } : {});
    const detail = await getShortage(EPISODE);
    const board = (await getBoard()) as BoardResponse;
    const client = createQueryClient();
    client.setQueryData(keys.start, await createWorkspace());
    client.setQueryData(keys.board('due_now'), { pages: [board], pageParams: [null] });
    const user = userEvent.setup();
    renderUi(
      <QueryClientProvider client={client}>
        <FixBlock detail={detail} worklistUrl={null} timeZone="Europe/London" />
      </QueryClientProvider>,
    );
    await screen.findByTestId('shortage-result', {}, WAIT);
    return { user, calls };
  }

  it("ends the line under the table and moves the focus to the run's button", async () => {
    const { user } = await withRun(true);
    const link = await screen.findByTestId('sco-jump', {}, WAIT);
    // In the line that says what the figures assume, so the table gains no line of its own.
    expect(screen.getByTestId('result-basis')).toContainElement(link);
    expect(link).toHaveTextContent(SW.JUMP);
    expect(link).toHaveAccessibleName(SW.jumpName(true));
    expect(link.tagName).toBe('BUTTON');
    const start = await screen.findByTestId('sco-start', {}, WAIT);
    expect(document.getElementById(SCO_HEAD_ID)).toHaveTextContent(SW.LEAD);
    link.focus();
    await user.keyboard('{Enter}');
    expect(start).toHaveFocus();
  });

  it('moves the focus to the heading where the run has no button to press', async () => {
    const { user } = await withRun(true);
    await user.click(await screen.findByTestId('sco-start', {}, WAIT));
    // After the press the button goes and the run is under way.
    await waitFor(() => expect(screen.queryByTestId('sco-start')).toBeNull(), WAIT);
    await user.click(screen.getByTestId('sco-jump'));
    expect(document.getElementById(SCO_HEAD_ID)).toHaveFocus();
  });

  it('is not drawn where the run in Supply Chain Orchestrator is off', async () => {
    const { calls } = await withRun(false);
    await waitFor(() =>
      expect(calls.some((r) => new URL(r.url).pathname.endsWith('/sco-runs/latest'))).toBe(true),
    );
    expect(screen.queryByTestId('sco-run')).toBeNull();
    expect(screen.queryByTestId('sco-jump')).toBeNull();
  });
});
