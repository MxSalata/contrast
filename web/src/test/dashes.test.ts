import { readdirSync, readFileSync } from 'node:fs';
import { join, relative, resolve } from 'node:path';
import { describe, expect, it } from 'vitest';

/**
 * No en or em dash anywhere in the repository's own text: a hyphen, or other wording. Some registries refuse a
 * module file over one, and the house style has none. The whole repository is walked from its root (web/ is where
 * vitest runs), except what is not its own text: dependencies, builds, test output, caches and vendored files.
 */
const ROOT = resolve(process.cwd(), '..');
const SKIP = new Set([
  'node_modules',
  'dist',
  'dist-mock',
  'www',
  'coverage',
  'test-results',
  'playwright-report',
  'vendor',
  '__pycache__',
]);
const TEXT =
  /\.(tsx?|m?js|cjs|json|md|cls|mac|inc|xml|html|css|ya?ml|toml|conf|template|sh|ps1|svg|txt|py|script|env|example)$|^(Dockerfile|\.[a-z]+ignore)$/;
const DASH = /[\u2013\u2014]/;

function* walk(dir: string): Generator<string> {
  for (const entry of readdirSync(dir, { withFileTypes: true })) {
    if (SKIP.has(entry.name) || entry.name.endsWith('.tsbuildinfo')) continue;
    // Hidden folders are tools' own (.git, a virtualenv, caches), except CI's
    if (entry.isDirectory() && entry.name.startsWith('.') && entry.name !== '.github') continue;
    const path = join(dir, entry.name);
    if (entry.isDirectory()) yield* walk(path);
    else if (entry.isFile() && TEXT.test(entry.name)) yield path;
  }
}

describe('the repository text', () => {
  it('has no en or em dash', () => {
    const found = [...walk(ROOT)].flatMap((file) =>
      readFileSync(file, 'utf8')
        .split('\n')
        .flatMap((line, i) => (DASH.test(line) ? [`${relative(ROOT, file)}:${i + 1}`] : [])),
    );
    expect(found).toEqual([]);
  });
});
