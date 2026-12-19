// Checks the committed build in web/dist/: it holds nothing of the development mock, loads nothing from another
// origin, its style sheets hold only ASCII (a gateway that serves them without naming UTF-8 would garble any other
// character), its index.html carries the page's policy, title and language, and no script stands beside the page's
// own but those the page loads on demand by name (ON_DEMAND). The API page in web/dist/api-docs/
// carries the strict policy (no inline style or script, no evaluation), its language and a title, loads its one
// script and one style sheet by relative addresses, and holds no inline style and no evaluated code.
//
//   npm run check:dist
//   npm run check:dist:self   builds the mock into dist-mock/ and shows that this check fails on it
import { readdirSync, readFileSync, statSync } from 'node:fs';
import { join, relative, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';

const selfTest = process.argv[2] === '--self-test';
const dist = selfTest
  ? resolve(process.argv[3] ?? 'dist-mock')
  : fileURLToPath(new URL('../dist', import.meta.url));
const files = [];
const walk = (dir) => {
  for (const name of readdirSync(dir)) {
    const path = join(dir, name);
    if (statSync(path).isDirectory()) walk(path);
    else files.push(path);
  }
};
walk(dist);

// Words that only the mock's own code contains, chosen to survive minification: an option's property name and string
// literals. Then words of the reference outputs it reads: their keys and a customer's name. Not Lakeview Supermarket's:
// the tour's second title names that store, so the page itself carries it.
const CODE_MARKS = ['notReadyTimes', 'CONTRAST-D-A033EBA5B9020AC0DA1AA9A5', 'installMockApi'];
const DATA_MARKS = ['releaseOfFirstThree', 'fridayStatesByDueGroup', 'shortageFriday', 'Riverbend Pharmacy'];

/** Each line of a style sheet that holds a character outside ASCII, as "line <n>: <the character's code>". */
const outsideAscii = (text) =>
  text
    .split('\n')
    .flatMap((line, i) =>
      [...line.matchAll(/\P{ASCII}/gu)].map(
        (m) => `line ${i + 1}: U+${m[0].codePointAt(0).toString(16).toUpperCase().padStart(4, '0')}`,
      ),
    );

// The scripts the page loads only when a view needs them, each by its name: the QR codes of the packing page's lots,
// which never come with the first screen.
const ON_DEMAND = [/^assets[\\/]qr-[\w-]+\.js$/];

/**
 * What is wrong with the script <rel> under assets/, or null: the page is one script, and the only other scripts are
 * those of ON_DEMAND that the page's own script <pageCode> loads by their file name. Any other is a chunk the page
 * does not need, the mock's included.
 */
const chunkProblem = (rel, pageCode) => {
  if (/^assets[\\/]index-[\w-]+\.js$/.test(rel)) return null;
  const name = rel.split(/[\\/]/).pop();
  if (ON_DEMAND.some((r) => r.test(rel)) && pageCode.includes(name)) return null;
  return `${rel}: a script beside the page's own`;
};
const pageScript = files.find((f) => /^assets[\\/]index-[\w-]+\.js$/.test(relative(dist, f)));
const pageCode = pageScript ? readFileSync(pageScript, 'utf8') : '';

const found = { code: 0, data: 0, chunk: 0 };
const problems = [];
for (const file of files) {
  const rel = relative(dist, file);
  const chunk = /\.js$/.test(rel) && rel.startsWith('assets') ? chunkProblem(rel, pageCode) : null;
  if (chunk) {
    found.chunk += 1;
    problems.push(chunk);
  }
  if (!/\.(js|css|html|svg)$/.test(file)) continue;
  const text = readFileSync(file, 'utf8');
  for (const [kind, marks] of [
    ['code', CODE_MARKS],
    ['data', DATA_MARKS],
  ])
    for (const mark of marks)
      if (text.includes(mark)) {
        found[kind] += 1;
        problems.push(`${rel}: holds "${mark}" from the mock`);
      }
  if (/\.css$/.test(file))
    for (const where of outsideAscii(text)) problems.push(`${rel}: a character outside ASCII, ${where}`);
  for (const m of text.matchAll(/(?:src|href)\s*=\s*["'](https?:)?\/\/[^"']+/g))
    problems.push(`${rel}: loads ${m[0]}`);
  for (const m of text.matchAll(/@import\s+(?:url\()?["']?https?:\/\/[^"')]+/g))
    problems.push(`${rel}: imports ${m[0]}`);
}
const index = readFileSync(join(dist, 'index.html'), 'utf8');
if (!index.includes('http-equiv="Content-Security-Policy"'))
  problems.push('index.html: no Content-Security-Policy');
if (!index.includes('<html lang="en-GB">')) problems.push('index.html: no lang="en-GB"');
if (!index.includes('<title>Contrast</title>')) problems.push('index.html: no title');
if (!/src="\/contrast\/assets\/index-[\w-]+\.js"/.test(index))
  problems.push('index.html: the script is not under /contrast/assets/');

// The API page, made by the second build entry (not part of the mock's build).
if (!selfTest) {
  const pageDir = join(dist, 'api-docs');
  let page = '';
  try {
    page = readFileSync(join(pageDir, 'index.html'), 'utf8');
  } catch {
    problems.push('api-docs/index.html: missing');
  }
  if (page) {
    const policy = /http-equiv="Content-Security-Policy" content="([^"]*)"/.exec(page)?.[1];
    if (!policy) problems.push('api-docs/index.html: no Content-Security-Policy');
    else {
      for (const directive of [
        "default-src 'self'",
        "script-src 'self'",
        "style-src 'self'",
        "connect-src 'self'",
      ])
        if (!policy.split(';').some((d) => d.trim() === directive))
          problems.push(`api-docs/index.html: the policy lacks ${directive}`);
      if (/unsafe-inline|unsafe-eval/.test(policy))
        problems.push('api-docs/index.html: the policy allows inline or eval');
    }
    if (!page.includes('<html lang="en-GB">')) problems.push('api-docs/index.html: no lang="en-GB"');
    if (!/<title>[^<]+<\/title>/.test(page)) problems.push('api-docs/index.html: no title');
    if (/<style/i.test(page) || /\sstyle\s*=/i.test(page))
      problems.push('api-docs/index.html: an inline style');
    for (const tag of page.match(/<script\b[^>]*>/gi) ?? [])
      if (!/\ssrc="\.\/[\w./-]+"/.test(tag))
        problems.push(`api-docs/index.html: a script without a relative src: ${tag}`);
    if (/<script\b[^>]*>[^<]+<\/script>/i.test(page)) problems.push('api-docs/index.html: an inline script');
  }
  const assets = files.filter(
    (f) => relative(pageDir, f).startsWith(`assets`) && !relative(pageDir, f).startsWith('..'),
  );
  const scripts = assets.filter((f) => /[\\/]index-[\w-]+\.js$/.test(f));
  const sheets = assets.filter((f) => /[\\/]index-[\w-]+\.css$/.test(f));
  if (scripts.length !== 1 || sheets.length !== 1 || assets.length !== 2)
    problems.push(
      `api-docs/assets: ${assets.length} files (${scripts.length} scripts, ${sheets.length} style sheets); one script and one style sheet expected`,
    );
  for (const f of scripts) {
    const code = readFileSync(f, 'utf8');
    if (/\beval\(/.test(code) || /new Function\b/.test(code))
      problems.push(`${relative(dist, f)}: evaluates code`);
  }
}

if (selfTest) {
  // The style sheets' check must find a character outside ASCII where one is written, and none in an escape.
  if (
    outsideAscii("li::before{content:' \u00b7 '}").length !== 1 ||
    outsideAscii("content:' \\b7 '").length !== 0
  ) {
    console.error('the check of the style sheets does not find a character outside ASCII');
    process.exit(1);
  }
  // A script beside the page's own passes only when it is one the page loads on demand by name.
  if (
    chunkProblem('assets/qr-a1B2.js', 'import("./qr-a1B2.js")') !== null ||
    chunkProblem('assets/qr-a1B2.js', 'import("./index-c3D4.js")') === null ||
    chunkProblem('assets/api-a1B2.js', 'import("./api-a1B2.js")') === null
  ) {
    console.error(
      'the check of the scripts beside the page lets through one the page does not load on demand',
    );
    process.exit(1);
  }
  // On a build of the mock, the check must find the mock's code, its data and its separate script, each on its own.
  const missed = Object.entries(found)
    .filter(([, n]) => n === 0)
    .map(([kind]) => kind);
  if (missed.length) {
    console.error(`${relative(process.cwd(), dist)}: the check did not find the mock's ${missed.join(', ')}`);
    process.exit(1);
  }
  console.log(
    `${relative(process.cwd(), dist)}: the check fails on the mock build, as it must (${problems.length} problems: ` +
      `${found.code} of its code, ${found.data} of its data, ${found.chunk} separate script)`,
  );
  process.exit(0);
}
if (problems.length) {
  console.error(problems.join('\n'));
  process.exit(1);
}
console.log(
  `web/dist: ${files.length} files, the API page among them, no mock, nothing from another origin, and no script beside the page's own but those it loads on demand`,
);
