// For the tests: the API's own description, read from docs/api/openapi.yaml as the instance reads it, with dates
// kept as written (the core schema), so the tests run against the file itself and never against a copy.
import { readFileSync } from 'node:fs';
import { resolve } from 'node:path';
import { CORE_SCHEMA, load } from 'js-yaml';
import type { Obj } from './describe';

export function apiDescription(): Obj {
  const file = resolve(__dirname, '..', '..', '..', 'docs', 'api', 'openapi.yaml');
  return load(readFileSync(file, 'utf8'), { schema: CORE_SCHEMA }) as Obj;
}
