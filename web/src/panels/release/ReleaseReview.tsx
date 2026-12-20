// The release review: what one preview would reserve, under which rules, and what releasing does. It is a dialog drawn
// inside the Release region, so everything it shows belongs to that region. Opening or closing it reserves nothing:
// only its Release button sends a change.
import { Alert, Anchor, Badge, Button, Group, Modal, Table, Text, UnstyledButton } from '@mantine/core';
import { WindowClose } from '@/kit/components/WindowClose';
import { useMediaQuery } from '@mantine/hooks';
import {
  IconAlertTriangle,
  IconBasket,
  IconCircleCheck,
  IconClock,
  IconFileText,
  IconInfoCircle,
  IconLock,
  IconStack2,
} from '@tabler/icons-react';
import { useId, useMemo, useState, useSyncExternalStore } from 'react';
import { ApiError } from '@/api/client';
import { cellDate, shortPartName } from '@/api/format';
import type { OrderState, PreviewResponse, WorkspaceInfo } from '@/api/types';
import * as W from '@/api/words';
import { TourDock } from '@/kit/tour';
import * as R from './words';
import './release.css';

/** Where the review is one scrolling page with its buttons kept at the bottom: a phone's width, or a short screen. */
export const COMPACT_REVIEW = '(max-width: 36em), (max-height: 40em)';

/**
 * The two lists, between the review's head and foot, made a named region the keyboard reaches, so the arrow keys and
 * Page Down scroll them in every engine, whether or not they hold a control (an engine may otherwise let the keyboard in
 * only while they hold none). Its focus ring is drawn inside its edge, where the dialog does not cut it off. On a phone
 * the whole review scrolls as one page with its title inside, so the keys scroll it from the title on.
 */
const scrollArea = (name: string) =>
  ({ tabIndex: 0, role: 'region', 'aria-label': name, style: { outlineOffset: -2 } }) as const;

/** How many orders the review lists before "Show all". */
export const FIRST_ORDERS = 9;
/** The clock turns amber for the preview's last two minutes. */
const SOON_SECONDS = 120;

const everySecond = (changed: () => void) => {
  const id = setInterval(changed, 1000);
  return () => clearInterval(id);
};
const wholeSecond = () => Math.floor(Date.now() / 1000);

/** Seconds left until an instant, by the page's clock, read again every second. */
export function useSecondsLeft(expiresAt: number | null): number {
  const second = useSyncExternalStore(everySecond, wholeSecond, wholeSecond);
  return expiresAt === null ? 0 : Math.max(0, Math.floor(expiresAt / 1000) - second);
}

/** What the review is refused with, sorted by what the person can do about it. */
export type Refusal =
  { kind: 'expired' } | { kind: 'stale'; lines: string[] } | { kind: 'other'; error: ApiError };

/** Refusals that say nothing was done yet, and an approval with no answer: each offers the same approval again. */
const TRY_AGAIN_CODES = new Set(['workspace_busy', 'production_stopped', 'no_answer']);
const ORDER_STATES = new Set(Object.keys(W.STATE_IN_SENTENCE));
const stateWords = (v: unknown) =>
  typeof v === 'string' && ORDER_STATES.has(v) ? W.STATE_IN_SENTENCE[v as OrderState] : String(v);

/** The refusal of an approval (or a preview asked again), in the review's own terms; null for none. */
export function refusalOf(error: ApiError | null, answer: PreviewResponse): Refusal | null {
  if (!error) return null;
  if (error.code === 'preview_expired') return { kind: 'expired' };
  if (error.code === 'stale_preview') {
    const changes = Array.isArray(error.details?.changes) ? (error.details.changes as R.PreviewChange[]) : [];
    const names = new Map(answer.orders.map((o) => [o.orderId, o.customerName]));
    for (const x of answer.excluded) names.set(x.orderId, x.customerName);
    const lines = changes.map((c) =>
      R.staleChangeLine(
        { ...c, before: stateWords(c.before), after: stateWords(c.after) },
        (c.orderId && names.get(c.orderId)) ?? c.orderId ?? '',
      ),
    );
    return { kind: 'stale', lines };
  }
  return { kind: 'other', error };
}

export interface ReleaseReviewProps {
  /** The preview on show; the dialog is open while there is one. */
  answer: PreviewResponse | null;
  /** When the page received it: the note's minutes are the time between then and its expiry. */
  receivedAt: number;
  /** The rules the plan was calculated under (GET /workspace), for the chips; the chips wait for them. */
  rules: WorkspaceInfo['rules'] | undefined;
  approving: boolean;
  /** A preview being asked again ("Review again"). */
  reviewing: boolean;
  /** The approval's refusal, or the refusal of a preview asked again, for this preview. */
  error: ApiError | null;
  /** Off while the workspace is reset or no plan could be calculated. */
  blocked: boolean;
  /** Whether the tour's sixth step points at this dialog's Release button. */
  tourTarget: boolean;
  onApprove(): void;
  onDiscard(): void;
  onReviewAgain(): void;
  /**
   * A left-out order pressed: the review closes, dropping its preview as Discard does, and that order's "Why not?"
   * opens. Without it the left-out orders are plain words.
   */
  onWhyNot?(orderId: string): void;
}

/**
 * The small muted icon beside each of the review's four figures, in the figures' order: orders, baskets, units to
 * reserve, lots. Each only decorates its word; the figures' sentence is what a screen reader reads.
 */
const TILE_ICONS = [IconFileText, IconBasket, IconLock, IconStack2] as const;

function Chip({ children }: { children: string }) {
  return (
    <li className="release-chip">
      <IconInfoCircle size={15} aria-hidden />
      <span>{children}</span>
    </li>
  );
}

export function ReleaseReview({
  answer: current,
  receivedAt,
  rules,
  approving,
  reviewing,
  error,
  blocked,
  tourTarget,
  onApprove,
  onDiscard,
  onReviewAgain,
  onWhyNot,
}: ReleaseReviewProps) {
  // A phone, or a screen too short for a head and a foot that both stay in view: the whole review then scrolls as one
  // page, and only one line and the two buttons stay at the bottom of the screen.
  const compact = !!useMediaQuery(COMPACT_REVIEW, false, { getInitialValueInEffect: false });
  // While the dialog closes it keeps showing the preview it showed, with the time that preview was received, so it
  // neither empties nor counts its minutes from no time at all before it fades.
  const [last, setLast] = useState({ answer: current, receivedAt });
  if (current && (current !== last.answer || receivedAt !== last.receivedAt))
    setLast({ answer: current, receivedAt });
  const answer = current ?? last.answer;
  const shownAt = current ? receivedAt : last.receivedAt;
  const expiresAt = answer ? Date.parse(answer.expiresAt) : null;
  const left = useSecondsLeft(expiresAt);
  // "Show all" holds for the preview it was pressed on: a new preview starts folded again.
  const [allFor, setAllFor] = useState<string | null>(null);
  const all = answer !== null && allFor === answer.previewToken;
  const ids = { parts: useId(), orders: useId(), note: useId(), whyNot: useId() };
  const parts = useMemo(() => new Map(answer?.perPart.map((p) => [p.partId, p.partName]) ?? []), [answer]);

  const refusal = answer ? refusalOf(error, answer) : null;
  const timedOut = answer !== null && left <= 0;
  const expired = timedOut || refusal?.kind === 'expired';
  const minutes = answer ? Math.round((Date.parse(answer.expiresAt) - shownAt) / 60_000) : 0;
  const shown = answer ? (all ? answer.orders : answer.orders.slice(0, FIRST_ORDERS)) : [];
  const canApprove = !expired && refusal?.kind !== 'stale' && !blocked && !reviewing;

  // The review's parts, put together below in one of two ways.
  const head = answer ? (
    <>
      <div className="release-review-head">
        <div className="release-review-titles">
          <Text className="release-overline" component="div">
            <Modal.Title component="h3" className="release-overline-title" tabIndex={-1} data-autofocus>
              {W.RELEASE_REVIEW}
            </Modal.Title>
            <span aria-hidden> · </span>
            <span>{R.NOTHING_RESERVED}</span>
          </Text>
          {/* The four figures as a strip of tiles; the sentence that joins them is kept for a reader of words. */}
          <Text className="app-sr" data-testid="release-review-totals">
            {W.previewTotals(answer.totals)}
          </Text>
          <div className="release-totals" aria-hidden="true" data-testid="release-review-tiles">
            {R.totalTiles(answer.totals).map(([figure, label], i) => {
              const Icon = TILE_ICONS[i];
              return (
                <div key={label} className="release-total">
                  <span className="release-total-figure">{figure}</span>
                  <span className="release-total-label">
                    <Icon size={14} aria-hidden className="release-total-icon" />
                    {label}
                  </span>
                </div>
              );
            })}
          </div>
        </div>
        {/* The clock and the window's Close, at the head's right end. */}
        <div className="release-review-corner">
          {/* The clock is quiet grey while there is time, amber in its last two minutes and red once it has run out. */}
          <Badge
            variant="light"
            color={expired ? 'red' : left <= SOON_SECONDS ? 'yellow' : 'gray'}
            data-soon={!expired && left <= SOON_SECONDS ? true : undefined}
            radius="xl"
            tt="none"
            size="lg"
            role="timer"
            aria-live="off"
            leftSection={<IconClock size={15} aria-hidden />}
            className="release-review-expires"
            data-testid="release-review-expires"
          >
            {expired ? W.EXPIRED : W.expiresChip(left)}
          </Badge>
          <WindowClose onClick={onDiscard} disabled={approving} testId="release-close" />
        </div>
      </div>
      {answer.excluded.length ? (
        <div className="release-excluded" data-testid="release-review-excluded">
          <Text size="sm" fw={600} component="p" id={ids.note}>
            {W.LEFT_OUT}
          </Text>
          <ul aria-labelledby={ids.note}>
            {answer.excluded.map((x) => {
              const part = x.primaryBlocker ? shortPartName(x.primaryBlocker.partName, false) : null;
              const why = R.leftOutWhy(x.state, W.STATE_IN_SENTENCE[x.state], part);
              const words = `${x.position} ${x.customerName} (${why})`;
              return (
                <li key={x.orderId}>
                  {/* Each left-out order opens its own "Why not?", which says what stops it and leads to its
                      shortage; the review closes first, so no window opens over a dialog. */}
                  {onWhyNot ? (
                    <Anchor
                      component="button"
                      type="button"
                      inherit
                      c="inherit"
                      className="release-excluded-order"
                      onClick={() => onWhyNot(x.orderId)}
                      disabled={approving}
                      aria-describedby={ids.whyNot}
                      data-testid={`release-excluded-${x.position}`}
                    >
                      {words}
                    </Anchor>
                  ) : (
                    words
                  )}
                </li>
              );
            })}
          </ul>
          {onWhyNot ? (
            <span id={ids.whyNot} className="app-sr">
              {R.EXCLUDED_WHY_NOT}
            </span>
          ) : null}
        </div>
      ) : null}
      {/* The rules the review was calculated under, as one quiet line under what is left out. */}
      <ul className="release-chips" aria-label={W.RULES_IN_FORCE} data-testid="release-review-rules">
        <Chip>{R.snapshotChip(cellDate(answer.context.planningDate))}</Chip>
        {rules ? <Chip>{W.priorityLabel(rules.priorityRule)}</Chip> : null}
        {rules ? (
          <Chip>
            {R.lotsFromChip(
              cellDate(rules.boundaryForPlanningDate),
              rules.shelfLifeDays,
              rules.shelfLifeLastDay,
            )}
          </Chip>
        ) : null}
      </ul>
    </>
  ) : null;
  const lists = answer ? (
    <Modal.Body className="release-review-body" {...(compact ? {} : scrollArea(R.LISTS_AREA))}>
      <section className="release-col" aria-labelledby={ids.parts}>
        <h4 className="release-h4" id={ids.parts}>
          {R.BY_INGREDIENT}
        </h4>
        <Table className="release-table" aria-labelledby={ids.parts} data-testid="release-review-parts">
          <Table.Thead>
            <Table.Tr>
              <Table.Th scope="col">{R.INGREDIENT}</Table.Th>
              <Table.Th scope="col" className="num">
                {R.UNITS}
              </Table.Th>
              <Table.Th scope="col" className="num">
                {R.LOTS}
              </Table.Th>
              <Table.Th scope="col" className="num">
                {R.ORDERS}
              </Table.Th>
            </Table.Tr>
          </Table.Thead>
          <Table.Tbody>
            {answer.perPart.map((p) => (
              <Table.Tr key={p.partId} data-testid={`release-review-part-${p.partId}`}>
                <Table.Th scope="row" fw={400}>
                  {p.partName}
                </Table.Th>
                <Table.Td className="num">{p.units.toLocaleString('en-US')}</Table.Td>
                <Table.Td className="num">{p.lots.toLocaleString('en-US')}</Table.Td>
                <Table.Td className="num">{p.orders.toLocaleString('en-US')}</Table.Td>
              </Table.Tr>
            ))}
            {/* The total is the table's own last row, each figure under its column. Its class is its own: the tiles at
                the top of the review are drawn as boxes, and a row given their class was drawn as one too. */}
            <Table.Tr className="release-parts-total" data-testid="release-review-parts-total">
              <Table.Th scope="row">{R.TOTAL}</Table.Th>
              <Table.Td className="num">{answer.totals.units.toLocaleString('en-US')}</Table.Td>
              <Table.Td className="num">{answer.totals.lots.toLocaleString('en-US')}</Table.Td>
              <Table.Td className="num">{answer.totals.orders.toLocaleString('en-US')}</Table.Td>
            </Table.Tr>
          </Table.Tbody>
        </Table>
      </section>

      <div className="release-col">
        <section aria-labelledby={ids.orders}>
          <h4 className="release-h4" id={ids.orders}>
            {R.BY_ORDER}{' '}
            {!all && answer.orders.length > FIRST_ORDERS ? (
              <span className="release-dim">{R.firstOf(FIRST_ORDERS, answer.orders.length)}</span>
            ) : null}
          </h4>
          <Table className="release-table" aria-labelledby={ids.orders} data-testid="release-review-orders">
            <Table.Thead>
              <Table.Tr>
                <Table.Th scope="col" className="num">
                  {R.QUEUE}
                </Table.Th>
                <Table.Th scope="col">{R.STORE}</Table.Th>
                <Table.Th scope="col" className="num">
                  {R.BASKETS}
                </Table.Th>
                <Table.Th scope="col" className="num">
                  {R.UNITS}
                </Table.Th>
                <Table.Th scope="col" className="num">
                  {R.LOTS}
                </Table.Th>
              </Table.Tr>
            </Table.Thead>
            <Table.Tbody>
              {shown.map((o) => (
                <Table.Tr key={o.orderId} data-testid={`release-review-order-${o.position}`}>
                  <Table.Td className="num">{o.position}</Table.Td>
                  <Table.Th scope="row" fw={400}>
                    {o.customerName}
                    {all ? (
                      <span className="release-picks">
                        {o.picks.map((p) => (
                          <span key={`${p.partId}-${p.lotId}`}>
                            {R.pickLine(
                              shortPartName(parts.get(p.partId) ?? p.partId, true),
                              p.lotId.slice(0, 8),
                              p.quantity,
                            )}
                          </span>
                        ))}
                      </span>
                    ) : null}
                  </Table.Th>
                  <Table.Td className="num">{o.baskets.toLocaleString('en-US')}</Table.Td>
                  <Table.Td className="num">{o.units.toLocaleString('en-US')}</Table.Td>
                  <Table.Td className="num">{o.lots.toLocaleString('en-US')}</Table.Td>
                </Table.Tr>
              ))}
            </Table.Tbody>
          </Table>
          {!all && answer.orders.length > FIRST_ORDERS ? (
            <UnstyledButton
              className="release-show-all"
              onClick={() => setAllFor(answer.previewToken)}
              data-testid="release-review-show-all"
            >
              {R.showAll(answer.orders.length)}
            </UnstyledButton>
          ) : null}
        </section>
        <Text size="sm" className="release-dim" mt="sm">
          {W.WHOLE_ORDERS} {W.NO_PACKING_RECORD}
        </Text>
      </div>
    </Modal.Body>
  ) : null;
  const approvingBox = answer ? (
    <div className="release-approving" data-testid="release-review-approving">
      <Text size="sm">
        <strong>{R.APPROVING}</strong> {R.APPROVING_RESERVES}
      </Text>
      <Text size="sm" mt={4} data-testid="release-review-cancel">
        {R.CANCEL_UNTIL_STARTED}
      </Text>
    </div>
  ) : null;
  const alert = !answer ? null : expired || refusal?.kind === 'stale' ? (
    <Alert
      role="alert"
      color="yellow"
      icon={<IconAlertTriangle size={18} aria-hidden />}
      title={expired ? W.EXPIRED : R.STALE_HEADING}
      data-testid="release-review-stale"
      className="release-alert"
    >
      {refusal?.kind === 'stale' && !expired
        ? refusal.lines.map((line, i) => (
            <Text size="sm" key={i}>
              {line}
            </Text>
          ))
        : null}
      <Button size="xs" mt={6} onClick={onReviewAgain} loading={reviewing} disabled={blocked}>
        {R.REVIEW_AGAIN}
      </Button>
    </Alert>
  ) : refusal?.kind === 'other' ? (
    <Alert
      role="alert"
      color="red"
      icon={<IconAlertTriangle size={18} aria-hidden />}
      title={refusal.error.message}
      data-testid="release-review-error"
      className="release-alert"
    >
      {/* Nothing answered: the approval may have been made, so it is not called a refusal. Pressed
          again, it goes with the same key, and the answer to the first is given back. */}
      {TRY_AGAIN_CODES.has(refusal.error.code) || refusal.error.status === 0 ? (
        <Button size="xs" variant="light" color="red" onClick={onApprove} disabled={blocked || approving}>
          {W.TRY_AGAIN}
        </Button>
      ) : refusal.error.code === 'already_released' ? (
        <Text size="sm">{R.ALREADY_RELEASED_NEXT}</Text>
      ) : (
        <Text size="sm">{R.NOTHING_RESERVED_TRY_LATER}</Text>
      )}
    </Alert>
  ) : null;
  const footNote = answer ? (
    <Text size="sm" className="release-dim release-foot-note">
      {W.LIMITS[1]} {W.NO_POSTING} {R.CHECKED_AGAIN} {W.previewHolds(minutes)}
    </Text>
  ) : null;
  const buttons = answer ? (
    <Group gap="xs" wrap="nowrap" className="release-review-buttons">
      <Button variant="default" onClick={onDiscard} disabled={approving} data-testid="release-discard">
        {W.DISCARD}
      </Button>
      <div data-kit-tour={tourTarget ? 'release-next' : undefined}>
        <Button
          onClick={onApprove}
          disabled={!canApprove || approving}
          leftSection={<IconCircleCheck size={17} aria-hidden />}
          data-testid="release-approve"
        >
          {approving ? R.RESERVING : W.releaseThese(answer.totals.orders)}
        </Button>
      </div>
    </Group>
  ) : null;

  return (
    <Modal.Root
      opened={current !== null}
      onClose={onDiscard}
      // While the approval is on its way the review stays open, so its outcome is shown where it was asked for.
      closeOnEscape={!approving}
      closeOnClickOutside={!approving}
      withinPortal={false}
      trapFocus
      returnFocus={false}
      fullScreen={compact}
      size={1080}
      transitionProps={{ duration: 120 }}
      className="release-review-root"
    >
      <Modal.Overlay />
      <Modal.Content data-testid="release-preview" className="release-review">
        {/* Only while the review is open: a card placed while it fades out belongs on the page, not in a dialog on
            its way out, which would take the card and the press on its Next with it. */}
        {current !== null ? <TourDock /> : null}
        {answer && compact ? (
          <>
            {/* One page: everything the review says scrolls together, what releasing does right after the orders
                left out. Under it stay one line and the two buttons, so the approval is always on the screen. */}
            <div className="release-review-scroll" data-testid="release-review-scroll">
              {head}
              <div className="release-review-inline">{approvingBox}</div>
              {lists}
              <div className="release-review-inline">{footNote}</div>
            </div>
            <div className="release-review-foot" data-compact="">
              <Text size="sm" className="release-pinned-line" data-testid="release-review-pinned">
                {R.approvingShort(answer.totals.orders)}
              </Text>
              {alert}
              {buttons}
            </div>
          </>
        ) : answer ? (
          <>
            {head}
            {lists}
            <div className="release-review-foot">
              {/* What releasing does stays in view above the button, however far the lists below are scrolled. */}
              {approvingBox}
              {alert}
              <Group justify="space-between" align="center" gap="sm" wrap="wrap">
                {footNote}
                {buttons}
              </Group>
            </div>
          </>
        ) : null}
      </Modal.Content>
    </Modal.Root>
  );
}
