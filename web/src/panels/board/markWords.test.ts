import { describe, expect, it } from 'vitest';
import { cellDate, quantityWithUnit } from '@/api/format';
import type { BoardRow } from '@/api/types';
import { createMockApi } from '@/devmock/api';
import { reference } from '@/devmock/reference';
import { moreIngredients, PRESS_WHY_NOT, rowMarkText, STATE_MEANING } from './markWords';

const EM_DASH = String.fromCharCode(0x2014);
const rows = () => createMockApi().rows();
/** Every run of digits in a text, as numbers. */
const figures = (text: string) => (text.match(/\d[\d,]*/g) ?? []).map((n) => Number(n.replace(/,/g, '')));

describe("the notes on the states' marks", () => {
  it("explains Lakeview Supermarket's Short mark with the figures of its row", () => {
    const ref = reference().orders.find(
      (o) => o.customerName === 'Lakeview Supermarket' && o.state === 'blocked',
    )!;
    const row = rows().find((r) => r.orderId === ref.id)!;
    const canes = ref.blockers.find((b) => b.part === ref.primaryBlocker)!;
    expect(row.state).toBe('short');
    expect(canes.availableAtTurn).toBe(0);
    const text =
      "Short: an ingredient ran out before the order's turn. " +
      `It needs ${canes.needed} packs of candy canes; none are left at its turn. Earlier orders took them. ` +
      'Press Why not? to see what could clear it.';
    // The reading of the shelf life's last day does not touch an order that is short of an ingredient.
    expect(rowMarkText(row, 'too_soon')).toBe(text);
    expect(rowMarkText(row, 'counts')).toBe(text);
    expect(rowMarkText(row, undefined)).toBe(text);
  });

  it('says how long the stock must last, "past" the date where the last day does not count and "to" where it does', () => {
    const row = rows().find(
      (r) => r.state === 'no_lasting_stock' && r.primaryBlocker?.cause === 'shelf_life',
    )!;
    const b = row.primaryBlocker!;
    const head = `${STATE_MEANING.no_lasting_stock} It needs ${quantityWithUnit(b.needed, b.partName)}`;
    const more = row.blockerCount > 1 ? ` ${moreIngredients(row.blockerCount - 1)}` : '';
    const date = cellDate(row.expiryBoundary);
    expect(b.availableAtTurn).toBe(0);
    expect(rowMarkText(row, 'too_soon')).toBe(
      `${head} lasting past ${date}; none at its turn lasts that long.${more} ${PRESS_WHY_NOT}`,
    );
    expect(rowMarkText(row, 'counts')).toBe(
      `${head} lasting to ${date}; none at its turn lasts that long.${more} ${PRESS_WHY_NOT}`,
    );
    // Before the workspace says how it reads the last day, no date is given: the sentence holds under either reading.
    expect(rowMarkText(row, undefined)).toBe(
      `${head}; none at its turn lasts long enough.${more} ${PRESS_WHY_NOT}`,
    );
  });

  it('counts what is left at the turn and the other ingredients that stop the order, on rows built for it', () => {
    const base: BoardRow = rows().find((r) => r.state === 'short')!;
    const blocker = (over: Partial<NonNullable<BoardRow['primaryBlocker']>>) => ({
      ...base,
      primaryBlocker: { ...base.primaryBlocker!, partName: 'Candy Canes (12 ct)', needed: 4, ...over },
    });
    expect(rowMarkText({ ...blocker({ availableAtTurn: 1 }), blockerCount: 2 }, 'too_soon')).toBe(
      "Short: an ingredient ran out before the order's turn. It needs 4 packs of candy canes; only 1 is left at its turn. " +
        'Earlier orders took the rest. 1 more ingredient stops it too. Press Why not? to see what could clear it.',
    );
    expect(rowMarkText({ ...blocker({ availableAtTurn: 2 }), blockerCount: 4 }, 'counts')).toContain(
      'only 2 are left at its turn. Earlier orders took the rest. 3 more ingredients stop it too.',
    );
    expect(
      rowMarkText({ ...blocker({ availableAtTurn: 0, cause: 'no_free_stock' }), blockerCount: 1 }, 'counts'),
    ).toBe(
      "Short: an ingredient ran out before the order's turn. It needs 4 packs of candy canes; none are left at its turn. " +
        'Its stock is reserved for released orders. Press Why not? to see what could clear it.',
    );
    expect(
      rowMarkText({ ...blocker({ availableAtTurn: 3, cause: 'no_free_stock' }), blockerCount: 1 }, 'counts'),
    ).toContain('only 3 are left at its turn. The rest of its stock is reserved for released orders.');
    const lasting = {
      ...blocker({ availableAtTurn: 2, cause: 'shelf_life', needed: 3 }),
      state: 'no_lasting_stock' as const,
      expiryBoundary: '2027-01-18',
      blockerCount: 1,
    };
    expect(rowMarkText(lasting, 'counts')).toContain(
      'It needs 3 packs of candy canes lasting to Mon 18 Jan 2027; only 2 at its turn last that long.',
    );
    expect(
      rowMarkText(
        { ...lasting, primaryBlocker: { ...lasting.primaryBlocker, availableAtTurn: 1 } },
        'too_soon',
      ),
    ).toContain('lasting past Mon 18 Jan 2027; only 1 at its turn lasts that long.');
    // A row without its ingredient's figures says what its state means and where to look, and no figure.
    expect(rowMarkText({ ...base, primaryBlocker: null }, 'too_soon')).toBe(
      `${STATE_MEANING.short} ${PRESS_WHY_NOT}`,
    );
  });

  it("gives a ready or released order its state's meaning only", () => {
    const ready = rows().find((r) => r.state === 'ready')!;
    expect(rowMarkText(ready, 'too_soon')).toBe(
      'Ready: at its turn, every ingredient is on the shelf in lots that may still ship.',
    );
    expect(rowMarkText({ ...ready, state: 'released' }, 'counts')).toBe(
      'Released: sent for packing, so out of the queue.',
    );
  });

  it('writes no em dash, and no figure that is not in the row, on every order of the reference under both readings', () => {
    for (const r of rows())
      for (const lastDay of ['too_soon', 'counts', undefined] as const) {
        const text = rowMarkText(r, lastDay);
        expect(text.includes(EM_DASH)).toBe(false);
        const b = r.primaryBlocker;
        // The row's own figures: its ingredient's needed and left, its other ingredients, the pack size and the date.
        const own = new Set<number>(
          [
            b?.needed,
            b?.availableAtTurn,
            r.blockerCount - 1,
            ...(b ? figures(b.partName) : []),
            ...figures(cellDate(r.expiryBoundary)),
          ].filter((n): n is number => n !== undefined),
        );
        for (const n of figures(text))
          expect(own.has(n), `queue ${r.position}: ${n} in "${text}"`).toBe(true);
      }
    for (const s of Object.values(STATE_MEANING)) expect(s.includes(EM_DASH)).toBe(false);
  });
});
