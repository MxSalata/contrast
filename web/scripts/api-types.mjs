// Writes src/api/schema.ts from the API description in docs/api/openapi.yaml, so the page's types follow the routes
// as described. With --check it writes nothing and fails when the committed file differs from a fresh generation.
//
//   npm run api:types    rewrite src/api/schema.ts
//   npm run api:check    compare only (CI runs this)
import { readFileSync, writeFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import openapiTS, { astToString } from 'openapi-typescript';

const source = new URL('../../docs/api/openapi.yaml', import.meta.url);
const target = fileURLToPath(new URL('../src/api/schema.ts', import.meta.url));

const header =
  '// Written by scripts/api-types.mjs from docs/api/openapi.yaml: edit the API description, then run npm run api:types.\n' +
  '/* eslint-disable */\n';

const ast = await openapiTS(source, { alphabetize: false, exportType: true });
const text = header + astToString(ast);

if (process.argv.includes('--check')) {
  let current = '';
  try {
    current = readFileSync(target, 'utf8');
  } catch {
    /* missing */
  }
  if (current !== text) {
    console.error('src/api/schema.ts differs from docs/api/openapi.yaml: run npm run api:types.');
    process.exit(1);
  }
  console.log('src/api/schema.ts matches docs/api/openapi.yaml');
} else {
  writeFileSync(target, text);
  console.log('wrote src/api/schema.ts');
}
