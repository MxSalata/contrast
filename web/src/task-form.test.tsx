// A decision task's form at #/tasks/<id> on the development data: the issue's choices by letter as cards, one chosen
// and then decided with the one Decide button through the shortage view's own call, the strip while the product
// records it, the strip once it has, a task answered elsewhere while the form was open, a refusal, and the link to the
// task from the shortage view.
import { screen, waitFor, within } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { afterEach, describe, expect, it, vi } from 'vitest';
import { decideShortage, getShortage, newAction } from '@/api/client';
import { gate } from '@/devmock/testing';
import { renderPage } from '@/test/app';

afterEach(() => {
  vi.unstubAllGlobals();
  window.location.hash = '';
  localStorage.clear();
});

const WAIT = 20_000;
const EPISODE = 'se-1-PART001-1';
/** The late shipment, whose receipt would leave ready orders short. */
const LATE = 'd9882c88-e199-4d8b-a7c6-42243814230c';
const CHOOSE =
  "Choose a resolution for this shortage. Contrast submits your choice through Supply Chain Orchestrator's issue workflow call, which completes the linked decision task.";

/** The posts of a decision, with their bodies. */
async function decisions(calls: Request[]) {
  const posts = calls.filter((r) => r.method === 'POST' && r.url.endsWith(`/shortages/${EPISODE}/decide`));
  return Promise.all(posts.map((r) => r.clone().json() as Promise<Record<string, unknown>>));
}

describe("a decision task's form", () => {
  it("draws the issue's three choices by letter as cards, each with what it does, one Decide under them, and never Approve", async () => {
    renderPage('#/tasks/82');
    const group = await screen.findByRole(
      'radiogroup',
      { name: 'Choose one card, then Decide: it answers task 82' },
      { timeout: WAIT },
    );
    expect(group).toHaveAccessibleDescription(CHOOSE);
    expect(screen.getByTestId('task-choose-sentence')).toHaveTextContent(CHOOSE);
    // The cards are the choice, nothing chosen beforehand; one Decide button under them, off until a card is chosen,
    // with the shortage view's two sentences beside it.
    const cards = within(group).getAllByRole('radio');
    expect(cards.map((b) => b.getAttribute('aria-label'))).toEqual([
      'A · Ask the dock',
      'B · Chase the supplier',
      'C · Hold and review tomorrow',
    ]);
    for (const c of cards) expect(c).not.toBeChecked();
    expect(screen.getByTestId('task-decide')).toBeDisabled();
    expect(screen.getByTestId('task-decide')).toHaveTextContent(/^Decide$/);
    expect(screen.getByTestId('task-decide-note')).toHaveTextContent(
      /^This records your choice in Supply Chain Orchestrator\. Contrast contacts nobody: the call to the dock is yours\. A decision cannot be taken back\. This is practice: Reset this workspace puts everything back\.$/,
    );
    await userEvent.setup().click(cards[1]);
    expect(screen.getByTestId('task-decide')).toHaveTextContent('Decide: chase the supplier');
    expect(screen.getByTestId('task-decide-note')).toHaveTextContent('the call to the supplier is yours.');
    // Each card says what its choice does, in the shortage view's words, with the shipment and its ingredient named in
    // place of the product's "a shipment of the part"; the rules' pick is tagged.
    const d = await getShortage(EPISODE);
    for (const o of d.shortage.decisionIssue!.options) {
      const card = screen.getByTestId(`task-choice-${o.letter}`);
      expect(card).not.toHaveTextContent('a shipment of the part');
      const ship = d.evidence.inbound.find((s) => s.shipmentId === o.shipmentId);
      for (const piece of o.sentence.split('a shipment of the part'))
        expect(card).toHaveTextContent(piece.trim());
      if (ship) expect(card).toHaveTextContent(`packs of candy canes from ${ship.supplierName}`);
    }
    const pick = d.shortage.decisionIssue!.options.find((o) => o.optionId === d.evidence.rulesPick)!;
    expect(screen.getByTestId(`task-choice-${pick.letter}`)).toHaveTextContent('Recommended by the rules');
    expect(screen.getAllByText('Recommended by the rules')).toHaveLength(1);
    // Asking the dock gains and costs what receiving its shipment does, in the shortage view's figures: on the supplied
    // data its shipment leaves no ready order short. Chasing the supplier shows its shipment's the same way; holding
    // names no shipment, so it shows no gains or costs.
    const dock = d.shortage.decisionIssue!.options.find((o) => o.optionId === 'ask_dock')!;
    const effect = d.evidence.inbound.find((s) => s.shipmentId === dock.shipmentId)!.whatItFrees;
    const trade = screen.getByTestId(`task-trade-${dock.letter}`);
    expect(trade).toHaveTextContent(
      new RegExp(`^Gains: ${effect.ordersGained} more orders ready, ${effect.basketsGained} baskets`),
    );
    expect(effect.ordersLost).toBe(0);
    expect(trade).toHaveTextContent(/Costs: No order that is ready now becomes short$/);
    expect(screen.getByTestId(`task-choice-${dock.letter}`)).toHaveTextContent(
      'If the shipment is received, after a verified receipt with an expiry date.',
    );
    const chase = d.shortage.decisionIssue!.options.find((o) => o.optionId === 'chase_supplier')!;
    const late = d.evidence.inbound.find((s) => s.shipmentId === chase.shipmentId)!.whatItFrees;
    const tradeB = screen.getByTestId(`task-trade-${chase.letter}`);
    expect(tradeB).toHaveTextContent(
      new RegExp(`^Gains: ${late.ordersGained} more orders ready, ${late.basketsGained} baskets`),
    );
    expect(tradeB).toHaveTextContent(new RegExp(`Costs: ${late.ordersLost} orders ready now become short`));
    expect(screen.queryByTestId('task-trade-C')).toBeNull();
    // What Contrast knows around it: the shipment the shortage view weighs first, and the way to it. The gains, the
    // costs and their condition are on the cards, not repeated above the choices.
    expect(screen.getByTestId('task-around-shipment')).toHaveTextContent(/^Shipment from /);
    expect(screen.getByTestId('task-around')).not.toHaveTextContent(/If it is received|verified receipt/);
    expect(screen.getByTestId('task-see-shortage')).toHaveAttribute('href', `#/shortages/${EPISODE}`);
    expect(screen.queryByRole('button', { name: /Approve/ })).toBeNull();
  }, 60_000);

  it('names what asking the dock costs when its shipment would leave ready orders short', async () => {
    renderPage('#/tasks/82');
    // On the supplied data the dock is asked about a shipment that leaves no ready order short; here about the late
    // one, whose receipt does.
    const inner = globalThis.fetch;
    vi.stubGlobal('fetch', async (input: RequestInfo | URL, init?: RequestInit) => {
      const url = new URL(String(input instanceof Request ? input.url : input), 'http://localhost');
      const answer = await inner(input, init);
      if (!url.pathname.endsWith(`/shortages/${EPISODE}`) || !answer.ok) return answer;
      const body = (await answer.json()) as Awaited<ReturnType<typeof getShortage>>;
      const issue = body.shortage.decisionIssue!;
      issue.options = issue.options.map((o) => (o.optionId === 'ask_dock' ? { ...o, shipmentId: LATE } : o));
      return new Response(JSON.stringify(body), {
        status: 200,
        headers: { 'Content-Type': 'application/json' },
      });
    });
    await screen.findByRole(
      'radiogroup',
      { name: 'Choose one card, then Decide: it answers task 82' },
      { timeout: WAIT },
    );
    const d = await getShortage(EPISODE);
    const dock = d.shortage.decisionIssue!.options.find((o) => o.optionId === 'ask_dock')!;
    expect(dock.shipmentId).toBe(LATE);
    const effect = d.evidence.inbound.find((s) => s.shipmentId === LATE)!.whatItFrees;
    expect(effect.ordersLost).toBeGreaterThan(1);
    const trade = await screen.findByTestId(`task-trade-${dock.letter}`, {}, { timeout: WAIT });
    expect(trade).toHaveTextContent(
      new RegExp(`^Gains: ${effect.ordersGained} more orders ready, ${effect.basketsGained} baskets`),
    );
    expect(trade).toHaveTextContent(
      new RegExp(
        `Costs: ${effect.ordersLost} orders ready now become short of .+, ${effect.basketsLost} baskets$`,
      ),
    );
  }, 60_000);

  it('decides with a card chosen and Decide through the shortage view’s own call, then shows it being recorded and done', async () => {
    const user = userEvent.setup();
    const held = gate();
    let armed = false;
    // The shortage reads decided at once: the task's own read, held here, decides when the form says done.
    const { calls } = renderPage('#/tasks/82', {
      decisionMs: 1,
      answerDelayMs: (path, method) => (armed && method === 'GET' && path === '/tasks/82' ? held.closed : 0),
    });
    const ask = await screen.findByRole('radio', { name: 'A · Ask the dock' }, { timeout: WAIT });
    await user.click(ask);
    // Choosing a card sends nothing.
    expect(await decisions(calls)).toHaveLength(0);
    armed = true;
    await user.click(screen.getByTestId('task-decide'));
    // The body the shortage view's Decide row sends: the issue, its evidence revision and the option.
    const d = await getShortage(EPISODE);
    await waitFor(async () => expect(await decisions(calls)).toHaveLength(1));
    expect(await decisions(calls)).toEqual([
      {
        decisionIssueId: d.shortage.decisionIssue!.decisionIssueId,
        evidenceRevision: d.shortage.decisionIssue!.evidenceRevision,
        optionId: 'ask_dock',
      },
    ]);
    // From the press: being recorded, with the choice and the time it was pressed, and the other choices off.
    const strip = await screen.findByTestId('task-recording', {}, { timeout: WAIT });
    expect(strip).toHaveTextContent(
      /^A · Ask the dock, pressed \d\d:\d\d [A-Z]+\. Supply Chain Orchestrator is recording the choice on task 82 and closing its issue\. The other choices are off until it answers\./,
    );
    expect(strip.closest('[aria-live="polite"]')).not.toBeNull();
    // The pressed button has gone: the focus is on the strip that says what became of it.
    await waitFor(() => expect(screen.getByTestId('task-live')).toHaveFocus());
    expect(
      screen.queryByRole('radiogroup', { name: 'Choose one card, then Decide: it answers task 82' }),
    ).toBeNull();
    // The cards stay, greyed, and the chosen one says it is being saved.
    expect(within(screen.getByTestId('task-choice-A')).getByTestId('task-your-decision')).toHaveTextContent(
      'Saving your decision',
    );
    for (const l of ['B', 'C'])
      expect(screen.getByTestId(`task-choice-${l}`)).toHaveClass('task-choice-greyed');
    expect(screen.getByTestId('task-state')).toHaveTextContent('Being recorded');
    // Once the task has answered again: done, with what was decided and the task's answer as the product holds it.
    held.open();
    const done = await screen.findByTestId('task-done', {}, { timeout: WAIT });
    expect(screen.getByTestId('task-done-line')).toHaveTextContent(
      /^Decided \d\d:\d\d [A-Z]+: Ask the dock \(A\)\. Task 82 answered A in Supply Chain Orchestrator\./,
    );
    expect(within(done).getByRole('link', { name: 'See the shortage' })).toHaveAttribute(
      'href',
      `#/shortages/${EPISODE}`,
    );
    expect(screen.queryByTestId('task-elsewhere')).toBeNull();
    expect(screen.getByTestId('task-state')).toHaveTextContent('Done');
    expect(screen.queryAllByRole('button', { name: /^[ABC] · / })).toEqual([]);
    expect(within(screen.getByTestId('task-choice-A')).getByTestId('task-your-decision')).toHaveTextContent(
      /^Your decision, \d\d:\d\d [A-Z]+$/,
    );
    expect(await decisions(calls)).toHaveLength(1);
  }, 60_000);

  it('is the same act as Decide in the shortage view: after a press here, the shortage view says it is saving', async () => {
    const user = userEvent.setup();
    const { calls } = renderPage('#/tasks/82', { decisionMs: 60_000 });
    await user.click(await screen.findByRole('radio', { name: 'A · Ask the dock' }, { timeout: WAIT }));
    await user.click(screen.getByTestId('task-decide'));
    // The development data completes the product's task as soon as the choice is taken. While the shortage still reads
    // deciding, the form says the choice is being recorded, as the shortage view says it is saving, never done.
    await waitFor(() => expect(screen.getByTestId('task-product-status')).toHaveTextContent('Completed'), {
      timeout: WAIT,
    });
    expect(screen.getByTestId('task-state')).toHaveTextContent('Being recorded');
    expect(screen.getByTestId('task-recording')).toBeInTheDocument();
    expect(screen.queryByTestId('task-done')).toBeNull();
    await user.click(screen.getByTestId('task-see-shortage'));
    const area = await screen.findByTestId('decision-area', {}, { timeout: WAIT });
    await waitFor(() =>
      expect(area).toHaveTextContent(
        'Saving your decision in Supply Chain Orchestrator. This can take up to a minute.',
      ),
    );
    expect(
      within(area)
        .queryAllByRole('button')
        .filter((b) => !b.hasAttribute('disabled')),
    ).toEqual([]);
    expect(await decisions(calls)).toHaveLength(1);
  }, 60_000);

  it("says being recorded while the product's task reads closed and the shortage is read late, then done", async () => {
    const user = userEvent.setup();
    const held = gate();
    let armed = false;
    // After the press the shortage's reads answer late; the product's task, read on time, already reads closed.
    renderPage('#/tasks/82', {
      decisionMs: 1,
      answerDelayMs: (path, method) =>
        armed && method === 'GET' && (path === `/shortages/${EPISODE}` || path === '/shortages')
          ? held.closed
          : 0,
    });
    await user.click(await screen.findByRole('radio', { name: 'A · Ask the dock' }, { timeout: WAIT }));
    armed = true;
    await user.click(screen.getByTestId('task-decide'));
    await waitFor(() => expect(screen.getByTestId('task-product-status')).toHaveTextContent('Completed'), {
      timeout: WAIT,
    });
    expect(screen.getByTestId('task-state')).toHaveTextContent('Being recorded');
    expect(screen.getByTestId('task-recording')).toBeInTheDocument();
    expect(screen.queryByTestId('task-done')).toBeNull();
    // Once the shortage reads decided, the task and the shortage agree: done.
    held.open();
    await screen.findByTestId('task-done', {}, { timeout: WAIT });
    expect(screen.getByTestId('task-state')).toHaveTextContent('Done');
    expect(screen.queryByTestId('task-recording')).toBeNull();
  }, 60_000);

  it('shows a task answered elsewhere while the form was open as done, without buttons', async () => {
    // Contrast records the decision at once: Done follows the read of it asked once the task reads closed.
    renderPage('#/tasks/82', { decisionMs: 1 });
    await screen.findByRole('radio', { name: 'B · Chase the supplier' }, { timeout: WAIT });
    // Another page decides the same shortage: nothing is sent from this one.
    const d = await getShortage(EPISODE);
    const issue = d.shortage.decisionIssue!;
    await decideShortage(
      EPISODE,
      {
        decisionIssueId: issue.decisionIssueId,
        evidenceRevision: issue.evidenceRevision,
        optionId: 'chase_supplier',
      },
      newAction(),
    );
    await screen.findByTestId('task-done', {}, { timeout: WAIT });
    expect(screen.getByTestId('task-done-line')).toHaveTextContent(
      /^Decided \d\d:\d\d [A-Z]+: Chase the supplier \(B\)\. Task 82 answered B in Supply Chain Orchestrator\./,
    );
    expect(screen.getByTestId('task-elsewhere')).toHaveTextContent(
      'Answered elsewhere It was answered while this page was open; nothing was sent from here.',
    );
    expect(screen.queryAllByRole('button', { name: /^[ABC] · / })).toEqual([]);
  }, 60_000);

  it('says a task answered elsewhere is being recorded, never Done, while Contrast still records the decision', async () => {
    renderPage('#/tasks/82', { decisionMs: 60_000 });
    await screen.findByRole('radio', { name: 'B · Chase the supplier' }, { timeout: WAIT });
    const d = await getShortage(EPISODE);
    const issue = d.shortage.decisionIssue!;
    await decideShortage(
      EPISODE,
      {
        decisionIssueId: issue.decisionIssueId,
        evidenceRevision: issue.evidenceRevision,
        optionId: 'chase_supplier',
      },
      newAction(),
    );
    // The product closes the task at once; the shortage read after that says the decision is still being recorded.
    await waitFor(() => expect(screen.getByTestId('task-state')).toHaveTextContent('Being recorded'), {
      timeout: WAIT,
    });
    expect(screen.queryByTestId('task-done')).toBeNull();
  }, 60_000);

  it('opened once the task is answered, shows it done with no buttons and no word of elsewhere', async () => {
    renderPage('#/tasks/82', { startState: 'decided' });
    await screen.findByTestId('task-done', {}, { timeout: WAIT });
    expect(screen.getByTestId('task-done-line')).toHaveTextContent(
      /Task 82 answered A in Supply Chain Orchestrator\./,
    );
    expect(screen.queryByTestId('task-elsewhere')).toBeNull();
    expect(screen.queryByTestId('task-choices')).toBeNull();
  }, 60_000);

  it('drops a refused press, says why in the route’s words, and sends it again with the same key', async () => {
    const user = userEvent.setup();
    // The press sent again is recorded at once, so the form reads done once the shortage reads decided.
    renderPage('#/tasks/82', { decisionMs: 1 });
    const inner = globalThis.fetch;
    const keys: (string | null)[] = [];
    let busy = 1;
    vi.stubGlobal('fetch', (input: RequestInfo | URL, init?: RequestInit) => {
      const request = new Request(
        new URL(String(input instanceof Request ? input.url : input), 'http://localhost'),
        init,
      );
      if (request.method === 'POST' && request.url.endsWith('/decide')) {
        keys.push(request.headers.get('Idempotency-Key'));
        if (busy > 0) {
          busy -= 1;
          return Promise.resolve(
            new Response(
              JSON.stringify({
                code: 'workspace_busy',
                message: 'The workspace is busy with another change; try again.',
                correlationId: 'c-0',
                currentRevision: 1,
              }),
              { status: 409, headers: { 'Content-Type': 'application/json' } },
            ),
          );
        }
      }
      return inner(input, init);
    });
    await user.click(
      await screen.findByRole('radio', { name: 'C · Hold and review tomorrow' }, { timeout: WAIT }),
    );
    await user.click(screen.getByTestId('task-decide'));
    const refused = await screen.findByTestId('task-refused', {}, { timeout: WAIT });
    expect(refused).toHaveTextContent('The workspace is busy with another change; try again.');
    // The state before comes back: the choices are there again, and nothing is shown as being recorded.
    expect(screen.getByRole('radio', { name: 'A · Ask the dock' })).toBeEnabled();
    expect(screen.getByTestId('task-state')).toHaveTextContent('Waiting for a decision');
    await user.click(within(refused).getByRole('button', { name: 'Try again' }));
    await screen.findByTestId('task-done', {}, { timeout: WAIT });
    expect(keys).toHaveLength(2);
    expect(keys[1]).toBe(keys[0]);
  }, 60_000);

  it('says a refusal of a press made here in the shortage view too, when the reader has gone there first', async () => {
    const user = userEvent.setup();
    renderPage('#/tasks/82', { decisionMs: 60_000 });
    const inner = globalThis.fetch;
    const answer = gate();
    const refused = {
      code: 'workspace_busy',
      message: 'The workspace is busy with another change; try again.',
      correlationId: 'c-0',
      currentRevision: 1,
    };
    vi.stubGlobal('fetch', async (input: RequestInfo | URL, init?: RequestInit) => {
      const request = new Request(
        new URL(String(input instanceof Request ? input.url : input), 'http://localhost'),
        init,
      );
      if (!(request.method === 'POST' && request.url.endsWith('/decide'))) return inner(input, init);
      // The refusal comes only once the reader is on the shortage view.
      await answer.closed;
      return new Response(JSON.stringify(refused), {
        status: 409,
        headers: { 'Content-Type': 'application/json' },
      });
    });
    await user.click(await screen.findByRole('radio', { name: 'A · Ask the dock' }, { timeout: WAIT }));
    await user.click(screen.getByTestId('task-decide'));
    await user.click(screen.getByTestId('task-see-shortage'));
    const area = await screen.findByTestId('decision-area', {}, { timeout: WAIT });
    answer.open();
    // The state before comes back, with the route's own words for why.
    await waitFor(() => expect(within(area).getByRole('alert')).toHaveTextContent(refused.message), {
      timeout: WAIT,
    });
    expect(within(area).getByRole('radio', { name: /Ask the dock/ })).toBeEnabled();
  }, 60_000);

  it("says a task answered in the product's worklist with Approve ended the decision, with the way to try again", async () => {
    // The product's own worklist answered the task with Approve, which is not one of the issue's choices: the task reads
    // closed with that answer, and the decision failed.
    renderPage('#/tasks/82', { startState: 'failed', failureCause: 'worklist' });
    const inner = globalThis.fetch;
    const d = await getShortage(EPISODE);
    const issue = d.shortage.decisionIssue!;
    vi.stubGlobal('fetch', async (input: RequestInfo | URL, init?: RequestInit) => {
      const url = String(input instanceof Request ? input.url : input);
      if (!url.endsWith('/tasks/82')) return inner(input, init);
      const answer = await inner(url.replace(/82$/, '83'), init);
      const body = (await answer.json()) as { task: Record<string, unknown> };
      body.task = {
        ...body.task,
        taskId: '82',
        kind: 'shortage_decision',
        title: 'Candy canes short: 3 due now blocked',
        role: 'ContrastDecisions',
        state: 'Completed',
        open: false,
        answer: 'Approve',
        completedAt: '2026-12-11T16:20:00Z',
        belongsTo: {
          type: 'decision_issue',
          decisionIssueId: issue.decisionIssueId,
          episodeId: EPISODE,
          evidenceRevision: issue.evidenceRevision,
        },
        choices: [
          { letter: 'A', optionId: 'ask_dock', name: 'Ask the dock' },
          { letter: 'B', optionId: 'chase_supplier', name: 'Chase the supplier' },
          { letter: 'C', optionId: 'hold_review', name: 'Hold and review tomorrow' },
        ],
        readOnly: false,
      };
      return new Response(JSON.stringify(body), {
        status: 200,
        headers: { 'Content-Type': 'application/json' },
      });
    });
    const ended = await screen.findByTestId('task-ended', {}, { timeout: WAIT });
    expect(ended).toHaveTextContent(
      "The task was answered in Supply Chain Orchestrator's worklist. Decisions are made here: try again to open a new one.",
    );
    expect(within(ended).getByRole('link', { name: 'Try again in the shortage view' })).toHaveAttribute(
      'href',
      `#/shortages/${EPISODE}`,
    );
    expect(screen.getByTestId('task-state')).toHaveTextContent('Answered Approve');
    expect(screen.queryByTestId('task-choices')).toBeNull();
  }, 60_000);

  it('folds the task as the product holds it: its subject, its message word for word and its own actions', async () => {
    const user = userEvent.setup();
    renderPage('#/tasks/82', { worklist: '/csp/healthshare/sc/EnsPortal.WFWorklist.zen' });
    const fold = await screen.findByTestId('task-fold-button', {}, { timeout: WAIT });
    expect(fold).toHaveAttribute('aria-expanded', 'false');
    await user.click(fold);
    expect(fold).toHaveAttribute('aria-expanded', 'true');
    expect(screen.getByTestId('task-message')).toHaveTextContent(/^Decide on Contrast's page: /);
    expect(screen.getByTestId('task-message')).toHaveTextContent(/cid c-[0-9a-f]+$/);
    expect(screen.getByTestId('task-actions')).toHaveTextContent(
      "None: a decision task takes its issue's choices, sent through the product's issue workflow call.",
    );
    expect(screen.getByTestId('task-admin-list')).toHaveTextContent(
      /^The same task in the product's own list, /,
    );
    expect(screen.getByTestId('task-admin-link')).toHaveAttribute(
      'href',
      '/csp/healthshare/sc/EnsPortal.WFWorklist.zen',
    );
  }, 60_000);
});

describe("a damp spell's decision task", () => {
  it('draws Inspect and Dismiss by letter, decides with a card chosen and Decide through the alert’s own call, then done', async () => {
    const user = userEvent.setup();
    const { calls } = renderPage('#/tasks/83');
    const group = await screen.findByRole(
      'radiogroup',
      { name: 'Choose one card, then Decide: it answers task 83' },
      { timeout: WAIT },
    );
    expect(
      within(group)
        .getAllByRole('radio')
        .map((b) => b.getAttribute('aria-label')),
    ).toEqual(['A · Inspect', 'B · Dismiss']);
    expect(screen.getByTestId('task-decide-note')).toHaveTextContent(
      'This records your choice in Supply Chain Orchestrator. Contrast contacts nobody. A decision cannot be taken back.',
    );
    expect(screen.getByTestId('task-choice-A')).toHaveTextContent(
      "Sends one inspection task to Supply Chain Orchestrator's worklist.",
    );
    expect(screen.getByTestId('task-choice-B')).toHaveTextContent('Sends no task.');
    expect(screen.getByTestId('task-see-humidity')).toHaveAttribute('href', '#/humidity');
    await user.click(within(group).getByRole('radio', { name: 'B · Dismiss' }));
    await user.click(screen.getByRole('button', { name: 'Decide: dismiss' }));
    await screen.findByTestId('task-done', {}, { timeout: WAIT });
    expect(screen.getByTestId('task-done-line')).toHaveTextContent(
      /Task 83 answered B in Supply Chain Orchestrator\./,
    );
    const posts = calls.filter(
      (r) => r.method === 'POST' && /\/weather\/decisions\/[^/]+\/decide$/.test(r.url),
    );
    expect(posts).toHaveLength(1);
    expect(await posts[0].json()).toEqual({ optionId: 'dismiss' });
  }, 60_000);
});

describe("a damp spell's decision task this workspace may not make", () => {
  it("shows the humidity alert's own read-only sentence and no button", async () => {
    renderPage('#/tasks/83');
    const inner = globalThis.fetch;
    vi.stubGlobal('fetch', async (input: RequestInfo | URL, init?: RequestInit) => {
      const url = String(input instanceof Request ? input.url : input);
      const answer = await inner(input, init);
      if (!url.endsWith('/tasks/83')) return answer;
      const body = (await answer.json()) as { task: Record<string, unknown> };
      body.task = { ...body.task, readOnly: true };
      return new Response(JSON.stringify(body), {
        status: 200,
        headers: { 'Content-Type': 'application/json' },
      });
    });
    const sentence = await screen.findByTestId('task-read-only', {}, { timeout: WAIT });
    expect(sentence).toHaveTextContent(
      'Read only in this workspace: this decision is made in the base workspace.',
    );
    expect(screen.queryByTestId('task-choices')).toBeNull();
    expect(screen.queryAllByRole('button', { name: /^[AB] · / })).toEqual([]);
  }, 60_000);
});

describe('the decision task named in the shortage view', () => {
  it("links to the task in the workflow view, with the product's administrator list beside it", async () => {
    renderPage(`#/shortages/${EPISODE}`, { worklist: '/csp/healthshare/sc/EnsPortal.WFWorklist.zen' });
    const step = await screen.findByTestId('product-step-task', {}, { timeout: WAIT });
    await waitFor(() =>
      expect(within(step).getByRole('link', { name: 'Decision task 82' })).toHaveAttribute(
        'href',
        '#/tasks/82',
      ),
    );
    // The product's own list is in the product's record, one press away.
    await userEvent.setup().click(screen.getByTestId('product-record-open'));
    const admin = within(screen.getByTestId('product-place-task')).getByRole('link', {
      name: "Administrator's list (opens a new tab)",
    });
    expect(admin).toHaveAttribute('href', '/csp/healthshare/sc/EnsPortal.WFWorklist.zen');
    expect(admin).toHaveAttribute('target', '_blank');
    await userEvent.setup().click(within(step).getByRole('link', { name: 'Decision task 82' }));
    await screen.findByRole(
      'radiogroup',
      { name: 'Choose one card, then Decide: it answers task 82' },
      { timeout: WAIT },
    );
  }, 60_000);
});

describe('the decision task named in the humidity alert', () => {
  it('links the decision task the choice was saved on to the workflow view, in the same words', async () => {
    const user = userEvent.setup();
    renderPage('#/humidity');
    await user.click(await screen.findByRole('radio', { name: 'Inspect' }, { timeout: WAIT }));
    await user.click(screen.getByRole('button', { name: 'Decide: inspect' }));
    const link = await screen.findByTestId('humidity-decision-task', {}, { timeout: WAIT });
    expect(link).toHaveTextContent('decision task 83');
    expect(link).toHaveAttribute('href', '#/tasks/83');
    expect(screen.getByTestId('humidity-asked')).toHaveTextContent(
      "Saved on decision task 83, and an inspection task was sent to Supply Chain Orchestrator's worklist.",
    );
  }, 60_000);
});
