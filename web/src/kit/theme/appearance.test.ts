import { act, renderHook } from '@testing-library/react';
import { afterEach, beforeEach, describe, expect, it } from 'vitest';
import { APPEARANCE_KEY, APP_SLUG, ATTR, COLOR_SCHEME_KEY } from '@/kit/config';
import { useAppearance } from './appearance';
import { earlyScript } from './early';
import { useApplyAppearance } from './useApplyAppearance';

/** Runs the early script as index.html would, before the bundle. */
const runEarly = () => new Function(earlyScript())();
const root = document.documentElement;
const clear = () => {
  for (const a of [...Object.values(ATTR), 'data-mantine-color-scheme']) root.removeAttribute(a);
};

describe('the appearance store and the early script', () => {
  beforeEach(() => {
    localStorage.clear();
    clear();
    useAppearance.setState({ contrast: 'auto', palette: 'default', detail: 'plain' });
  });
  afterEach(clear);

  it('derives the storage key from the app slug', () => {
    expect(APPEARANCE_KEY).toBe(`${APP_SLUG}.appearance`);
  });

  it('reads what the store writes: the same key, the same fields, the same attributes', () => {
    act(() => {
      useAppearance.getState().setContrast('high');
      useAppearance.getState().setPalette('pastel');
    });
    expect(JSON.parse(localStorage.getItem(APPEARANCE_KEY)!).state).toMatchObject({
      contrast: 'high',
      palette: 'pastel',
    });
    localStorage.setItem(COLOR_SCHEME_KEY, 'dark');
    runEarly();
    expect(root.getAttribute(ATTR.contrast)).toBe('high');
    expect(root.getAttribute(ATTR.palette)).toBe('pastel');
    expect(root.getAttribute('data-mantine-color-scheme')).toBe('dark');
  });

  it('writes on <html> the attributes the early script set, so the first paint and the app agree', () => {
    act(() => {
      useAppearance.getState().setContrast('normal');
      useAppearance.getState().setPalette('pastel');
    });
    runEarly();
    const early = { c: root.getAttribute(ATTR.contrast), p: root.getAttribute(ATTR.palette) };
    clear();
    renderHook(() => useApplyAppearance());
    expect({ c: root.getAttribute(ATTR.contrast), p: root.getAttribute(ATTR.palette) }).toEqual(early);
  });

  it('falls back to light, normal contrast and the default palette with nothing stored', () => {
    runEarly();
    expect(root.getAttribute('data-mantine-color-scheme')).toBe('light');
    expect(root.getAttribute(ATTR.contrast)).toBe('normal');
    expect(root.getAttribute(ATTR.palette)).toBe('default');
  });

  it('survives storage that is not JSON', () => {
    localStorage.setItem(APPEARANCE_KEY, '{not json');
    expect(runEarly).not.toThrow();
  });
});
