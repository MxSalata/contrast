// The notice of an expired demo workspace and its one way on, "Start again", which only the person presses. While it
// runs the page says so; when it is refused the page says why, in the answer's own words, and the person can press
// it again. A new workspace ends the expiry, and the page then draws the board again. When the browser did not keep the
// cookie of the visit it had just been given, the notice says so instead, with no Start again.
import { Alert, Button, Group, Loader, Stack, Text } from '@mantine/core';
import { IconAlertTriangle, IconClockOff } from '@tabler/icons-react';
import { ApiError, cookieNotKept } from '@/api/client';
import { useStartAgain } from '@/api/hooks';
import * as W from '@/api/words';
import { STARTING_AGAIN } from './words';

export function ExpiredNotice() {
  const start = useStartAgain();
  // A browser that did not keep the cookie of the visit it was just given: Start again would only make another visit.
  const cookie = cookieNotKept();
  const refusal =
    !start.error || start.isPending
      ? null
      : start.error instanceof ApiError
        ? start.error.message
        : W.NO_ANSWER;
  return (
    <Stack gap="md">
      <Alert
        role="alert"
        color="yellow"
        icon={<IconClockOff size={20} aria-hidden />}
        data-testid="workspace-expired"
      >
        <Text>{cookie ? W.COOKIE_NOT_KEPT : W.EXPIRED_NOTICE}</Text>
        {cookie ? null : (
          <Group mt="sm" gap="sm">
            <Button onClick={() => start.mutate()} disabled={start.isPending} data-testid="start-again">
              {W.START_AGAIN}
            </Button>
            <div role="status" className="expired-status" data-testid="start-again-status">
              {start.isPending ? (
                <Group gap={6} wrap="nowrap">
                  <Loader size={14} aria-hidden />
                  <Text size="sm">{STARTING_AGAIN}</Text>
                </Group>
              ) : null}
            </div>
          </Group>
        )}
      </Alert>
      {refusal ? (
        <Alert
          role="alert"
          color="red"
          icon={<IconAlertTriangle size={18} aria-hidden />}
          title={refusal}
          data-testid="start-again-error"
        />
      ) : null}
    </Stack>
  );
}
