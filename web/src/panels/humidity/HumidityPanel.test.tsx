import { act, cleanup, screen, waitFor, within } from '@testing-library/react';
import { readFileSync } from 'node:fs';
import { join } from 'node:path';
import userEvent from '@testing-library/user-event';
import { useState } from 'react';
import { afterEach, describe, expect, it, vi } from 'vitest';
import { ApiError, decideHumidity, getWeatherStatus, retryHumidity } from '@/api/client';
import { actionTime } from '@/api/format';
import * as W from '@/api/words';
import { axeViolations } from '@/test/a11y';
import { stateSentence } from './DecideArea';
import {
  DECISION_ISSUE_ID,
  EXPECTED_EPISODE,
  FILE,
  READINGS,
  TIME_ZONE,
  awaitingDecision,
  live,
  noReadings,
  replay,
} from './fixture';
import { fakeWeather, mockRoutes, renderWithPage } from './harness';
import { connectHumidity, weatherPollMs, READ_AGAIN_MS } from './hooks';
import { HumidityPanel } from './HumidityPanel';
import { chartLabel } from './ReadingsChart';
import type { WeatherStatusEnvelope } from './status';
import * as H from './words';

afterEach(() => {
  vi.unstubAllGlobals();
  connectHumidity(null);
});

/** The panel on the mock's workspace (a local install's base unless said) with the weather route answering `status`. */
async function openPanel(status: WeatherStatusEnvelope = replay(), workspace: 'base' | 'visitor' = 'base') {
  mockRoutes({ workspace, workspaceHumidity: status });
  const weather = fakeWeather(status);
  const view = renderWithPage(<HumidityPanel />);
  await screen.findByTestId('humidity-place');
  return { ...view, weather };
}

const text = (id: string) => screen.getByTestId(id).textContent;
/** One press on a card chooses it; the Decide button under the cards, which then names it, decides. */
async function decideOn(name: 'Inspect' | 'Dismiss') {
  await userEvent.click(within(screen.getByTestId('humidity-options')).getByRole('radio', { name }));
  await userEvent.click(
    within(screen.getByRole('group', { name: 'Decide' })).getByRole('button', {
      name: H.decideAs(name),
    }),
  );
}
const refusal = (status: number, code: string, message: string) =>
  new ApiError({ status, code, message, correlationId: 'c-1', details: null, retryAfter: null });

describe('the panel on the replay (F1), each fact from the answer', () => {
  it('names the place, the spell and how it was raised', async () => {
    await openPanel();
    expect(screen.getByRole('dialog', { name: 'Humidity alerts' })).toHaveAttribute(
      'data-kit-tour',
      'humidity-panel',
    );
    await waitFor(() =>
      expect(screen.getByRole('heading', { level: 2, name: 'Humidity alerts' })).toHaveFocus(),
    );
    expect(screen.getByText('Evidence · damp spell')).toBeInTheDocument();
    expect(screen.getByRole('heading', { level: 3, name: /^Damp spell at / })).toBe(
      screen.getByTestId('humidity-place'),
    );
    expect(text('humidity-place')).toBe('Damp spell at CrunchCo Distribution Center, Harrisburg PA');
    expect(text('humidity-spell-state')).toBe('Still above at the last reading');
    expect(text('humidity-raised-by')).toBe('Raised by the damp-spell KPI for the warehouse. ');
    expect(screen.getByTestId('humidity-state')).toHaveAttribute('role', 'status');
    expect(text('humidity-state')).toBe('Awaiting a decision.');
    expect(text('humidity-label')).toBe(
      'Replay of recorded humidity (13 to 15 Nov 2026), shown as 9 to 11 Dec',
    );
  });

  it('gives the hours, the peak and the start in warehouse time', async () => {
    await openPanel();
    const hours = screen.getByRole('group', { name: 'Hours' });
    expect(hours).toHaveTextContent(`${EXPECTED_EPISODE.hours} hours`);
    expect(hours).toHaveTextContent('11 hoursat or above 80% outdoor humidity (the alert needs 3 in a row)');
    expect(screen.getByRole('group', { name: 'Peak humidity' })).toHaveTextContent(
      '86%peak, at 06:00 Fri 11 Dec',
    );
    expect(screen.getByRole('group', { name: 'Started' })).toHaveTextContent(
      '22:00 Thustart of the spell; last reading 08:00 Fri 11 Dec, warehouse time (EST)',
    );
  });

  it("says the recording was read from the package's own copy when no feed was read", async () => {
    const shown = replay();
    await openPanel(replay({ sourceFacts: { ...shown.sourceFacts!, readFrom: null } }));
    expect(text('humidity-source')).toBe(
      "Source: Open-Meteo archive API. Hourly estimates of outdoor humidity near the warehouse, not measurements at the building. Fetched Fri 27 Nov 2026. Read from the package's own copy of the recording.",
    );
    // No feed was read over HTTP, so the feed's sentence is not drawn.
    expect(screen.queryByTestId('humidity-feed')).toBeNull();
  });

  it("says nothing of the package's copy on the live source before its first reading is fetched", async () => {
    const shown = live();
    await openPanel(live({ sourceFacts: { ...shown.sourceFacts!, readFrom: null, readAt: null } }));
    expect(text('humidity-source')).toBe(
      'Source: Open-Meteo forecast API. Hourly estimates of outdoor humidity near the warehouse, not measurements at the building.',
    );
  });

  it('names the source in the confirmed words, then checks the replay against its file', async () => {
    await openPanel();
    expect(text('humidity-source')).toBe(
      'Source: Open-Meteo archive API. Hourly estimates of outdoor humidity near the warehouse, not measurements at the building. Fetched Fri 27 Nov 2026.',
    );
    expect(text('humidity-expected')).toBe(
      'The recorded weather is meant to raise one inspection decision; this workspace has one.',
    );
    // Under the source, how the readings come in and what a read that fails does.
    expect(text('humidity-feed')).toBe(
      "The readings come in through an Interoperability business service that Contrast adds to Supply Chain Orchestrator's production: it reads the weather feed over HTTP and stores each hour's reading. A read that fails stores nothing, and the next one tries again.",
    );
    expect(screen.getByTestId('humidity-not-damage')).toHaveAttribute('role', 'note');
    expect(text('humidity-not-damage')).toBe(
      'This shows possible exposure, not damage. It never changes stock.',
    );
    expect(text('humidity-version-note')).toBe(
      'One inspection task is recorded per damp spell; findings and follow-up are not.',
    );
  });

  it('counts in words what the replay expected and found', async () => {
    await openPanel(replay({ humidityDecision: null }));
    expect(text('humidity-expected')).toBe(
      'The recorded weather is meant to raise one inspection decision; this workspace has none.',
    );
    expect(text('humidity-state')).toBe('No inspection decision for this spell in this workspace.');
    expect(H.replayExpected(2, 1)).toBe(
      'The recorded weather is meant to raise two inspection decisions; this workspace has one.',
    );
    expect(H.replayExpected(4, 0)).toBe(
      'The recorded weather is meant to raise 4 inspection decisions; this workspace has none.',
    );
  });

  it('has no axe violation, with the table open', async () => {
    await openPanel();
    await userEvent.click(screen.getByTestId('humidity-readings-toggle'));
    expect(await axeViolations(document.body)).toEqual([]);
  });

  it('has no axe violation with a card chosen as the decision', async () => {
    await openPanel();
    await userEvent.click(screen.getByTestId('humidity-option-inspect'));
    expect(screen.getByRole('radio', { name: 'Inspect' })).toBeChecked();
    expect(await axeViolations(document.body)).toEqual([]);
  });
});

describe('the chart of the readings', () => {
  it('draws every reading, the threshold line and the spell, named in words', async () => {
    await openPanel();
    const chart = screen.getByRole('img', { name: chartLabel(replay(), TIME_ZONE) });
    expect(chart.getAttribute('aria-label')).toBe(
      'Hourly outdoor humidity, 48 readings from 09:00 EST Wed to 08:00 EST Fri, warehouse time; 11 hours at or above 80%, peak 86%.',
    );
    expect(chart.querySelectorAll('rect.hum-bar')).toHaveLength(FILE.readings.length);
    expect(screen.getByTestId('humidity-threshold-line')).toBeInTheDocument();
    expect(chart).toHaveTextContent('80%');
    expect(chart).toHaveTextContent('peak 86%');
  });

  it("shades exactly the spell's hours, each at or above the threshold", async () => {
    await openPanel();
    const shaded = screen.getByTestId('humidity-spell').querySelectorAll('rect.hum-bar-spell');
    expect(shaded).toHaveLength(EXPECTED_EPISODE.hours);
    const hours = [...shaded].map((r) => r.getAttribute('data-hour'));
    expect(hours[0]).toBe(EXPECTED_EPISODE.firstHourAt);
    expect(hours[hours.length - 1]).toBe(EXPECTED_EPISODE.lastHourAt);
    for (const hour of hours) {
      const reading = READINGS.find((r) => r.observedAt === hour)!;
      expect(reading.relativeHumidity).toBeGreaterThanOrEqual(
        FILE.expected.with.CONTRAST_HUMIDITY_THRESHOLD_PCT!,
      );
    }
    // No bar outside the spell is shaded.
    const plain = screen.getByTestId('humidity-chart').querySelectorAll('rect.hum-bar:not(.hum-bar-spell)');
    expect(plain).toHaveLength(FILE.readings.length - EXPECTED_EPISODE.hours);
  });

  it('opens the readings as a table, every hour with its humidity', async () => {
    await openPanel();
    const toggle = screen.getByRole('button', { name: 'Show the readings as a table' });
    expect(toggle).toHaveAttribute('aria-expanded', 'false');
    await userEvent.click(toggle);
    expect(toggle).toHaveAttribute('aria-expanded', 'true');
    expect(toggle).toHaveTextContent('Hide the table');
    const table = screen.getByRole('table', { name: 'Hourly outdoor humidity' });
    const rows = within(table).getAllByRole('row');
    expect(rows).toHaveLength(FILE.readings.length + 1);
    expect(
      within(rows[0])
        .getAllByRole('columnheader')
        .map((c) => c.textContent),
    ).toEqual(['Time', 'Humidity']);
    expect(rows[1]).toHaveTextContent(`09:00 Wed 9 Dec${READINGS[0].relativeHumidity}%`);
    expect(rows[rows.length - 1]).toHaveTextContent('08:00 Fri 11 Dec80%');
  });
});

describe('the inspection decision', () => {
  it('lists both options with what each means and does, as the two cards to choose from', async () => {
    await openPanel();
    expect(within(screen.getByTestId('humidity-options')).getAllByRole('radio')).toHaveLength(2);
    expect(screen.getByRole('radiogroup', { name: 'Options' })).toBe(screen.getByTestId('humidity-options'));
    expect(text('humidity-option-inspect')).toBe(
      "InspectAsk for an inspection of the stock at CrunchCo Distribution Center.Sends one inspection task to Supply Chain Orchestrator's worklist.",
    );
    expect(text('humidity-option-dismiss')).toBe('DismissChoose not to inspect.Sends no task.');
  });

  it('sends Inspect with a new key and the typed comment, then shows the inspection requested', async () => {
    const { weather } = await openPanel();
    await userEvent.type(screen.getByRole('textbox', { name: 'Comment (optional)' }), 'Check the lots.');
    const decidedAt = '2026-12-11T14:40:00Z';
    weather.set(
      replay({
        humidityDecision: awaitingDecision({
          state: 'decided',
          chosen: { optionId: 'inspect', comment: 'Check the lots.', decidedAt, choiceSource: 'panel' },
        }),
      }),
    );
    await decideOn('Inspect');
    expect(weather.decideHumidity).toHaveBeenCalledTimes(1);
    const [id, request, action] = weather.decideHumidity.mock.calls[0];
    expect(id).toBe(DECISION_ISSUE_ID);
    expect(request).toEqual({ optionId: 'inspect', comment: 'Check the lots.' });
    expect(action.idempotencyKey).toMatch(/^[0-9a-f-]{36}$/);
    // What was asked, when, and the task it was saved on, as the shortage names its decision task.
    await waitFor(() =>
      expect(text('humidity-asked')).toBe(
        `Asked ${actionTime(decidedAt, TIME_ZONE)}: inspect the stock at CrunchCo Distribution Center. ` +
          "Saved on decision task 83, and an inspection task was sent to Supply Chain Orchestrator's worklist.",
      ),
    );
    expect(text('humidity-asked')).toContain('09:40');
    expect(screen.queryByTestId('humidity-decide')).toBeNull();
    // The line stands where the buttons were, so the confirmation is where the press was, and it is said once: the
    // state line above leaves it to that line.
    expect(screen.queryByTestId('humidity-state')).toBeNull();
    expect(screen.getByTestId('humidity-panel').textContent?.match(/Asked \d\d:\d\d/g)).toHaveLength(1);
    expect(within(screen.getByTestId('humidity-asked')).getByRole('status')).toBeInTheDocument();
  });

  it('says the inspection task was sent without a number when the answer names no decision task', async () => {
    const { weather } = await openPanel();
    const decidedAt = '2026-12-11T14:40:00Z';
    weather.set(
      replay({
        humidityDecision: awaitingDecision({
          state: 'decided',
          workflowTaskId: null,
          chosen: { optionId: 'inspect', comment: null, decidedAt, choiceSource: 'panel' },
        }),
      }),
    );
    await decideOn('Inspect');
    await waitFor(() =>
      expect(text('humidity-asked')).toBe(
        `Asked ${actionTime(decidedAt, TIME_ZONE)}: inspect the stock at CrunchCo Distribution Center. ` +
          "An inspection task was sent to Supply Chain Orchestrator's worklist.",
      ),
    );
    expect(text('humidity-asked')).not.toContain('decision task');
    expect(screen.queryByTestId('humidity-state')).toBeNull();
  });

  it('sends Dismiss with no comment when none is typed, then says no inspection is needed', async () => {
    const { weather } = await openPanel();
    weather.set(
      replay({
        humidityDecision: awaitingDecision({
          state: 'decided',
          chosen: {
            optionId: 'dismiss',
            comment: null,
            decidedAt: '2026-12-11T14:40:00Z',
            choiceSource: 'panel',
          },
        }),
      }),
    );
    await decideOn('Dismiss');
    expect(weather.decideHumidity.mock.calls[0][1]).toEqual({ optionId: 'dismiss' });
    await waitFor(() => expect(text('humidity-state')).toBe('No inspection needed.'));
  });

  it.each([
    [409, 'already_decided', 'This decision was already made.'],
    [409, 'generation_ended', 'This workspace was reset; the decision belongs to its earlier generation.'],
    [
      403,
      'read_only',
      'Read only on the demo: this decision belongs to the installation, not to your demo session.',
    ],
    [503, 'production_stopped', 'The production is stopped. Start it, then decide again.'],
  ])('shows a %i %s refusal in its own words and reads the status again', async (status, code, message) => {
    const { weather } = await openPanel();
    weather.refuse(refusal(status, code, message));
    const reads = weather.getWeatherStatus.mock.calls.length;
    await decideOn('Inspect');
    const alert = await screen.findByRole('alert');
    expect(alert).toHaveAttribute('data-testid', 'humidity-error');
    expect(alert).toHaveTextContent(message);
    await waitFor(() => expect(weather.getWeatherStatus.mock.calls.length).toBeGreaterThan(reads));
    // The cards and the button stay for another try, the card chosen still chosen.
    expect(screen.getByRole('button', { name: 'Decide: inspect' })).toBeEnabled();
    expect(screen.getByRole('radio', { name: 'Dismiss' })).toBeEnabled();
    expect(screen.getByRole('radio', { name: 'Inspect' })).toBeChecked();
  });

  it('says so in plain words when nothing answers the decision', async () => {
    const { weather } = await openPanel();
    weather.refuse(new TypeError('Failed to fetch'));
    await decideOn('Dismiss');
    expect(await screen.findByTestId('humidity-error')).toHaveTextContent(W.NO_ANSWER);
  });

  it('keeps the comment to 500 characters', async () => {
    await openPanel();
    const box = screen.getByRole('textbox', { name: 'Comment (optional)' });
    expect(box).toHaveAttribute('maxlength', String(H.COMMENT_MAX));
  });

  it('is read only on the demo: no buttons, and the sentence that says why', async () => {
    const readOnly = replay({ humidityDecision: awaitingDecision({ readOnly: true }) });
    await openPanel(readOnly, 'visitor');
    await waitFor(() =>
      expect(text('humidity-read-only')).toBe(
        'Read only on the demo: this decision belongs to the installation, not to your demo session.',
      ),
    );
    expect(screen.queryByTestId('humidity-decide')).toBeNull();
    expect(screen.queryByRole('button', { name: 'Inspect' })).toBeNull();
    expect(screen.queryByRole('textbox')).toBeNull();
    expect(screen.getByTestId('humidity-options')).toBeInTheDocument();
    // The sentence comes before the cards, so it is read before anyone tries to press one.
    expect(
      screen
        .getByTestId('humidity-read-only')
        .compareDocumentPosition(screen.getByTestId('humidity-options')) & Node.DOCUMENT_POSITION_FOLLOWING,
    ).toBeTruthy();
    // The cards are a list to read: none can be chosen.
    expect(screen.queryByRole('radio')).toBeNull();
    expect(within(screen.getByTestId('humidity-options')).getAllByRole('listitem')).toHaveLength(2);
  });

  it('draws the buttons only while the decision waits', async () => {
    await openPanel(replay({ humidityDecision: awaitingDecision({ state: 'analysing' }) }));
    expect(text('humidity-state')).toBe('Analysing in Supply Chain Orchestrator.');
    expect(screen.queryByTestId('humidity-decide')).toBeNull();
    expect(screen.queryByRole('radio')).toBeNull();
  });

  it('decides nothing on a press on a card: the card is chosen, and the one button under the cards names it', async () => {
    const { weather } = await openPanel();
    const decide = within(screen.getByRole('group', { name: 'Decide' }));
    // Before a choice: one Decide button, off, with what to do beside it, and what the press records and that it is final.
    expect(decide.getAllByRole('button')).toHaveLength(1);
    expect(decide.getByRole('button', { name: 'Decide' })).toBeDisabled();
    expect(text('humidity-decide-hint')).toBe('Choose an option above.');
    expect(text('humidity-decide-note')).toBe(
      'This records your choice in Supply Chain Orchestrator. A decision cannot be taken back. This is practice: Reset this workspace puts everything back.',
    );
    await userEvent.click(screen.getByTestId('humidity-option-inspect'));
    expect(weather.decideHumidity).not.toHaveBeenCalled();
    expect(screen.getByRole('radio', { name: 'Inspect' })).toBeChecked();
    expect(screen.getByTestId('humidity-option-inspect')).toHaveClass('hum-option-chosen');
    expect(decide.getByRole('button', { name: 'Decide: inspect' })).toBeEnabled();
    expect(screen.queryByTestId('humidity-decide-hint')).toBeNull();
    // Another press chooses the other card, and the button follows; still nothing is sent.
    await userEvent.click(screen.getByTestId('humidity-option-dismiss'));
    expect(screen.getByRole('radio', { name: 'Dismiss' })).toBeChecked();
    expect(screen.getByRole('radio', { name: 'Inspect' })).not.toBeChecked();
    expect(decide.getByRole('button', { name: 'Decide: dismiss' })).toBeEnabled();
    expect(weather.decideHumidity).not.toHaveBeenCalled();
    // Each card's name is the radio's name, and what it means and does is its description.
    expect(screen.getByRole('radio', { name: 'Inspect' })).toHaveAccessibleDescription(
      "Ask for an inspection of the stock at CrunchCo Distribution Center. Sends one inspection task to Supply Chain Orchestrator's worklist.",
    );
    expect(screen.getByRole('radio', { name: 'Dismiss' })).toHaveAccessibleDescription(
      'Choose not to inspect. Sends no task.',
    );
  });

  it('offers no card and no Decide button while the choice is being sent', async () => {
    const { weather } = await openPanel();
    // The answer never comes while the test looks.
    weather.decideHumidity.mockImplementationOnce(() => new Promise<never>(() => {}));
    await userEvent.click(screen.getByRole('radio', { name: 'Dismiss' }));
    await userEvent.click(screen.getByRole('button', { name: 'Decide: dismiss' }));
    expect(weather.decideHumidity).toHaveBeenCalledTimes(1);
    const open = (e: HTMLElement) => !e.hasAttribute('disabled');
    expect(screen.queryAllByRole('radio').filter(open)).toEqual([]);
    expect(screen.queryAllByRole('button', { name: /^Decide/ }).filter(open)).toEqual([]);
  });
});

describe('every state in words', () => {
  const d = awaitingDecision;
  const at = '2026-12-11T14:40:00Z';
  it.each([
    // While the issue is raised the panel says the board's own word for it.
    [d({ state: 'raising' }), 'Checking.'],
    [d({ state: 'analysing' }), 'Analysing in Supply Chain Orchestrator.'],
    [d({ state: 'awaiting_decision' }), 'Awaiting a decision.'],
    [d({ state: 'deciding' }), 'Saving the decision in Supply Chain Orchestrator.'],
    [d({ state: 'cancelled' }), 'This alert was withdrawn when Contrast was reset.'],
    [
      d({ state: 'failed' }),
      'The analysis did not finish in Supply Chain Orchestrator. No decision has been made.',
    ],
    [
      d({
        state: 'deciding',
        chosen: { optionId: 'inspect', comment: null, decidedAt: at, choiceSource: 'panel' },
      }),
      'Asked 09:40 EST: inspect the stock at the warehouse. Saving the decision in Supply Chain Orchestrator.',
    ],
    [
      d({
        state: 'decided',
        chosen: { optionId: 'inspect', comment: null, decidedAt: at, choiceSource: 'product_worklist' },
      }),
      "Inspection requested at 09:40 EST. An inspection task was sent to Supply Chain Orchestrator's worklist. Decided in Supply Chain Orchestrator's worklist.",
    ],
    [
      d({
        state: 'failed',
        chosen: { optionId: 'inspect', comment: null, decidedAt: at, choiceSource: 'panel' },
      }),
      W.PRODUCT_DID_NOT_ANSWER,
    ],
    [
      d({
        state: 'decided',
        chosen: { optionId: 'dismiss', comment: null, decidedAt: at, choiceSource: 'product_worklist' },
      }),
      "No inspection needed. Decided in Supply Chain Orchestrator's worklist.",
    ],
  ])('%#: %s', (decision, words) => {
    expect(stateSentence(decision, TIME_ZONE)).toBe(words);
  });

  it('says the issue was created through the API on that route', async () => {
    await openPanel(replay({ humidityDecision: awaitingDecision({ route: 'api' }) }));
    expect(text('humidity-raised-by')).toBe(
      'Contrast created this issue in Supply Chain Orchestrator, for the warehouse. ',
    );
  });

  it('says when the spell ended', async () => {
    const e = replay().episode!;
    await openPanel(live({ episode: { ...e, state: 'ended', endedAt: '2026-12-11T12:00:00Z' } }));
    expect(text('humidity-spell-state')).toBe('Ended at 07:00 Fri');
    expect(text('humidity-label')).toBe(
      'Live readings for CrunchCo Distribution Center, hourly; last reading 08:00 Fri 11 Dec.',
    );
    expect(screen.queryByTestId('humidity-expected')).toBeNull();
  });

  it('says there is no spell, and shows the readings still', async () => {
    await openPanel(replay({ episode: null, humidityDecision: null }));
    expect(text('humidity-no-spell')).toBe('No damp spell in these readings.');
    expect(text('humidity-place')).toBe('CrunchCo Distribution Center, Harrisburg PA');
    expect(screen.getByTestId('humidity-chart').getAttribute('aria-label')).toMatch(/; no damp spell\.$/);
    expect(screen.queryByTestId('humidity-options')).toBeNull();
  });

  it('says no readings are stored when there are none', async () => {
    await openPanel(noReadings('off'));
    expect(screen.getByRole('img', { name: H.CHART_NO_READINGS })).toBeInTheDocument();
    expect(screen.queryByTestId('humidity-readings-toggle')).toBeNull();
    expect(screen.queryByTestId('humidity-source')).toBeNull();
    expect(screen.queryByTestId('humidity-feed')).toBeNull();
  });

  it('leaves the city out when the answer has none', async () => {
    const location = { ...replay().location!, city: null, state: null };
    await openPanel(replay({ location }));
    expect(text('humidity-place')).toBe('Damp spell at CrunchCo Distribution Center');
  });

  it('shows it is loading, then that nothing answered, with Try again', async () => {
    mockRoutes({ workspaceHumidity: replay() });
    const weather = fakeWeather(replay());
    let fail = true;
    weather.getWeatherStatus.mockImplementation(async () => {
      if (fail) throw refusal(500, 'internal', 'The server could not answer.');
      return replay();
    });
    renderWithPage(<HumidityPanel />);
    expect(screen.getByTestId('humidity-loading')).toHaveTextContent('Loading the humidity readings');
    const alert = await screen.findByTestId('humidity-no-answer', {}, { timeout: 15_000 });
    expect(alert).toHaveTextContent('The server could not answer.');
    fail = false;
    await userEvent.click(within(alert).getByRole('button', { name: W.TRY_AGAIN }));
    expect(await screen.findByTestId('humidity-place')).toBeInTheDocument();
  }, 20_000);
});

describe('reading again', () => {
  it('reads every 600 seconds, and every second while Supply Chain Orchestrator works', () => {
    expect(weatherPollMs(replay())).toBe(READ_AGAIN_MS);
    expect(READ_AGAIN_MS).toBe(600_000);
    expect(weatherPollMs(replay({ humidityDecision: awaitingDecision({ state: 'deciding' }) }))).toBe(1000);
    expect(weatherPollMs(undefined)).toBe(READ_AGAIN_MS);
  });

  // Only the intervals are faked: the mock's answers and the page's own timers run as they do on the page.
  const intervalsOnly = () => vi.useFakeTimers({ toFake: ['setInterval', 'clearInterval'] });
  const advance = (ms: number) => act(async () => void (await vi.advanceTimersByTimeAsync(ms)));

  it('reads the status again every second while Supply Chain Orchestrator works, then every 600 seconds', async () => {
    intervalsOnly();
    try {
      const deciding = replay({ humidityDecision: awaitingDecision({ state: 'deciding' }) });
      mockRoutes({ workspaceHumidity: deciding });
      const weather = fakeWeather(deciding);
      renderWithPage(<HumidityPanel />);
      await vi.waitFor(() => expect(screen.getByTestId('humidity-place')).toBeInTheDocument());
      const reads = () => weather.getWeatherStatus.mock.calls.length;
      const first = reads();
      expect(first).toBeGreaterThan(0);
      await advance(1000);
      await vi.waitFor(() => expect(reads()).toBe(first + 1));
      weather.set(replay());
      await advance(1000);
      await vi.waitFor(() => expect(reads()).toBe(first + 2));
      await vi.waitFor(() => expect(text('humidity-state')).toBe('Awaiting a decision.'));
      await advance(READ_AGAIN_MS - 1000);
      expect(reads(), 'no read before 600 seconds once it has decided').toBe(first + 2);
      await advance(1000);
      await vi.waitFor(() => expect(reads()).toBe(first + 3));
    } finally {
      vi.useRealTimers();
    }
  });

  it('keeps the facts last read when a read again fails, with the line that says so and Read again above them', async () => {
    intervalsOnly();
    try {
      mockRoutes({ workspaceHumidity: replay() });
      const weather = fakeWeather(replay());
      renderWithPage(<HumidityPanel />);
      await vi.waitFor(() => expect(screen.getByTestId('humidity-place')).toBeInTheDocument());
      expect(screen.queryByTestId('humidity-not-read-again')).toBeNull();
      weather.getWeatherStatus.mockRejectedValue(new Error('no answer'));
      await advance(READ_AGAIN_MS);
      // A panel that holds an answer says it could not be read again, never the error of a page that has read nothing.
      const button = await vi.waitFor(() => screen.getByTestId('humidity-not-read-again'));
      expect(screen.getByText(W.HELD_UNREAD)).toHaveAttribute('role', 'status');
      expect(button).toHaveTextContent(W.READ_AGAIN);
      expect(screen.queryByTestId('humidity-no-answer')).toBeNull();
      expect(screen.queryByText(W.NO_ANSWER)).toBeNull();
      expect(screen.getByTestId('humidity-place')).toBeInTheDocument();
      weather.getWeatherStatus.mockImplementation(async () => structuredClone(replay()));
      await act(async () => button.click());
      await vi.waitFor(() => expect(screen.queryByTestId('humidity-not-read-again')).toBeNull());
    } finally {
      vi.useRealTimers();
    }
  });
});

describe('leaving the panel', () => {
  function OpenAndClose() {
    const [open, setOpen] = useState(false);
    return (
      <>
        <button type="button" onClick={() => setOpen(true)}>
          Humidity
        </button>
        <HumidityPanel opened={open} onClose={() => setOpen(false)} />
      </>
    );
  }

  it('takes the focus to its heading, and Escape and Close give it back to what opened it', async () => {
    const user = userEvent.setup();
    mockRoutes({ workspaceHumidity: replay() });
    fakeWeather(replay());
    renderWithPage(<OpenAndClose />);
    const opener = screen.getByRole('button', { name: 'Humidity' });
    await user.click(opener);
    const heading = await screen.findByRole('heading', { level: 2, name: 'Humidity alerts' });
    await waitFor(() => expect(heading).toHaveFocus());
    await user.keyboard('{Escape}');
    await waitFor(() => expect(screen.queryByTestId('humidity-panel')).toBeNull());
    await waitFor(() => expect(opener).toHaveFocus());
    await user.click(opener);
    await screen.findByTestId('humidity-place');
    await user.click(screen.getByTestId('humidity-close'));
    await waitFor(() => expect(screen.queryByTestId('humidity-panel')).toBeNull());
    await waitFor(() => expect(opener).toHaveFocus());
  });
});

describe('the opening sentence and the title bar', () => {
  it('opens with what the alert is: practice from recorded weather, why damp matters, what each option means', async () => {
    await openPanel();
    const intro = screen.getByTestId('humidity-intro');
    expect(intro.textContent).toBe(
      "This is a practice alert from recorded weather, replayed as this week's: long damp spells can soften biscuits " +
        'and sweets in their packs, so Inspect asks for a check of the stock and Dismiss decides that none is needed.',
    );
    // First in the panel's body, before the readings' own first line.
    expect(
      intro.compareDocumentPosition(screen.getByTestId('humidity-first-line')) &
        Node.DOCUMENT_POSITION_FOLLOWING,
    ).toBeTruthy();
  });

  it('says no practice for live readings, and nothing of the options without a damp spell', async () => {
    await openPanel(live());
    expect(screen.getByTestId('humidity-intro').textContent).toBe(
      'Long damp spells can soften biscuits and sweets in their packs, so Inspect asks for a check of the stock and ' +
        'Dismiss decides that none is needed.',
    );
    cleanup();
    await openPanel(live({ episode: null, humidityDecision: null }));
    expect(screen.queryByTestId('humidity-intro')).toBeNull();
  });

  it('has one Close, at the top of its title bar, a target of at least 44 px', async () => {
    await openPanel();
    const close = screen.getByRole('button', { name: 'Close' });
    expect(close).toBe(screen.getByTestId('humidity-close'));
    expect(screen.getByTestId('humidity-heading').closest('.hum-dialog-header')).toContainElement(close);
    const css = readFileSync(join(process.cwd(), 'src/panels/humidity/humidity.css'), 'utf8');
    const rule = /\.hum-dialog-header \.hum-close \{([^}]*)\}/.exec(css)![1];
    expect(rule).toContain('min-height: 44px;');
    expect(rule).toContain('min-width: 44px;');
  });
});

describe('the first line (the alert in one sentence)', () => {
  it('begins "Humidity alert:" on a damp spell, with the replay and the last reading beside it', async () => {
    await openPanel();
    const first = screen.getByTestId('humidity-first-line');
    expect(first.textContent).toBe(
      'Humidity alert: estimated outdoor humidity near CrunchCo Distribution Center has been at or above 80% ' +
        'for 11 hours, peak 86%. (replay) Last reading 08:00 Fri 11 Dec, warehouse time (EST).',
    );
    // The decision comes next, then the chart and the readings.
    const order = ['humidity-first-line', 'humidity-decision', 'humidity-place'].map((id) =>
      screen.getByTestId(id),
    );
    expect(order[0].compareDocumentPosition(order[1]) & Node.DOCUMENT_POSITION_FOLLOWING).toBeTruthy();
    expect(order[1].compareDocumentPosition(order[2]) & Node.DOCUMENT_POSITION_FOLLOWING).toBeTruthy();
    expect(
      within(screen.getByTestId('humidity-decision')).getByTestId('humidity-options'),
    ).toBeInTheDocument();
  });

  it('says there is no alert, with the live time, when the live readings hold no damp spell', async () => {
    await openPanel(live({ episode: null, humidityDecision: null }));
    expect(screen.getByTestId('humidity-first-line').textContent).toMatch(
      /^No humidity alert: .+ did not stay at or above 80% for 3 hours in a row\. \(live, 08:00\) Last reading 08:00 /,
    );
  });
});

describe('the keyboard', () => {
  it('starts at its heading and reaches Close at the top, the cards, the Decide button, the comment and the table toggle in order', async () => {
    await openPanel();
    const user = userEvent.setup();
    await waitFor(() =>
      expect(screen.getByRole('heading', { level: 2, name: 'Humidity alerts' })).toHaveFocus(),
    );
    await user.tab();
    expect(screen.getByTestId('humidity-close')).toHaveFocus();
    // The cards are one stop: Space chooses the card in focus, and the Decide button, now on, is the next stop.
    await user.tab();
    expect(screen.getByRole('radio', { name: 'Inspect' })).toHaveFocus();
    await user.keyboard(' ');
    expect(screen.getByRole('radio', { name: 'Inspect' })).toBeChecked();
    const order = [
      screen.getByRole('button', { name: 'Decide: inspect' }),
      screen.getByRole('textbox', { name: 'Comment (optional)' }),
      screen.getByTestId('humidity-readings-toggle'),
    ];
    for (const target of order) {
      await user.tab();
      expect(target).toHaveFocus();
    }
    await act(async () => {
      await user.keyboard('{Shift>}{Tab}{/Shift}');
    });
    expect(order[1]).toHaveFocus();
    await user.tab();
    await user.keyboard('{Enter}');
    expect(screen.getByRole('table', { name: 'Hourly outdoor humidity' })).toBeInTheDocument();
  });
});

describe('"Try again" on a failed alert, as on a failed shortage', () => {
  const failed = (chosen = false) =>
    replay({
      humidityDecision: awaitingDecision({
        state: 'failed',
        chosen: chosen
          ? { optionId: 'inspect', comment: null, decidedAt: '2026-12-11T14:40:00Z', choiceSource: 'panel' }
          : null,
      }),
    });
  /** The panel on the development mock's own weather routes, its decision failed, "Try again" answering as named. */
  async function openFailed(retry?: 'fails' | 'refused' | 'missing', chosen = false) {
    const api = mockRoutes({
      workspaceHumidity: failed(chosen),
      humidity: 'replay',
      humidityDecision: chosen ? 'failed_choice' : 'failed',
      retry,
    });
    connectHumidity({ getWeatherStatus, decideHumidity, retryHumidity });
    const posts: Request[] = [];
    const inner = globalThis.fetch;
    vi.stubGlobal('fetch', async (input: RequestInfo | URL, init?: RequestInit) => {
      const r = new Request(
        new URL(String(input instanceof Request ? input.url : input), 'http://localhost'),
        init,
      );
      if (r.method === 'POST') posts.push(r.clone());
      return inner(input, init);
    });
    renderWithPage(<HumidityPanel />);
    await screen.findByTestId('humidity-try-again');
    return { api, posts };
  }

  it('says the analysis did not finish, and a press sends one keyed retry and follows it to the decision', async () => {
    const { posts } = await openFailed();
    expect(text('humidity-state')).toBe(W.ANALYSIS_DID_NOT_FINISH);
    // Said once, on the panel's state line; the button stands under it alone.
    expect(screen.getByTestId('humidity-failed')).toHaveTextContent(W.TRY_AGAIN);
    expect(screen.getByTestId('humidity-failed')).not.toHaveTextContent(W.ANALYSIS_DID_NOT_FINISH);
    expect(screen.getAllByText(W.ANALYSIS_DID_NOT_FINISH, { exact: false })).toHaveLength(1);
    const button = screen.getByTestId('humidity-try-again');
    expect(button).toHaveTextContent(W.TRY_AGAIN);
    await userEvent.dblClick(button);
    await waitFor(() => expect(text('humidity-state')).toBe('Awaiting a decision.'), { timeout: 5000 });
    const retries = posts.filter((r) => r.url.endsWith(`/weather/decisions/${DECISION_ISSUE_ID}/retry`));
    expect(retries).toHaveLength(1);
    expect(retries[0].headers.get('Idempotency-Key')).toMatch(/^[0-9a-f-]{36}$/);
    expect(await retries[0].json()).toEqual({ decisionIssueId: DECISION_ISSUE_ID, evidenceRevision: 1 });
    expect(screen.queryByTestId('humidity-try-again')).toBeNull();
    expect(screen.getByRole('group', { name: 'Decide' })).toBeInTheDocument();
    expect(await axeViolations(document.body)).toEqual([]);
  });

  it('sends a kept choice again and says what was asked once it is saved', async () => {
    await openFailed(undefined, true);
    expect(text('humidity-state')).toBe(W.PRODUCT_DID_NOT_ANSWER);
    await userEvent.click(screen.getByTestId('humidity-try-again'));
    await waitFor(
      () => expect(text('humidity-asked')).toMatch(/^Asked \d\d:\d\d [A-Z]+: inspect the stock at /),
      {
        timeout: 5000,
      },
    );
    await waitFor(() => expect(text('humidity-asked')).toContain(H.inspectionTaskSent('83')), {
      timeout: 5000,
    });
  });

  it("shows a new failure in the operation's words, with the button back, a press with a fresh key", async () => {
    const { posts } = await openFailed('fails');
    await userEvent.click(screen.getByTestId('humidity-try-again'));
    const error = await screen.findByTestId('humidity-try-again-error', {}, { timeout: 5000 });
    expect(error.textContent).toBe("Supply Chain Orchestrator's analysis did not finish in time; try again.");
    expect(error).toHaveAttribute('role', 'alert');
    await waitFor(() => expect(screen.getByTestId('humidity-try-again')).toBeEnabled());
    await userEvent.click(screen.getByTestId('humidity-try-again'));
    await waitFor(() => expect(posts.filter((r) => r.url.endsWith('/retry'))).toHaveLength(2));
    const keys = posts.filter((r) => r.url.endsWith('/retry')).map((r) => r.headers.get('Idempotency-Key'));
    expect(keys[0]).not.toBe(keys[1]);
  });

  it("shows a refusal in the route's words, and says so where the installation has no such route", async () => {
    await openFailed('refused');
    await userEvent.click(screen.getByTestId('humidity-try-again'));
    expect((await screen.findByTestId('humidity-try-again-error')).textContent).toBe(
      'Supply Chain Orchestrator did not answer when its issue was read, so nothing was tried again. Try again in a moment.',
    );
    expect(text('humidity-state')).toBe(W.ANALYSIS_DID_NOT_FINISH);
  });

  it('says after a lost "Try again" that the decision still reads failed, and sends the next press with the same key', async () => {
    const { posts } = await openFailed();
    // The first press's answer is lost on the way, before the installation heard it.
    const inner = globalThis.fetch;
    const sent: (string | null)[] = [];
    let lose = true;
    vi.stubGlobal('fetch', (input: RequestInfo | URL, init?: RequestInit) => {
      const r = new Request(
        new URL(String(input instanceof Request ? input.url : input), 'http://localhost'),
        init,
      );
      if (r.method !== 'POST' || !r.url.endsWith('/retry')) return inner(input, init);
      sent.push(r.headers.get('Idempotency-Key'));
      if (!lose) return inner(input, init);
      lose = false;
      return Promise.reject(new TypeError('The answer did not arrive.'));
    });
    await userEvent.click(screen.getByTestId('humidity-try-again'));
    // The press moves the decision on, so the button leaves the panel; it is drawn anew once the decision reads failed.
    expect(await screen.findByTestId('humidity-try-again-lost', {}, { timeout: 5000 })).toHaveTextContent(
      W.LOST_RETRY.notDone,
    );
    expect(text('humidity-state')).toBe(W.ANALYSIS_DID_NOT_FINISH);
    await userEvent.click(screen.getByTestId('humidity-try-again'));
    await waitFor(() => expect(text('humidity-state')).toBe('Awaiting a decision.'), { timeout: 5000 });
    expect(sent).toHaveLength(2);
    expect(sent[1]).toBe(sent[0]);
    const heard = posts.filter((r) => r.url.endsWith('/retry'));
    expect(heard).toHaveLength(1);
    expect(heard[0].headers.get('Idempotency-Key')).toBe(sent[0]);
    expect(screen.queryByTestId('humidity-try-again-lost')).toBeNull();
  });

  it('says "Try again" is not available on an installation without the route, and the button goes', async () => {
    await openFailed('missing');
    await userEvent.click(screen.getByTestId('humidity-try-again'));
    expect((await screen.findByTestId('humidity-retry-missing')).textContent).toBe(W.RETRY_NOT_AVAILABLE);
    expect(screen.queryByTestId('humidity-try-again')).toBeNull();
  });
});
