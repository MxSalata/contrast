import { QueryClientProvider } from '@tanstack/react-query';
import { screen, waitFor, within } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { describe, expect, it, vi } from 'vitest';
import { createWorkspace, getProductRecord } from '@/api/client';
import { createQueryClient } from '@/api/hooks';
import type { MockOptions } from '@/devmock/api';
import { mockApi } from '@/devmock/testing';
import { renderUi } from '@/test/render';
import { notesOf } from './ProductRecord';
import { ShortagePanel } from './ShortagePanel';

const EPISODE = 'se-1-PART001-1';
const RECORD_PATH = `/contrast/api/v1/shortages/${EPISODE}/product-record`;

function show(options: MockOptions = {}) {
  const { api, calls } = mockApi(options);
  const user = userEvent.setup();
  renderUi(
    <QueryClientProvider client={createQueryClient()}>
      <ShortagePanel episodeId={EPISODE} />
    </QueryClientProvider>,
  );
  return { api, calls, user };
}

const reads = (calls: Request[]) => calls.filter((r) => new URL(r.url).pathname === RECORD_PATH);

async function open(user: ReturnType<typeof userEvent.setup>) {
  const link = await screen.findByRole('button', { name: "Show the product's record" });
  expect(link).toHaveAttribute('aria-expanded', 'false');
  await user.click(link);
  expect(link).toHaveAttribute('aria-expanded', 'true');
  return screen.getByTestId('product-record');
}

const rowsOf = (panel: HTMLElement) =>
  [...within(panel).queryAllByRole('term')].map(
    (dt) => `${dt.textContent}: ${dt.nextElementSibling?.textContent}`,
  );

describe("the product's own record", () => {
  it('is brought into view once opened, so the press is seen to do something', async () => {
    const seen: Element[] = [];
    const before = Element.prototype.scrollIntoView;
    Element.prototype.scrollIntoView = vi.fn(function (this: Element) {
      seen.push(this);
    });
    try {
      const { user } = show();
      const panel = await open(user);
      expect(seen).toContain(panel);
    } finally {
      Element.prototype.scrollIntoView = before;
    }
  });

  it('opens under the three steps with the issue, its analysis, options and task as the product holds them', async () => {
    const { user, calls } = show();
    const panel = await open(user);
    await waitFor(() =>
      expect(within(panel).getByTestId('product-record-heading').textContent).toMatch(
        /^The issue as Supply Chain Orchestrator holds it, read \d\d:\d\d:\d\d [A-Z]+$/,
      ),
    );
    expect(rowsOf(panel)).toEqual([
      'Issue: CONTRAST-D-A033EBA5B9020AC0DA1AA9A5 · workflow · raised by KPI ContrastDecisionRequired',
      'Analysis: workflow',
      'Options: A, B, C; A recommended (as above)',
      'Decision task: 82 · Unassigned · role ContrastDecisions',
    ]);
    const stored = within(panel).getByTestId('product-record-stored');
    expect(stored).toHaveTextContent('Show the stored text');
    expect(stored).toHaveTextContent('Root cause: Candy canes short: 3 due now blocked.');
    expect(stored).toHaveTextContent('Impact: 249 orders blocked; 532 units short.');
    expect(stored).toHaveTextContent('Recommendation: Ask the dock');
    expect(stored).toHaveTextContent(
      'A. Ask the dock: Ask the dock whether a shipment of the part has arrived. Asking commits to nothing; receiving it is a separate step.',
    );
    expect(within(panel).getByTestId('product-record-read-only')).toHaveTextContent(
      'Read only. Decisions are made on this page; Contrast records them on this task.',
    );
    expect(within(panel).queryAllByTestId('product-record-note')).toHaveLength(0);
    const asked = reads(calls);
    expect(asked).toHaveLength(1);
    expect(new URL(asked[0].url).searchParams.get('decisionIssueId')).toBe('di-1-PART001-1-r1');
    // Read again reads once more; Close takes the panel away and the link says it is shut.
    await user.click(within(panel).getByTestId('product-record-again'));
    await waitFor(() => expect(reads(calls)).toHaveLength(2));
    await user.click(within(panel).getByTestId('product-record-close'));
    expect(screen.queryByTestId('product-record')).toBeNull();
    expect(screen.getByRole('button', { name: "Show the product's record" })).toHaveAttribute(
      'aria-expanded',
      'false',
    );
  });

  it('follows the decision: the action taken and the closed issue once the choice is saved', async () => {
    const { user, calls } = show();
    const panel = await open(user);
    await within(panel).findByText('Options');
    await user.click(
      within(screen.getByTestId('decision-area')).getByRole('radio', { name: /Ask the dock/ }),
    );
    await user.click(
      within(screen.getByTestId('decision-area')).getByRole('button', { name: 'Decide: ask the dock' }),
    );
    await waitFor(
      () =>
        expect(rowsOf(screen.getByTestId('product-record'))).toEqual([
          expect.stringMatching(
            /^Issue: CONTRAST-D-A033EBA5B9020AC0DA1AA9A5 · closed \(bpl\) · raised by KPI ContrastDecisionRequired ?"?Contrast: ask_dock \(cid c-[0-9a-f]{24}\)"?$/,
          ),
          'Analysis: completed',
          'Options: A, B, C; A recommended (as above)',
          'Decision task: 82 · Completed · role ContrastDecisions',
          'Action taken: A: Ask the dock',
        ]),
      { timeout: 8000 },
    );
    expect(reads(calls).length).toBeGreaterThanOrEqual(2);
  });

  it('says the product does not hold an issue being raised, and reads nothing', async () => {
    const { user, calls } = show({ startState: 'raising', analysisMs: 86_400_000 });
    const panel = await open(user);
    expect(within(panel).getByTestId('product-record-note')).toHaveTextContent(
      'Supply Chain Orchestrator does not hold this issue yet: it is being raised.',
    );
    expect(within(panel).getByTestId('product-record-heading')).toHaveTextContent(
      'The issue as Supply Chain Orchestrator holds it',
    );
    expect(within(panel).queryByTestId('product-record-again')).toBeNull();
    expect(reads(calls)).toHaveLength(0);
  });

  it('says the analysis has not written its record while it runs', async () => {
    const { user } = show({ startState: 'analysing', analysisMs: 86_400_000 });
    const panel = await open(user);
    expect(await within(panel).findByTestId('product-record-note')).toHaveTextContent(
      'The analysis has not written its record yet.',
    );
    expect(rowsOf(panel)[0]).toMatch(/· open · /);
  });

  it('says what the product holds of a failed analysis', async () => {
    const { user } = show({ startState: 'failed' });
    const panel = await open(user);
    expect(await within(panel).findByTestId('product-record-note')).toHaveTextContent(
      'The analysis did not finish; this is the record as the product holds it.',
    );
    expect(rowsOf(panel)).toEqual([
      'Issue: CONTRAST-D-A033EBA5B9020AC0DA1AA9A5 · open · raised by KPI ContrastDecisionRequired',
    ]);
  });

  it('shows a no longer needed issue closed by Contrast, or says the product has not closed it yet', async () => {
    const closed = show({ episodeAfter: 'resolved' });
    let panel = await open(closed.user);
    await waitFor(() =>
      expect(rowsOf(panel)[0]).toMatch(
        /· closed \(manual\) · raised by KPI ContrastDecisionRequired ?"?Contrast: resolved"?$/,
      ),
    );
    expect(within(panel).queryAllByTestId('product-record-note')).toHaveLength(0);
    document.body.innerHTML = '';
    const pending = show({ episodeAfter: 'resolved', productRecord: 'pending' });
    panel = await open(pending.user);
    expect(await within(panel).findByTestId('product-record-note')).toHaveTextContent(
      'Shortage resolved here; Supply Chain Orchestrator has not closed this issue yet: Contrast keeps trying.',
    );
  });

  it('says the product did not answer, with the last good read or none', async () => {
    const stale = show({ productRecord: 'stale' });
    let panel = await open(stale.user);
    expect(await within(panel).findByTestId('product-record-note')).toHaveTextContent(
      /^Supply Chain Orchestrator did not answer within 5 seconds\. Shown: its record as read at \d\d:\d\d:\d\d [A-Z]+\.$/,
    );
    expect(rowsOf(panel)).toHaveLength(4);
    document.body.innerHTML = '';
    const none = show({ productRecord: 'no-answer' });
    panel = await open(none.user);
    expect(await within(panel).findByTestId('product-record-note')).toHaveTextContent(
      'Supply Chain Orchestrator did not answer within 5 seconds. Read again.',
    );
    expect(rowsOf(panel)).toHaveLength(0);
  });

  it("says the demo simulates the product for a visitor's issue, and reads nothing", async () => {
    const { user, calls } = show({ workspace: 'visitor', visitorIssues: 'simulated' });
    const panel = await open(user);
    expect(within(panel).getByTestId('product-record-note')).toHaveTextContent(
      'This demo simulates Supply Chain Orchestrator for visitors: there is no product record for this issue.',
    );
    expect(reads(calls)).toHaveLength(0);
  });
});

describe("the reader's own run of the deliveries in the record", () => {
  it('run row after the action row', async () => {
    const { user } = show({ startState: 'decided', scoRuns: { stepMs: 10 } });
    await user.click(await screen.findByTestId('sco-start', {}, { timeout: 4000 }));
    await screen.findByTestId('sco-note', {}, { timeout: 4000 });
    const panel = await open(user);
    await waitFor(() => expect(rowsOf(panel).at(-1)).toMatch(/^Scenario analysis: /), { timeout: 4000 });
    const rows = rowsOf(panel);
    expect(rows.at(-2)).toMatch(/^Action taken: /);
    expect(rows.at(-1)).toMatch(
      /^Scenario analysis: ContrastDeliveries, run [0-9A-F]{8}-[0-9A-F]{4}-[0-9A-F]{4}-[0-9A-F]{4}-[0-9A-F]{12}: Complete$/,
    );
  });

  it('no run row when stale', async () => {
    const { user } = show({ startState: 'decided', scoRuns: { staleRun: 'plan_changed' } });
    await screen.findByTestId('sco-stale', {}, { timeout: 4000 });
    const panel = await open(user);
    await waitFor(() => expect(rowsOf(panel).at(-1)).toMatch(/^Action taken: /), { timeout: 4000 });
    expect(rowsOf(panel).some((r) => r.startsWith('Scenario analysis'))).toBe(false);
  });
});

describe("the record's route in the development data", () => {
  it('answers an issue the evidence replaced as replaced, closed by Contrast or still open in the product', async () => {
    const { api } = mockApi();
    await createWorkspace();
    api.supersede();
    const replaced = await getProductRecord(EPISODE, 'di-1-PART001-1-r1');
    expect(replaced.state).toBe('superseded');
    expect(replaced.issue).toMatchObject({
      status: 'closed',
      resolutionType: 'manual',
      resolutionNote: 'Contrast: superseded by r2',
    });
    expect(replaced.task).toMatchObject({ workflowTaskId: '82', status: 'Cancelled', action: null });
    // The replaced issue was the first, raised by the Business KPI; its successor was created through the issue API.
    expect(replaced.issue).toMatchObject({ triggerType: 'KPI', triggerObjectId: 'ContrastDecisionRequired' });
    expect((await getProductRecord(EPISODE, 'di-1-PART001-1-r2')).productIssueUid).toBeNull();
    expect(notesOf(replaced, false, 'America/New_York')).toEqual([]);
    const pending = mockApi({ productRecord: 'pending' }).api;
    await createWorkspace();
    pending.supersede();
    const open = await getProductRecord(EPISODE, 'di-1-PART001-1-r1');
    expect(open.issue?.status).toBe('workflow');
    expect(notesOf(open, false, 'America/New_York')).toEqual([
      'This issue was replaced here; Supply Chain Orchestrator has not closed it yet: Contrast keeps trying.',
    ]);
  });

  it('copies only the fields the description lists, and refuses an issue of another shortage', async () => {
    mockApi();
    await createWorkspace();
    const r = await getProductRecord(EPISODE, 'di-1-PART001-1-r1');
    expect(Object.keys(r).sort()).toEqual(
      [
        'analysis',
        'answered',
        'context',
        'decisionIssueId',
        'issue',
        'lastAnsweredAt',
        'productIssueUid',
        'readAt',
        'simulated',
        'state',
        'task',
      ].sort(),
    );
    expect(Object.keys(r.issue!).sort()).toEqual(
      [
        'impactedObjectId',
        'impactedObjectType',
        'processName',
        'resolutionNote',
        'resolutionType',
        'severity',
        'status',
        'triggerObjectId',
        'triggerType',
        'uid',
        'urgency',
      ].sort(),
    );
    expect(Object.keys(r.analysis!).sort()).toEqual(
      [
        'actionTaken',
        'impact',
        'options',
        'recommendation',
        'resolution',
        'rootCause',
        'severity',
        'status',
        'urgency',
        'workflowTaskId',
      ].sort(),
    );
    expect(r.analysis!.options.map((o) => [o.letter, o.recommended])).toEqual([
      ['A', true],
      ['B', false],
      ['C', false],
    ]);
    await expect(getProductRecord(EPISODE, 'di-1-PART002-1-r1')).rejects.toMatchObject({ status: 404 });
  });
});
