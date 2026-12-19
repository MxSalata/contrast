// The phone's stylesheet changes nothing on a wider screen: every rule in it sits inside a media query that matches
// only at 36em (576 px) or narrower, and every selector starts at :root, so it wins whichever stylesheet loads later.
import { readFileSync } from 'node:fs';
import { resolve } from 'node:path';
import postcss, { type AtRule, type Rule } from 'postcss';
import { describe, expect, it } from 'vitest';

const css = () => readFileSync(resolve(process.cwd(), 'src/phone-fit.css'), 'utf8');

/** The widest screen, in em, at which a media query's condition can hold; Infinity when nothing bounds it. */
function widest(params: string): number {
  return Math.min(
    ...params.split(',').map((query) => {
      const max = /max-width:\s*([\d.]+)(em|px)/.exec(query);
      if (!max) return Number.POSITIVE_INFINITY;
      return max[2] === 'px' ? Number(max[1]) / 16 : Number(max[1]);
    }),
  );
}

describe('phone-fit.css', () => {
  const root = postcss.parse(css());
  const rules: Rule[] = [];
  root.walkRules((r) => {
    rules.push(r);
  });

  it('holds rules for the Workflow filter, the board, the shortage view and the release review', () => {
    const selectors = rules.map((r) => r.selector).join('\n');
    for (const name of [
      '.mantine-SegmentedControl-label',
      '.board-tabs',
      '.board-fold-content',
      '.sh-jumps',
      '.release-review-expires',
    ])
      expect(selectors).toContain(name);
  });

  it('puts every rule inside a media query of 36em or narrower', () => {
    expect(rules.length).toBeGreaterThan(0);
    for (const rule of rules) {
      const queries: AtRule[] = [];
      for (let p = rule.parent; p && p.type !== 'root'; p = p.parent)
        if (p.type === 'atrule') queries.push(p as AtRule);
      expect(queries.length, `${rule.selector} is inside a media query`).toBeGreaterThan(0);
      for (const q of queries) expect(q.name, `${rule.selector}`).toBe('media');
      expect(
        Math.min(...queries.map((q) => widest(q.params))),
        `${rule.selector} only at 36em or narrower`,
      ).toBeLessThanOrEqual(36);
    }
  });

  it('starts every selector at :root and sets no Mantine variable', () => {
    for (const rule of rules) for (const s of rule.selectors) expect(s.startsWith(':root '), s).toBe(true);
    root.walkDecls((d) => {
      expect(d.prop.startsWith('--'), `${d.prop} is a property, not a variable`).toBe(false);
    });
  });

  it("has no layer, so it is drawn over Mantine's layered styles", () => {
    root.walkAtRules((a) => {
      expect(a.name).not.toBe('layer');
    });
  });
});
