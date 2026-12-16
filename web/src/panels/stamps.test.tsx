// Every time a person reads in a sentence carries its zone's short name ("09:12 GMT"), as the board's plan line does;
// an axis tick of the humidity chart keeps its bare time, since its axis already says "warehouse time".
import { readFileSync } from 'node:fs';
import { resolve } from 'node:path';
import { describe, expect, it } from 'vitest';
import { chartLabel } from '@/panels/humidity/ReadingsChart';
import type { WeatherStatus } from '@/panels/humidity/status';
import { notesOf } from '@/panels/shortage/ProductRecord';
import { zonedDecided } from '@/panels/shortage/afterWords';
import * as R from '@/panels/shortage/receiptWords';

const source = (path: string) => readFileSync(resolve(process.cwd(), 'src', 'panels', path), 'utf8');
const calls = (text: string, name: string) => (text.match(new RegExp(`\\b${name}\\(`, 'g')) ?? []).length;

describe('a zone on every stamp a person reads', () => {
  it('leaves no bare clockTime or clockSeconds in the files whose sentences carry a time', () => {
    for (const file of [
      'shortage/ShortagePanel.tsx',
      'shortage/DecisionArea.tsx',
      'shortage/ReceiptDialog.tsx',
      'shortage/FixBlock.tsx',
      'tasks/parts.tsx',
      'tasks/DecisionForm.tsx',
      'tasks/PackingForm.tsx',
      'tasks/TaskView.tsx',
      'tasks/TasksView.tsx',
    ]) {
      const text = source(file);
      expect([file, calls(text, 'clockTime'), calls(text, 'clockSeconds')]).toEqual([file, 0, 0]);
    }
    // The product's record: one clockSeconds, inside the helper that puts the zone after it.
    const record = source('shortage/ProductRecord.tsx');
    expect(calls(record, 'clockTime')).toBe(0);
    expect(calls(record, 'clockSeconds')).toBe(1);
    expect(record).toMatch(/`\$\{clockSeconds\(instant, timeZone\)\} \$\{zoneName\(instant, timeZone\)\}`/);
    // The chart: one clockTime, its axis tick's.
    const chart = source('humidity/ReadingsChart.tsx');
    expect(calls(chart, 'clockTime')).toBe(1);
    expect(chart).toMatch(
      /className="hum-axis"[^]*?\{`\$\{partsIn\(t\.at, timeZone\)\.weekday\} \$\{clockTime\(t\.at, timeZone\)\}`\}/,
    );
  });

  it("names the zone after the product record's read time", () => {
    const record = {
      simulated: false,
      productIssueUid: 'X-1',
      answered: false,
      readAt: '2026-12-11T09:12:05Z',
    };
    expect(notesOf(record as unknown as Parameters<typeof notesOf>[0], false, 'Europe/London')[0]).toBe(
      'Supply Chain Orchestrator did not answer within 5 seconds. Shown: its record as read at 09:12:05 GMT.',
    );
  });

  it("names the zone after each end of the humidity chart's label", () => {
    const status = {
      threshold: 80,
      episode: null,
      readings: [
        { observedAt: '2026-12-09T09:00:00Z', relativeHumidity: 70 },
        { observedAt: '2026-12-09T10:00:00Z', relativeHumidity: 72 },
      ],
    } as unknown as WeatherStatus;
    expect(chartLabel(status, 'Europe/London')).toMatch(
      /from 09:00 GMT Wed to 10:00 GMT Wed, warehouse time;/,
    );
  });

  it("names the zone after the answer's decided sentence and the time a shipment was received", () => {
    expect(zonedDecided('Decided 09:12: ask the dock.', '2026-12-11T09:12:00Z', 'Europe/London')).toBe(
      'Decided 09:12 GMT: ask the dock.',
    );
    expect(R.alreadyReceived('10:42 GMT')).toContain('received at 10:42 GMT.');
  });
});
