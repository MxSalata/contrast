import { describe, expect, it } from 'vitest';
import {
  back,
  goToChapter,
  initialProgress,
  isProgress,
  next,
  onRoute,
  positionOf,
  skipChapter,
  start,
  stepsIn,
  welcomeDue,
  type TourProgress,
} from './controller';
import { TEST_TOUR as T } from './fixtures';

const INITIAL = initialProgress(T);
const at = (path: string, more: Partial<TourProgress> = {}): TourProgress => ({
  ...INITIAL,
  at: path,
  ...more,
});

describe('the tour controller', () => {
  it('starts on the first route, at no step', () => {
    expect(INITIAL).toEqual({ version: 1, route: 'quick', at: null, completed: [], dismissed: false });
  });

  it('opens the welcome only before the tour was started, finished or dismissed', () => {
    expect(welcomeDue(INITIAL)).toBe(true);
    expect(welcomeDue({ ...INITIAL, dismissed: true })).toBe(false);
    expect(welcomeDue(at('a/one'))).toBe(false);
    expect(welcomeDue({ ...INITIAL, completed: ['a'] })).toBe(false);
  });

  it('counts the route, not the chapter', () => {
    expect(positionOf(T, start(T, INITIAL, 'quick'))).toMatchObject({
      path: 'a/one',
      n: 1,
      m: 3,
      first: true,
    });
    expect(positionOf(T, at('b/two'))).toMatchObject({ n: 3, m: 3, last: true });
    expect(positionOf(T, start(T, INITIAL, 'all'))).toMatchObject({ path: 'a/one', m: 5 });
    // A step that is not on the route in hand is no position
    expect(positionOf(T, at('a/two'))).toBeUndefined();
    expect(start(T, INITIAL, 'nowhere')).toBe(INITIAL);
  });

  it('steps on with Next, finishing a chapter as the route leaves it, and ends after the last', () => {
    let p = at('a/one');
    p = next(T, p);
    expect(p).toMatchObject({ at: 'b/one', completed: ['a'] });
    p = next(T, p);
    expect(p).toMatchObject({ at: 'b/two', completed: ['a'] });
    expect(next(T, p)).toMatchObject({ at: null, dismissed: true, completed: ['a', 'b'] });
  });

  it('steps back across chapters, and not before the first', () => {
    expect(back(T, at('b/one')).at).toBe('a/one');
    expect(back(T, at('a/one')).at).toBe('a/one');
  });

  it('skips to the next chapter on the route, leaving this one unfinished', () => {
    expect(skipChapter(T, at('a/one'))).toMatchObject({ at: 'b/one', completed: [] });
    expect(skipChapter(T, at('b/one'))).toMatchObject({ at: null, dismissed: true, completed: [] });
  });

  it('opens a chapter on the route that has it, else on the first route that does', () => {
    expect(goToChapter(T, at('a/one'), 'b')).toMatchObject({ route: 'quick', at: 'b/one' });
    expect(goToChapter(T, at('a/one'), 'c')).toMatchObject({ route: 'all', at: 'c/one' });
    expect(goToChapter(T, at('a/one'), 'nowhere').at).toBe('a/one');
    expect(stepsIn(T, 'a', 'quick')).toBe(1);
    expect(stepsIn(T, 'a', 'all')).toBe(2);
    expect(stepsIn(T, 'c', 'quick')).toBe(1);
    expect(onRoute(T, 'c', 'quick')).toBe(false);
    expect(onRoute(T, 'c', 'all')).toBe(true);
  });

  it('reads back only the progress of this version, on a route that has the step', () => {
    expect(isProgress(T, INITIAL)).toBe(true);
    expect(isProgress(T, at('b/two'))).toBe(true);
    expect(isProgress(T, { ...INITIAL, version: 2 })).toBe(false);
    expect(isProgress(T, at('a/two'))).toBe(false);
    expect(isProgress(T, { ...INITIAL, route: 'all', at: 'a/two' })).toBe(true);
    expect(isProgress(T, { ...INITIAL, route: 'gone' })).toBe(false);
    expect(isProgress(T, { ...INITIAL, completed: ['no-such-chapter'] })).toBe(false);
    expect(isProgress(T, null)).toBe(false);
  });
});
