// The page under answers that come late, are lost, or never come, and while the application is still starting: every
// part says only what it has read, keeps what it holds when a read again fails, and never steps back to the state
// before the reader's own action.
import { screen, waitFor, within } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { afterEach, describe, expect, it, vi } from 'vitest';
import { boundReads } from '@/api/client';
import * as W from '@/api/words';
import * as H from '@/panels/humidity/words';
import { renderPage } from '@/test/app';

afterEach(() => {
  vi.unstubAllGlobals();
  vi.useRealTimers();
});

const WAIT = 20_000;
const EPISODE = 'se-1-PART001-1';
const NOT_ANSWERING = 'Contrast is not answering just now: give it a minute and try again.';

/** Puts a stand-in in front of the development data's fetch: `pick` may answer a request itself. */
function inFront(pick: (url: URL, method: string) => Promise<Response> | null) {
  const inner = globalThis.fetch;
  vi.stubGlobal('fetch', (input: RequestInfo | URL, init?: RequestInit) => {
    const url =
      typeof input === 'string' || input instanceof URL
        ? new URL(String(input), 'http://localhost')
        : new URL(input.url);
    const method = (init?.method ?? (input instanceof Request ? input.method : 'GET')).toUpperCase();
    return pick(url, method) ?? inner(input, init);
  });
}

const apiPath = (url: URL) => url.pathname.replace(/^\/contrast\/api\/v1/, '');
const never = () => new Promise<Response>(() => {});

/** Every text the element shows, on each change from now until stopped. */
function watch(get: () => Element | null) {
  const seen: string[] = [];
  const take = () => {
    const text = get()?.textContent ?? '';
    if (seen[seen.length - 1] !== text) seen.push(text);
  };
  take();
  const observer = new MutationObserver(take);
  observer.observe(document.body, { subtree: true, childList: true, characterData: true, attributes: true });
  return { seen, stop: () => observer.disconnect() };
}

async function openPackingList(user: ReturnType<typeof userEvent.setup>) {
  await user.click(
    await within(await screen.findByRole('region', { name: 'Release' }, { timeout: WAIT })).findByRole(
      'link',
      { name: 'Packing list' },
      { timeout: WAIT },
    ),
  );
  return screen.findByRole('button', { name: 'Mark packing started' }, { timeout: WAIT });
}

describe('"Mark packing started" under a slow start and a lost answer', () => {
  it('never steps the packing list back to the state before while the start runs in Supply Chain Orchestrator', async () => {
    const user = userEvent.setup();
    renderPage('#/', { startReleased: true, handoffMs: 200, packingStartMs: 2500 });
    const start = await openPackingList(user);
    const state = watch(() => screen.queryByTestId('packing-state'));
    await user.click(start);
    await user.click(screen.getByRole('button', { name: 'Yes, mark packing started' }));
    await waitFor(() => expect(screen.getByTestId('packing-state')).toHaveTextContent(/Packing started/), {
      timeout: WAIT,
    });
    state.stop();
    const marking = state.seen.findIndex((t) => t.includes(W.MARKING_PACKING_STARTED));
    expect(marking).toBeGreaterThanOrEqual(0);
    // From the press on: the start's own line, then packing started, never the open task again.
    const after = state.seen.slice(marking);
    expect(after.filter((t) => /packing task open/.test(t))).toEqual([]);
  }, 60_000);

  it('never says packing was not started while a start whose answer was lost may still be running', async () => {
    const user = userEvent.setup();
    let lose = false;
    renderPage('#/', {
      startReleased: true,
      handoffMs: 200,
      // The start's operation outlasts two reads of the release: neither of them can tell the outcome.
      packingStartMs: 8_000,
      lostAnswer: (path, method) => lose && method === 'POST' && path.endsWith('/packing/start'),
    });
    const start = await openPackingList(user);
    lose = true;
    const list = watch(() => screen.queryByTestId('packing-list'));
    await user.click(start);
    await user.click(screen.getByRole('button', { name: 'Yes, mark packing started' }));
    await screen.findByText(W.LOST_READING, {}, { timeout: WAIT });
    // No cancel is offered while the start may still be running: it would contradict it.
    expect(
      within(screen.getByTestId('packing-list')).getByRole('button', { name: 'Cancel release' }),
    ).toBeDisabled();
    // The list itself says it is started once a read shows the mark: no sentence of its own is needed then.
    await waitFor(() => expect(screen.getByTestId('packing-state')).toHaveTextContent(/Packing started/), {
      timeout: WAIT,
    });
    list.stop();
    expect(list.seen.filter((t) => t.includes(W.LOST_START.notDone))).toEqual([]);
    const lost = list.seen.findIndex((t) => t.includes(W.LOST_READING));
    expect(lost).toBeGreaterThanOrEqual(0);
    expect(list.seen.slice(lost).filter((t) => /packing task open/.test(t))).toEqual([]);
  }, 60_000);

  it("says packing was not started only after several reads over the start's own time show no mark", async () => {
    vi.useFakeTimers({ shouldAdvanceTime: true });
    const user = userEvent.setup({ advanceTimers: vi.advanceTimersByTime });
    renderPage('#/', { startReleased: true, handoffMs: 200 });
    const start = await openPackingList(user);
    // The request is lost before it reaches the application: nothing is started.
    let once = true;
    inFront((url, method) => {
      if (method !== 'POST' || !apiPath(url).endsWith('/packing/start') || !once) return null;
      once = false;
      return Promise.reject(new TypeError('The connection dropped.'));
    });
    await user.click(start);
    await user.click(screen.getByRole('button', { name: 'Yes, mark packing started' }));
    await screen.findByText(W.LOST_READING, {}, { timeout: WAIT });
    // The start has 60 seconds from its first claim in Supply Chain Orchestrator: nothing is said before that has passed.
    for (let waited = 0; waited < 70_000; waited += 5_000) await vi.advanceTimersByTimeAsync(5_000);
    expect(screen.queryByText(W.LOST_START.notDone)).toBeNull();
    expect(screen.getByText(W.LOST_READING)).toBeInTheDocument();
    for (let waited = 0; waited < 12_000; waited += 4_000) await vi.advanceTimersByTimeAsync(4_000);
    await screen.findByText(W.LOST_START.notDone, {}, { timeout: WAIT });
    // The sentence names the button drawn beside it, which sends the same start, and not the first press's own.
    const list = screen.getByTestId('packing-list');
    expect(W.LOST_START.notDone).toContain(W.TRY_AGAIN);
    expect(within(list).getByRole('button', { name: W.TRY_AGAIN })).toBeEnabled();
    expect(within(list).queryByRole('button', { name: 'Mark packing started' })).toBeNull();
  }, 90_000);

  it("names the task page's button after a lost start, and what the page says once done", async () => {
    vi.useFakeTimers({ shouldAdvanceTime: true });
    const user = userEvent.setup({ advanceTimers: vi.advanceTimersByTime });
    // The packing task is handed off at once, so the task's own address opens on its form.
    renderPage('#/tasks/101', { startReleased: true, handoffMs: 0 });
    const start = await screen.findByRole('button', { name: 'Mark packing started' }, { timeout: WAIT });
    // The request is lost before it reaches the application: nothing is started.
    let once = true;
    inFront((url, method) => {
      if (method !== 'POST' || !apiPath(url).endsWith('/packing/start') || !once) return null;
      once = false;
      return Promise.reject(new TypeError('The connection dropped.'));
    });
    await user.click(start);
    await user.click(screen.getByRole('button', { name: 'Yes, mark packing started' }));
    expect(screen.queryByText(W.LOST_START_TASK.notDone)).toBeNull();
    for (let waited = 0; waited < 82_000; waited += 4_000) await vi.advanceTimersByTimeAsync(4_000);
    const lost = await screen.findByTestId('task-start-lost', {}, { timeout: WAIT });
    await waitFor(() => expect(lost).toHaveTextContent(W.LOST_START_TASK.notDone), { timeout: WAIT });
    // The page shows no Try again: the sentence names the button it does show, and the list's words are not used.
    expect(W.LOST_START_TASK.notDone).toContain('Mark packing started');
    expect(screen.queryByRole('button', { name: W.TRY_AGAIN })).toBeNull();
    expect(screen.queryByText(W.LOST_START.notDone)).toBeNull();
    const again = screen.getByRole('button', { name: 'Mark packing started' });
    expect(again).toBeEnabled();
    // Pressed again, the start goes through, and the page says what the sentence said it would.
    await user.click(again);
    await user.click(screen.getByRole('button', { name: 'Yes, mark packing started' }));
    const done = await screen.findByTestId('task-done-line', {}, { timeout: WAIT });
    expect(W.LOST_START_TASK.notDone).toContain('the task answered Started');
    expect(done).toHaveTextContent(/Task 101 answered Started in Supply Chain Orchestrator\.$/);
  }, 120_000);

  it('ends on packing started, never on not started, when a start whose answer was lost takes 25 seconds', async () => {
    vi.useFakeTimers({ shouldAdvanceTime: true });
    const user = userEvent.setup({ advanceTimers: vi.advanceTimersByTime });
    let lose = false;
    renderPage('#/', {
      startReleased: true,
      handoffMs: 200,
      packingStartMs: 25_000,
      lostAnswer: (path, method) => lose && method === 'POST' && path.endsWith('/packing/start'),
    });
    const start = await openPackingList(user);
    lose = true;
    const list = watch(() => screen.queryByTestId('packing-list'));
    await user.click(start);
    await user.click(screen.getByRole('button', { name: 'Yes, mark packing started' }));
    await screen.findByText(W.LOST_READING, {}, { timeout: WAIT });
    for (let waited = 0; waited < 35_000; waited += 2_500) await vi.advanceTimersByTimeAsync(2_500);
    await waitFor(() => expect(screen.getByTestId('packing-state')).toHaveTextContent(/Packing started/), {
      timeout: WAIT,
    });
    list.stop();
    expect(list.seen.filter((t) => t.includes(W.LOST_START.notDone))).toEqual([]);
  }, 90_000);
});

describe('a decision whose answer was lost', () => {
  it('says it is recorded only once the issue reads past being saved', async () => {
    const user = userEvent.setup();
    let lose = false;
    renderPage(`#/shortages/${EPISODE}`, {
      decisionMs: 3_000,
      lostAnswer: (path, method) => lose && method === 'POST' && path.endsWith('/decide'),
    });
    const area = await screen.findByTestId('decision-area', {}, { timeout: WAIT });
    // Choosing the card decides nothing: the button under the cards does.
    await user.click(await within(area).findByRole('radio', { name: /Ask the dock/ }, { timeout: WAIT }));
    const ask = within(area).getByRole('button', { name: 'Decide: ask the dock' });
    lose = true;
    const seen = watch(() => screen.queryByTestId('decision-area'));
    await user.click(ask);
    await screen.findByText(W.LOST_DECIDE.done!, {}, { timeout: WAIT });
    await waitFor(() => expect(screen.getByTestId('decided-line')).toHaveTextContent(/^Decided/), {
      timeout: WAIT,
    });
    seen.stop();
    expect(
      seen.seen.filter((t) => t.includes(W.LOST_DECIDE.done!) && t.includes(W.RECORDING_CHOICE)),
    ).toEqual([]);
  }, 60_000);

  it('says the humidity decision is recorded only once it reads past being saved', async () => {
    const user = userEvent.setup();
    let lose = false;
    renderPage('#/humidity', {
      decisionMs: 3_000,
      lostAnswer: (path, method) => lose && method === 'POST' && path.endsWith('/decide'),
    });
    const decide = await screen.findByRole('group', { name: 'Decide' }, { timeout: WAIT });
    lose = true;
    const seen = watch(() => screen.queryByTestId('humidity-panel'));
    await user.click(screen.getByRole('radio', { name: 'Inspect' }));
    await user.click(within(decide).getByRole('button', { name: 'Decide: inspect' }));
    await waitFor(() => expect(screen.getByTestId('humidity-asked')).toHaveTextContent(H.STATE_DECIDING), {
      timeout: WAIT,
    });
    await screen.findByText(W.LOST_DECIDE.done!, {}, { timeout: WAIT });
    seen.stop();
    expect(screen.getByTestId('humidity-asked')).not.toHaveTextContent(H.STATE_DECIDING);
    expect(seen.seen.filter((t) => t.includes(W.LOST_DECIDE.done!) && t.includes(H.STATE_DECIDING))).toEqual(
      [],
    );
  }, 60_000);
});

/** Puts a stand-in in front of the development data's fetch that may rewrite the JSON of what it answers. */
function rewriting(change: (path: string, method: string, body: Record<string, unknown>) => void) {
  const inner = globalThis.fetch;
  vi.stubGlobal('fetch', async (input: RequestInfo | URL, init?: RequestInit) => {
    const response = await inner(input, init);
    const url =
      typeof input === 'string' || input instanceof URL
        ? new URL(String(input), 'http://localhost')
        : new URL(input.url);
    const method = (init?.method ?? (input instanceof Request ? input.method : 'GET')).toUpperCase();
    const body = (await response
      .clone()
      .json()
      .catch(() => null)) as Record<string, unknown> | null;
    if (!body) return response;
    change(apiPath(url), method, body);
    return new Response(JSON.stringify(body), { status: response.status, headers: response.headers });
  });
}

describe('a decision being saved in Supply Chain Orchestrator', () => {
  it('says Decided on the state line only once the Decide row does, though the shortage reads its action first', async () => {
    const user = userEvent.setup();
    renderPage(`#/shortages/${EPISODE}`, { decisionMs: 3_000 });
    // As the installation answers: the choice is recorded at once and the shortage's action is outstanding, while its
    // decision issue reads "deciding" until the product has taken the choice.
    rewriting((path, method, body) => {
      if (method !== 'GET' || !path.startsWith('/shortages')) return;
      type Read = {
        state?: string;
        decisionRequired?: boolean;
        actionOutstanding?: unknown;
        decisionIssue?: { state: string; chosen: { optionId: string; decidedAt: string } | null } | null;
      };
      const fix = (s: Read) => {
        const issue = s?.decisionIssue;
        if (!issue || issue.state !== 'deciding' || !issue.chosen) return;
        s.state = 'action_outstanding';
        s.decisionRequired = false;
        s.actionOutstanding = {
          optionId: issue.chosen.optionId,
          decidedAt: issue.chosen.decidedAt,
          sentence: 'Decided 23:48: ask the dock.',
        };
      };
      if (body.shortage) fix(body.shortage as Read);
      if (Array.isArray(body.items)) for (const s of body.items as Read[]) fix(s);
    });
    const area = await screen.findByTestId('decision-area', {}, { timeout: WAIT });
    // Choosing the card decides nothing: the button under the cards does.
    await user.click(await within(area).findByRole('radio', { name: /Ask the dock/ }, { timeout: WAIT }));
    const ask = within(area).getByRole('button', { name: 'Decide: ask the dock' });
    // What the state line and the Decide row say together, on every change.
    const pairs: string[] = [];
    const take = () => {
      const line = screen.queryByTestId('shortage-state-line')?.textContent ?? '';
      const row = screen.queryByTestId('decision-area')?.textContent ?? '';
      const pair = `${/^Decided/.test(line) ? 'decided' : line.includes(W.SAVING_DECISION) ? 'saving' : 'other'}|${
        row.includes(W.RECORDING_CHOICE) ? 'saving' : /Decided/.test(row) ? 'decided' : 'other'
      }`;
      if (pairs[pairs.length - 1] !== pair) pairs.push(pair);
    };
    const observer = new MutationObserver(take);
    observer.observe(document.body, {
      subtree: true,
      childList: true,
      characterData: true,
      attributes: true,
    });
    await user.click(ask);
    await waitFor(() => expect(screen.getByTestId('decided-line')).toHaveTextContent(/^Decided/), {
      timeout: WAIT,
    });
    // Once decided, the line under the cards says the decision, and the state line in the title goes on saying what is
    // still short: the decision is said once.
    await waitFor(() =>
      expect(screen.getByTestId('shortage-state-line')).toHaveTextContent(/^3 orders due now blocked\.$/),
    );
    take();
    observer.disconnect();
    expect(pairs).toContain('saving|saving');
    expect(pairs.filter((p) => p.startsWith('decided|'))).toEqual([]);
    expect(pairs[pairs.length - 1]).toBe('other|decided');
  }, 60_000);
});

describe('a decision whose answer was lost and which then failed', () => {
  it('says only that it failed, with nothing of its being recorded beside it', async () => {
    const user = userEvent.setup();
    let lose = false;
    let pressedAt: number | null = null;
    renderPage(`#/shortages/${EPISODE}`, {
      decisionMs: 60_000,
      lostAnswer: (path, method) => lose && method === 'POST' && path.endsWith('/decide'),
    });
    // After the press the shortage reads "deciding" for two seconds, then "failed": the choice could not be handed on.
    rewriting((path, method, body) => {
      if (method !== 'GET' || pressedAt === null || !path.startsWith('/shortages')) return;
      const failed = Date.now() - pressedAt > 2_000;
      const fix = (s: { episodeId?: string; decisionIssue?: Record<string, unknown> | null }) => {
        if (!s?.decisionIssue) return;
        s.decisionIssue.state = failed ? 'failed' : 'deciding';
        if (failed) s.decisionIssue.failureCause = 'decision';
      };
      if (body.shortage) fix(body.shortage as never);
      if (Array.isArray(body.items))
        for (const s of body.items as { episodeId?: string }[]) if (s.episodeId === EPISODE) fix(s as never);
    });
    const area = await screen.findByTestId('decision-area', {}, { timeout: WAIT });
    // Choosing the card decides nothing: the button under the cards does.
    await user.click(await within(area).findByRole('radio', { name: /Ask the dock/ }, { timeout: WAIT }));
    const ask = within(area).getByRole('button', { name: 'Decide: ask the dock' });
    lose = true;
    const seen = watch(() => screen.queryByTestId('decision-area'));
    pressedAt = Date.now();
    await user.click(ask);
    await waitFor(
      () => expect(screen.getByTestId('decision-area')).toHaveTextContent(W.PRODUCT_DID_NOT_ANSWER),
      {
        timeout: WAIT,
      },
    );
    await new Promise((done) => setTimeout(done, 1_500));
    seen.stop();
    expect(screen.queryByTestId('lost-answer')).toBeNull();
    expect(
      seen.seen.filter((t) => t.includes(W.PRODUCT_DID_NOT_ANSWER) && t.includes(W.LOST_DECIDE.done!)),
    ).toEqual([]);
  }, 60_000);

  it('says only that the humidity decision failed, with nothing of its being recorded beside it', async () => {
    const user = userEvent.setup();
    let lose = false;
    let pressedAt: number | null = null;
    renderPage('#/humidity', {
      decisionMs: 60_000,
      lostAnswer: (path, method) => lose && method === 'POST' && path.endsWith('/decide'),
    });
    rewriting((path, method, body) => {
      if (method !== 'GET' || pressedAt === null || path !== '/weather/status') return;
      const decision = body.humidityDecision as Record<string, unknown> | null;
      if (!decision) return;
      const failed = Date.now() - pressedAt > 2_000;
      decision.state = failed ? 'failed' : 'deciding';
      if (failed) decision.failureCause = 'decision';
    });
    const decide = await screen.findByRole('group', { name: 'Decide' }, { timeout: WAIT });
    lose = true;
    const panel = screen.getByTestId('humidity-panel');
    const seen = watch(() => screen.queryByTestId('humidity-panel'));
    // One press chooses the card; the press that decides is the Decide button's.
    await user.click(screen.getByRole('radio', { name: 'Inspect' }));
    pressedAt = Date.now();
    await user.click(within(decide).getByRole('button', { name: 'Decide: inspect' }));
    await waitFor(() => expect(screen.queryByTestId('humidity-failed')).not.toBeNull(), { timeout: WAIT });
    await new Promise((done) => setTimeout(done, 1_500));
    seen.stop();
    expect(within(panel).queryByTestId('humidity-lost')).toBeNull();
    expect(seen.seen.filter((t) => t.includes(W.LOST_DECIDE.done!) && /did not|failed/i.test(t))).toEqual([]);
  }, 60_000);
});

describe('the Orders region after an approval whose board reads never answer', () => {
  it('keeps what the board holds with the line and Read again on the Released tab, never the start-up error', async () => {
    vi.useFakeTimers({ shouldAdvanceTime: true });
    const user = userEvent.setup({ advanceTimers: vi.advanceTimersByTime });
    let hang = false;
    renderPage('#/');
    inFront((url, method) => (hang && method === 'GET' && apiPath(url) === '/board' ? never() : null));
    const orders = await screen.findByRole('region', { name: 'Orders' }, { timeout: WAIT });
    await within(screen.getByTestId('headline')).findByTestId('board-due-now', {}, { timeout: WAIT });
    const release = screen.getByRole('region', { name: 'Release' });
    await user.click(
      await within(release).findByRole('button', { name: /^Review today's release \(94/ }, { timeout: WAIT }),
    );
    const review = await screen.findByRole('dialog', { name: 'Release review' }, { timeout: WAIT });
    hang = true;
    await user.click(within(review).getByRole('button', { name: /^Release these [\d,]+ orders$/ }));
    await waitFor(
      () => expect(screen.getByTestId('board-tab-released')).toHaveAttribute('aria-selected', 'true'),
      {
        timeout: WAIT,
      },
    );
    await vi.advanceTimersByTimeAsync(21_000);
    await waitFor(() => expect(orders).toHaveTextContent(W.HELD_UNREAD), { timeout: WAIT });
    expect(orders).not.toHaveTextContent(NOT_ANSWERING);
    expect(within(orders).queryByTestId('board-error')).toBeNull();
    expect(screen.getByTestId('board-due-now')).toHaveTextContent(W.HELD_UNREAD);
    const again = within(orders).getAllByRole('button', { name: W.READ_AGAIN });
    expect(again.length).toBeGreaterThan(0);
    // Read again reads the Released tab once more, and the board shows it.
    hang = false;
    await user.click(again[0]);
    await waitFor(() => expect(orders).not.toHaveTextContent(W.HELD_UNREAD), { timeout: WAIT });
    expect(orders).not.toHaveTextContent(NOT_ANSWERING);
    expect(screen.getByTestId('board-due-now')).toHaveTextContent(/released/);
  }, 90_000);
});

describe("the reader's own reset", () => {
  async function pressReset(user: ReturnType<typeof userEvent.setup>) {
    const header = await screen.findByRole('banner');
    await user.click(
      await within(header).findByRole('button', { name: 'Reset this workspace' }, { timeout: WAIT }),
    );
    const dialog = await screen.findByRole('dialog', { name: 'Reset this workspace?' });
    await user.click(within(dialog).getByRole('button', { name: 'Reset this workspace' }));
  }

  it('keeps the wait of reads after an action, so a board read of the new plan that never answers ends in its reading form with Try again', async () => {
    vi.useFakeTimers({ shouldAdvanceTime: true });
    const user = userEvent.setup({ advanceTimers: vi.advanceTimersByTime });
    let hang = false;
    renderPage('#/');
    inFront((url, method) => {
      if (method === 'POST' && apiPath(url) === '/workspace/reset') hang = true;
      return hang && method === 'GET' && apiPath(url) === '/board' ? never() : null;
    });
    const orders = await screen.findByRole('region', { name: 'Orders' }, { timeout: WAIT });
    await within(screen.getByTestId('headline')).findByTestId('board-due-now', {}, { timeout: WAIT });
    await pressReset(user);
    await waitFor(
      () => expect(within(screen.getByTestId('headline')).queryByTestId('board-due-now')).toBeNull(),
      { timeout: WAIT },
    );
    await vi.advanceTimersByTimeAsync(21_000);
    // The read had no answer in its wait: the board says the new plan is being read, with Try again, and asks again.
    await within(orders).findByText(W.READING_NEW_PLAN, {}, { timeout: WAIT });
    expect(within(orders).getByRole('button', { name: W.TRY_AGAIN })).toBeInTheDocument();
    expect(orders).not.toHaveTextContent(NOT_ANSWERING);
    expect(orders).not.toHaveTextContent(W.STARTING);
    // Nobody presses anything: the board of the new plan comes by itself once a read answers.
    hang = false;
    await vi.advanceTimersByTimeAsync(6_000);
    await within(screen.getByTestId('headline')).findByTestId('board-due-now', {}, { timeout: WAIT });
    expect(screen.queryByText(W.READING_NEW_PLAN)).toBeNull();
  }, 90_000);

  it('says the new plan is being read, not that Contrast is starting, while the reset workspace is not ready', async () => {
    const user = userEvent.setup();
    let notReady = 0;
    renderPage('#/');
    inFront((url, method) => {
      if (method === 'POST' && apiPath(url) === '/workspace/reset') notReady = 1;
      if (notReady === 0 || method !== 'GET' || apiPath(url) !== '/board') return null;
      notReady -= 1;
      return Promise.resolve(
        new Response(JSON.stringify({ code: 'not_ready', message: 'The application is not ready.' }), {
          status: 503,
          headers: { 'Content-Type': 'application/json' },
        }),
      );
    });
    const orders = await screen.findByRole('region', { name: 'Orders' }, { timeout: WAIT });
    await within(screen.getByTestId('headline')).findByTestId('board-due-now', {}, { timeout: WAIT });
    await pressReset(user);
    await within(orders).findByText(W.READING_NEW_PLAN, {}, { timeout: WAIT });
    expect(orders).not.toHaveTextContent(W.STARTING);
    expect(within(orders).getByRole('button', { name: W.TRY_AGAIN })).toBeInTheDocument();
    // Nobody presses anything: the board of the new plan comes by itself.
    await within(screen.getByTestId('headline')).findByTestId('board-due-now', {}, { timeout: WAIT });
    expect(screen.queryByText(W.READING_NEW_PLAN)).toBeNull();
  }, 60_000);
});

describe('a part that holds an answer whose read again never answers', () => {
  it('keeps the packing list and its start with the line and Read again, never the start-up error', async () => {
    vi.useFakeTimers({ shouldAdvanceTime: true });
    const user = userEvent.setup({ advanceTimers: vi.advanceTimersByTime });
    let hang = false;
    renderPage('#/', { startReleased: true, handoffMs: 200, packingStartMs: 300 });
    const start = await openPackingList(user);
    inFront((url, method) =>
      hang && method === 'GET' && apiPath(url).startsWith('/releases') ? never() : null,
    );
    hang = true;
    await user.click(start);
    await user.click(screen.getByRole('button', { name: 'Yes, mark packing started' }));
    await vi.advanceTimersByTimeAsync(21_000);
    const list = screen.getByTestId('packing-list');
    await waitFor(() => expect(list).toHaveTextContent(W.HELD_UNREAD), { timeout: WAIT });
    expect(list).not.toHaveTextContent(NOT_ANSWERING);
    expect(screen.getByTestId('packing-totals')).toBeInTheDocument();
    hang = false;
    await user.click(within(screen.getByTestId('packing-state')).getByRole('button', { name: W.READ_AGAIN }));
    await waitFor(() => expect(screen.getByTestId('packing-state')).toHaveTextContent(/Packing started/), {
      timeout: WAIT,
    });
  }, 90_000);

  it('keeps a release cancelled from its packing list cancelled, with the line and Read again', async () => {
    vi.useFakeTimers({ shouldAdvanceTime: true });
    const user = userEvent.setup({ advanceTimers: vi.advanceTimersByTime });
    let hang = false;
    renderPage('#/', { startReleased: true });
    await openPackingListOf(user);
    inFront((url, method) =>
      hang && method === 'GET' && apiPath(url).startsWith('/releases') ? never() : null,
    );
    await user.click(
      within(screen.getByTestId('packing-list')).getByRole('button', { name: 'Cancel release' }),
    );
    const dialog = await screen.findByRole('dialog', { name: /Cancel/ }, { timeout: WAIT });
    hang = true;
    await user.click(within(dialog).getByRole('button', { name: 'Cancel release' }));
    await vi.advanceTimersByTimeAsync(21_000);
    const list = screen.getByTestId('packing-list');
    await waitFor(() => expect(list).toHaveTextContent(W.HELD_UNREAD), { timeout: WAIT });
    expect(list).toHaveTextContent(/Cancelled \d\d:\d\d/);
    expect(list).not.toHaveTextContent(NOT_ANSWERING);
    expect(within(list).getByRole('button', { name: W.READ_AGAIN })).toBeInTheDocument();
  }, 90_000);

  it('keeps the release box approved with its Packing list when the releases are not read again', async () => {
    vi.useFakeTimers({ shouldAdvanceTime: true });
    const user = userEvent.setup({ advanceTimers: vi.advanceTimersByTime });
    let hang = false;
    renderPage('#/');
    inFront((url, method) => (hang && method === 'GET' && apiPath(url) === '/releases' ? never() : null));
    const release = await screen.findByRole('region', { name: 'Release' }, { timeout: WAIT });
    const open = await within(release).findByRole(
      'button',
      { name: /^Review today's release \(94/ },
      { timeout: WAIT },
    );
    await user.click(open);
    const review = await screen.findByRole('dialog', { name: 'Release review' }, { timeout: WAIT });
    hang = true;
    await user.click(within(review).getByRole('button', { name: /^Release these [\d,]+ orders$/ }));
    await vi.advanceTimersByTimeAsync(21_000);
    await waitFor(() => expect(release).toHaveTextContent(W.HELD_UNREAD), { timeout: WAIT });
    expect(release).not.toHaveTextContent(NOT_ANSWERING);
    expect(within(release).getByRole('link', { name: 'Packing list' })).toBeInTheDocument();
    expect(within(release).getByRole('button', { name: W.READ_AGAIN })).toBeInTheDocument();
  }, 90_000);

  it('keeps the humidity decision with the line and Read again after its decision', async () => {
    vi.useFakeTimers({ shouldAdvanceTime: true });
    const user = userEvent.setup({ advanceTimers: vi.advanceTimersByTime });
    let hang = false;
    renderPage('#/humidity');
    inFront((url, method) =>
      hang && method === 'GET' && apiPath(url).startsWith('/weather') ? never() : null,
    );
    const decide = await screen.findByRole('group', { name: 'Decide' }, { timeout: WAIT });
    hang = true;
    await user.click(screen.getByRole('radio', { name: 'Inspect' }));
    await user.click(within(decide).getByRole('button', { name: 'Decide: inspect' }));
    await vi.advanceTimersByTimeAsync(21_000);
    const panel = screen.getByTestId('humidity-panel');
    await waitFor(() => expect(panel).toHaveTextContent(W.HELD_UNREAD), { timeout: WAIT });
    expect(panel).not.toHaveTextContent(NOT_ANSWERING);
    expect(within(panel).getByRole('button', { name: W.READ_AGAIN })).toBeInTheDocument();
  }, 90_000);

  it('draws the line that names Read again only beside that button, on the banner and the Released rows', async () => {
    vi.useFakeTimers({ shouldAdvanceTime: true });
    const user = userEvent.setup({ advanceTimers: vi.advanceTimersByTime });
    let hang = false;
    renderPage('#/', { startReleased: true, packingFailures: 1, handoffMs: 200 });
    inFront((url, method) => (hang && method === 'GET' && apiPath(url) === '/releases' ? never() : null));
    await user.click(await screen.findByTestId('board-tab-released', {}, { timeout: WAIT }));
    const send = await within(
      await screen.findByTestId('released-banner', {}, { timeout: WAIT }),
    ).findByTestId('send-again-rel-1-1', {}, { timeout: WAIT });
    hang = true;
    await user.click(send);
    await vi.advanceTimersByTimeAsync(21_000);
    const banner = screen.getByTestId('released-banner');
    await waitFor(() => expect(banner).toHaveTextContent(W.HELD_UNREAD), { timeout: WAIT });
    expect(within(banner).getByRole('button', { name: W.READ_AGAIN })).toBeInTheDocument();
    // Every element that says the line has the button in the same place.
    for (const el of screen.getAllByText(W.HELD_UNREAD)) {
      const place = el.closest('[data-testid="released-banner"], [role="region"], section') ?? document.body;
      expect(
        within(place as HTMLElement).queryAllByRole('button', { name: W.READ_AGAIN }).length,
      ).toBeGreaterThan(0);
    }
    // The Released rows have no button beside them: they keep the press's own line.
    const table = within(screen.getByRole('region', { name: 'Orders' })).getByRole('table', {
      name: W.ORDERS,
    });
    expect(table).not.toHaveTextContent(W.HELD_UNREAD);
    expect(table).toHaveTextContent(W.SENDING_PACKING_AGAIN);
  }, 90_000);
});

async function openPackingListOf(user: ReturnType<typeof userEvent.setup>) {
  await user.click(
    await within(await screen.findByRole('region', { name: 'Release' }, { timeout: WAIT })).findByRole(
      'link',
      { name: 'Packing list' },
      { timeout: WAIT },
    ),
  );
  await screen.findByTestId('packing-totals', {}, { timeout: WAIT });
}

describe('a page opened while the application is starting', () => {
  it('says the application is starting, says no shortage it has not read, and draws the board by itself', async () => {
    const { calls } = renderPage('#/', { boardNotReadyTimes: 2 });
    const pathOf = (r: Request) => new URL(r.url).pathname.replace(/^\/contrast\/api\/v1/, '');
    const orders = await screen.findByRole('region', { name: 'Orders' }, { timeout: WAIT });
    await within(orders).findByText(W.STARTING, {}, { timeout: WAIT });
    expect(within(orders).getByRole('button', { name: W.TRY_AGAIN })).toBeInTheDocument();
    const shortages = screen.getByRole('region', { name: 'Shortages' });
    expect(shortages).not.toHaveTextContent(W.NO_SHORTAGE);
    expect(shortages).not.toHaveTextContent(/Open to analyse/);
    // Nobody presses anything: the board comes by itself once the application is ready.
    await waitFor(() => expect(screen.getByTestId('board-due-now')).toBeInTheDocument(), { timeout: WAIT });
    await screen.findByTestId(`shortage-line-${EPISODE}`, {}, { timeout: WAIT });
    expect(shortages).not.toHaveTextContent(W.NO_SHORTAGE);
    expect(screen.queryByText(W.STARTING)).toBeNull();
    // The list read while it was starting is read again once the board answered.
    const reads = calls.filter((c) => c.method === 'GET' && pathOf(c) === '/shortages');
    expect(reads.length).toBeGreaterThanOrEqual(2);
  }, 60_000);

  it("says the page is starting while the workspace's start is not ready, and keeps Try again", async () => {
    renderPage('#/', { notReadyTimes: 1 });
    const starting = await screen.findByTestId('page-starting', {}, { timeout: WAIT });
    expect(starting).toHaveTextContent(W.STARTING);
    expect(within(starting).getByRole('button', { name: W.TRY_AGAIN })).toBeInTheDocument();
    expect(screen.queryByText('The application is not ready.')).toBeNull();
    expect(await screen.findByTestId('board-summary', {}, { timeout: WAIT })).toBeInTheDocument();
  }, 60_000);

  it('lets a first read wait for its answer past the bound that reads after an action have', async () => {
    vi.useFakeTimers({ shouldAdvanceTime: true });
    boundReads(false);
    let slow = true;
    let released: (() => void) | null = null;
    renderPage('#/');
    inFront((url, method) => {
      if (!slow || method !== 'GET' || apiPath(url) !== '/board') return null;
      slow = false;
      return new Promise<Response>((done) => {
        released = () =>
          done(new Response(JSON.stringify({ code: 'not_ready', message: 'x' }), { status: 503 }));
      });
    });
    const orders = await screen.findByRole('region', { name: 'Orders' }, { timeout: WAIT });
    await vi.advanceTimersByTimeAsync(25_000);
    expect(orders).not.toHaveTextContent(NOT_ANSWERING);
    expect(released).not.toBeNull();
    released!();
    await waitFor(() => expect(screen.getByTestId('board-due-now')).toBeInTheDocument(), { timeout: WAIT });
  }, 90_000);

  it("asks a page's first read again after a long wait when it never answers, and draws the board from the answer", async () => {
    vi.useFakeTimers({ shouldAdvanceTime: true });
    boundReads(false);
    let asked = 0;
    renderPage('#/');
    inFront((url, method) => {
      if (method !== 'GET' || apiPath(url) !== '/board') return null;
      asked += 1;
      return asked === 1 ? never() : null;
    });
    const orders = await screen.findByRole('region', { name: 'Orders' }, { timeout: WAIT });
    await waitFor(() => expect(asked).toBe(1), { timeout: WAIT });
    await vi.advanceTimersByTimeAsync(25_000);
    expect(asked).toBe(1);
    expect(orders).not.toHaveTextContent(NOT_ANSWERING);
    for (let waited = 0; waited < 40_000; waited += 5_000) await vi.advanceTimersByTimeAsync(5_000);
    await waitFor(
      () => expect(within(screen.getByTestId('headline')).getByTestId('board-due-now')).toBeInTheDocument(),
      {
        timeout: WAIT,
      },
    );
    expect(asked).toBe(2);
    expect(orders).not.toHaveTextContent(NOT_ANSWERING);
  }, 90_000);
});

describe("a visitor's shortage outside the base workspace", () => {
  it('asks for its analysis once on opening, and never says Analysing before it was asked', async () => {
    const user = userEvent.setup();
    const { calls, api } = renderPage('#/', { workspace: 'visitor', issueOnAnalyse: true, analysisMs: 400 });
    const analysesOf = api.analysesOf;
    const line = await screen.findByTestId(`shortage-line-${EPISODE}`, {}, { timeout: WAIT });
    expect(line).toHaveTextContent(/Open to analyse/);
    expect(analysesOf(EPISODE)).toBe(0);
    const view = watch(() => document.querySelector('main'));
    // How many texts had been seen when the analysis was asked for.
    let seenBeforeAsk = -1;
    inFront((url, method) => {
      if (method === 'POST' && apiPath(url).endsWith('/analyse') && seenBeforeAsk < 0)
        seenBeforeAsk = view.seen.length;
      return null;
    });
    await user.click(screen.getAllByRole('link', { name: 'See the shortage' })[0]!);
    const area = await screen.findByTestId('decision-area', {}, { timeout: WAIT });
    await within(area).findByRole('radio', { name: /Ask the dock/ }, { timeout: WAIT });
    view.stop();
    expect(analysesOf(EPISODE)).toBe(1);
    expect(
      calls.filter((c) => c.method === 'POST' && new URL(c.url).pathname.endsWith('/analyse')),
    ).toHaveLength(1);
    expect(seenBeforeAsk).toBeGreaterThan(0);
    expect(view.seen.slice(0, seenBeforeAsk).filter((t) => /Analysing/.test(t))).toEqual([]);
  }, 60_000);
});
