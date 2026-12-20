import { readFileSync } from 'node:fs';
import { join } from 'node:path';
import { QueryClientProvider } from '@tanstack/react-query';
import { screen, within } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { describe, expect, it, vi } from 'vitest';
import { getShortage } from '@/api/client';
import { createQueryClient } from '@/api/hooks';
import type { InboundView, ShortageDetail } from '@/api/types';
import { mockApi } from '@/devmock/testing';
import { renderUi } from '@/test/render';
import { NEXT_DECISION, decidedHint, nextAct, recordReceiptOf } from './afterWords';
import { DecisionArea } from './DecisionArea';
import { ProductSteps } from './FixBlock';
import { optionEffect } from './OptionsAndProposal';
import { controlShipment } from './packsWords';
import { effectLines } from './optionWords';
import { Inbound, suggestedShipment } from './ShortagePanel';
import * as P from './words';

/** What a shipment carries of the short ingredient. */
const quantityOf = (d: ShortageDetail, s: InboundView) =>
  s.lines.filter((l) => l.partId === d.shortage.partId).reduce((n, l) => n + l.quantity, 0);

const ui = (node: React.ReactNode) => (
  <QueryClientProvider client={createQueryClient()}>{node}</QueryClientProvider>
);

/** The shortage with one change to its decision issue. */
/** The shipment past its promised date: Cocoa Ridge Chocolatiers' 440 packs, whose receipt leaves ready orders short. */
const LATE = 'd9882c88-e199-4d8b-a7c6-42243814230c';

function withIssue(
  d: ShortageDetail,
  change: Partial<NonNullable<ShortageDetail['shortage']['decisionIssue']>>,
) {
  return { ...d, shortage: { ...d.shortage, decisionIssue: { ...d.shortage.decisionIssue!, ...change } } };
}

describe('beside the Decide button, before the press', () => {
  it('says what the press records and that Contrast contacts nobody, then that it cannot be taken back', async () => {
    mockApi();
    const d = await getShortage('se-1-PART001-1');
    renderUi(ui(<DecisionArea detail={d} timeZone="Europe/London" onRefresh={() => {}} />));
    const note = screen.getByTestId('decide-note');
    expect(note).toHaveTextContent(
      'This records your choice in Supply Chain Orchestrator. Contrast contacts nobody: the call to the dock is yours. A decision cannot be taken back.',
    );
    await userEvent.click(screen.getByRole('radio', { name: /^B Chase the supplier/ }));
    expect(note).toHaveTextContent('the call to the supplier is yours.');
    await userEvent.click(screen.getByRole('radio', { name: /^C Hold/ }));
    expect(note).toHaveTextContent(
      /^This records your choice in Supply Chain Orchestrator\. Contrast contacts nobody\. A decision cannot be taken back\. This is practice: Reset this workspace puts everything back\.$/,
    );
    expect(screen.getByTestId('decide-button')).toHaveAccessibleDescription(note.textContent!);
  });

  it('says that Reset this workspace puts everything back only where the workspace can be reset', async () => {
    mockApi();
    const d = await getShortage('se-1-PART001-1');
    const view = renderUi(ui(<DecisionArea detail={d} timeZone="Europe/London" onRefresh={() => {}} />));
    expect(screen.getByTestId('decide-note')).toHaveTextContent(
      'A decision cannot be taken back. This is practice: Reset this workspace puts everything back.',
    );
    view.unmount();
    renderUi(
      ui(
        <DecisionArea
          detail={{ ...d, context: { ...d.context, readOnly: true } }}
          timeZone="Europe/London"
          onRefresh={() => {}}
        />,
      ),
    );
    expect(screen.getByTestId('decide-note')).not.toHaveTextContent('Reset this workspace');
  });
});

describe('beside the options', () => {
  it("joins the rules' pick and the table's marked row in one line, with the marked row's own figures", async () => {
    mockApi();
    const d = await getShortage('se-1-PART001-1');
    // On the supplied data the pick names the marked shipment itself; here it names the late one.
    const options = d.shortage.decisionIssue!.options.map((o) =>
      o.optionId === d.evidence.rulesPick ? { ...o, shipmentId: LATE } : o,
    );
    renderUi(
      ui(<DecisionArea detail={withIssue(d, { options })} timeZone="Europe/London" onRefresh={() => {}} />),
    );
    const join = screen.getByTestId('options-join');
    expect(join).toHaveTextContent(
      /^Asking the dock or the supplier costs nothing and reserves nothing; receiving the packs is a separate step\. Prairie Crunch Snacks' 117 packs of candy canes, expected today, would by themselves free the 3 orders due now, with none becoming short\.$/,
    );
    // Under the options' heading, before the first card.
    const heading = screen.getByRole('heading', {
      name: "Options the rules produce, kept in Supply Chain Orchestrator's issue analysis",
    });
    expect(heading.compareDocumentPosition(join) & Node.DOCUMENT_POSITION_FOLLOWING).toBeTruthy();
    expect(
      join.compareDocumentPosition(screen.getByTestId('option-cards')) & Node.DOCUMENT_POSITION_FOLLOWING,
    ).toBeTruthy();
  });

  it("marks the rules' pick for the tour, on its tag", async () => {
    mockApi();
    const d = await getShortage('se-1-PART001-1');
    renderUi(ui(<DecisionArea detail={d} timeZone="Europe/London" onRefresh={() => {}} />));
    const tags = document.querySelectorAll('[data-kit-tour="shortage-pick"]');
    expect(tags).toHaveLength(1);
    expect(tags[0]).toHaveTextContent('Recommended by the rules');
    expect(tags[0].closest(`[data-testid="option-${d.evidence.rulesPick}"]`)).not.toBeNull();
  });

  it('says nothing of the kind where the pick is the marked shipment itself', async () => {
    mockApi();
    const d = await getShortage('se-1-PART001-1');
    const marked = suggestedShipment(d.evidence.inbound)!;
    const options = d.shortage.decisionIssue!.options.map((o) =>
      o.optionId === d.evidence.rulesPick ? { ...o, shipmentId: marked.shipmentId } : o,
    );
    renderUi(
      ui(<DecisionArea detail={withIssue(d, { options })} timeZone="Europe/London" onRefresh={() => {}} />),
    );
    expect(screen.queryByTestId('options-join')).toBeNull();
  });
});

describe('after the decision', () => {
  it('greys the other cards and labels the chosen one with its time, and names one next step', async () => {
    mockApi({ startState: 'decided' });
    const supplied = await getShortage('se-1-PART001-1');
    expect(supplied.shortage.state).toBe('action_outstanding');
    // On the supplied data the dock is asked about the marked shipment itself; here about the late one.
    const chosen = supplied.shortage.decisionIssue!.chosen!.optionId;
    const d = withIssue(supplied, {
      options: supplied.shortage.decisionIssue!.options.map((o) =>
        o.optionId === chosen ? { ...o, shipmentId: LATE } : o,
      ),
    });
    const onShow = vi.fn();
    renderUi(
      ui(<DecisionArea detail={d} timeZone="Europe/London" onRefresh={() => {}} onRecordShipment={onShow} />),
    );
    const card = screen.getByTestId(`option-${chosen}`);
    expect(within(card).getByTestId('your-decision')).toHaveTextContent(/^Your decision$/);
    for (const o of d.shortage.decisionIssue!.options.filter((x) => x.optionId !== chosen))
      expect(screen.getByTestId(`option-${o.optionId}`).querySelector('.sh-option-greyed')).not.toBeNull();
    for (const r of screen.getAllByRole('radio')) expect(r).toBeDisabled();
    // The decided shipment would leave ready orders short when received: the solid step still follows the decision, and
    // the table's marked row, the one that frees orders with none becoming short, stands beside it as a quiet button.
    const option = d.shortage.decisionIssue!.options.find((o) => o.optionId === chosen)!;
    const decided = d.evidence.inbound.find((s) => s.shipmentId === option.shipmentId)!;
    expect(decided.whatItFrees.ordersLost).toBeGreaterThan(0);
    const marked = suggestedShipment(d.evidence.inbound)!;
    expect(marked.shipmentId).not.toBe(decided.shipmentId);
    // The first line after the decided one says the act the decision leaves to the reader, in one line; the solid
    // button records the shipment the dock is asked about, and the quiet one beside it the marked row's.
    expect(screen.getByTestId('next-line')).toHaveTextContent(
      /^Next: ask the dock yourself, then record the receipt when the shipment is in\. The decision sent no message and released no order\.$/,
    );
    const next = screen.getByTestId('next-step');
    expect(next).toHaveAttribute('data-variant', 'filled');
    expect(next).toHaveTextContent(/^Record receipt of the late 440 packs$/);
    const other = screen.getByTestId('next-step-other');
    expect(marked.supplierName).toBe('Prairie Crunch Snacks');
    expect(other).toHaveAttribute('data-variant', 'default');
    expect(other).toHaveTextContent(/^Record receipt of today's 117 packs$/);
    // Each button's name says whose shipment it records, starting with the words it shows.
    expect(next).toHaveAccessibleName('Record receipt of the late 440 packs from Cocoa Ridge Chocolatiers');
    expect(other).toHaveAccessibleName("Record receipt of today's 117 packs from Prairie Crunch Snacks");
    // Above them, one sentence says why the marked row stands beside the decided shipment, in the marked row's words.
    expect(screen.getByTestId('next-why')).toHaveTextContent(
      /^Received alone, Cocoa Ridge Chocolatiers' 440 packs of candy canes would make 9 ready orders short; Prairie Crunch Snacks' 117 would free the 3 orders due now, with none becoming short\.$/,
    );
    // A screen reader hears that sentence with the quiet button it explains.
    expect(other).toHaveAccessibleDescription(screen.getByTestId('next-why').textContent ?? '');
    await userEvent.click(next);
    expect(onShow).toHaveBeenCalledWith(decided.shipmentId);
    await userEvent.click(other);
    expect(onShow).toHaveBeenLastCalledWith(marked.shipmentId);
    // The step is one long sentence: on a narrow screen its words wrap inside the button, which never grows wider
    // than the view and so never widens the page.
    expect(next).toHaveClass('sh-next-step');
    const css = readFileSync(join(process.cwd(), 'src/panels/shortage/shortage.css'), 'utf8');
    expect(css).toMatch(/\.sh-next-step \{[^}]*max-width: 100%;/);
    expect(css).toMatch(/\.sh-next-step \.mantine-Button-label \{[^}]*white-space: normal;/);
  });

  it('points at the decided shipment itself, named, where receiving it leaves no ready order short', async () => {
    mockApi({ startState: 'decided' });
    const d = await getShortage('se-1-PART001-1');
    const chosen = d.shortage.decisionIssue!.chosen!.optionId;
    const option = d.shortage.decisionIssue!.options.find((o) => o.optionId === chosen)!;
    const inbound = d.evidence.inbound.map((s) =>
      s.shipmentId === option.shipmentId
        ? { ...s, whatItFrees: { ...s.whatItFrees, ordersLost: 0, basketsLost: 0, lostByPart: [] } }
        : s,
    );
    const decided = inbound.find((s) => s.shipmentId === option.shipmentId)!;
    const onShow = vi.fn();
    renderUi(
      ui(
        <DecisionArea
          detail={{ ...d, evidence: { ...d.evidence, inbound } }}
          timeZone="Europe/London"
          onRefresh={() => {}}
          onRecordShipment={onShow}
        />,
      ),
    );
    const next = screen.getByTestId('next-step');
    expect(next).toHaveTextContent(
      recordReceiptOf(controlShipment(d, decided), 'packs', quantityOf(d, decided)),
    );
    expect(decided.supplierName).toBe('Prairie Crunch Snacks');
    expect(next).toHaveTextContent(/^Record receipt of today's 117 packs$/);
    expect(screen.queryByTestId('next-why')).toBeNull();
    expect(screen.getByTestId('next-line')).toHaveTextContent(
      /^Next: ask the dock yourself, then record the receipt when the shipment is in\. The decision sent no message and released no order\.$/,
    );
    await userEvent.click(next);
    expect(onShow).toHaveBeenCalledWith(decided.shipmentId);
  });

  it("offers today's release after a hold, and where receipts are not recorded here", async () => {
    mockApi({ startState: 'decided' });
    const d = await getShortage('se-1-PART001-1');
    const readOnly = { ...d, context: { ...d.context, readOnly: true } };
    renderUi(
      ui(
        <DecisionArea
          detail={readOnly}
          timeZone="Europe/London"
          onRefresh={() => {}}
          onRecordShipment={vi.fn()}
        />,
      ),
    );
    const next = screen.getByTestId('next-step');
    expect(next).toHaveTextContent("Review today's release");
    expect(next).toHaveTextContent(P.NEXT_REVIEW_RELEASE);
    expect(screen.getByTestId('next-line')).toHaveTextContent(
      /^Next: ask the dock yourself, and review today's release\. The decision sent no message and released no order\.$/,
    );
    expect(next).toHaveAttribute('href', expect.stringMatching(/^#\//));
  });

  it('keeps the saving line beside the Decide button, never above it', async () => {
    mockApi();
    const d = await getShortage('se-1-PART001-1');
    renderUi(
      ui(
        <DecisionArea
          detail={withIssue(d, { state: 'deciding' })}
          timeZone="Europe/London"
          onRefresh={() => {}}
        />,
      ),
    );
    const row = screen.getByRole('group', { name: 'Decide' }).parentElement!;
    const kids = [...row.children];
    expect(kids[0]).toContainElement(screen.getByRole('button', { name: /^Decide/ }));
    expect(kids[1]).toHaveTextContent('Saving your decision in Supply Chain Orchestrator.');
  });
});

describe("an option's gains and costs", () => {
  /** A card's two lines as the reader sees them. */
  const lines = (id: string) => [
    screen.getByTestId(`option-gains-${id}`).textContent,
    screen.getByTestId(`option-costs-${id}`).textContent,
  ];

  it("stand on every card, worked out from the answer: the shipment's effect, or the orders that stay blocked", async () => {
    mockApi();
    const d = await getShortage('se-1-PART001-1');
    renderUi(ui(<DecisionArea detail={d} timeZone="Europe/London" onRefresh={() => {}} />));
    const { overdue, today } = d.shortage.figures.blockedOrders;
    const dueNow = overdue + today;
    const options = d.shortage.decisionIssue!.options;
    expect(options.map((o) => o.optionId)).toEqual(['ask_dock', 'chase_supplier', 'hold_review']);
    for (const o of options.filter((x) => x.optionId !== 'hold_review')) {
      const e = optionEffect(o)!;
      expect(e, `the answer gives ${o.optionId} an effect`).not.toBeNull();
      const words = effectLines(e, dueNow);
      expect(lines(o.optionId)).toEqual([`Gains: ${words.gains}`, `Costs: ${words.costs}`]);
      // Gained, lost and net together, from the option's own figures.
      expect(lines(o.optionId)[0]).toContain(`${e.ordersGained} more orders ready`);
      expect(lines(o.optionId)[0]).toContain(`(net\u00a0+${e.netOrders})`);
      expect(lines(o.optionId)[1]).toBe(
        e.ordersLost === 0
          ? 'Costs: none.'
          : `Costs: ${e.ordersLost} ready orders short of gingerbread cookies.`,
      );
      expect(screen.getByRole('radio', { name: new RegExp(`^${o.letter} `) })).toHaveAccessibleDescription(
        new RegExp(`Gains: if received, ${e.ordersGained} more orders ready.*Costs: `),
      );
    }
    // The 117 packs cost nothing and the 440 cost ready orders: "none" stands where the cost of the other stands.
    expect(lines('ask_dock')[1]).toBe('Costs: none.');
    expect(lines('chase_supplier')[1]).toMatch(/^Costs: \d+ ready orders short of gingerbread cookies\.$/);
    expect(lines('hold_review')).toEqual([
      'Gains: none (the plan stays as it is).',
      `Costs: ${dueNow} orders due now stay blocked; no ready order lost.`,
    ]);
    // The old effect sentence is gone from the cards.
    expect(screen.getByTestId('option-cards')).not.toHaveTextContent('If received:');
  });

  it("take the shipment's effect from the evidence where the option leaves it out, and never invent a figure", async () => {
    mockApi();
    const answer = await getShortage('se-1-PART001-1');
    const bare = withIssue(answer, {
      options: answer.shortage.decisionIssue!.options.map((o) => ({ ...o, effect: null })),
    });
    const view = renderUi(ui(<DecisionArea detail={bare} timeZone="Europe/London" onRefresh={() => {}} />));
    const pick = answer.shortage.decisionIssue!.options.find((o) => o.optionId === 'ask_dock')!;
    const own = answer.evidence.inbound.find((s) => s.shipmentId === pick.shipmentId)!.whatItFrees;
    expect(lines('ask_dock')[0]).toContain(`${own.ordersGained} more orders ready`);
    // A shipment whose effect is not worked out says so, with no figure; one being worked out says that.
    const notComputed = (calculating: boolean) =>
      withIssue(answer, {
        options: answer.shortage.decisionIssue!.options.map((o) =>
          o.effect ? { ...o, effect: { ...o.effect, computed: false, calculating } } : o,
        ),
      });
    view.rerender(
      ui(<DecisionArea detail={notComputed(false)} timeZone="Europe/London" onRefresh={() => {}} />),
    );
    expect(lines('chase_supplier')).toEqual([
      'Gains: not calculated for this shipment.',
      'Costs: not calculated for this shipment.',
    ]);
    view.rerender(
      ui(<DecisionArea detail={notComputed(true)} timeZone="Europe/London" onRefresh={() => {}} />),
    );
    expect(lines('ask_dock')).toEqual(['Gains: being worked out.', 'Costs: being worked out.']);
    expect(optionEffect({ ...pick, effect: { ...pick.effect!, computed: false } })).toBeNull();
  });

  it('are left off a card that is not open for this decision', async () => {
    mockApi();
    const answer = await getShortage('se-1-PART001-1');
    const d = withIssue(answer, {
      options: answer.shortage.decisionIssue!.options.map((o) =>
        o.optionId === 'chase_supplier' ? { ...o, legal: false, shipmentId: null, effect: null } : o,
      ),
    });
    renderUi(ui(<DecisionArea detail={d} timeZone="Europe/London" onRefresh={() => {}} />));
    expect(screen.queryByTestId('option-gains-chase_supplier')).toBeNull();
    expect(screen.getByTestId('option-chase_supplier')).toHaveTextContent('Not open for this decision.');
    expect(screen.getByTestId('option-gains-ask_dock')).toBeInTheDocument();
  });

  it('are left off every card with its dates, all greyed alike, while the proposal is older than the evidence', async () => {
    mockApi();
    const answer = await getShortage('se-1-PART001-1');
    const d = { ...answer, evidence: { ...answer.evidence, evidenceChanged: true } };
    renderUi(ui(<DecisionArea detail={d} timeZone="Europe/London" onRefresh={() => {}} />));
    expect(screen.getByTestId('evidence-changed')).toHaveTextContent('Evidence changed since this proposal');
    for (const o of answer.shortage.decisionIssue!.options) {
      expect(screen.queryByTestId(`option-gains-${o.optionId}`)).toBeNull();
      expect(screen.queryByTestId(`option-costs-${o.optionId}`)).toBeNull();
      expect(screen.getByTestId(`option-dates-${o.optionId}`)).toBeEmptyDOMElement();
      expect(screen.getByTestId(`option-${o.optionId}`).firstElementChild).toHaveClass('sh-option-greyed');
    }
  });
});

describe('the table of undelivered shipments', () => {
  const effect = (gained: number, lost: number): InboundView['whatItFrees'] => ({
    computed: true,
    ordersGained: gained,
    gainedDueNow: null,
    basketsGained: gained,
    ordersLost: lost,
    basketsLost: lost,
    netOrders: gained - lost,
    netBaskets: gained - lost,
    basis: 'verified_receipt_with_expiry',
  });

  it('says when a receipt is recorded, and marks the row that frees the most orders with none becoming short', async () => {
    mockApi();
    const d = await getShortage('se-1-PART001-1');
    const inbound = d.evidence.inbound.map((s, i) => ({
      ...s,
      whatItFrees: i === 1 ? effect(56, 0) : i === 2 ? effect(40, 0) : effect(113, 10),
    }));
    const detail = { ...d, evidence: { ...d.evidence, inbound } };
    expect(suggestedShipment(inbound)?.shipmentId).toBe(inbound[1].shipmentId);
    renderUi(ui(<Inbound detail={detail} onRecord={() => {}} carrier={false} />));
    expect(screen.getByTestId('receipt-when')).toHaveTextContent(
      'Record a receipt only when the packs are really in: the plan then counts them as stock.',
    );
    const marked = screen.getAllByTestId('suggested-shipment');
    expect(marked).toHaveLength(1);
    expect(screen.getByTestId(`inbound-${inbound[1].shipmentId}`)).toContainElement(marked[0]);
    expect(marked[0]).toHaveTextContent('Frees 56 orders; none become short');
  });

  it('names the orders due now where the answer says the shipment frees all of them', () => {
    expect(P.suggestedRow({ ordersGained: 56, gainedDueNow: 3, dueNow: 3 })).toBe(
      'Frees the 3 orders due now; none become short',
    );
    expect(P.suggestedRow({ ordersGained: 56, gainedDueNow: 2, dueNow: 3 })).toBe(
      'Frees 56 orders; none become short',
    );
  });

  it('marks no row when every shipment makes a ready order short', async () => {
    mockApi();
    const d = await getShortage('se-1-PART001-1');
    const inbound = d.evidence.inbound.map((s) => ({ ...s, whatItFrees: effect(113, 10) }));
    expect(suggestedShipment(inbound)).toBeNull();
  });

  it('says "Calculating." in a cell whose effect is still being worked out, never an empty cell', async () => {
    mockApi();
    const d = await getShortage('se-1-PART001-1');
    const inbound = d.evidence.inbound.map((s) => ({
      ...s,
      whatItFrees: {
        ...s.whatItFrees,
        computed: false,
        calculating: true,
        ordersGained: null,
        ordersLost: null,
        netOrders: null,
        netBaskets: null,
        basketsGained: null,
        basketsLost: null,
      },
    }));
    renderUi(
      ui(
        <Inbound
          detail={{ ...d, evidence: { ...d.evidence, inbound } }}
          onRecord={() => {}}
          carrier={false}
        />,
      ),
    );
    for (const s of inbound)
      expect(screen.getByTestId(`received-alone-${s.shipmentId}`)).toHaveTextContent('Calculating.');
  });
});

describe("the product's three steps", () => {
  it("stand on one line of short names, with the issue's id, the process's name and the sign-in note in the record", async () => {
    mockApi();
    const d = await getShortage('se-1-PART001-1');
    renderUi(
      ui(<ProductSteps detail={d} worklistUrl="https://example.test/worklist" timeZone="Europe/London" />),
    );
    const steps = screen.getByTestId('product-steps');
    expect(screen.getByTestId('product-step-raise')).toHaveTextContent(/^Issue raised(Done)?$/);
    expect(screen.getByTestId('product-step-analyse')).toHaveTextContent(/^Analysed(Done)?$/);
    expect(screen.getByTestId('product-step-task')).toHaveTextContent(/^Decision task \d+Open$/);
    expect(steps).not.toHaveTextContent('Contrast.BP');
    expect(steps).not.toHaveTextContent(/CONTRAST-/);
    expect(screen.queryByTestId('product-steps-sign-in')).toBeNull();
    await userEvent.click(screen.getByTestId('product-record-open'));
    const places = screen.getByTestId('product-places');
    expect(within(places).getByTestId('product-place-raise')).toHaveTextContent(
      /Issue (raised by its Business KPI|created through its issue API)/,
    );
    expect(within(places).getByTestId('product-place-analyse')).toHaveTextContent(/^Analysed by /);
    expect(within(places).getByTestId('open-worklist')).toHaveAttribute(
      'href',
      'https://example.test/worklist',
    );
    expect(within(places).getByTestId('product-steps-sign-in')).toBeInTheDocument();
  });
});

/** The supplied decided shortage, decided instead as `optionId` (the product's sentence kept: it is the answer's own). */
function decidedAs(
  d: ShortageDetail,
  optionId: 'ask_dock' | 'chase_supplier' | 'hold_review',
): ShortageDetail {
  const issue = d.shortage.decisionIssue!;
  return {
    ...d,
    shortage: {
      ...d.shortage,
      actionOutstanding: { ...d.shortage.actionOutstanding!, optionId },
      decisionIssue: { ...issue, chosen: { ...issue.chosen!, optionId } },
    },
  };
}

describe('after a decision: one line and one solid button', () => {
  const lineOf = (optionId: 'ask_dock' | 'chase_supplier' | 'hold_review') =>
    `${nextAct(optionId, 'record-receipt')} The decision sent no message and released no order.`;

  it('after asking the dock: the act in bold, what the decision did not do, and the receipt as the solid button', async () => {
    mockApi({ startState: 'decided' });
    const d = decidedAs(await getShortage('se-1-PART001-1'), 'ask_dock');
    const option = d.shortage.decisionIssue!.options.find((o) => o.optionId === 'ask_dock')!;
    const ship = d.evidence.inbound.find((s) => s.shipmentId === option.shipmentId)!;
    expect(ship.whatItFrees.ordersLost ?? 0).toBe(0);
    const onShow = vi.fn();
    renderUi(
      ui(<DecisionArea detail={d} timeZone="Europe/London" onRefresh={() => {}} onRecordShipment={onShow} />),
    );
    const line = screen.getByTestId('next-line');
    expect(line.textContent).toBe(
      'Next: ask the dock yourself, then record the receipt when the shipment is in. The decision sent no message and released no order.',
    );
    expect(line.textContent).toBe(lineOf('ask_dock'));
    // Two beats: the act in weight 600, the rest of the line in the regular weight.
    const act = screen.getByTestId('next-line-act');
    expect(act.textContent).toBe(
      'Next: ask the dock yourself, then record the receipt when the shipment is in.',
    );
    expect(getComputedStyle(act).fontWeight).toBe('600');
    expect(getComputedStyle(line).fontWeight).toBe('400');
    // The old paragraph about the call is gone: the line says it.
    expect(screen.queryByTestId('decided-after')).toBeNull();
    expect(screen.getByTestId('decision-area')).not.toHaveTextContent(/Contrast has not contacted/);
    // The one solid button names the receipt of the shipment the dock is asked about, as the packs control names it.
    const next = screen.getByTestId('next-step');
    expect(next).toHaveAttribute('data-variant', 'filled');
    expect(next.textContent).toBe(recordReceiptOf(controlShipment(d, ship), 'packs', quantityOf(d, ship)));
    expect(next).toHaveAccessibleDescription(line.textContent!);
    // Beside it, in the same row, the message to copy for the dock.
    const row = screen.getByTestId('after-row');
    expect(row).toHaveClass('sh-after-row');
    expect(within(row).getByTestId('dock-brief-copy')).toHaveTextContent('Copy a message for the dock');
    expect(row.firstElementChild).toBe(next);
    await userEvent.click(next);
    expect(onShow).toHaveBeenCalledWith(ship.shipmentId);
    // What asks for a new decision now stands in the Decided line's explanation, after what its time is.
    const decidedLine = screen.getByTestId('decided-line');
    const hintText = document.getElementById(
      decidedLine.getAttribute('aria-describedby')!.split(' ').at(-1)!,
    )!;
    expect(hintText).toHaveAttribute('data-kit-hint-text');
    expect(hintText.textContent).toBe(decidedHint);
    expect(hintText.textContent).toContain(NEXT_DECISION);
  });

  it('after chasing the supplier: asks the supplier, records the late shipment, and offers the marked row quietly beside it', async () => {
    mockApi({ startState: 'decided' });
    const supplied = await getShortage('se-1-PART001-1');
    const d = decidedAs(
      withIssue(supplied, {
        options: supplied.shortage.decisionIssue!.options.map((o) =>
          o.optionId === 'chase_supplier' ? { ...o, shipmentId: LATE } : o,
        ),
      }),
      'chase_supplier',
    );
    renderUi(
      ui(
        <DecisionArea detail={d} timeZone="Europe/London" onRefresh={() => {}} onRecordShipment={vi.fn()} />,
      ),
    );
    expect(screen.getByTestId('next-line').textContent).toBe(
      'Next: ask the supplier yourself, then record the receipt when the shipment is in. The decision sent no message and released no order.',
    );
    expect(screen.getByTestId('next-line-act').textContent).toBe(
      'Next: ask the supplier yourself, then record the receipt when the shipment is in.',
    );
    expect(screen.queryByTestId('decided-after')).toBeNull();
    // Receiving the late shipment alone would make ready orders short: the solid button still follows the decision, the
    // marked row stands beside it as a quiet button, and the one sentence above them says why.
    const marked = suggestedShipment(d.evidence.inbound)!;
    const late = d.evidence.inbound.find((s) => s.shipmentId === LATE)!;
    const next = screen.getByTestId('next-step');
    expect(next).toHaveAttribute('data-variant', 'filled');
    expect(next.textContent).toBe(recordReceiptOf(controlShipment(d, late), 'packs', quantityOf(d, late)));
    const other = screen.getByTestId('next-step-other');
    expect(other).toHaveAttribute('data-variant', 'default');
    expect(other.textContent).toBe(
      recordReceiptOf(controlShipment(d, marked), 'packs', quantityOf(d, marked)),
    );
    expect(screen.getByTestId('next-why')).toHaveTextContent(
      /^Received alone, .+ would make \d+ ready orders? short; /,
    );
    expect(within(screen.getByTestId('after-row')).getByTestId('dock-brief-copy')).toHaveTextContent(
      'Copy a message for the supplier',
    );
  });

  it("after a hold: today's release as the solid button, and review again tomorrow", async () => {
    mockApi({ startState: 'decided' });
    const d = decidedAs(await getShortage('se-1-PART001-1'), 'hold_review');
    renderUi(
      ui(
        <DecisionArea detail={d} timeZone="Europe/London" onRefresh={() => {}} onRecordShipment={vi.fn()} />,
      ),
    );
    const line = screen.getByTestId('next-line');
    expect(line.textContent).toBe(
      "Next: review today's release, and look at this shortage again tomorrow. The decision sent no message and released no order.",
    );
    expect(screen.getByTestId('next-line-act').textContent).toBe(
      "Next: review today's release, and look at this shortage again tomorrow.",
    );
    expect(screen.queryByTestId('decided-after')).toBeNull();
    const next = screen.getByTestId('next-step');
    expect(next).toHaveAttribute('data-variant', 'filled');
    expect(next.textContent).toBe(P.NEXT_REVIEW_RELEASE);
    expect(next).toHaveAccessibleDescription(line.textContent!);
    expect(screen.queryByTestId('next-why')).toBeNull();
    // A hold leaves no call to make, so nothing to copy.
    expect(screen.queryByTestId('dock-brief')).toBeNull();
  });
});
