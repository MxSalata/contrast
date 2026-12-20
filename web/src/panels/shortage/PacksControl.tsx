import {
  ActionIcon,
  Anchor,
  Badge,
  Box,
  Button,
  Group,
  Loader,
  NumberInput,
  Text,
  VisuallyHidden,
} from '@mantine/core';
import { IconAlertTriangle, IconCircleCheck } from '@tabler/icons-react';
import {
  useCallback,
  useId,
  useLayoutEffect,
  useRef,
  useState,
  type CSSProperties,
  type FocusEvent,
  type KeyboardEvent,
  type MouseEvent,
  type ReactNode,
  type RefObject,
} from 'react';
import { count } from '@/api/format';
import { useOrderEvidence, useWorkspaceInfo } from '@/api/hooks';
import type { InboundView, PacksAt, ShortageDetail } from '@/api/types';
import * as W from '@/api/words';
import {
  aheadOfNamed,
  dueNowFreed,
  freesAny,
  openingQuantity,
  stepAt,
  usePacks,
  usePacksAt,
  useSettled,
} from './packs';
import { publishPacksShown } from './packsShown';
import { lossRuns, packsStrip, quantityAt, type InsetCell, type Strip } from './packsStrip';
import { PairTable } from './PairTable';
import {
  captionKind,
  centreOf,
  placeTrack,
  stopKind,
  trackStops,
  type PlacedStop,
  type TrackMode,
  type TrackStop,
} from './packsTrack';
import * as R from './packsWords';
import * as P from './words';
import './packs.css';

/** How long the control rests on a quantity before the orders it makes short are asked for. */
export const PACKS_SETTLE_MS = 300;
/** How many orders made short are listed before "Show the other N". */
export const PACKS_ROWS_SHOWN = 3;
/** How far Page Up and Page Down move the control. */
export const PACKS_PAGE_STEP = 10;

type Lost = PacksAt['lost']['orders'][number];
/** The order the control names (the one marked on the board), as the rows of the orders made short need it. */
type Named = { orderId: string; customerName: string; position: number; readyFrom: number | null };

/**
 * One order made short, as a row of one shape: the store (another order of the store named is said to be another), its
 * place in the queue, the day it is due, the tag "Becomes short" with its icon, what it lacks and the baskets it can no
 * longer ship, its own reason where it differs from the one said above the rows, and "Why?", which names the earlier
 * orders that take what it needs. Between the cells, words a screen reader reads as a pause.
 */
function LostRow({ order, named, shared }: { order: Lost; named: Named | null; shared: string | null }) {
  const [open, setOpen] = useState(false);
  const whyId = useId();
  const taken = order.shortOf.filter((p) => p.takenBy.total > 0);
  const another = !!named && order.customerName === named.customerName && order.orderId !== named.orderId;
  const key = R.reasonKey(order.shortOf);
  const own = key !== null && key !== shared ? R.ownReasonWords(order.shortOf) : '';
  const lacks = R.rowLacks(order.shortOf);
  const pause = <VisuallyHidden>, </VisuallyHidden>;
  return (
    <li className="pk-row" data-testid={`packs-lost-${order.position}`} data-another={another || undefined}>
      <span className="pk-row-store">{R.rowStore(order.customerName, another)}</span>
      {pause}
      <span className="pk-row-queue">{R.rowQueue(order.position)}</span>
      {pause}
      <span className="pk-row-due">{R.rowDue(order.committedShipDate)}</span>
      {pause}
      <Badge
        variant="light"
        radius="xl"
        tt="none"
        size="sm"
        className="pk-tag"
        leftSection={<IconAlertTriangle size={12} aria-hidden />}
      >
        {R.BECOMES_SHORT}
      </Badge>
      {lacks ? (
        <>
          {pause}
          <span className="pk-row-lacks">{lacks}</span>
        </>
      ) : null}
      {pause}
      <span className="pk-row-baskets">{R.rowBaskets(order.remainingBaskets)}</span>
      {own ? (
        <>
          {pause}
          <span className="pk-row-own">{own}</span>
        </>
      ) : null}
      {taken.length > 0 ? (
        <>
          <VisuallyHidden>. </VisuallyHidden>
          <Anchor
            component="button"
            type="button"
            size="sm"
            className="sh-inline-button pk-row-why"
            aria-expanded={open}
            aria-controls={whyId}
            onClick={() => setOpen((o) => !o)}
            data-testid={`packs-why-${order.position}`}
          >
            {P.PACKS_WHY}
          </Anchor>
          <Box id={whyId} hidden={!open} className="pk-row-why-text">
            {open
              ? taken.map((p) => (
                  <Text size="sm" c="dimmed" key={p.partId}>
                    {P.packsWhy(p.partName, p.takenBy)}
                  </Text>
                ))
              : null}
          </Box>
        </>
      ) : null}
    </li>
  );
}

/**
 * The orders the quantity chosen makes short, read for that quantity once the control rests on it, as rows of one
 * shape under the reason most of them share, said once. Where one of them is another order of the store named, a line
 * above them says that the order named is still freed at that quantity, when every quantity from there on keeps it ready.
 */
function LostRows({
  at,
  quantity,
  partName,
  named,
  loading,
  failed,
  onRetry,
}: {
  at: PacksAt | null;
  quantity: number;
  partName: string;
  named: Named | null;
  loading: boolean;
  failed: boolean;
  onRetry: () => void;
}) {
  const [all, setAll] = useState(false);
  if (!at || at.quantity !== quantity) {
    if (failed)
      return (
        <Group gap={8} mt={4} data-testid="packs-rows-not-read">
          <Text size="sm">{P.PACKS_ROWS_NOT_READ}</Text>
          <Button size="compact-xs" variant="default" onClick={onRetry}>
            {W.TRY_AGAIN}
          </Button>
        </Group>
      );
    return loading ? (
      <Group gap={6} mt={4} role="status" data-testid="packs-rows-loading">
        <Loader size={12} aria-hidden />
        <Text size="sm">{P.PACKS_ROWS_LOADING}</Text>
      </Group>
    ) : null;
  }
  const orders = at.lost.orders;
  if (orders.length === 0) return null;
  const shown = all ? orders : orders.slice(0, PACKS_ROWS_SHOWN);
  // "Show the other N" shows what the list holds (50 at most); those past it are said as a number once all are shown.
  const rest = orders.length - PACKS_ROWS_SHOWN;
  const unlisted = Math.max(at.lost.total - orders.length, 0);
  // The reason most of the rows share is said once above them, worked out over every order the list holds, so that it
  // stays the same when the rest are shown.
  const shared = R.sharedReason(orders);
  const stillFreed =
    named !== null &&
    named.readyFrom !== null &&
    quantity >= named.readyFrom &&
    orders.some((o) => o.customerName === named.customerName && o.orderId !== named.orderId);
  return (
    <Box mt={4}>
      {named && stillFreed ? (
        <Text size="sm" data-testid="packs-still-freed">
          {P.packsStillFreed(named.customerName, named.position, quantity, partName)}
        </Text>
      ) : null}
      {shared ? (
        <Text size="sm" className="pk-reason" data-testid="packs-reason">
          {R.sharedReasonWords(shared.shortOf, orders.length)}
        </Text>
      ) : null}
      <ul className="pk-rows" aria-label={P.packsLostName(quantity, partName)} data-testid="packs-rows">
        {shown.map((o) => (
          <LostRow key={o.orderId} order={o} named={named} shared={shared?.key ?? null} />
        ))}
      </ul>
      {rest > 0 ? (
        <Anchor
          component="button"
          type="button"
          size="sm"
          className="sh-inline-button"
          aria-expanded={all}
          onClick={() => setAll((a) => !a)}
          data-testid="packs-more-rows"
        >
          {all ? P.PACKS_FEWER_ROWS : P.packsMoreRows(rest)}
        </Anchor>
      ) : null}
      {unlisted > 0 && (all || rest <= 0) ? (
        <Text size="sm" c="dimmed" data-testid="packs-unlisted">
          {P.packsUnlisted(unlisted)}
        </Text>
      ) : null}
    </Box>
  );
}

/** The slider's thumb, in px: the same in every browser (packs.css), so the marks stand where the thumb does. */
export const PACKS_THUMB = 20;
/** The least room between two captions under the track, in px. */
const CAPTION_GAP = 12;
/** A number's padding and border, either side together, and its least size (larger under a coarse pointer). */
const NUMBER_EDGES = 14;
const NUMBER_LEAST = 24;
const NUMBER_LEAST_COARSE = 28;
/** A caption's mark and the space after it, and a little room for rounding. */
const CAPTION_MARK = 16;
const CAPTION_SLACK = 2;
/** Marks closer than this, in px, share one stem: 119 and 120 of 440 at a laptop's width. */
const STEM_MERGE = 2;

/** The caption of a mark, or null where it has none. */
function captionOf(s: TrackStop): string | null {
  const kind = captionKind(s);
  if (kind === 'due') return R.dueCaption(s.freed ?? 0, s.shortDueNow ?? 0);
  if (kind === 'loss') return R.lossCaption(s.lost ?? 0);
  if (kind === 'whole') return R.WHOLE_CAPTION;
  return null;
}

/**
 * A caption's mark: the state it speaks of, with the board's icon for that state in that state's colour, beside its
 * words (never the colour alone).
 */
function captionMark(s: TrackStop) {
  const kind = captionKind(s);
  if (kind === 'due')
    return (
      <span className="pk-mark" data-state="ready">
        <IconCircleCheck size={12} aria-hidden />
      </span>
    );
  if (kind === 'loss')
    return (
      <span className="pk-mark" data-state="short">
        <IconAlertTriangle size={12} aria-hidden />
      </span>
    );
  return null;
}

/** Where the marks stand on a track of the width measured, and which of the three drawings it takes. */
type TrackLayout = { width: number; mode: TrackMode; stops: PlacedStop[] };

/**
 * Where the marks stand on the track and which of the three drawings it takes, worked out from the track's width and
 * the measured widths of the numbers and the captions. The widths are measured once per set of marks, and again once
 * the page's fonts are in; the track's width is followed as it changes. Null before the track has a width (not laid
 * out yet, or out of view), when the numbers and captions are drawn in proportion.
 */
function useTrackLayout(
  track: RefObject<HTMLDivElement | null>,
  stops: TrackStop[],
  full: number,
): TrackLayout | null {
  const [layout, setLayout] = useState<TrackLayout | null>(null);
  const key = JSON.stringify([full, stops.map((s) => [s.quantity, String(s.quantity), captionOf(s)])]);
  useLayoutEffect(() => {
    const el = track.current;
    if (!el) return;
    let alive = true;
    let widths: { numbers: number[]; captions: (number | null)[] } | null = null;
    const measure = () => {
      const ctx = document.createElement('canvas').getContext('2d');
      if (!ctx) return null;
      const family = getComputedStyle(el).fontFamily;
      const coarse = typeof matchMedia === 'function' && matchMedia('(pointer: coarse)').matches;
      ctx.font = `600 12px ${family}`;
      const numbers = stops.map((s) =>
        Math.max(
          Math.ceil(ctx.measureText(count(s.quantity)).width) + NUMBER_EDGES,
          coarse ? NUMBER_LEAST_COARSE : NUMBER_LEAST,
        ),
      );
      ctx.font = `400 12px ${family}`;
      const captions = stops.map((s) => {
        const words = captionOf(s);
        if (words === null) return null;
        return Math.ceil(ctx.measureText(words).width) + (captionMark(s) ? CAPTION_MARK : 0) + CAPTION_SLACK;
      });
      return { numbers, captions };
    };
    const place = () => {
      if (!alive) return;
      const width = el.clientWidth;
      if (width <= 0) return setLayout(null);
      widths ??= measure();
      if (!widths) return setLayout(null);
      setLayout({
        width,
        ...placeTrack({
          stops,
          full,
          width,
          thumb: PACKS_THUMB,
          numberWidths: widths.numbers,
          captionWidths: widths.captions,
          gap: CAPTION_GAP,
        }),
      });
    };
    place();
    void document.fonts?.ready.then(() => {
      widths = null;
      place();
    });
    const observer = typeof ResizeObserver === 'function' ? new ResizeObserver(place) : null;
    observer?.observe(el);
    return () => {
      alive = false;
      observer?.disconnect();
    };
    // The key holds everything the measuring reads from the marks.
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [key, track]);
  return layout;
}

/**
 * The room the magnified few take (packs.css): their name, two numbers, a cell each with a pixel between them, and the
 * gaps between the four; and the room kept clear either side of them in the numbers' row.
 */
const INSET_NAME_WIDTH = 64;
const INSET_LABEL = 24;
const INSET_CELL = 12;
const INSET_GAPS = 3 * 4;
const INSET_CLEAR = 12;
const insetWidth = (cells: number) =>
  INSET_NAME_WIDTH + 2 * INSET_LABEL + cells * (INSET_CELL + 1) - 1 + INSET_GAPS;

/**
 * The slider drawn as a track: a thin stem behind it at each marked quantity, the marks' numbers over it as buttons, each
 * standing over its stem, and each mark's caption under it. Where the captions do not fit side by side (a phone) they
 * fold into a legend under the track; where even the numbers would overlap, the marks are the worded buttons under the
 * track, as one row. Only one of the three is in the page. The number box stands at the slider's right, or under it on
 * a narrow screen.
 */
function PacksTrack({
  stops,
  full,
  quantity,
  shipment,
  onStop,
  lossRef,
  box,
  strip,
  children,
}: {
  stops: TrackStop[];
  full: number;
  quantity: number;
  shipment: string;
  onStop: (quantity: number) => void;
  lossRef: RefObject<HTMLButtonElement | null>;
  box: ReactNode;
  strip: { strip: Strip; words: string } | null;
  children: ReactNode;
}) {
  const track = useRef<HTMLDivElement>(null);
  const layout = useTrackLayout(track, stops, full);
  const mode: TrackMode = layout?.mode ?? 'positioned';
  // In proportion, before the track has a width: the same formula, in the track's own percentage.
  const along = (q: number, shift = 0) =>
    layout
      ? `${centreOf(q, full, layout.width, PACKS_THUMB) + shift}px`
      : `calc(${PACKS_THUMB / 2 + shift}px + ${full > 0 ? q / full : 0} * (100% - ${PACKS_THUMB}px))`;
  const placed = (i: number) => layout?.stops[i];
  // One stem per mark, two marks closer than STEM_MERGE sharing one between them.
  const stems: { quantities: number[]; left: string }[] = [];
  stops.forEach((s, i) => {
    const prev = stems[stems.length - 1];
    const here = placed(i);
    const before = i > 0 ? placed(i - 1) : undefined;
    if (prev && here && before && here.centre - before.centre < STEM_MERGE) {
      prev.quantities.push(s.quantity);
      prev.left = `${(here.centre + before.centre) / 2}px`;
    } else stems.push({ quantities: [s.quantity], left: along(s.quantity) });
  });
  // The magnified few: in the numbers' row just after the first loss's number where they fit before the next number,
  // else in a row of their own at the track's right end, where the track is wide enough for them at all.
  const cells = strip?.strip.inset ?? null;
  const lossAt = stops.findIndex((s) => s.kinds.includes('loss'));
  let insetLeft: string | null = null;
  let insetRow = false;
  if (cells && mode !== 'buttons' && lossAt >= 0) {
    const loss = placed(lossAt);
    if (!layout || !loss) insetLeft = along(stops[lossAt]!.quantity, INSET_CLEAR + 24);
    else {
      const left = loss.numberLeft + loss.numberWidth + INSET_CLEAR;
      const next = Math.min(
        layout.width,
        ...layout.stops.filter((s) => s.numberLeft > loss.numberLeft).map((s) => s.numberLeft),
      );
      if (next - INSET_CLEAR - left >= insetWidth(cells.length)) insetLeft = `${left}px`;
      else insetRow = insetWidth(cells.length) <= layout.width;
    }
  } else if (cells) insetRow = layout === null || insetWidth(cells.length) <= layout.width;
  const magnified = (left: string | null) =>
    cells ? <MagnifiedFew cells={cells} quantity={quantity} left={left} onPick={onStop} /> : null;
  const pressedProps = (s: TrackStop) => ({
    'aria-pressed': s.quantity === quantity,
    onClick: () => onStop(s.quantity),
    'data-testid': `packs-stop-${stopKind(s)}`,
    'data-quantity': s.quantity,
    'data-mark': true,
  });
  const name = (s: TrackStop) => R.stopName(s.quantity, s.kinds, shipment, s);
  return (
    <>
      <div
        className="pk-control"
        data-mode={mode}
        data-strip={strip ? true : undefined}
        data-inset-row={insetRow || undefined}
      >
        <div className="pk-track" ref={track} data-mode={mode} data-testid="packs-track">
          {mode !== 'buttons' ? (
            <div role="group" aria-label={P.PACKS_STOPS_NAME} className="sh-packs-stops pk-numbers">
              {stops.map((s, i) => {
                const at = placed(i);
                return (
                  <Button
                    key={s.quantity}
                    size="compact-xs"
                    variant={s.quantity === quantity ? 'light' : 'default'}
                    className="pk-num"
                    style={
                      at
                        ? { left: `${at.numberLeft}px`, width: `${at.numberWidth}px` }
                        : { left: along(s.quantity), transform: 'translateX(-50%)' }
                    }
                    aria-label={name(s)}
                    ref={s.kinds.includes('loss') ? lossRef : undefined}
                    {...pressedProps(s)}
                  >
                    {count(s.quantity)}
                  </Button>
                );
              })}
              {insetLeft !== null ? magnified(insetLeft) : null}
            </div>
          ) : null}
          {insetRow ? magnified(null) : null}
          {strip ? (
            <CostStrip
              strip={strip.strip}
              words={strip.words}
              full={full}
              quantity={quantity}
              along={along}
              onPick={onStop}
            />
          ) : null}
          <div className="pk-groove">
            <div className="pk-stems" aria-hidden>
              {stems.map((st) => (
                <span
                  key={st.quantities.join(' ')}
                  className="pk-stem"
                  style={{ left: st.left }}
                  data-quantities={st.quantities.join(' ')}
                />
              ))}
            </div>
            {children}
          </div>
          {mode === 'positioned' ? (
            <div className="pk-captions" aria-hidden data-testid="packs-captions">
              {stops.map((s, i) => {
                const words = captionOf(s);
                if (words === null) return null;
                const at = placed(i);
                const kind = captionKind(s);
                const style: CSSProperties = at
                  ? { left: `${at.captionLeft}px` }
                  : kind === 'whole'
                    ? { right: 0 }
                    : kind === 'loss'
                      ? { left: along(s.quantity, 2) }
                      : { left: 0 };
                return (
                  <span key={s.quantity} className="pk-caption" style={style} data-quantity={s.quantity}>
                    {captionMark(s)}
                    {words}
                  </span>
                );
              })}
            </div>
          ) : null}
          {strip ? (
            // What the strip's bars count, under the track for a sighted reader; a reader of words hears the strip's
            // own sentence instead.
            <div className="pk-strip-key" aria-hidden data-testid="packs-strip-key">
              {R.STRIP_KEY}
            </div>
          ) : null}
        </div>
        {box}
      </div>
      {mode === 'legend' ? (
        <ul className="pk-legend" aria-hidden data-testid="packs-legend">
          {stops.map((s) => {
            const words = captionOf(s);
            return words === null ? null : (
              <li key={s.quantity} data-quantity={s.quantity}>
                {captionMark(s)}
                {R.legendLine(s.quantity, words)}
              </li>
            );
          })}
        </ul>
      ) : null}
      {mode === 'buttons' ? (
        <Group gap={6} wrap="wrap" role="group" aria-label={P.PACKS_STOPS_NAME} className="sh-packs-stops">
          {stops.map((s) => (
            <Button
              key={s.quantity}
              size="compact-xs"
              variant={s.quantity === quantity ? 'light' : 'default'}
              ref={s.kinds.includes('loss') ? lossRef : undefined}
              {...pressedProps(s)}
            >
              {name(s)}
            </Button>
          ))}
        </Group>
      ) : null}
    </>
  );
}

/** The strip's height, in the units its bars are drawn in, and the least height of a bar (one ready order short). */
const STRIP_UNITS = 10;
const STRIP_LEAST = 3;
/**
 * The few quantities around the first loss, which are a pack or two wide on the track, magnified: a cell each, filled
 * where some ready orders are short and empty where none are (never the colour alone), between the first and the last of
 * them, under the name that says they are a magnified view. They stand clear of the track: in the numbers' row just
 * after the first loss's number where there is room, or in a row of their own at the track's right end where there is
 * not (a phone). A press on a cell or on either number moves the control there.
 */
function MagnifiedFew({
  cells,
  quantity,
  left,
  onPick,
}: {
  cells: InsetCell[];
  quantity: number;
  left: string | null;
  onPick: (quantity: number) => void;
}) {
  const pick = (event: MouseEvent<HTMLDivElement>) => {
    const cell = (event.target as Element).closest?.<HTMLElement>('[data-cell]');
    if (cell?.dataset.cell !== undefined) onPick(Number(cell.dataset.cell));
  };
  return (
    // A press moves the control as a press on the slider does; keys move it through the slider itself.
    <div
      className="pk-inset"
      data-at={left === null ? 'row' : 'numbers'}
      style={left === null ? undefined : { left }}
      onClick={pick}
      aria-hidden
      data-testid="packs-inset"
    >
      <span className="pk-inset-name">{R.INSET_NAME}</span>
      <span className="pk-inset-label" data-cell={cells[0]!.quantity}>
        {count(cells[0]!.quantity)}
      </span>
      <span className="pk-inset-cells">
        {cells.map((c) => (
          <span
            key={c.quantity}
            className="pk-inset-cell"
            data-cell={c.quantity}
            data-short={c.lost > 0 || undefined}
            data-here={c.quantity === quantity || undefined}
          />
        ))}
      </span>
      <span className="pk-inset-label" data-cell={cells[cells.length - 1]!.quantity}>
        {count(cells[cells.length - 1]!.quantity)}
      </span>
    </div>
  );
}

/**
 * Directly over the slider's groove, for every quantity of the shipment from none to all, how many orders that are ready
 * now become short: a bar over each run of quantities that makes some short, as tall as the count against the most, and
 * nothing where none are. A marker follows the slider, and a press anywhere on the strip moves the slider to the quantity
 * under it. A reader of words hears the strip as one sentence; the drawing and the marker are hidden from them, as the
 * slider and its marks already move the control.
 */
function CostStrip({
  strip,
  words,
  full,
  quantity,
  along,
  onPick,
}: {
  strip: Strip;
  words: string;
  full: number;
  quantity: number;
  along: (q: number, shift?: number) => string;
  onPick: (quantity: number) => void;
}) {
  const height = (lost: number) =>
    strip.most <= 1
      ? STRIP_UNITS
      : STRIP_LEAST + ((STRIP_UNITS - STRIP_LEAST) * (lost - 1)) / (strip.most - 1);
  const pick = (event: MouseEvent<HTMLDivElement>) => {
    const r = event.currentTarget.getBoundingClientRect();
    onPick(quantityAt(event.clientX - r.left, r.width, PACKS_THUMB, full));
  };
  return (
    // A press moves the control as a press on the slider under it does; keys move it through the slider itself.
    <div className="pk-strip" onClick={pick} data-testid="packs-strip">
      <VisuallyHidden data-testid="packs-strip-words">{words}</VisuallyHidden>
      <svg
        className="pk-strip-bars"
        aria-hidden
        viewBox={`0 0 ${full} ${STRIP_UNITS}`}
        preserveAspectRatio="none"
        focusable="false"
        data-testid="packs-strip-bars"
      >
        <line
          className="pk-strip-base"
          x1={0}
          x2={full}
          y1={STRIP_UNITS - 0.5}
          y2={STRIP_UNITS - 0.5}
          vectorEffect="non-scaling-stroke"
        />
        {strip.bars.map((b) => {
          const x = Math.max(b.from - 0.5, 0);
          const h = height(b.lost);
          return (
            <rect
              key={b.from}
              className="pk-strip-bar"
              x={x}
              width={Math.min(b.to + 0.5, full) - x}
              y={STRIP_UNITS - h}
              height={h}
              data-from={b.from}
              data-to={b.to}
              data-lost={b.lost}
            />
          );
        })}
      </svg>
      <span
        className="pk-strip-marker"
        style={{ left: along(quantity) }}
        aria-hidden
        data-testid="packs-strip-marker"
      />
    </div>
  );
}

/** The quantity of a mark on the track, for an element that is one; null for anything else. */
function markOf(el: EventTarget | null): number | null {
  if (!(el instanceof HTMLButtonElement)) return null;
  const q = el.dataset.quantity;
  return q !== undefined && el.dataset.mark === 'true' ? Number(q) : null;
}

/**
 * "How many packs are enough?", of the shipment picked above, named under the heading: one control that moves the packs
 * received from none to all of them. It opens with the sentence that answers its heading (the fewest that free the
 * orders due now, and the last quantity before the first ready order becomes short), then the fewest that free the order
 * marked on the board and why that is more than it is short by, ending on the button that goes there, and the control
 * on the last quantity before the first loss (else on that fewest). The slider is drawn as a track with its marked
 * quantities over it, each a button named for what it is, directly above the three figures (gained, lost as a count, and
 * net) and the orders made short, which follow the control. A mark goes to its quantity with one
 * press, and once the control rests on one, a sentence says what that quantity frees and costs. A line above the track
 * says what the reader can do with it, and while a mark has the focus, what Enter gives there; under the pair of
 * quantities a sentence says how the losses run. The bar of gains and losses is the picture's, for the whole shipment,
 * so the view never shows two bars for one shipment. Exploring it records nothing; what every figure assumes and the
 * shipments weighed alone are behind "How this is counted".
 */
export function PacksControl({ detail, ship }: { detail: ShortageDetail; ship: InboundView }) {
  const headingId = useId();
  const noteId = useId();
  const countedId = useId();
  const [counted, setCounted] = useState(false);
  // The quantity of the mark that has the focus, if one has it: Enter there goes to it.
  const [focusedMark, setFocusedMark] = useState<number | null>(null);
  const info = useWorkspaceInfo();
  // The order marked on the board; asked for once the workspace has said which it is (none on some workspaces).
  const orderId = info.data ? (info.data.startOrderId ?? null) : null;
  const { episodeId } = detail.shortage;
  const { planId } = detail.context;
  const query = usePacks(episodeId, planId, ship.shipmentId, orderId, !!info.data);
  const answer = query.data;
  // The heading takes the focus when the link under the tiles is pressed, brought into view under the page's header.
  const headingRef = useRef<HTMLHeadingElement>(null);
  const focusHeading = useCallback(() => {
    const h = headingRef.current;
    if (!h) return;
    h.scrollIntoView?.({ block: 'start' });
    h.focus({ preventScroll: true });
  }, []);
  // "Compare 119 and 120 packs": the control comes to the last quantity before the first loss, if it was moved, its
  // heading under the page's header, and the stop at the first loss takes the focus, so one Enter shows it.
  const [chosen, setChosen] = useState<number | null>(null);
  const answerRef = useRef(answer);
  useLayoutEffect(() => {
    answerRef.current = answer;
  }, [answer]);
  const lossRef = useRef<HTMLButtonElement>(null);
  const compare = useCallback(() => {
    const a = answerRef.current;
    if (!a || a.packs.firstLoss === null) return focusHeading();
    setChosen(a.packs.firstLoss - 1);
    headingRef.current?.scrollIntoView?.({ block: 'start' });
    (lossRef.current ?? headingRef.current)?.focus({ preventScroll: true });
  }, [focusHeading]);
  // Which shipment it shows and what it asked with, for the link under the tiles, said before the page is painted so
  // that the link's line stands from the first paint.
  const asked = !!info.data;
  const { shipmentId } = ship;
  useLayoutEffect(
    () => publishPacksShown({ episodeId, planId, shipmentId, orderId, asked, focus: focusHeading, compare }),
    [episodeId, planId, shipmentId, orderId, asked, focusHeading, compare],
  );
  // Where the answer names no order to free (once a receipt has freed the order marked on the board), the marked order
  // is read from its own evidence, so that an order of the same store made short is still said to be another one.
  const nameless = !!answer && !(answer.order?.fewest != null && answer.order.customerName);
  const marked = useOrderEvidence(nameless ? orderId : null).data?.order;
  const range = useRef<HTMLInputElement>(null);
  const figuresRef = useRef<HTMLDListElement>(null);
  // While the control is moved by keys, its figures stay in view: when it takes the focus the browser scrolls only far
  // enough to show the slider, so the figures under it are brought up too, as little as that needs.
  const keepFiguresInView = () => {
    const show = () => figuresRef.current?.scrollIntoView?.({ block: 'nearest' });
    if (typeof requestAnimationFrame === 'function') requestAnimationFrame(show);
    else show();
  };
  const opening = answer ? openingQuantity(answer) : null;
  const quantity = chosen ?? opening ?? 0;
  const steps = answer?.packs.steps ?? [];
  const step = stepAt(steps, quantity);
  // The orders made short are asked for where the figures say there are some, once the control rests there; the
  // quantity the control opened on came with its own.
  const settled = useSettled(quantity, PACKS_SETTLE_MS);
  const openAt = answer?.at ?? null;
  const needsRows =
    !!answer && settled === quantity && (step?.ordersLost ?? 0) > 0 && openAt?.quantity !== quantity;
  const atQuery = usePacksAt(episodeId, planId, ship.shipmentId, needsRows ? quantity : null);
  const at = openAt?.quantity === quantity ? openAt : (atQuery.data ?? null);

  const partName = detail.shortage.partName;
  const fullQuantity =
    answer?.packs.fullQuantity ??
    ship.lines.filter((l) => l.partId === detail.shortage.partId).reduce((n, l) => n + l.quantity, 0);

  const move = (n: number) => setChosen(Math.min(Math.max(Math.round(n), 0), fullQuantity));
  // The control's keys, the same in every browser: one pack with an arrow, ten with Page Up and Page Down, none or all
  // of them with Home and End.
  const KEYS: Record<string, (n: number) => number> = {
    ArrowRight: (n) => n + 1,
    ArrowUp: (n) => n + 1,
    ArrowLeft: (n) => n - 1,
    ArrowDown: (n) => n - 1,
    PageUp: (n) => n + PACKS_PAGE_STEP,
    PageDown: (n) => n - PACKS_PAGE_STEP,
    Home: () => 0,
    End: () => fullQuantity,
  };
  const onKeyDown = (event: KeyboardEvent<HTMLInputElement>) => {
    const to = KEYS[event.key];
    if (!to || event.altKey || event.ctrlKey || event.metaKey) return;
    event.preventDefault();
    move(to(quantity));
    keepFiguresInView();
  };

  const heading = (
    <Text
      component="h4"
      fw={700}
      id={headingId}
      ref={headingRef}
      tabIndex={-1}
      className="sh-packs-heading pk-heading"
      data-testid="packs-heading"
    >
      {P.PACKS_HEADING}
      <Text component="span" display="block" size="sm" fw={400} data-testid="packs-shipment">
        {P.packsHeadingOf(fullQuantity, partName, ship.supplierName, ship.pastCommitted)}
      </Text>
    </Text>
  );
  if (!answer) {
    return (
      <Box className="sh-packs" role="group" aria-labelledby={headingId} data-testid="packs">
        {heading}
        {query.isError ? (
          <Group gap={8} data-testid="packs-not-read">
            <Text size="sm">{P.PACKS_NOT_READ}</Text>
            <Button size="compact-xs" variant="default" onClick={() => void query.refetch()}>
              {W.TRY_AGAIN}
            </Button>
          </Group>
        ) : (
          <Group gap={6} role="status" data-testid="packs-working">
            <Loader size={14} aria-hidden />
            <Text size="sm">{P.packsWorking(fullQuantity, partName)}</Text>
          </Group>
        )}
      </Box>
    );
  }

  const { packs, order } = answer;
  const gained = step?.ordersGained ?? 0;
  const lost = step?.ordersLost ?? 0;
  const named =
    order && order.fewest !== null && order.customerName && order.position !== null ? order : null;
  const due = dueNowFreed(packs.steps);
  const blocked = detail.shortage.figures.blockedOrders;
  const blockedDueNow = blocked.overdue + blocked.today;
  // The quantities marked on the track, from the answer only.
  const stops = trackStops(answer, blockedDueNow);
  // The strip over the slider: what every quantity costs in ready orders, from the answer's runs only.
  const stripShape = packsStrip(packs);
  const strip =
    stripShape && packs.firstLoss !== null
      ? {
          strip: stripShape,
          words: R.stripWords({
            firstLoss: packs.firstLoss,
            every: packs.lossAtEveryQuantityFrom,
            runs: lossRuns(packs),
            full: packs.fullQuantity,
            lostAtFull: stepAt(packs.steps, packs.fullQuantity)?.ordersLost ?? 0,
            partName,
          }),
        }
      : null;
  const ahead = named
    ? aheadOfNamed(answer, Object.values(detail.evidence.blockedOrdersByGroup).flat(), detail.shortage.partId)
    : null;
  // Each mark names the shipment it is a quantity of ("the late 440"), so none reads as advice about another one.
  const shipment = R.controlShipment(detail, ship);
  // The fewest that free the order marked on the board is not on the track: it is one order's fact, said by the
  // sentence above it, which ends on the button that goes there.
  const fewest = named && named.fewest! < packs.fullQuantity ? named.fewest! : null;
  // The quantity Enter goes to from the mark that has the focus, where that is not the quantity the control is on.
  const enterGives = focusedMark !== null && focusedMark !== quantity ? focusedMark : null;
  // What the quantity the control is on is, for a reader of words, where it is a mark or the order's fewest.
  const stopHere = stops.find((s) => s.quantity === quantity);
  const phrase = stopHere
    ? R.stopPhrase(stopHere.kinds, shipment, stopHere)
    : fewest !== null && quantity === fewest
      ? R.fewestPhrase(named!.customerName!)
      : null;
  // The sentence at a mark (or at the order's fewest) shows only once the control rests there, never while it moves.
  const resting =
    settled === quantity && (stopHere !== undefined || (fewest !== null && quantity === fewest));
  // At the last quantity before the first loss and at the first loss: the point of the pair, where both make the same
  // net and different orders ready, worked out from the answer's figures at the two.
  const first = packs.firstLoss;
  const pairBefore = first !== null && first >= 1 ? stepAt(steps, first - 1) : null;
  const pairAfter = first !== null ? stepAt(steps, first) : null;
  const point =
    first !== null && (quantity === first - 1 || quantity === first) && pairBefore && pairAfter
      ? R.pairPoint({ safe: first - 1, first, before: pairBefore, after: pairAfter, partName })
      : null;
  // The order the control names, as the rows of orders made short and the pair under the figures need it.
  const lostNamed: Named | null = named
    ? {
        orderId: named.orderId,
        customerName: named.customerName!,
        position: named.position!,
        readyFrom: named.readyFrom,
      }
    : marked
      ? {
          orderId: marked.orderId,
          customerName: marked.customerName,
          position: marked.position,
          readyFrom: null,
        }
      : null;
  return (
    <Box
      className="sh-packs"
      role="group"
      aria-labelledby={headingId}
      data-testid="packs"
      data-quantity={quantity}
      onFocus={(e: FocusEvent<HTMLDivElement>) => setFocusedMark(markOf(e.target))}
      onBlur={(e: FocusEvent<HTMLDivElement>) => setFocusedMark(markOf(e.relatedTarget))}
    >
      {heading}
      <Text fw={600} data-testid="packs-opening">
        {freesAny(packs.steps)
          ? P.packsOpening({
              dueNow: due ? { ...due, blocked: blockedDueNow } : null,
              shortDueNow: blockedDueNow,
              firstLoss: packs.firstLoss,
              full: packs.fullQuantity,
              partName,
            })
          : P.packsFreeNothing(packs.fullQuantity, partName)}
      </Text>
      {named ? (
        <Text size="sm">
          <span data-testid="packs-fewest">
            {P.packsFewest(named.fewest!, partName, named.customerName!, named.position!)}
            {ahead ? (
              <>
                {' '}
                <span data-testid="packs-ahead">{P.packsAhead({ ...ahead, partName })}</span>
              </>
            ) : null}
          </span>
          {fewest !== null ? (
            <>
              {' '}
              <Anchor
                component="button"
                type="button"
                size="sm"
                className="sh-inline-button pk-go"
                onClick={() => setChosen(fewest)}
                data-testid="packs-stop-fewest"
              >
                {R.goTo(fewest, partName)}
              </Anchor>
            </>
          ) : null}
        </Text>
      ) : null}
      {/* What the reader can do with the control; while a mark has the focus, what Enter gives there. The second
          sentence keeps its place when it is not said, so that the track never moves under a press that focuses a
          mark. */}
      <Text size="sm" mt={4} data-testid="packs-how">
        {P.PACKS_HOW}{' '}
        <span
          className="pk-enter"
          data-testid="packs-how-enter"
          data-shown={enterGives !== null}
          aria-hidden={enterGives === null}
        >
          {P.packsEnterGives(enterGives ?? packs.fullQuantity)}
        </span>
      </Text>
      <PacksTrack
        stops={stops}
        full={packs.fullQuantity}
        quantity={quantity}
        shipment={shipment}
        onStop={(q) => move(q)}
        lossRef={lossRef}
        strip={strip}
        box={
          <Group gap={4} wrap="nowrap" className="pk-box">
            <ActionIcon
              variant="default"
              size={30}
              aria-label={P.packsFewer(partName)}
              onClick={() => move(quantity - 1)}
              data-testid="packs-fewer"
            >
              <span aria-hidden>{'\u2212'}</span>
            </ActionIcon>
            <NumberInput
              size="xs"
              w={64}
              value={quantity}
              min={0}
              max={packs.fullQuantity}
              step={1}
              allowDecimal={false}
              allowNegative={false}
              clampBehavior="strict"
              hideControls
              onChange={(v) => {
                if (typeof v === 'number') move(v);
              }}
              aria-label={P.packsBoxName(packs.fullQuantity, partName)}
              classNames={{ input: 'pk-box-input' }}
              onFocus={keepFiguresInView}
              data-testid="packs-box"
            />
            <ActionIcon
              variant="default"
              size={30}
              aria-label={P.packsMore(partName)}
              onClick={() => move(quantity + 1)}
              data-testid="packs-more"
            >
              <span aria-hidden>+</span>
            </ActionIcon>
            <Text size="sm" fw={600} className="pk-of" data-testid="packs-value">
              {P.packsOfFull(packs.fullQuantity, partName)}
            </Text>
          </Group>
        }
      >
        <input
          ref={range}
          type="range"
          className="pk-range"
          style={
            {
              '--pk-fill': `${packs.fullQuantity > 0 ? (quantity / packs.fullQuantity) * 100 : 0}%`,
            } as CSSProperties
          }
          min={0}
          max={packs.fullQuantity}
          step={1}
          value={quantity}
          onChange={(e) => move(Number(e.currentTarget.value))}
          onKeyDown={onKeyDown}
          onFocus={keepFiguresInView}
          aria-label={P.packsControlName(partName, ship.supplierName)}
          aria-valuetext={
            step ? R.valueTextAt(P.packsValueText(quantity, partName, step), phrase) : undefined
          }
          aria-describedby={noteId}
          data-testid="packs-range"
        />
      </PacksTrack>
      {step ? (
        <dl
          ref={figuresRef}
          className="sh-packs-figures pk-figures"
          aria-label={P.packsAt(quantity, partName)}
          data-testid="packs-figures"
        >
          <div className="sh-packs-figure" data-state={gained > 0 ? 'ready' : undefined}>
            <dt>{P.PACKS_GAINED}</dt>
            <dd>
              <span className="sh-packs-num">{P.packsFigure(gained)}</span>
              <span className="sh-packs-baskets">
                {P.packsBaskets(step.basketsGained)}
                {step.gainedDueNow > 0 ? ` · ${P.packsDueNow(step.gainedDueNow)}` : null}
              </span>
            </dd>
          </div>
          <div className="sh-packs-figure" data-state={lost > 0 ? 'short' : undefined}>
            <dt>{P.PACKS_LOST}</dt>
            <dd>
              <span className="sh-packs-num">{R.lostFigure(lost)}</span>
              <span className="sh-packs-baskets">{R.lostBaskets(step.basketsLost)}</span>
            </dd>
          </div>
          <div className="sh-packs-figure">
            <dt>{P.PACKS_NET}</dt>
            <dd>
              <span className="sh-packs-num">{P.packsFigure(step.netOrders)}</span>
              <span className="sh-packs-baskets">{P.packsBaskets(step.netBaskets)}</span>
            </dd>
          </div>
        </dl>
      ) : null}
      <PairTable
        answer={answer}
        episodeId={episodeId}
        planId={planId}
        shipmentId={ship.shipmentId}
        shipment={shipment}
        partName={partName}
        lost={lost}
        named={lostNamed}
      />
      {/* Where the losses start, the quantities above that cost nothing again and where they never stop, in plain
          sight beside the pair it follows, so that a reader who steps past the first loss is not surprised. */}
      <Text size="sm" mt={6} data-testid="packs-losses">
        {P.packsLosses({
          firstLoss: packs.firstLoss,
          every: packs.lossAtEveryQuantityFrom,
          steps: packs.steps,
          full: packs.fullQuantity,
          partName,
        })}
      </Text>
      {/* One sentence at a time under the pair: at the last quantity before the first loss and at the first loss, where
          the point of the pair is said, it takes the place of the sentence at the stop, which says the same in other
          words. */}
      {resting && step && !point ? (
        <Text size="sm" fw={600} mt={6} data-testid="packs-said">
          {P.packsSaid(quantity, partName, step, {
            whole: !!stopHere?.kinds.includes('whole'),
            next: stepAt(steps, quantity + 1),
          })}
        </Text>
      ) : null}
      {resting && step && point ? (
        <Text size="sm" mt={6} data-testid="packs-point">
          {point}
        </Text>
      ) : null}
      {lost > 0 ? (
        <LostRows
          at={at}
          quantity={quantity}
          partName={partName}
          named={lostNamed}
          loading={!at && (settled !== quantity || atQuery.isFetching || atQuery.isPending)}
          failed={atQuery.isError}
          onRetry={() => void atQuery.refetch()}
        />
      ) : null}
      <Group gap={6} mt={6} wrap="wrap" align="baseline">
        <Text size="xs" c="dimmed" id={noteId} data-testid="packs-note">
          {R.PACKS_EXPLORING}
        </Text>
        <Anchor
          component="button"
          type="button"
          size="xs"
          className="sh-inline-button"
          aria-expanded={counted}
          aria-controls={countedId}
          onClick={() => setCounted((c) => !c)}
          data-testid="packs-counted"
        >
          {P.PACKS_COUNTED}
        </Anchor>
      </Group>
      <Box id={countedId} hidden={!counted} data-testid="packs-counted-text">
        {counted ? (
          <>
            <Text size="xs" c="dimmed" mt={2} data-testid="packs-basis">
              {P.packsBasis(partName, packs.otherLines.length > 0)}
            </Text>
            {packs.eachAlone.shipments > 1 ? (
              <Text size="xs" c="dimmed" mt={2} data-testid="packs-counted-once">
                {P.packsCountedOnce(
                  packs.eachAlone.shipments,
                  partName,
                  packs.eachAlone.ordersGained,
                  packs.eachAlone.ordersLost,
                )}
              </Text>
            ) : null}
          </>
        ) : null}
      </Box>
    </Box>
  );
}
