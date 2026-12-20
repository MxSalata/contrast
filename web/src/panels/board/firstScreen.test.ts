// The first card's sizes, read from its style sheet: on a laptop-wide window the line under the shortage is in the
// page's body size with its one line of room kept at that size, and the shortage list's place keeps the room of both
// lines until the list comes; narrower windows and phones keep the smaller line.
import { readFileSync } from 'node:fs';
import { join } from 'node:path';
import { describe, expect, it } from 'vitest';

const sheet = readFileSync(join(process.cwd(), 'src', 'panels', 'board', 'firstScreen.css'), 'utf8');
const base = readFileSync(join(process.cwd(), 'src', 'app.css'), 'utf8');

/** The body of the media block that opens with `query`. */
function block(css: string, query: string): string {
  const at = css.indexOf(`@media ${query} {`);
  expect(at, `${query} has a block`).toBeGreaterThanOrEqual(0);
  let depth = 0;
  for (let i = css.indexOf('{', at); i < css.length; i += 1) {
    if (css[i] === '{') depth += 1;
    if (css[i] === '}') depth -= 1;
    if (depth === 0) return css.slice(at, i + 1);
  }
  return css.slice(at);
}

/**
 * The declarations of the one rule whose whole selector is `selector` in `css`. A rule that only ends in it (a
 * descendant selector) is not taken, and a second rule for it fails the test, so it never reads the wrong one.
 */
function rule(css: string, selector: string): Record<string, string> {
  const escaped = selector.replace(/[.*+?^${}()|[\]\\]/g, '\\$&');
  const starts = [...css.matchAll(new RegExp(`^[ \\t]*${escaped} \\{`, 'gm'))].map((m) => m.index ?? -1);
  expect(starts, `${selector} has one rule`).toHaveLength(1);
  const at = starts[0] ?? -1;
  const body = css.slice(css.indexOf('{', at) + 1, css.indexOf('}', at));
  return Object.fromEntries(
    body
      .split(';')
      .map((d) => d.trim())
      .filter(Boolean)
      .map((d) => [d.slice(0, d.indexOf(':')).trim(), d.slice(d.indexOf(':') + 1).trim()]),
  );
}

describe("the first card's line under the shortage", () => {
  const wide = block(sheet, '(min-width: 75em)');

  it('takes the body size on a laptop-wide window, as large as the shortage line above it, with its room at that size', () => {
    const trade = rule(wide, '.app-home .app-shortage-trade');
    expect(trade['font-size']).toBe('0.9375rem');
    expect(trade['line-height']).toBe('1.35');
    expect(trade['min-height']).toBe('calc(0.9375rem * 1.35)');
    // The shortage's own line, above it: the same size and line height.
    const line = rule(base, '.app-shortage-line');
    expect(line['font-size']).toBe('0.9375rem');
    expect(line['line-height']).toBe('1.35');
  });

  it("keeps the room of both lines in the shortage list's place until the list comes", () => {
    expect(rule(wide, '.app-home .app-shortage-wait')['min-height']).toBe('calc(0.9375rem * 1.35 * 2)');
  });

  it('leaves a phone the smaller line', () => {
    const phone = block(sheet, '(max-width: 36em)');
    expect(rule(phone, '.app-home .app-shortage-trade')['min-height']).toBe('calc(0.8125rem * 1.45)');
    expect(phone).not.toContain('font-size');
    expect(rule(base, '.app-shortage-trade')['font-size']).toBe('0.8125rem');
  });
});
