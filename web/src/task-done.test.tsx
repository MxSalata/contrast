// A decision task's page opened after the product closed the task, while Contrast still records the decision: it reads
// Contrast's own record of it (the shortage, or the humidity alert) before it says Done, says when that read failed
// with Try again, and its badge follows the form. It never says Done, steps back to "Being recorded", then Done again.
import { render, screen, waitFor, within } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { afterEach, describe, expect, it, vi } from 'vitest';
import { App } from '@/App';
import {
  createWorkspace,
  decideHumidity,
  decideShortage,
  getShortage,
  getWeatherStatus,
  newAction,
} from '@/api/client';
import { createQueryClient, keys } from '@/api/hooks';
import type { MockOptions } from '@/devmock/api';
import { gate, mockApi } from '@/devmock/testing';

afterEach(() => {
  vi.unstubAllGlobals();
  window.location.hash = '';
  localStorage.clear();
});

const WAIT = 20_000;
const EPISODE = 'se-1-PART001-1';
const SHORTAGE = `/shortages/${EPISODE}`;

/**
 * The mock, with every read of `path` sent after `arm()` answered as `held` says: held back until the gate opens, or
 * refused. Returns the mock and the switch.
 */
function mockWith(path: string, options: MockOptions = {}) {
  const held = gate();
  const state = { armed: false, refuse: false };
  mockApi({
    decisionMs: 60_000,
    answerDelayMs: (p, method) =>
      state.armed && !state.refuse && method === 'GET' && p === path ? held.closed : 0,
    ...options,
  });
  const inner = globalThis.fetch;
  vi.stubGlobal('fetch', async (input: RequestInfo | URL, init?: RequestInit) => {
    const url = new URL(
      typeof input === 'string' || input instanceof URL ? String(input) : input.url,
      'http://localhost',
    );
    const method = (init?.method ?? 'GET').toUpperCase();
    if (state.armed && state.refuse && method === 'GET' && url.pathname.endsWith(path))
      return new Response(
        JSON.stringify({ code: 'server_error', message: 'The server could not read this part of the plan.' }),
        {
          status: 500,
          headers: { 'Content-Type': 'application/json' },
        },
      );
    return inner(input, init);
  });
  return { held, state };
}

/** The whole page, opened afresh at the address with a store of answers of its own, and every badge it shows. */
function openPage(hash: string) {
  const badges: string[] = [];
  const watch = new MutationObserver(() => {
    const badge = document.querySelector('[data-testid="task-state"]')?.textContent;
    if (badge && badges[badges.length - 1] !== badge) badges.push(badge);
    if (document.querySelector('[data-testid="task-done"]') && badges[badges.length - 1] !== 'strip: Done')
      badges.push('strip: Done');
  });
  watch.observe(document.body, { childList: true, subtree: true, characterData: true });
  window.scrollTo = () => {};
  window.location.hash = hash;
  render(<App client={createQueryClient()} />);
  return { badges, stop: () => watch.disconnect() };
}

/** Decides the shortage through the route, as the reader's other tab would: the product closes task 82 at once. */
async function decideElsewhere() {
  await createWorkspace();
  const issue = await vi.waitFor(
    async () => {
      const d = await getShortage(EPISODE);
      if (d.shortage.decisionIssue?.state !== 'awaiting_decision') throw new Error('not yet analysed');
      return d.shortage.decisionIssue;
    },
    { timeout: WAIT, interval: 50 },
  );
  await decideShortage(
    EPISODE,
    {
      decisionIssueId: issue.decisionIssueId,
      evidenceRevision: issue.evidenceRevision,
      optionId: 'ask_dock',
    },
    newAction(),
  );
}

describe("a closed decision task's page opened while Contrast still records the decision", () => {
  it('says it reads the shortage, with the answer alone on its badge, then being recorded: never Done before', async () => {
    const { held, state } = mockWith(SHORTAGE);
    await decideElsewhere();
    state.armed = true;
    const page = openPage('#/tasks/82');
    const still = await screen.findByTestId('task-still', {}, { timeout: WAIT });
    expect(still).toHaveTextContent('Reading the shortage');
    expect(screen.getByTestId('task-state')).toHaveTextContent(/^Answered A$/);
    expect(screen.queryByTestId('task-done')).toBeNull();
    held.open();
    await screen.findByTestId('task-recording', {}, { timeout: WAIT });
    expect(screen.getByTestId('task-state')).toHaveTextContent('Being recorded');
    page.stop();
    expect(page.badges).not.toContain('Done');
    expect(page.badges).not.toContain('strip: Done');
    expect(page.badges.slice(-2)).toEqual(['Answered A', 'Being recorded']);
  }, 60_000);

  it('says the shortage could not be read, with Try again and no word of Contrast having decided, and reads it again when pressed', async () => {
    const user = userEvent.setup();
    const { state } = mockWith(SHORTAGE);
    await decideElsewhere();
    state.armed = true;
    state.refuse = true;
    const page = openPage('#/tasks/82');
    await waitFor(
      () =>
        expect(screen.getByTestId('task-still')).toHaveTextContent(
          'Task 82 was answered A in Supply Chain Orchestrator; the shortage could not be read, so this page cannot say whether Contrast has recorded it.',
        ),
      { timeout: WAIT },
    );
    const still = screen.getByTestId('task-still');
    expect(screen.getByTestId('task-state')).toHaveTextContent(/^Answered A$/);
    expect(screen.queryByText(/^Decided /)).toBeNull();
    expect(screen.queryByTestId('task-done')).toBeNull();
    state.refuse = false;
    state.armed = false;
    await user.click(within(still).getByRole('button', { name: 'Try again' }));
    await screen.findByTestId('task-recording', {}, { timeout: WAIT });
    expect(screen.getByTestId('task-state')).toHaveTextContent('Being recorded');
    page.stop();
    expect(page.badges).not.toContain('Done');
  }, 60_000);
});

describe("a decision task's Done", () => {
  it('waits for a read of the shortage sent after the decision: never one held from before, nor one already on its way', async () => {
    // Every read of the shortage sent once armed is answered only when its own gate opens; the decision completes at once.
    const gates: { open: () => void }[] = [];
    const state = { armed: false };
    mockApi({
      decisionMs: 1,
      answerDelayMs: (p, method) => {
        if (!state.armed || method !== 'GET' || p !== SHORTAGE) return 0;
        const g = gate();
        gates.push(g);
        return g.closed;
      },
    });
    await createWorkspace();
    const issue = await vi.waitFor(
      async () => {
        const d = await getShortage(EPISODE);
        if (d.shortage.decisionIssue?.state !== 'awaiting_decision') throw new Error('not yet analysed');
        return d.shortage.decisionIssue;
      },
      { timeout: WAIT, interval: 50 },
    );
    const client = createQueryClient();
    const badges: string[] = [];
    const watch = new MutationObserver(() => {
      const badge = document.querySelector('[data-testid="task-state"]')?.textContent;
      if (badge && badges[badges.length - 1] !== badge) badges.push(badge);
      if (document.querySelector('[data-testid="task-done"]')) badges.push('strip: Done');
    });
    watch.observe(document.body, { childList: true, subtree: true, characterData: true });
    window.scrollTo = () => {};
    window.location.hash = '#/tasks/82';
    render(<App client={client} />);
    // The task is open and its shortage read, awaiting the decision: that read is held in the store.
    await waitFor(() => expect(screen.getByTestId('task-state')).toHaveTextContent('Waiting'), {
      timeout: WAIT,
    });
    await waitFor(() => expect(client.getQueryData(keys.shortage(EPISODE))).toBeDefined(), { timeout: WAIT });
    // A read of the shortage goes out before the decision and is answered only later, with what it read then.
    state.armed = true;
    void client.refetchQueries({ queryKey: keys.shortage(EPISODE), exact: true });
    await waitFor(() => expect(gates).toHaveLength(1), { timeout: WAIT });
    // The decision is made elsewhere; the product closes task 82 at once and Contrast holds it decided.
    await decideShortage(
      EPISODE,
      {
        decisionIssueId: issue.decisionIssueId,
        evidenceRevision: issue.evidenceRevision,
        optionId: 'ask_dock',
      },
      newAction(),
    );
    // The task's own read shows it closed: the page asks for the shortage again and says only the answer meanwhile.
    await waitFor(() => expect(screen.getByTestId('task-state')).toHaveTextContent(/^Answered A$/), {
      timeout: WAIT,
    });
    await waitFor(() => expect(gates.length).toBeGreaterThanOrEqual(2), { timeout: WAIT });
    expect(screen.getByTestId('task-still')).toHaveTextContent('Reading the shortage');
    expect(screen.queryByTestId('task-done')).toBeNull();
    // The read that was on its way answers: it does not count.
    gates[0].open();
    await new Promise((done) => setTimeout(done, 300));
    expect(screen.queryByTestId('task-done')).toBeNull();
    expect(screen.getByTestId('task-state')).toHaveTextContent(/^Answered A$/);
    // The read sent after the decision answers decided: Done.
    gates.slice(1).forEach((g) => g.open());
    state.armed = false;
    await screen.findByTestId('task-done', {}, { timeout: WAIT });
    expect(screen.getByTestId('task-state')).toHaveTextContent('Done');
    watch.disconnect();
    expect(badges.indexOf('Done')).toBeGreaterThan(badges.indexOf('Answered A'));
    expect(badges.slice(0, badges.indexOf('Answered A'))).not.toContain('Done');
  }, 60_000);
});

describe("a closed humidity decision task's page opened while Contrast still records the decision", () => {
  /** Decides the damp spell through the route: the product closes task 83 at once; the decision reads deciding. */
  async function decideSpell() {
    await createWorkspace();
    const status = await getWeatherStatus();
    await decideHumidity(status.humidityDecision!.decisionIssueId, { optionId: 'inspect' }, newAction());
  }

  it('says it reads the humidity alert, then being recorded, never Done while the decision reads deciding', async () => {
    const { held, state } = mockWith('/weather/status');
    await decideSpell();
    state.armed = true;
    const page = openPage('#/tasks/83');
    const still = await screen.findByTestId('task-still', {}, { timeout: WAIT });
    expect(still).toHaveTextContent('Reading the humidity alert');
    expect(screen.getByTestId('task-state')).toHaveTextContent(/^Answered A$/);
    held.open();
    // The decision still reads deciding: the alert says it is being saved, and so does the task's page.
    await screen.findByTestId('task-recording', {}, { timeout: WAIT });
    expect(screen.getByTestId('task-state')).toHaveTextContent('Being recorded');
    expect(screen.queryByTestId('task-done')).toBeNull();
    page.stop();
    expect(page.badges).not.toContain('Done');
    expect(page.badges).not.toContain('strip: Done');
  }, 60_000);

  it('says the humidity alert could not be read, with Try again', async () => {
    const { state } = mockWith('/weather/status');
    await decideSpell();
    state.armed = true;
    state.refuse = true;
    openPage('#/tasks/83');
    await waitFor(
      () =>
        expect(screen.getByTestId('task-still')).toHaveTextContent(
          'Task 83 was answered A in Supply Chain Orchestrator; the humidity alert could not be read, so this page cannot say whether Contrast has recorded it.',
        ),
      { timeout: WAIT },
    );
    expect(
      within(screen.getByTestId('task-still')).getByRole('button', { name: 'Try again' }),
    ).toBeInTheDocument();
    expect(screen.getByTestId('task-state')).toHaveTextContent(/^Answered A$/);
    expect(screen.queryByTestId('task-done')).toBeNull();
  }, 60_000);

  it('says Done once the decision reads decided, with the alert read', async () => {
    mockWith('/weather/status', { decisionMs: 1 });
    await decideSpell();
    await waitFor(async () => expect((await getWeatherStatus()).humidityDecision?.state).toBe('decided'));
    openPage('#/tasks/83');
    await screen.findByTestId('task-done', {}, { timeout: WAIT });
    expect(screen.getByTestId('task-state')).toHaveTextContent('Done');
  }, 60_000);
});
