// What the page shows once the demo workspace it showed is gone (a workspace lasts 24 hours at most, and a clean
// restart of the demo ends them all). The page starts a fresh workspace by itself at once and says so meanwhile; the
// new workspace ends the expiry, and the page draws the board again with one quiet line about it. Only when the fresh
// start is refused (the demo is full, this address has opened as many visits as it may in an hour, the demo stays busy,
// nothing answers) does the notice stand, with the refusal in its own words and "Start again", which the person
// presses. When the browser did not keep the cookie of the visit it had just been given, the notice says so instead,
// with no Start again and no start by itself, since another start would only make another visit.
import { Alert, Button, Group, Loader, Stack, Text } from '@mantine/core';
import { IconAlertTriangle, IconClockOff } from '@tabler/icons-react';
import { useQueryClient } from '@tanstack/react-query';
import { useEffect, useRef, useState } from 'react';
import { ApiError, cookieNotKept } from '@/api/client';
import { startRefusal, useStartAgain } from '@/api/hooks';
import { dismissFresh, noteOwnStart, ownStartLately } from '@/api/visit';
import * as W from '@/api/words';
import { BUSY_GAVE_UP, FRESH_STARTING } from '@/startRefusedWords';
import { STARTING_AGAIN } from './words';

export function ExpiredNotice() {
  const start = useStartAgain();
  // A browser that did not keep the cookie of the visit it was just given: Start again would only make another visit.
  const cookie = cookieNotKept();
  // One start by itself per expiry (the notice is drawn afresh each time a workspace is gone); until it is refused, the
  // page says only that it is starting a fresh workspace.
  // A workspace found gone again within a minute of the page's own fresh start is not replaced by itself a second time:
  // the notice stands, with Start again.
  const client = useQueryClient();
  const [held] = useState(() => ownStartLately(client));
  // The quiet line of an earlier fresh workspace never stands over the notice that this one is gone too.
  useEffect(() => dismissFresh(client), [client]);
  const asked = useRef(false);
  const [refused, setRefused] = useState(false);
  const { mutate } = start;
  useEffect(() => {
    if (cookie || held || asked.current) return;
    asked.current = true;
    noteOwnStart(client);
    mutate(undefined, { onError: () => setRefused(true) });
  }, [cookie, held, mutate, client]);
  if (!cookie && !held && !refused) return <FreshStarting />;
  const refusal =
    !start.error || start.isPending
      ? null
      : startRefusal(start.error) === 'busy'
        ? BUSY_GAVE_UP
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

/** While the page's own fresh start is on its way: one status line, and no notice yet. */
function FreshStarting() {
  return (
    <Group gap="sm" wrap="nowrap" role="status" data-testid="workspace-starting">
      <Loader size="sm" aria-hidden />
      <Text>{FRESH_STARTING}</Text>
    </Group>
  );
}
