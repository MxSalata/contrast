import { describe as group, expect, it } from 'vitest';
import { describe, type Obj } from './describe';
import { laidOut, LINE_COLUMNS, ROW_LIMIT } from './layout';
import { apiDescription } from './test-description';
import extrasText from '../../../tests/reference/extras.json?raw';

/** The lot the reference names next for one unit of gingerbread cookies shipping on the Friday, the example's answer. */
const NEXT_GINGERBREAD = (
  JSON.parse(extrasText) as {
    lotExamples: {
      label: string;
      example: {
        partId: string;
        quantity: number;
        shipDateForPlanning: string;
        lot: { lotId: string } | null;
      };
    }[];
  }
).lotExamples.find(
  (x) =>
    x.label === 'friday' &&
    x.example.partId === 'PART004' &&
    x.example.quantity === 1 &&
    x.example.shipDateForPlanning === '2026-12-11',
)!.example.lot!.lotId;

const ORIGIN = 'http://localhost:3000';
const doc = apiDescription();
const model = describe(doc, new URL('/contrast/api/v1/openapi.json', ORIGIN), ORIGIN);

group('the answer box layout', () => {
  it('writes an object or a list on one line when it fits, and opens it one member to a line when not', () => {
    expect(laidOut({ result: 'covered' })).toBe('{"result": "covered"}');
    expect(laidOut({ a: { b: [1, 2] }, c: [] })).toBe('{"a": {"b": [1, 2]}, "c": []}');
    const wide = { first: { name: 'n'.repeat(40) }, second: [{ name: 'm'.repeat(70) }] };
    expect(laidOut(wide)).toBe(
      [
        '{',
        `  "first": {"name": "${'n'.repeat(40)}"},`,
        '  "second": [',
        `    {"name": "${'m'.repeat(70)}"}`,
        '  ]',
        '}',
      ].join('\n'),
    );
  });

  it('writes an object or a list of plain values as one row up to its limit, and opens a longer one', () => {
    const row = Object.fromEntries(Array.from({ length: 12 }, (_, i) => [`key${i}`, `value number ${i}`]));
    const line = laidOut({ row }).split('\n')[1];
    expect(line.length).toBeGreaterThan(LINE_COLUMNS);
    expect(line).toBe(`  "row": ${JSON.stringify(row).replaceAll('","', '", "').replaceAll('":"', '": "')}`);
    const long = Array.from({ length: ROW_LIMIT / 4 }, (_, i) => i);
    expect(laidOut({ long }).split('\n')).toHaveLength(long.length + 4);
  });

  it('keeps strings, numbers, true, false and null as JSON writes them', () => {
    const value = {
      text: 'two\nlines "quoted" é',
      n: -1.5e-7,
      yes: true,
      no: false,
      nothing: null,
      empty: {},
    };
    expect(JSON.parse(laidOut(value))).toEqual(value);
    expect(laidOut('plain')).toBe('"plain"');
    expect(laidOut(0)).toBe('0');
  });

  it('gives JSON that parses to the value for every example of the API description', () => {
    let examples = 0;
    for (const op of model.operations)
      for (const answer of op.answers)
        for (const media of answer.media)
          for (const example of media.examples)
            if (example.hasValue) {
              examples += 1;
              expect(JSON.parse(laidOut(example.value))).toEqual(example.value);
            }
    expect(examples).toBeGreaterThan(10);
  });

  it("puts the next lot's result and lot near the top of its answer", () => {
    const value = (
      (doc.paths as Obj)['/lots/next'] as {
        get: {
          responses: {
            '200': { content: { 'application/json': { examples: Record<string, { value: Obj }> } } };
          };
        };
      }
    ).get.responses['200'].content['application/json'].examples.boundaryDay.value;
    const lines = laidOut(value).split('\n');
    expect(lines[1]).toMatch(/^ {2}"context": \{"workspaceId": /);
    expect(lines.findIndex((l) => l.startsWith('  "result": "covered"'))).toBe(11);
    expect(lines[12]).toMatch(new RegExp(`^ {2}"lot": \\{"lotId": "${NEXT_GINGERBREAD}", `));
    expect(lines.filter((l) => l.startsWith('    {"lotId": '))).toHaveLength(9);
  });
});
