// What the page says after the reader's own action whose answer was lost: that it reads again whether it was done,
// then what it found (done, or not done with the action offered again), in one sentence.
import { Text } from '@mantine/core';
import { useLostOutcome } from '@/api/ownChange';
import { LOST_READING, type LostWords } from '@/api/words';

export function LostLine({
  pressed,
  words,
  testId,
}: {
  pressed: number | undefined;
  words: LostWords;
  testId?: string;
}) {
  const outcome = useLostOutcome(pressed);
  const sentence = outcome === 'done' ? words.done : outcome === 'not_done' ? words.notDone : LOST_READING;
  if (!sentence) return null;
  return (
    <Text size="sm" role="status" data-testid={testId ?? 'lost-answer'}>
      {sentence}
    </Text>
  );
}
