import { readdirSync, readFileSync } from 'node:fs';
import { join, relative, resolve } from 'node:path';
import { describe, expect, it } from 'vitest';

/**
 * Every style sheet of the page holds only ASCII. A gateway that serves a style sheet without saying it is UTF-8
 * shows any other character as two wrong ones, so a character in `content` is written as its escape ('\B7' for a
 * middle dot). Walks the sources, the public files and the committed build (web/ is where vitest runs).
 */
const WEB = process.cwd();
const FOLDERS = ['src', 'public', 'dist'];
const OUTSIDE_ASCII = /\P{ASCII}/u;

function* styleSheets(dir: string): Generator<string> {
  let entries;
  try {
    entries = readdirSync(dir, { withFileTypes: true });
  } catch {
    return;
  }
  for (const entry of entries) {
    const path = join(dir, entry.name);
    if (entry.isDirectory()) yield* styleSheets(path);
    else if (entry.isFile() && entry.name.endsWith('.css')) yield path;
  }
}

/** Each line of a style sheet that holds a character outside ASCII, as "<file>:<line>: U+<code>". */
const outsideAscii = (name: string, text: string) =>
  text
    .split('\n')
    .flatMap((line, i) =>
      [...line]
        .filter((ch) => OUTSIDE_ASCII.test(ch))
        .map((ch) => `${name}:${i + 1}: U+${ch.codePointAt(0)!.toString(16).toUpperCase().padStart(4, '0')}`),
    );

describe('the style sheets', () => {
  it('finds a character outside ASCII where one is written, and none in its escape', () => {
    expect(outsideAscii('a.css', "li::before {\n  content: ' · ';\n}")).toEqual(['a.css:2: U+00B7']);
    expect(outsideAscii('a.css', "li::before { content: '\\20\\B7\\20'; }")).toEqual([]);
  });

  it('hold only ASCII, in the sources and in the committed build', () => {
    const files = FOLDERS.flatMap((folder) => [...styleSheets(resolve(WEB, folder))]);
    expect(files.some((file) => file.includes(join('src', 'panels')))).toBe(true);
    const found = files.flatMap((file) => outsideAscii(relative(WEB, file), readFileSync(file, 'utf8')));
    expect(found).toEqual([]);
  });
});
