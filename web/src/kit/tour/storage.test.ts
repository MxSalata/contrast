import { afterEach, describe, expect, it, vi } from 'vitest';
import { APP_SLUG } from '../config';
import { initialProgress } from './controller';
import { TEST_TOUR as T } from './fixtures';
import { createTourStorage, tourKey, WELCOME_SNOOZE_MS } from './storage';

const INITIAL = initialProgress(T);

afterEach(() => {
  vi.restoreAllMocks();
  localStorage.clear();
});

describe('the tour storage', () => {
  it('derives its key from the app slug', () => {
    expect(tourKey()).toBe(`${APP_SLUG}:tour:main:v1`);
    expect(tourKey('example')).toBe(`${APP_SLUG}:tour:example:v1`);
    expect(createTourStorage().key).toBe(tourKey());
  });

  it('keeps the progress under its key, and nothing else', () => {
    const s = createTourStorage(tourKey('t'));
    const p = { ...INITIAL, route: 'all', at: 'c/one', completed: ['a'] };
    s.save(p);
    const stored = JSON.parse(localStorage.getItem(s.key)!);
    expect(stored).toEqual(p);
    expect(Object.keys(stored).sort()).toEqual(['at', 'completed', 'dismissed', 'route', 'version']);
    expect(createTourStorage(tourKey('t')).load(T)).toEqual(p);
  });

  it('starts afresh from a damaged or older value', () => {
    const s = createTourStorage(tourKey('t'));
    localStorage.setItem(s.key, '{not json');
    expect(s.load(T)).toEqual(INITIAL);
    localStorage.setItem(s.key, JSON.stringify({ ...INITIAL, version: 0 }));
    expect(s.load(T)).toEqual(INITIAL);
  });

  it('falls back to memory when storage refuses, and forgets it on sign-out', () => {
    const s = createTourStorage(tourKey('t'));
    vi.spyOn(Storage.prototype, 'setItem').mockImplementation(() => {
      throw new DOMException('denied', 'SecurityError');
    });
    vi.spyOn(Storage.prototype, 'getItem').mockImplementation(() => {
      throw new DOMException('denied', 'SecurityError');
    });
    const p = { ...INITIAL, dismissed: true };
    expect(() => s.save(p)).not.toThrow();
    expect(s.load(T)).toEqual(p);
    s.forget();
    expect(s.load(T)).toEqual(INITIAL);
  });

  it('keeps Explore on my own for the visit on the device, so a reload does not welcome again', () => {
    const s = createTourStorage(tourKey('t'));
    const now = Date.parse('2026-11-08T15:00:00Z');
    expect(s.welcomeSnoozed(now)).toBe(false);
    s.snoozeWelcome(now);
    expect(localStorage.getItem(s.snoozeKey)).toBe(String(now));
    // A reload, or a second tab, reads it from the device
    expect(createTourStorage(tourKey('t')).welcomeSnoozed(now + 60_000)).toBe(true);
    // A later visit is welcomed again
    expect(s.welcomeSnoozed(now + WELCOME_SNOOZE_MS)).toBe(false);
    // A damaged value puts nothing off
    localStorage.setItem(s.snoozeKey, 'soon');
    expect(s.welcomeSnoozed(now)).toBe(false);
  });

  it('keeps Explore on my own for the page when storage refuses', () => {
    const s = createTourStorage(tourKey('t'));
    vi.spyOn(Storage.prototype, 'setItem').mockImplementation(() => {
      throw new Error('refused');
    });
    vi.spyOn(Storage.prototype, 'getItem').mockImplementation(() => {
      throw new Error('refused');
    });
    const now = Date.now();
    s.snoozeWelcome(now);
    expect(s.welcomeSnoozed(now + 1)).toBe(true);
    s.forget();
    expect(s.welcomeSnoozed(now + 1)).toBe(false);
  });
});
