// The form a part shows while the application is starting: it says so, keeps asking by itself, and keeps "Try again"
// for a person who would rather ask at once. After the reader's own reset it says the new plan is being read instead.
// A start or an install that stopped at a stage never becomes ready by itself, so while the form shows it asks the
// installation's readiness answer every few seconds, and when a stage has failed it says which one and gives that
// stage's own line, what is wrong and what to do, whole, in place of the promise that the board will appear. Once
// that is done and the install or the start has run again, the same asking finds no failed stage and the board
// appears.
import { Button, Group, Loader, Stack, Text } from '@mantine/core';
import { useQuery } from '@tanstack/react-query';
import { getReady } from '@/api/client';
import { useReadingAfterReset } from '@/api/hooks';
import * as W from '@/api/words';

/** How often the form asks whether a stage has failed, while it shows. */
export const STOPPED_ASK_MS = 5_000;

/**
 * The first line once a stage has failed: which one, and that the next line is to be done. The page asks again by
 * itself, so once the install or the start has run again the board appears without a press.
 */
export const stoppedAt = (stage: string) =>
  `Contrast stopped at stage ${stage}. Do what the next line says: this page then shows the board by itself.`;

/** The second line when the readiness answer carries no line of that stage's own: where its line is read. */
export const STOPPED_WHERE =
  "The stage's own line says why and what to do: run docker compose logs contrast after a Docker start, or do ##class(Contrast.Setup).Wait() in the instance's terminal after an install with IPM.";

type Ready = Awaited<ReturnType<typeof getReady>>;

/**
 * The failed stage's own line from the readiness answer: the check that waits on the stage gives it after the words
 * "stage <name> not done: ". Null when no check carries one. It is shown as a sentence, with a capital when it starts
 * with a letter and a full stop when it ends without one.
 */
export function stageLine(ready: Ready, stage: string): string | null {
  const opening = `stage ${stage} not done: `;
  const detail = ready.checks.find((c) => c.detail.startsWith(opening))?.detail;
  const line = detail?.slice(opening.length).trim();
  if (!line) return null;
  const capital = line.charAt(0).toUpperCase() + line.slice(1);
  return /[.!?]$/.test(capital) ? capital : `${capital}.`;
}

export function Starting({ onRetry, testId }: { onRetry: () => void; testId?: string }) {
  const afterReset = useReadingAfterReset();
  // A read of its own, which never fails the page: while nothing answers yet, the form says the page is starting.
  const ready = useQuery({
    queryKey: ['starting', 'ready'],
    queryFn: () => getReady().catch(() => null),
    refetchInterval: STOPPED_ASK_MS,
    staleTime: 0,
    gcTime: 0,
    retry: false,
  }).data;
  const failed = afterReset ? undefined : ready?.stages.find((s) => s.state === 'failed');
  if (ready && failed) {
    return (
      <Stack
        gap={6}
        role="status"
        py="sm"
        align="flex-start"
        data-testid={testId ?? 'starting'}
        data-stopped-at={failed.stage}
      >
        <Text size="sm" fw={600}>
          {stoppedAt(failed.stage)}
        </Text>
        <Text size="sm" style={{ overflowWrap: 'anywhere' }}>
          {stageLine(ready, failed.stage) ?? STOPPED_WHERE}
        </Text>
        <Button size="xs" variant="light" onClick={onRetry}>
          {W.TRY_AGAIN}
        </Button>
      </Stack>
    );
  }
  return (
    <Group gap="sm" role="status" py="sm" wrap="wrap" data-testid={testId ?? 'starting'}>
      <Loader size="sm" aria-hidden />
      <Text size="sm">{afterReset ? W.READING_NEW_PLAN : W.STARTING}</Text>
      <Button size="xs" variant="light" onClick={onRetry}>
        {W.TRY_AGAIN}
      </Button>
    </Group>
  );
}
