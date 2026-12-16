// A shape as rows of fields, for the page's table: each property with its type in plain words and what the
// description says of it, local references resolved. Pure functions over the parsed description; nothing here draws.
import { isObj, pointer, type Obj } from './describe';

export interface FieldRow {
  name: string;
  /** The type in plain words: text, whole number, a list of objects, and so on. */
  type: string;
  required: boolean;
  /** The property's own description, else that of the shape it refers to. */
  description?: string;
  /** The values a field may take, when the shape lists them. */
  values?: string[];
  /** The shapes whose fields can be opened under this row: one for an object or a list of objects, several for alternatives. */
  inside: Inside[];
}

export interface Inside {
  /** The name of the shape in the description, when it has one. */
  name?: string;
  schema: unknown;
  /** The references passed on the way here, so a shape that holds itself is not opened without end. */
  passed: string[];
  /** True when the shape is one already open above this row. */
  again: boolean;
}

interface Resolved {
  schema: Obj;
  /** The last reference's name, such as LotView for #/components/schemas/LotView. */
  name?: string;
  passed: string[];
  again: boolean;
}

const refName = (ref: string) => ref.split('/').pop() ?? ref;

/** A schema with its reference followed: its own keys beside the reference win over the target's. */
function resolve(doc: unknown, schema: unknown, passed: string[]): Resolved | undefined {
  let at = schema;
  let name: string | undefined;
  let again = false;
  let own: Obj = {};
  const chain = [...passed];
  for (let hop = 0; hop < 16; hop += 1) {
    if (!isObj(at)) return undefined;
    const ref = at.$ref;
    if (typeof ref !== 'string') break;
    const beside = Object.fromEntries(Object.entries(at).filter(([key]) => key !== '$ref'));
    own = { ...beside, ...own };
    name = refName(ref);
    if (chain.includes(ref)) {
      again = true;
      return { schema: own, name, passed: chain, again };
    }
    chain.push(ref);
    const found = pointer(doc, ref);
    if (!found.found) return { schema: own, name, passed: chain, again };
    at = found.value;
  }
  if (!isObj(at)) return undefined;
  return { schema: { ...at, ...own }, name, passed: chain, again };
}

const isNull = (s: unknown) => isObj(s) && s.type === 'null';

/** The alternatives of a schema that are not null, and whether null is one of them. */
function alternatives(schema: Obj): { parts: unknown[]; nullable: boolean } | undefined {
  for (const key of ['oneOf', 'anyOf']) {
    const list = schema[key];
    if (Array.isArray(list) && list.length > 0)
      return { parts: list.filter((s) => !isNull(s)), nullable: list.some(isNull) };
  }
  return undefined;
}

const typesOf = (schema: Obj): string[] =>
  Array.isArray(schema.type)
    ? schema.type.filter((t): t is string => typeof t === 'string')
    : typeof schema.type === 'string'
      ? [schema.type]
      : [];

const PLAIN: Record<string, string> = {
  string: 'text',
  integer: 'whole number',
  number: 'number',
  boolean: 'true or false',
  object: 'object',
  array: 'list',
};

const hasFields = (schema: Obj): boolean =>
  isObj(schema.properties) || (Array.isArray(schema.allOf) && schema.allOf.length > 0);

interface Typed {
  type: string;
  values?: string[];
  inside: Inside[];
  description?: string;
}

const text = (v: unknown): string | undefined =>
  typeof v === 'string' || typeof v === 'number' || typeof v === 'boolean' ? String(v) : undefined;

/** A schema's type in plain words, the values it lists, and the shapes that can be opened under it. */
function typed(doc: unknown, schema: unknown, passed: string[], depth = 0): Typed {
  const r = resolve(doc, schema, passed);
  if (!r || depth > 8) return { type: 'any value', inside: [] };
  const s = r.schema;
  const description = typeof s.description === 'string' ? s.description : undefined;
  const open = (): Inside[] => [{ name: r.name, schema: s, passed: r.passed, again: r.again }];
  // A shape that holds itself: named, and not opened a second time.
  if (r.again) return { type: r.name ? `object (${r.name})` : 'object', inside: open(), description };
  if ('const' in s)
    return { type: `always ${text(s.const) ?? JSON.stringify(s.const)}`, inside: [], description };
  const alts = alternatives(s);
  if (alts) {
    const parts = alts.parts.map((p) => typed(doc, p, r.passed, depth + 1));
    const words = [...new Set(parts.map((p) => p.type))];
    if (alts.nullable) words.push('null');
    const one = parts.length === 1 ? parts[0] : undefined;
    return {
      type: words.join(' or '),
      values: one?.values,
      inside: parts.flatMap((p) => p.inside),
      description: description ?? one?.description,
    };
  }
  const types = typesOf(s);
  const nullable = types.includes('null');
  const main = types.find((t) => t !== 'null');
  const orNull = (word: string) => (nullable ? `${word} or null` : word);
  const values = Array.isArray(s.enum)
    ? s.enum.filter((v) => v !== null).map((v) => text(v) ?? JSON.stringify(v))
    : undefined;
  if (main === 'array') {
    const item = typed(doc, s.items, r.passed, depth + 1);
    return { type: orNull(`list of ${item.type}`), values: item.values, inside: item.inside, description };
  }
  if (main === 'object' || (main === undefined && hasFields(s))) {
    const word = r.name ? `object (${r.name})` : 'object';
    return { type: orNull(word), inside: hasFields(s) ? open() : [], description };
  }
  if (main === 'string' && s.format === 'date')
    return { type: orNull('date'), values, inside: [], description };
  if (main !== undefined) return { type: orNull(PLAIN[main] ?? main), values, inside: [], description };
  if (values) return { type: orNull('text'), values, inside: [], description };
  return { type: 'any value', inside: [], description };
}

/** The properties of a schema with those of every part of its allOf, the later replacing the earlier by name. */
function properties(
  doc: unknown,
  schema: Obj,
  passed: string[],
  depth = 0,
): { props: Obj; required: string[] } {
  let props: Obj = {};
  let required: string[] = [];
  if (depth > 8) return { props, required };
  if (Array.isArray(schema.allOf))
    for (const part of schema.allOf) {
      const r = resolve(doc, part, passed);
      if (!r || r.again) continue;
      const inner = properties(doc, r.schema, r.passed, depth + 1);
      props = { ...props, ...inner.props };
      required = [...required, ...inner.required];
    }
  if (isObj(schema.properties)) props = { ...props, ...schema.properties };
  if (Array.isArray(schema.required))
    required = [...required, ...schema.required.filter((n): n is string => typeof n === 'string')];
  return { props, required };
}

/**
 * The rows of a shape: one for each of its properties, in the order written, the properties of an allOf's parts first.
 * A shape that is a list gives the rows of its items; a shape of alternatives gives none here (each alternative is
 * opened by itself, see `variantsOf`).
 */
export function fieldsOf(doc: unknown, schema: unknown, passed: string[] = []): FieldRow[] {
  const r = resolve(doc, schema, passed);
  if (!r || r.again) return [];
  const s = r.schema;
  if (typesOf(s).includes('array') && !hasFields(s)) return fieldsOf(doc, s.items, r.passed);
  const { props, required } = properties(doc, s, r.passed);
  return Object.entries(props).map(([name, prop]) => {
    const t = typed(doc, prop, r.passed);
    return {
      name,
      type: t.type,
      required: required.includes(name),
      description: t.description,
      values: t.values,
      inside: t.inside,
    };
  });
}

/**
 * The shapes to draw for a schema at the top of a table: itself when it has fields of its own (or is a list of such),
 * else each of its alternatives that has fields.
 */
export function variantsOf(doc: unknown, schema: unknown, passed: string[] = []): Inside[] {
  const r = resolve(doc, schema, passed);
  if (!r) return [];
  const s = r.schema;
  if (hasFields(s)) return [{ name: r.name, schema: s, passed: r.passed, again: r.again }];
  if (typesOf(s).includes('array')) return variantsOf(doc, s.items, r.passed);
  const alts = alternatives(s);
  if (alts) return alts.parts.flatMap((p) => variantsOf(doc, p, r.passed));
  return [];
}
