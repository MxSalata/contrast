import { QueryClientProvider } from '@tanstack/react-query';
import { cleanup, screen, waitFor, within } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { afterEach, describe, expect, it, vi } from 'vitest';
import { getShortage, getWorkspace } from '@/api/client';
import { createQueryClient, keys } from '@/api/hooks';
import type { InboundLineWithOrder, ShortageDetail, WorkspaceInfo } from '@/api/types';
import { mockApi } from '@/devmock/testing';
import { axeViolations } from '@/test/a11y';
import { renderUi } from '@/test/render';
import { DecisionArea } from './DecisionArea';
import { briefFacts } from './DockBrief';
import * as D from './dockWords';

const EPISODE = 'se-1-PART001-1';

afterEach(() => {
  vi.unstubAllGlobals();
});

/** The clipboard the browser offers: one that takes the text, or one that refuses it. */
function clipboard(refuse = false) {
  const writeText = vi.fn(async (_text: string) => {
    if (refuse) throw new DOMException('Write permission denied.', 'NotAllowedError');
  });
  Object.defineProperty(navigator, 'clipboard', { value: { writeText }, configurable: true });
  // Where the clipboard refuses, the page's other way (a selection copied by the document) is refused as well.
  document.execCommand = vi.fn(() => !refuse) as typeof document.execCommand;
  return writeText;
}

/**
 * The decision area on the mock's shortage, with the workspace's rules read under the 21st day's reading given, as the
 * page has them from the header's read.
 */
async function area(
  lastDay: 'counts' | 'too_soon' = 'counts',
  detail?: (d: ShortageDetail) => ShortageDetail,
) {
  const d = await getShortage(EPISODE);
  const info = await getWorkspace();
  const rules: WorkspaceInfo['rules'] = { ...info.rules, shelfLifeLastDay: lastDay };
  const client = createQueryClient();
  client.setQueryData(keys.info, { ...info, rules });
  const shown = detail ? detail(d) : d;
  // In the page's main landmark, as the shortage view draws it.
  renderUi(
    <QueryClientProvider client={client}>
      <main>
        <DecisionArea detail={shown} timeZone="Europe/London" onRefresh={() => {}} />
      </main>
    </QueryClientProvider>,
  );
  return { d: shown, rules };
}

describe('the message to copy for the call a decision leaves to the reader', () => {
  it('is offered once "Ask the dock" is chosen, under the Decide button, and never before a choice', async () => {
    mockApi();
    clipboard();
    await area();
    expect(screen.queryByTestId('dock-brief')).toBeNull();
    await userEvent.click(screen.getByRole('radio', { name: /^A Ask the dock/ }));
    const brief = screen.getByTestId('dock-brief');
    expect(within(brief).getByRole('button', { name: 'Copy a message for the dock' })).toBeEnabled();
    // It stands under the row of the Decide button, never in it: the button and its note do not move.
    const row = screen.getByRole('group', { name: 'Decide' });
    expect(row).not.toContainElement(brief);
    expect(row.compareDocumentPosition(brief) & Node.DOCUMENT_POSITION_FOLLOWING).toBeTruthy();
  });

  it('copies the dock a message built from the answer, says it sent nothing, and shows what it copied', async () => {
    const api = mockApi();
    const writeText = clipboard();
    const { d, rules } = await area();
    await userEvent.click(screen.getByRole('radio', { name: /^A Ask the dock/ }));
    const posts = api.calls.filter((c) => c.method === 'POST').length;
    await userEvent.click(screen.getByRole('button', { name: 'Copy a message for the dock' }));
    const facts = briefFacts(d, 'ask_dock', rules)!;
    const text = D.briefText(facts);
    expect(writeText).toHaveBeenCalledExactlyOnceWith(text);
    expect(await screen.findByTestId('dock-brief-status')).toHaveTextContent(
      'Copied. Contrast sends nothing: paste it into your own message.',
    );
    expect(screen.getByRole('textbox', { name: 'The message' })).toHaveValue(text);
    // Copying records nothing: no call is sent, and the decision is still to make.
    expect(api.calls.filter((c) => c.method === 'POST').length).toBe(posts);
    expect(screen.getByRole('button', { name: 'Decide: ask the dock' })).toBeEnabled();
    expect(await axeViolations(document.body)).toEqual([]);
    // The figures are the answer's: the shipment the option names, by its id as the page names it, its supplier, what
    // it carries of the short ingredient and its two dates.
    const option = d.shortage.decisionIssue!.options.find((o) => o.optionId === 'ask_dock')!;
    const ship = d.evidence.inbound.find((s) => s.shipmentId === option.shipmentId)!;
    expect(facts).toMatchObject({
      shipmentId: ship.shipmentId,
      supplierName: ship.supplierName,
      committed: ship.committed,
      eta: ship.eta,
    });
    expect(facts.quantity).toBe(
      ship.lines.filter((l) => l.partId === d.shortage.partId).reduce((n, l) => n + l.quantity, 0),
    );
    // The purchase order its lines belong to, as the answer gives it, by its first eight characters.
    const orders = [...new Set((ship.lines as InboundLineWithOrder[]).map((l) => l.purchaseOrderId))];
    expect(orders).toHaveLength(1);
    expect(orders[0]).toMatch(/^[0-9a-f]{8}-/);
    expect(facts.purchaseOrders).toEqual(orders);
    expect(text).toContain(
      `Has shipment ${ship.shipmentId.slice(0, 8)} (purchase order ${orders[0]!.slice(0, 8)}) from ${ship.supplierName} arrived?`,
    );
  });

  it('names each purchase order of the shipment once, and none where the answer gives none', async () => {
    mockApi();
    const d = await getShortage(EPISODE);
    const info = await getWorkspace();
    const option = d.shortage.decisionIssue!.options.find((o) => o.optionId === 'ask_dock')!;
    const withLines = (lines: InboundLineWithOrder[]): ShortageDetail => ({
      ...d,
      evidence: {
        ...d.evidence,
        inbound: d.evidence.inbound.map((s) => (s.shipmentId === option.shipmentId ? { ...s, lines } : s)),
      },
    });
    const part = d.shortage.partId;
    const two = withLines([
      { partId: part, quantity: 100, purchaseOrderId: 'aaaa1111-0000-4000-8000-000000000001' },
      { partId: 'PART002', quantity: 50, purchaseOrderId: 'bbbb2222-0000-4000-8000-000000000002' },
      { partId: part, quantity: 17, purchaseOrderId: 'aaaa1111-0000-4000-8000-000000000001' },
    ]);
    const facts = briefFacts(two, 'ask_dock', info.rules)!;
    expect(facts.purchaseOrders).toEqual([
      'aaaa1111-0000-4000-8000-000000000001',
      'bbbb2222-0000-4000-8000-000000000002',
    ]);
    expect(facts.quantity).toBe(117);
    expect(D.briefText(facts)).toContain('(purchase orders aaaa1111 and bbbb2222) from');
    // A line the data names no order for is left out; with none named, the shipment is named by its id alone.
    const none = withLines([{ partId: part, quantity: 117, purchaseOrderId: null }]);
    const bare = briefFacts(none, 'ask_dock', info.rules)!;
    expect(bare.purchaseOrders).toEqual([]);
    expect(D.briefText(bare)).toMatch(/^Has shipment [0-9a-f]{8} from [^(]+ arrived\?/);
  });

  it('names the shelf-life rule it used, under either reading of the last day, where orders due now are stopped', async () => {
    for (const lastDay of ['counts', 'too_soon'] as const) {
      mockApi();
      const writeText = clipboard();
      const { d, rules } = await area(lastDay);
      const { overdue, today } = d.shortage.figures.blockedOrders;
      expect(overdue + today).toBeGreaterThan(0);
      await userEvent.click(screen.getByRole('radio', { name: /^A Ask the dock/ }));
      await userEvent.click(screen.getByRole('button', { name: 'Copy a message for the dock' }));
      const keepTo = D.expiryLine(
        { days: rules.shelfLifeDays, lastDay, keepTo: rules.boundaryForPlanningDate },
        'packs',
      );
      await waitFor(() => expect(writeText).toHaveBeenCalledTimes(1));
      expect(writeText.mock.calls[0][0].endsWith(keepTo)).toBe(true);
      expect(keepTo).toContain(
        lastDay === 'too_soon'
          ? `(shelf life ${rules.shelfLifeDays} days, last day does not count)`
          : `(shelf life ${rules.shelfLifeDays} days, last day counts)`,
      );
      cleanup();
    }
  });

  it('says nothing of the shelf life where no order due now is stopped', async () => {
    mockApi();
    const writeText = clipboard();
    await area('counts', (d) => ({
      ...d,
      shortage: {
        ...d.shortage,
        figures: {
          ...d.shortage.figures,
          blockedOrders: { ...d.shortage.figures.blockedOrders, overdue: 0, today: 0 },
        },
      },
    }));
    await userEvent.click(screen.getByRole('radio', { name: /^A Ask the dock/ }));
    await userEvent.click(screen.getByRole('button', { name: 'Copy a message for the dock' }));
    await waitFor(() => expect(writeText).toHaveBeenCalledTimes(1));
    expect(writeText.mock.calls[0][0]).not.toContain('shelf life');
  });

  it('copies the supplier a message on "Chase the supplier", and offers none on a hold', async () => {
    mockApi();
    const writeText = clipboard();
    const { d, rules } = await area();
    await userEvent.click(screen.getByRole('radio', { name: /^B Chase the supplier/ }));
    await userEvent.click(screen.getByRole('button', { name: 'Copy a message for the supplier' }));
    await waitFor(() => expect(writeText).toHaveBeenCalledTimes(1));
    expect(writeText).toHaveBeenCalledWith(D.briefText(briefFacts(d, 'chase_supplier', rules)!));
    expect(screen.getByRole('textbox', { name: 'The message' })).toHaveValue(writeText.mock.calls[0][0]);
    // Another option chosen: the message shown was for the other call, so it goes.
    await userEvent.click(screen.getByRole('radio', { name: /^C Hold/ }));
    expect(screen.queryByTestId('dock-brief')).toBeNull();
    await userEvent.click(screen.getByRole('radio', { name: /^A Ask the dock/ }));
    expect(screen.getByTestId('dock-brief-status')).toHaveTextContent(/^$/);
    expect(screen.queryByRole('textbox', { name: 'The message' })).toBeNull();
  });

  it('shows the message selected, to copy by hand, where the browser refuses the clipboard', async () => {
    mockApi();
    const writeText = clipboard(true);
    const { d, rules } = await area();
    await userEvent.click(screen.getByRole('radio', { name: /^A Ask the dock/ }));
    await userEvent.click(screen.getByRole('button', { name: 'Copy a message for the dock' }));
    expect(writeText).toHaveBeenCalledTimes(1);
    expect(await screen.findByTestId('dock-brief-status')).toHaveTextContent(
      'This browser did not let the page copy: select the message below and copy it.',
    );
    const box = screen.getByRole('textbox', { name: 'The message' }) as HTMLTextAreaElement;
    expect(box).toHaveValue(D.briefText(briefFacts(d, 'ask_dock', rules)!));
    expect(box).toHaveAttribute('readonly');
    await waitFor(() => expect(box).toHaveFocus());
    expect([box.selectionStart, box.selectionEnd]).toEqual([0, box.value.length]);
  });

  it('stays one press away while the call the decision left is outstanding', async () => {
    mockApi({ startState: 'decided' });
    clipboard();
    const d = await getShortage(EPISODE);
    expect(d.shortage.state).toBe('action_outstanding');
    const chosen = d.shortage.actionOutstanding!.optionId;
    renderUi(
      <QueryClientProvider client={createQueryClient()}>
        <DecisionArea detail={d} timeZone="Europe/London" onRefresh={() => {}} />
      </QueryClientProvider>,
    );
    expect(chosen === 'ask_dock' || chosen === 'chase_supplier').toBe(true);
    expect(within(screen.getByTestId('dock-brief')).getByRole('button')).toHaveTextContent(
      D.copyFor(chosen as D.BriefOption),
    );
  });
});

describe('the message, in words', () => {
  const facts: D.BriefFacts = {
    optionId: 'ask_dock',
    shipmentId: 'a91f55ee-528e-43a5-9dfc-97b445ea05e6',
    purchaseOrders: ['9c2e279b-358d-4d10-88ce-0f309e8a6ee4'],
    supplierName: 'Prairie Crunch Snacks',
    quantity: 117,
    partName: 'Candy Canes (12 ct)',
    committed: '2026-12-13T00:00:00',
    eta: '2026-12-11T00:00:00',
    pastCommitted: false,
    shelfLife: { days: 21, lastDay: 'counts', keepTo: '2027-01-01' },
  };

  it('asks the dock whether the shipment is in, with its dates, and what its expiry must be, under each reading', () => {
    expect(D.briefText(facts)).toBe(
      'Has shipment a91f55ee (purchase order 9c2e279b) from Prairie Crunch Snacks arrived? It carries 117 packs of ' +
        'candy canes, expected Fri 11 Dec 2026 and promised by Sun 13 Dec 2026. If it is in, please check it and tell me the expiry date on the packs. ' +
        "To ship with today's orders the packs must last to Fri 1 Jan 2027 or later (shelf life 21 days, last day counts).",
    );
    expect(D.briefText({ ...facts, shelfLife: { ...facts.shelfLife!, lastDay: 'too_soon' } })).toMatch(
      /To ship with today's orders the packs must last past Fri 1 Jan 2027 \(shelf life 21 days, last day does not count\)\.$/,
    );
  });

  it('asks the supplier when a late shipment will arrive, and to confirm one that is not late yet', () => {
    const chase = { ...facts, optionId: 'chase_supplier' as const, shelfLife: null };
    expect(
      D.briefText({
        ...chase,
        shipmentId: 'd9882c88-e199-4d8b-a7c6-42243814230c',
        purchaseOrders: ['2f68421d-1b40-48d9-ad24-8b4606521a6e'],
        supplierName: 'Cocoa Ridge Chocolatiers',
        quantity: 440,
        committed: '2026-12-09T00:00:00',
        pastCommitted: true,
      }),
    ).toBe(
      'Shipment d9882c88 (purchase order 2f68421d) from Cocoa Ridge Chocolatiers, 440 packs of candy canes, was ' +
        'promised for Wed 9 Dec 2026 and has not been received. When will it arrive?',
    );
    expect(D.briefText(chase)).toBe(
      'Shipment a91f55ee (purchase order 9c2e279b) from Prairie Crunch Snacks, 117 packs of candy canes, is promised ' +
        'for Sun 13 Dec 2026. Can you confirm it will arrive by then?',
    );
  });

  it('names a shipment of several purchase orders by each once, whole where two share their first eight characters', () => {
    expect(D.purchaseOrdersName([])).toBe('');
    expect(D.purchaseOrdersName(['9c2e279b-358d-4d10-88ce-0f309e8a6ee4'])).toBe('purchase order 9c2e279b');
    expect(
      D.purchaseOrdersName([
        '9c2e279b-358d-4d10-88ce-0f309e8a6ee4',
        '2f68421d-1b40-48d9-ad24-8b4606521a6e',
        '68fddb00-c0e5-4780-a22f-ffbf5e3be2cc',
      ]),
    ).toBe('purchase orders 9c2e279b, 2f68421d and 68fddb00');
    expect(
      D.purchaseOrdersName([
        '9c2e279b-358d-4d10-88ce-0f309e8a6ee4',
        '9c2e279b-0000-4000-8000-000000000000',
        '2f68421d-1b40-48d9-ad24-8b4606521a6e',
      ]),
    ).toBe(
      'purchase orders 9c2e279b-358d-4d10-88ce-0f309e8a6ee4, 9c2e279b-0000-4000-8000-000000000000 and 2f68421d',
    );
    expect(D.briefText({ ...facts, purchaseOrders: [] })).toMatch(
      /^Has shipment a91f55ee from Prairie Crunch Snacks arrived\?/,
    );
  });

  it('counts an ingredient with no pack size in its own word', () => {
    expect(
      D.briefText({ ...facts, partName: 'Gingerbread Cookies', quantity: 1200 }).replace(
        /^.*It carries /,
        '',
      ),
    ).toBe(
      '1,200 gingerbread cookies, expected Fri 11 Dec 2026 and promised by Sun 13 Dec 2026. If it is in, please check ' +
        "it and tell me the expiry date on the cookies. To ship with today's orders the cookies must last to Fri 1 Jan " +
        '2027 or later (shelf life 21 days, last day counts).',
    );
  });
});
