// The page's one card while the workspace's start is refused with 429, in place of the home page's frame, so no grey
// placeholder stands under a refusal. A busy demo (a rate limit) is waited out by itself: the card counts down the
// seconds to the next try, says when that try is on its way, and after the last try says the demo is still busy, with
// Try again. A limit of the demo (the hourly limit on new visits, a full demo) is said in the answer's own sentence,
// with Try again. Try again stays off until the last refusal's Retry-After has passed. The visible sentence carries the
// countdown; a status region for screen readers says each wait once, as it starts, and each sentence after it, never
// each second.
import { Button, Group, Paper, Text } from '@mantine/core';
import { IconClock } from '@tabler/icons-react';
import { useQueryClient } from '@tanstack/react-query';
import { useEffect, useId, useState } from 'react';
import type { ApiError } from '@/api/client';
import { START_BUSY_WAIT_MS, startBusyWait, startRefusal, useWorkspaceStart } from '@/api/hooks';
import * as W from '@/api/words';
import { BUSY_GAVE_UP, BUSY_NOW, busyIn } from './startRefusedWords';

/** How often the countdown reads the clock: often enough that each second shows on time. */
const TICK_MS = 250;

/** The seconds left of one wait, from its whole length down to the try, which it then says is on its way. */
function Countdown({ nextAt, waitMs }: { nextAt: number; waitMs: number }) {
  const [left, setLeft] = useState(Math.max(1, Math.ceil(waitMs / 1000)));
  useEffect(() => {
    const timer = setInterval(() => setLeft(Math.max(0, Math.ceil((nextAt - Date.now()) / 1000))), TICK_MS);
    return () => clearInterval(timer);
  }, [nextAt]);
  return <>{left > 0 ? busyIn(left) : BUSY_NOW}</>;
}

/** Whether the moment `at` (a time in milliseconds) has come, checked by a timer set for it. */
function useReached(at: number): boolean {
  const [reached, setReached] = useState<number | null>(null);
  useEffect(() => {
    const timer = setTimeout(() => setReached(at), Math.max(0, at - Date.now()));
    return () => clearTimeout(timer);
  }, [at]);
  return reached === at;
}

export function StartRefused({ reason }: { reason: ApiError }) {
  const start = useWorkspaceStart();
  const { nextAt, waitMs } = startBusyWait(useQueryClient());
  const busy = startRefusal(reason) === 'busy';
  // While the start waits out a refusal it is still fetching, with the refusals of this run counted; a press of Try
  // again starts a new run, whose first try is on its way at once.
  const state = !busy ? 'limit' : !start.isFetching ? 'gave-up' : start.failureCount > 0 ? 'wait' : 'now';
  const sentence = state === 'limit' ? reason.message : state === 'gave-up' ? BUSY_GAVE_UP : BUSY_NOW;
  const heard = state === 'wait' ? busyIn(Math.max(1, Math.ceil(waitMs / 1000))) : sentence;
  const offer = (state === 'limit' || state === 'gave-up') && !start.isFetching;
  // Try again stays off until the last refusal's Retry-After has passed (10 seconds for a busy one that names none).
  const retryAfter = reason.retryAfter ?? (busy ? START_BUSY_WAIT_MS / 1000 : 0);
  const open = useReached(start.errorUpdatedAt + retryAfter * 1000);
  // The button is described by the card's sentence, so a screen reader that meets it switched off also hears why.
  const said = useId();
  return (
    <Paper withBorder radius="md" p="md" maw={560} data-testid="start-refused" data-state={state}>
      <Group gap="sm" wrap="nowrap" align="flex-start">
        <IconClock size={20} aria-hidden style={{ flex: 'none', marginTop: 2 }} />
        <Text aria-hidden="true" data-testid="start-refused-line">
          {state === 'wait' ? <Countdown key={nextAt} nextAt={nextAt} waitMs={waitMs} /> : sentence}
        </Text>
      </Group>
      <div
        id={said}
        role="status"
        aria-live="polite"
        aria-atomic="true"
        className="app-sr"
        data-testid="start-refused-status"
      >
        {heard}
      </div>
      {offer ? (
        <Button
          mt="sm"
          size="xs"
          variant="outline"
          disabled={!open}
          aria-describedby={said}
          onClick={() => void start.refetch()}
        >
          {W.TRY_AGAIN}
        </Button>
      ) : null}
    </Paper>
  );
}
