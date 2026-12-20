import { describe as group, expect, it } from 'vitest';
import { curlOf, newUuid } from './curl';
import { describe, prefillOf, type Obj, type Operation } from './describe';
import { apiDescription } from './test-description';

const ORIGIN = 'http://localhost:8080';
const model = describe(apiDescription(), new URL('/contrast/api/v1/openapi.json', ORIGIN), ORIGIN);
const op = (id: string) => model.operations.find((o) => o.operationId === id)!;
const KEY = '3f6c1a52-9d0e-4b7a-8c21-5e4f7a9b0c13';
const line = (o: Operation, values = prefillOf(o)) => curlOf(o, values, KEY).line;

group('a call as a curl command', () => {
  it('writes a read as curl and its whole address, as the developer guide writes the next-lot call', () => {
    expect(line(op('getNextLot'))).toBe(
      'curl "http://localhost:8080/contrast/api/v1/lots/next?part=PART004&quantity=1&shipDate=2026-12-11"',
    );
    expect(line(op('getLive'))).toBe('curl "http://localhost:8080/contrast/api/v1/health/live"');
  });

  it('writes a change with its method, the change header, a key and the body of its example', () => {
    expect(line(op('decideShortage'))).toBe(
      'curl -X POST "http://localhost:8080/contrast/api/v1/shortages/se-1-PART001-1/decide" ' +
        '-H "X-Contrast-Request: 1" ' +
        `-H "Idempotency-Key: ${KEY}" ` +
        '-H "Content-Type: application/json" ' +
        `-d '{"decisionIssueId":"di-1-PART001-1-r1","evidenceRevision":1,"optionId":"ask_dock","comment":"Asked the dock about a91f55ee."}'`,
    );
    // A change with no key and no body: the change header only.
    expect(line(op('refreshPlan'))).toBe(
      'curl -X POST "http://localhost:8080/contrast/api/v1/plan/refresh" -H "X-Contrast-Request: 1"',
    );
    expect(line(op('previewRelease'))).toBe(
      'curl -X POST "http://localhost:8080/contrast/api/v1/releases/preview" -H "X-Contrast-Request: 1" ' +
        `-H "Content-Type: application/json" -d '{"selection":"due_now"}'`,
    );
  });

  it('gives every change of the API its change header, and a body wherever the call needs one', () => {
    const changes = model.operations.filter((o) => o.method !== 'get');
    expect(changes).toHaveLength(19);
    for (const o of changes) {
      const curl = curlOf(o, prefillOf(o), KEY);
      // A workflow task's number is the one id the description cannot give: the product numbers its tasks itself.
      const numbered = o.operationId === 'markInspected';
      expect(curl.line, o.id).toMatch(
        numbered
          ? /^curl -X POST "http:\/\/localhost:8080\/contrast\/api\/v1\/tasks\/\{taskId\}\/inspected" /
          : /^curl -X POST "http:\/\/localhost:8080\/contrast\/api\/v1\/[^"{}]+" /,
      );
      expect(curl.line, o.id).toContain('-H "X-Contrast-Request: 1"');
      expect(curl.placeholders, o.id).toEqual([]);
      expect(curl.missing, o.id).toEqual(numbered ? ['taskId'] : []);
      if (o.body?.required) expect(curl.body, o.id).toBe(true);
      const keyed = o.params.some((p) => p.in === 'header' && p.name === 'Idempotency-Key');
      expect(curl.line.includes(`-H "Idempotency-Key: ${KEY}"`), o.id).toBe(keyed);
    }
  });

  it('fills every id of a path from the description, or leaves its name in braces and says which', () => {
    for (const o of model.operations) {
      const curl = curlOf(o, prefillOf(o), KEY);
      // The one id the description cannot give is a workflow task's number, which the product numbers itself.
      expect(curl.missing, o.id).toEqual(
        ['getTask', 'markInspected'].includes(o.operationId ?? '') ? ['taskId'] : [],
      );
    }
    expect(line(op('getTask'))).toBe('curl "http://localhost:8080/contrast/api/v1/tasks/{taskId}"');
    const shortage = op('getShortage');
    expect(line(shortage, { 'path:episodeId': 'se-2-PART001-1' })).toBe(
      'curl "http://localhost:8080/contrast/api/v1/shortages/se-2-PART001-1"',
    );
    expect(curlOf(shortage, { 'path:episodeId': ' ' }, KEY)).toMatchObject({
      line: 'curl "http://localhost:8080/contrast/api/v1/shortages/{episodeId}"',
      missing: ['episodeId'],
    });
  });

  it('keeps a value from ending a quote or starting a command', () => {
    const doc: Obj = {
      openapi: '3.1.0',
      info: { title: 'T', version: '1' },
      paths: {
        '/notes/{id}': {
          post: {
            operationId: 'addNote',
            parameters: [
              { name: 'id', in: 'path', required: true, schema: { type: 'string' }, example: 'a b!c' },
              { name: 'q', in: 'query', schema: { type: 'string' }, example: '$(id)"`x`' },
              {
                name: 'X-Tag',
                in: 'header',
                required: true,
                schema: { type: 'string' },
                example: 'say "hi" $HOME `id` \\',
              },
              { name: 'X-Other', in: 'header', required: true, schema: { type: 'string' } },
            ],
            requestBody: {
              required: true,
              content: { 'application/json': { example: { text: "it's" } } },
            },
            responses: { '200': { description: 'ok' } },
          },
        },
      },
    };
    const note = describe(doc, new URL('/openapi.json', ORIGIN), ORIGIN).operations[0];
    const curl = curlOf(note, prefillOf(note), KEY);
    expect(curl.line).toBe(
      'curl -X POST "http://localhost:8080/notes/a%20b%21c?q=%24%28id%29%22%60x%60" ' +
        '-H "X-Tag: say \\"hi\\" \\$HOME \\`id\\` \\\\" -H "X-Other: <X-Other>" ' +
        `-H "Content-Type: application/json" -d '{"text":"it'\\''s"}'`,
    );
    expect(curl.placeholders).toEqual(['X-Other']);
  });

  it('makes a new key each time, a UUID of version 4 in lower case', () => {
    const keys = new Set(Array.from({ length: 50 }, () => newUuid()));
    expect(keys.size).toBe(50);
    for (const key of keys)
      expect(key).toMatch(/^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/);
    expect(newUuid((b) => b.fill(0xff))).toBe('ffffffff-ffff-4fff-bfff-ffffffffffff');
  });
});
