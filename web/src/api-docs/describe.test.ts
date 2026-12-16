import { describe as group, expect, it } from 'vitest';
import { describe, follow, isObj, METHODS, pointer, prefillOf, refsIn, type Obj } from './describe';
import hostile from './hostile.json';
import { apiDescription } from './test-description';

const ORIGIN = 'http://localhost:3000';
const AT = new URL('/contrast/api/v1/openapi.json', ORIGIN);

group('the model of the API description', () => {
  const doc = apiDescription();
  const model = describe(doc, AT, ORIGIN);
  const written = Object.entries(doc.paths as Obj).flatMap(([path, item]) =>
    METHODS.filter((m) => isObj(item) && isObj(item[m])).map((m) => `${m.toUpperCase()} ${path}`),
  );

  it('lists every operation of the file once, in the groups of its tags', () => {
    expect(written.length).toBeGreaterThan(0);
    const listed = model.operations.map((o) => `${o.method.toUpperCase()} ${o.path}`);
    expect([...listed].sort()).toEqual([...written].sort());
    expect(new Set(listed).size).toBe(listed.length);
    const tags = (doc.tags as { name: string }[]).map((t) => t.name);
    expect(model.groups.map((g) => g.name)).toEqual(
      tags.filter((t) => model.operations.some((o) => o.tag === t)),
    );
  });

  it('sends exactly the GET operations', () => {
    const gets = written.filter((w) => w.startsWith('GET '));
    const sendable = model.operations.filter((o) => o.unsent === null).map((o) => `GET ${o.path}`);
    expect([...sendable].sort()).toEqual([...gets].sort());
    for (const op of model.operations.filter((o) => o.method !== 'get'))
      expect(op.unsent).toEqual({ kind: 'method' });
  });

  it('resolves every reference written anywhere in the file', () => {
    const refs = refsIn(doc);
    expect(refs.length).toBeGreaterThan(100);
    for (const ref of refs) expect(pointer(doc, ref), ref).toMatchObject({ found: true });
  });

  it('opens on the first call the key names, prefilled from its parameters examples', () => {
    expect(model.first?.operationId).toBe('getNextLot');
    expect(model.key.label).toBe('Try this first');
    const op = model.first!;
    const examples = Object.fromEntries(
      op.params.filter((p) => p.prefill !== undefined).map((p) => [`${p.in}:${p.name}`, p.prefill]),
    );
    expect(examples).toEqual({
      'query:part': 'PART004',
      'query:quantity': '1',
      'query:shipDate': '2026-12-11',
    });
    expect(prefillOf(op)).toEqual({ ...examples, 'query:scenario': '' });
  });

  it('sends under the server path the description gives, resolved against its address', () => {
    for (const op of model.operations) expect(op.server.href).toBe(`${ORIGIN}/contrast/api/v1`);
  });

  it('names the application and the session read from the key, on the page own origin', () => {
    expect(model.key.app).toEqual({ name: 'Contrast', href: `${ORIGIN}/contrast/` });
    expect(model.session?.operationId).toBe('getWorkspace');
  });

  it('names the other page of the same API from the key, on the page own origin', () => {
    expect(model.key.also?.href).toBe(`${ORIGIN}/contrast/api/v1/discovered/docs/`);
    expect(model.key.also?.text).toBeTruthy();
  });

  it('takes the colour scheme key and the mark from the key, the mark on the page own origin', () => {
    expect(model.key.schemeKey).toBe('mantine-color-scheme-value');
    expect(model.key.mark).toBe(`${ORIGIN}/contrast/favicon.svg`);
  });

  it('opens on the first call of the list and shows no link when the description has no key', () => {
    const info = { ...(doc.info as Obj) };
    delete info['x-api-page'];
    const plain = describe({ ...doc, info }, AT, ORIGIN);
    expect(plain.first).toBe(plain.operations[0]);
    expect(plain.key.app).toBeUndefined();
    expect(plain.key.also).toBeUndefined();
    expect(plain.key.schemeKey).toBeUndefined();
    expect(plain.key.mark).toBeUndefined();
    expect(plain.session).toBeUndefined();
  });
});

group('the model of a hostile description', () => {
  const doc = hostile as unknown as Obj;
  const at = new URL('/x/openapi.json', ORIGIN);
  const model = describe(doc, at, ORIGIN);
  const byPath = (method: string, path: string) =>
    model.operations.find((o) => o.method === method && o.path === path)!;

  it('lists every operation of every method, one without an operation id by its method and path', () => {
    expect(model.operations).toHaveLength(8);
    expect(byPath('delete', '/things/{thingId}').id).toBe('delete-/things/{thingId}');
    expect(model.groups.map((g) => g.name)).toEqual(['nodes', 'things', undefined]);
  });

  it('says why each call it cannot send is not sent', () => {
    const unsent = Object.fromEntries(model.operations.map((o) => [`${o.method} ${o.path}`, o.unsent]));
    expect(unsent).toEqual({
      'get /things/{thingId}': null,
      'delete /things/{thingId}': { kind: 'method' },
      'get /nodes': null,
      'post /nodes': { kind: 'method' },
      'get /files': { kind: 'content', types: ['application/octet-stream'] },
      'get /search': { kind: 'parameter', name: 'filter', in: 'query' },
      'get /private': { kind: 'credential' },
      'get /remote': { kind: 'origin' },
    });
  });

  it('merges the path parameters with the operation ones by name and place', () => {
    const op = byPath('get', '/things/{thingId}');
    expect(op.params.map((p) => [p.in, p.name, p.description])).toEqual([
      ['path', 'thingId', undefined],
      ['query', 'lang', 'From the operation.'],
    ]);
    expect(op.params[1].choices).toEqual(['en', 'fr']);
    expect(op.params[0].prefill).toBe('t-1');
  });

  it('takes the root as the server when the description names none', () => {
    expect(byPath('get', '/nodes').server.href).toBe(`${ORIGIN}/`);
    expect(byPath('get', '/remote').server.href).toBe('https://elsewhere.example/api');
  });

  it('resolves an escaped reference, stops at a cycle and never follows another file', () => {
    expect(pointer(doc, '#/components/schemas/a~1b~0c')).toEqual({
      found: true,
      value: { type: 'string', enum: ['x', 'y'] },
    });
    expect(pointer(doc, '#/components/schemas/a%2Fb~0c')).toMatchObject({ found: false });
    expect(follow(doc, { $ref: '#/components/responses/Loop1' })).toEqual({
      found: false,
      why: 'cycle',
      ref: '#/components/responses/Loop1',
    });
    expect(pointer(doc, 'other.yaml#/Thing')).toEqual({
      found: false,
      why: 'outside',
      ref: 'other.yaml#/Thing',
    });
    // An answer that is a cycle is listed with nothing to show, not dropped and not followed for ever.
    const loop = byPath('get', '/nodes').answers.find((a) => a.status === 'default');
    expect(loop).toEqual({ status: 'default', description: undefined, media: [], headers: [] });
  });

  it('keeps the security alternatives as written and reads an answer that is not JSON', () => {
    const op = byPath('get', '/things/{thingId}');
    expect(op.security.map((r) => r.map((s) => s.name))).toEqual([
      ['bearer'],
      ['session', 'key'],
      ['session'],
    ]);
    expect(op.accept).toBe('text/plain');
    expect(byPath('get', '/nodes').accept).toBe('application/json');
  });

  it('follows no application address of another origin', () => {
    expect(model.key.app).toBeUndefined();
    const elsewhere = describe(
      {
        ...doc,
        info: { ...(doc.info as Obj), 'x-api-page': { app: { name: 'E', address: '//elsewhere.example/' } } },
      },
      at,
      ORIGIN,
    );
    expect(elsewhere.key.app).toBeUndefined();
    const backslash = describe(
      {
        ...doc,
        info: {
          ...(doc.info as Obj),
          'x-api-page': { app: { name: 'E', address: '/\\elsewhere.example/' } },
        },
      },
      at,
      ORIGIN,
    );
    expect(backslash.key.app).toBeUndefined();
  });

  it('keeps the line to another page only with its words and an address on the page own origin', () => {
    const also = (raw: unknown) =>
      describe({ ...doc, info: { ...(doc.info as Obj), 'x-api-page': { also: raw } } }, at, ORIGIN).key.also;
    expect(also({ text: 'The other page', address: 'other/docs/' })).toEqual({
      text: 'The other page',
      href: `${ORIGIN}/x/other/docs/`,
    });
    for (const address of [
      'https://elsewhere.example/docs/',
      '//elsewhere.example/docs/',
      '/\\elsewhere.example/docs/',
      'javascript:alert(1)',
      42,
    ])
      expect(also({ text: 'The other page', address }), String(address)).toBeUndefined();
    for (const text of ['', 7, { t: 1 }])
      expect(also({ text, address: 'other/docs/' }), JSON.stringify(text)).toBeUndefined();
    expect(also('other/docs/')).toBeUndefined();
    expect(model.key.also).toBeUndefined();
  });

  it('keeps a colour scheme key only when it is a plain name, and a mark only on the page own origin', () => {
    const keyed = (app: Obj) =>
      describe({ ...doc, info: { ...(doc.info as Obj), 'x-api-page': { app } } }, at, ORIGIN).key;
    expect(keyed({ schemeKey: 'site.scheme_1-a', mark: 'mark.svg' })).toMatchObject({
      schemeKey: 'site.scheme_1-a',
      mark: `${ORIGIN}/x/mark.svg`,
    });
    for (const schemeKey of ['', ' scheme', 'a/b', 'a b', '.hidden', 'x'.repeat(101), 7, { k: 1 }])
      expect(keyed({ schemeKey }).schemeKey, JSON.stringify(schemeKey)).toBeUndefined();
    for (const mark of [
      'https://elsewhere.example/mark.svg',
      '//elsewhere.example/mark.svg',
      '/\\elsewhere.example/mark.svg',
      'javascript:alert(1)',
      'data:image/svg+xml,<svg/>',
      42,
    ])
      expect(keyed({ mark }).mark, String(mark)).toBeUndefined();
    expect(model.key.schemeKey).toBeUndefined();
    expect(model.key.mark).toBeUndefined();
  });
});
