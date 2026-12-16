// GET /weather/status on the replay, built from the repository's own data: the weather file's 48 readings, window,
// provider and expected block, and the warehouse's row of locations.csv, with the API description's example for the
// rest. Each other state (the live source, no readings) is derived from it. The texts of the two files are passed in,
// so the folder's tests (which read them from disk) and a development mock (which imports them) build the same answer.
import type { HumidityDecision, WeatherReading, WeatherStatus, WeatherStatusEnvelope } from './status';

export const LOCATION_ID = 'LOC-WARE-001';

export interface FixtureFile {
  provider: string;
  gridCoordinates?: unknown;
  recordedWindowUtc: { first: string; last: string };
  shownAsUtc: { first: string; last: string };
  fetchedOn: string;
  readings: { observedAt: string; relativeHumidityPct: number }[];
  expected: NonNullable<WeatherStatus['expected']>;
}

/** The warehouse's row of locations.csv: its name, city and state. */
function warehouse(locationsText: string) {
  const [head, ...rows] = locationsText.trim().split(/\r?\n/);
  const columns = head.split(',');
  const row = rows.find((r) => r.startsWith(`${LOCATION_ID},`));
  if (!row) throw new Error(`${LOCATION_ID} is not in locations.csv`);
  const cells = row.split(',');
  const cell = (name: string) => cells[columns.indexOf(name)];
  return { locationId: LOCATION_ID, name: cell('Name'), city: cell('City'), state: cell('State') };
}

/** The replay's answer and the states derived from it, from the texts of the weather file and locations.csv. */
export function weatherFixture(fileText: string, locationsText: string) {
  const FILE = JSON.parse(fileText) as FixtureFile;
  const iso = (utc: string) => utc.replace(/\.\d+Z$/, 'Z');
  const READINGS: WeatherReading[] = FILE.readings.map((r) => ({
    observedAt: r.observedAt,
    relativeHumidity: r.relativeHumidityPct,
  }));
  const EXPECTED_EPISODE = FILE.expected.exposureEpisodes[0];
  const last = READINGS[READINGS.length - 1];
  /** The first hour of the spell at its peak, as the installation finds it in the readings. */
  const peakAt = READINGS.find(
    (r) =>
      r.relativeHumidity === EXPECTED_EPISODE.peakPct &&
      Date.parse(r.observedAt) >= Date.parse(EXPECTED_EPISODE.firstHourAt),
  )!.observedAt;

  const DECISION_ISSUE_ID = `dh-1-${EXPECTED_EPISODE.id}`;

  function awaitingDecision(overrides: Partial<HumidityDecision> = {}): HumidityDecision {
    return {
      decisionIssueId: DECISION_ISSUE_ID,
      state: 'awaiting_decision',
      options: [
        { optionId: 'inspect', letter: 'A' },
        { optionId: 'dismiss', letter: 'B' },
      ],
      chosen: null,
      readOnly: false,
      route: 'kpi',
      // The decision task the product opened once its analysis ended, as the answer names it.
      workflowTaskId: '83',
      failureCause: null,
      ...overrides,
    };
  }

  /** The replay on a local install's base workspace, awaiting the inspection decision. */
  function replay(overrides: Partial<WeatherStatusEnvelope> = {}): WeatherStatusEnvelope {
    const provider = FILE.provider;
    const measure = /\(.*?hourly (\w+)/.exec(provider)?.[1] ?? '';
    return {
      context: {
        workspaceId: 'base',
        kind: 'base',
        scenario: 'friday',
        state: 'active',
        generation: 1,
        revision: 0,
        planId: 'pl-1-1',
        planRevision: 1,
        planningDate: '2026-12-11',
        rulesHash: '9f2c4a7e0b1d3c5f6a8e9d0c1b2a3f4e5d6c7b8a9f0e1d2c3b4a5f6e7d8c9b0a',
        snapshotId: 'crunchco-2026-12-11',
        readOnly: false,
        expiresAt: null,
      },
      source: 'fixture',
      freshness: 'replay',
      threshold: FILE.expected.with.CONTRAST_HUMIDITY_THRESHOLD_PCT ?? 0,
      minHours: FILE.expected.with.CONTRAST_HUMIDITY_MIN_HOURS ?? 0,
      latestReading: { ...last },
      episode: {
        exposureEpisodeId: EXPECTED_EPISODE.id,
        state: EXPECTED_EPISODE.state,
        startedAt: EXPECTED_EPISODE.firstHourAt,
        endedAt: null,
        hours: EXPECTED_EPISODE.hours,
        peak: EXPECTED_EPISODE.peakPct,
        peakAt,
      },
      humidityIssue: { uid: `CONTRAST-H-7c1e04ab-1-${EXPECTED_EPISODE.id}`, status: 'workflow' },
      humidityDecision: awaitingDecision(),
      expected: FILE.expected,
      fixtureWindow: {
        recordedFirst: iso(FILE.recordedWindowUtc.first),
        recordedLast: iso(FILE.recordedWindowUtc.last),
        shownFirst: iso(FILE.shownAsUtc.first),
        shownLast: iso(FILE.shownAsUtc.last),
      },
      label: 'replay_labelled_fixture',
      readings: READINGS.map((r) => ({ ...r })),
      episodesInWindow: FILE.expected.exposureEpisodes.length,
      location: warehouse(locationsText),
      sourceFacts: {
        recordedBy: provider.split(' (')[0],
        measure,
        modelled: FILE.gridCoordinates !== undefined,
        fetchedOn: FILE.fetchedOn,
        credit: 'Weather data by Open-Meteo.com',
        readFrom: 'http://weather/fixture.json',
        readAt: '2026-12-11T09:41:00Z',
      },
      // The replay is not the live source, so no live fetch's failure is told.
      fetchFailure: null,
      ...overrides,
    };
  }

  /** The live source: the same readings, fresh, with the spell still active. */
  function live(overrides: Partial<WeatherStatusEnvelope> = {}): WeatherStatusEnvelope {
    const base = replay();
    return {
      ...base,
      source: 'live',
      freshness: 'fresh',
      expected: null,
      fixtureWindow: null,
      label: null,
      sourceFacts: {
        recordedBy: 'Open-Meteo forecast API',
        measure: 'relative_humidity_2m',
        modelled: true,
        fetchedOn: null,
        credit: 'Weather data by Open-Meteo.com',
        readFrom: 'https://api.open-meteo.com/v1/forecast',
        readAt: '2026-12-11T13:30:00Z',
      },
      ...overrides,
    };
  }

  /** No reading stored: the source in use has nothing yet. */
  function noReadings(source: 'live' | 'off' = 'live'): WeatherStatusEnvelope {
    return {
      ...replay(),
      source,
      freshness: 'none',
      latestReading: null,
      episode: null,
      humidityIssue: null,
      humidityDecision: null,
      expected: null,
      fixtureWindow: null,
      label: null,
      readings: [],
      episodesInWindow: 0,
      sourceFacts: null,
    };
  }

  return { FILE, READINGS, EXPECTED_EPISODE, DECISION_ISSUE_ID, awaitingDecision, replay, live, noReadings };
}
