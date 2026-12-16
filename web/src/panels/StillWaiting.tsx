// The form a part shows in place of its loading form once its first read has had no answer for a minute: the page keeps
// asking by itself, and "Try again" asks at once.
import { Button, Group, Loader, Text } from '@mantine/core';
import { useQueryClient, type QueryKey } from '@tanstack/react-query';
import { isFirstReadUnanswered } from '@/api/client';
import * as W from '@/api/words';

/** Whether a read has had no answer in a first read's whole wait, and is being asked again. */
export const stillWaiting = (read: { failureCount: number; failureReason: unknown }): boolean =>
  read.failureCount > 0 && isFirstReadUnanswered(read.failureReason);

/**
 * "Still waiting" and Try again for the reads named. A read that holds no answer yet is not asked afresh by a refetch
 * while one is on its way (it waits for that one), so Try again first drops the read on its way, then asks again.
 */
export function StillWaiting({ readKeys, testId }: { readKeys: readonly QueryKey[]; testId: string }) {
  const client = useQueryClient();
  const again = () => {
    for (const queryKey of readKeys)
      void client
        .cancelQueries({ queryKey, exact: true })
        .then(() => client.refetchQueries({ queryKey, exact: true, type: 'all' }));
  };
  return (
    <Group gap="sm" role="status" py="sm" wrap="wrap" data-testid={testId}>
      <Loader size="sm" aria-hidden />
      <Text size="sm">{W.STILL_WAITING}</Text>
      <Button size="xs" variant="light" onClick={again}>
        {W.TRY_AGAIN}
      </Button>
    </Group>
  );
}
