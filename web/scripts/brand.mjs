#!/usr/bin/env node
// Writes every copy of the brand that cannot read src/brand/brand.json itself:
//   src/brand/brand.css                    brand colour tokens (--kit-brand-*, --kit-page)
//   public/favicon.svg                     the mark, the same drawing as the page header's
//   public/boot.css                        the boot screen shown before the bundle runs
// Usage: node scripts/brand.mjs           write the files
//        node scripts/brand.mjs --check   exit 1 if any file differs from what brand.json gives (CI and the unit tests)
import { readFileSync, writeFileSync, mkdirSync } from 'node:fs';
import { dirname, join, relative } from 'node:path';
import { fileURLToPath } from 'node:url';

const web = join(dirname(fileURLToPath(import.meta.url)), '..');
const brand = JSON.parse(readFileSync(join(web, 'src/brand/brand.json'), 'utf8'));

const HEX = /^#[0-9a-f]{6}$/;
function checkHex(value, where) {
  if (!HEX.test(value)) throw new Error(`${where}: "${value}" is not a lower-case #rrggbb colour`);
}
for (const [k, list] of [
  ['primary', brand.primary],
  ['surfaceDark', brand.surfaceDark],
]) {
  if (!Array.isArray(list) || list.length !== 10) throw new Error(`${k}: ten shades expected`);
  list.forEach((c, i) => checkHex(c, `${k}[${i}]`));
}
const m = brand.mark;
for (const [k, v] of Object.entries({
  pageLight: brand.pageLight,
  'mark.tile.from': m.tile.from,
  'mark.tile.to': m.tile.to,
  'mark.tile.edge': m.tile.edge,
  'mark.blades.from': m.blades.from,
  'mark.blades.to': m.blades.to,
  'mark.blades.stroke': m.blades.stroke,
}))
  checkHex(v, k);

/** The mark as SVG text. `q` is the attribute quote; `ids` the two gradient ids. */
function markSvg({
  q = '"',
  ids = ['t', 'b'],
  attrs = ` xmlns=${q}http://www.w3.org/2000/svg${q}`,
  extra = '',
}) {
  const a = (name, value) => ` ${name}=${q}${value}${q}`;
  const v = m.viewBox;
  const [t, b] = ids;
  return (
    `<svg${attrs}${a('viewBox', `0 0 ${v} ${v}`)}>` +
    `<defs><linearGradient${a('id', t)}${a('gradientUnits', 'userSpaceOnUse')}${a('x1', 0)}${a('y1', 0)}${a('x2', v)}${a('y2', v)}>` +
    `<stop${a('offset', 0)}${a('stop-color', m.tile.from)}/><stop${a('offset', 1)}${a('stop-color', m.tile.to)}/></linearGradient>` +
    `<linearGradient${a('id', b)}${a('gradientUnits', 'userSpaceOnUse')}${a('x1', 10)}${a('y1', 10)}${a('x2', v - 10)}${a('y2', v - 10)}>` +
    `<stop${a('offset', 0)}${a('stop-color', m.blades.from)}/><stop${a('offset', 1)}${a('stop-color', m.blades.to)}/></linearGradient></defs>` +
    `<rect${a('x', 1.25)}${a('y', 1.25)}${a('width', v - 2.5)}${a('height', v - 2.5)}${a('rx', m.tile.radius)}${a('fill', `url(#${t})`)}${a('stroke', m.tile.edge)}${a('stroke-width', 2.5)}/>` +
    `<g${a('fill', `url(#${b})`)}${a('stroke', m.blades.stroke)}${a('stroke-width', 1.8)}${a('stroke-linejoin', 'round')}>` +
    m.paths.map((d) => `<path${a('d', d)}/>`).join('') +
    `</g>${extra}</svg>`
  );
}

const header = (c) =>
  `${c} Written by scripts/brand.mjs from src/brand/brand.json: edit that file, then run npm run brand.`;

const css = `/* ${header('').trim()} */
:root {
  --kit-page: ${brand.pageLight};
  --kit-brand-mark-tile-from: ${m.tile.from};
  --kit-brand-mark-tile-to: ${m.tile.to};
  --kit-brand-mark-edge: ${m.tile.edge};
  --kit-brand-mark-blades-from: ${m.blades.from};
  --kit-brand-mark-blades-to: ${m.blades.to};
${brand.primary.map((c, i) => `  --kit-brand-${i}: ${c};`).join('\n')}
}
`;

const p = brand.primary;
const d = brand.surfaceDark;
const boot = `/* ${header('').trim()} */
.boot {
  position: fixed;
  inset: 0;
  display: grid;
  place-content: center;
  justify-items: center;
  gap: 14px;
  background: ${brand.pageLight};
  color: #495057;
  font: 500 14px/1.4 ui-sans-serif, system-ui, -apple-system, 'Segoe UI', Roboto, sans-serif;
}
.boot-mark {
  width: 44px;
  height: 44px;
  border-radius: 13px;
  display: grid;
  place-items: center;
  background: linear-gradient(135deg, ${p[8]}, ${p[4]});
  box-shadow: 0 1px 2px rgb(0 0 0 / 0.15);
  animation: boot-pulse 1.4s ease-in-out infinite;
}
.boot-mark::after {
  content: '';
  width: 18px;
  height: 18px;
  border-radius: 50%;
  border: 3.5px solid #fff;
}
html[data-mantine-color-scheme='dark'] .boot {
  background: ${d[8]};
  color: ${d[1]};
}
html[data-kit-palette='pastel'][data-mantine-color-scheme='light']:not([data-kit-contrast='high']) .boot {
  background: #f0ecf9;
  color: #5a5577;
}
html[data-kit-contrast='high'] .boot {
  background: #fff;
  color: #000;
}
html[data-kit-contrast='high'][data-mantine-color-scheme='dark'] .boot {
  background: #000;
  color: #fff;
}
/* Before the colour scheme script has run (or with JavaScript off), the screen follows the system's scheme. */
@media (prefers-color-scheme: dark) {
  html:not([data-mantine-color-scheme]) .boot {
    background: ${d[8]};
    color: ${d[1]};
  }
}
/* With JavaScript off the loading screen would wait for ever: the line that says so stands in its place. */
@media (scripting: none) {
  .boot[role='status'] {
    display: none;
  }
}
.boot-noscript {
  padding: 0 24px;
  text-align: center;
}
@keyframes boot-pulse {
  50% {
    transform: scale(0.92);
    opacity: 0.85;
  }
}
@media (prefers-reduced-motion: reduce) {
  .boot-mark {
    animation: none;
  }
}
`;

const outputs = {
  'src/brand/brand.css': css,
  'public/favicon.svg': markSvg({}) + '\n',
  'public/boot.css': boot,
};

const check = process.argv.includes('--check');
let stale = 0;
for (const [rel, text] of Object.entries(outputs)) {
  const file = join(web, rel);
  let current = null;
  try {
    current = readFileSync(file, 'utf8');
  } catch {
    /* missing */
  }
  if (current === text) continue;
  if (check) {
    stale += 1;
    console.error(`stale: ${relative(web, file)}`);
  } else {
    mkdirSync(dirname(file), { recursive: true });
    writeFileSync(file, text);
    console.log(`wrote ${relative(web, file)}`);
  }
}
if (check && stale) {
  console.error('Run npm run brand to rewrite them from src/brand/brand.json.');
  process.exit(1);
}
if (check) console.log('brand copies match src/brand/brand.json');
