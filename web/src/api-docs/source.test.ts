import { readdirSync, readFileSync, statSync } from 'node:fs';
import { join, sep } from 'node:path';
import { describe, expect, it } from 'vitest';

// The page's own files, as they are bundled: every source of the folder except the tests and their helpers.
const folder = __dirname;
const sources = readdirSync(folder)
  .filter((f) => /\.(ts|tsx|css|html)$/.test(f) && !/\.test\.tsx?$/.test(f) && !/^test-|\.d\.ts$/.test(f))
  .map((f) => ({ name: f, text: readFileSync(join(folder, f), 'utf8') }));

// What the build emits into web/dist/api-docs/ (committed), every file of the folder and below.
const emittedDir = join(folder, '..', '..', 'dist', 'api-docs');
const emitted = (readdirSync(emittedDir, { recursive: true }) as string[])
  .filter((f) => statSync(join(emittedDir, f)).isFile())
  .map((f) => ({
    name: `dist/api-docs/${f.split(sep).join('/')}`,
    text: readFileSync(join(emittedDir, f), 'utf8'),
  }));

describe('the API page sources', () => {
  it('are read', () => {
    expect(sources.map((s) => s.name)).toEqual(
      expect.arrayContaining([
        'ApiDocsPage.tsx',
        'describe.ts',
        'send.ts',
        'words.ts',
        'api-docs.css',
        'index.html',
      ]),
    );
  });

  it('write no markup from text, evaluate no code and set no inline style', () => {
    const forbidden = [
      /\beval\s*\(/,
      /new\s+Function\b/,
      /innerHTML/,
      /outerHTML/,
      /insertAdjacentHTML/,
      /dangerouslySetInnerHTML/,
      /\bstyle=\{/,
      /\bstyle="/,
      /<style/,
    ];
    for (const { name, text } of sources)
      for (const pattern of forbidden) expect(pattern.test(text), `${name} holds ${pattern}`).toBe(false);
  });

  it('read no cookie and store nothing in the browser; only the colour scheme is read from local storage', () => {
    for (const { name, text } of sources) {
      for (const pattern of [
        /document\.cookie/,
        /sessionStorage/,
        /indexedDB/,
        /\.(setItem|removeItem|clear)\(/,
      ])
        expect(pattern.test(text), `${name} holds ${pattern}`).toBe(false);
      const reads = text.match(/localStorage\b[.\w]*/g) ?? [];
      if (name === 'scheme.ts') expect(reads).toEqual(['localStorage.getItem']);
      else expect(reads, `${name} uses local storage`).toEqual([]);
    }
  });

  it('name no application, as written and as built: its name, address, first call, stored scheme and mark come from the description', () => {
    expect(emitted.map((f) => f.name)).toEqual(
      expect.arrayContaining(['dist/api-docs/index.html', 'dist/api-docs/color-scheme.js']),
    );
    for (const { name, text } of [...sources, ...emitted]) {
      expect(/contrast/i.test(text), `${name} names the application`).toBe(false);
      expect(/getNextLot|\/api\/v1/.test(text), `${name} names one of its calls`).toBe(false);
    }
    // The built early script reads nothing an application stores: only the system's scheme.
    const early = emitted.find((f) => f.name === 'dist/api-docs/color-scheme.js')!.text;
    expect(early).not.toMatch(/localStorage|sessionStorage|cookie/);
    expect(early).toMatch(/prefers-color-scheme: dark/);
  });
});
