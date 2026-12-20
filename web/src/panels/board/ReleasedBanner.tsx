// The banner over the Released tab: each release that stands, with its totals and where its packing is, then once,
// for every released row under it, what releasing did: the stock held on its lots, one packing list, nothing shipped
// or posted. Every figure is the release list's own. Beside each release: its packing list, and its cancel while
// packing has not started.
import { Anchor, Box, Button, Group, Stack, Text, VisuallyHidden } from '@mantine/core';
import { IconExternalLink, IconInfoCircle, IconPackage, IconPrinter } from '@tabler/icons-react';
import { useQuery } from '@tanstack/react-query';
import { useId, useState } from 'react';
import { getReady } from '@/api/client';
import { actionTime } from '@/api/format';
import {
  packingBeingMade,
  keys,
  needsReadyRoute,
  useContextReady,
  usePackingRoute,
  useReleases,
  useResetting,
  useWorkspaceInfo,
  type PackingRoute,
  useReleasesHeld,
} from '@/api/hooks';
import type { Release } from '@/api/types';
import * as W from '@/api/words';
import { ReadAgain } from '@/panels/ReadAgain';
import { TaskNamed } from '@/panels/TaskNamed';
import { Hint } from '@/kit/components/Hint';
import { CancelReleaseDialog, SendAgain } from '@/panels/packing';
import { ProductHeldLink } from '@/panels/product';
import { SEE_RESERVED_LOTS } from '@/panels/product/words';
import { packingListHref } from '@/routes';
import { SignInLine } from '@/SignInLine';
import * as B from './words';

/**
 * Where a release's packing task stands, in the banner: being created in Supply Chain Orchestrator, then the product's
 * own task id open in its worklist (the task linked to its page in Contrast's workflow view, and the worklist linked on
 * an installation whose workspace gives its address); the short
 * form where the product holds no task of it, and that it was not sent when the product did not accept it.
 */
function PackingWords({
  release,
  timeZone,
  worklistUrl,
  route,
  held = null,
}: {
  release: Release;
  timeZone: string | undefined;
  worklistUrl: string | null;
  route: PackingRoute;
  /** From the reader's own packing press until the release is read again, its saving line instead of the words. */
  held?: string | null;
}) {
  const task = release.packingTask;
  const signInId = useId();
  if (held && task.state !== 'failed')
    return (
      <span role="status" data-testid={`released-packing-${release.releaseId}`}>
        {held}
      </span>
    );
  if (packingBeingMade(task, route) && !release.packingStartedAt)
    return <span data-testid={`released-packing-${release.releaseId}`}>{W.CREATING_PACKING_TASK}</span>;
  if (task.state === 'open' && task.workflowTaskId && !release.packingStartedAt)
    return (
      <span data-testid={`released-packing-${release.releaseId}`}>
        <TaskNamed
          sentence={W.packingTaskIn(task.workflowTaskId)}
          tasks={[
            {
              words: W.packingTaskWords(task.workflowTaskId),
              taskId: task.workflowTaskId,
              testId: `released-task-${release.releaseId}`,
            },
          ]}
        />{' '}
        {worklistUrl ? (
          <Anchor
            href={worklistUrl}
            target="_blank"
            rel="noopener"
            inherit
            data-testid="released-worklist"
            aria-describedby={signInId}
          >
            {W.PRODUCT_WORKLIST}
            <IconExternalLink size={13} aria-hidden className="board-external" />
            <VisuallyHidden>{W.OPENS_NEW_TAB}</VisuallyHidden>
          </Anchor>
        ) : (
          W.PRODUCT_WORKLIST
        )}
        {task.workflowTask?.role ? W.forRole(task.workflowTask.role) : ''}.
        {worklistUrl ? (
          <SignInLine id={signInId} account="worklist" testId="released-worklist-sign-in" />
        ) : null}
      </span>
    );
  const packing = W.releasePacking({
    state: task.state,
    workflowTaskId: task.workflowTaskId,
    startedAt: release.packingStartedAt && timeZone ? actionTime(release.packingStartedAt, timeZone) : null,
  });
  if (task.state === 'failed')
    return (
      <>
        <span data-testid={`released-packing-${release.releaseId}`} role={held ? 'status' : undefined}>
          {held ?? packing}
        </span>{' '}
        {/* The line that names "Read again" is drawn beside it. */}
        {held === W.HELD_UNREAD ? (
          <ReadAgain readKey={keys.releases} testId={`released-read-again-${release.releaseId}`} />
        ) : null}{' '}
        <SendAgain releaseId={release.releaseId} />
      </>
    );
  if (!packing) return null;
  const words = <span data-testid={`released-packing-${release.releaseId}`}>{packing}</span>;
  return release.packingStartedAt ? <Hint label={W.ACTION_TIME_TITLE}>{words}</Hint> : words;
}

export function ReleasedBanner({ timeZone }: { timeZone: string | undefined }) {
  const releases = useReleases();
  const info = useWorkspaceInfo();
  const links = info.data?.mode === 'local' ? (info.data.links as { worklist?: string | null }) : undefined;
  const worklistUrl = links?.worklist ?? null;
  const resetting = useResetting();
  // The release whose cancel dialog is open; kept after it closes, so the dialog can hand focus back as it goes.
  const [cancelling, setCancelling] = useState<{ release: Release; open: boolean } | null>(null);
  // From the reader's own receipt, cancel or reset until the releases are read again, the banner is held back; after his
  // approval or cancel it shows the release his answer carries meanwhile.
  // A packing press of the reader's holds only what is said of that release's packing task.
  const held = useReleasesHeld();
  const listHeld = held && held.only === null ? held.line : null;
  const standing = listHeld ? [] : (releases.data?.items ?? []).filter((r) => r.state === 'released');
  const any = standing.length > 0;
  // The route is read only while a task is open with no product id: being made, or kept by Contrast.
  const route = usePackingRoute(standing.some((r) => needsReadyRoute(r.packingTask)));
  // The product's own reserved lots, one press away, where a release here writes them: the warehouse's own workspace on
  // an installation whose mirror is on. The readiness answer that says so is read only once a release stands.
  const base = useContextReady()?.kind === 'base';
  const mirror = useQuery({
    queryKey: keys.ready,
    queryFn: getReady,
    staleTime: 60_000,
    enabled: any && base,
  }).data?.checks.find((c) => c.id === 'mode')?.mode?.reservationMirror;
  return (
    <Box
      data-testid="released-banner"
      className={`board-released-banner${any ? ' board-released-banner-done' : ''}`}
    >
      <Group gap={10} wrap="nowrap" align="flex-start">
        {any ? (
          <IconPackage size={20} aria-hidden className="board-banner-icon state-icon" data-state="released" />
        ) : (
          <IconInfoCircle size={20} aria-hidden className="app-dim board-banner-icon" />
        )}
        <Stack gap={6} flex={1}>
          {standing.map((r) => {
            const canCancel = ['pending', 'open', 'failed'].includes(r.packingTask.state);
            return (
              <Group key={r.releaseId} justify="space-between" align="center" gap="sm" wrap="wrap">
                <Text size="sm" flex="1 1 20rem" data-testid={`released-line-${r.releaseId}`}>
                  <strong>{W.releaseLine(r)}</strong>{' '}
                  <PackingWords
                    release={r}
                    timeZone={timeZone}
                    worklistUrl={worklistUrl}
                    route={route}
                    held={held?.only === r.releaseId ? held.line : null}
                  />
                </Text>
                <Group gap={8} wrap="nowrap">
                  <Button
                    component="a"
                    href={packingListHref(r.releaseId)}
                    size="xs"
                    variant="default"
                    leftSection={<IconPrinter size={15} aria-hidden />}
                    data-testid={`released-packing-list-${r.releaseId}`}
                  >
                    {W.PACKING_LIST}
                  </Button>
                  {/* Packing list is the line's one bordered button; cancelling, the step back, is the quiet text
                      button the packing list draws for it too. */}
                  {canCancel ? (
                    <Button
                      size="xs"
                      variant="subtle"
                      color="red"
                      onClick={() => setCancelling({ release: r, open: true })}
                      disabled={resetting}
                      data-testid={`released-cancel-${r.releaseId}`}
                    >
                      {W.CANCEL_RELEASE}
                    </Button>
                  ) : null}
                </Group>
              </Group>
            );
          })}
          {releases.data && !any ? (
            <Text size="sm" role={listHeld ? 'status' : undefined}>
              {listHeld ?? W.NO_RELEASE_YET}
            </Text>
          ) : null}
          {listHeld ? <ReadAgain readKey={keys.releases} testId="released-read-again" /> : null}
          <Text size="sm" data-testid="released-did">
            {any ? B.releaseDid(standing.length) : W.NO_POSTING}
            {any && base && mirror === true ? (
              <>
                {' '}
                <ProductHeldLink group="lots" testId="released-see-lots">
                  {SEE_RESERVED_LOTS}
                </ProductHeldLink>
              </>
            ) : null}
          </Text>
        </Stack>
      </Group>
      {cancelling ? (
        <CancelReleaseDialog
          release={cancelling.release}
          opened={cancelling.open}
          onClose={() => setCancelling({ ...cancelling, open: false })}
        />
      ) : null}
    </Box>
  );
}
