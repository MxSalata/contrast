import { describe, expect, it } from 'vitest';
import type { BoardRow } from '@/api/types';
import { canTick, rowsToToggle, shownTicks, tickableShown } from './selectShown';
import { NONE_SELECTABLE_SHOWN, selectShown } from './words';

const row = (orderId: string, state: BoardRow['state'] = 'ready') => ({ orderId, state }) as BoardRow;
const ticks = (...rows: BoardRow[]) => new Map(rows.map((r) => [r.orderId, r]));
const ids = (rows: readonly BoardRow[]) => rows.map((r) => r.orderId);

describe("the heading's box for every order shown", () => {
  const drawn = [
    row('a'),
    row('b', 'short'),
    row('c'),
    row('d', 'no_lasting_stock'),
    row('e'),
    row('f', 'released'),
  ];
  const tickable = tickableShown(drawn);

  it('counts only the orders shown that have a tick box: the ready ones', () => {
    expect(ids(tickable)).toEqual(['a', 'c', 'e']);
    expect(drawn.filter(canTick)).toEqual(tickable);
    expect(tickableShown([row('b', 'short'), row('f', 'released')])).toEqual([]);
  });

  it('shows none, some or all of them ticked, whatever is ticked out of view', () => {
    expect(shownTicks(tickable, ticks())).toBe('none');
    expect(shownTicks(tickable, ticks(row('zz')))).toBe('none');
    expect(shownTicks(tickable, ticks(row('a')))).toBe('some');
    expect(shownTicks(tickable, ticks(row('a'), row('c'), row('zz')))).toBe('some');
    expect(shownTicks(tickable, ticks(row('a'), row('c'), row('e')))).toBe('all');
    expect(shownTicks(tickable, ticks(row('a'), row('c'), row('e'), row('zz')))).toBe('all');
    // With no order to tick there is nothing ticked, and nothing mixed.
    expect(shownTicks([], ticks(row('zz')))).toBe('none');
  });

  it('ticks every one from none, ticks the rest from the mixed state, and unticks only from all ticked', () => {
    expect(ids(rowsToToggle(tickable, ticks()))).toEqual(['a', 'c', 'e']);
    expect(ids(rowsToToggle(tickable, ticks(row('c'))))).toEqual(['a', 'e']);
    expect(ids(rowsToToggle(tickable, ticks(row('a'), row('c'), row('e'))))).toEqual(['a', 'c', 'e']);
  });

  it('never names an order the table does not show', () => {
    const away = ticks(row('zz'), row('yy'));
    expect(ids(rowsToToggle(tickable, away))).toEqual(['a', 'c', 'e']);
    expect(ids(rowsToToggle(tickable, ticks(row('a'), row('c'), row('e'), row('zz'))))).toEqual([
      'a',
      'c',
      'e',
    ]);
    expect(rowsToToggle([], away)).toEqual([]);
  });

  it('carries the count in its name, and says so where none can be ticked', () => {
    expect(selectShown(23)).toBe('Select the 23 shown');
    expect(selectShown(1)).toBe('Select the 1 shown');
    expect(selectShown(1200)).toBe('Select the 1,200 shown');
    expect(NONE_SELECTABLE_SHOWN).toBe('No selectable orders shown');
  });
});
