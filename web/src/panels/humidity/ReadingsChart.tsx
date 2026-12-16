// The readings of the shown window as a bar chart drawn in SVG: one bar an hour, the alert's threshold as a dashed
// line, the spell's hours shaded in the warning colour, and a tick at each midnight and noon in warehouse time.
import { actionTime, clockTime } from '@/api/format';
import { inSpell, partsIn, type WeatherStatus } from './status';
import * as H from './words';

const WIDTH = 340;
const HEIGHT = 158;
const LEFT = 32;
const RIGHT = 4;
const TOP = 16;
const BOTTOM = 22;
const PLOT_W = WIDTH - LEFT - RIGHT;
const PLOT_H = HEIGHT - TOP - BOTTOM;

const y = (pct: number) => TOP + PLOT_H * (1 - Math.min(100, Math.max(0, pct)) / 100);

/** The chart's accessible name: the readings' span, the spell's hours and its peak. */
export function chartLabel(status: WeatherStatus, timeZone: string): string {
  const readings = status.readings ?? [];
  if (!readings.length) return H.CHART_NO_READINGS;
  // Each end with its zone's short name, "09:00 EST Wed": the label is read as a sentence, unlike the axis's ticks.
  const zoned = (instant: string) => `${actionTime(instant, timeZone)} ${partsIn(instant, timeZone).weekday}`;
  const first = zoned(readings[0].observedAt);
  const last = zoned(readings[readings.length - 1].observedAt);
  const e = status.episode;
  const spell = e ? H.chartSpell(e.hours, status.threshold, e.peak) : H.CHART_NO_SPELL;
  return H.chartName(readings.length, first, last, spell);
}

export function ReadingsChart({ status, timeZone }: { status: WeatherStatus; timeZone: string }) {
  const readings = status.readings ?? [];
  const slot = PLOT_W / Math.max(readings.length, 1);
  const barW = Math.max(1, slot * 0.72);
  const x = (i: number) => LEFT + i * slot + (slot - barW) / 2;
  const spell = readings.map((r) => inSpell(status, r));
  const firstIn = spell.indexOf(true);
  const lastIn = spell.lastIndexOf(true);
  const threshold = status.threshold;
  // The axis's own marks, less any too close to the threshold's label to be read beside it.
  const marks = [0, 50, 100].filter((m) => Math.abs(m - threshold) >= 8);
  const peak = status.episode?.peak;
  const peakIndex =
    peak === undefined
      ? -1
      : readings.findIndex(
          (r, i) => spell[i] && r.relativeHumidity === peak && r.relativeHumidity >= threshold,
        );
  const ticks = readings
    .map((r, i) => ({ i, at: r.observedAt, hour: partsIn(r.observedAt, timeZone).hour }))
    .filter((t) => t.hour === 0 || t.hour === 12);

  return (
    <svg
      className="hum-chart"
      viewBox={`0 0 ${WIDTH} ${HEIGHT}`}
      role="img"
      aria-label={chartLabel(status, timeZone)}
      data-testid="humidity-chart"
    >
      <g aria-hidden="true">
        {marks.map((m) => (
          <g key={m}>
            <line className="hum-grid" x1={LEFT} x2={WIDTH - RIGHT} y1={y(m)} y2={y(m)} />
            <text className="hum-axis" x={LEFT - 4} y={y(m) + 3.5} textAnchor="end">
              {m}%
            </text>
          </g>
        ))}
        <g data-testid="humidity-spell" className="hum-spell">
          {firstIn >= 0 ? (
            <rect
              className="hum-spell-bg"
              x={LEFT + firstIn * slot}
              y={TOP}
              width={(lastIn - firstIn + 1) * slot}
              height={PLOT_H}
            />
          ) : null}
          {readings.map((r, i) =>
            spell[i] ? (
              <rect
                key={r.observedAt}
                className="hum-bar hum-bar-spell"
                data-hour={r.observedAt}
                x={x(i)}
                y={y(r.relativeHumidity)}
                width={barW}
                height={y(0) - y(r.relativeHumidity)}
              />
            ) : null,
          )}
        </g>
        <g className="hum-bars">
          {readings.map((r, i) =>
            spell[i] ? null : (
              <rect
                key={r.observedAt}
                className="hum-bar"
                data-hour={r.observedAt}
                x={x(i)}
                y={y(r.relativeHumidity)}
                width={barW}
                height={y(0) - y(r.relativeHumidity)}
              />
            ),
          )}
        </g>
        <line
          className="hum-threshold"
          data-testid="humidity-threshold-line"
          x1={LEFT}
          x2={WIDTH - RIGHT}
          y1={y(threshold)}
          y2={y(threshold)}
        />
        <text className="hum-axis hum-threshold-label" x={LEFT - 4} y={y(threshold) + 3.5} textAnchor="end">
          {threshold}%
        </text>
        {peakIndex >= 0 && peak !== undefined ? (
          <text
            className="hum-peak"
            x={x(peakIndex) + barW / 2}
            y={y(peak) - 4}
            textAnchor={peakIndex > readings.length * 0.8 ? 'end' : 'middle'}
          >
            {H.peakMark(peak)}
          </text>
        ) : null}
        <line className="hum-base" x1={LEFT} x2={WIDTH - RIGHT} y1={y(0)} y2={y(0)} />
        {ticks.map((t) => {
          const cx = LEFT + t.i * slot + slot / 2;
          const anchor = cx < 26 ? 'start' : cx > WIDTH - 26 ? 'end' : 'middle';
          return (
            <g key={t.at}>
              <line className="hum-tick" x1={cx} x2={cx} y1={y(0)} y2={y(0) + 4} />
              <text className="hum-axis" x={cx} y={HEIGHT - 6} textAnchor={anchor}>
                {`${partsIn(t.at, timeZone).weekday} ${clockTime(t.at, timeZone)}`}
              </text>
            </g>
          );
        })}
      </g>
    </svg>
  );
}
