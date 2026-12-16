import { readFileSync } from 'node:fs';
import { resolve } from 'node:path';
import { describe, expect, it } from 'vitest';
import type { ManifestOrder, Release } from '@/api/types';
import { basketLines, orderHeading, partRows } from './manifest';
import { approvedLine } from './words';

const order = (baskets: number, lines?: unknown): ManifestOrder =>
  ({
    position: 1,
    orderId: '6b5b39c2-0000-4000-8000-000000000001',
    customerName: 'Hearthside Gifts',
    baskets,
    units: 6,
    lots: 5,
    picks: [],
    ...(lines === undefined ? {} : { lines }),
  }) as ManifestOrder;

describe("an order's heading", () => {
  it('holds the count alone while the release does not name the baskets', () => {
    expect(orderHeading(order(1))).toEqual({ title: 'Hearthside Gifts · 1 basket', kinds: [] });
    expect(orderHeading(order(3))).toEqual({ title: 'Hearthside Gifts · 3 baskets', kinds: [] });
    expect(basketLines(order(1, []))).toBeNull();
  });

  it('names one kind after a colon', () => {
    const one = order(2, [{ basketId: 'PROD003', basketName: 'Classic Holiday Cookie Basket', quantity: 2 }]);
    expect(orderHeading(one)).toEqual({
      title: 'Hearthside Gifts · 2 baskets: Classic Holiday Cookie Basket',
      kinds: [],
    });
  });

  it('names several kinds one line each, with their quantities', () => {
    const two = order(3, [
      { basketId: 'PROD007', basketName: 'Winter Wonderland Grand Basket', quantity: 1 },
      { basketId: 'PROD002', basketName: 'Peppermint Lovers Basket', quantity: 2 },
    ]);
    expect(orderHeading(two)).toEqual({
      title: 'Hearthside Gifts · 3 baskets',
      kinds: ['1 × Winter Wonderland Grand Basket', '2 × Peppermint Lovers Basket'],
    });
  });
});

describe('the totals by ingredient in two columns', () => {
  it('puts the first half on the left and the rest with the total on the right', () => {
    const perPart = Array.from({ length: 5 }, (_, i) => ({
      partId: `PART00${i + 1}`,
      partName: `Part ${i + 1}`,
      units: i + 1,
      lots: 1,
      orders: 1,
    }));
    const rows = partRows({ perPart, totals: { orders: 1, baskets: 1, units: 15, lots: 4 } } as Release);
    expect(rows).toHaveLength(4);
    expect(rows.map(([l]) => (l && l.kind === 'part' ? l.part.partId : null))).toEqual([
      'PART001',
      'PART002',
      null,
      null,
    ]);
    expect(rows.map(([, r]) => (r?.kind === 'part' ? r.part.partId : r?.kind))).toEqual([
      'PART003',
      'PART004',
      'PART005',
      'total',
    ]);
    expect(rows[3][1]).toEqual({ kind: 'total', units: 15, lots: 4 });
  });
});

describe('the print style sheet', () => {
  // Read as a file: the tests' build hands a style sheet's import nothing.
  const css = readFileSync(resolve(process.cwd(), 'src/panels/packing/packing.css'), 'utf8');
  const print = css.slice(css.indexOf('@media print'));

  it('prints on A4', () => {
    expect(css).toMatch(/@page packing \{[^}]*size: A4;/);
    expect(css).toMatch(/\.packing-list \{\s*page: packing;/);
  });

  it('never splits an order, repeats the table heads, and leaves out the controls and the page around the list', () => {
    expect(print).toMatch(/\.packing-order \{\s*break-inside: avoid;/);
    expect(print).toMatch(/\.packing-table thead \{\s*display: table-header-group;/);
    expect(print).toMatch(/\.packing-noprint \{\s*display: none !important;/);
    for (const shell of [
      '.app-header',
      '.kit-skip-link',
      '.kit-tour-card',
      '.kit-tour-overlay',
      '.kit-tour-dock',
    ])
      expect(print).toContain(`body:has(.packing-list) ${shell}`);
  });

  it('prints dark text on white whatever the theme, and no text under 12 px', () => {
    expect(print).toMatch(/\.packing-sheet \* \{\s*color: #141a21 !important;/);
    expect(print).toMatch(/\.packing-sheet \{\s*background: #fff !important;/);
    const sizes = [...print.matchAll(/font-size: ([\d.]+)(pt|px)/g)].map(([, n, unit]) =>
      unit === 'pt' ? (Number(n) * 96) / 72 : Number(n),
    );
    expect(sizes.length).toBeGreaterThan(0);
    for (const px of sizes) expect(px).toBeGreaterThanOrEqual(12);
  });
});

describe('who approved', () => {
  it('names no one, and says where the release was approved', () => {
    expect(approvedLine('visitor', '10:25')).toBe('Released 10:25 in this demo workspace');
    expect(approvedLine('local', '10:25')).toBe('Released 10:25 on this installation');
  });
});
