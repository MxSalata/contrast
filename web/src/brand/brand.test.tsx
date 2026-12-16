import { render } from '@testing-library/react';
import { execFileSync } from 'node:child_process';
import { readFileSync } from 'node:fs';
import { describe, expect, it } from 'vitest';
import { BRAND } from './brand';
import { BrandMark } from './BrandMark';

// Vitest runs in web/ (the folder that holds package.json).
const web = process.cwd();

describe('the brand layer', () => {
  it('keeps every generated copy in step with brand.json (npm run brand rewrites them)', () => {
    const out = execFileSync(process.execPath, ['scripts/brand.mjs', '--check'], {
      cwd: web,
      encoding: 'utf8',
    });
    expect(out).toContain('match');
  });

  it('draws the mark from brand.json, with gradient ids unique to each instance', () => {
    const { container } = render(
      <>
        <BrandMark />
        <BrandMark title="Home" />
      </>,
    );
    const ids = [...container.querySelectorAll('linearGradient')].map((g) => g.id);
    expect(new Set(ids).size).toBe(4);
    const stops = [...container.querySelectorAll('stop')].map((s) => s.getAttribute('stop-color'));
    expect(stops).toContain(BRAND.mark.blades.from);
    expect(stops).toContain(BRAND.mark.tile.from);
    expect(container.querySelectorAll('path')).toHaveLength(BRAND.mark.paths.length * 2);
    expect(container.querySelector('svg[role="img"]')?.getAttribute('aria-label')).toBe('Home');
  });

  it('puts the same geometry in the favicon', () => {
    const favicon = readFileSync(`${web}/public/favicon.svg`, 'utf8');
    for (const d of BRAND.mark.paths) expect(favicon).toContain(d);
  });
});
