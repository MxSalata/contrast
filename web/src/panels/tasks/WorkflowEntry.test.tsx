// The header's entry to the workflow view as a button: the page's button shape, filled and outlined apart from the
// rules' chips, with hover, pressed and focus states, the word, and the count as a badge of a steady width.
import { readFileSync } from 'node:fs';
import { join } from 'node:path';
import { screen, waitFor, within } from '@testing-library/react';
import { afterEach, describe, expect, it, vi } from 'vitest';
import { listTasks } from '@/api/client';
import type { Task } from '@/api/types';
import { renderPage } from '@/test/app';
import * as T from './words';

afterEach(() => {
  vi.unstubAllGlobals();
  window.location.hash = '';
  localStorage.clear();
});

const css = (file: string) => readFileSync(join(process.cwd(), 'src', file), 'utf8');

/** The declarations of the first rule whose selector is exactly `selector`. */
function rule(sheet: string, selector: string): string {
  const at = sheet.indexOf(`\n${selector} {`);
  expect(at, `${selector} has a rule`).toBeGreaterThanOrEqual(0);
  return sheet.slice(at, sheet.indexOf('}', at));
}

describe("the header's workflow entry", () => {
  it('draws the icon, the word and the count inside one link', async () => {
    renderPage('#/');
    await waitFor(() => expect(screen.getByTestId('workflow-count')).toHaveTextContent('2'), {
      timeout: 20_000,
    });
    const entry = screen.getByTestId('workflow-entry');
    expect(entry.tagName).toBe('A');
    expect(entry).toHaveClass('tasks-entry');
    expect(entry.querySelector('svg.tasks-entry-icon')).not.toBeNull();
    expect(within(entry).getByText('Workflow')).toHaveClass('tasks-entry-word');
    expect(within(entry).getByTestId('workflow-count')).toHaveClass('tasks-entry-count');
  }, 60_000);

  it("is a button of the page's shape, filled and outlined, unlike the chips' pill", () => {
    const tasks = css('panels/tasks/tasks.css');
    const entry = rule(tasks, '.tasks-entry');
    expect(entry).toContain('border-radius: var(--mantine-radius-md)');
    expect(entry).toContain('background: var(--entry-bg)');
    expect(entry).toContain('border: var(--kit-border-width, 1px) solid var(--entry-bd)');
    expect(entry).toContain('font-weight: 600');
    expect(entry).toContain('min-height: 30px');
    const header = css('panels/header/header.css');
    expect(rule(header, '.header-rule')).toContain('border-radius: 999px');
    // A fact of the rules line has no fill and no edge, never the accent the entry is outlined in.
    const fact = rule(header, '.header-rules > .header-rule');
    expect(fact).toContain('background: none');
    expect(fact).toContain('border: 0');
    expect(fact).not.toContain('primary');
    // Its own states: a hover, a pressed state and a focus ring.
    expect(rule(tasks, '.tasks-entry:hover')).toContain('background: var(--entry-bg-hover)');
    expect(rule(tasks, '.tasks-entry:active')).toContain('background: var(--entry-bg-pressed)');
    expect(rule(tasks, '.tasks-entry:focus-visible')).toContain('outline: 2px solid');
  });

  it("is outlined in the accent at every width, as the tour's button is filled with it, and tinted with it under the pointer", () => {
    const tasks = css('panels/tasks/tasks.css');
    // A declaration the formatter wrapped over several lines, read as one line.
    const flat = (text: string) => text.replace(/\s+/g, ' ').replace(/\( /g, '(').replace(/ \)/g, ')');
    const entry = flat(rule(tasks, '.tasks-entry'));
    expect(entry).toContain('--entry-bd: var(--mantine-primary-color-filled);');
    expect(entry).toContain(
      '--entry-bg-hover: color-mix(in srgb, var(--mantine-primary-color-filled) 12%, var(--mantine-color-gray-1));',
    );
    expect(entry).toContain(
      '--entry-bg-pressed: color-mix(in srgb, var(--mantine-primary-color-filled) 16%, var(--mantine-color-gray-1));',
    );
    const dark = flat(rule(tasks, ":root[data-mantine-color-scheme='dark'] .tasks-entry"));
    expect(dark).toContain(
      '--entry-bg-hover: color-mix(in srgb, var(--mantine-primary-color-filled) 16%, var(--mantine-color-dark-6));',
    );
    expect(dark).toContain(
      '--entry-bg-pressed: color-mix(in srgb, var(--mantine-primary-color-filled) 10%, var(--mantine-color-dark-7));',
    );
    // The outline is set once for both schemes and every width; only high contrast draws it in the text colour.
    expect(tasks.match(/--entry-bd:/g)).toHaveLength(2);
    expect(rule(tasks, ":root[data-kit-contrast='high'] .tasks-entry")).toContain(
      '--entry-bd: currentColor;',
    );
  });

  it('keeps the badge as wide for one figure as for two, so the button does not move when the count changes', () => {
    const count = rule(css('panels/tasks/tasks.css'), '.tasks-entry-count');
    expect(count).toContain('font-variant-numeric: tabular-nums');
    expect(count).toContain('box-sizing: border-box');
    // Two figures of 12 px tabular digits (about 7 px each), 3 px of padding a side and the border fit in 1.5rem, so
    // the button without its word stays 62 px wide, as the entry was, and the header's rows stay as they were.
    expect(count).toContain('min-width: 1.5rem');
    expect(count).toContain('padding: 1px 3px');
  });

  it('shows the word from 85em (1360 px), where the header keeps its height with it, and on a phone', () => {
    const tasks = css('panels/tasks/tasks.css');
    const hidden = tasks.indexOf(
      '@media (min-width: 48.0625em) and (max-width: 84.9375em) {\n  .tasks-entry-word {',
    );
    expect(hidden).toBeGreaterThanOrEqual(0);
    expect(tasks.match(/\.tasks-entry-word \{/g)).toHaveLength(1);
  });
});

describe('what the count holds', () => {
  const task = (kind: Task['kind'], roleLabel: string, readOnly = false, title = '') =>
    ({ kind, roleLabel, readOnly, title }) as Pick<Task, 'kind' | 'readOnly' | 'roleLabel' | 'title'>;

  it('names each decision by what it is about, and the rest by kind with the role each is routed to', () => {
    expect(
      T.whatWaits([
        task('shortage_decision', 'Warehouse manager', false, 'Candy canes short: 3 due now blocked'),
        task(
          'humidity_decision',
          'Warehouse manager',
          false,
          'Damp spell of 3 hours, peak 71%: inspect or dismiss',
        ),
        task('packing', 'Packer'),
        task('packing', 'Packer'),
        task('inspection', 'Warehouse manager'),
        task('inspection', 'Warehouse manager', true),
      ]),
    ).toBe(
      '2 tasks wait for a decision: candy canes and the damp spell. 2 packing tasks wait for the packer. 1 inspection waits for the warehouse manager.',
    );
    expect(
      T.whatWaits([
        task('shortage_decision', 'Warehouse manager', false, 'Candy canes short: 193 orders blocked'),
      ]),
    ).toBe('1 task waits for a decision: candy canes.');
    expect(T.decisionSubject({ kind: 'shortage_decision', title: 'Shortage of PART001' })).toBe('PART001');
    // A capitalised first word is lowered inside the sentence; a part id keeps its letters.
    expect(T.decisionSubject({ kind: 'shortage_decision', title: 'PART001 short: 2 due now blocked' })).toBe(
      'PART001',
    );
    expect(
      T.whatWaits([
        task('inspection', 'Warehouse manager', true),
        task('inspection', 'Warehouse manager', true),
      ]),
    ).toBe('Nothing to answer on this page.');
    // A read-only copy of a task is neither counted nor named.
    expect(T.whatWaits([task('packing', 'Packer', true)])).toBe('Nothing to answer on this page.');
    expect(T.whatWaits([])).toBe('Nothing to answer on this page.');
  });

  it("says the entry's count once, holding the entry's visible words", () => {
    const decisions = [
      task('shortage_decision', 'Warehouse manager', false, 'Candy canes short: 3 due now blocked'),
      task(
        'humidity_decision',
        'Warehouse manager',
        false,
        'Damp spell of 3 hours, peak 71%: inspect or dismiss',
      ),
    ];
    expect(T.entryName(decisions)).toBe(
      'Workflow: 2 tasks wait for a decision: candy canes and the damp spell.',
    );
    expect(T.entryName([task('packing', 'Packer'), task('packing', 'Packer')])).toBe(
      'Workflow: 2 packing tasks wait for the packer.',
    );
    // Tasks of several kinds: the whole count first, as the entry shows it, then each kind's own count.
    expect(
      T.entryName([...decisions, task('packing', 'Packer'), task('inspection', 'Warehouse manager', true)]),
    ).toBe(
      'Workflow: 3 tasks wait in all. 2 tasks wait for a decision: candy canes and the damp spell. 1 packing task waits for the packer.',
    );
    // With punctuation set aside, as the header's accessibility check reads it, the name holds "Workflow 3".
    const plain = (s: string) => s.replace(/[^\p{L}\p{N} ]/gu, '').replace(/\s+/g, ' ');
    for (const open of [decisions, [...decisions, task('packing', 'Packer')]])
      expect(` ${plain(T.entryName(open))} `).toContain(` Workflow ${open.length} `);
  });

  it('is said with the entry, from the same read as its count', async () => {
    renderPage('#/');
    await waitFor(() => expect(screen.getByTestId('workflow-count')).toHaveTextContent('2'), {
      timeout: 20_000,
    });
    const items = (await listTasks()).items;
    const entry = screen.getByRole('link', { name: T.entryName(items) });
    expect(entry).toHaveAccessibleDescription(T.workflowHint(items));
    expect(T.entryName(items)).toMatch(/^Workflow: 2 tasks wait for a decision: candy canes/);
    expect(T.workflowHint(items)).toMatch(
      /^2 tasks wait for a decision: candy canes.*\. Contrast's page of /,
    );
  }, 60_000);
});
