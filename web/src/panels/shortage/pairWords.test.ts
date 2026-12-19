import { describe, expect, it } from 'vitest';
import { ordinal } from './packsWords';
import * as K from './pairWords';

const CANES = 'Candy Canes (12 ct)';
const TOFFEE = 'Butter Toffee';

describe('the words of the pair of quantities', () => {
  it('captions what the quantities up to the last safe one cost, and what the first loss costs', () => {
    expect(K.pairCaption({ safe: 119, first: 120, shipment: 'the late 440', lost: 1, partName: CANES })).toBe(
      'The first 119 of the late 440 cost no ready order; the 120th costs one.',
    );
    expect(K.pairCaption({ safe: 120, first: 121, shipment: 'the late 440', lost: 3, partName: CANES })).toBe(
      'The first 120 of the late 440 cost no ready order; the 121st costs 3.',
    );
    expect(K.pairCaption({ safe: 1, first: 2, shipment: "today's 117", lost: 1, partName: CANES })).toBe(
      "The first pack of today's 117 costs no ready order; the 2nd costs one.",
    );
    expect(K.pairCaption({ safe: 1, first: 2, shipment: 'the late 40', lost: 2, partName: TOFFEE })).toBe(
      'The first unit of the late 40 costs no ready order; the 2nd costs 2.',
    );
  });

  it('writes the place of the first loss as the track does', () => {
    expect([120, 121, 112, 2, 1003].map(ordinal)).toEqual(['120th', '121st', '112th', '2nd', '1,003rd']);
    expect(
      K.pairCaption({ safe: 111, first: 112, shipment: 'the late 440', lost: 1, partName: CANES }),
    ).toContain('the 112th costs one.');
  });

  it('heads each row with its quantity and unit', () => {
    expect(K.pairRow(119, CANES)).toBe('119 packs');
    expect(K.pairRow(1, CANES)).toBe('1 pack');
    expect(K.pairRow(1200, CANES)).toBe('1,200 packs');
    expect(K.pairRow(12, TOFFEE)).toBe('12 toffee');
  });

  it('names the order made short as the rows name an order', () => {
    const base = {
      first: 120,
      partName: CANES,
      store: 'Evergreen Grocers',
      another: false,
      position: 287,
      committed: '2026-12-27',
      lacks: 'lacks gingerbread cookies',
      more: 0,
    };
    expect(K.pairMadeShort(base)).toBe(
      'Order made short at 120 packs: Evergreen Grocers, queue 287, due Sun 27 Dec, lacks gingerbread cookies.',
    );
    expect(
      K.pairMadeShort({
        ...base,
        store: 'Lakeview Supermarket',
        another: true,
        position: 381,
        committed: '2027-01-05',
        lacks: 'lacks dark chocolate santas',
      }),
    ).toBe(
      'Order made short at 120 packs: another Lakeview Supermarket order, queue 381, due Tue 5 Jan, lacks dark chocolate santas.',
    );
    expect(K.pairMadeShort({ ...base, more: 2 })).toBe(
      'Orders made short at 120 packs: Evergreen Grocers, queue 287, due Sun 27 Dec, lacks gingerbread cookies, and 2 more.',
    );
    expect(K.pairMadeShort({ ...base, lacks: '' })).toBe(
      'Order made short at 120 packs: Evergreen Grocers, queue 287, due Sun 27 Dec.',
    );
  });

  it('never says a pack costs nothing, never gives a net in words, and holds no em dash', () => {
    const all = [
      K.pairCaption({ safe: 119, first: 120, shipment: 'the late 440', lost: 1, partName: CANES }),
      K.pairCaption({ safe: 1, first: 2, shipment: 'the late 440', lost: 4, partName: CANES }),
      K.pairMadeShort({
        first: 120,
        partName: CANES,
        store: 'Evergreen Grocers',
        another: false,
        position: 287,
        committed: '2026-12-27',
        lacks: 'lacks gingerbread cookies',
        more: 3,
      }),
    ];
    for (const s of all) {
      expect(s.includes(String.fromCharCode(0x2014))).toBe(false);
      expect(s).not.toMatch(/cost nothing|the same number ready|net|boundary|edge|one more pack/i);
    }
  });
});
