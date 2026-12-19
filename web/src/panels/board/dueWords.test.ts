import { describe, expect, it } from 'vitest';
import { createMockApi } from '@/devmock/api';
import { reference } from '@/devmock/reference';
import { dueCell, dueText, dueTitle, inDays, overdueBy } from './dueWords';

const P = '2026-12-11';
const open = (date: string) => dueCell(date, P, false);

describe("the date cell, counted from the snapshot's day", () => {
  it('says how many days overdue a past date is, with its day and month', () => {
    expect(open('2026-12-05')).toEqual({
      when: 'overdue',
      words: '6 days overdue',
      date: '5 Dec',
      title: "Sat 5 Dec 2026, 6 days before the snapshot's day",
    });
    expect(open('2026-12-10')).toMatchObject({ when: 'overdue', words: '1 day overdue', date: '10 Dec' });
    expect(open('2026-12-10').title).toBe("Thu 10 Dec 2026, 1 day before the snapshot's day");
    expect(dueText(open('2026-12-05'))).toBe('6 days overdue · 5 Dec');
  });

  it('calls the snapshot\'s day Today, the next Tomorrow, and the rest of the week "In n days"', () => {
    expect(open('2026-12-11')).toEqual({
      when: 'today',
      words: 'Today',
      date: '11 Dec',
      title: "Fri 11 Dec 2026, the snapshot's day",
    });
    expect(dueText(open('2026-12-11'))).toBe('Today · 11 Dec');
    expect(open('2026-12-12')).toMatchObject({ when: 'soon', words: 'Tomorrow', date: '12 Dec' });
    expect(open('2026-12-12').title).toBe("Sat 12 Dec 2026, 1 day after the snapshot's day");
    expect(open('2026-12-13')).toMatchObject({ when: 'soon', words: 'In 2 days' });
    expect(open('2026-12-14')).toMatchObject({ when: 'soon', words: 'In 3 days', date: '14 Dec' });
    expect(open('2026-12-14').title).toBe("Mon 14 Dec 2026, 3 days after the snapshot's day");
    expect(open('2026-12-18')).toMatchObject({ when: 'soon', words: 'In 7 days' });
  });

  it("writes a date from the eighth day on, with its year only where it is not the snapshot's", () => {
    expect(open('2026-12-19')).toEqual({
      when: 'later',
      words: 'Sat 19 Dec',
      date: '',
      title: "Sat 19 Dec 2026, 8 days after the snapshot's day",
    });
    expect(dueText(open('2026-12-19'))).toBe('Sat 19 Dec');
    expect(open('2027-01-15')).toMatchObject({ when: 'later', words: 'Fri 15 Jan 2027', date: '' });
    expect(open('2027-01-15').title).toBe("Fri 15 Jan 2027, 35 days after the snapshot's day");
    // Across the turn of the year a relative date keeps its year too.
    expect(dueCell('2026-12-30', '2027-01-02', false)).toMatchObject({
      words: '3 days overdue',
      date: '30 Dec 2026',
    });
  });

  it('gives a released order its calendar date, never "overdue"', () => {
    const past = dueCell('2026-12-05', P, true);
    expect(past).toMatchObject({ when: 'released', words: 'Sat 5 Dec', date: '' });
    expect(past.title).toBe("Sat 5 Dec 2026, 6 days before the snapshot's day");
    expect(dueCell('2026-12-11', P, true).words).toBe('Fri 11 Dec');
    expect(dueCell('2026-12-18', P, true).words).toBe('Fri 18 Dec');
    expect(dueCell('2027-01-15', P, true).words).toBe('Fri 15 Jan 2027');
  });

  it('reads a date and time as its date, and writes the date in full before the planning date is known', () => {
    expect(dueCell('2026-12-05 09:00:00', P, false)).toEqual(open('2026-12-05'));
    expect(dueCell('2026-12-05T23:59:00Z', '2026-12-11T00:30:00', false)).toEqual(open('2026-12-05'));
    expect(dueCell('2026-12-11', undefined, false)).toEqual({
      when: null,
      words: 'Fri 11 Dec 2026',
      date: '',
      title: null,
    });
  });

  it("agrees with the board's own due group on every open order of the reference", () => {
    const api = createMockApi();
    const planningDate = reference().planningDate;
    const group = { overdue: 'overdue', today: 'today', next_7_days: 'soon', later: 'later' } as const;
    const rows = api.rows().filter((r) => r.state !== 'released');
    expect(rows.length).toBe(reference().orders.length);
    for (const r of rows)
      expect(dueCell(r.committedShipDate, planningDate, false).when, `queue ${r.position}`).toBe(
        group[r.dueGroup],
      );
  });

  it('writes every word without an em dash, and the counts in words a person reads', () => {
    expect(overdueBy(1)).toBe('1 day overdue');
    expect(overdueBy(45)).toBe('45 days overdue');
    expect(inDays(2)).toBe('In 2 days');
    expect(dueTitle('2026-12-11', 0)).toBe("Fri 11 Dec 2026, the snapshot's day");
    for (let d = -40; d <= 40; d++) {
      const date = new Date(Date.UTC(2026, 11, 11 + d)).toISOString().slice(0, 10);
      for (const released of [false, true]) {
        const c = dueCell(date, P, released);
        expect(`${dueText(c)} ${c.title}`.includes(String.fromCharCode(0x2014))).toBe(false);
      }
    }
  });
});
