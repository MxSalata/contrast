// The button that opens the review of today's release. Its count is the board's own answer: before that answer, or when
// the plan could not be read (on any tab, also after a good answer), it is off and names no number; once today's orders are released it gives way to a line
// that says so, and no second release of those orders is offered. While orders are ticked it names all of today's
// orders and is drawn plainly, so the ticked orders' own button beside it is the one that stands out.
import { Button, Group, Text } from '@mantine/core';
import { IconPackage, IconTruckLoading } from '@tabler/icons-react';
import { useQueryClient } from '@tanstack/react-query';
import { useLayoutEffect } from 'react';
import { keys, useBoard, usePlanError, useReleases, useShortages } from '@/api/hooks';
import { useHeldLine } from '@/api/ownChange';
import { showReleaseBoxPlanning } from '@/api/shownReleaseBox';
import * as W from '@/api/words';
import { ReadAgain } from '@/panels/ReadAgain';

export function TodaysReleaseButton({
  onReview,
  loading,
  ticked = 0,
}: {
  onReview: () => void;
  loading: boolean;
  /** How many orders are ticked: then this button names all of today's and steps back for the ticked orders' own. */
  ticked?: number;
}) {
  const board = useBoard('due_now');
  const releases = useReleases();
  // While a shortage waits for a decision, that decision is the next step and wears the page's one filled button;
  // the release takes the fill once none is open.
  const shortages = useShortages();
  const decisionOpen = shortages.data?.items.some((x) => x.state === 'decision_required') ?? false;
  const planError = usePlanError();
  // From the reader's own receipt, release, cancel or reset until the board is read again, its count is that of the
  // plan before: nothing is offered from it, and the box says the plan is made again.
  const held = useHeldLine(keys.board('due_now'));
  const first = board.isError || planError ? undefined : board.data?.pages[0];
  // Held also once its read failed after the reader's own change: the box says so and offers "Read again", never a
  // button that cannot be pressed.
  const planning = held && board.data ? held : null;
  // The tour's sixth card is held exactly while this line is drawn: it is told before the frame is painted.
  const client = useQueryClient();
  useLayoutEffect(() => showReleaseBoxPlanning(client, planning !== null), [client, planning]);
  useLayoutEffect(() => () => showReleaseBoxPlanning(client, false), [client]);
  const icon = <IconTruckLoading size={17} aria-hidden />;
  if (planning)
    return (
      <Group gap={8}>
        <Text fw={600} role="status" data-testid="todays-release-planning">
          {planning}
        </Text>
        <ReadAgain readKey={keys.board('due_now')} testId="todays-release-read-again" />
      </Group>
    );
  if (!first)
    return (
      <Button variant="default" leftSection={icon} disabled className="board-review-today">
        {W.REVIEW_TODAY}
      </Button>
    );
  const orders = first.summary.todaysRelease.orders;
  if (orders === 0 && releases.data?.items.some((r) => r.state === 'released'))
    return (
      <Group gap={8} wrap="nowrap" className="board-approved" data-testid="todays-release-approved">
        <IconPackage size={18} aria-hidden className="state-icon" data-state="released" />
        <Text fw={600}>{W.TODAYS_RELEASE_APPROVED}</Text>
      </Group>
    );
  return (
    <Button
      variant={ticked > 0 || decisionOpen ? 'default' : 'filled'}
      data-next-step={ticked > 0 || decisionOpen ? undefined : 'true'}
      leftSection={icon}
      disabled={orders === 0}
      onClick={onReview}
      loading={loading}
      className="board-review-today"
      data-testid="review-today"
    >
      {ticked > 0 ? W.reviewAllToday(orders) : W.reviewToday(orders)}
    </Button>
  );
}
