import { QueryClientProvider } from '@tanstack/react-query';
import { act, fireEvent, screen, waitFor, within } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { afterEach, describe, expect, it, vi } from 'vitest';
import { getBoard, getShortage } from '@/api/client';
import { clockTime, count, daysBetween, sentenceDate } from '@/api/format';
import { createQueryClient, keys } from '@/api/hooks';
import { productRecordsOf, type DecisionIssueNow, type ShortageDetail } from '@/api/types';
import * as W from '@/api/words';
import { reference } from '@/devmock/reference';
import { gate, mockApi } from '@/devmock/testing';
import { SWITCH_SENTENCES } from '@/panels/drawer/words';
import { axeViolations } from '@/test/a11y';
import { renderUi } from '@/test/render';
import { DecisionArea } from './DecisionArea';
import { adviceOf, adviceRuleOf, FixBlock, firstLateShipment, productSteps, ProductSteps } from './FixBlock';
import { optionsHeading, ProposalBlock } from './OptionsAndProposal';
import { inboundStatus, inboundStatusInSentence } from './inbound';
import {
  HELD_CHECK_SECONDS,
  boardLineOf,
  heldView,
  lineOf,
  ReReview,
  Inbound,
  ShortagePanel,
  WAIT_NOTE_SECONDS,
} from './ShortagePanel';
import * as A from './actionWords';
import { actionSentence, leadOf } from './proposal';
import * as V from './viewWords';
import * as P from './words';
import { decisionSaved, issueDetail, nextAct } from './afterWords';
import counted from './packs-counts.json';

const EPISODE = 'se-1-PART001-1';
const WORKLIST = 'https://product.example/csp/sc/worklist';

/** The Friday shortage of candy canes as the mock answers it while its decision is awaited. */
async function friday(): Promise<ShortageDetail> {
  mockApi();
  return getShortage(EPISODE);
}

/** The times and the process's name a test sets on an issue, which the answer gives on the issue's steps. */
type IssueChanges = Partial<DecisionIssueNow> & {
  raisedAt?: string | null;
  analysedAt?: string | null;
  analysisProcess?: string | null;
};

/** The issue with a test's changes, the step times and the process's name set on its steps. */
function changed(issue: DecisionIssueNow, c: IssueChanges = {}): DecisionIssueNow {
  const { raisedAt, analysedAt, analysisProcess, ...rest } = c;
  const steps = rest.productSteps ?? issue.productSteps;
  return {
    ...issue,
    ...rest,
    productSteps: {
      ...steps,
      raise: raisedAt === undefined ? steps.raise : { ...steps.raise, at: raisedAt },
      analyse: {
        ...steps.analyse,
        ...(analysedAt === undefined ? {} : { at: analysedAt }),
        ...(analysisProcess === undefined ? {} : { processName: analysisProcess }),
      },
    },
  };
}

type Changes = {
  issue?: IssueChanges | null;
  shortage?: Partial<ShortageDetail['shortage']> & Record<string, unknown>;
  kind?: ShortageDetail['context']['kind'];
  evidenceChanged?: boolean;
};

/** The same answer with its decision issue, episode or workspace changed as a test needs. */
function answer(d: ShortageDetail, c: Changes = {}): ShortageDetail {
  const issue =
    c.issue === null ? null : d.shortage.decisionIssue ? changed(d.shortage.decisionIssue, c.issue) : null;
  return {
    ...d,
    context: { ...d.context, kind: c.kind ?? d.context.kind },
    shortage: { ...d.shortage, ...c.shortage, decisionIssue: issue } as ShortageDetail['shortage'],
    evidence: { ...d.evidence, evidenceChanged: c.evidenceChanged ?? d.evidence.evidenceChanged },
  };
}

/** The block under the heading, the re-review lines and the decision area for one answer, as the panel draws them. */
function showLoop(detail: ShortageDetail, { worklistUrl = null as string | null, held = false } = {}) {
  return renderUi(
    <QueryClientProvider client={createQueryClient()}>
      <main>
        <ReReview detail={detail} />
        <FixBlock detail={detail} worklistUrl={worklistUrl} timeZone="Europe/London" held={held} />
        <Inbound detail={detail} onRecord={() => {}} carrier={false} />
        <DecisionArea detail={detail} timeZone="Europe/London" onRefresh={() => {}} held={held} />
      </main>
    </QueryClientProvider>,
  );
}

/**
 * The whole panel on the mock, with the answer of GET /shortages/{episodeId} passed through `edit` (changed between
 * reads by the test) and
 * the answer of GET /workspace given the worklist's address when one is named. Counts the shortage's reads.
 */
function showPanel(
  edit: { current: (d: ShortageDetail) => ShortageDetail },
  worklist: string | null = null,
  hold?: () => Promise<void> | undefined,
) {
  const { calls } = mockApi();
  const inner = globalThis.fetch;
  const reads = { shortage: 0, analyse: 0 };
  vi.stubGlobal('fetch', async (input: RequestInfo | URL, init?: RequestInit) => {
    const r = await inner(input, init);
    const url = typeof input === 'string' || input instanceof URL ? String(input) : input.url;
    const path = new URL(url, 'http://localhost').pathname;
    const method = (init?.method ?? 'GET').toUpperCase();
    if (method === 'GET' && path.endsWith(`/shortages/${EPISODE}`)) await hold?.();
    if (path.endsWith(`/shortages/${EPISODE}/analyse`)) reads.analyse += 1;
    if (method !== 'GET') return r;
    if (path.endsWith(`/shortages/${EPISODE}`)) {
      reads.shortage += 1;
      const d = edit.current((await r.json()) as ShortageDetail);
      return new Response(JSON.stringify(d), { status: r.status, headers: r.headers });
    }
    if (path.endsWith('/workspace') && worklist) {
      const info = await r.json();
      info.links = { ...info.links, worklist };
      return new Response(JSON.stringify(info), { status: r.status, headers: r.headers });
    }
    return r;
  });
  const client = createQueryClient();
  const view = renderUi(
    <QueryClientProvider client={client}>
      <ShortagePanel episodeId={EPISODE} />
    </QueryClientProvider>,
  );
  return { ...view, reads, calls, client };
}

/** Each of the product's three steps as the line shows it: its label, its status and its state in words. */
const stepsShown = () =>
  ['raise', 'analyse', 'task'].map((step) => {
    const el = screen.getByTestId(`product-step-${step}`);
    return [
      el.getAttribute('data-status'),
      el.querySelector('.sh-step-label')!.textContent,
      el.querySelector('.sh-step-state')!.textContent,
    ];
  });

afterEach(() => {
  vi.useRealTimers();
  vi.restoreAllMocks();
  vi.unstubAllGlobals();
});

describe('the block under the heading: both sides of the fix, the pick and the way to Decide', () => {
  it('puts the advice, the result, the options, the steps and the packs control under the title, then four closed headings', async () => {
    showPanel({ current: (x) => x });
    const heading = await screen.findByRole('heading', {
      name: 'Candy canes: short. 3 orders due now blocked.',
    });
    const block = await screen.findByTestId('shortage-fix');
    const order = [
      heading,
      screen.getByTestId('shortage-action'),
      screen.getByTestId('shortage-result'),
      screen.getByTestId('option-ask_dock'),
      screen.getByTestId('product-steps'),
      await screen.findByTestId('packs'),
      screen.getByTestId('fold-stock'),
      screen.getByTestId('fold-shipments'),
      screen.getByTestId('fold-figures'),
      screen.getByTestId('fold-ranked'),
      screen.getByTestId('shortage-foot'),
    ];
    // The option cards are the decision area's own controls.
    expect(screen.getByTestId('decision-area')).toContainElement(screen.getByTestId('option-ask_dock'));
    for (let i = 1; i < order.length; i++)
      expect(order[i - 1].compareDocumentPosition(order[i]) & Node.DOCUMENT_POSITION_FOLLOWING).toBeTruthy();
    // The state line is joined to the title; the advice leads the body, then the result of a receipt, then the options
    // with their Decide button directly under the tiles, then the product's steps and the packs control.
    expect(within(heading).getByTestId('shortage-state-line')).toHaveTextContent('3 orders due now blocked.');
    const body = screen.getByTestId('shortage-action').parentElement!;
    expect(body.children[0]).toBe(screen.getByTestId('shortage-action'));
    expect(body.children[1]).toBe(screen.getByTestId('shortage-result'));
    expect(body.children[2]).toContainElement(screen.getByTestId('decision-area'));
    expect(body.children[3]).toBe(screen.getByTestId('product-steps'));
    expect(body.children[4]).toBe(screen.getByTestId('packs'));
    expect(body.children[5]).toBe(screen.getByTestId('shortage-folds'));
    // The figures, the shipments and the working sentence are under their closed headings.
    expect(screen.getByTestId('fold-figures')).toContainElement(
      screen.getByRole('table', { name: W.ORDERS_IT_BLOCKS }),
    );
    expect(screen.getByTestId('fold-ranked')).toContainElement(block);
    expect(await axeViolations(document.body)).toEqual([]);
  });

  it("gives the first shipment past its promised date's gain and cost together, the cost named", async () => {
    const d = await friday();
    const ship = firstLateShipment(d)!;
    expect(ship.pastCommitted).toBe(true);
    expect(d.evidence.inbound.find((s) => s.pastCommitted)).toBe(ship);
    const e = ship.whatItFrees;
    showLoop(d);
    // The shipment, with its promised date and how late it is on the planning date, then its effect.
    expect(ship.supplierName).toBe('Cocoa Ridge Chocolatiers');
    expect(screen.getByTestId('fix-shipment').textContent).toBe(
      'Shipment from Cocoa Ridge Chocolatiers: 440 packs of candy canes, promised Wed 9 Dec, 2 days late.',
    );
    expect(screen.getByTestId('fix-effect-line').textContent).toBe(
      `If it is received: ${count(e.ordersGained!)} more orders become ready, and ${count(e.ordersLost!)} that ` +
        'are ready now become short of gingerbread cookies, because the gingerbread that keeps long enough for them is ' +
        `now used up by orders ahead of them in the queue. Net: ${count(e.netOrders!)} more orders ready, ${count(e.netBaskets!)} baskets.`,
    );
    // The line about the other shipments stands under the table, outside its scroll box, so no width cuts it; the
    // table is still described by it.
    const others = screen.getByTestId('fix-others');
    expect(others.tagName).toBe('P');
    expect(others.closest('.app-scroll, table')).toBeNull();
    expect(
      screen.getByRole('table', { name: /^Every undelivered shipment of candy canes/ }),
    ).toHaveAccessibleDescription(others.textContent!);
    // The Friday figures, word for word.
    expect(screen.getByTestId('fix-effect-line').textContent).toBe(
      'If it is received: 104 more orders become ready, and 9 that are ready now become short of gingerbread ' +
        'cookies, because the gingerbread that keeps long enough for them is now used up by orders ahead of them in ' +
        'the queue. Net: 95 more orders ready, 210 baskets.',
    );
    expect(screen.getByTestId('fix-condition').textContent).toBe(
      'after a verified receipt with an expiry date',
    );
    // A supplier's date is its promised date: the shipment's own lines never call it due.
    expect(screen.getByTestId('fix-effect').textContent).not.toMatch(/\bdue\b/i);
  });

  it('counts the other shipments due or expected by today and gives the range of what each would change alone', async () => {
    const d = await friday();
    const asked = firstLateShipment(d)!;
    const ref = reference();
    // On the reference data: the two promised for the planning date, the one expected on it and the two expected
    // before it, besides the late one.
    const others = d.evidence.inbound.filter(
      (s) =>
        s.shipmentId !== asked.shipmentId &&
        (s.committed.slice(0, 10) <= d.context.planningDate || s.eta.slice(0, 10) <= d.context.planningDate),
    );
    const effects = others.map((s) => ref.effects.find((e) => e.shipmentId === s.shipmentId)!);
    const gained = effects.map((e) => e.ordersGained);
    const lost = effects.map((e) => e.ordersLost);
    // Each shipment's own net, its gain less its own loss: the line gives the lowest and highest of those.
    const net = effects.map((e) => e.ordersGained - e.ordersLost);
    const word = (n: number) => (n === 0 ? 'none' : count(n));
    const signed = (n: number) => (n > 0 ? `+${count(n)}` : n < 0 ? `-${count(-n)}` : '0');
    showLoop(d);
    expect(screen.getByTestId('fix-others').textContent).toBe(
      `${others.length} more shipments of candy canes were due or expected by today. Received alone, each would make ` +
        `${word(Math.min(...gained))} to ${word(Math.max(...gained))} more orders ready, and ` +
        `${word(Math.min(...lost))} to ${word(Math.max(...lost))} that are ready now would become short, ` +
        `net ${signed(Math.min(...net))} to ${signed(Math.max(...net))}: the table shows each.`,
    );
    // The Friday figures, word for word.
    expect(screen.getByTestId('fix-others').textContent).toBe(
      '5 more shipments of candy canes were due or expected by today. Received alone, each would make 56 to 111 more ' +
        'orders ready, and none to 9 that are ready now would become short, net +56 to +102: the table shows each.',
    );
    // It follows the late shipment's effect, and names none of the others: only the proposal's line names the shipment
    // the dock is asked about.
    const effect = screen.getByTestId('fix-effect');
    expect(
      effect.compareDocumentPosition(screen.getByTestId('fix-others')) & Node.DOCUMENT_POSITION_FOLLOWING,
    ).toBeTruthy();
    const block = screen
      .getByTestId('shortage-fix')
      .textContent!.replace(screen.getByTestId('fix-pick').textContent!, '');
    for (const s of others) expect(block).not.toContain(s.supplierName);
  });

  it('says one other shipment in the singular, with one figure where the range is one value, and nothing with none', async () => {
    const d = await friday();
    const asked = firstLateShipment(d)!;
    const expected = d.evidence.inbound.find(
      (s) =>
        s.shipmentId !== asked.shipmentId &&
        s.eta.slice(0, 10) === d.context.planningDate &&
        !s.whatItFrees.ordersLost,
    )!;
    const later = d.evidence.inbound.filter(
      (s) =>
        s.shipmentId !== asked.shipmentId &&
        s.committed.slice(0, 10) > d.context.planningDate &&
        s.eta.slice(0, 10) > d.context.planningDate,
    );
    const view = showLoop({ ...d, evidence: { ...d.evidence, inbound: [asked, expected, ...later] } });
    const e = expected.whatItFrees;
    expect(screen.getByTestId('fix-others').textContent).toBe(
      `1 more shipment of candy canes was due or expected by today. Received alone, it would make ${count(e.ordersGained!)} ` +
        `more orders ready, and no order that is ready now would become short, net +${count(e.ordersGained!)}.`,
    );
    expect(screen.getByTestId('fix-others').textContent).toBe(
      '1 more shipment of candy canes was due or expected by today. Received alone, it would make 56 more orders ready, ' +
        'and no order that is ready now would become short, net +56.',
    );
    view.unmount();
    showLoop({ ...d, evidence: { ...d.evidence, inbound: [asked, ...later] } });
    expect(screen.queryByTestId('fix-others')).toBeNull();
  });

  it('gives only the count where the effect of one of them is not given', async () => {
    const d = await friday();
    const inbound = d.evidence.inbound.map((s) =>
      s.eta.slice(0, 10) === d.context.planningDate
        ? { ...s, whatItFrees: { ...s.whatItFrees, computed: false, ordersGained: null, ordersLost: null } }
        : s,
    );
    showLoop({ ...d, evidence: { ...d.evidence, inbound } });
    expect(screen.getByTestId('fix-others').textContent).toBe(
      '5 more shipments of candy canes were due or expected by today.',
    );
  });

  it('names a shipment promised for the planning date as due today, and one expected later as expected later', async () => {
    const d = await friday();
    const ship = firstLateShipment(d)!;
    const today = {
      ...ship,
      pastCommitted: false,
      pastEta: false,
      committed: `${d.context.planningDate}T00:00:00`,
      eta: '2026-12-13T00:00:00',
    };
    showLoop({ ...d, evidence: { ...d.evidence, inbound: [today] } });
    expect(screen.getByTestId('fix-shipment').textContent).toBe(
      'Shipment from Cocoa Ridge Chocolatiers: 440 packs of candy canes, promised Fri 11 Dec, due today, expected after its promised date.',
    );
  });

  it('says only how many others are short while the answer names no ingredient', async () => {
    const d = await friday();
    const inbound = d.evidence.inbound.map((s) => ({
      ...s,
      whatItFrees: { ...s.whatItFrees, lostByPart: undefined },
    }));
    showLoop({ ...d, evidence: { ...d.evidence, inbound } });
    expect(screen.getByTestId('fix-effect-line')).toHaveTextContent(
      /more orders become ready, and \d+ that are ready now become short, because the stock that keeps long enough for them is now used up by orders ahead of them in the queue\. Net: /,
    );
  });

  it('says the first effect was not calculated rather than promise a figure', async () => {
    const d = await friday();
    const inbound = d.evidence.inbound.map((s, i) =>
      i === 0
        ? {
            ...s,
            whatItFrees: {
              ...s.whatItFrees,
              computed: false,
              ordersGained: null,
              basketsGained: null,
              ordersLost: null,
              basketsLost: null,
              netOrders: null,
              netBaskets: null,
            },
          }
        : s,
    );
    showLoop({ ...d, evidence: { ...d.evidence, inbound } });
    expect(screen.getByTestId('fix-effect-line').textContent).toBe('If it is received: not calculated.');
    expect(screen.getByTestId('fix-shipment')).toHaveTextContent(/, promised .+\.$/);
    expect(screen.queryByTestId('fix-condition')).toBeNull();
  });

  it('says how the options were ranked beside their heading, once, with no link to Decide above the cards', async () => {
    showPanel({ current: (x) => x });
    const options = await screen.findByRole('radiogroup', {
      name: "Options the rules produce, kept in Supply Chain Orchestrator's issue analysis",
    });
    const pick = await screen.findByTestId('fix-pick');
    expect(pick.closest('[data-kit-tour="shortage-options"]')).toContainElement(options);
    await waitFor(() => expect(pick).toHaveTextContent('Ranked by rules'));
    expect(pick).not.toHaveTextContent('no AI key set');
    expect(
      within(pick).getByText('Ranked by rules').closest('.mantine-Badge-root'),
    ).toHaveAccessibleDescription(/they are not all set here\.$/);
    // The rules' pick is marked on its own card, in the row of its letter.
    expect(screen.getByTestId('option-eyebrow-ask_dock')).toHaveTextContent('Recommended by the rules');
    expect(screen.getAllByTestId('fix-pick')).toHaveLength(1);
    expect(screen.queryByTestId('fix-decide')).toBeNull();
  });

  it('says the proposal is being analysed while there is none', async () => {
    const d = await friday();
    showLoop({ ...d, evidence: { ...d.evidence, proposal: null } });
    expect(screen.getByTestId('fix-pick')).toHaveTextContent(/^Analysing$/);
  });

  it('says the proposal waits, as the steps do, while the issue is raised, and Analysing while it is analysed', async () => {
    const d = await friday();
    const raising = answer(
      { ...d, evidence: { ...d.evidence, proposal: null } },
      { issue: { state: 'raising', productIssueUid: null, workflowTaskId: null } },
    );
    const { unmount } = showLoop(raising);
    expect(screen.getByTestId('fix-pick-wait').textContent).toBe('Waiting');
    expect(within(screen.getByTestId('decision-area')).getByText(W.RAISING_IN_PRODUCT)).toBeInTheDocument();
    expect(lineOf(raising.shortage, 'Europe/London')).toMatch(
      / Supply Chain Orchestrator is raising the issue\.$/,
    );
    unmount();
    const analysing = answer(
      { ...d, evidence: { ...d.evidence, proposal: null } },
      { issue: { state: 'analysing', workflowTaskId: null } },
    );
    showLoop(analysing);
    expect(screen.getByTestId('fix-pick-wait').textContent).toBe('Analysing');
    expect(lineOf(analysing.shortage, 'Europe/London')).toMatch(/ Analysing in Supply Chain Orchestrator\.$/);
  });

  it('drops the link to Decide once the shortage is decided', async () => {
    const d = await friday();
    const issue = d.shortage.decisionIssue!;
    const chosen = { optionId: 'ask_dock' as const, comment: '', decidedAt: '2026-12-11T14:12:00Z' };
    const decided = answer(d, {
      issue: { state: 'decided', chosen },
      shortage: {
        state: 'action_outstanding',
        actionOutstanding: {
          optionId: 'ask_dock',
          decidedAt: chosen.decidedAt,
          sentence: 'Decided 14:12: ask the dock.',
        },
      },
    });
    expect(issue.state).toBe('awaiting_decision');
    showLoop(decided);
    expect(screen.queryByTestId('fix-decide')).toBeNull();
    expect(within(screen.getByTestId('shortage-fix')).queryByRole('link', { name: 'Decide' })).toBeNull();
    // The decided text says Contrast told nobody, in place of a sentence about tasks.
    const area = screen.getByTestId('decision-area');
    expect(screen.getByTestId('decided-line')).toHaveTextContent(/^Decided 14:12 GMT: ask the dock\.$/);
    // Rendered without a way to open a receipt, the solid button is today's release, and the line names it.
    expect(screen.getByTestId('next-step')).toHaveTextContent("Review today's release");
    expect(screen.getByTestId('next-line').textContent).toBe(
      "Next: ask the dock yourself, and review today's release. The decision sent no message and released no order.",
    );
    expect(screen.queryByTestId('decided-after')).toBeNull();
    expect(area).not.toHaveTextContent(/sends no task|Decision recorded/);
    // The decision is not stated twice: the product's sentence stands in for the page's shorter one.
    expect(area).not.toHaveTextContent(/Ask the dock \(A\)/);
    expect(nextAct('chase_supplier', 'record-receipt')).toBe(
      'Next: ask the supplier yourself, then record the receipt when the shipment is in.',
    );
  });

  it('says nothing is sent or released after a decision to hold, and speaks of no call to the dock', async () => {
    const d = await friday();
    const chosen = { optionId: 'hold_review' as const, comment: '', decidedAt: '2026-12-11T14:12:00Z' };
    showLoop(
      answer(d, {
        issue: { state: 'decided', chosen },
        shortage: {
          state: 'action_outstanding',
          actionOutstanding: {
            optionId: 'hold_review',
            decidedAt: chosen.decidedAt,
            sentence: 'Decided 14:12: hold the blocked orders and review tomorrow.',
          },
        },
      }),
    );
    expect(screen.getByTestId('next-line').textContent).toBe(
      "Next: review today's release, and look at this shortage again tomorrow. The decision sent no message and released no order.",
    );
    expect(screen.queryByTestId('decided-after')).toBeNull();
    // The decided lines under the cards (which still name each option) speak of no call to the dock.
    for (const id of ['decided-line', 'next-line'])
      expect(screen.getByTestId(id)).not.toHaveTextContent(/dock|that call is still yours/);
  });
});

describe("a shipment's status on the planning date", () => {
  it('reads due today for a shipment promised for the planning date, and adds a later expected date', async () => {
    const d = await friday();
    const base = { ...firstLateShipment(d)!, pastCommitted: false, pastEta: false };
    const day = d.context.planningDate;
    const at = (date: string) => `${date}T00:00:00`;
    const status = (committed: string, eta: string) =>
      inboundStatus({ ...base, committed: at(committed), eta: at(eta) }, day).text;
    expect(day).toBe('2026-12-11');
    expect(status(day, day)).toBe('Due today');
    // Expected before the day it was promised for, and that day is today: due today.
    expect(
      inboundStatus({ ...base, pastEta: true, committed: at(day), eta: at('2026-12-08') }, day).text,
    ).toBe('Due today');
    expect(status(day, '2026-12-13')).toBe('Due today, expected after its promised date');
    expect(status('2026-12-14', day)).toBe('Expected today');
    expect(status('2026-12-14', '2026-12-14')).toBe('Not yet due');
    expect(status('2026-12-14', '2026-12-16')).toBe('Not yet due, expected after its promised date');
    for (const [c, e] of [
      [day, day],
      [day, '2026-12-13'],
    ])
      expect(status(c, e)).not.toMatch(/Not yet due/);
    // Past its promised date, inside a sentence: how many days late.
    const late = { ...base, pastCommitted: true, committed: at('2026-12-09'), eta: at('2026-12-08') };
    expect(inboundStatus(late, day).text).toBe('Past its promised date');
    expect(inboundStatusInSentence(late, day)).toBe('2 days late');
    expect(inboundStatusInSentence({ ...late, committed: at('2026-12-10') }, day)).toBe('1 day late');
    expect(inboundStatusInSentence({ ...base, committed: at(day), eta: at('2026-12-13') }, day)).toBe(
      'due today, expected after its promised date',
    );
  });

  it("shows each shipment's own effect received alone, as the reference gives it, in today's order, with one row marked", async () => {
    const d = await friday();
    const ref = reference();
    showPanel({ current: (x) => x });
    // The table is named by its closed heading, with the count of its rows.
    const table = await screen.findByRole('table', {
      name: V.foldShipments('Candy Canes (12 ct)', d.evidence.inbound.length),
    });
    const headers = within(table)
      .getAllByRole('columnheader')
      .map((h) => h.textContent);
    // The effect's column keeps its name, over four small headings: one for each of its signed figures.
    expect(headers.slice(-2)).toEqual(["If received aloneReadyBecome shortNetToday's 3", 'Receipt']);
    expect(screen.getByTestId('alone-heading')).toHaveTextContent(/^If received alone$/);
    // The receipt's buttons name themselves: their column's name is there for a screen reader only.
    const receiptHeader = within(table).getAllByRole('columnheader').at(-1)!;
    expect(receiptHeader.firstElementChild?.className).toMatch(/VisuallyHidden/);
    const rows = within(table).getAllByRole('row').slice(1);
    // Every undelivered shipment of candy canes, in the answer's order, each with the reference's effect.
    expect(rows.map((r) => r.getAttribute('data-testid'))).toEqual(
      d.evidence.inbound.map((s) => `inbound-${s.shipmentId}`),
    );
    const canes = ref.inbound.filter((s) => s.lines.some((l) => l.part === d.shortage.partId));
    expect(d.evidence.inbound).toHaveLength(canes.length);
    for (const s of d.evidence.inbound) {
      const e = ref.effects.find((x) => x.shipmentId === s.shipmentId)!;
      expect(e).toBeDefined();
      // Then what it frees of the 3 orders due now, as the signed figures show it.
      const freed = s.whatItFrees.gainedDueNow ?? 0;
      const frees =
        freed === 0
          ? ''
          : freed === 3
            ? '; frees the 3 orders due now'
            : `; frees ${freed} of the 3 orders due now`;
      // Gained, lost and net, never one alone.
      const net = e.ordersGained - e.ordersLost;
      expect(screen.getByTestId(`received-alone-${s.shipmentId}`).textContent).toBe(
        `${e.ordersGained === 0 ? 'no' : count(e.ordersGained)} more ready, ${e.ordersLost === 0 ? 'none' : count(e.ordersLost)} ${e.ordersLost === 1 ? 'becomes' : 'become'} short; net ${net > 0 ? '+' : ''}${count(net)}${frees}`,
      );
    }
    // Dates in the planning date's year say no year, as the snapshot's own date already gives it.
    const firstCells = within(rows[0])
      .getAllByRole('cell')
      .map((c) => c.textContent);
    expect(firstCells.slice(2, 4)).toEqual(['Wed 9 Dec', 'Tue 8 Dec']);
    // The two the shortage turns on, word for word.
    const late = d.evidence.inbound.find((s) => s.pastCommitted)!;
    const today = d.evidence.inbound.find(
      (s) => s.eta.slice(0, 10) === d.context.planningDate && !s.whatItFrees.ordersLost,
    )!;
    // The same effect as figures in their columns, the cost a count of orders, not a signed figure.
    expect(screen.getByTestId(`signed-${late.shipmentId}`)).toHaveTextContent('+1049+95frees all 3');
    expect(screen.getByTestId(`signed-${today.shipmentId}`)).toHaveTextContent('+560+56frees all 3');
    expect(screen.getByTestId(`received-alone-${late.shipmentId}`).textContent).toBe(
      '104 more ready, 9 become short; net +95; frees the 3 orders due now',
    );
    expect(screen.getByTestId(`received-alone-${today.shipmentId}`).textContent).toBe(
      '56 more ready, none become short; net +56; frees the 3 orders due now',
    );
    // Every row gives its effect the same way: the words for a reader of words, then four signed figures, the gain
    // and the cost each in its state's colour by its figure alone, then the net. No row is ranked by its effect.
    for (const r of rows) {
      const cell = r.querySelector('.sh-alone')!;
      expect([...cell.children].map((c) => c.getAttribute('class'))).toEqual(['app-sr', 'sh-signed']);
      expect(cell.querySelector('.sh-signed')!.getAttribute('aria-hidden')).toBe('true');
      const [gain, loss, net] = cell.querySelector('.sh-signed')!.children;
      expect(gain.getAttribute('class')).toBe('sh-signed-gain');
      expect(loss.getAttribute('class')).toBe(loss.textContent === '0' ? 'sh-signed-none' : 'sh-signed-loss');
      expect(net.getAttribute('class')).toBe('sh-signed-net');
      // The cost is a count of the ready orders that become short, so the net is the gain less it.
      expect(Number(net.textContent)).toBe(Number(gain.textContent) - Number(loss.textContent));
      expect(cell.getAttribute('class')).toBe(rows[0].querySelector('.sh-alone')!.getAttribute('class'));
      expect(r.getAttribute('class')).toBe(rows[0].getAttribute('class'));
      // The receipt's button says the same on every row.
      const button = within(r.querySelector('.sh-record') as HTMLElement).getByRole('button');
      expect(button.textContent).toBe('Record receipt');
    }
    // One row is marked, the one whose receipt frees the orders due now and makes no ready order short; its button keeps
    // the outline of every other row's (the solid one is the next step's, after a decision).
    const marked = rows.filter((r) => r.hasAttribute('data-suggested'));
    expect(marked).toHaveLength(1);
    expect(marked[0]).toBe(screen.getByTestId(`inbound-${today.shipmentId}`));
    expect(
      rows.filter((r) => r.querySelector('.sh-record button')!.getAttribute('data-variant') === 'filled'),
    ).toEqual([]);
    // The cells the style sheet keeps to one line on a laptop's width (the supplier, the effect) and the one whose chip
    // wraps inside itself instead (the status), so a row takes one line where it can; jsdom has no layout to measure.
    for (const r of rows) {
      const cells = [...r.children];
      expect(cells[0]).toHaveClass('sh-supplier');
      expect(cells[4]).toHaveClass('sh-status');
      expect(cells[5]).toHaveClass('sh-alone');
    }
  });

  it('says "Not calculated." in the column for a shipment whose effect the answer does not carry', async () => {
    const d = await friday();
    const [first, ...rest] = d.evidence.inbound;
    const inbound = [
      {
        ...first,
        whatItFrees: { ...first.whatItFrees, computed: false, ordersGained: null, ordersLost: null },
      },
      ...rest,
    ];
    showPanel({ current: (x) => ({ ...x, evidence: { ...x.evidence, inbound } }) });
    await screen.findByTestId(`received-alone-${rest[0].shipmentId}`);
    expect(screen.getByTestId(`received-alone-${first.shipmentId}`).textContent).toBe('Not calculated.');
    expect(screen.getByTestId(`received-alone-${rest[0].shipmentId}`).textContent).not.toBe('');
  });

  it('gives a reader of words what each row frees of the orders due now, which its signed figures show only to the eye', async () => {
    const d = await friday();
    const late = d.evidence.inbound.find((s) => s.pastCommitted)!;
    const [some, none] = d.evidence.inbound.filter(
      (s) => s !== late && (s.whatItFrees.ordersGained ?? 0) >= 2,
    );
    const inbound = d.evidence.inbound.map((s) =>
      s === some || s === none
        ? { ...s, whatItFrees: { ...s.whatItFrees, gainedDueNow: s === some ? 2 : 0 } }
        : s,
    );
    showPanel({ current: (x) => ({ ...x, evidence: { ...x.evidence, inbound } }) });
    const words = async (s: { shipmentId: string }) =>
      (await screen.findByTestId(`received-alone-${s.shipmentId}`)).textContent;
    // The row past its promised date is not the marked one, so these words are all a reader of words has of it.
    expect(await words(late)).toBe('104 more ready, 9 become short; net +95; frees the 3 orders due now');
    expect(await words(some)).toMatch(/ short; net [+-]?\d+; frees 2 of the 3 orders due now$/);
    expect(await words(none)).toMatch(/ short; net [+-]?\d+$/);
    expect(screen.getByTestId(`signed-${some.shipmentId}`)).toHaveTextContent(/frees 2 of 3$/);
  });

  it('names the table column for the promised date without calling it due', async () => {
    expect(W.inboundColumns('11 Dec')).toEqual([
      'Supplier',
      'Quantity',
      'Promised',
      'Expected',
      'Status on 11 Dec',
      'If received alone',
    ]);
  });
});

describe("the product's three steps, in Supply Chain Orchestrator", () => {
  it('shows each step with its state, from the issue raised to the decision saved', async () => {
    const d = await friday();
    const task = d.shortage.decisionIssue!.workflowTaskId!;
    // On the line, short names; how the issue was raised, its id and the process's name are in the product's record.
    const kpi = 'Issue raised';
    const api = 'Issue raised';
    const analysed = 'Analysed';
    const inList = `Decision task ${task}`;
    const bare = 'Decision task';
    // The times the answer gives, at 16:09 and 16:10 in the warehouse's zone; the decision saved at 16:32, which the
    // closed step does not repeat.
    const at = { raisedAt: '2026-12-11T16:09:30Z', analysedAt: '2026-12-11T16:10:30Z' };
    // A step that is done says so by its tick alone.
    const short = '';
    const raised = '';
    const chosen = { optionId: 'ask_dock' as const, comment: '', decidedAt: '2026-12-11T16:32:00Z' };
    const cases: [IssueChanges, string[][]][] = [
      [
        { state: 'raising', route: 'kpi', productIssueUid: null, workflowTaskId: null },
        [
          ['current', kpi, 'Waiting for the Business KPI'],
          ['waiting', analysed, 'Waiting'],
          ['waiting', bare, 'Waiting'],
        ],
      ],
      [
        { state: 'raising', route: 'api', productIssueUid: null, workflowTaskId: null },
        [
          ['current', api, 'Creating the issue'],
          ['waiting', analysed, 'Waiting'],
          ['waiting', bare, 'Waiting'],
        ],
      ],
      [
        { state: 'analysing', route: 'kpi', workflowTaskId: null, ...at, analysedAt: null },
        [
          ['done', kpi, raised],
          ['current', analysed, 'Analysing'],
          ['waiting', bare, 'Waiting'],
        ],
      ],
      [
        { state: 'awaiting_decision', route: 'kpi', ...at },
        [
          ['done', kpi, raised],
          ['done', analysed, ''],
          ['current', inList, 'Open'],
        ],
      ],
      [
        { state: 'awaiting_decision', route: 'kpi', raisedAt: null, analysedAt: null },
        [
          ['done', kpi, short],
          ['done', analysed, ''],
          ['current', inList, 'Open'],
        ],
      ],
      [{ state: 'deciding' }, [['done'], ['done'], ['current', inList, 'Saving the decision']]],
      [{ state: 'decided', chosen, ...at }, [['done'], ['done'], ['current', inList, 'Decided']]],
      [{ state: 'superseded' }, [['done'], ['done'], ['current', inList, 'Replaced · the evidence changed']]],
      [
        { state: 'failed', workflowTaskId: null, chosen: null },
        [
          ['done'],
          ['current', analysed, 'Analysis did not finish'],
          ['not_reached', bare, 'Decision task not opened'],
        ],
      ],
      [
        { state: 'failed', productIssueUid: null, workflowTaskId: null, chosen: null },
        [
          ['current', d.shortage.decisionIssue!.route === 'kpi' ? kpi : api, 'Issue not raised'],
          ['not_reached', analysed, 'Not analysed'],
          ['not_reached', bare, 'Decision task not opened'],
        ],
      ],
      [{ state: 'failed', chosen }, [['done'], ['done'], ['current', inList, 'Decision not confirmed yet']]],
      [{ state: 'failed', chosen: null }, [['done'], ['done'], ['current', inList, 'No decision made']]],
      [
        // The step the answer marks failed is where the issue stands, whatever ids it holds.
        {
          state: 'failed',
          chosen: null,
          productSteps: {
            ...d.shortage.decisionIssue!.productSteps,
            analyse: { ...d.shortage.decisionIssue!.productSteps.analyse, state: 'failed', at: null },
            task: { ...d.shortage.decisionIssue!.productSteps.task, state: 'not_reached' },
          },
        },
        [
          ['done'],
          ['current', analysed, 'Analysis did not finish'],
          ['not_reached', inList, 'Decision task not opened'],
        ],
      ],
      [
        { state: 'cancelled', productIssueUid: null, workflowTaskId: null },
        [
          ['current', d.shortage.decisionIssue!.route === 'kpi' ? kpi : api, 'Closed · no longer needed'],
          ['not_reached', analysed, 'Not reached'],
          ['not_reached', bare, 'Not reached'],
        ],
      ],
    ];
    for (const [issue, want] of cases) {
      const shown = answer(d, { issue });
      const { unmount } = renderUi(
        <ProductSteps detail={shown} worklistUrl={null} timeZone="Europe/London" />,
      );
      expect(screen.getByRole('heading', { name: 'In Supply Chain Orchestrator' })).toBeInTheDocument();
      const got = stepsShown();
      want.forEach((w, i) => expect(got[i].slice(0, w.length), `${issue.state} step ${i + 1}`).toEqual(w));
      unmount();
    }
  });

  it('names the issue in the product on hover over its first step, and reads its steps as a list', async () => {
    const d = await friday();
    showLoop(d);
    const uid = d.shortage.decisionIssue!.productIssueUid!;
    const raise = screen.getByTestId('product-step-raise');
    expect(raise.querySelector('.sh-step-label')).not.toHaveAttribute('title');
    // The issue's id is in the product's record, one press away, not on the line.
    expect(raise).not.toHaveTextContent(W.shortIssueId(uid));
    await userEvent.click(screen.getByTestId('product-record-open'));
    expect(screen.getByTestId('product-place-raise')).toHaveTextContent(W.shortIssueId(uid));
    const list = screen.getByRole('list', { name: 'In Supply Chain Orchestrator' });
    expect(within(list).getAllByRole('listitem')).toHaveLength(3);
    expect(await axeViolations(document.body)).toEqual([]);
  });

  it("marks the kept proposal's issue replaced while the evidence moved", async () => {
    const d = await friday();
    const issue = changed(d.shortage.decisionIssue!, { analysedAt: '2026-12-11T16:10:30Z' });
    const steps = productSteps(issue, true);
    expect(steps.map((s) => s.words)).toEqual(['', '', 'Replaced · the evidence changed']);
  });

  it("links the decision task to the product's worklist only when the workspace gives its address", async () => {
    const d = await friday();
    const task = d.shortage.decisionIssue!.workflowTaskId!;
    const { unmount } = showLoop(d);
    expect(screen.queryByTestId('open-worklist')).toBeNull();
    expect(screen.queryByTestId('product-steps-sign-in')).toBeNull();
    expect(screen.getByTestId('worklist-task')).toHaveTextContent(`Decision task ${task}`);
    // The task itself opens in Contrast's workflow view, with or without the worklist's address.
    expect(
      within(screen.getByTestId('worklist-task')).getByRole('link', { name: `Decision task ${task}` }),
    ).toHaveAttribute('href', `#/tasks/${task}`);
    unmount();
    showLoop(d, { worklistUrl: WORKLIST });
    expect(
      within(screen.getByTestId('worklist-task')).getByRole('link', { name: `Decision task ${task}` }),
    ).toHaveAttribute('href', `#/tasks/${task}`);
    // The product's own list is in the product's record, beside the task's number.
    expect(screen.queryByTestId('open-worklist')).toBeNull();
    await userEvent.click(screen.getByTestId('product-record-open'));
    const link = within(screen.getByTestId('product-place-task')).getByRole('link', {
      name: "Administrator's list (opens a new tab)",
    });
    expect(link).toHaveAttribute('data-testid', 'open-worklist');
    expect(link).toHaveAttribute('href', WORKLIST);
    expect(link).toHaveAttribute('target', '_blank');
    expect(link).toHaveAttribute('rel', 'noopener');
    // One line under the steps says, before the press, which account the product's sign-in page asks for.
    const signIn = screen.getByTestId('product-steps-sign-in');
    expect(signIn).toHaveTextContent(
      "Opens the product's sign-in page: sign in as SuperUser with your installation's administrator password (the install guide says where it is).",
    );
    expect(link).toHaveAccessibleDescription(signIn.textContent!);
  });

  it("opens each of the product's three records in a new tab where the answer gives its address, and names the process", async () => {
    const d = await friday();
    const records = {
      issueUrl: 'https://product.example/csp/sc/issue',
      analysisUrl: 'https://product.example/csp/sc/trace',
      analysisProcess: 'Contrast.BP.ShortageAnalysis',
    };
    const { unmount } = showLoop(answer(d, { issue: records }), { worklistUrl: WORKLIST });
    await userEvent.click(screen.getByTestId('product-record-open'));
    const issue = within(screen.getByTestId('product-place-raise')).getByRole('link', {
      name: /^Issue raised by its Business KPI: .+ \(opens a new tab\)$/,
    });
    expect(issue).toHaveAttribute('data-testid', 'open-issue');
    expect(issue).toHaveAttribute('href', records.issueUrl);
    expect(issue).toHaveAttribute('target', '_blank');
    const analysis = within(screen.getByTestId('product-place-analyse')).getByRole('link', {
      name: /^Analysed by Contrast\.BP\.ShortageAnalysis(, \d\d:\d\d [A-Z]+)? \(opens a new tab\)$/,
    });
    expect(analysis).toHaveAttribute('data-testid', 'open-analysis');
    expect(analysis).toHaveAttribute('href', records.analysisUrl);
    expect(analysis).toHaveAttribute('rel', 'noopener');
    expect(screen.getByTestId('open-worklist')).toHaveAttribute('href', WORKLIST);
    // Three links, one line under the steps, and each link described by it.
    expect(screen.getAllByTestId('product-steps-sign-in')).toHaveLength(1);
    for (const l of [issue, analysis, screen.getByTestId('open-worklist')])
      expect(l).toHaveAccessibleDescription(screen.getByTestId('product-steps-sign-in').textContent!);
    unmount();
    // Without the addresses each step is plain text, and the analysis keeps its general name.
    showLoop(d, { worklistUrl: null });
    await userEvent.click(screen.getByTestId('product-record-open'));
    expect(screen.queryByTestId('open-issue')).toBeNull();
    expect(screen.queryByTestId('open-analysis')).toBeNull();
    expect(screen.getByTestId('product-place-analyse')).toHaveTextContent('Analysed by its analysis process');
  });

  it("links no record the product does not hold yet, nor any on a visitor's workspace", async () => {
    const d = await friday();
    const records = {
      issueUrl: 'https://product.example/csp/sc/issue',
      analysisUrl: 'https://product.example/csp/sc/trace',
      analysisProcess: 'Contrast.BP.ShortageAnalysis',
    };
    // While it is raised there is no issue to open yet, and the analysis is not reached.
    const { unmount } = showLoop(
      answer(d, { issue: { ...records, state: 'raising', productIssueUid: null, workflowTaskId: null } }),
    );
    expect(screen.queryByTestId('open-issue')).toBeNull();
    expect(screen.queryByTestId('open-analysis')).toBeNull();
    unmount();
    showLoop(answer(d, { kind: 'visitor', issue: records }), { worklistUrl: WORKLIST });
    expect(screen.queryByTestId('open-issue')).toBeNull();
    expect(screen.queryByTestId('open-analysis')).toBeNull();
    expect(screen.queryByTestId('open-worklist')).toBeNull();
    expect(screen.queryByTestId('product-steps-sign-in')).toBeNull();
  });

  it('sends the records and the process name only when a test asks', async () => {
    const d = await friday();
    expect(productRecordsOf(d.shortage.decisionIssue!)).toEqual({
      issueUrl: null,
      analysisUrl: null,
      analysisProcess: null,
    });
    mockApi({
      productRecords: { issueUrl: '/i', analysisUrl: '/a', analysisProcess: 'Contrast.BP.ShortageAnalysis' },
    });
    const asked = await getShortage(EPISODE);
    expect(productRecordsOf(asked.shortage.decisionIssue!)).toEqual({
      issueUrl: '/i',
      analysisUrl: '/a',
      analysisProcess: 'Contrast.BP.ShortageAnalysis',
    });
  });

  it("shows a visitor's issue in the product too, with its steps and no worklist link on the demo", async () => {
    const edit = { current: (x: ShortageDetail) => answer(x, { kind: 'visitor', issue: { route: 'api' } }) };
    showPanel(edit, WORKLIST);
    await screen.findByRole('group', { name: 'Decide' });
    const steps = await screen.findByTestId('product-steps');
    expect(steps).toHaveAttribute('data-state', 'awaiting_decision');
    expect(stepsShown().map((s) => s[0])).toEqual(['done', 'done', 'current']);
    expect(screen.getByTestId('product-step-raise')).toHaveTextContent('Issue raised');
    expect(screen.queryByTestId('raised-by')).toBeNull();
    // A visitor's workspace never links the worklist, even where an address is given.
    expect(screen.queryByTestId('open-worklist')).toBeNull();
  });

  it("shows a simulated issue its three steps under a heading that says so, then the profile's sentence", async () => {
    const d = await friday();
    showLoop(
      answer(d, {
        kind: 'visitor',
        issue: { simulated: true, route: 'api', productIssueUid: null, workflowTaskId: null },
      }),
      { worklistUrl: WORKLIST },
    );
    const steps = screen.getByTestId('product-steps');
    expect(steps).toHaveAttribute('data-simulated', 'true');
    expect(
      within(steps).getByRole('heading', { name: 'In Supply Chain Orchestrator (simulated on this demo)' }),
    ).toBeInTheDocument();
    expect(stepsShown()).toEqual([
      ['done', 'Issue raised', ''],
      ['done', 'Analysed', ''],
      ['current', 'Decision task', 'Open'],
    ]);
    // No id the product did not issue, and no link to a worklist that never held it.
    expect(steps).not.toHaveTextContent(/CONTRAST-/);
    expect(screen.queryByTestId('open-worklist')).toBeNull();
    const sentence = screen.getByTestId('product-simulated');
    expect(sentence).toHaveTextContent(SWITCH_SENTENCES.CONTRAST_VISITOR_ISSUES);
    expect(
      steps.querySelector('ol')!.compareDocumentPosition(sentence) & Node.DOCUMENT_POSITION_FOLLOWING,
    ).toBeTruthy();
    expect(await axeViolations(document.body)).toEqual([]);
  });

  it('marks the KPI step raised-by only on route kpi', async () => {
    const d = await friday();
    const { unmount } = showLoop(answer(d, { issue: { route: 'kpi' } }));
    expect(screen.getByTestId('raised-by')).toHaveTextContent('Issue raised');
    unmount();
    showLoop(answer(d, { issue: { route: 'api' } }));
    expect(screen.queryByTestId('raised-by')).toBeNull();
  });
});

describe('the analysis in the product', () => {
  it('kpi route raising: the steps wait, then the wait sentence after 10 s, again for a new issue', async () => {
    const d = await friday();
    vi.useFakeTimers();
    const raising = answer(d, {
      issue: { state: 'raising', route: 'kpi', productIssueUid: null, workflowTaskId: null },
    });
    const { rerender } = renderUi(
      <ProductSteps detail={raising} worklistUrl={null} timeZone="Europe/London" />,
    );
    expect(screen.getByTestId('product-steps')).toHaveAttribute('data-state', 'raising');
    expect(screen.queryByTestId('analysing-wait')).toBeNull();
    act(() => vi.advanceTimersByTime((WAIT_NOTE_SECONDS - 1) * 1000));
    expect(screen.queryByTestId('analysing-wait')).toBeNull();
    act(() => vi.advanceTimersByTime(1000));
    expect(screen.getByTestId('analysing-wait')).toHaveTextContent(
      'Supply Chain Orchestrator checks once a minute; the analysis follows.',
    );
    // The same issue, analysing: the sentence stays.
    const uid = d.shortage.decisionIssue!.productIssueUid!;
    rerender(
      <ProductSteps
        detail={answer(raising, { issue: { state: 'analysing', productIssueUid: uid } })}
        worklistUrl={null}
        timeZone="Europe/London"
      />,
    );
    expect(screen.getByTestId('product-step-analyse')).toHaveAttribute('data-status', 'current');
    expect(screen.getByTestId('analysing-wait')).toBeInTheDocument();
    // A new decision issue starts the wait again.
    rerender(
      <ProductSteps
        detail={answer(raising, { issue: { decisionIssueId: 'di-1-PART001-1-r2' } })}
        worklistUrl={null}
        timeZone="Europe/London"
      />,
    );
    expect(screen.queryByTestId('analysing-wait')).toBeNull();
    act(() => vi.advanceTimersByTime(WAIT_NOTE_SECONDS * 1000));
    expect(screen.getByTestId('analysing-wait')).toBeInTheDocument();
  });

  it('says the analysis is under way while no decision issue exists yet in the base workspace', async () => {
    const d = await friday();
    renderUi(
      <ProductSteps detail={answer(d, { issue: null })} worklistUrl={null} timeZone="Europe/London" />,
    );
    expect(screen.getByTestId('product-steps')).toHaveTextContent(/^Analysing in Supply Chain Orchestrator$/);
    expect(screen.queryByTestId('product-step-raise')).toBeNull();
  });

  it('has no wait sentence once the product shows the decision awaited', async () => {
    const d = await friday();
    vi.useFakeTimers();
    renderUi(<ProductSteps detail={d} worklistUrl={null} timeZone="Europe/London" />);
    act(() => vi.advanceTimersByTime(WAIT_NOTE_SECONDS * 2000));
    expect(screen.queryByTestId('analysing-wait')).toBeNull();
  });

  it('says the analysis did not finish and that no decision has been made, beside "Try again"', async () => {
    const d = await friday();
    showLoop(answer(d, { issue: { state: 'failed', chosen: null, workflowTaskId: null } }));
    const failed = screen.getByTestId('analysis-failed');
    expect(failed).toHaveTextContent(
      /^The analysis did not finish in Supply Chain Orchestrator\. No decision has been made\.Try again$/,
    );
    expect(screen.getByTestId('product-step-analyse')).toHaveTextContent('Analysis did not finish');
    expect(screen.getByTestId('product-step-task')).toHaveTextContent('Decision task not opened');
    expect(screen.queryByRole('group', { name: 'Decide' })).toBeNull();
  });

  it('says "Not analysed" in place of the proposal after a failed analysis, never "Analysing"', async () => {
    const d = await friday();
    const failed = answer(d, { issue: { state: 'failed', chosen: null, workflowTaskId: null } });
    const none = { ...failed, evidence: { ...failed.evidence, proposal: null } };
    showLoop(none);
    // Beside the options' heading, and in how the options were ranked, under its closed heading.
    expect(screen.getByTestId('fix-pick-wait').textContent).toBe('Not analysed');
    expect(screen.getByTestId('proposal-analysing').textContent).toBe('Not analysed');
  });

  it('says the decision is being saved with no time it cannot keep, the options greyed', async () => {
    const d = await friday();
    const chosen = { optionId: 'ask_dock' as const, comment: '', decidedAt: '2026-12-11T09:12:00Z' };
    showLoop(answer(d, { issue: { state: 'deciding', chosen } }));
    const area = screen.getByTestId('decision-area');
    expect(area).toHaveTextContent(
      'Saving your decision in Supply Chain Orchestrator. This can take up to a minute.',
    );
    expect(area).not.toHaveTextContent(/seconds/);
    for (const b of within(screen.getByRole('group', { name: 'Decide' })).getAllByRole('button'))
      expect(b).toBeDisabled();
  });

  it('keeps a decision the product did not record in Contrast, and says so', async () => {
    const d = await friday();
    const chosen = { optionId: 'ask_dock' as const, comment: '', decidedAt: '2026-12-11T09:12:00Z' };
    showLoop(answer(d, { issue: { state: 'failed', chosen } }));
    expect(screen.queryByTestId('analysis-failed')).toBeNull();
    expect(screen.getByTestId('decision-area')).toHaveTextContent(W.PRODUCT_DID_NOT_ANSWER);
    expect(screen.getByTestId(`try-again-${EPISODE}`)).toHaveTextContent('Try again');
  });

  it('marks the kept choice on its card while the product has not confirmed it, and lets no card be chosen', async () => {
    const d = await friday();
    const chosen = { optionId: 'chase_supplier' as const, comment: '', decidedAt: '2026-12-11T09:12:00Z' };
    showLoop(answer(d, { issue: { state: 'failed', chosen } }));
    const radios = within(screen.getByTestId('decision-area')).getAllByRole('radio');
    const checked = radios.filter((r) => (r as HTMLInputElement).checked);
    expect(checked.map((r) => (r as HTMLInputElement).value)).toEqual(['chase_supplier']);
    for (const r of radios) expect(r).toBeDisabled();
  });

  it('says once the product turns out to have recorded a decision it had not confirmed, and only then', async () => {
    const d = await friday();
    const chosen = { optionId: 'ask_dock' as const, comment: '', decidedAt: '2026-12-11T09:12:00Z' };
    const client = createQueryClient();
    const area = (detail: ShortageDetail) => (
      <QueryClientProvider client={client}>
        <DecisionArea detail={detail} timeZone="Europe/London" onRefresh={() => {}} />
      </QueryClientProvider>
    );
    const view = renderUi(area(answer(d, { issue: { state: 'failed', chosen } })));
    expect(screen.getByTestId('decision-area')).toHaveTextContent(W.PRODUCT_DID_NOT_ANSWER);
    expect(screen.queryByTestId('confirmed-after-all')).toBeNull();
    view.rerender(area(answer(d, { issue: { state: 'decided', chosen } })));
    expect(screen.getByTestId('confirmed-after-all')).toHaveTextContent(
      'Supply Chain Orchestrator confirmed it after all.',
    );
    expect(screen.getByTestId('decision-area')).not.toHaveTextContent(W.PRODUCT_DID_NOT_ANSWER);
    view.unmount();
    // A decision recorded the first time says nothing of the kind.
    showLoop(answer(d, { issue: { state: 'decided', chosen } }));
    expect(screen.queryByTestId('confirmed-after-all')).toBeNull();
  });
});

describe('the decided line', () => {
  it("says the decision with its zone, then that it is saved, with the issue's id behind Details", async () => {
    const d = await friday();
    const uid = d.shortage.decisionIssue!.productIssueUid!;
    const chosen = { optionId: 'ask_dock' as const, comment: '', decidedAt: '2026-12-11T09:12:00Z' };
    showLoop(answer(d, { issue: { state: 'decided', chosen } }));
    expect(screen.getByTestId('decided-line')).toHaveTextContent(
      `Decided ${clockTime(chosen.decidedAt, 'Europe/London')} GMT: Ask the dock (A).`,
      { normalizeWhitespace: true },
    );
    expect(screen.getByTestId('decided-line').textContent).not.toContain(uid.slice(0, 8));
    expect(screen.getByTestId('decided-saved')).toHaveTextContent(
      decisionSaved(d.shortage.figures.blockedOrders, d.shortage.partName),
    );
    expect(screen.getByTestId('decided-saved').textContent).not.toContain(uid.slice(0, 8));
    const ids = screen.getByTestId('decided-issue');
    expect(ids.tagName).toBe('DETAILS');
    expect(within(ids).getByText('Details')).toBeInTheDocument();
    expect([...ids.querySelectorAll('li')].map((li) => li.textContent)).toEqual([issueDetail(uid)]);
    expect(W.shortIssueId('CONTRAST-D-A1B2')).toBe('CONTRAST-D-A1B2');
  });
});

describe('the words at the foot and under the figures', () => {
  it('puts the two sentences about this version at the foot, after Decide, and says why the counts differ', async () => {
    showPanel({ current: (x) => x });
    const foot = await screen.findByTestId('shortage-foot');
    expect(within(foot).getByTestId('receipts-sentence')).toHaveTextContent(W.RECEIPTS_NOT_RECORDED);
    expect(foot).not.toHaveTextContent(/next version/);
    const decide = screen.getByTestId('decision-area');
    expect(decide.compareDocumentPosition(foot) & Node.DOCUMENT_POSITION_FOLLOWING).toBeTruthy();
    expect(screen.getAllByText(W.RECEIPTS_NOT_RECORDED)).toHaveLength(1);
    expect(screen.getByTestId('figures-first-reason')).toHaveTextContent(
      'An order counted here may show another reason on the board: the board shows the first thing that stops it.',
    );
  });
});

describe('a decision asked for again, and a shortage resolved', () => {
  it('E5 line and the earlier decision struck through, for each trigger', async () => {
    const d = await friday();
    const sentence =
      "Decided 09:12: ask the dock about Cocoa Ridge Chocolatiers' 440 candy canes, promised Wed 9 Dec.";
    const words = {
      receipt: 'Review again: a receipt was recorded',
      next_day_review: 'Review again: the planning date moved',
      evidence_changed: 'Review again: the evidence changed',
    } as const;
    for (const [trigger, line] of Object.entries(words)) {
      const { unmount } = showLoop(
        answer(d, {
          shortage: {
            lastTrigger: trigger as keyof typeof words,
            previousAction: { optionId: 'ask_dock', decidedAt: '2026-12-11T09:12:00Z', sentence },
          },
        }),
      );
      expect(screen.getByTestId('re-review-line')).toHaveTextContent(line);
      const struck = screen.getByTestId('previous-action');
      expect(struck.tagName).toBe('S');
      expect(struck).toHaveTextContent(sentence);
      expect(struck.parentElement).toHaveTextContent(`Earlier decision, replaced: ${sentence}`);
      unmount();
    }
  });

  it('shows no E5 line while nothing asks for the decision again', async () => {
    const d = await friday();
    showLoop(answer(d, { shortage: { lastTrigger: null, previousAction: null } }));
    expect(screen.queryByTestId('re-review-line')).toBeNull();
    expect(screen.queryByTestId('previous-action')).toBeNull();
  });

  it('resolved with its plan, and with the time alone while the plan is not given', async () => {
    const d = await friday();
    const resolvedAt = '2026-12-12T08:05:00Z';
    const time = clockTime(resolvedAt, 'Europe/London');
    const resolved = answer(d, { shortage: { state: 'resolved', resolvedAt, resolvedPlanId: 'pl-1-7' } });
    expect(lineOf(resolved.shortage, 'Europe/London')).toBe(`No longer short since plan pl-1-7, ${time} GMT`);
    const bare = answer(d, { shortage: { state: 'resolved', resolvedAt, resolvedPlanId: null } });
    expect(lineOf(bare.shortage, 'Europe/London')).toBe(`No longer short since ${time} GMT`);
  });
});

describe('the proposal kept after the evidence moved', () => {
  it('answers each row of the table: kept, replaced or dropped', async () => {
    const d = await friday();
    const r2 = { decisionIssueId: 'di-1-PART001-1-r2', state: 'raising' as const, route: 'api' as const };
    expect(heldView(null, d)).toEqual({ shown: d, held: false });
    const again = answer(d, { issue: { evidenceRevision: 1 } });
    expect(heldView(d, again)).toEqual({ shown: again, held: false });
    for (const fresh of [
      answer(d, { issue: { state: 'superseded' } }),
      answer(d, { evidenceChanged: true }),
      answer(d, { issue: r2 }),
    ])
      expect(heldView(d, fresh)).toEqual({ shown: d, held: true });
    for (const fresh of [
      answer(d, { issue: { state: 'deciding' } }),
      answer(d, { issue: { state: 'decided' } }),
      answer(d, { shortage: { state: 'resolved' } }),
      answer(d, { shortage: { state: 'action_outstanding' }, issue: r2 }),
      answer(d, { shortage: { episodeId: 'se-1-PART002-1' }, issue: r2 }),
    ])
      expect(heldView(d, fresh)).toEqual({ shown: fresh, held: false });
  });

  it('shows the kept proposal read only, its issue replaced and no Decide', async () => {
    const d = await friday();
    showLoop(d, { held: true });
    expect(screen.getByTestId('product-step-task')).toHaveTextContent('Replaced · the evidence changed');
    expect(screen.getByTestId('evidence-changed')).toHaveTextContent(
      /^Evidence changed since this proposal$/,
    );
    expect(screen.getByRole('button', { name: 'Refresh' })).toHaveAttribute('data-testid', 'refresh');
    expect(screen.queryByRole('group', { name: 'Decide' })).toBeNull();
    expect(screen.queryByTestId('open-worklist')).toBeNull();
  });

  it('held after a supersede in base, then Refresh shows r2 with no raised-by line', async () => {
    const user = userEvent.setup();
    const r2 = { decisionIssueId: 'di-1-PART001-1-r2', state: 'raising' as const, route: 'api' as const };
    const edit = { current: (x: ShortageDetail) => answer(x, { issue: { route: 'kpi' } }) };
    const { reads } = showPanel(edit);
    expect(await screen.findByTestId('raised-by')).toBeInTheDocument();
    await screen.findByRole('group', { name: 'Decide' });
    // The planning date moves: the next read holds the successor.
    edit.current = (x) => answer(x, { issue: r2 });
    const before = reads.shortage;
    await waitFor(() => expect(reads.shortage).toBeGreaterThan(before), {
      timeout: (HELD_CHECK_SECONDS + 2) * 1000,
    });
    const notice = await screen.findByTestId('evidence-changed');
    expect(notice).toHaveTextContent('Evidence changed since this proposal');
    for (const id of ['ask_dock', 'chase_supplier', 'hold_review'])
      expect(screen.getByTestId(`option-${id}`)).toBeInTheDocument();
    expect(screen.getByTestId('product-step-task')).toHaveTextContent('Replaced · the evidence changed');
    expect(screen.queryByRole('group', { name: 'Decide' })).toBeNull();
    await user.click(screen.getByRole('button', { name: 'Refresh' }));
    await waitFor(() => expect(screen.queryByTestId('evidence-changed')).toBeNull());
    expect(screen.queryByTestId('raised-by')).toBeNull();
    expect(screen.getByTestId('product-step-raise')).toHaveTextContent('Creating the issue');
    expect(reads.analyse).toBe(0);
  }, 20_000);

  it('held after evidenceChanged in a visitor workspace, Refresh calls analyse', async () => {
    const user = userEvent.setup();
    const edit = { current: (x: ShortageDetail) => answer(x, { kind: 'visitor' }) };
    const { reads } = showPanel(edit);
    await screen.findByRole('group', { name: 'Decide' });
    edit.current = (x) => answer(x, { kind: 'visitor', evidenceChanged: true });
    expect(
      await screen.findByTestId('evidence-changed', {}, { timeout: (HELD_CHECK_SECONDS + 2) * 1000 }),
    ).toBeInTheDocument();
    expect(screen.queryByRole('group', { name: 'Decide' })).toBeNull();
    edit.current = (x) => answer(x, { kind: 'visitor' });
    await user.click(screen.getByRole('button', { name: 'Refresh' }));
    await waitFor(() => expect(reads.analyse).toBe(1));
    await waitFor(() => expect(screen.queryByTestId('evidence-changed')).toBeNull());
    expect(screen.getByRole('group', { name: 'Decide' })).toBeInTheDocument();
  }, 20_000);
});

describe('the read every few seconds while a decision is awaited', () => {
  /** The timers the panel sets with the re-read's period. */
  const rereads = (set: { mock: { calls: unknown[][]; results: { value: unknown }[] } }) =>
    set.mock.calls
      .map((c, i) => ({ tick: c[0] as () => void, ms: c[1], id: set.mock.results[i].value }))
      .filter((c) => c.ms === HELD_CHECK_SECONDS * 1000);

  it('reads the shortage again every 5 seconds while awaited, and stops when the view closes', async () => {
    const set = vi.spyOn(globalThis, 'setInterval');
    const clear = vi.spyOn(globalThis, 'clearInterval');
    const edit = { current: (x: ShortageDetail) => x };
    const { reads, unmount, client } = showPanel(edit, WORKLIST);
    await screen.findByRole('group', { name: 'Decide' });
    await userEvent.click(screen.getByTestId('product-record-open'));
    expect(await screen.findByTestId('open-worklist')).toHaveAttribute('href', WORKLIST);
    const timers = rereads(set);
    expect(timers).toHaveLength(1);
    const first = reads.shortage;
    act(() => timers[0].tick());
    await vi.waitFor(() => expect(reads.shortage).toBe(first + 1));
    await vi.waitFor(() => expect(client.isFetching()).toBe(0));
    act(() => timers[0].tick());
    await vi.waitFor(() => expect(reads.shortage).toBe(first + 2));
    expect(clear).not.toHaveBeenCalledWith(timers[0].id);
    unmount();
    expect(clear).toHaveBeenCalledWith(timers[0].id);
  });

  it('shows an answer slower than the period: the next tick leaves the read under way to finish', async () => {
    const set = vi.spyOn(globalThis, 'setInterval');
    const edit = { current: (x: ShortageDetail) => x };
    let holding = false;
    const started: ReturnType<typeof gate>[] = [];
    const { client } = showPanel(edit, null, () => {
      if (!holding) return undefined;
      const g = gate();
      started.push(g);
      return g.closed;
    });
    await screen.findByRole('group', { name: 'Decide' });
    await vi.waitFor(() => expect(client.isFetching()).toBe(0));
    const [timer] = rereads(set);
    holding = true;
    edit.current = (x) => answer(x, { issue: { state: 'decided' } });
    act(() => timer.tick());
    await vi.waitFor(() => expect(started).toHaveLength(1));
    // The period passes again while the first read has not answered.
    act(() => timer.tick());
    expect(started).toHaveLength(1);
    started[0].open();
    await waitFor(() => expect(screen.getByTestId('product-step-task')).toHaveTextContent('Decided'));
  });

  it('sets no re-read once the decision is saved', async () => {
    const set = vi.spyOn(globalThis, 'setInterval');
    const edit = { current: (x: ShortageDetail) => answer(x, { issue: { state: 'decided' } }) };
    showPanel(edit);
    expect(await screen.findByTestId('product-step-task')).toHaveTextContent('Decided');
    expect(rereads(set)).toHaveLength(0);
  });
});

describe('an effect past the limit on the shortage view', () => {
  it('says "Not calculated" and, once, why, after the basis in force', async () => {
    const d = await friday();
    const pick = d.shortage.decisionIssue!.options.find((o) => o.optionId === d.evidence.rulesPick)!;
    const inbound = d.evidence.inbound.map((s) =>
      s.shipmentId === pick.shipmentId
        ? {
            ...s,
            whatItFrees: {
              ...s.whatItFrees,
              computed: false,
              ordersGained: null,
              basketsGained: null,
              ordersLost: null,
              basketsLost: null,
              netOrders: null,
              netBaskets: null,
            },
          }
        : s,
    );
    const left = { ...d, evidence: { ...d.evidence, inbound } };
    const n = inbound.length;
    // Under "How the options were ranked", after the ranking: the effect's own box is gone.
    const { rerender } = renderUi(<ProposalBlock detail={left} />);
    expect(screen.getByTestId('effects-limit-note')).toHaveTextContent(/^Not calculated\. /);
    expect(screen.getByTestId('effects-limit-note')).toHaveTextContent(
      `Not calculated for 1 of these ${n} shipments. Effects are calculated for up to ${n - 1} shipments: those past ` +
        'their promised date first, then the rest by promised date, earliest first.',
    );
    rerender(<ProposalBlock detail={left} overdueBasis="past_eta" />);
    expect(screen.getByTestId('effects-limit-note')).toHaveTextContent(
      'those past their expected date first',
    );
    rerender(<ProposalBlock detail={d} />);
    expect(screen.queryByTestId('effects-limit-note')).toBeNull();
  });

  it('writes the words of the limit with the figures it is given', () => {
    expect(
      P.effectsLimitNote({ notCalculated: 8, shipments: 20, calculated: 12, overdueBasis: 'past_committed' }),
    ).toBe(
      'Not calculated for 8 of these 20 shipments. Effects are calculated for up to 12 shipments: those past their ' +
        'promised date first, then the rest by promised date, earliest first.',
    );
    expect(
      P.effectNotCalculated({
        supplierName: 'Prairie Crunch Snacks',
        what: '80 butter sugar cookies',
        promised: 'Wed 16 Dec',
      }),
    ).toBe(
      'The Prairie Crunch Snacks shipment: 80 butter sugar cookies, promised Wed 16 Dec. If it is received: not calculated.',
    );
  });
});

describe("the reader's own decision on the view", () => {
  it('gives the focus the pressed button lost to the Decided line, and opens no explanation until the reader leaves it', async () => {
    const user = userEvent.setup();
    showPanel({ current: (d) => d });
    await user.click(await screen.findByRole('radio', { name: /^A Ask the dock/ }, { timeout: 10_000 }));
    await user.click(screen.getByTestId('decide-button'));
    const line = await screen.findByTestId('decided-line', {}, { timeout: 10_000 });
    // The pressed button is gone: the line that answers the press holds the focus, not the page's body.
    await waitFor(() => expect(line).toHaveFocus());
    // The pointer still rests where the button was, now on this line: it is no tab stop yet and carries no
    // explanation, so nothing opens over the cards.
    expect(line).toHaveAttribute('tabindex', '-1');
    expect(line).not.toHaveAccessibleDescription();
    // Once the reader leaves the line it is explained as every time of the reader's own action is.
    fireEvent.blur(line);
    await waitFor(() =>
      expect(screen.getByTestId('decided-line')).toHaveAccessibleDescription(
        "The real time in the warehouse's time zone; the plan is for the snapshot's day. A new decision is asked for after a receipt, the next day's review or a change in the evidence.",
      ),
    );
    expect(screen.getByTestId('decided-line')).toHaveAttribute('tabindex', '0');
  }, 30_000);
});

describe('the view opened after the board read the shortage', () => {
  /** The panel over what the board read earlier, its own first read held back until the test lets it answer. */
  function over(early: ShortageDetail) {
    mockApi();
    const inner = globalThis.fetch;
    const wait = gate();
    vi.stubGlobal('fetch', async (input: RequestInfo | URL, init?: RequestInit) => {
      const url = typeof input === 'string' || input instanceof URL ? String(input) : input.url;
      const read = (init?.method ?? 'GET').toUpperCase() === 'GET';
      if (read && new URL(url, 'http://localhost').pathname.endsWith(`/shortages/${EPISODE}`))
        await wait.closed;
      return inner(input, init);
    });
    const client = createQueryClient();
    client.setQueryData(keys.shortage(EPISODE), early);
    renderUi(
      <QueryClientProvider client={client}>
        <ShortagePanel episodeId={EPISODE} />
      </QueryClientProvider>,
    );
    return wait;
  }

  it('waits for its own first read rather than draw an issue that was still being raised when the board read it', async () => {
    mockApi({ startState: 'raising', analysisMs: 86_400_000 });
    const early = await getShortage(EPISODE);
    expect(early.shortage.decisionIssue?.state ?? 'raising').toBe('raising');
    // Minutes later the issue is analysed and awaits its decision; the page still holds the board's read.
    const wait = over(early);
    await new Promise((done) => setTimeout(done, 200));
    expect(document.body).not.toHaveTextContent('raising the issue');
    expect(screen.queryByTestId('proposal-analysing')).toBeNull();
    expect(screen.queryByTestId('fix-pick-wait')).toBeNull();
    expect(screen.queryByTestId('decision-area')).toBeNull();
    wait.open();
    expect(await screen.findByTestId('proposal-rank', {}, { timeout: 10_000 })).toBeInTheDocument();
    expect(document.body).not.toHaveTextContent('raising the issue');
    expect(screen.queryByTestId('proposal-analysing')).toBeNull();
  }, 30_000);

  it('draws at once a decision the board read as awaited, while it reads the shortage again', async () => {
    const early = await friday();
    expect(early.shortage.decisionIssue?.state).toBe('awaiting_decision');
    const wait = over(early);
    expect(await screen.findByTestId('decision-area', {}, { timeout: 10_000 })).toBeInTheDocument();
    expect(screen.getByTestId('proposal-rank')).toBeInTheDocument();
    wait.open();
  }, 30_000);
});

/** The answer with one shipment's own effect replaced, on its row and on the option that names it, as the other
 * reading of the shelf life's last day gives other figures for the same shipments. */
function withEffect(d: ShortageDetail, shipmentId: string, gained: number, lost: number): ShortageDetail {
  const set = <T extends { ordersGained: number | null; ordersLost: number | null }>(e: T): T => ({
    ...e,
    ordersGained: gained,
    ordersLost: lost,
    netOrders: gained - lost,
  });
  const issue = d.shortage.decisionIssue;
  return {
    ...d,
    shortage: {
      ...d.shortage,
      decisionIssue: issue && {
        ...issue,
        options: issue.options.map((o) =>
          o.shipmentId === shipmentId && o.effect ? { ...o, effect: set(o.effect) } : o,
        ),
      },
    },
    evidence: {
      ...d.evidence,
      inbound: d.evidence.inbound.map((s) =>
        s.shipmentId === shipmentId ? { ...s, whatItFrees: set(s.whatItFrees) } : s,
      ),
    },
  };
}

/** The shipment an option of the answer names. */
const shipOf = (d: ShortageDetail, optionId: string) => {
  const o = d.shortage.decisionIssue!.options.find((x) => x.optionId === optionId)!;
  return d.evidence.inbound.find((s) => s.shipmentId === o.shipmentId)!;
};
const qtyOf = (d: ShortageDetail, s: ShortageDetail['evidence']['inbound'][number]) =>
  s.lines.filter((l) => l.partId === d.shortage.partId).reduce((n, l) => n + l.quantity, 0);
const signed = (n: number) => (n > 0 ? `+${count(n)}` : n < 0 ? `-${count(-n)}` : '0');

describe('what to do first, and the tiles of the shipment the rules recommend', () => {
  it("asks the rules' first option as a question at the top, its shipment named from the answer", async () => {
    const d = await friday();
    expect(d.evidence.rulesPick).toBe('ask_dock');
    const ship = shipOf(d, 'ask_dock');
    const e = ship.whatItFrees;
    const b = d.shortage.figures.blockedOrders;
    showLoop(d);
    const line = screen.getByTestId('shortage-action');
    // Every name read from the answer: the shipment the option names, its quantity, its status. Its effect, gained,
    // lost and net, is the tiles' under it; the sentence under the question says it loses no ready order.
    expect(screen.getByTestId('shortage-question').textContent).toBe(
      `Ask the dock first: have ${ship.supplierName}' ${count(qtyOf(d, ship))} packs of candy canes, ` +
        `${inboundStatusInSentence(ship, d.context.planningDate)}, arrived?`,
    );
    expect(e.ordersLost).toBe(0);
    expect(screen.getByTestId('shortage-aim')).toHaveTextContent(
      `They free all ${count(b.overdue + b.today)} orders due now with none lost.`,
    );
    // The Friday words, word for word (the 117 packs' names are the same under both readings of the 21st day).
    expect(screen.getByTestId('shortage-question').textContent).toBe(
      "Ask the dock first: have Prairie Crunch Snacks' 117 packs of candy canes, expected today, arrived?",
    );
    // It stands before the tiles, the first thing under the state line.
    expect(
      line.compareDocumentPosition(screen.getByTestId('shortage-result')) & Node.DOCUMENT_POSITION_FOLLOWING,
    ).toBeTruthy();
  });

  it("shows the recommended shipment's tiles first, then the late shipment's, each named, never only the late one", async () => {
    const d = await friday();
    const late = firstLateShipment(d)!;
    const pick = shipOf(d, 'ask_dock');
    expect(pick.shipmentId).not.toBe(late.shipmentId);
    showLoop(d);
    const lead = screen.getByTestId('result-lead');
    const shown = screen.getByTestId('result-shown');
    expect(lead.compareDocumentPosition(shown) & Node.DOCUMENT_POSITION_FOLLOWING).toBeTruthy();
    // Each row's figures for every date: more ready, become short and net, each in its own column.
    const words = (s: typeof late) => [
      `+${count(s.whatItFrees.ordersGained!)}`,
      s.whatItFrees.ordersLost ? count(s.whatItFrees.ordersLost) : 'none',
      signed(s.whatItFrees.ordersGained! - s.whatItFrees.ordersLost!),
    ];
    const figures = (row: HTMLElement, at: 'lead' | 'result') =>
      (['gained', 'lost', 'net'] as const).map(
        (c) => within(row).getByTestId(`${at}-${c}`).querySelector('.cmp-fig')!.textContent,
      );
    expect(figures(lead, 'lead')).toEqual(words(pick));
    expect(figures(shown, 'result')).toEqual(words(late));
    // The shipment the rules recommend, named as the packs control names it: expected on the planning date.
    const caption = screen.getByTestId('result-lead-caption');
    expect(caption.querySelector('.cmp-name-main')!.textContent).toBe(
      `Today's ${count(qtyOf(d, pick))} packs`,
    );
    expect(caption.querySelector('.cmp-name-sub')!.textContent).toBe(
      `${pick.supplierName}, ${inboundStatusInSentence(pick, d.context.planningDate)} · recommended by the rules`,
    );
    expect(screen.getByTestId('result-shown-caption')).toHaveTextContent(
      `The late ${count(qtyOf(d, late))} packs ${late.supplierName}, ` +
        `${inboundStatusInSentence(late, d.context.planningDate)}`,
    );
    expect(screen.getByTestId('result-basis')).toHaveTextContent(A.BOTH_BASIS);
    // Each figure stays whole: one line, its sign with it.
    const net = within(shown).getByTestId('result-net');
    expect(net.querySelector('.cmp-fig')).toHaveTextContent(
      signed(late.whatItFrees.ordersGained! - late.whatItFrees.ordersLost!),
    );
  });

  it('holds under the other reading of the 21st day: the 117 is still recommended, with the late shipment beside it', async () => {
    // The other reading gives the late 440 packs other figures (104 ready, 9 short, net +95) and the 117 the same.
    const base = await friday();
    const d = withEffect(base, firstLateShipment(base)!.shipmentId, 104, 9);
    showLoop(d);
    expect(screen.getByTestId('shortage-question')).toHaveTextContent(
      /^Ask the dock first: have Prairie Crunch Snacks' 117 packs/,
    );
    expect(screen.getByTestId('shortage-aim')).toHaveTextContent(
      'The late 440 free more overall (net +95) but lose 9 ready orders.',
    );
    const row = (at: 'lead' | 'result') =>
      (['gained', 'lost', 'net'] as const).map(
        (c) => screen.getByTestId(`${at}-${c}`).querySelector('.cmp-fig')!.textContent,
      );
    expect(row('lead')).toEqual(['+56', 'none', '+56']);
    expect(row('result')).toEqual(['+104', '9', '+95']);
  });

  it('names the late shipment when the rules put chasing it first, in one row of tiles', async () => {
    const base = await friday();
    const d: ShortageDetail = { ...base, evidence: { ...base.evidence, rulesPick: 'chase_supplier' } };
    const late = firstLateShipment(d)!;
    expect(shipOf(d, 'chase_supplier').shipmentId).toBe(late.shipmentId);
    const e = late.whatItFrees;
    showLoop(d);
    expect(screen.getByTestId('shortage-question').textContent).toBe(
      `Ask ${late.supplierName} first: when will their ${count(qtyOf(d, late))} packs of candy canes, ` +
        `${inboundStatusInSentence(late, d.context.planningDate)}, arrive?`,
    );
    // It makes ready orders short: no sentence of what it frees with none lost.
    expect(e.ordersLost).toBeGreaterThan(0);
    expect(screen.queryByTestId('shortage-aim')).toBeNull();
    expect(screen.queryByTestId('result-lead')).toBeNull();
    expect(screen.getByTestId('result-lost')).toBeVisible();
  });

  it('says nothing to do once the decision is made, and leads the tiles with the decided shipment', async () => {
    const base = await friday();
    const pick = shipOf(base, 'ask_dock');
    const d = answer(base, {
      issue: { state: 'decided' as const },
      shortage: {
        state: 'action_outstanding',
        actionOutstanding: {
          optionId: 'ask_dock',
          decidedAt: '2026-12-11T22:24:00Z',
          sentence: 'ask the dock',
        },
      },
    });
    expect(actionSentence(d)).toBeNull();
    expect(leadOf(d)).toMatchObject({ decided: true, ship: { shipmentId: pick.shipmentId } });
    renderUi(
      <QueryClientProvider client={createQueryClient()}>
        <FixBlock detail={d} worklistUrl={null} timeZone="Europe/London" />
      </QueryClientProvider>,
    );
    expect(screen.queryByTestId('shortage-action')).toBeNull();
    expect(screen.getByTestId('result-lead-caption').textContent).toBe(
      "Today's 117 packs Prairie Crunch Snacks, expected today · your decision",
    );
  });

  it('says what to do with an option that names no shipment in its own sentence', () => {
    expect(
      A.recommendedAction({
        optionId: 'hold_review',
        sentence: "Hold the blocked orders until the next day's review.",
        shipment: null,
        effect: null,
        dueNow: 3,
      }),
    ).toBe("What to do first: hold the blocked orders until the next day's review.");
  });

  it('says in Why not? that the order is among those freed, only where every order due now is', () => {
    const shipment = {
      supplierName: 'Prairie Crunch Snacks',
      what: '117 packs of candy canes',
      single: false,
      status: 'expected today',
    };
    const effect = { ordersGained: 56, ordersLost: 0, gainedDueNow: 3 };
    const say = (thisOrder: boolean, gainedDueNow = 3, dueNow = 3) =>
      A.recommendedAction({
        optionId: 'ask_dock',
        sentence: '',
        shipment,
        effect: { ...effect, gainedDueNow },
        dueNow,
        thisOrder,
      });
    expect(say(true)).toContain(
      'make 56 more orders ready, this order and the 2 others due now among them, and none short',
    );
    expect(say(true, 1, 1)).toContain('this order among them');
    expect(say(true, 2, 3)).toContain('2 of the 3 due now among them');
    expect(say(false, 0, 3)).toContain('make 56 more orders ready and none short, net +56.');
  });
});

describe('the way to how many packs are enough', () => {
  it('puts one line under the tiles, before the options, that says the boundary and lands on the first loss', async () => {
    const user = userEvent.setup();
    showPanel({ current: (d) => d });
    const link = await screen.findByTestId('packs-link', {}, { timeout: 5_000 });
    const tiles = screen.getByTestId('shortage-result');
    const line = screen.getByTestId('packs-link-line');
    // The slot under the tiles opens with the line, then the options.
    expect(tiles.nextElementSibling!.firstElementChild).toBe(line);
    const options = await screen.findByTestId('option-cards', {}, { timeout: 5_000 });
    expect(line.compareDocumentPosition(options) & Node.DOCUMENT_POSITION_FOLLOWING).toBeTruthy();
    expect(link).toHaveTextContent(/^If today's 117 do not arrive: /);
    const boundary = await screen.findByTestId('packs-boundary', {}, { timeout: 5_000 });
    expect(boundary).toHaveTextContent(
      /^If today's 117 do not arrive: \d+ of the late \d+ free all \d+ due now, and the \d+(st|nd|rd|th) makes a ready order short\. Compare \d+ and \d+ packs$/,
    );
    await user.click(within(boundary).getByRole('button', { name: /^Compare \d+ and \d+ packs$/ }));
    expect(screen.getByTestId('packs-stop-loss')).toHaveFocus();
  });
});

describe("the product's steps in the record, with each time's zone", () => {
  it('says when the issue was raised and analysed with the zone after each time', async () => {
    const d = await friday();
    const shown = answer(d, {
      issue: {
        raisedAt: '2026-12-11T16:09:12Z',
        analysedAt: '2026-12-11T16:10:30Z',
        analysisProcess: 'Contrast.BP',
      },
    });
    renderUi(
      <QueryClientProvider client={createQueryClient()}>
        <ProductSteps detail={shown} worklistUrl={null} timeZone="Europe/London" />
      </QueryClientProvider>,
    );
    await userEvent.click(screen.getByTestId('product-record-open'));
    expect(screen.getByTestId('product-place-raise')).toHaveTextContent(/raised 16:09 GMT$/);
    expect(screen.getByTestId('product-place-analyse')).toHaveTextContent(/, 16:10 GMT$/);
    expect(screen.getByTestId('product-places')).not.toHaveTextContent(/\d\d:\d\d(?! GMT)/);
  });
});

describe("the shortage's times, each with its zone", () => {
  it('names the zone after the time a shortage was resolved, a decision was made, and one before a receipt', async () => {
    const d = await friday();
    const resolved = {
      ...d.shortage,
      state: 'resolved',
      resolvedAt: '2026-12-11T09:12:00Z',
      resolvedPlanId: 'pl-1-4',
    } as ShortageDetail['shortage'];
    expect(lineOf(resolved, 'Europe/London')).toMatch(/, 09:12 GMT$/);
    expect(boardLineOf(resolved, 'Europe/London')).toMatch(/, 09:12 GMT$/);
    const decided = {
      ...d.shortage,
      state: 'action_outstanding',
      actionOutstanding: {
        optionId: 'ask_dock',
        decidedAt: '2026-12-11T20:25:00Z',
        sentence: 'Decided 20:25: ask the dock.',
      },
    } as ShortageDetail['shortage'];
    expect(boardLineOf(decided, 'Europe/London')).toMatch(/ Decided 20:25 GMT: ask the dock\.$/);
    expect(lineOf(decided, 'Europe/London')).toBe(`Decided 20:25 GMT: ask the dock. ${W.STILL_SHORT}`);
    renderUi(
      <ReReview
        detail={answer(d, {
          shortage: {
            lastTrigger: 'receipt',
            previousAction: {
              optionId: 'ask_dock',
              decidedAt: '2026-12-11T10:12:00Z',
              sentence: 'Decided 10:12: x.',
            },
          } as Partial<ShortageDetail['shortage']>,
        })}
        timeZone="Europe/London"
      />,
    );
    expect(screen.getByTestId('previous-action')).toHaveTextContent(
      'Decided 10:12 GMT, before the receipt: ask the dock.',
    );
  });
});

// The whole choice on one screen: the advice once, the title with its state, the option cards without an empty band or
// the instance's own sentence, and the rest under four closed headings. Each figure is read from the answer of a default
// start, and again from the late shipment's effect on a start that counts the shelf life's last day.
describe('the whole choice on one screen', () => {
  /** The late shipment's effect as a start that counts the shelf life's last day gives it, at its full quantity. */
  const underCounts = (d: ShortageDetail): ShortageDetail => {
    const other = counted as unknown as {
      packs: { fullQuantity: number };
      at: { quantity: number; ordersGained: number; ordersLost: number; gainedDueNow: number }[];
    };
    const at = other.at.find((a) => a.quantity === other.packs.fullQuantity)!;
    const late = firstLateShipment(d)!;
    return withEffect(d, late.shipmentId, at.ordersGained, at.ordersLost);
  };
  const readings: [string, (d: ShortageDetail) => ShortageDetail][] = [
    ['a default start', (d) => d],
    ["a start that counts the shelf life's last day", underCounts],
  ];

  for (const [name, reading] of readings) {
    it(`asks the advice as a question, then says its aim once, on ${name}`, async () => {
      const d = reading(await friday());
      const ship = shipOf(d, 'ask_dock');
      const late = firstLateShipment(d)!;
      const e = late.whatItFrees;
      const advice = adviceOf(d)!;
      expect(advice.question).toBe(
        `Ask the dock first: have ${ship.supplierName}' ${qtyOf(d, ship)} packs of candy canes, expected today, arrived?`,
      );
      const lost = e.ordersLost!;
      expect(lost).toBeGreaterThan(0);
      expect(advice.aim).toBe(
        `They free all 3 orders due now with none lost. The late ${qtyOf(d, late)} free more overall ` +
          `(net ${signed(e.ordersGained! - lost)}) but lose ${lost} ready ${lost === 1 ? 'order' : 'orders'}.`,
      );
      showLoop(d);
      expect(screen.getByTestId('shortage-question')).toHaveTextContent(advice.question);
      expect(screen.getByTestId('shortage-aim')).toHaveTextContent(advice.aim!);
      expect(document.body.textContent).not.toContain('What to do first');
      expect(screen.getAllByTestId('shortage-action')).toHaveLength(1);
    });
  }

  it('says what the shipment frees alone where no other frees more, and nothing where it loses a ready order', async () => {
    const d = await friday();
    const ship = shipOf(d, 'ask_dock');
    const late = firstLateShipment(d)!;
    // The late shipment frees no more than the recommended one: the second form, its later orders from the answer.
    const smaller = withEffect(d, late.shipmentId, 10, 2);
    const freed = ship.whatItFrees.gainedDueNow!;
    expect(adviceOf(smaller)!.aim).toBe(
      `They free all 3 orders due now and ${ship.whatItFrees.ordersGained! - freed} later ones, with none lost.`,
    );
    // The recommended shipment itself makes a ready order short: no second line.
    expect(adviceOf(withEffect(smaller, ship.shipmentId, 20, 1))!.aim).toBeNull();
  });

  it('says the rule under the advice where it asks the dock about the shipment the first rule names, and only there', async () => {
    const d = await friday();
    const ship = shipOf(d, 'ask_dock');
    const late = firstLateShipment(d)!;
    const other = d.evidence.inbound.find(
      (s) => s.shipmentId !== ship.shipmentId && s.shipmentId !== late.shipmentId,
    )!;
    // One shipment's effect as a test sets it: what it frees due now and whether it makes a ready order short.
    const frees = (a: ShortageDetail, id: string, set: Record<string, unknown>): ShortageDetail => ({
      ...a,
      evidence: {
        ...a.evidence,
        inbound: a.evidence.inbound.map((s) =>
          s.shipmentId === id ? { ...s, whatItFrees: { ...s.whatItFrees, ...set } } : s,
        ),
      },
    });
    // On both readings of the 21st day, and with the aim's second form, the rule stands under the aim.
    for (const r of [d, withEffect(d, late.shipmentId, 104, 9), withEffect(d, late.shipmentId, 10, 2)])
      expect(adviceOf(r)!.rule).toBe(V.ADVICE_RULE);
    showLoop(d);
    const rule = screen.getByTestId('shortage-rule');
    expect(rule.textContent).toBe(
      'The rules ask first about the delivery that makes the most orders due now ready without making a ready order short.',
    );
    expect(within(screen.getByTestId('shortage-action')).getByTestId('shortage-rule')).toBe(rule);
    expect(
      screen.getByTestId('shortage-aim').compareDocumentPosition(rule) & Node.DOCUMENT_POSITION_FOLLOWING,
    ).toBeTruthy();
    // The asked shipment makes a ready order short, as where the rules fall back on the overdue one: no rule.
    expect(adviceOf(withEffect(d, ship.shipmentId, 20, 1))).toMatchObject({ aim: null, rule: null });
    // Another shipment that makes no ready order short would free more orders due now: the words would not hold.
    const freed = ship.whatItFrees.gainedDueNow!;
    expect(adviceOf(frees(d, other.shipmentId, { ordersLost: 0, gainedDueNow: freed + 1 }))!.rule).toBeNull();
    // One that frees as many keeps them: it shares the most.
    expect(adviceOf(frees(d, other.shipmentId, { ordersLost: 0, gainedDueNow: freed }))!.rule).toBe(
      V.ADVICE_RULE,
    );
    // One that frees more but makes a ready order short is not of the rule's shipments.
    expect(adviceOf(frees(d, other.shipmentId, { ordersLost: 1, gainedDueNow: freed + 1 }))!.rule).toBe(
      V.ADVICE_RULE,
    );
    // A shipment whose effect is not worked out: the answer cannot show the most.
    expect(adviceOf(frees(d, other.shipmentId, { computed: false, ordersLost: null }))!.rule).toBeNull();
    // Chasing the supplier first, holding, and a decision in force: no rule.
    expect(adviceOf({ ...d, evidence: { ...d.evidence, rulesPick: 'chase_supplier' } })!.rule).toBeNull();
    expect(adviceOf({ ...d, evidence: { ...d.evidence, rulesPick: 'hold_review' } })!.rule).toBeNull();
    expect(adviceRuleOf(answer(d, { issue: { state: 'decided' as const } }))).toBeNull();
  });

  it("names the product's issue analysis in the options' heading once it has analysed the issue", async () => {
    const d = await friday();
    expect(optionsHeading(d)).toBe(P.OPTIONS_IN_PRODUCT);
    // Before the analysis, and for an issue the workspace simulates, the plain words.
    expect(optionsHeading(answer(d, { issue: { state: 'raising' as const } }))).toBe(W.OPTIONS_HEADING);
    expect(optionsHeading(answer(d, { issue: { state: 'analysing' as const } }))).toBe(W.OPTIONS_HEADING);
    expect(optionsHeading(answer(d, { issue: { simulated: true } }))).toBe(W.OPTIONS_HEADING);
    expect(optionsHeading(answer(d, { issue: null }))).toBe(W.OPTIONS_HEADING);
    showLoop(d);
    // One accessible name for the group: the heading alone, with how the options were ranked beside it, not in it.
    const group = screen.getByRole('radiogroup', {
      name: "Options the rules produce, kept in Supply Chain Orchestrator's issue analysis",
    });
    expect(group).toHaveAccessibleName(P.OPTIONS_IN_PRODUCT);
    const heading = screen.getByRole('heading', { level: 3, name: P.OPTIONS_IN_PRODUCT });
    expect(heading.parentElement).toContainElement(screen.getByTestId('proposal-source'));
  });

  it("keeps the options' plain heading for a simulated issue, which the product never holds", async () => {
    showLoop(answer(await friday(), { issue: { simulated: true } }));
    expect(screen.getByRole('radiogroup')).toHaveAccessibleName('Options the rules produce');
    expect(document.body.textContent).not.toContain('issue analysis');
  });

  it('joins the state line to the title while a decision is awaited, with no "Decision needed."', async () => {
    showPanel({ current: (d) => d });
    const title = await screen.findByTestId('shortage-title', {}, { timeout: 10_000 });
    await waitFor(() => expect(title).toHaveTextContent('Candy canes: short. 3 orders due now blocked.'));
    expect(within(title).getByTestId('shortage-state-line')).toHaveTextContent('3 orders due now blocked.');
    expect(document.querySelector('.sh-panel')!.textContent).not.toContain('Decision needed.');
    expect(document.querySelector('.sh-panel')!.textContent).not.toContain('What to do first');
  }, 20_000);

  it('keeps the state line in the title once decided, so the line under the cards is the one that says Decided', async () => {
    const chosen = { optionId: 'ask_dock' as const, comment: '', decidedAt: '2026-12-11T14:12:00Z' };
    const decided = (d: ShortageDetail) =>
      answer(d, {
        issue: { state: 'decided', chosen },
        shortage: {
          state: 'action_outstanding',
          actionOutstanding: {
            optionId: 'ask_dock',
            decidedAt: chosen.decidedAt,
            sentence: 'Decided 14:12: ask the dock.',
          },
        },
      });
    showPanel({ current: decided });
    const title = await screen.findByTestId('shortage-title', {}, { timeout: 10_000 });
    await waitFor(() => expect(title).toHaveTextContent('Candy canes: short. 3 orders due now blocked.'));
    await screen.findByTestId('decided-line', {}, { timeout: 10_000 });
    expect(within(title).getByTestId('shortage-state-line')).toHaveTextContent('3 orders due now blocked.');
    expect(screen.getAllByTestId('shortage-state-line')).toHaveLength(1);
    expect(document.querySelector('.sh-panel')!.textContent!.match(/Decided 14:12/g)).toHaveLength(1);
    expect(screen.getByTestId('your-decision')).toHaveTextContent(/^Your decision$/);
  }, 20_000);

  it('says the shortage is still short for later orders once decided with none due now, and no Decided above the cards', async () => {
    const chosen = { optionId: 'ask_dock' as const, comment: '', decidedAt: '2026-12-11T14:12:00Z' };
    const decidedLater = (d: ShortageDetail) =>
      answer(d, {
        issue: { state: 'decided', chosen },
        shortage: {
          state: 'action_outstanding',
          actionOutstanding: {
            optionId: 'ask_dock',
            decidedAt: chosen.decidedAt,
            sentence: 'Decided 14:12: ask the dock.',
          },
          figures: {
            ...d.shortage.figures,
            blockedOrders: { overdue: 0, today: 0, next_7_days: 45, later: 148, total: 193 },
          },
        },
      });
    showPanel({ current: decidedLater });
    const line = await screen.findByTestId('shortage-state-line', {}, { timeout: 10_000 });
    await waitFor(() => expect(line).toHaveTextContent('Candy canes: still short for 193 later orders.'));
    await screen.findByTestId('decided-line', {}, { timeout: 10_000 });
    expect(screen.getByTestId('shortage-title')).toHaveClass('sh-title', 'sh-title-ink');
    expect(screen.getByTestId('decided-saved')).toHaveTextContent(
      'Your decision is saved. The 193 orders due later stay short at least until packs are recorded.',
    );
    expect(document.querySelector('.sh-panel')!.textContent!.match(/Decided 14:12/g)).toHaveLength(1);
  }, 20_000);

  it('gives each card its eyebrow in the row of its letter, a short title, its dates, and no sentence of the instance', async () => {
    const d = await friday();
    showLoop(d);
    const card = (id: string) => screen.getByTestId(`option-${id}`);
    expect(
      within(screen.getByTestId('option-eyebrow-ask_dock')).getByText('Recommended by the rules'),
    ).toBeTruthy();
    expect(screen.getByTestId('option-eyebrow-chase_supplier')).toHaveTextContent('');
    expect(screen.getByTestId('option-eyebrow-hold_review')).toHaveTextContent('Changes nothing today');
    const ask = shipOf(d, 'ask_dock');
    const chase = shipOf(d, 'chase_supplier');
    expect(card('ask_dock').querySelector('.sh-option-head')).toHaveTextContent(
      `Ask the dock: ${ask.supplierName}, ${qtyOf(d, ask)} packs`,
    );
    // The dates as the answer gives them: expected on the planning date, promised later.
    expect(ask.eta.slice(0, 10)).toBe(d.context.planningDate.slice(0, 10));
    expect(screen.getByTestId('option-dates-ask_dock')).toHaveTextContent(
      `Expected today · promised ${sentenceDate(ask.committed, d.context.planningDate)}`,
    );
    const late = daysBetween(chase.committed, d.context.planningDate);
    const share = Math.round(chase.supplierRecord.onTimeCommitted.tenths! / 10);
    expect(screen.getByTestId('option-dates-chase_supplier')).toHaveTextContent(
      `${late} days late · ${share}% on time`,
    );
    for (const id of ['ask_dock', 'chase_supplier', 'hold_review']) {
      expect(card(id).textContent).not.toMatch(/\bpart\b/);
      expect(card(id).textContent).not.toContain('a shipment of');
      expect(card(id).textContent).not.toContain('Their record');
    }
    // The chase card's record stands under the shipments' table, beside its supplier's rows.
    expect(screen.getByTestId('supplier-record')).toHaveTextContent(`${chase.supplierName}' record: `);
  });

  it('keeps the rest under four closed headings, the shipments opening by themselves once a decision is in force', async () => {
    const d = await friday();
    const view = showPanel({ current: (x) => x });
    await screen.findByTestId('fold-ranked', {}, { timeout: 10_000 });
    const folds = [...document.querySelectorAll<HTMLDetailsElement>('details.sh-fold')];
    expect(folds.map((f) => f.querySelector('summary')!.textContent)).toEqual([
      'Stock on hand and incoming deliveries',
      `Every undelivered shipment of candy canes (${d.evidence.inbound.length})`,
      'The shortage in figures',
      'How the options were ranked',
    ]);
    expect(folds.every((f) => !f.open)).toBe(true);
    expect(document.body.textContent).not.toContain('If the candy canes are received');
    view.unmount();
    vi.unstubAllGlobals();

    // A decision in force: the panel opens every undelivered shipment, so its "Record receipt" is found without a press.
    showPanel({
      current: (x) =>
        answer(x, {
          issue: {
            state: 'decided',
            chosen: { optionId: 'ask_dock', comment: '', decidedAt: '2026-12-11T18:33:00Z' },
          },
          shortage: {
            state: 'action_outstanding',
            actionOutstanding: {
              optionId: 'ask_dock',
              sentence: 'Ask the dock.',
              decidedAt: '2026-12-11T18:33:00Z',
            },
          },
        }),
    });
    const shipments = await screen.findByTestId('fold-shipments', {}, { timeout: 10_000 });
    await waitFor(() => expect((shipments as HTMLDetailsElement).open).toBe(true));
  }, 20_000);

  it("opens every undelivered shipment by itself once today's orders due now are released, with no decision in force", async () => {
    const { client } = showPanel({ current: (x) => x });
    const shipments = (await screen.findByTestId(
      'fold-shipments',
      {},
      { timeout: 10_000 },
    )) as HTMLDetailsElement;
    await screen.findByTestId('fold-ranked', {}, { timeout: 10_000 });
    expect(shipments.open).toBe(false);
    // The board's answer after today's release: the orders due now that were ready are released.
    const board = await getBoard();
    const dueNow = { ...board.summary.dueNow, released: { orders: 94, baskets: 116 } };
    const released = { ...board, summary: { ...board.summary, dueNow } };
    act(() => client.setQueryData(keys.board('due_now'), { pages: [released], pageParams: [null] }));
    await waitFor(() => expect(shipments.open).toBe(true));
    expect(document.body.textContent).not.toContain('Decided');
  }, 20_000);

  it('shows the cost of each shipment in the table as a count, not a signed figure', async () => {
    const d = await friday();
    showLoop(d);
    const late = firstLateShipment(d)!;
    const lost = late.whatItFrees.ordersLost!;
    const cell = screen.getByTestId(`signed-${late.shipmentId}`).querySelector('.sh-signed-loss')!;
    expect(cell.textContent).toBe(count(lost));
  });
});
