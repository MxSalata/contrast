import { describe, expect, it } from 'vitest';
import { assignHues, HUE_ORDER, hueVar, mayNeighbour, NEVER_NEIGHBOURS } from './hues';

describe('identity hues', () => {
  it('orders the hues so that no two neighbours fail the separation check', () => {
    for (let i = 1; i < HUE_ORDER.length; i += 1)
      expect(mayNeighbour(HUE_ORDER[i - 1], HUE_ORDER[i]), `${HUE_ORDER[i - 1]} beside ${HUE_ORDER[i]}`).toBe(
        true,
      );
  });

  it('refuses the three failing pairs either way round, and a hue beside itself', () => {
    for (const [a, b] of NEVER_NEIGHBOURS) {
      expect(mayNeighbour(a, b)).toBe(false);
      expect(mayNeighbour(b, a)).toBe(false);
    }
    expect(mayNeighbour('cyan', 'cyan')).toBe(false);
    expect(mayNeighbour('gray', 'gray')).toBe(true);
  });

  it('assigns hues in order, never cycled: past the fifth everything is gray', () => {
    const got = assignHues(['a', 'b', 'c', 'd', 'e', 'f', 'g']);
    expect(Object.values(got)).toEqual(['cyan', 'indigo', 'pink', 'violet', 'teal', 'gray', 'gray']);
    const values = Object.values(got);
    for (let i = 1; i < values.length; i += 1) expect(mayNeighbour(values[i - 1], values[i])).toBe(true);
  });

  it('names the token', () => {
    expect(hueVar('violet')).toBe('var(--kit-hue-violet)');
  });
});
