import { describe, expect, it } from 'vitest';
import { TONE_COLOURS, TONE_ICONS, toneText } from './tone';
import {
  CHECK_STATES,
  checkCounts,
  checksOutcome,
  checkState,
  humanize,
  JOB_STATES,
  jobState,
  lookup,
  plural,
} from './status';

const check = (result: string, reason_code = '') => ({ result, reason_code });

describe('tones', () => {
  it('gives each of the five tones a Mantine colour, an icon and a text token', () => {
    expect(Object.keys(TONE_COLOURS).sort()).toEqual([
      'attention',
      'blocking',
      'info',
      'neutral',
      'positive',
    ]);
    expect(Object.keys(TONE_ICONS).sort()).toEqual(Object.keys(TONE_COLOURS).sort());
    expect(toneText('blocking')).toBe('var(--mantine-color-red-text)');
  });
});

describe('status tables', () => {
  it('keeps green for a verified effect only: done is neutral, a person needed is attention', () => {
    expect(jobState('verified').tone).toBe('positive');
    expect(jobState('done').tone).toBe('neutral');
    expect(jobState('needs_review').tone).toBe('attention');
    expect(jobState('failed').tone).toBe('blocking');
    expect(Object.values(JOB_STATES).filter((x) => x.tone === 'positive')).toHaveLength(1);
  });

  it('shows a value the table does not know, neutral and in plain words', () => {
    expect(lookup(JOB_STATES, 'waiting_on_upstream')).toMatchObject({
      tone: 'neutral',
      label: 'Waiting on upstream',
    });
    expect(lookup(JOB_STATES, 'toString').label).toBe('Tostring');
    expect(humanize('')).toBe('');
    expect(plural(1, 'item')).toBe('1 item');
    expect(plural(3, 'entry', 'entries')).toBe('3 entries');
  });

  it('gives every status an icon, so its meaning survives without colour', () => {
    for (const st of [...Object.values(JOB_STATES), ...Object.values(CHECK_STATES)])
      expect(st.icon, st.label).toBeDefined();
  });
});

describe('checks', () => {
  it('tells a passed check from one that does not apply, and an unknown from a block', () => {
    expect(checkState(check('pass', 'MATCHES'))).toBe('passed');
    expect(checkState(check('pass', 'NOT_APPLICABLE'))).toBe('not_applicable');
    expect(checkState(check('pass', 'NO_TARGET'), ['NO_TARGET'])).toBe('not_applicable');
    expect(checkState(check('block', 'STALE'))).toBe('blocked');
    expect(checkState(check('error'))).toBe('unknown');
  });

  it('counts only the applicable checks as passed, and lets an unknown block', () => {
    const checks = [check('pass', 'NOT_APPLICABLE'), check('pass', 'OK'), check('pass', 'OK')];
    expect(checkCounts(checks)).toBe('2 passed, 1 not applicable');
    expect(checksOutcome(checks).tone).toBe('positive');
    expect(checksOutcome([...checks, check('error')])).toMatchObject({ tone: 'blocking', label: 'Blocked' });
    expect(checksOutcome([check('pass', 'NOT_APPLICABLE')])).toMatchObject({ tone: 'neutral' });
    expect(checksOutcome([]).hint).toBe('No checks');
  });
});
