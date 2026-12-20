import { act, fireEvent, screen, waitFor } from '@testing-library/react';
import { afterEach, describe, expect, it, vi } from 'vitest';
import { clockTime } from '@/api/format';
import { keys } from '@/api/hooks';
import { axeViolations } from '@/test/a11y';
import { EXPECTED_EPISODE, TIME_ZONE, awaitingDecision, live, noReadings, replay } from './fixture';
import { fakeWeather, mockRoutes, renderWithPage } from './harness';
import { ChipLink, HUMIDITY_HREF, useHumidityChip } from './HumidityChip';
import { connectHumidity } from './hooks';
import {
  chipAttention,
  chipName,
  chipState,
  chipText,
  chipTitle,
  labelLine,
  liveLabel,
  windowLabel,
} from './status';
import { STATE_AWAITING } from './words';

afterEach(() => {
  vi.unstubAllGlobals();
  connectHumidity(null);
});

const lastAt = replay().latestReading!.observedAt;
const lastTime = clockTime(lastAt, TIME_ZONE);
const endedSpell = { ...replay().episode!, state: 'ended' as const, endedAt: lastAt };

describe('the chip on the replay (F1)', () => {
  it('says there is a damp spell and its hours, from the answer', () => {
    const status = replay();
    expect(chipState(status)).toBe('replay');
    expect(chipText(status, TIME_ZONE)).toBe(
      `Humidity: damp spell, ${EXPECTED_EPISODE.hours} hours (replay)`,
    );
    expect(chipText(status, TIME_ZONE)).toBe('Humidity: damp spell, 11 hours (replay)');
  });

  it('carries the recorded window in its title, then where it leads', () => {
    expect(chipTitle(replay(), TIME_ZONE)).toBe(
      'Replay of recorded humidity (13 to 15 Nov 2026), shown as 9 to 11 Dec. Open the damp spell.',
    );
    expect(chipName(replay(), TIME_ZONE)).toBe(
      'Humidity: damp spell, 11 hours (replay). Awaiting a decision. Replay of recorded humidity (13 to 15 Nov 2026), shown as 9 to 11 Dec. Open the damp spell.',
    );
  });

  it('says one hour in the singular', () => {
    const status = replay({ episode: { ...replay().episode!, hours: 1 } });
    expect(chipText(status, TIME_ZONE)).toBe('Humidity: damp spell, 1 hour (replay)');
  });

  it('says no damp spell when the replay has none', () => {
    const status = replay({ episode: null, humidityDecision: null });
    expect(chipState(status)).toBe('replay_dry');
    expect(chipText(status, TIME_ZONE)).toBe('Humidity: no damp spell (replay)');
    expect(chipTitle(status, TIME_ZONE)).toBe(
      'Replay of recorded humidity (13 to 15 Nov 2026), shown as 9 to 11 Dec. Open the humidity panel.',
    );
  });
});

describe('the chip on the live source and without readings', () => {
  it('gives the last reading time while the spell is on', () => {
    const status = live();
    expect(chipState(status)).toBe('live_damp');
    expect(chipText(status, TIME_ZONE)).toBe(`Humidity: damp spell now, 11 hours (live, ${lastTime})`);
    expect(lastTime).toBe('08:00');
    expect(chipTitle(status, TIME_ZONE)).toBe(
      'Live readings for CrunchCo Distribution Center; last reading 08:00 Fri 11 Dec. Open the humidity panel.',
    );
  });

  it('says no damp spell with the last reading time when there is no spell or it has ended', () => {
    expect(chipText(live({ episode: null }), TIME_ZONE)).toBe('Humidity: no damp spell (live, 08:00)');
    expect(chipState(live({ episode: endedSpell }))).toBe('live_dry');
    expect(chipText(live({ episode: endedSpell }), TIME_ZONE)).toBe('Humidity: no damp spell (live, 08:00)');
  });

  it('says since when the feed is stale', () => {
    const status = live({ freshness: 'stale' });
    expect(chipState(status)).toBe('stale');
    expect(chipText(status, TIME_ZONE)).toBe('Humidity: feed stale since 08:00');
  });

  it('says no readings, and not available when the source is off', () => {
    expect(chipState(noReadings())).toBe('none');
    expect(chipText(noReadings(), TIME_ZONE)).toBe('Humidity: no readings');
    expect(chipState(noReadings('off'))).toBe('off');
    expect(chipText(noReadings('off'), TIME_ZONE)).toBe('Humidity: not available');
    expect(chipTitle(noReadings('off'), TIME_ZONE)).toBe(
      'No humidity readings are stored. Open the humidity panel.',
    );
  });

  it('never prints the setting value fixture', () => {
    for (const s of [replay(), replay({ episode: null }), live(), noReadings(), noReadings('off')])
      expect(chipName(s, TIME_ZONE)).not.toMatch(/fixture/i);
  });
});

describe('the label lines the strip shares', () => {
  it('spans the recorded and shown days, across months and years', () => {
    const w = replay().fixtureWindow!;
    expect(windowLabel(w, TIME_ZONE)).toBe(
      'Replay of recorded humidity (13 to 15 Nov 2026), shown as 9 to 11 Dec',
    );
    expect(
      windowLabel(
        {
          recordedFirst: '2026-11-30T14:00:00Z',
          recordedLast: '2026-12-02T13:00:00Z',
          shownFirst: '2026-12-30T14:00:00Z',
          shownLast: '2027-01-01T13:00:00Z',
        },
        TIME_ZONE,
      ),
    ).toBe('Replay of recorded humidity (30 Nov to 2 Dec 2026), shown as 30 Dec to 1 Jan');
  });

  it('gives the replay label on the replay, the live one on the live source, and none when off', () => {
    expect(labelLine(replay(), TIME_ZONE)).toBe(windowLabel(replay().fixtureWindow!, TIME_ZONE));
    expect(liveLabel(live(), TIME_ZONE)).toBe(
      'Live readings for CrunchCo Distribution Center, hourly; last reading 08:00 Fri 11 Dec.',
    );
    expect(labelLine(live(), TIME_ZONE)).toBe(liveLabel(live(), TIME_ZONE));
    expect(labelLine(noReadings('off'), TIME_ZONE)).toBeNull();
  });
});

describe('the chip as drawn', () => {
  it("is a link to the panel named by its words, explained by the page's tooltip, marked for the tour", async () => {
    renderWithPage(
      <header>
        <ChipLink status={replay()} timeZone={TIME_ZONE} />
      </header>,
    );
    const chip = screen.getByRole('link', { name: chipName(replay(), TIME_ZONE) });
    expect(chip).toHaveAttribute('href', HUMIDITY_HREF);
    // The rule chips beside it are explained by the page's one tooltip, and so is this one: no browser title.
    expect(chip).not.toHaveAttribute('title');
    expect(chip.querySelector('[title]')).toBeNull();
    expect(chip).toHaveAttribute('data-state', 'replay');
    expect(chip).toHaveAttribute('data-kit-tour', 'humidity');
    expect(chip).toHaveTextContent('Humidity: damp spell, 11 hours (replay)');
    expect(await axeViolations(document.body)).toEqual([]);
  });

  it('calls for attention while the damp spell awaits a decision, and says so in its name', async () => {
    const status = replay();
    expect(status.humidityDecision?.state).toBe('awaiting_decision');
    expect(chipAttention(status)).toBe(true);
    renderWithPage(
      <header>
        <ChipLink status={status} timeZone={TIME_ZONE} />
      </header>,
    );
    const chip = screen.getByTestId('humidity-chip');
    expect(chip).toHaveAttribute('data-attention', 'true');
    expect(chip).toHaveAccessibleName(chipName(status, TIME_ZONE));
    expect(chip.getAttribute('aria-label')).toContain(
      `(replay). ${STATE_AWAITING} Replay of recorded humidity`,
    );
    // Its visible words stay as they were: the colour and the name carry the attention, so the chip is no wider.
    expect(chip).toHaveTextContent(/^Humidity: damp spell, 11 hours \(replay\)$/);
    expect(await axeViolations(document.body)).toEqual([]);
  });

  it('is calm once the decision is made, and with no decision', () => {
    for (const status of [
      replay({ humidityDecision: { ...awaitingDecision(), state: 'decided' } }),
      replay({ humidityDecision: { ...awaitingDecision(), state: 'deciding' } }),
      replay({ episode: null, humidityDecision: null }),
      live({ humidityDecision: null }),
    ]) {
      expect(chipAttention(status)).toBe(false);
      expect(chipName(status, TIME_ZONE)).not.toContain(STATE_AWAITING);
      const { unmount } = renderWithPage(<ChipLink status={status} timeZone={TIME_ZONE} />);
      expect(screen.getByTestId('humidity-chip')).not.toHaveAttribute('data-attention');
      unmount();
    }
  });

  it('is reached by the keyboard', async () => {
    renderWithPage(<ChipLink status={live({ freshness: 'stale' })} timeZone={TIME_ZONE} />);
    const chip = screen.getByTestId('humidity-chip');
    chip.focus();
    expect(chip).toHaveFocus();
    expect(chip).toHaveAttribute('data-state', 'stale');
  });

  it("opens the same tooltip as the rule chips on keyboard focus and on hover, its words the link's name", async () => {
    renderWithPage(<ChipLink status={replay()} timeZone={TIME_ZONE} />);
    const chip = screen.getByTestId('humidity-chip');
    // Its words are already the link's name, so no hidden copy describes it a second time.
    expect(chip).not.toHaveAttribute('aria-describedby');
    act(() => chip.focus());
    const shown = await screen.findByRole('tooltip');
    expect(shown).toHaveTextContent(chipName(replay(), TIME_ZONE));
    expect(shown).toHaveAttribute('data-testid', 'header-humidity-tooltip');
    act(() => chip.blur());
    await waitFor(() => expect(screen.queryByRole('tooltip')).toBeNull());
    fireEvent.mouseEnter(chip);
    expect(await screen.findByRole('tooltip')).toHaveTextContent(chipName(replay(), TIME_ZONE));
  });
});

function HeaderSlot() {
  const chip = useHumidityChip();
  return <div data-testid="slot">{chip === undefined ? 'nothing' : chip}</div>;
}

describe('the header slot', () => {
  it('draws nothing while the workspace answers no humidity status', async () => {
    mockRoutes({ workspaceHumidity: null });
    const weather = fakeWeather(replay());
    const { client } = renderWithPage(<HeaderSlot />);
    await waitFor(() => expect(screen.getByTestId('slot')).toHaveTextContent('nothing'));
    // Wait for the workspace's answer itself before saying nothing was read, however long it takes.
    await waitFor(() => expect(client.getQueryState(keys.info)?.status).toBe('success'), { timeout: 20_000 });
    await act(async () => {});
    expect(client.getQueryData(keys.info)).toMatchObject({ humidity: null });
    expect(screen.getByTestId('slot')).toHaveTextContent('nothing');
    expect(screen.queryByTestId('humidity-chip')).toBeNull();
    expect(weather.getWeatherStatus).not.toHaveBeenCalled();
  });

  it("shows the workspace's status first, then the weather route's answer", async () => {
    mockRoutes({ workspaceHumidity: replay() });
    const weather = fakeWeather(live());
    renderWithPage(<HeaderSlot />);
    const chip = await screen.findByTestId('humidity-chip');
    await waitFor(() => expect(chip).toHaveAttribute('data-state', 'live_damp'));
    expect(chip).toHaveTextContent('Humidity: damp spell now, 11 hours (live, 08:00)');
    expect(weather.getWeatherStatus).toHaveBeenCalled();
  });

  it("shows the workspace's status while the weather requests are not connected", async () => {
    mockRoutes({ workspaceHumidity: replay() });
    renderWithPage(<HeaderSlot />);
    const chip = await screen.findByTestId('humidity-chip');
    expect(chip).toHaveTextContent('Humidity: damp spell, 11 hours (replay)');
  });
});
