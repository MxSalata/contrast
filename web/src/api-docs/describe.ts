// The page's model of an OpenAPI description: the calls it lists, what each takes and answers, where a GET is sent,
// and why a call is not sent. Pure functions over the parsed JSON; nothing here fetches. The subset the page reads is
// printed at its foot (words.ts, SUBSET), and this file is where that subset is kept.

export type Obj = Record<string, unknown>;

export const METHODS = ['get', 'put', 'post', 'delete', 'options', 'head', 'patch', 'trace'] as const;
export type Method = (typeof METHODS)[number];

export const isObj = (v: unknown): v is Obj => typeof v === 'object' && v !== null && !Array.isArray(v);
const str = (v: unknown): string | undefined => (typeof v === 'string' ? v : undefined);

// ---- References ----------------------------------------------------------------------------------------------

export type Lookup =
  | { found: true; value: unknown }
  | { found: false; why: 'outside' | 'missing'; ref: string }
  | { found: false; why: 'cycle'; ref: string };

/**
 * The value a local reference names: "#" and a JSON Pointer, its fragment percent-decoded, then each token with "~1"
 * read as "/" and "~0" as "~". A reference to another file is never followed.
 */
export function pointer(doc: unknown, ref: string): Lookup {
  if (!ref.startsWith('#')) return { found: false, why: 'outside', ref };
  let fragment = ref.slice(1);
  try {
    fragment = decodeURIComponent(fragment);
  } catch {
    return { found: false, why: 'missing', ref };
  }
  if (fragment === '') return { found: true, value: doc };
  if (!fragment.startsWith('/')) return { found: false, why: 'missing', ref };
  let at: unknown = doc;
  for (const raw of fragment.slice(1).split('/')) {
    const token = raw.replace(/~1/g, '/').replace(/~0/g, '~');
    if (Array.isArray(at) && /^(0|[1-9][0-9]*)$/.test(token) && Number(token) < at.length)
      at = at[Number(token)];
    else if (isObj(at) && Object.prototype.hasOwnProperty.call(at, token)) at = at[token];
    else return { found: false, why: 'missing', ref };
  }
  return { found: true, value: at };
}

export const refOf = (v: unknown): string | undefined => (isObj(v) ? str(v.$ref) : undefined);

/**
 * Follows a chain of references (a parameter, an answer, a body, an example that is itself a "$ref") to the object at
 * its end. A chain that comes back to a reference it has passed is a cycle and stops there.
 */
export function follow(doc: unknown, value: unknown): Lookup {
  const passed: string[] = [];
  let at = value;
  for (let ref = refOf(at); ref !== undefined; ref = refOf(at)) {
    if (passed.includes(ref)) return { found: false, why: 'cycle', ref };
    passed.push(ref);
    const next = pointer(doc, ref);
    if (!next.found) return next;
    at = next.value;
  }
  return { found: true, value: at };
}

const followed = (doc: unknown, value: unknown): Obj | undefined => {
  const r = follow(doc, value);
  return r.found && isObj(r.value) ? r.value : undefined;
};

/** Every "$ref" written anywhere inside a value, in the order met, each once. */
export function refsIn(value: unknown): string[] {
  const seen: string[] = [];
  const walk = (v: unknown) => {
    if (Array.isArray(v)) v.forEach(walk);
    else if (isObj(v))
      for (const [k, x] of Object.entries(v)) {
        if (k === '$ref' && typeof x === 'string') {
          if (!seen.includes(x)) seen.push(x);
        } else walk(x);
      }
  };
  walk(value);
  return seen;
}

// ---- Examples and media --------------------------------------------------------------------------------------

export interface Example {
  name?: string;
  summary?: string;
  /** Present when the description gives the value itself (false, 0 and "" included). */
  hasValue: boolean;
  value?: unknown;
  /** An externalValue: named, never fetched. */
  outside?: string;
}

/** The examples of a parameter or a media type: its singular example first, then its named examples in order. */
export function examplesOf(doc: unknown, holder: Obj): Example[] {
  const list: Example[] = [];
  if ('example' in holder) list.push({ hasValue: true, value: holder.example });
  if (isObj(holder.examples))
    for (const [name, raw] of Object.entries(holder.examples)) {
      const ex = followed(doc, raw);
      if (!ex) continue;
      if ('value' in ex) list.push({ name, summary: str(ex.summary), hasValue: true, value: ex.value });
      else if (typeof ex.externalValue === 'string')
        list.push({ name, summary: str(ex.summary), hasValue: false, outside: ex.externalValue });
    }
  return list;
}

export interface Media {
  type: string;
  schema?: unknown;
  examples: Example[];
}

const mediaOf = (doc: unknown, content: unknown): Media[] =>
  isObj(content)
    ? Object.entries(content).map(([type, m]) => {
        const media = isObj(m) ? m : {};
        return { type, schema: media.schema, examples: examplesOf(doc, media) };
      })
    : [];

const baseType = (type: string) => type.split(';')[0].trim().toLowerCase();
export const isJsonType = (type: string) => /^application\/([\w.+-]+\+)?json$/.test(baseType(type));
/** The answers the page can show as text: JSON, text of any kind, XML and YAML. */
export const isReadableType = (type: string) => {
  const t = baseType(type);
  return (
    isJsonType(t) || t.startsWith('text/') || /[/+]xml$/.test(t) || /[/+](x-)?yaml$/.test(t) || t === '*/*'
  );
};

// ---- Parameters ----------------------------------------------------------------------------------------------

export type Place = 'path' | 'query' | 'header' | 'cookie';

export interface Param {
  name: string;
  in: Place;
  required: boolean;
  description?: string;
  deprecated: boolean;
  schema?: unknown;
  /** The value the field starts with, from the parameter's own example (or its first named example). */
  prefill?: string;
  /** The summary of the named example that gave the prefill. */
  prefillSummary?: string;
  /** How the page forms it: one value, a comma-separated list, or not at all. */
  form: 'value' | 'list' | null;
  /** For a list: repeated keys (form, exploded) or one comma-joined value. */
  explode: boolean;
  choices?: string[];
  defaultValue?: string;
  numeric: boolean;
  /** The one value the schema allows (its const), when it allows only one. */
  only?: string;
}

const scalar = (v: unknown): string | undefined =>
  typeof v === 'string' || typeof v === 'number' || typeof v === 'boolean' ? String(v) : undefined;

/** The type a schema names, looking through one reference and through an allOf, oneOf or anyOf of one part. */
function typeOf(doc: unknown, schema: unknown, depth = 0): { type?: string; schema?: Obj } {
  const s = followed(doc, schema);
  if (!s || depth > 8) return {};
  for (const key of ['allOf', 'oneOf', 'anyOf'])
    if (Array.isArray(s[key]) && (s[key] as unknown[]).length === 1 && s.type === undefined)
      return typeOf(doc, (s[key] as unknown[])[0], depth + 1);
  let type = s.type;
  if (Array.isArray(type))
    type = type.filter((t) => t !== 'null').length === 1 ? type.find((t) => t !== 'null') : undefined;
  if (typeof type === 'string') return { type, schema: s };
  if (Array.isArray(s.enum) || 'const' in s) return { type: 'string', schema: s };
  return { schema: s };
}

const PRIMITIVE = ['string', 'integer', 'number', 'boolean'];

function paramOf(doc: unknown, raw: Obj): Param | undefined {
  const name = str(raw.name);
  const place = str(raw.in);
  if (!name || !place || !['path', 'query', 'header', 'cookie'].includes(place)) return undefined;
  const where = place as Place;
  const style = str(raw.style) ?? (where === 'query' || where === 'cookie' ? 'form' : 'simple');
  const explode = typeof raw.explode === 'boolean' ? raw.explode : style === 'form';
  const { type, schema } = typeOf(doc, raw.schema);
  let form: Param['form'] = null;
  if (raw.content === undefined && type !== undefined) {
    if (where === 'path' && style === 'simple' && PRIMITIVE.includes(type)) form = 'value';
    if (where === 'query' && style === 'form' && PRIMITIVE.includes(type)) form = 'value';
    if (where === 'query' && style === 'form' && type === 'array') {
      const item = typeOf(doc, schema?.items).type;
      if (item !== undefined && PRIMITIVE.includes(item)) form = 'list';
    }
  }
  const examples = examplesOf(doc, raw).filter((e) => e.hasValue);
  const first = examples[0];
  const prefill =
    first === undefined
      ? undefined
      : Array.isArray(first.value)
        ? first.value.map(scalar).join(',')
        : scalar(first.value);
  const choices =
    schema && Array.isArray(schema.enum)
      ? schema.enum.map(scalar).filter((c): c is string => c !== undefined)
      : schema && 'const' in schema && scalar(schema.const) !== undefined
        ? [scalar(schema.const)!]
        : type === 'boolean'
          ? ['true', 'false']
          : undefined;
  return {
    name,
    in: where,
    required: where === 'path' ? true : raw.required === true,
    description: str(raw.description),
    deprecated: raw.deprecated === true,
    schema: raw.schema,
    prefill,
    prefillSummary: first?.summary,
    form,
    explode,
    choices,
    defaultValue: schema ? scalar(schema.default) : undefined,
    numeric: type === 'integer' || type === 'number',
    only: schema && 'const' in schema ? scalar(schema.const) : undefined,
  };
}

/** The parameters of a path and of its operation, merged by name and place: the operation's replace the path's. */
export function mergeParams(doc: unknown, pathLevel: unknown, opLevel: unknown): Param[] {
  const list: Param[] = [];
  const add = (raws: unknown) => {
    if (!Array.isArray(raws)) return;
    for (const raw of raws) {
      const p = followed(doc, raw);
      const param = p && paramOf(doc, p);
      if (!param) continue;
      const at = list.findIndex((x) => x.name === param.name && x.in === param.in);
      if (at >= 0) list[at] = param;
      else list.push(param);
    }
  };
  add(pathLevel);
  add(opLevel);
  return list;
}

// ---- Security ------------------------------------------------------------------------------------------------

export interface Scheme {
  name: string;
  /** The scheme as the description defines it, or undefined when it does not. */
  scheme?: Obj;
}
/** One requirement: every scheme in it together. An empty one allows a call with none. */
export type Requirement = Scheme[];

function securityOf(doc: Obj, op: Obj): Requirement[] {
  const written = Array.isArray(op.security) ? op.security : Array.isArray(doc.security) ? doc.security : [];
  const defined =
    isObj(doc.components) && isObj(doc.components.securitySchemes) ? doc.components.securitySchemes : {};
  return written
    .filter(isObj)
    .map((req) => Object.keys(req).map((name) => ({ name, scheme: followed(doc, (defined as Obj)[name]) })));
}

/** Whether the browser itself carries a scheme on a same-origin request: a cookie, or a client certificate. */
export const browserCarries = (s: Scheme) =>
  !!s.scheme && ((s.scheme.type === 'apiKey' && s.scheme.in === 'cookie') || s.scheme.type === 'mutualTLS');

// ---- Operations ----------------------------------------------------------------------------------------------

export type Unsent =
  | { kind: 'method' }
  | { kind: 'body' }
  | { kind: 'parameter'; name: string; in: Place }
  | { kind: 'content'; types: string[] }
  | { kind: 'credential' }
  | { kind: 'origin' };

export interface Answer {
  status: string;
  description?: string;
  media: Media[];
  headers: string[];
}

export interface Operation {
  /** The call's anchor: its operationId, or its method and path when it has none (made unique). */
  id: string;
  operationId?: string;
  method: Method;
  path: string;
  summary?: string;
  description?: string;
  tag?: string;
  deprecated: boolean;
  params: Param[];
  body?: { required: boolean; description?: string; media: Media[] };
  answers: Answer[];
  security: Requirement[];
  /** The server's URL the call is sent under, resolved against the description's address. */
  server: URL;
  /** Why the page does not send it, or null when it does. */
  unsent: Unsent | null;
  /** The Accept header the page sends. */
  accept: string;
}

const isSuccess = (status: string) => /^2([0-9]{2}|XX)$/i.test(status) || status === 'default';

function serverOf(doc: Obj, pathItem: Obj, op: Obj, base: URL): URL {
  const pick = [op.servers, pathItem.servers, doc.servers].find((s) => Array.isArray(s) && s.length > 0) as
    unknown[] | undefined;
  const server = pick && isObj(pick[0]) ? pick[0] : { url: '/' };
  let url = str(server.url) ?? '/';
  if (isObj(server.variables))
    for (const [name, v] of Object.entries(server.variables))
      url = url.split(`{${name}}`).join(isObj(v) ? (scalar(v.default) ?? '') : '');
  try {
    return new URL(url, base);
  } catch {
    return new URL('/', base);
  }
}

function acceptOf(answers: Answer[]): string {
  const types = [
    ...new Set(answers.filter((a) => isSuccess(a.status)).flatMap((a) => a.media.map((m) => m.type))),
  ];
  const json = types.find((t) => baseType(t) === 'application/json') ?? types.find(isJsonType);
  if (json) return baseType(json);
  const readable = types.filter(isReadableType).map(baseType);
  return readable.length ? readable.join(', ') : '*/*';
}

function unsentOf(op: Omit<Operation, 'unsent' | 'accept'>, origin: string): Unsent | null {
  if (op.method !== 'get') return { kind: 'method' };
  if (op.server.origin !== origin) return { kind: 'origin' };
  if (op.body?.required) return { kind: 'body' };
  const unformed = op.params.find((p) => p.required && p.form === null);
  if (unformed) return { kind: 'parameter', name: unformed.name, in: unformed.in };
  const declared = op.answers.filter((a) => isSuccess(a.status)).flatMap((a) => a.media.map((m) => m.type));
  if (declared.length > 0 && !declared.some(isReadableType)) return { kind: 'content', types: declared };
  if (op.security.length > 0 && !op.security.some((req) => req.every(browserCarries)))
    return { kind: 'credential' };
  return null;
}

export interface PageKey {
  firstCall?: string;
  label?: string;
  app?: { name: string; href: string };
  /** One line naming another page of the same API, and the link to it. */
  also?: { text: string; href: string };
  /** The local-storage key under which the application keeps its colour scheme, "light" or "dark". */
  schemeKey?: string;
  /** The address of the application's mark, an image on the page's own origin. */
  mark?: string;
  session?: string;
  /**
   * When the session's read answers with this field holding this value, the server asks for no sign-in, and the page
   * says so in these words in place of the sign-in line.
   */
  noSignIn?: { field: string; is: string; words: string };
}

export interface Group {
  name?: string;
  operations: Operation[];
}

export interface Description {
  title: string;
  version: string;
  openapi: string;
  summary?: string;
  description?: string;
  operations: Operation[];
  groups: Group[];
  first?: Operation;
  key: PageKey;
  session?: Operation;
}

/**
 * An address of the description's key, as a URL: kept only when, parsed against the description's address, it has the
 * page's own origin and http or https.
 */
function ownAddress(address: string | undefined, base: URL, origin: string): string | undefined {
  if (address === undefined) return undefined;
  try {
    const url = new URL(address, base);
    return url.origin === origin && /^https?:$/.test(url.protocol) ? url.href : undefined;
  } catch {
    return undefined;
  }
}

/** The application link of the description's key: followed only when its address is on the page's own origin. */
function appOf(raw: unknown, base: URL, origin: string): PageKey['app'] {
  if (!isObj(raw)) return undefined;
  const name = str(raw.name);
  const href = ownAddress(str(raw.address), base, origin);
  return name && href ? { name, href } : undefined;
}

/** The line to another page of the description's key: kept only when it has words and its address is on the page's origin. */
function alsoOf(raw: unknown, base: URL, origin: string): PageKey['also'] {
  if (!isObj(raw)) return undefined;
  const text = str(raw.text);
  const href = ownAddress(str(raw.address), base, origin);
  return text && href ? { text, href } : undefined;
}

/** The key's noSignIn: kept only when it names a field, a value and the words to say. */
function noSignInOf(raw: unknown): PageKey['noSignIn'] {
  if (!isObj(raw)) return undefined;
  const field = str(raw.field);
  const is = scalar(raw.is);
  const words = str(raw.words);
  return field && is !== undefined && words ? { field, is, words } : undefined;
}

/** A local-storage key the description names: kept only when it is a plain name (letters, digits, ".", "-", "_"). */
function schemeKeyOf(raw: unknown): string | undefined {
  const key = isObj(raw) ? str(raw.schemeKey) : undefined;
  return key !== undefined && /^[A-Za-z0-9][A-Za-z0-9._-]{0,99}$/.test(key) ? key : undefined;
}

/** The page's model of a parsed description read from `base` by a page on `origin`. */
export function describe(doc: Obj, base: URL, origin: string): Description {
  const info = isObj(doc.info) ? doc.info : {};
  const declaredTags = Array.isArray(doc.tags)
    ? doc.tags.map((t) => (isObj(t) ? str(t.name) : undefined))
    : [];
  const operations: Operation[] = [];
  const ids = new Set<string>();
  const paths = isObj(doc.paths) ? doc.paths : {};
  for (const [path, rawItem] of Object.entries(paths)) {
    const pathItem = followed(doc, rawItem) ?? {};
    for (const method of METHODS) {
      const op = pathItem[method];
      if (!isObj(op)) continue;
      const operationId = str(op.operationId);
      let id = operationId ?? `${method}-${path}`;
      for (let n = 2; ids.has(id); n += 1) id = `${operationId ?? `${method}-${path}`}-${n}`;
      ids.add(id);
      const rawBody = followed(doc, op.requestBody);
      const answers: Answer[] = isObj(op.responses)
        ? Object.entries(op.responses).map(([status, raw]) => {
            const r = followed(doc, raw) ?? {};
            return {
              status,
              description: str(r.description),
              media: mediaOf(doc, r.content),
              headers: isObj(r.headers) ? Object.keys(r.headers) : [],
            };
          })
        : [];
      const partial = {
        id,
        operationId,
        method,
        path,
        summary: str(op.summary) ?? str(pathItem.summary),
        description: str(op.description) ?? str(pathItem.description),
        tag: Array.isArray(op.tags) ? str(op.tags[0]) : undefined,
        deprecated: op.deprecated === true,
        params: mergeParams(doc, pathItem.parameters, op.parameters),
        body: rawBody
          ? {
              required: rawBody.required === true,
              description: str(rawBody.description),
              media: mediaOf(doc, rawBody.content),
            }
          : undefined,
        answers,
        security: securityOf(doc, op),
        server: serverOf(doc, pathItem, op, base),
      };
      operations.push({ ...partial, unsent: unsentOf(partial, origin), accept: acceptOf(answers) });
    }
  }
  const order = [
    ...declaredTags.filter((t): t is string => !!t),
    ...operations.map((o) => o.tag).filter((t): t is string => !!t),
  ];
  const groups: Group[] = [...new Set(order)]
    .map((name) => ({ name, operations: operations.filter((o) => o.tag === name) }))
    .filter((g) => g.operations.length > 0);
  const untagged = operations.filter((o) => !o.tag);
  if (untagged.length) groups.push({ operations: untagged });
  const listed = groups.flatMap((g) => g.operations);

  const raw = isObj(info['x-api-page']) ? info['x-api-page'] : {};
  const byId = (id: unknown) =>
    typeof id === 'string' ? listed.find((o) => o.operationId === id) : undefined;
  const key: PageKey = {
    firstCall: str(raw.firstCall),
    label: str(raw.label),
    app: appOf(raw.app, base, origin),
    also: alsoOf(raw.also, base, origin),
    schemeKey: schemeKeyOf(raw.app),
    mark: isObj(raw.app) ? ownAddress(str(raw.app.mark), base, origin) : undefined,
    session: str(raw.session),
    noSignIn: noSignInOf(raw.noSignIn),
  };
  const session = byId(key.session);
  return {
    title: str(info.title) ?? '',
    version: scalar(info.version) ?? '',
    openapi: str(doc.openapi) ?? '',
    summary: str(info.summary),
    description: str(info.description),
    operations: listed,
    groups,
    first: byId(key.firstCall) ?? listed[0],
    key,
    session: session && session.unsent === null ? session : undefined,
  };
}

/** Whether a call can be made with no sign-in at all: no requirement, or an empty one among them. */
export const anonymous = (op: Operation) =>
  op.security.length === 0 || op.security.some((r) => r.length === 0);

/** The first example of the first successful answer that has one, for the answer box before a press. */
export function exampleAnswer(op: Operation): { example: Example; type: string } | undefined {
  for (const answer of [...op.answers.filter((a) => isSuccess(a.status)), ...op.answers])
    for (const media of answer.media) {
      const example = media.examples.find((e) => e.hasValue);
      if (example) return { example, type: media.type };
    }
  return undefined;
}

/** The first example the description gives of a call's JSON body, for the line to copy; undefined when it gives none. */
export function exampleBody(op: Operation): { value: unknown; type: string } | undefined {
  for (const media of op.body?.media ?? []) {
    if (!isJsonType(media.type)) continue;
    const example = media.examples.find((e) => e.hasValue);
    if (example) return { value: example.value, type: baseType(media.type) };
  }
  return undefined;
}

/** A field's key: its place and name, which together name a parameter. */
export const fieldKey = (p: Pick<Param, 'in' | 'name'>) => `${p.in}:${p.name}`;

/** The fields' starting values: each parameter's prefill, else empty. */
export const prefillOf = (op: Operation): Record<string, string> =>
  Object.fromEntries(op.params.filter((p) => p.form).map((p) => [fieldKey(p), p.prefill ?? '']));
