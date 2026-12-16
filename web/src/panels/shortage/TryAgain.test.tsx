import { QueryClientProvider } from '@tanstack/react-query';
import { screen, waitFor, within } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { afterEach, describe, expect, it, vi } from 'vitest';
import { createQueryClient } from '@/api/hooks';
import * as W from '@/api/words';
import type { MockOptions } from '@/devmock/api';
import { mockApi } from '@/devmock/testing';
import { axeViolations } from '@/test/a11y';
import { renderPage } from '@/test/app';
import { renderUi } from '@/test/render';
import { ShortagePanel } from './ShortagePanel';

const EPISODE = 'se-1-PART001-1';
const RETRY_PATH = `/contrast/api/v1/shortages/${EPISODE}/retry`;

afterEach(() => {
  vi.restoreAllMocks();
  vi.unstubAllGlobals();
});

/** The shortage view on the mock, started with its decision failed, on a clock the test moves. */
function failedView(options: MockOptions = {}) {
  const clock = { t: Date.parse('2026-12-11T14:00:00Z') };
  const mock = mockApi({ startState: 'failed', analysisMs: 1_000, now: () => clock.t, ...options });
  renderUi(
    <QueryClientProvider client={createQueryClient()}>
      <ShortagePanel episodeId={EPISODE} />
    </QueryClientProvider>,
  );
  const retries = () =>
    mock.calls.filter((r) => r.method === 'POST' && new URL(r.url).pathname === RETRY_PATH);
  return { ...mock, clock, retries };
}

describe('"Try again" on a failed analysis, in the shortage view', () => {
  it('says the analysis did not finish and no decision has been made, beside "Try again", with no Decide group', async () => {
    failedView();
    const failed = await screen.findByTestId('analysis-failed');
    expect(failed).toHaveTextContent(
      'The analysis did not finish in Supply Chain Orchestrator. No decision has been made.',
    );
    expect(within(failed).getByRole('button', { name: 'Try again' })).toBeEnabled();
    expect(screen.queryByRole('group', { name: W.DECIDE })).toBeNull();
    expect(screen.getByTestId('decision-area')).not.toHaveTextContent(/kept in Contrast/);
    expect(await axeViolations(document.body)).toEqual([]);
  }, 30_000);

  it('sends one keyed retry for a double click, goes back to analysing, then offers the decision', async () => {
    const { clock, retries } = failedView();
    const user = userEvent.setup();
    await user.dblClick(await screen.findByTestId(`try-again-${EPISODE}`));
    await waitFor(() => expect(retries()).toHaveLength(1));
    const sent = retries()[0];
    expect(sent.headers.get('Idempotency-Key')).toMatch(/^[0-9a-f-]{36}$/);
    expect(await sent.json()).toEqual({ decisionIssueId: 'di-1-PART001-1-r1', evidenceRevision: 1 });
    // The product raises and analyses the issue again: the view says so while it does.
    expect(await screen.findByText(W.RAISING_IN_PRODUCT)).toBeInTheDocument();
    expect(screen.queryByTestId('analysis-failed')).toBeNull();
    clock.t += 2_500;
    expect(await screen.findByRole('group', { name: W.DECIDE }, { timeout: 10_000 })).toBeInTheDocument();
    expect(retries()).toHaveLength(1);
  }, 30_000);

  it('shows a new failure with the sentence of what failed, and offers "Try again" again', async () => {
    const { clock } = failedView({ retry: 'fails' });
    const user = userEvent.setup();
    await user.click(await screen.findByTestId(`try-again-${EPISODE}`));
    expect(await screen.findByText(W.RAISING_IN_PRODUCT)).toBeInTheDocument();
    clock.t += 1_500;
    expect(
      await screen.findByTestId(`try-again-error-${EPISODE}`, {}, { timeout: 10_000 }),
    ).toHaveTextContent("Supply Chain Orchestrator's analysis did not finish in time; try again.");
    expect(screen.getByTestId('analysis-failed')).toHaveTextContent(W.ANALYSIS_DID_NOT_FINISH);
    expect(screen.getByTestId(`try-again-${EPISODE}`)).toBeEnabled();
  }, 30_000);

  it("shows a refusal in the product route's words and changes nothing", async () => {
    failedView({ retry: 'refused' });
    const user = userEvent.setup();
    await user.click(await screen.findByTestId(`try-again-${EPISODE}`));
    expect(await screen.findByTestId(`try-again-error-${EPISODE}`)).toHaveTextContent(
      'Supply Chain Orchestrator did not answer when its issue was read, so nothing was tried again. Try again in a moment.',
    );
    expect(screen.getByTestId('analysis-failed')).toHaveTextContent(W.ANALYSIS_DID_NOT_FINISH);
    await waitFor(() => expect(screen.getByTestId(`try-again-${EPISODE}`)).toBeEnabled());
  }, 30_000);

  it('says "Try again" is not available where the installation answers its address 404, and the button goes', async () => {
    const { retries } = failedView({ retry: 'missing' });
    const user = userEvent.setup();
    await user.click(await screen.findByTestId(`try-again-${EPISODE}`));
    expect(await screen.findByTestId(`retry-missing-${EPISODE}`)).toHaveTextContent(
      'Try again is not available on this installation yet.',
    );
    expect(screen.queryByTestId(`try-again-${EPISODE}`)).toBeNull();
    expect(screen.getByTestId('analysis-failed')).toHaveTextContent(W.ANALYSIS_DID_NOT_FINISH);
    expect(retries()).toHaveLength(1);
  }, 30_000);
});

/**
 * Puts a stand-in in front of the mock for the first "Try again": its answer is lost on the way back. `arrive` says
 * whether the request reached the installation first; `then` runs after it did, before the loss.
 */
function loseFirstRetry(arrive: boolean, then: () => void = () => {}) {
  const inner = globalThis.fetch;
  const keys: (string | null)[] = [];
  let lose = true;
  vi.stubGlobal('fetch', async (input: RequestInfo | URL, init?: RequestInit) => {
    const request = new Request(
      new URL(String(input instanceof Request ? input.url : input), 'http://localhost'),
      init,
    );
    if (request.method !== 'POST' || new URL(request.url).pathname !== RETRY_PATH) return inner(input, init);
    keys.push(request.headers.get('Idempotency-Key'));
    if (!lose) return inner(input, init);
    lose = false;
    if (arrive) {
      await inner(input, init);
      then();
    }
    throw new TypeError('The answer did not arrive.');
  });
  return keys;
}

describe('"Try again" whose answer was lost', () => {
  it('says the decision still reads failed, and sends the next press with the same key', async () => {
    const { retries } = failedView();
    const keys = loseFirstRetry(false);
    const user = userEvent.setup();
    await user.click(await screen.findByTestId(`try-again-${EPISODE}`));
    // The press moves the issue on, so the button leaves the page; it is drawn anew once the issue reads failed again.
    expect(
      await screen.findByTestId(`try-again-error-${EPISODE}`, {}, { timeout: 10_000 }),
    ).toHaveTextContent(W.LOST_RETRY.notDone);
    expect(keys).toHaveLength(1);
    await user.click(screen.getByTestId(`try-again-${EPISODE}`));
    await waitFor(() => expect(keys).toHaveLength(2));
    expect(keys[1]).toBe(keys[0]);
    // The installation hears the press once: the first never reached it.
    await waitFor(() => expect(retries()).toHaveLength(1));
    expect(retries()[0].headers.get('Idempotency-Key')).toBe(keys[0]);
  }, 30_000);

  it('never says nothing was tried when the retry reached the installation and failed again before the read', async () => {
    const { clock } = failedView({ retry: 'fails' });
    const keys = loseFirstRetry(true, () => {
      clock.t += 2_500;
    });
    const user = userEvent.setup();
    await user.click(await screen.findByTestId(`try-again-${EPISODE}`));
    const line = await screen.findByTestId(`try-again-error-${EPISODE}`, {}, { timeout: 10_000 });
    expect(line).toHaveTextContent(W.LOST_RETRY.notDone);
    expect(line).not.toHaveTextContent(/nothing was tried/);
    expect(screen.getByTestId('analysis-failed')).toHaveTextContent(W.ANALYSIS_DID_NOT_FINISH);
    await user.click(screen.getByTestId(`try-again-${EPISODE}`));
    await waitFor(() => expect(keys).toHaveLength(2));
    expect(keys[1]).toBe(keys[0]);
  }, 30_000);
});

describe('"Try again" on a failed analysis, on the board', () => {
  it('says a kept choice is not confirmed yet, with "Try again" beside it', async () => {
    renderPage('#/', { startState: 'failed', failedWithChoice: true });
    const line = await screen.findByTestId(`shortage-line-${EPISODE}`, {}, { timeout: 15_000 });
    expect(line).toHaveTextContent(
      /^Candy canes short: 3 orders due now blocked\. Not confirmed yet: your decision is kept\.$/,
    );
    expect(await screen.findByTestId(`try-again-${EPISODE}`)).toHaveTextContent('Try again');
  }, 30_000);

  it("ends the shortage's line with the same sentence and button, and the line moves on after a retry", async () => {
    const clock = { t: Date.now() };
    renderPage('#/', { startState: 'failed', analysisMs: 1_000, now: () => clock.t });
    const line = await screen.findByTestId(`shortage-line-${EPISODE}`, {}, { timeout: 15_000 });
    expect(line).toHaveTextContent(
      /^Candy canes short: 3 orders due now blocked\. The analysis did not finish\.$/,
    );
    const button = screen.getByTestId(`try-again-${EPISODE}`);
    expect(button).toHaveTextContent('Try again');
    // The button is not part of the line that describes "See the shortage".
    expect(line).not.toContainElement(button);
    const user = userEvent.setup();
    await user.click(button);
    await waitFor(() => expect(line).toHaveTextContent(W.BOARD_RAISING), { timeout: 10_000 });
    clock.t += 2_500;
    // Once analysed, the line opens on the action the rules put first where it said "Decision needed.", read again from
    // the shortage's answer, which was read while the analysis had failed.
    await waitFor(
      () =>
        expect(screen.getByTestId(`shortage-line-${EPISODE}`)).toHaveTextContent(
          /^Ask the dock about today's [\d,]+ packs of candy canes\. They clear all 3 orders due now\.$/,
        ),
      { timeout: 15_000 },
    );
    expect(screen.queryByTestId(`try-again-${EPISODE}`)).toBeNull();
  }, 60_000);
});
