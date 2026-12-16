// The part of js-yaml the tests use to read docs/api/openapi.yaml: its core schema keeps unquoted dates as written.
declare module 'js-yaml' {
  export const CORE_SCHEMA: unknown;
  export function load(text: string, options?: { schema?: unknown }): unknown;
}
