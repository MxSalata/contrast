import { describe as group, expect, it } from 'vitest';
import { fieldsOf, variantsOf } from './fields';
import hostile from './hostile.json';
import { apiDescription } from './test-description';

const doc = apiDescription();
const shape = (name: string) => ({ $ref: `#/components/schemas/${name}` });
const row = (name: string, field: string) => fieldsOf(doc, shape(name)).find((r) => r.name === field)!;

group('a shape as rows of fields', () => {
  it('gives the next-lot answer as its eighteen fields, each with a type in plain words and its description', () => {
    const rows = fieldsOf(doc, shape('NextLotResponse'));
    expect(rows).toHaveLength(18);
    for (const r of rows) {
      expect(r.description, r.name).toMatch(/\.$/);
      expect(r.type, r.name).not.toMatch(/\$ref|#\//);
    }
    expect(row('NextLotResponse', 'quantity')).toMatchObject({ type: 'whole number', required: true });
    expect(row('NextLotResponse', 'shipDate').type).toBe('date');
    expect(row('NextLotResponse', 'shipDateRaised').type).toBe('true or false');
    expect(row('NextLotResponse', 'result')).toMatchObject({
      type: 'text',
      values: ['covered', 'not_enough', 'none_free'],
    });
  });

  it("resolves a reference: the type names the shape, and the description is the field's own, else the shape's", () => {
    const lot = row('NextLotResponse', 'lot');
    expect(lot.type).toBe('object (LotView) or null');
    expect(lot.description).toMatch(/^The lot to ship from first/);
    expect(lot.inside).toHaveLength(1);
    expect(fieldsOf(doc, lot.inside[0].schema, lot.inside[0].passed).map((r) => r.name)).toContain(
      'freeQuantity',
    );
    const context = row('NextLotResponse', 'context');
    expect(context.type).toBe('object (Context)');
    expect(context.description).toMatch(/^Which workspace and which plan/);
    const candidates = row('NextLotResponse', 'candidates');
    expect(candidates.type).toBe('list of object (LotView)');
    expect(candidates.inside[0].name).toBe('LotView');
  });

  it('joins the parts of an allOf into one table, and lists alternatives one after the other', () => {
    const names = fieldsOf(doc, shape('DueGroupSummary')).map((r) => r.name);
    expect(names).toEqual(['ready', 'short', 'no_lasting_stock', 'released', 'group', 'orders', 'baskets']);
    const preview = variantsOf(doc, shape('PreviewRequest'));
    expect(preview.map((v) => fieldsOf(doc, v.schema, v.passed).map((r) => r.name))).toEqual([
      ['selection'],
      ['orderIds'],
    ]);
    expect(variantsOf(doc, shape('ReleaseList'))).toHaveLength(1);
  });

  it('names a shape that holds itself and does not open it again', () => {
    const node = { $ref: '#/components/schemas/Node' };
    const rows = fieldsOf(hostile, node);
    expect(rows.length).toBeGreaterThan(0);
    const again = rows.flatMap((r) => r.inside).filter((i) => i.again);
    expect(again.length).toBeGreaterThan(0);
    for (const inside of again) expect(fieldsOf(hostile, inside.schema, inside.passed)).toEqual([]);
  });
});
