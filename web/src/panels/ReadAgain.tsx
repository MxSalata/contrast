// "Read again" beside a held part whose read failed, or had no answer in time, after the reader's own action: the one
// way on, so nothing waits for ever with nothing to press. A part that keeps an answer whose read again failed shows it
// too (`always`), in place of the error a page that has read nothing shows.
import { Button, Group, Text } from '@mantine/core';
import { useQueryClient, type QueryKey } from '@tanstack/react-query';
import { useHeldUnread } from '@/api/ownChange';
import { HELD_UNREAD, READ_AGAIN } from '@/api/words';

export function ReadAgain({
  readKey,
  testId,
  withLine = false,
  always = false,
}: {
  readKey: QueryKey;
  testId?: string;
  /** Also says why, for a part that draws nothing of its own while held. */
  withLine?: boolean;
  /** Shown whether or not an action of the reader's holds the read: the part's own read again failed. */
  always?: boolean;
}) {
  const client = useQueryClient();
  const unread = useHeldUnread(readKey);
  if (!unread && !always) return null;
  const button = (
    <Button
      size="xs"
      variant="default"
      data-testid={testId ?? 'held-read-again'}
      onClick={() => void client.refetchQueries({ queryKey: readKey, exact: true, type: 'all' })}
    >
      {READ_AGAIN}
    </Button>
  );
  if (!withLine) return button;
  return (
    <Group gap={8}>
      <Text size="sm" role="status">
        {HELD_UNREAD}
      </Text>
      {button}
    </Group>
  );
}
