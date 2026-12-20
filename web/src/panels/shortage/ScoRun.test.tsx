import { QueryClientProvider, type QueryClient } from '@tanstack/react-query';
import { cleanup, screen, waitFor, within } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { describe, expect, it } from 'vitest';
import { createWorkspace, getShortage } from '@/api/client';
import { createQueryClient, keys } from '@/api/hooks';
import type { InboundView, ScoRunAnswer, ShortageDetail } from '@/api/types';
import { DIFFERING_ORDER, type ScoMockOptions } from '@/devmock/scoRuns';
import { mockApi } from '@/devmock/testing';
import { renderUi } from '@/test/render';
import { tableNames, tableShips } from './Compare';
import { firstLateShipment } from './FixBlock';
import { ScoRunPanel } from './ScoRun';
import { ShortagePanel } from './ShortagePanel';
import * as W from './scoWords';

const EPISODE = 'se-1-PART001-1';
const TODAYS_117 = 'a91f55ee-528e-43a5-9dfc-97b445ea05e6';
const LATE_440 = 'd9882c88-e199-4d8b-a7c6-42243814230c';
const LATEST = `/contrast/api/v1/shortages/${EPISODE}/sco-runs/latest`;

/**
 * The run's panel alone, on the mock's candy cane shortage, with the table's rows; with `one`, the shortage has the
 * picked delivery alone on its way (the other one received), and the table its row alone. With `rows`, the table's rows
 * are the ones given while the shortage stays as it is. With `picked`, the reader has picked that shipment in the
 * picture.
 */
async function panel(
  scoRuns?: ScoMockOptions,
  {
    one = false,
    pick = TODAYS_117,
    change,
    rows,
    picked,
  }: {
    one?: boolean;
    pick?: string;
    change?: (d: ShortageDetail) => ShortageDetail;
    rows?: string[];
    picked?: string;
  } = {},
) {
  const { calls } = mockApi(scoRuns ? { scoRuns } : {});
  const client: QueryClient = createQueryClient();
  client.setQueryData(keys.start, await createWorkspace());
  let detail: ShortageDetail = await getShortage(EPISODE);
  if (change) detail = change(detail);
  const chosen = picked ? detail.evidence.inbound.find((s) => s.shipmentId === picked) : undefined;
  const shown = chosen ?? firstLateShipment(detail)!;
  let ships: InboundView[] = tableShips(detail, shown);
  let names = tableNames(detail, shown);
  if (one) {
    const at = ships.findIndex((s) => s.shipmentId === pick);
    ships = [ships[at]];
    names = [names[at]];
    detail = {
      ...detail,
      evidence: { ...detail.evidence, inbound: detail.evidence.inbound.filter((s) => s.shipmentId === pick) },
    };
  }
  if (rows) {
    const keep = ships.map((s, i) => ({ s, name: names[i] })).filter(({ s }) => rows.includes(s.shipmentId));
    ships = keep.map((k) => k.s);
    names = keep.map((k) => k.name);
  }
  const user = userEvent.setup();
  renderUi(
    <QueryClientProvider client={client}>
      <ScoRunPanel
        detail={detail}
        ships={ships}
        names={names}
        partName={detail.shortage.partName}
        timeZone="America/New_York"
      />
    </QueryClientProvider>,
  );
  return { user, calls, client, ships, names };
}

const reads = (calls: Request[]) =>
  calls.filter((r) => r.method === 'GET' && new URL(r.url).pathname === LATEST).length;

async function press(user: ReturnType<typeof userEvent.setup>) {
  await user.click(await screen.findByTestId('sco-start', {}, { timeout: 4000 }));
}

async function complete(user: ReturnType<typeof userEvent.setup>) {
  await press(user);
  await screen.findByTestId('sco-note', {}, { timeout: 4000 });
}

const text = (id: string) => screen.getByTestId(id).textContent;

describe("the deliveries tried in Supply Chain Orchestrator's Scenario Analysis", () => {
  it('renders nothing when off', async () => {
    const { calls } = await panel();
    await waitFor(() => expect(reads(calls)).toBe(1));
    expect(screen.queryByTestId('sco-run')).toBeNull();
  });

  it('idle two deliveries', async () => {
    await panel({ stepMs: 10 });
    const start = await screen.findByTestId('sco-start');
    expect(start).toHaveTextContent(W.START_TWO);
    expect(screen.getByTestId('sco-run')).toHaveTextContent(W.LEAD);
    expect(W.LEAD).toBe('Would Supply Chain Orchestrator agree?');
    // What a press does, before it is pressed, said once: the note under a run's figures does not say it again.
    expect(text('sco-what')).toBe(W.WHAT_A_RUN_DOES);
    expect(W.NOTE).not.toMatch(/snapshot per delivery|not touched/);
    expect(screen.queryByTestId('sco-table')).toBeNull();
  });

  it('one shipment: one receive row and neither', async () => {
    const { user } = await panel({ stepMs: 10 }, { one: true });
    expect(await screen.findByTestId('sco-start')).toHaveTextContent(W.START_ONE);
    await complete(user);
    const rows = within(screen.getByTestId('sco-table')).getAllByRole('row').slice(1);
    expect(rows.map((r) => r.getAttribute('data-testid'))).toEqual([
      `sco-row-${TODAYS_117}`,
      'sco-row-neither',
    ]);
  });

  it('a run the product has not taken yet is starting, then queued', async () => {
    const { user } = await panel({ stepMs: 600_000 });
    await press(user);
    await waitFor(() => expect(text('sco-status')).toBe(W.STARTING));
  });

  it('queued words mention up to 30 s', async () => {
    const { user } = await panel({ stepMs: 600_000 });
    await press(user);
    await waitFor(
      () =>
        expect(text('sco-status')).toMatch(
          /^Queued in Supply Chain Orchestrator, \d+\u00a0s\. The product starts queued runs on its own schedule; this can take up to about 30\u00a0s\.$/,
        ),
      { timeout: 4000 },
    );
    // While it waits, Contrast's plan stands beside a run cell that waits.
    expect(text(`sco-cell-contrast-${LATE_440}`)).toBe('+104 ready, 9 short');
    expect(text(`sco-cell-run-${LATE_440}`)).toBe('…');
  });

  it('complete-same per-row sentences', async () => {
    const { user } = await panel({ stepMs: 10 });
    await complete(user);
    expect(screen.getByTestId('sco-run')).toHaveAttribute('data-view', 'complete-same');
    expect(text(`sco-agreement-${TODAYS_117}`)).toBe(
      "Today's 117 packs: Every changed order matches: the same 56 made ready.",
    );
    expect(text(`sco-agreement-${LATE_440}`)).toBe(
      'The late 440 packs: Every changed order matches: the same 104 made ready and the same 9 ready orders made short.',
    );
    expect(screen.queryByTestId('sco-agreement-neither')).toBeNull();
    expect(text(`sco-cell-run-${TODAYS_117}`)).toBe('+56 ready, none short');
    expect(text(`sco-cell-run-${LATE_440}`)).toBe('+104 ready, 9 short');
    expect(text('sco-cell-run-neither')).toBe('no change');
    expect(text('sco-cell-contrast-neither')).toBe('no change');
    expect(text('sco-live')).toMatch(/^Complete in Supply Chain Orchestrator after \d+\u00a0s$/);
  });

  it('complete-counts', async () => {
    const { user } = await panel({ stepMs: 10, outcome: 'counts' });
    await complete(user);
    expect(screen.getByTestId('sco-run')).toHaveAttribute('data-view', 'complete-counts');
    expect(text(`sco-agreement-${LATE_440}`)).toBe(`The late 440 packs: ${W.SAME_COUNTS}`);
  });

  it('differs shows both figures and the first order', async () => {
    const { user } = await panel({ stepMs: 10, outcome: 'differs' });
    await complete(user);
    expect(screen.getByTestId('sco-run')).toHaveAttribute('data-view', 'differs');
    expect(text(`sco-agreement-${LATE_440}`)).toBe(
      `The late 440 packs: The run differs: +104 ready, 10 short in the run, +104 ready, 9 short in Contrast's plan. First order that differs: ${DIFFERING_ORDER}.`,
    );
    expect(text(`sco-agreement-${TODAYS_117}`)).toBe(
      "Today's 117 packs: Every changed order matches: the same 56 made ready.",
    );
  });

  it('failed row reason', async () => {
    const { user } = await panel({ stepMs: 10, outcome: 'row-failed' });
    await complete(user);
    expect(text(`sco-agreement-${LATE_440}`)).toBe(
      'The late 440 packs: Not tried in the run: this delivery carries more than one ingredient, and the run is set to try deliveries of one ingredient.',
    );
    expect(text(`sco-cell-run-${LATE_440}`)).toBe(W.NOT_STORED);
    expect(text(`sco-cell-contrast-${LATE_440}`)).toBe('+104 ready, 9 short');
  });

  it('failed run keeps the table', async () => {
    mockApi({ scoRuns: { stepMs: 10, outcome: 'failed' } });
    const user = userEvent.setup();
    renderUi(
      <QueryClientProvider client={createQueryClient()}>
        <ShortagePanel episodeId={EPISODE} />
      </QueryClientProvider>,
    );
    await press(user);
    const failed = await screen.findByTestId('sco-failed', {}, { timeout: 4000 });
    expect(failed).toHaveTextContent(`${W.FAILED_LEAD}${W.FAILED_REASON.product_failed}`);
    expect(failed).toHaveTextContent(W.FAILED_TAIL);
    expect(screen.getByTestId('compare-table')).toBeInTheDocument();
    expect(screen.getByTestId('sco-start')).toHaveTextContent(W.RUN_AGAIN);
    expect(screen.queryByTestId('sco-table')).toBeNull();
  });

  it('stale', async () => {
    await panel({ staleRun: 'plan_changed' });
    expect(await screen.findByTestId('sco-stale')).toHaveTextContent(W.STALE_PLAN);
    expect(screen.getByTestId('sco-run')).toHaveClass('sco-stale');
    expect(screen.getByTestId('sco-start')).toHaveTextContent(W.RUN_AGAIN);
    expect(screen.getByTestId('sco-table')).toBeInTheDocument();
    expect(screen.getByTestId('sco-table').querySelector('[data-testid^="sco-cell-contrast-"]')).toBeNull();
    expect(document.querySelector('[data-testid^="sco-agreement-"]')).toBeNull();
  });

  it('stale after a reset says so', async () => {
    await panel({ staleRun: 'reset' });
    expect(await screen.findByTestId('sco-stale')).toHaveTextContent(W.STALE_RESET);
  });

  it("stale, leaves out the column of Contrast's plan and keeps the run's", async () => {
    await panel({ staleRun: 'reset' });
    await screen.findByTestId('sco-stale');
    const table = screen.getByTestId('sco-table');
    expect(within(table).queryByRole('columnheader', { name: W.COL_CONTRAST })).toBeNull();
    expect(within(table).getByRole('columnheader', { name: W.COL_RUN })).toBeInTheDocument();
    expect(table.querySelector('[data-testid^="sco-cell-contrast-"]')).toBeNull();
    expect(table.querySelectorAll('[data-testid^="sco-cell-run-"]').length).toBeGreaterThan(0);
  });

  it('busy with base run', async () => {
    const { user } = await panel({ baseRun: true, busy: true });
    const mine = await screen.findByTestId('sco-start');
    expect(mine).toHaveTextContent(W.RUN_MINE);
    await user.click(mine);
    const busy = await screen.findByTestId('sco-busy');
    expect(busy.textContent).toMatch(
      /^The product is busy; here is its run for the untouched snapshot, made at \d\d:\d\d [A-Z]+\.$/,
    );
    expect(screen.getByTestId('sco-start')).toBeDisabled();
    expect(text(`sco-cell-run-${LATE_440}`)).toBe('+104 ready, 9 short');
  });

  it('busy without base run says BUSY_NONE', async () => {
    const { user } = await panel({ busy: true });
    await press(user);
    expect(await screen.findByTestId('sco-busy')).toHaveTextContent(W.BUSY_NONE);
    expect(screen.queryByTestId('sco-table')).toBeNull();
    expect(
      screen.queryByTestId('sco-start'),
      'no button for a run beside a base run that is not there',
    ).toBeNull();
  });

  it('the button comes back once the wait a busy answer names has passed', async () => {
    const { user, calls } = await panel({ busy: true, busyRetryAfter: 1 });
    await press(user);
    expect(await screen.findByTestId('sco-busy')).toHaveTextContent(W.BUSY_NONE);
    const before = reads(calls);
    await waitFor(() => expect(screen.queryByTestId('sco-busy')).toBeNull(), { timeout: 4000 });
    expect(reads(calls), 'the run is read again after the wait').toBeGreaterThan(before);
    const start = screen.getByTestId('sco-start');
    expect(start).toHaveTextContent(W.START_TWO);
    expect(start).toBeEnabled();
  });

  it('base', async () => {
    await panel({ baseRun: true });
    await screen.findByTestId('sco-table');
    expect(screen.getByTestId('sco-run')).toHaveAttribute('data-view', 'base');
    expect(screen.getByTestId('sco-run').textContent).toMatch(
      /This is the product's run for the untouched snapshot, made at \d\d:\d\d [A-Z]+\./,
    );
    expect(text(`sco-cell-run-${TODAYS_117}`)).toBe('+56 ready, none short');
    expect(screen.getByTestId('sco-start')).toHaveTextContent(W.RUN_MINE);
    expect(screen.getByTestId('sco-start')).toBeEnabled();
  });

  it('recommended line', async () => {
    const { user } = await panel({ stepMs: 10 });
    await complete(user);
    expect(text('sco-recommended')).toBe(
      "Recommended by the run: Today's 117 packs (fewest ready orders made short, then most made ready).",
    );
    expect(screen.getByTestId(`sco-row-${TODAYS_117}`)).toHaveClass('sco-pick');
  });

  it('a run that recommends neither delivery says so', async () => {
    const { user } = await panel({ stepMs: 10 }, { one: true, pick: LATE_440 });
    await complete(user);
    expect(text('sco-recommended')).toBe(W.RECOMMENDED_NEITHER);
    expect(screen.getByTestId('sco-row-neither')).toHaveClass('sco-pick');
  });

  it('the press waits until the table has its rows', async () => {
    const analysing = (d: ShortageDetail): ShortageDetail => ({
      ...d,
      shortage: {
        ...d.shortage,
        actionOutstanding: null,
        decisionIssue: d.shortage.decisionIssue && {
          ...d.shortage.decisionIssue,
          state: 'analysing',
          options: [],
        },
      },
    });
    const { calls } = await panel({ stepMs: 10 }, { change: analysing });
    await waitFor(() => expect(reads(calls)).toBeGreaterThan(0));
    expect(await screen.findByTestId('sco-run')).toHaveTextContent(W.LEAD);
    expect(screen.queryByTestId('sco-start')).toBeNull();
  });

  it('offers no run while the lead delivery is worked out but its row has no figures yet', async () => {
    // The lead delivery's effect marked as worked out before its counts arrive: the table shows the late row alone, so
    // a press now would try that delivery by itself.
    const countsToCome = (d: ShortageDetail): ShortageDetail => ({
      ...d,
      evidence: {
        ...d.evidence,
        inbound: d.evidence.inbound.map((s) =>
          s.shipmentId === TODAYS_117
            ? { ...s, whatItFrees: { ...s.whatItFrees, computed: true, ordersGained: null } }
            : s,
        ),
      },
    });
    const { calls, ships } = await panel({ stepMs: 10 }, { change: countsToCome });
    expect(ships.map((s) => s.shipmentId)).toEqual([LATE_440]);
    await waitFor(() => expect(reads(calls)).toBeGreaterThan(0));
    // The product's answer read and the panel idle, where a settled table would offer its run.
    await waitFor(() => expect(screen.getByTestId('sco-run')).toHaveAttribute('data-view', 'idle'));
    expect(screen.queryByTestId('sco-start')).toBeNull();
  });

  /** Today's 117 with its effect still to be worked out, so the table holds the late row alone. */
  const leadToCome = (d: ShortageDetail): ShortageDetail => ({
    ...d,
    evidence: {
      ...d.evidence,
      inbound: d.evidence.inbound.map((s) =>
        s.shipmentId === TODAYS_117
          ? { ...s, whatItFrees: { ...s.whatItFrees, computed: false, ordersGained: null, ordersLost: null } }
          : s,
      ),
    },
  });

  /** Waits for the product's answer and the idle panel, then asserts that nothing can be pressed. */
  async function noPress(calls: Request[]) {
    await waitFor(() => expect(reads(calls)).toBeGreaterThan(0));
    await waitFor(() => expect(screen.getByTestId('sco-run')).toHaveAttribute('data-view', 'idle'));
    expect(screen.queryByTestId('sco-start')).toBeNull();
  }

  it('offers no run while the decision is raised and its choices name the late delivery alone', async () => {
    // As a demo start answers in its first seconds: the issue is still being raised, and both choices that name a
    // delivery name the late 440, so the lead row is the picked row and the table holds that row alone.
    const raising = (d: ShortageDetail): ShortageDetail => {
      const issue = d.shortage.decisionIssue!;
      const options = issue.options.map((o) => (o.shipmentId ? { ...o, shipmentId: LATE_440 } : o));
      return {
        ...d,
        shortage: {
          ...d.shortage,
          actionOutstanding: null,
          decisionIssue: { ...issue, state: 'raising', options },
        },
        evidence: { ...d.evidence, rulesPick: 'ask_dock' },
      };
    };
    const { calls, ships } = await panel({ stepMs: 10 }, { change: raising });
    expect(ships.map((s) => s.shipmentId)).toEqual([LATE_440]);
    await noPress(calls);
  });

  it('once raised, offers the one-delivery run where the rules name no choice', async () => {
    const noPick = (d: ShortageDetail): ShortageDetail =>
      leadToCome({
        ...d,
        shortage: { ...d.shortage, actionOutstanding: null },
        evidence: { ...d.evidence, rulesPick: 'none' as ShortageDetail['evidence']['rulesPick'] },
      });
    const { ships } = await panel({ stepMs: 10 }, { change: noPick });
    expect(ships.map((s) => s.shipmentId)).toEqual([LATE_440]);
    expect(await screen.findByTestId('sco-start')).toHaveTextContent(W.START_ONE);
  });

  it('once raised, offers the one-delivery run where the lead choice names no delivery', async () => {
    const holdFirst = (d: ShortageDetail): ShortageDetail =>
      leadToCome({
        ...d,
        shortage: { ...d.shortage, actionOutstanding: null },
        evidence: { ...d.evidence, rulesPick: 'hold_review' },
      });
    const { ships } = await panel({ stepMs: 10 }, { change: holdFirst });
    expect(ships.map((s) => s.shipmentId)).toEqual([LATE_440]);
    expect(await screen.findByTestId('sco-start')).toHaveTextContent(W.START_ONE);
  });

  it('offers no run while the decision is raised and its choices are still to come', async () => {
    const noChoices = (d: ShortageDetail): ShortageDetail => ({
      ...d,
      shortage: {
        ...d.shortage,
        actionOutstanding: null,
        decisionIssue: d.shortage.decisionIssue && {
          ...d.shortage.decisionIssue,
          state: 'awaiting_decision',
          options: [],
        },
      },
    });
    const { calls } = await panel({ stepMs: 10 }, { change: noChoices });
    await noPress(calls);
  });

  it('offers no run for the last row alone while the lead row is missing from the table', async () => {
    const { calls, ships } = await panel({ stepMs: 10 }, { rows: [LATE_440] });
    expect(ships.map((s) => s.shipmentId)).toEqual([LATE_440]);
    await noPress(calls);
  });

  it('once raised, a reader who picked the lead delivery is offered the run of that delivery', async () => {
    const { user, calls, ships } = await panel({ stepMs: 10 }, { picked: TODAYS_117 });
    expect(ships.map((s) => s.shipmentId)).toEqual([TODAYS_117]);
    expect(await screen.findByTestId('sco-start')).toHaveTextContent(W.START_ONE);
    await press(user);
    const posted = () =>
      calls.find((r) => r.method === 'POST' && new URL(r.url).pathname.endsWith('/sco-runs'));
    await waitFor(() => expect(posted()).toBeDefined());
    expect((await posted()!.clone().json()).shipmentIds).toEqual([TODAYS_117]);
  });

  it('a delivery already received is not waited for, and the one on its way is tried alone', async () => {
    const { user, calls } = await panel({ stepMs: 10 }, { one: true, pick: LATE_440 });
    expect(await screen.findByTestId('sco-start')).toHaveTextContent(W.START_ONE);
    await press(user);
    const posted = () =>
      calls.find((r) => r.method === 'POST' && new URL(r.url).pathname.endsWith('/sco-runs'));
    await waitFor(() => expect(posted()).toBeDefined());
    expect((await posted()!.clone().json()).shipmentIds).toEqual([LATE_440]);
  });

  it('a run of other deliveries than the table offers to run again', async () => {
    const mock = await panel({ stepMs: 10 }, { one: true });
    await complete(mock.user);
    cleanup();
    const detail = await getShortage(EPISODE);
    const shown = firstLateShipment(detail)!;
    renderUi(
      <QueryClientProvider client={mock.client}>
        <ScoRunPanel
          detail={detail}
          ships={tableShips(detail, shown)}
          names={tableNames(detail, shown)}
          partName={detail.shortage.partName}
          timeZone="America/New_York"
        />
      </QueryClientProvider>,
    );
    expect(await screen.findByTestId('sco-other')).toHaveTextContent(W.OTHER_DELIVERIES);
    expect(screen.getByTestId('sco-start')).toHaveTextContent(W.RUN_AGAIN);
  });

  it('tells a screen reader one sentence per change and keeps its focus after a press', async () => {
    const { user } = await panel({ stepMs: 300 });
    const live = await screen.findByTestId('sco-live');
    expect(live).toHaveAttribute('role', 'status');
    expect(live.textContent).toBe('');
    await press(user);
    expect(document.activeElement).toHaveTextContent(W.LEAD);
    await waitFor(() => expect([W.STARTING, W.QUEUED, W.RUNNING]).toContain(live.textContent));
    await screen.findByTestId('sco-note', {}, { timeout: 4000 });
    expect(screen.getByTestId('sco-live')).toBe(live);
    expect(live.textContent).toMatch(/^Complete in Supply Chain Orchestrator after \d+\u00a0s$/);
    // Complete is said once, to the eye and to a screen reader: the status region is drawn as the panel's status
    // line, led by a tick, and no second copy of the sentence is drawn.
    expect(screen.queryByTestId('sco-status')).toBeNull();
    expect(live).toHaveClass('sco-status', 'sco-done');
    expect(live.querySelector('svg.sco-done-icon')).toHaveAttribute('aria-hidden', 'true');
    expect(screen.getAllByText(/^Complete in Supply Chain Orchestrator after/)).toEqual([live]);
  });

  it('note on complete', async () => {
    const { user } = await panel({ stepMs: 10 });
    expect(screen.queryByTestId('sco-note')).toBeNull();
    await complete(user);
    expect(text('sco-note')).toBe(W.NOTE);
  });

  it('POST answer replaces the query data', async () => {
    const { user, calls, client } = await panel({ stepMs: 600_000 });
    await screen.findByTestId('sco-start');
    const before = reads(calls);
    await press(user);
    await waitFor(() => expect(client.getQueryData<ScoRunAnswer>(keys.scoRun(EPISODE))?.run).not.toBeNull());
    const data = client.getQueryData<ScoRunAnswer>(keys.scoRun(EPISODE))!;
    const post = calls.find((r) => r.method === 'POST' && new URL(r.url).pathname.endsWith('/sco-runs'))!;
    expect(post.headers.get('Idempotency-Key')).toMatch(/^[0-9a-f-]{36}$/);
    expect(await post.json()).toEqual({ shipmentIds: [TODAYS_117, LATE_440] });
    expect(data.state).toBe('requested');
    expect(data.run?.state).toBe('requested');
    expect(reads(calls)).toBe(before);
  });

  it('no forbidden words', async () => {
    for (const outcome of ['same', 'differs', 'row-failed', 'failed'] as const) {
      const { user } = await panel({ stepMs: 10, outcome, baseRun: false });
      await press(user);
      await waitFor(
        () =>
          expect(screen.getByTestId('sco-run').getAttribute('data-view')).toMatch(
            /^(complete-same|complete-counts|differs|failed)$/,
          ),
        { timeout: 4000 },
      );
      const words = screen.getByTestId('sco-run').textContent ?? '';
      expect(words).not.toMatch(/\bfound\b|\bcaught\b|decided by|copied/i);
      cleanup();
    }
  });
});
