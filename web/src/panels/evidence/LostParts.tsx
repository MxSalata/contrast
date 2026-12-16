import { List } from '@mantine/core';
import type { LostPart } from '@/api/types';
import * as W from '@/api/words';

/**
 * Under a cost that names more than two ingredients, each ingredient the orders it leaves short become short of, with
 * its orders; nothing where the sentence names them all.
 */
export function LostParts({ lostByPart }: { lostByPart: LostPart[] | null }) {
  if (!lostByPart || lostByPart.length <= 2) return null;
  return (
    <List size="sm" spacing={2} mt={4} data-testid="lost-parts">
      {lostByPart.map((p) => (
        <List.Item key={p.partId}>{W.lostPartLine(p)}</List.Item>
      ))}
    </List>
  );
}
