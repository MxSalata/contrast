// What the API's own description must say for a caller who has never seen Contrast: every field explained, every
// change with what it changes and how to undo it, every call in a user's words, every id with where it comes from,
// and a read listing only the errors a read can give.
import { describe as group, expect, it } from 'vitest';
import { describe, isObj, pointer, type Obj } from './describe';
import { apiDescription } from './test-description';

const ORIGIN = 'http://localhost:8080';
const doc = apiDescription();
const model = describe(doc, new URL('/contrast/api/v1/openapi.json', ORIGIN), ORIGIN);
const schemas = ((doc.components as Obj).schemas ?? {}) as Record<string, Obj>;

/** A description's paragraphs: split at its blank lines, the lines of one joined by a space. */
const paragraphsOf = (text: string | undefined): string[] =>
  (text ?? '')
    .split(/\n[ \t]*\n/)
    .map((p) => p.replace(/\s*\n\s*/g, ' ').trim())
    .filter(Boolean);

const described = (v: unknown) =>
  isObj(v) && typeof v.description === 'string' && v.description.trim() !== '';
/** The shape a property refers to and nothing else: a reference alone, or a reference or null. */
function target(property: Obj): unknown {
  const refs: string[] = [];
  if (typeof property.$ref === 'string') refs.push(property.$ref);
  for (const key of ['oneOf', 'anyOf']) {
    const parts = property[key];
    if (!Array.isArray(parts)) continue;
    const named = parts.filter((p) => isObj(p) && typeof p.$ref === 'string') as Obj[];
    const others = parts.filter((p) => !(isObj(p) && (typeof p.$ref === 'string' || p.type === 'null')));
    if (named.length === 1 && others.length === 0) refs.push(named[0].$ref as string);
  }
  if (refs.length !== 1) return undefined;
  const found = pointer(doc, refs[0]);
  return found.found ? found.value : undefined;
}

/** Every property written anywhere inside a shape, with its path. */
function propertiesIn(schema: unknown, path: string, out: [string, Obj][]) {
  if (!isObj(schema)) return;
  if (isObj(schema.properties))
    for (const [name, property] of Object.entries(schema.properties)) {
      if (!isObj(property)) continue;
      out.push([`${path}${name}`, property]);
      propertiesIn(property, `${path}${name}.`, out);
    }
  if (isObj(schema.items)) propertiesIn(schema.items, `${path}[].`, out);
  for (const key of ['allOf', 'oneOf', 'anyOf'])
    if (Array.isArray(schema[key])) for (const part of schema[key]) propertiesIn(part, path, out);
}

group('the API description, for a caller who has never seen Contrast', () => {
  it('explains every field of every body: its own line, or the line of the shape it is', () => {
    const missing: string[] = [];
    let count = 0;
    for (const [name, schema] of Object.entries(schemas)) {
      if (!described(schema)) missing.push(name);
      const properties: [string, Obj][] = [];
      propertiesIn(schema, '', properties);
      for (const [path, property] of properties) {
        count += 1;
        if (!described(property) && !described(target(property))) missing.push(`${name}/${path}`);
      }
    }
    expect(missing).toEqual([]);
    expect(count).toBeGreaterThan(800);
  });

  it('says of every call that changes something what it changes and how to undo it', () => {
    const changes = model.operations.filter((o) => o.method !== 'get');
    expect(changes).toHaveLength(19);
    for (const op of changes) {
      const paragraphs = paragraphsOf(op.description);
      expect(
        paragraphs.filter((p) => p.startsWith('Changes: ')),
        op.id,
      ).toHaveLength(1);
      expect(
        paragraphs.filter((p) => p.startsWith('Undo: ')),
        op.id,
      ).toHaveLength(1);
      const at = (label: string) => paragraphs.findIndex((p) => p.startsWith(label));
      expect(at('Changes: '), op.id).toBe(1);
      expect(at('Undo: '), op.id).toBe(2);
    }
    // The one undo of every change that has none of its own is the reset, and it says what a reset costs.
    const reset =
      /POST \/workspace\/reset \(returns the workspace to the first start; the ids of shortages, decisions, releases and plans change\)\./;
    const byReset = changes.filter((op) => reset.test(op.description ?? '')).map((op) => op.id);
    expect(byReset).toEqual(
      expect.arrayContaining([
        'approveRelease',
        'startPacking',
        'decideShortage',
        'recordReceipt',
        'refreshPlan',
      ]),
    );
    expect(model.operations.find((o) => o.operationId === 'resetWorkspace')!.description).toMatch(
      /the ids that begin with it change/,
    );
  });

  it("describes every call in two sentences a caller can use, then its rules, with none of the build's own names", () => {
    for (const op of model.operations) {
      const paragraphs = paragraphsOf(op.description);
      expect(paragraphs.length, op.id).toBeGreaterThanOrEqual(2);
      // What the call is for, then what comes back.
      expect(paragraphs[0].split(/(?<=\.)\s/).length, op.id).toBeGreaterThanOrEqual(2);
      expect(paragraphs.at(-1), op.id).toMatch(/^Rules: /);
      const words = `${op.summary} ${op.description} ${op.answers.map((a) => a.description).join(' ')}`;
      expect(words, op.id).not.toMatch(
        /Group class|extras\.json|\^Contrast|Contrast\.(API|REST|Data)\.|weather-fixture\.json|engine's own|hand-off|\bSam\b/,
      );
    }
  });

  it('gives every id of a path an example of a first start, or says where the id comes from', () => {
    for (const op of model.operations)
      for (const p of op.params.filter((x) => x.in === 'path')) {
        expect(p.description ?? '', `${op.id} ${p.name}`).toMatch(/ from |(GET|POST) \/|such as/);
        if (!['getTask', 'markInspected'].includes(op.operationId ?? ''))
          expect(p.prefill, `${op.id} ${p.name}`).toBeTruthy();
      }
    // A body a call cannot do without comes with an example and with where its values come from.
    for (const op of model.operations.filter((o) => o.body?.required)) {
      expect(
        op.body!.media.some((m) => m.examples.some((e) => e.hasValue)),
        op.id,
      ).toBe(true);
      expect(op.body!.description ?? '', op.id).not.toBe('');
    }
  });

  it('says that a reset raises the decision of a damp spell still under way again as part of the reset', () => {
    const text = (id: string) => model.operations.find((o) => o.operationId === id)!.description ?? '';
    expect(text('resetWorkspace')).toMatch(
      /A damp spell still under way raises its decision again under the new generation as part of the reset; it can be decided as soon as Supply Chain Orchestrator has analysed it, within a minute of a reset\./,
    );
    expect(text('resetWorkspace')).not.toMatch(/not raised again/);
    expect(text('resetWorkspace')).not.toMatch(/about every ten minutes/);
    expect(text('decideHumidity')).toMatch(
      /removes the decision with the rest of the workspace; a damp spell still under way raises a new one as part of the reset\./,
    );
    expect(text('decideHumidity')).not.toMatch(/does not raise it again/);
    expect(text('decideHumidity')).not.toMatch(/about every ten minutes/);
  });

  it('lists under a read only the errors a read can give', () => {
    const paths = doc.paths as Record<string, Record<string, Obj>>;
    let reads = 0;
    for (const item of Object.values(paths)) {
      const read = item.get;
      if (!read) continue;
      reads += 1;
      const responses = read.responses as Record<string, Obj>;
      for (const [status, written] of Object.entries(responses)) {
        const found = typeof written.$ref === 'string' ? pointer(doc, written.$ref) : undefined;
        const answer = (found?.found ? found.value : written) as Obj;
        const text = JSON.stringify(answer);
        expect(text, `${read.operationId} ${status}`).not.toMatch(
          /idempotency_key_required|idempotency_conflict|stale_preview|already_released|already_decided|cancel_refused|option_not_legal|stale_evidence|csrf/,
        );
      }
      if (responses['409'])
        expect(JSON.stringify(responses['409']), String(read.operationId)).toBe(
          '{"$ref":"#/components/responses/ConflictRead"}',
        );
    }
    expect(reads).toBe(30);
    // A change keeps the answers of a change.
    const decide = paths['/shortages/{episodeId}/decide'].post.responses as Record<string, Obj>;
    expect(decide['400'].$ref).toBe('#/components/responses/BadRequest');
    expect(decide['409'].$ref).toBe('#/components/responses/Conflict');
  });
});
