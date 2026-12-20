// The Release region's content: the way into today's release or the ticked orders, the review of one preview, and
// one line per release with its packing list. The region itself (its section and heading) is the page's.
import { Alert, Button, Text } from '@mantine/core';
import { IconAlertTriangle, IconPrinter } from '@tabler/icons-react';
import { useQueryClient } from '@tanstack/react-query';
import { useContext, useEffect, useEffectEvent, useRef, useState, useSyncExternalStore } from 'react';
import { createPortal } from 'react-dom';
import { ApiError, isStaleAnswer, newAction } from '@/api/client';
import { actionTime } from '@/api/format';
import {
  keys,
  useApprove,
  useGenerationChange,
  usePlanError,
  usePreview,
  useReleases,
  useReleasesHeld,
  useResetting,
  useWorkspaceInfo,
} from '@/api/hooks';
import type { BoardRow, PreviewResponse, Release } from '@/api/types';
import * as W from '@/api/words';
import { isLost, useLostOutcome } from '@/api/ownChange';
import { LostLine } from '@/panels/LostLine';
import { ReadAgain } from '@/panels/ReadAgain';
import { Hint } from '@/kit/components/Hint';
import { TourContext } from '@/kit/tour/context';
import { useAnswerClose } from '@/panels/answerClose';
import { TodaysReleaseButton, useSelectionSlot, useTicksAway } from '@/panels/board';
import { packingListHref } from '@/routes';
import { APPROVE_STEP, APPROVE_TARGET } from '@/tour';
import { ReleaseReview } from './ReleaseReview';
import { SelectionBar } from './SelectionBar';
import * as R from './words';
import './release.css';

export interface ReleasePanelProps {
  /** The ticked ready rows (the board's selection; the shell keeps it). */
  selected: Map<string, BoardRow>;
  /** Called after an approval's 201, so the shell clears the ticks. */
  onReleased(): void;
  /** Unticks every ticked order: the bar of the ticked orders' "Clear". */
  onClear?(): void;
  /** Opens an order's "Why not?": a left-out order pressed in the review. */
  onWhyNot?(orderId: string): void;
}

type Selection = { orderIds: string[] } | { selection: 'due_now' };

interface Review {
  answer: PreviewResponse;
  receivedAt: number;
  selection: Selection;
}

const never = () => () => {};

/** Long enough for the dialog to fade out (its transition is shorter), so its focus trap has let go. */
const CLOSED_MS = 200;

/** How long the ticks stay still before a screen reader is told their count, so a run of ticks is told once. */
const SAY_AFTER_MS = 700;

/**
 * Whether the tour stands at its sixth step, the release, and the way to open that step again so its card is placed
 * by the element that now carries its target. Outside a tour (a panel's own test) it is never there.
 */
function useApproveStep(): { here: boolean; reopen: () => void } {
  const tour = useContext(TourContext);
  const store = tour?.store;
  const here = useSyncExternalStore(
    store ? store.subscribe : never,
    () => {
      const s = store?.getState();
      return !!s && s.phase === 'step' && s.progress.at === APPROVE_STEP;
    },
    () => false,
  );
  return { here, reopen: () => store?.getState().resume() };
}

/** An answer's refusal the person should read: none for an answer that belongs to a generation the page has left. */
const shown = (e: unknown): ApiError | null => (e instanceof ApiError && !isStaleAnswer(e) ? e : null);

function ReleaseLine({
  release,
  timeZone,
  tourTarget,
}: {
  release: Release;
  timeZone: string | undefined;
  tourTarget: boolean;
}) {
  const lineId = `release-line-${release.releaseId}`;
  const at = (instant: string | null) => (instant && timeZone ? actionTime(instant, timeZone) : null);
  // The figures and who approved; the release's id and its packing task are the banner's and the packing list's to say.
  const approvedAt = at(release.approvedAt);
  const cancelledAt = at(release.cancelledAt);
  return (
    <div data-testid={`release-${release.releaseId}`} data-state={release.state} className="release-line">
      <Text size="sm" fw={600} id={lineId}>
        {release.state === 'cancelled' ? W.cancelledTotals(release.totals) : W.releasedTotals(release.totals)}
      </Text>
      {approvedAt ? (
        <Hint label={W.ACTION_TIME_TITLE}>
          <Text size="sm">{W.approvedLine(release.approvedBy, approvedAt)}</Text>
        </Hint>
      ) : null}
      {release.state === 'cancelled' && cancelledAt ? (
        <Hint label={W.ACTION_TIME_TITLE}>
          <Text size="sm">{W.cancelledLine(cancelledAt)}</Text>
        </Hint>
      ) : null}
      <Text size="sm" c="dimmed">
        {W.NO_POSTING}
      </Text>
      {release.state === 'released' ? (
        // Room around the button, so the tour's ring on its sixth step stands clear of it.
        <div data-kit-tour={tourTarget ? APPROVE_TARGET : undefined} className="release-packing-target">
          <Button
            component="a"
            href={packingListHref(release.releaseId)}
            aria-describedby={lineId}
            variant="filled"
            leftSection={<IconPrinter size={17} aria-hidden />}
            data-testid={`release-${release.releaseId}-packing-list`}
          >
            {W.PACKING_LIST}
          </Button>
        </div>
      ) : null}
    </div>
  );
}

export function ReleasePanel({ selected, onReleased, onClear, onWhyNot }: ReleasePanelProps) {
  const client = useQueryClient();
  const leave = useAnswerClose();
  const releases = useReleases();
  const preview = usePreview();
  const info = useWorkspaceInfo();
  const planError = usePlanError();
  const resetting = useResetting();
  const step = useApproveStep();
  const [review, setReview] = useState<Review | null>(null);
  // Closed by its answer: the review leaves at once, never drawn beside or fading out over the release it made.
  const approve = useApprove(() => leave.answered(() => setReview(null)));
  // One key per preview: a second press, or "Try again", sends the same approval again.
  const [action, setAction] = useState(() => newAction());
  const [focusOn, setFocusOn] = useState<string | null>(null);
  const opener = useRef<HTMLElement | null>(null);
  const lastAsked = useRef<Selection>({ selection: 'due_now' });
  const root = useRef<HTMLDivElement>(null);
  const timeZone = info.data?.rules.timeZone;

  const ask = (selection: Selection, again = false) => {
    if (resetting) return;
    // The control that opened the review gets the focus back when it closes; "Review again" keeps the first one.
    if (!again)
      opener.current = document.activeElement instanceof HTMLElement ? document.activeElement : null;
    lastAsked.current = selection;
    approve.reset();
    preview.mutate(selection, {
      onSuccess: (answer) => {
        setReview({ answer, receivedAt: Date.now(), selection });
        setAction(newAction());
        approve.reset();
      },
    });
  };

  const giveFocusBack = () =>
    setTimeout(() => {
      const el = opener.current;
      if (el && el.isConnected && !el.hasAttribute('disabled')) el.focus();
      else root.current?.querySelector<HTMLElement>('button:not([disabled]), a[href]')?.focus();
    }, CLOSED_MS);

  const close = () => {
    setReview(null);
    approve.reset();
    preview.reset();
    giveFocusBack();
  };

  // A left-out order pressed in the review: the review closes as Discard closes it, and once it has faded out and its
  // focus trap has let go, that order's "Why not?" opens and takes the focus; closing that window puts the focus on
  // the order's own "Why not?" on the board.
  const whyNot = onWhyNot
    ? (orderId: string) => {
        setReview(null);
        approve.reset();
        preview.reset();
        setTimeout(() => onWhyNot(orderId), CLOSED_MS);
      }
    : undefined;

  const approveNow = () => {
    if (!review || resetting) return;
    approve.mutate(
      { previewToken: review.answer.previewToken, action },
      {
        onSuccess: (answer) => {
          setReview(null);
          preview.reset();
          onReleased();
          setFocusOn(answer.release.releaseId);
        },
        onError: (e) => {
          // An approval whose answer was lost on its way may have made the release: the review leaves at once, and the
          // region says what the releases, read again, show (approved, or nothing reserved with the review offered
          // again).
          if (isLost(e)) {
            leave.answered(() => setReview(null));
            preview.reset();
          }
          // The release that already holds these orders is read again, so its line shows in the region; so is an
          // approval whose answer was lost on its way, which may have made the release.
          if (e instanceof ApiError && (e.code === 'already_released' || e.code === 'no_answer')) {
            void client.invalidateQueries({ queryKey: keys.releases });
            void client.invalidateQueries({ queryKey: ['board'] });
          }
        },
      },
    );
  };

  // A lost approval found done: the board opens its Released tab, as after an answer.
  const lostOutcome = useLostOutcome(isLost(approve.error) ? approve.context : undefined);
  const lostDone = lostOutcome === 'done';
  const releasedNow = useEffectEvent(onReleased);
  useEffect(() => {
    if (lostDone) releasedNow();
  }, [lostDone]);

  // A change of generation drops the open review: its preview belonged to the old one.
  useGenerationChange(() => {
    if (review) leave.answered(() => setReview(null));
    setReview(null);
    setFocusOn(null);
    approve.reset();
    preview.reset();
  });

  // After an approval the new release's "Packing list" takes the focus, once its line is drawn and the dialog, whose
  // focus trap would pull it back, has faded out.
  useEffect(() => {
    if (!focusOn || review) return;
    const link = root.current?.querySelector<HTMLElement>(`[data-testid="release-${focusOn}-packing-list"]`);
    if (!link) return;
    const id = setTimeout(() => {
      link.focus();
      setFocusOn(null);
    }, CLOSED_MS);
    return () => clearTimeout(id);
  }, [focusOn, releases.data, review]);

  // From the reader's own receipt, cancel or reset until the releases are read again, the list is that of the plan
  // before: held back. After his approval or cancel it shows the release his answer carries meanwhile.
  const held = useReleasesHeld();
  const listHeld = held && held.only === null ? held.line : null;
  const items = releases.data?.items ?? [];
  const newest = items.find((r) => r.state === 'released') ?? null;
  // Exactly one element carries the tour's sixth target: the open review's button, else the newest release's
  // "Packing list", else (while the tour stands there) the line that says what the step asks for.
  const holder = review ? 'review' : newest ? newest.releaseId : step.here ? 'wait' : null;
  const lastHolder = useRef(holder);
  useEffect(() => {
    if (lastHolder.current === holder) return;
    lastHolder.current = holder;
    if (step.here && holder) step.reopen();
  }, [holder, step]);

  const previewError = shown(preview.error);
  const approveError = shown(approve.error);

  // The ticked orders: the button below and the bar at the foot of the Orders card both review them, under the same
  // words, off at the same times.
  const reviewTicked = () => ask({ orderIds: [...selected.keys()] });
  const tickedOff = !!planError || resetting;
  const baskets = [...selected.values()].reduce((sum, row) => sum + row.remainingBaskets, 0);
  const away = useTicksAway();
  const slot = useSelectionSlot();
  // A screen reader is told the count once the ticks have been still for a moment (never on each repeat of a held key),
  // and told when none is left; nothing is said before the first tick.
  const [said, setSaid] = useState('');
  const toSay = selected.size > 0 ? R.tickedSaid(selected.size, baskets, away) : said ? R.NONE_TICKED : '';
  useEffect(() => {
    if (toSay === said) return;
    const id = setTimeout(() => setSaid(toSay), SAY_AFTER_MS);
    return () => clearTimeout(id);
  }, [toSay, said]);
  // "Clear" leaves with the bar: the focus goes to the tick box of the order ticked last when the board draws it, else
  // to the board's heading, never to the body.
  const clear = () => {
    const last = [...selected.keys()].at(-1);
    onClear?.();
    setTimeout(() => {
      const box = last
        ? document.querySelector<HTMLElement>(`[data-order-id="${last}"] input[type="checkbox"]`)
        : null;
      (box ?? document.querySelector<HTMLElement>('[data-testid="board-heading"]'))?.focus();
    }, 0);
  };

  return (
    <div ref={root} className="release-region" data-kit-tour-keep-clear>
      {/* While the tour stands here, its card is above the button it asks for and the line that says so. */}
      <div data-kit-tour={holder === 'wait' ? APPROVE_TARGET : undefined} className="release-start">
        {/* Off, with every other button here, while the workspace is reset. */}
        <fieldset disabled={resetting} className="release-today" data-kit-tour="release-today">
          <TodaysReleaseButton
            onReview={() => ask({ selection: 'due_now' })}
            loading={preview.isPending && !review}
            ticked={selected.size}
          />
        </fieldset>
        {holder === 'wait' ? (
          <div role="status" className="release-tour-wait" data-testid="release-tour-wait">
            {R.TOUR_ASKS}
          </div>
        ) : null}
      </div>
      {/* A first look offers one way to release: the second appears once a ready order is ticked, and is then the one
          drawn in the brand's colour, while today's button names all of today's orders. */}
      {selected.size > 0 ? (
        <Button variant="filled" disabled={tickedOff} onClick={reviewTicked} data-testid="preview-selected">
          {W.previewSelected(selected.size)}
        </Button>
      ) : null}
      {selected.size > 0 && slot && onClear
        ? createPortal(
            <SelectionBar
              line={R.tickedLine(selected.size, baskets, away)}
              reviewWords={W.previewSelected(selected.size)}
              reviewDisabled={tickedOff}
              onReview={reviewTicked}
              onClear={clear}
            />,
            slot,
          )
        : null}
      <div aria-live="polite" className="app-sr" data-testid="ticked-said">
        {said}
      </div>
      {previewError && !review ? (
        <Alert
          role="alert"
          color="red"
          icon={<IconAlertTriangle size={18} aria-hidden />}
          title={previewError.message}
          data-testid="preview-error"
        >
          {previewError.code === 'workspace_busy' ? (
            <Button size="xs" variant="light" color="red" onClick={() => ask(lastAsked.current, true)}>
              {W.TRY_AGAIN}
            </Button>
          ) : null}
        </Alert>
      ) : null}

      <ReleaseReview
        key={leave.key}
        answer={review?.answer ?? null}
        receivedAt={review?.receivedAt ?? 0}
        rules={info.data?.rules}
        approving={approve.isPending}
        reviewing={preview.isPending}
        error={approveError ?? (review ? previewError : null)}
        blocked={!!planError || resetting}
        tourTarget={holder === 'review'}
        onApprove={approveNow}
        onDiscard={close}
        onReviewAgain={() => review && ask(review.selection, true)}
        onWhyNot={whyNot}
      />

      {isLost(approve.error) ? (
        <LostLine pressed={approve.context} words={W.LOST_APPROVE} testId="release-lost" />
      ) : null}

      <div className="release-lines">
        {releases.isError && !releases.data ? (
          <Alert
            role="alert"
            color="red"
            icon={<IconAlertTriangle size={18} aria-hidden />}
            title={shown(releases.error)?.message ?? W.NO_ANSWER}
          >
            <Button size="xs" variant="light" color="red" onClick={() => void releases.refetch()}>
              {W.TRY_AGAIN}
            </Button>
          </Alert>
        ) : listHeld && releases.data ? (
          // Held back: the box's line above already says the plan is made again; once the list could not be read
          // again, this says so with its "Read again".
          <ReadAgain readKey={keys.releases} testId="releases-read-again" withLine />
        ) : !releases.data ? null : items.length === 0 ? (
          <Text size="xs" c="dimmed" data-testid="release-hint">
            {selected.size > 0 ? W.tickedPreviewLine(selected.size) : W.NO_RELEASE_YET}
          </Text>
        ) : (
          items.map((r) => (
            <ReleaseLine
              key={r.releaseId}
              release={r}
              timeZone={timeZone}
              tourTarget={holder === r.releaseId}
            />
          ))
        )}
        {/* A list already read whose read again failed keeps what it holds, with the line and Read again. */}
        {releases.isError && releases.data && !listHeld ? (
          <ReadAgain readKey={keys.releases} testId="releases-not-read-again" withLine always />
        ) : null}
      </div>
    </div>
  );
}
