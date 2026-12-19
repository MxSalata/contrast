// The Due now tab once every order due now is released, in place of an empty tab: that they are released, each
// standing release's packing list (the next thing to do with them), and the way to the released orders. Quiet: no
// filled button and no colour but the released state's own on its icon.
import { Anchor, Button, Stack, Text } from '@mantine/core';
import { IconPackage, IconPrinter } from '@tabler/icons-react';
import type { MouseEvent } from 'react';
import { actionTime } from '@/api/format';
import { useReleases, useReleasesHeld, useWorkspaceInfo } from '@/api/hooks';
import type { BoardTab } from '@/api/types';
import { packingListHref } from '@/routes';
import * as D from './doneWords';

/** The board's count of the orders due now and of those released, as its answer gives them. */
export interface DueNowCounts {
  orders: number;
  released: { orders: number };
}

/** Whether the Due now tab is done: it counts orders, and every one of them is released. */
export const dueNowDone = (d: DueNowCounts): boolean => d.orders > 0 && d.released.orders === d.orders;

export function DoneTab({
  dueNow,
  released,
  onTab,
}: {
  dueNow: DueNowCounts;
  /** The Released tab's count. */
  released: number;
  /** Chooses a tab as a press on it does. */
  onTab: (tab: BoardTab) => void;
}) {
  const releases = useReleases();
  const held = useReleasesHeld();
  const timeZone = useWorkspaceInfo().data?.rules.timeZone;
  // The packing lists only from a list read after the last change: none while it is unread or held.
  const standing =
    releases.data && !held
      ? releases.data.items
          .filter((r) => r.state === 'released')
          .sort((a, b) => a.approvedAt.localeCompare(b.approvedAt))
      : [];
  const seeReleased = (event: MouseEvent<HTMLButtonElement>) => {
    // The Released tab takes the focus, as a press on it would leave it.
    const tab = event.currentTarget
      .closest('.board-tabs')
      ?.querySelector<HTMLElement>('[data-testid="board-tab-released"]');
    onTab('released');
    tab?.focus();
  };
  return (
    <Stack gap={6} py="sm" align="flex-start" data-testid="board-done">
      <Text fw={600}>
        <IconPackage size={18} aria-hidden className="state-icon board-reading-mark" data-state="released" />
        {D.allReleased(dueNow.orders)}
      </Text>
      {standing.length > 0 ? (
        <>
          <Text size="sm">{D.packFrom(dueNow.orders, standing.length)}</Text>
          {standing.map((r) => (
            <Anchor
              key={r.releaseId}
              href={packingListHref(r.releaseId)}
              size="sm"
              data-testid={`board-done-packing-list-${r.releaseId}`}
            >
              <IconPrinter size={15} aria-hidden className="board-reading-mark" />
              {D.packingListLink(r.totals.orders, timeZone ? actionTime(r.approvedAt, timeZone) : null)}
            </Anchor>
          ))}
        </>
      ) : null}
      <Button size="xs" variant="default" onClick={seeReleased} data-testid="board-done-see-released">
        {D.seeReleased(released)}
      </Button>
    </Stack>
  );
}
