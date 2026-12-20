// The weather status as the humidity chip and panel read it, and the pure helpers that turn it into words: the chip's
// state and text, the label lines, the times in warehouse time and the hours of the spell inside the readings.
import { cellDate, clockTime } from '@/api/format';
import type { components } from '@/api/schema';
import * as H from './words';

type S = components['schemas'];

/** One hourly reading: its hour (UTC) and the relative humidity in whole per cent. */
export interface WeatherReading {
  observedAt: string;
  relativeHumidity: number;
}

/** The warehouse the readings are for. */
export interface WeatherLocation {
  locationId: string;
  name: string | null;
  city: string | null;
  state: string | null;
}

/** Who recorded the readings, what they measure, whether they are modelled, and the day they were fetched. */
export interface SourceFacts {
  recordedBy: string;
  measure: string;
  modelled: boolean;
  fetchedOn: string | null;
  /**
   * Where the readings were read: on the replay, null when the package's own copy of the recording was read; on the
   * live source, null until a reading is fetched.
   */
  readFrom?: string | null;
}

type BaseStatus = S['WeatherStatus'];
type BaseEpisode = NonNullable<BaseStatus['episode']>;

/** The humidity decision, with the way its issue was raised. */
export type HumidityDecision = S['HumidityDecision'] & { route?: 'kpi' | 'api' };
export type HumidityDecideRequest = S['HumidityDecideRequest'];
export type HumidityOptionId = S['HumidityOptionId'];

/**
 * GET /weather/status: the description's fields with the readings of the shown window, the hour of the peak, the
 * count of spells in the window, the place and the source's facts. The added fields are read when present, so an
 * answer without them still shows what it carries.
 */
export type WeatherStatus = Omit<BaseStatus, 'episode' | 'humidityDecision'> & {
  episode: (BaseEpisode & { peakAt?: string | null }) | null;
  humidityDecision: HumidityDecision | null;
  readings?: WeatherReading[];
  episodesInWindow?: number;
  location?: WeatherLocation;
  sourceFacts?: SourceFacts | null;
};
export type WeatherStatusEnvelope = WeatherStatus & { context: S['Context'] };
export type FixtureWindow = NonNullable<BaseStatus['fixtureWindow']>;

/** The chip's states, as its `data-state` names them. */
export type ChipState = 'replay' | 'replay_dry' | 'live_dry' | 'live_damp' | 'stale' | 'none' | 'off';

export function chipState(status: WeatherStatus): ChipState {
  if (status.source === 'off') return 'off';
  if (status.freshness === 'none') return 'none';
  if (status.freshness === 'stale') return 'stale';
  if (status.source === 'fixture') return status.episode ? 'replay' : 'replay_dry';
  return status.episode?.state === 'active' ? 'live_damp' : 'live_dry';
}

/** The last reading's time in warehouse time, "08:00"; empty when there is none. */
const lastTime = (status: WeatherStatus, timeZone: string) =>
  status.latestReading ? clockTime(status.latestReading.observedAt, timeZone) : '';

/** The chip's visible words. */
export function chipText(status: WeatherStatus, timeZone: string): string {
  const hours = H.hoursText(status.episode?.hours ?? 0);
  switch (chipState(status)) {
    case 'replay':
      return H.chipReplay(hours);
    case 'replay_dry':
      return H.CHIP_REPLAY_DRY;
    case 'live_damp':
      return H.chipLiveDamp(hours, lastTime(status, timeZone));
    case 'live_dry':
      return H.chipLiveDry(lastTime(status, timeZone));
    case 'stale':
      return H.chipStale(lastTime(status, timeZone));
    case 'none':
      return H.CHIP_NO_READINGS;
    case 'off':
      return H.CHIP_OFF;
  }
}

/** The chip's words less their first: "damp spell, 11 hours (replay)", for the contest tasks' humidity row. */
export const chipFigure = (status: WeatherStatus, timeZone: string) =>
  chipText(status, timeZone).replace(/^\S+\s+/, '');

/** The chip's title text, said after its visible words. */
export function chipTitle(status: WeatherStatus, timeZone: string): string {
  const state = chipState(status);
  if (state === 'none' || state === 'off') return `${H.CHIP_EMPTY_TITLE} ${H.OPEN_THE_PANEL}`;
  if (state === 'replay' || state === 'replay_dry') {
    const label = status.fixtureWindow ? `${windowLabel(status.fixtureWindow, timeZone)}. ` : '';
    return `${label}${state === 'replay' ? H.OPEN_THE_SPELL : H.OPEN_THE_PANEL}`;
  }
  const at = status.latestReading?.observedAt;
  const line = at ? H.chipLiveTitle(placeName(status), clockTime(at, timeZone), dayDate(at, timeZone)) : '';
  return `${line} ${H.OPEN_THE_PANEL}`.trim();
}

/**
 * Whether the chip calls for attention: while the damp spell's decision waits, the state the panel calls "Awaiting a
 * decision.". The header then draws the chip in the damp spell's amber, and its name says so.
 */
export const chipAttention = (status: WeatherStatus): boolean =>
  status.humidityDecision?.state === 'awaiting_decision';

/** The chip's title and accessible name: its visible words, that the decision waits if it does, then its title. */
export const chipName = (status: WeatherStatus, timeZone: string) =>
  `${chipText(status, timeZone)}. ${chipAttention(status) ? `${H.STATE_AWAITING} ` : ''}${chipTitle(status, timeZone)}`;

// Times and dates in warehouse time.

interface Parts {
  weekday: string;
  day: number;
  month: string;
  year: number;
  hour: number;
}

const partsFormat = new Map<string, Intl.DateTimeFormat>();

/** The weekday, day, month, year and hour of a moment in a time zone. */
export function partsIn(instant: string, timeZone: string): Parts {
  let f = partsFormat.get(timeZone);
  if (!f) {
    f = new Intl.DateTimeFormat('en-GB', {
      weekday: 'short',
      day: 'numeric',
      month: 'short',
      year: 'numeric',
      hour: '2-digit',
      hourCycle: 'h23',
      timeZone,
    });
    partsFormat.set(timeZone, f);
  }
  const p = Object.fromEntries(f.formatToParts(new Date(instant)).map((x) => [x.type, x.value]));
  return {
    weekday: p.weekday,
    day: Number(p.day),
    month: p.month,
    year: Number(p.year),
    hour: Number(p.hour),
  };
}

/** "Fri 11 Dec". */
export function dayDate(instant: string, timeZone: string): string {
  const p = partsIn(instant, timeZone);
  return `${p.weekday} ${p.day} ${p.month}`;
}

/** "22:00 Thu". */
export const timeDay = (instant: string, timeZone: string) =>
  `${clockTime(instant, timeZone)} ${partsIn(instant, timeZone).weekday}`;

/** "06:00 Fri 11 Dec". */
export const timeDayDate = (instant: string, timeZone: string) =>
  `${clockTime(instant, timeZone)} ${dayDate(instant, timeZone)}`;

/** The time zone's short name at a moment, "EST"; the zone's own name when it has no short one. */
export function zoneName(instant: string, timeZone: string): string {
  const part = new Intl.DateTimeFormat('en-US', { timeZone, timeZoneName: 'short' })
    .formatToParts(new Date(instant))
    .find((x) => x.type === 'timeZoneName');
  return part?.value ?? timeZone;
}

/** A supplied date (YYYY-MM-DD) with its weekday and year, "Fri 27 Nov 2026". */
export const fullDate = (date: string) => cellDate(date);

/** Two moments as a span of days: "13 to 15 Nov 2026", "30 Nov to 2 Dec 2026"; without the year, "9 to 11 Dec". */
function daySpan(first: string, last: string, timeZone: string, withYear: boolean): string {
  const a = partsIn(first, timeZone);
  const b = partsIn(last, timeZone);
  const year = (p: Parts) => (withYear ? ` ${p.year}` : '');
  if (withYear && a.year !== b.year) return `${a.day} ${a.month} ${a.year} to ${b.day} ${b.month} ${b.year}`;
  if (a.month === b.month && a.day === b.day) return `${b.day} ${b.month}${year(b)}`;
  if (a.month === b.month) return `${a.day} to ${b.day} ${b.month}${year(b)}`;
  return `${a.day} ${a.month} to ${b.day} ${b.month}${year(b)}`;
}

/** The replay's label: "Replay of recorded humidity (13 to 15 Nov 2026), shown as 9 to 11 Dec". */
export function windowLabel(w: FixtureWindow, timeZone: string): string {
  return H.replayLabel(
    daySpan(w.recordedFirst, w.recordedLast, timeZone, true),
    daySpan(w.shownFirst, w.shownLast, timeZone, false),
  );
}

/** The live source's label: "Live readings for <name>, hourly; last reading 08:00 Fri 11 Dec."; null with none. */
export function liveLabel(status: WeatherStatus, timeZone: string): string | null {
  const at = status.latestReading?.observedAt;
  if (!at) return null;
  return H.liveLabel(placeName(status), clockTime(at, timeZone), dayDate(at, timeZone));
}

/** The label line of the source in use: the replay's, the live one, or none. */
export function labelLine(status: WeatherStatus, timeZone: string): string | null {
  if (status.source === 'fixture')
    return status.fixtureWindow ? windowLabel(status.fixtureWindow, timeZone) : null;
  if (status.source === 'live') return liveLabel(status, timeZone);
  return null;
}

/** The warehouse's name as the answer gives it; its id, or "the warehouse", without one. */
export function placeName(status: WeatherStatus): string {
  return status.location?.name ?? status.location?.locationId ?? H.THE_WAREHOUSE;
}

/** "CrunchCo Distribution Center, Harrisburg PA": the name, then the city and state when the answer has them. */
export function placeTitle(status: WeatherStatus): string {
  const town = [status.location?.city, status.location?.state].filter(Boolean).join(' ');
  return town ? `${placeName(status)}, ${town}` : placeName(status);
}

/** Whether a reading lies inside the episode: from its first hour to its end, or to the last reading while active. */
export function inSpell(status: WeatherStatus, reading: WeatherReading): boolean {
  const e = status.episode;
  if (!e) return false;
  const t = Date.parse(reading.observedAt);
  const last = e.endedAt ?? status.latestReading?.observedAt ?? null;
  return t >= Date.parse(e.startedAt) && (last === null || t <= Date.parse(last));
}

/** The source line: who recorded the readings, what they are, and the day they were fetched. */
export function sourceLine(facts: SourceFacts, source: WeatherStatus['source']): string {
  const measure = H.MEASURES[facts.measure] ?? facts.measure;
  const line = facts.modelled
    ? H.sourceModelled(facts.recordedBy, measure)
    : H.sourceMeasured(facts.recordedBy, measure);
  const fetched = facts.fetchedOn ? `${line} ${H.fetchedOn(fullDate(facts.fetchedOn))}` : line;
  // On an install by the package manager the recording is read from the package itself, not from a feed. Only the
  // replay has such a copy: the live source has no address either until its first reading is fetched.
  return source === 'fixture' && facts.readFrom === null ? `${fetched} ${H.READ_FROM_PACKAGE}` : fetched;
}

/** The replay's check line, or null when the source is not the replay. */
export function expectedLine(status: WeatherStatus): string | null {
  if (status.source !== 'fixture' || !status.expected) return null;
  const found = status.humidityDecision && status.humidityDecision.state !== 'cancelled' ? 1 : 0;
  return H.replayExpected(status.expected.decision.issues, found);
}
