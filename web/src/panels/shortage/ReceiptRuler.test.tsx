import { screen } from '@testing-library/react';
import { describe, expect, it } from 'vitest';
import type { ShipmentLine } from '@/api/types';
import { renderUi } from '@/test/render';
import { ReceiptRuler } from './ReceiptRuler';
import { enteredDateSentence } from './receiptWords';

const line: ShipmentLine = {
  partId: 'PART001',
  partName: 'Candy Canes (12 ct)',
  quantity: 117,
  guide: {
    stockLots: 7,
    stockExpiredLots: 0,
    stockEarliestExpiry: '2028-01-14',
    stockLatestExpiry: '2028-12-05',
    dueNowFrom: '2027-01-01',
    everyOrderFrom: '2027-02-15',
    waitingOrders: 249,
    waitingDueNow: 3,
  },
};

/** The sentence under the ruler for each entered date of the cases below. */
const SENTENCES: Record<string, string> = {
  before:
    'Entered expiry date: Thu 31 Dec 2026, which keeps past neither Fri 1 Jan 2027, the date the orders due now need, nor Mon 15 Feb 2027, the date every waiting order needs.',
  between:
    'Entered expiry date: Wed 20 Jan 2027, which keeps past Fri 1 Jan 2027, the date the orders due now need, but not Mon 15 Feb 2027, the date every waiting order needs.',
  after:
    'Entered expiry date: Sun 31 Dec 2028, which keeps past both Fri 1 Jan 2027, the date the orders due now need, and Mon 15 Feb 2027, the date every waiting order needs.',
};

describe('receipt date ruler', () => {
  it.each([
    ['2026-12-31', 'before'],
    ['2027-01-20', 'between'],
    ['2028-12-31', 'after'],
  ])('places %s %s the order dates', (entered, where) => {
    renderUi(<ReceiptRuler line={line} planningDate="2026-12-11" entered={entered} id="dates" />);
    const left = (id: string) => parseFloat(screen.getByTestId(id).style.left);
    const due = left('receipt-due-marker');
    const all = left('receipt-all-marker');
    const date = left('receipt-entered-marker');
    expect(due).toBeLessThan(all);
    if (where === 'before') expect(date).toBeLessThan(due);
    if (where === 'between') {
      expect(date).toBeGreaterThan(due);
      expect(date).toBeLessThan(all);
    }
    if (where === 'after') expect(date).toBeGreaterThan(all);
    expect(screen.getByTestId('receipt-entered-marker')).toHaveAttribute(
      'data-suits',
      String(where === 'after'),
    );
    // Which of the two dates the entered date keeps past is said in words, not by the colour alone.
    expect(screen.getByTestId('receipt-entered-date')).toHaveTextContent(SENTENCES[where]);
    expect(screen.getByRole('button', { name: 'How long stock must keep' })).toHaveAccessibleDescription(
      "A lot can go in an order only if it keeps until at least 21 days after the order's ship date.",
    );
  });

  it('omits markers for absent orders and an empty entry', () => {
    renderUi(
      <ReceiptRuler
        line={{ ...line, guide: { ...line.guide, waitingOrders: 0, waitingDueNow: 0, everyOrderFrom: null } }}
        planningDate="2026-12-11"
        entered={null}
        id="dates"
      />,
    );
    expect(screen.queryByTestId('receipt-due-marker')).toBeNull();
    expect(screen.queryByTestId('receipt-all-marker')).toBeNull();
    expect(screen.queryByTestId('receipt-entered-marker')).toBeNull();
    expect(screen.getByText('No order is waiting for candy canes.')).toBeInTheDocument();
  });

  it('says in words which dates the entered date keeps past, from the same figures the ruler draws', () => {
    const say = (entered: string, guide: Partial<ShipmentLine['guide']> = {}) =>
      enteredDateSentence(entered, { ...line.guide, ...guide });
    // A date on the day itself keeps until it, as the guide's "until at least" says, and never "past" itself.
    expect(say('2027-01-01')).toBe(
      'Entered expiry date: Fri 1 Jan 2027, which keeps until Fri 1 Jan 2027, the date the orders due now need, but not Mon 15 Feb 2027, the date every waiting order needs.',
    );
    expect(say('2027-02-15')).toBe(
      'Entered expiry date: Mon 15 Feb 2027, which keeps past Fri 1 Jan 2027, the date the orders due now need, and until Mon 15 Feb 2027, the date every waiting order needs.',
    );
    expect(say('2027-02-16')).toContain('which keeps past both');
    expect(say('2027-01-01', { waitingDueNow: 1, waitingOrders: 1, everyOrderFrom: '2027-01-01' })).toBe(
      'Entered expiry date: Fri 1 Jan 2027, which keeps until Fri 1 Jan 2027, the date the waiting order needs.',
    );
    // No order due now: one date, as the ruler draws only that one.
    expect(say('2027-01-20', { waitingDueNow: 0 })).toBe(
      'Entered expiry date: Wed 20 Jan 2027, which does not keep past Mon 15 Feb 2027, the date every waiting order needs.',
    );
    expect(say('2027-03-01', { waitingDueNow: 1, waitingOrders: 1, everyOrderFrom: '2027-01-01' })).toBe(
      'Entered expiry date: Mon 1 Mar 2027, which keeps past Fri 1 Jan 2027, the date the waiting order needs.',
    );
    expect(say('2026-12-20', { waitingDueNow: 3, everyOrderFrom: '2027-01-01' })).toBe(
      'Entered expiry date: Sun 20 Dec 2026, which does not keep past Fri 1 Jan 2027, the date every waiting order needs, those due now included.',
    );
    expect(say('2027-03-01', { waitingDueNow: 0, waitingOrders: 0, everyOrderFrom: null })).toBe(
      'Entered expiry date: Mon 1 Mar 2027.',
    );
  });
});
