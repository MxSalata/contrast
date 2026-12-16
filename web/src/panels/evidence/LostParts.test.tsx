import { screen } from '@testing-library/react';
import { describe, expect, it } from 'vitest';
import { renderUi } from '@/test/render';
import * as W from '@/api/words';
import { LostParts } from './LostParts';

const part = (partId: string, partName: string | null, orders: number) => ({
  partId,
  partName,
  orders,
  baskets: orders,
});
const three = [
  part('PART004', 'Gingerbread Cookies (10 ct)', 6),
  part('PART002', 'Peppermint Bark (8 oz)', 3),
  part('PART009', null, 1),
];

describe('the list under a cost that names more than two ingredients', () => {
  it('names the first ingredient and counts the others in the sentence', () => {
    expect(W.othersShort(10, three)).toBe('10 others short of gingerbread cookies and 2 other ingredients');
  });

  it('gives each ingredient with its orders under the sentence', () => {
    renderUi(<LostParts lostByPart={three} />);
    expect(screen.getAllByRole('listitem').map((li) => li.textContent)).toEqual([
      'Gingerbread cookies: 6 orders',
      'Peppermint bark: 3 orders',
      'PART009: 1 order',
    ]);
  });

  it('is not drawn where the sentence names every ingredient', () => {
    renderUi(<LostParts lostByPart={three.slice(0, 2)} />);
    expect(screen.queryByTestId('lost-parts')).toBeNull();
    renderUi(<LostParts lostByPart={null} />);
    expect(screen.queryByTestId('lost-parts')).toBeNull();
  });
});
