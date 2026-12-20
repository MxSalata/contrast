import { MantineProvider } from '@mantine/core';
import { QueryClientProvider } from '@tanstack/react-query';
import { render, screen, waitFor, within } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { readFileSync } from 'node:fs';
import { join } from 'node:path';
import { afterEach, describe, expect, it, vi } from 'vitest';
import { getBoard, getOrderEvidence, getShortage } from '@/api/client';
import { cellDate, count, percent, sentenceDate, shortPartName } from '@/api/format';
import { createQueryClient, keys } from '@/api/hooks';
import type { OrderEvidence } from '@/api/types';
import * as W from '@/api/words';
import { mockApi } from '@/devmock/testing';
import { theme } from '@/kit/theme';
import { axeViolations } from '@/test/a11y';
import extrasText from '../../../../tests/reference/extras.json?raw';
import { inboundStatusInSentence } from '@/panels/shortage/inbound';
import { EvidencePanel, type EvidencePanelProps } from './index';
import * as E from './words';

// What the reference holds after the release of every ready order due now, read by key.
const extras = JSON.parse(extrasText) as {
  demonstrationOrder: {
    afterReleaseOfDueNow: {
      blockers: { part: string; cause: string; needed: number; availableAtTurn: number; shortfall: number }[];
    };
  };
  afterReleaseOfDueNow: { reservedUnitsByPart: Record<string, number> };
};

afterEach(() => vi.unstubAllGlobals());

const LAKEVIEW = 'ee05a91c-f442-4a86-847b-0d0cd7c277d9';

/** The board's figures, from GET /board as the board panel reads them. */
async function boardFigures() {
  const b = await getBoard({ tab: 'due_now' });
  return { planId: b.context.planId, openOrders: b.summary.openOrders, runOut: b.runOut };
}

function show(props: Partial<EvidencePanelProps> & Pick<EvidencePanelProps, 'orderId' | 'board'>) {
  const onView = vi.fn();
  const onPlanMismatch = vi.fn();
  const client = createQueryClient();
  const all: EvidencePanelProps = { view: { kind: 'evidence' }, onView, onPlanMismatch, ...props };
  const view = render(
    <MantineProvider theme={theme}>
      <QueryClientProvider client={client}>
        <EvidencePanel {...all} />
      </QueryClientProvider>
    </MantineProvider>,
  );
  const rerender = (next: Partial<EvidencePanelProps>) =>
    view.rerender(
      <MantineProvider theme={theme}>
        <QueryClientProvider client={client}>
          <EvidencePanel {...all} {...next} />
        </QueryClientProvider>
      </MantineProvider>,
    );
  return { ...view, onView, onPlanMismatch, rerender };
}

const panel = () => screen.getByTestId('evidence-panel');
const heading = () => screen.getByTestId('evidence-heading');

/** Every fact id the answer of GET /orders/{orderId}/evidence holds, with those the page derives by type and key. */
function factIdsOf(ev: OrderEvidence): Set<string> {
  const ids = new Set<string>([ev.order.factId, ...ev.rulesInForce.factIds]);
  for (const l of ev.lines) ids.add(l.factId);
  for (const p of ev.parts) {
    ids.add(p.factId);
    for (const l of p.lots) {
      ids.add(`lot:${l.lotId}`);
      ids.add(`skip:${ev.order.orderId}/${l.lotId}`);
    }
  }
  for (const k of ev.picks) ids.add(`lot:${k.lotId}`);
  for (const s of ev.inbound) {
    ids.add(s.factId);
    ids.add(`effect:${s.shipmentId}`);
    ids.add(`supplier:${s.supplierId}/committed`);
    ids.add(`supplier:${s.supplierId}/requested`);
  }
  return ids;
}

describe("the evidence panel on Lakeview Supermarket's order", () => {
  it("holds AC-19's Expected: lines, needs, the canes' figures and lots, ten shipments, the supplier and the shortage", async () => {
    const { api } = mockApi();
    const board = await boardFigures();
    const user = userEvent.setup();
    const ref = api.reference;
    const demo = ref.demonstration;
    const s = show({ orderId: LAKEVIEW, board });
    await waitFor(() => expect(heading()).toHaveTextContent(E.WHY_NOT));
    expect(await screen.findByTestId('evidence-first-line')).toBeInTheDocument();

    // Lines 10 and 20, one basket each.
    const lines = within(panel()).getByRole('list', { name: 'Basket lines' });
    expect(
      within(lines)
        .getAllByRole('listitem')
        .map((li) => li.textContent),
    ).toEqual(demo.lines.map((l) => `${l.productName} ×${l.remaining} (line ${l.lineNumber})`));
    // Its nine needs, with what is available at its turn.
    expect(demo.parts).toHaveLength(9);
    for (const p of demo.parts) {
      const row = screen.getByTestId(`part-${p.part}`);
      const cells = within(row).getAllByRole('cell');
      expect(cells[0]).toHaveTextContent(count(p.needed));
      expect(cells[1]).toHaveTextContent(count(p.availableAtTurn));
    }
    const canes = demo.parts.find((p) => p.part === ref.caneRunOut.partId)!;
    const blocker = ref.orders.find((o) => o.id === LAKEVIEW)!.blockers.find((b) => b.part === canes.part)!;
    expect(within(screen.getByTestId(`part-${canes.part}`)).getAllByRole('cell')[2]).toHaveTextContent(
      `Short ${blocker.shortfall}`,
    );

    // The first line before a release, every figure from the answers.
    const canesName = ref.parts.find((p) => p.part === canes.part)!.name;
    expect(canes.availableAtTurn).toBe(0);
    expect(screen.getByTestId('evidence-first-line')).toHaveTextContent(
      `Needs ${canes.needed} packs of ${shortPartName(canesName, false)}, and none are left at position ${
        ref.orders.find((o) => o.id === LAKEVIEW)!.position
      }: earlier orders took all ${canes.eligibleFreeAtStart} usable packs by position ${ref.caneRunOut.runOutPosition}.`,
    );
    expect(screen.getByTestId('order-fact-boundary')).toHaveTextContent(
      cellDate(ref.orders.find((o) => o.id === LAKEVIEW)!.expiryBoundary),
    );

    // The ten cane shipments, each expected and not stock, each with its effect, gain and cost together.
    const inbound = within(screen.getByTestId('evidence-inbound')).getAllByRole('listitem');
    expect(inbound).toHaveLength(demo.inboundForBlockers.length);
    for (const item of inbound) {
      expect(item).toHaveTextContent(W.EXPECTED_NOT_STOCK);
      const id = item.getAttribute('data-testid')!.replace('shipment-', '');
      const e = ref.effects.find((x) => x.shipmentId === id)!;
      const text = within(item).getByTestId(`effect-${id}`).textContent!;
      expect(text).toContain(`${count(e.ordersGained)} more orders ready if the `);
      expect(text).toContain(`${count(e.ordersLost)} ${e.ordersLost === 1 ? 'other' : 'others'} short`);
      expect(text).toContain(`, net ${count(e.netOrders)} orders`);
      expect(text).toContain(`${count(e.netBaskets)} baskets`);
    }
    // d9882c88: 440 canes, past its promised date of 9 Dec, whose cost is named: the orders it leaves short of gingerbread.
    const first = ref.inbound.find((x) => x.shipment.startsWith('d9882c88'))!;
    const firstCost = ref.effects.find((x) => x.shipmentId === first.shipment)!;
    expect(screen.getByTestId(`effect-${first.shipment}`)).toHaveTextContent(
      `${count(firstCost.ordersLost)} others short of gingerbread cookies, net`,
    );
    const firstQty = first.lines.find((l) => l.part === canes.part)!.qty;
    expect(screen.getByTestId(`shipment-status-${first.shipment}`)).toHaveTextContent(
      W.INBOUND_STATUS.pastCommitted,
    );
    expect(screen.getByTestId(`effect-${first.shipment}`)).toHaveTextContent(
      `if the ${first.supplier} shipment is received: ${count(firstQty)} packs of candy canes, promised ${sentenceDate(
        first.committed,
        ref.planningDate,
      )}`,
    );

    // Cocoa Ridge Chocolatiers: 247 of 276 (89.5%) against requested, 185 of 276 (67.0%) against committed.
    const sup = ref.suppliers.find((x) => x.supplierId === first.supplierId)!;
    const row = screen.getByTestId(`supplier-${sup.supplierId}`);
    const tenths = (n: number) => Math.round((n * 1000) / sup.delivered);
    const p = (n: number) => percent({ numerator: n, denominator: sup.delivered, tenths: tenths(n) });
    expect(row).toHaveTextContent(
      `${sup.onTimeVsCommitted} of ${sup.delivered} (${p(sup.onTimeVsCommitted)})`,
    );
    expect(row).toHaveTextContent(
      `${sup.onTimeVsRequested} of ${sup.delivered} (${p(sup.onTimeVsRequested)})`,
    );
    expect(row).toHaveTextContent('67.0%');
    expect(row).toHaveTextContent('89.5%');

    // The link to the shortage.
    expect(screen.getByTestId(`see-shortage-se-1-${canes.part}-1`)).toHaveAttribute(
      'href',
      `#/shortages/se-1-${canes.part}-1`,
    );

    // The sentence about expected shipments, at the panel's foot in the small muted style, and no promise of a later
    // version anywhere in the panel.
    const foot = screen.getByTestId('evidence-foot');
    expect(within(foot).getByTestId('receipts-sentence').textContent).toBe(
      'Only the quantities recorded as received here count as stock in this plan.',
    );
    const shortageLink = screen.getByTestId(`see-shortage-se-1-${canes.part}-1`);
    expect(shortageLink.compareDocumentPosition(foot) & Node.DOCUMENT_POSITION_FOLLOWING).toBeTruthy();
    expect(panel()).not.toHaveTextContent(/next version/);

    // Every fact on screen carries a fact id that is in the bundle.
    const answer = await getOrderEvidence(LAKEVIEW);
    const ids = factIdsOf(answer);
    const marked = panel().querySelectorAll('[data-fact-id]');
    expect(marked.length).toBeGreaterThan(40);
    for (const el of marked) expect(ids).toContain(el.getAttribute('data-fact-id'));

    // "Lots passed over" opens its view for the order's primary blocker.
    await user.click(screen.getByTestId('open-lots'));
    expect(s.onView).toHaveBeenCalledWith({ kind: 'lots', partId: null });
  });

  it('shows each ingredient on one line, its full name then its figures and a bar, the blocking ones first', async () => {
    const { api } = mockApi();
    const board = await boardFigures();
    const demo = api.reference.demonstration;
    show({ orderId: LAKEVIEW, board });
    await screen.findByTestId('evidence-first-line');
    const groups = panel().querySelectorAll<HTMLElement>('[data-testid^="part-"]');
    expect(groups).toHaveLength(demo.parts.length);
    const blockers = new Set(
      api.reference.orders.find((o) => o.id === LAKEVIEW)!.blockers.map((b) => b.part),
    );
    const order = [...groups].map((g) => g.dataset.testid!.replace(/^part-/, ''));
    expect(order.slice(0, blockers.size).every((p) => blockers.has(p))).toBe(true);
    expect(order.slice(blockers.size).some((p) => blockers.has(p))).toBe(false);
    for (const g of groups) {
      const part = demo.parts.find((p) => `part-${p.part}` === g.dataset.testid)!;
      const fullName = api.reference.parts.find((p) => p.part === part.part)!.name;
      // One line: the whole name as the row's header, then what is needed, what is usable with its bar, the result.
      const rows = within(g).getAllByRole('row');
      expect(rows).toHaveLength(1);
      expect(within(rows[0]).getByRole('rowheader')).toHaveTextContent(
        new RegExp(`^${fullName.replace(/[()]/g, '\\$&')}$`),
      );
      const cells = within(rows[0]).getAllByRole('cell');
      expect(cells).toHaveLength(3);
      expect(cells[0]).toHaveTextContent(count(part.needed));
      expect(cells[1]).toHaveTextContent(count(part.availableAtTurn));
      const bar = cells[1].querySelector<HTMLElement>('.ev-bar > span')!;
      expect(bar.style.width).toBe(`${(Math.min(part.availableAtTurn, part.needed) / part.needed) * 100}%`);
      expect(g).toHaveAttribute('data-fact-id');
    }
    expect(
      within(panel())
        .getAllByRole('columnheader')
        .map((c) => c.textContent),
    ).toEqual(expect.arrayContaining([...E.PART_COLUMNS]));
  });

  it("groups the order and its ingredients apart from the shipments on the way, for the window's two columns", async () => {
    mockApi();
    const board = await boardFigures();
    show({ orderId: LAKEVIEW, board });
    await screen.findByTestId('evidence-first-line');
    const order = screen.getByTestId('evidence-column-order');
    const inbound = screen.getByTestId('evidence-column-inbound');
    // Left: the first line, the facts, the baskets and each ingredient at its turn. Right: the shipments and suppliers.
    expect(within(order).getByTestId('evidence-first-line')).toBeInTheDocument();
    expect(within(order).getByTestId('order-fact-queue')).toBeInTheDocument();
    expect(within(order).getByRole('list', { name: 'Basket lines' })).toBeInTheDocument();
    expect(within(order).getByRole('heading', { name: E.AT_ITS_TURN })).toBeInTheDocument();
    expect(within(inbound).getByTestId('evidence-inbound')).toBeInTheDocument();
    expect(within(inbound).getAllByRole('table')).toHaveLength(1);
    // The reading order is the one column's: the order's column comes first, the foot after both.
    expect(order.compareDocumentPosition(inbound) & Node.DOCUMENT_POSITION_FOLLOWING).toBeTruthy();
    expect(
      inbound.compareDocumentPosition(screen.getByTestId('evidence-foot')) & Node.DOCUMENT_POSITION_FOLLOWING,
    ).toBeTruthy();
    // The columns stand side by side only where the window's own content is 1400 px wide or more, and a sentence keeps
    // a measure of about 110 characters at every width.
    const frame = readFileSync(join(process.cwd(), 'src/panels/evidence/window.css'), 'utf8');
    expect(frame).toContain('container: why-not / inline-size;');
    const sheet = readFileSync(join(process.cwd(), 'src/panels/evidence/evidence.css'), 'utf8');
    const wide = sheet.slice(sheet.indexOf('@container why-not (min-width: 1400px) {'));
    expect(wide).toContain('grid-template-columns: minmax(0, 1fr) minmax(0, 1fr);');
    // A sentence takes its column's width up to about 110 characters (84ch measures at most about 114 of them) and
    // leaves no word alone on its last line, and a table is only as wide as its content, so no figure lies far from
    // its lot or its ingredient.
    expect(sheet).toMatch(/\.ev-paper :is\(p, \.ev-lines\) \{\s+max-width: 84ch;\s+text-wrap: pretty;/);
    expect(sheet).toMatch(/\.ev-paper \.ev-table \{\s+width: auto;\s+max-width: 100%;/);
  });

  it("draws the two columns as a grid by the window's own width, and as one column below it", () => {
    // The style sheet's rules, read as rules: each selector with its declarations, inside the container query or not.
    const read = (file: string) =>
      readFileSync(join(process.cwd(), 'src/panels/evidence', file), 'utf8').replace(/\/\*[\s\S]*?\*\//g, '');
    const frame = read('window.css');
    const sheet = read('evidence.css');
    const rules = (css: string) =>
      [...css.matchAll(/([^{}]+)\{([^{}]*)\}/g)].map((m) => ({
        selector: m[1].trim(),
        declarations: m[2]
          .split(';')
          .map((d) => d.trim())
          .filter(Boolean),
      }));
    // The container is the window's content: its inline size is what the query measures.
    const content = rules(frame).filter((r) => r.selector === '.evidence-window-content');
    expect(content.flatMap((r) => r.declarations)).toContain('container: why-not / inline-size');
    // Inside the query, from 1400 px: the columns' box is a grid of two equal columns, with a rule between them.
    const opens = sheet.indexOf('@container why-not (min-width: 1400px) {');
    expect(opens).toBeGreaterThan(-1);
    let depth = 0;
    let closes = -1;
    for (let i = sheet.indexOf('{', opens); i < sheet.length; i += 1) {
      if (sheet[i] === '{') depth += 1;
      if (sheet[i] === '}' && (depth -= 1) === 0) {
        closes = i;
        break;
      }
    }
    const inside = rules(sheet.slice(sheet.indexOf('{', opens) + 1, closes));
    const columns = inside.find((r) => r.selector === '.ev-columns');
    expect(columns?.declarations).toEqual(
      expect.arrayContaining(['display: grid', 'grid-template-columns: minmax(0, 1fr) minmax(0, 1fr)']),
    );
    expect(inside.find((r) => r.selector === '.ev-column + .ev-column')?.declarations).toEqual(
      expect.arrayContaining(['border-left: 1px solid var(--mantine-color-default-border)']),
    );
    // With nothing in the second column the grid is one column, and the empty column takes no room.
    expect(inside.find((r) => r.selector === '.ev-columns:has(> .ev-column:empty)')?.declarations).toContain(
      'grid-template-columns: minmax(0, 1fr)',
    );
    // Outside the query nothing makes the columns' box a grid or a row: under 1400 px the columns follow one another.
    const outside = rules(sheet.slice(0, opens) + sheet.slice(closes + 1));
    for (const r of outside.filter((x) => /\.ev-columns?\b/.test(x.selector)))
      for (const d of r.declarations) expect(d).not.toMatch(/^(display|grid|float|columns?)\b/);
    // And no other container query of the sheet lays them out: the others are the ingredients' table's, one for a
    // window wide enough for its columns and one for the narrow window.
    const queries = [...sheet.matchAll(/@container[^{]*\{/g)].map((m) => m[0]);
    expect(queries).toEqual([
      '@container why-not (min-width: 1400px) {',
      '@container why-not (min-width: 34.01rem) {',
      '@container why-not (max-width: 34rem) {',
    ]);
    for (const query of queries.slice(1)) {
      const at = sheet.indexOf(query);
      expect(sheet.slice(at, sheet.indexOf('\n}', at))).not.toMatch(/\.ev-columns?\b/);
    }
  });

  it("keeps the suppliers' table inside a phone's sheet, so it scrolls sideways only on a narrower screen still", async () => {
    mockApi();
    const board = await boardFigures();
    show({ orderId: LAKEVIEW, board });
    await screen.findByTestId('evidence-first-line');
    const table = within(screen.getByTestId('evidence-column-inbound')).getByRole('table');
    // The scroll box carries the table's least width as its own style property.
    let box: HTMLElement | null = table;
    while (box && !box.style.getPropertyValue('--table-min-width')) box = box.parentElement;
    expect(box).not.toBeNull();
    // The table's least width before its box scrolls: the sheet's inner width was measured at 231 px on a 320 px
    // phone and 301 px on a 390 px one, so the least width stays under both.
    const least = /([\d.]+)rem/.exec(box!.style.getPropertyValue('--table-min-width'));
    expect(least).not.toBeNull();
    expect(Number(least![1]) * 16).toBeLessThanOrEqual(231);
  });

  it("says what to do first under the reason, from the shortage's own answer, with this order among those freed", async () => {
    mockApi();
    const board = await boardFigures();
    const ev = await getOrderEvidence(LAKEVIEW);
    const shortage = await getShortage(ev.shortages[0].episodeId);
    const pick = shortage.shortage.decisionIssue!.options.find(
      (o) => o.optionId === shortage.evidence.rulesPick,
    )!;
    const ship = shortage.evidence.inbound.find((s) => s.shipmentId === pick.shipmentId)!;
    const b = shortage.shortage.figures.blockedOrders;
    const dueNow = b.overdue + b.today;
    show({ orderId: LAKEVIEW, board });
    const line = await screen.findByTestId('evidence-action');
    // Lakeview is due now and short of candy canes alone, and the shipment frees every order due now: this one too.
    // The rules' question, then one sentence of what the shipment frees, with no ready order lost.
    expect(ship.whatItFrees.gainedDueNow).toBe(dueNow);
    expect(ship.whatItFrees.ordersLost).toBe(0);
    expect(screen.getByTestId('evidence-action-question')).toHaveTextContent(
      `Ask the dock first: have ${ship.supplierName}' ${count(ship.lines.find((l) => l.partId === shortage.shortage.partId)!.quantity)} ` +
        `packs of candy canes, ${inboundStatusInSentence(ship, shortage.context.planningDate)}, arrived?`,
    );
    expect(screen.getByTestId('evidence-action-frees')).toHaveTextContent(
      `They free this order, the ${count(dueNow - 1)} others due now and ${count(ship.whatItFrees.ordersGained! - dueNow)} ` +
        'later ones, with no ready order lost.',
    );
    expect(line).not.toHaveTextContent('What to do first');
    // Under the reason, before the way to the shortage.
    expect(
      screen.getByTestId('evidence-first-line').compareDocumentPosition(line) &
        Node.DOCUMENT_POSITION_FOLLOWING,
    ).toBeTruthy();
    expect(
      line.compareDocumentPosition(screen.getByTestId('evidence-shortages')) &
        Node.DOCUMENT_POSITION_FOLLOWING,
    ).toBeTruthy();
    expect(await axeViolations(panel())).toEqual([]);
  });

  it('names each figure of an ingredient for the narrow window, the result in a cell of its own', async () => {
    mockApi();
    const board = await boardFigures();
    show({ orderId: LAKEVIEW, board });
    await screen.findByTestId('evidence-first-line');
    for (const body of screen.getAllByTestId(/^part-/)) {
      const cells = body.querySelectorAll('td');
      expect(cells[0]).toHaveAttribute('data-label', E.PART_COLUMNS[1]);
      expect(cells[1]).toHaveAttribute('data-label', E.PART_COLUMNS[2]);
      expect(cells[2]).toHaveClass('ev-part-result');
    }
  });

  it('puts the way to the shortage directly under the reason, before the facts, and keeps the answer note calm', async () => {
    mockApi();
    const board = await boardFigures();
    show({ orderId: LAKEVIEW, board, answered: 1 });
    const first = await screen.findByTestId('evidence-first-line');
    const bar = screen.getByTestId('evidence-shortages');
    const link = within(bar).getByRole('link', { name: W.SEE_THE_SHORTAGE });
    // In the order's head: after the reason's sentence and before the order's facts, its baskets and ingredients.
    expect(within(screen.getByTestId('evidence-column-order')).getByTestId('evidence-shortages')).toBe(bar);
    expect(first.compareDocumentPosition(bar) & Node.DOCUMENT_POSITION_FOLLOWING).toBeTruthy();
    expect(
      bar.compareDocumentPosition(screen.getByTestId('order-fact-queue')) & Node.DOCUMENT_POSITION_FOLLOWING,
    ).toBeTruthy();
    expect(
      bar.compareDocumentPosition(screen.getByRole('heading', { name: E.AT_ITS_TURN })) &
        Node.DOCUMENT_POSITION_FOLLOWING,
    ).toBeTruthy();
    expect(link).toHaveTextContent(W.SEE_THE_SHORTAGE);
    // The note that answers a second press is heard, never shown: the window says its reason once, under the title.
    await waitFor(() => expect(screen.getByTestId('evidence-answer-note')).toHaveTextContent(E.ANSWER_SHOWN));
    expect(screen.getByTestId('evidence-answer-note')).toHaveClass('mantine-VisuallyHidden-root');
    expect(screen.getByTestId('evidence-answer-note')).toHaveAttribute('role', 'status');
  });

  it('lists the shipments past their promised date in full and folds the others under one row, keeping each on the page', async () => {
    const { api } = mockApi();
    const board = await boardFigures();
    const user = userEvent.setup();
    const shipments = api.reference.demonstration.inboundForBlockers.map((i) =>
      api.reference.inbound.find((x) => x.shipment === i.shipment)!,
    );
    const past = shipments.filter((i) => i.pastCommitted);
    const others = shipments.length - past.length;
    expect(past.length).toBeGreaterThan(0);
    expect(others).toBeGreaterThan(0);
    show({ orderId: LAKEVIEW, board });
    const box = await screen.findByTestId('evidence-inbound');
    const list = within(box).getByRole('list');
    const items = within(box).getAllByRole('listitem', { hidden: true });
    // Every shipment and its effect stays in the list; those not past their promised date are folded away.
    expect(items).toHaveLength(shipments.length);
    expect(list).toHaveClass('ev-ships-folded');
    for (const li of items) {
      const id = li.dataset.testid!.replace(/^shipment-/, '');
      const isPast = past.some((p) => p.shipment === id);
      expect(li.classList.contains('ev-ship-more')).toBe(!isPast);
      // Nothing about its effect is shortened: the gain and the cost are both there, folded or not.
      expect(within(li).getByTestId(`effect-${id}`)).toHaveAttribute('data-fact-id', `effect:${id}`);
    }
    const row = within(box).getByTestId('ships-more');
    expect(row).toHaveTextContent(`${others} more expected shipments`);
    const more = within(row).getByRole('button', { name: W.SHOW_THEM });
    expect(more).toHaveAttribute('aria-expanded', 'false');
    expect(more).toHaveAttribute('aria-controls', list.id);
    const folded = items.find((li) => li.classList.contains('ev-ship-more'))!;
    const before = folded.textContent;
    await user.click(more);
    expect(list).not.toHaveClass('ev-ships-folded');
    expect(within(box).queryByTestId('ships-more')).toBeNull();
    // Opened, each is listed in the same words.
    expect(folded.textContent).toBe(before);
    await waitFor(() => expect(folded).toHaveFocus());
  });

  it('words the shipments row for one, and for a list with none past its promised date', () => {
    expect(E.moreShipments(1, true)).toBe('1 more expected shipment');
    expect(E.moreShipments(9, true)).toBe('9 more expected shipments');
    expect(E.moreShipments(10, false)).toBe('10 expected shipments');
  });

  it('shows the lots passed over: seven lots of 10 taken by earlier orders and one empty lot', async () => {
    const { api } = mockApi();
    const board = await boardFigures();
    const user = userEvent.setup();
    const canes = api.reference.demonstration.parts.find((p) => p.part === api.reference.caneRunOut.partId)!;
    const s = show({ orderId: LAKEVIEW, board, view: { kind: 'lots', partId: null } });
    const view = await screen.findByTestId('lots-passed-over');
    expect(heading()).toHaveTextContent(E.LOTS_HEADING);
    for (const l of canes.lots) {
      const status = within(view).getByTestId(`lot-status-${l.lotId}`);
      expect(status).toHaveTextContent(
        l.status === 'empty'
          ? 'Empty'
          : l.status === 'taken_by_earlier_orders'
            ? 'Taken by earlier orders'
            : /./,
      );
      expect(status).toHaveAttribute('data-fact-id', `skip:${LAKEVIEW}/${l.lotId}`);
    }
    expect(
      canes.lots.filter((l) => l.status === 'taken_by_earlier_orders' && l.quantity === 10),
    ).toHaveLength(7);
    expect(canes.lots.find((l) => l.lotId.startsWith('3a96c0df'))!.status).toBe('empty');
    expect(within(view).getByTestId('lots-boundary')).toHaveTextContent(
      'Every lot must last past Fri 1 Jan 2027',
    );

    await user.click(within(view).getByRole('button', { name: E.BACK_TO_ORDER }));
    expect(s.onView).toHaveBeenLastCalledWith({ kind: 'evidence' });
    const other = api.reference.demonstration.parts.find((p) => p.part !== canes.part)!;
    await user.click(within(screen.getByTestId(`other-part-${other.part}`)).getByRole('button'));
    expect(s.onView).toHaveBeenLastCalledWith({ kind: 'lots', partId: other.part });
  });

  it('fits the lots in three columns, each lot with its reason on a second line under it', async () => {
    const { api } = mockApi();
    const board = await boardFigures();
    const canes = api.reference.demonstration.parts.find((p) => p.part === api.reference.caneRunOut.partId)!;
    show({ orderId: LAKEVIEW, board, view: { kind: 'lots', partId: null } });
    const view = await screen.findByTestId('lots-passed-over');
    const table = within(view).getAllByRole('table')[0];
    const columns = within(table).getAllByRole('columnheader');
    expect(columns).toHaveLength(3);
    expect(columns[0]).toHaveTextContent(`${E.LOT_COLUMNS[0]}${E.LOT_COLUMNS[3]}`);
    expect(columns.slice(1).map((c) => c.textContent)).toEqual([E.LOT_COLUMNS[1], E.LOT_COLUMNS[2]]);
    for (const l of canes.lots) {
      const row = within(view).getByTestId(`lot-${l.lotId}`);
      expect(within(row).getAllByRole('cell')).toHaveLength(2);
      // The reason is in the lot's own heading cell, under its date and id.
      const lot = within(row).getByRole('rowheader');
      expect(lot).toContainElement(within(view).getByTestId(`lot-status-${l.lotId}`));
      expect(lot.textContent!.indexOf(l.lotId.slice(0, 8))).toBeLessThan(
        lot.textContent!.indexOf(E.LOT_STATUS_WORDS[l.status as keyof typeof E.LOT_STATUS_WORDS]),
      );
    }
    expect(within(view).getByTestId('lots-needs')).toHaveTextContent(/^needs \d+: short \d+$/);
  });
});

describe("the evidence panel's other orders and states", () => {
  it('names the parts of 908585fa that no stock lasts for, with its boundary', async () => {
    const { api } = mockApi();
    const board = await boardFigures();
    const o = api.reference.orders.find((x) => x.id.startsWith('908585fa'))!;
    show({ orderId: o.id, board });
    await waitFor(() => expect(heading()).toHaveTextContent(E.WHY_NOT));
    // The title says the state, as the board's row does: no pill repeats it under the title.
    expect(screen.getByTestId('evidence-answer')).toHaveTextContent(
      new RegExp(`: ${W.STATE_WORDS.no_lasting_stock}$`, 'i'),
    );
    expect(screen.queryByTestId('evidence-state')).toBeNull();
    const line = await screen.findByTestId('evidence-not-lasting');
    const boundary = cellDate(o.expiryBoundary);
    expect(boundary).toBe('Fri 5 Feb 2027');
    expect(line).toHaveTextContent(`Not enough stock lasts past ${boundary}`);
    const names = new Map(api.reference.parts.map((p) => [p.part, p.name]));
    const lasting = o.blockers.filter((b) => b.cause === 'shelfLife');
    expect(lasting.length).toBeGreaterThan(0);
    for (const b of lasting) expect(line).toHaveTextContent(names.get(b.part)!);
    expect(screen.getByTestId('order-fact-boundary')).toHaveTextContent(boundary);
  });

  it('gives the after-release sentence once the ready orders due now are released (F2)', async () => {
    const { api } = mockApi();
    const headers = { 'X-Contrast-Request': '1', 'Content-Type': 'application/json' };
    const preview = await api.handle(
      new Request('http://localhost/contrast/api/v1/releases/preview', {
        method: 'POST',
        headers,
        body: JSON.stringify({ selection: 'due_now' }),
      }),
    );
    const { previewToken } = (await preview.json()) as { previewToken: string };
    const approved = await api.handle(
      new Request('http://localhost/contrast/api/v1/releases', {
        method: 'POST',
        headers: { ...headers, 'Idempotency-Key': '6a1f0c2e-9b7d-4c3a-8e5f-1d2c3b4a5f60' },
        body: JSON.stringify({ previewToken }),
      }),
    );
    expect(approved.status).toBeLessThan(300);

    // F2's answer for Lakeview: the reference's blockers after the release, and the usable lots reserved.
    const after = extras.demonstrationOrder.afterReleaseOfDueNow.blockers;
    const inner = globalThis.fetch;
    vi.stubGlobal('fetch', async (input: RequestInfo | URL, init?: RequestInit) => {
      const r = await inner(input, init);
      const url = typeof input === 'string' || input instanceof URL ? String(input) : input.url;
      if (!url.includes(`/orders/${LAKEVIEW}/evidence`)) return r;
      const ev = (await r.json()) as OrderEvidence;
      ev.blockers = ev.blockers.map((b) => {
        const a = after.find((x) => x.part === b.partId)!;
        return {
          ...b,
          cause: a.cause as typeof b.cause,
          availableAtTurn: a.availableAtTurn,
          shortfall: a.shortfall,
        };
      });
      ev.parts = ev.parts.map((p) =>
        p.blocker
          ? {
              ...p,
              blocker: ev.blockers.find((b) => b.partId === p.partId)!,
              lots: p.lots.map((l) =>
                l.status === 'taken_by_earlier_orders'
                  ? { ...l, status: 'fully_reserved', freeQuantity: 0 }
                  : l,
              ),
            }
          : p,
      );
      return new Response(JSON.stringify(ev), { status: r.status, headers: r.headers });
    });

    const board = await boardFigures();
    expect(board.runOut ?? null).toBeNull();
    show({ orderId: LAKEVIEW, board });
    const line = await screen.findByTestId('evidence-first-line');
    const part = after[0].part;
    const reserved = extras.afterReleaseOfDueNow.reservedUnitsByPart[part];
    expect(reserved).toBe(70);
    expect(line).toHaveTextContent(
      `It needs ${after[0].needed} packs of candy canes; ${after[0].availableAtTurn} available at its turn; no free stock: ` +
        `the ${reserved} usable packs are reserved for released orders.`,
    );
    expect(line).not.toHaveTextContent('run out');
  });

  it('heads a ready order "Evidence · selected order", with its picks and no "Why not?" sentence', async () => {
    const { api } = mockApi();
    const board = await boardFigures();
    const ready = api.rows().find((r) => r.state === 'ready')!;
    show({ orderId: ready.orderId, board });
    await waitFor(() => expect(heading()).toHaveTextContent(E.EVIDENCE_SELECTED));
    expect(await screen.findByText(E.PICKED_AT_ITS_TURN)).toBeInTheDocument();
    expect(screen.queryByTestId('evidence-first-line')).toBeNull();
    expect(screen.queryByTestId('open-lots')).toBeNull();
    expect(screen.queryByTestId('evidence-inbound')).toBeNull();
    const o = api.reference.orders.find((x) => x.id === ready.orderId)!;
    for (const k of o.picks) expect(screen.getByTestId(`part-${k.part}`)).toHaveTextContent(E.PICKED);
  });

  it('says "not calculated" for an effect that was not computed, and promises no readiness for it', async () => {
    mockApi();
    const inner = globalThis.fetch;
    vi.stubGlobal('fetch', async (input: RequestInfo | URL, init?: RequestInit) => {
      const r = await inner(input, init);
      const url = typeof input === 'string' || input instanceof URL ? String(input) : input.url;
      if (!url.includes('/evidence')) return r;
      const ev = (await r.json()) as OrderEvidence;
      const last = ev.inbound[ev.inbound.length - 1];
      last.whatItFrees = {
        ...last.whatItFrees,
        computed: false,
        ordersGained: null,
        basketsGained: null,
        ordersLost: null,
        basketsLost: null,
        netOrders: null,
        netBaskets: null,
      };
      return new Response(JSON.stringify(ev), { status: r.status, headers: r.headers });
    });
    const board = await boardFigures();
    show({ orderId: LAKEVIEW, board });
    const items = within(await screen.findByTestId('evidence-inbound')).getAllByRole('listitem');
    const last = items[items.length - 1];
    expect(last).toHaveTextContent('If it is received: not calculated.');
    expect(last).not.toHaveTextContent('more orders ready');
    expect(last).toHaveTextContent(W.EXPECTED_NOT_STOCK);
    expect(screen.getAllByTestId('effects-limit-note')).toHaveLength(1);
  });

  it("says each effect past the limit of 63101d9c's shipments is not calculated, and why once, under the list", async () => {
    // The engine's limit: the answer passed in leaves out every effect after this many, in the engine's order.
    const LIMIT = 12;
    const user = userEvent.setup();
    const { api } = mockApi();
    const id = api.reference.orders.find((o) => o.id.startsWith('63101d9c'))!.id;
    const inner = globalThis.fetch;
    vi.stubGlobal('fetch', async (input: RequestInfo | URL, init?: RequestInit) => {
      const r = await inner(input, init);
      const url = typeof input === 'string' || input instanceof URL ? String(input) : input.url;
      if (!url.includes(`/orders/${id}/evidence`)) return r;
      const ev = (await r.json()) as OrderEvidence;
      // Past their promised date first, then by promised date, then by id; the display order is left as it is.
      const order = [...ev.inbound].sort(
        (a, b) =>
          Number(b.pastCommitted) - Number(a.pastCommitted) ||
          (a.committed.slice(0, 10) < b.committed.slice(0, 10)
            ? -1
            : a.committed.slice(0, 10) > b.committed.slice(0, 10)
              ? 1
              : 0) ||
          (a.shipmentId < b.shipmentId ? -1 : a.shipmentId > b.shipmentId ? 1 : 0),
      );
      const kept = new Set(order.slice(0, LIMIT).map((s) => s.shipmentId));
      for (const s of ev.inbound)
        if (!kept.has(s.shipmentId))
          s.whatItFrees = {
            ...s.whatItFrees,
            computed: false,
            ordersGained: null,
            basketsGained: null,
            ordersLost: null,
            basketsLost: null,
            netOrders: null,
            netBaskets: null,
          };
      return new Response(JSON.stringify(ev), { status: r.status, headers: r.headers });
    });
    const ev = (await (
      await globalThis.fetch(`/contrast/api/v1/orders/${id}/evidence`)
    ).json()) as OrderEvidence;
    expect(ev.inbound.length).toBeGreaterThan(LIMIT);
    const left = ev.inbound.filter((s) => !s.whatItFrees.computed);
    const board = await boardFigures();
    show({ orderId: id, board });
    const list = await screen.findByTestId('evidence-inbound');
    await user.click(within(list).getByRole('button', { name: 'Show them' }));
    for (const s of ev.inbound) {
      const effect = within(list).getByTestId(`effect-${s.shipmentId}`);
      expect(effect).toHaveAttribute('data-fact-id', `effect:${s.shipmentId}`);
      if (s.whatItFrees.computed) {
        expect(effect.querySelector('.ev-gain')).toHaveTextContent(
          `${count(s.whatItFrees.ordersGained!)} more orders ready`,
        );
        expect(effect).not.toHaveTextContent('not calculated');
      } else {
        expect(effect).toHaveTextContent(/If it is received: not calculated\.$/);
        expect(effect.querySelector('.ev-gain, .ev-cost')).toBeNull();
      }
    }
    const reason =
      `Effects are calculated for up to ${count(LIMIT)} shipments: those past their promised date first, then the rest by promised ` +
      'date, earliest first.';
    const note = within(list).getByTestId('effects-limit-note');
    expect(within(list).getAllByTestId('effects-limit-note')).toHaveLength(1);
    expect(note).toHaveTextContent(
      `Not calculated for ${count(left.length)} of these ${count(ev.inbound.length)} shipments. ${reason}`,
    );
    expect(list.textContent!.split(reason)).toHaveLength(2);
    expect(await axeViolations(panel())).toEqual([]);
  });
});

describe("the evidence panel's waits and failures", () => {
  it('waits while the board has not answered, and says what it is loading', async () => {
    mockApi();
    show({ orderId: LAKEVIEW, board: null });
    expect(screen.getByRole('status')).toHaveTextContent(E.LOADING_EVIDENCE);
    expect(screen.queryByTestId('evidence-first-line')).toBeNull();
  });

  it("asks the board to read again when the evidence's plan differs, and shows no figure meanwhile", async () => {
    mockApi();
    const board = await boardFigures();
    const s = show({ orderId: LAKEVIEW, board: { ...board, planId: 'pl-1-0' } });
    await waitFor(() => expect(s.onPlanMismatch).toHaveBeenCalledWith(board.planId));
    expect(screen.getByRole('status')).toHaveTextContent(E.PLAN_CHANGED);
    expect(screen.queryByTestId('evidence-first-line')).toBeNull();
    s.rerender({ board });
    expect(await screen.findByTestId('evidence-first-line')).toBeInTheDocument();
  });

  it('never shows the order selected before as the order selected now', async () => {
    const { api } = mockApi();
    const board = await boardFigures();
    const other = api.rows().find((r) => r.state === 'short' && r.orderId !== LAKEVIEW)!;
    const s = show({ orderId: LAKEVIEW, board });
    await screen.findByTestId('evidence-first-line');
    s.rerender({ orderId: other.orderId });
    expect(within(panel()).queryByText(/Lakeview Supermarket/)).toBeNull();
    await waitFor(() =>
      expect(within(panel()).getByTestId('evidence-answer')).toHaveTextContent(
        `${other.customerName}: short`,
      ),
    );
  });

  it("shows the evidence route's message for an unknown order, with the way back to the board", async () => {
    mockApi();
    const board = await boardFigures();
    show({ orderId: '00000000-0000-4000-8000-000000000000', board });
    const alert = await screen.findByRole('alert');
    expect(alert).toHaveTextContent('No open order has this id in this workspace.');
    expect(within(alert).getByRole('link', { name: W.BACK_TO_BOARD })).toHaveAttribute('href', '#/');
  });

  it('says Contrast is not answering when nothing answers, and offers to try again', async () => {
    mockApi();
    const board = await boardFigures();
    const inner = globalThis.fetch;
    vi.stubGlobal('fetch', (input: RequestInfo | URL, init?: RequestInit) => {
      const url = typeof input === 'string' || input instanceof URL ? String(input) : input.url;
      return url.includes('/evidence')
        ? Promise.reject(new TypeError('Failed to fetch'))
        : inner(input, init);
    });
    show({ orderId: LAKEVIEW, board });
    const alert = await screen.findByRole('alert', {}, { timeout: 15_000 });
    expect(alert).toHaveTextContent(W.NO_ANSWER);
    expect(within(alert).getByRole('button', { name: W.TRY_AGAIN })).toBeInTheDocument();
  });

  it('has no accessibility violation on either view', async () => {
    mockApi();
    const board = await boardFigures();
    const s = show({ orderId: LAKEVIEW, board });
    await screen.findByTestId('evidence-first-line');
    expect(await axeViolations(s.container)).toEqual([]);
    s.rerender({ view: { kind: 'lots', partId: null } });
    await screen.findByTestId('lots-passed-over');
    expect(await axeViolations(s.container)).toEqual([]);
  });
});

describe('"Why not?" says it once', () => {
  it('has no row of chips and no shown caption: the title, its place, then the one reason', async () => {
    mockApi();
    const board = await boardFigures();
    show({ orderId: LAKEVIEW, board, answered: 1 });
    const first = await screen.findByTestId('evidence-first-line');
    expect(screen.queryByTestId('evidence-chips')).toBeNull();
    expect(panel().querySelector('.ev-chip')).toBeNull();
    // The answer's words are said once: the title, the place line, then the reason; "Here is why" is never drawn.
    const head = first.closest('.ev-head')!;
    expect(within(head as HTMLElement).queryByText(E.ANSWER_SHOWN)).toBeNull();
    expect(
      screen.getByTestId('evidence-answer').compareDocumentPosition(first) & Node.DOCUMENT_POSITION_FOLLOWING,
    ).toBeTruthy();
  });

  it("opens with its title filled from the board's row at once, while the answer is read", async () => {
    mockApi();
    const board = await boardFigures();
    const page = await getBoard({ tab: 'due_now' });
    const row = page.items.find((r) => r.orderId === LAKEVIEW)!;
    const client = createQueryClient();
    client.setQueryData(keys.board('due_now'), { pages: [page], pageParams: [null] });
    render(
      <MantineProvider theme={theme}>
        <QueryClientProvider client={client}>
          <EvidencePanel
            orderId={LAKEVIEW}
            board={board}
            view={{ kind: 'evidence' }}
            onView={vi.fn()}
            onPlanMismatch={vi.fn()}
          />
        </QueryClientProvider>
      </MantineProvider>,
    );
    // At once, before the order's own answer: "Why not?" and the store with what it is short by.
    expect(screen.getByTestId('evidence-heading')).toHaveTextContent(E.WHY_NOT);
    expect(screen.getByTestId('evidence-row-title')).toHaveTextContent(E.rowTitle(row));
    expect(screen.getByTestId('evidence-row-title')).toHaveTextContent(
      /^Lakeview Supermarket: short by \d+ packs? of candy canes$/,
    );
    // Then the answer's own title in its place, saying the same.
    const answer = await screen.findByTestId('evidence-answer', {}, { timeout: 5_000 });
    expect(answer).toHaveTextContent(E.rowTitle(row));
    expect(screen.queryByTestId('evidence-row-title')).toBeNull();
  });
});
