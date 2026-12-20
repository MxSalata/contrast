// The track of "How many packs are enough?": which quantities are marked on it, and where each mark, its number and its
// caption stand over the slider, worked out from the answer and from measured widths only, so that a test can hold the
// places without a browser. The browser's own slider is held to the same places by the route test, never by this
// formula alone.
import type { PacksStep, ShortagePacks } from '@/api/types';
import { dueNowFreed } from './packs';

/**
 * What a marked quantity is: the fewest that free the most orders due now any quantity frees (`due`), the last before
 * the first ready order becomes short (`safe`), the first that makes one short (`loss`), and the whole shipment.
 */
export type TrackKind = 'due' | 'safe' | 'loss' | 'whole';

/**
 * One mark on the track: its quantity and every kind that lands on it, the first being the one its button is known by.
 * `freed` and `shortDueNow` say how many orders due now the `due` quantity makes ready, of how many short of the
 * ingredient; `lost` how many ready orders the `loss` quantity makes short.
 */
export type TrackStop = {
  quantity: number;
  kinds: TrackKind[];
  freed?: number;
  shortDueNow?: number;
  lost?: number;
};

/** The order in which kinds that land on one quantity are named: the button keeps the test id of the first. */
const BUTTON_ORDER: TrackKind[] = ['loss', 'safe', 'whole', 'due'];
/** The kinds that have a caption, in the order one is chosen where two land on one quantity. */
const CAPTION_ORDER: TrackKind[] = ['loss', 'due', 'whole'];

/** The kind a stop's button is known by. */
export const stopKind = (s: TrackStop): TrackKind => s.kinds[0]!;
/** The kind whose caption a stop shows, or null where it has none (the last quantity before a loss alone). */
export const captionKind = (s: TrackStop): TrackKind | null =>
  CAPTION_ORDER.find((k) => s.kinds.includes(k)) ?? null;

type PacksOfAnswer = {
  packs: Pick<ShortagePacks['packs'], 'fullQuantity' | 'firstLoss'> & { steps: PacksStep[] };
};

/**
 * The marks of one shipment's answer, in order of quantity, where two kinds landing on one quantity make one mark:
 * the fewest that free the orders due now (where some quantity frees one), the last quantity before the first ready
 * order becomes short and the first that makes one short (where a quantity of at least one pack below the whole does),
 * and the whole shipment (where it has any units). `shortDueNow` is the count of orders due now short of the ingredient,
 * which the caption of the first mark is measured against.
 */
export function trackStops(answer: PacksOfAnswer, shortDueNow: number): TrackStop[] {
  const { fullQuantity: full, firstLoss: first, steps } = answer.packs;
  const found: { kind: TrackKind; quantity: number }[] = [];
  const due = dueNowFreed(steps);
  if (due && due.quantity >= 1 && due.quantity <= full) found.push({ kind: 'due', quantity: due.quantity });
  if (first !== null && first - 1 >= 1 && first - 1 < full) found.push({ kind: 'safe', quantity: first - 1 });
  if (first !== null && first >= 1 && first < full) found.push({ kind: 'loss', quantity: first });
  if (full > 0) found.push({ kind: 'whole', quantity: full });
  const byQuantity = new Map<number, TrackKind[]>();
  for (const f of found) byQuantity.set(f.quantity, [...(byQuantity.get(f.quantity) ?? []), f.kind]);
  return [...byQuantity.entries()]
    .sort(([a], [b]) => a - b)
    .map(([quantity, kinds]) => {
      const stop: TrackStop = {
        quantity,
        kinds: [...kinds].sort((a, b) => BUTTON_ORDER.indexOf(a) - BUTTON_ORDER.indexOf(b)),
      };
      if (kinds.includes('due') && due) {
        stop.freed = due.freed;
        stop.shortDueNow = shortDueNow;
      }
      if (kinds.includes('loss'))
        stop.lost = steps.find((s) => s.from <= quantity && quantity <= s.to)?.ordersLost ?? 0;
      return stop;
    });
}

/** The three ways the marks are drawn: numbers over the track with captions under it, numbers with a legend under it,
 * or, where even the numbers would overlap, the worded buttons under the track. Only one is ever in the page. */
export type TrackMode = 'positioned' | 'legend' | 'buttons';

/** Where one mark stands: the centre of its stem, and the left edge of its number and of its caption, in px. */
export type PlacedStop = TrackStop & {
  centre: number;
  numberLeft: number;
  numberWidth: number;
  captionLeft: number | null;
};

/**
 * The room between the numbers of the last quantity before a loss and of the first loss, either side of their mark: wide
 * enough that the two read as two buttons, never one.
 */
export const PAIR_GAP = 8;
/** The least room between any two numbers. */
export const NUMBER_GAP = 4;

/**
 * The centre of the thumb at quantity q, as the browser draws a range of the given width with a thumb of the given
 * size: half a thumb in from either end at none and at all, in proportion between.
 */
export const centreOf = (q: number, full: number, width: number, thumb: number): number =>
  thumb / 2 + (full > 0 ? (q / full) * (width - thumb) : 0);

const clamp = (left: number, w: number, width: number) => Math.min(Math.max(left, 0), Math.max(width - w, 0));

/**
 * Where the marks stand on a track `width` px wide whose thumb is `thumb` px, given each mark's measured number width and
 * caption width (null where it has no caption), and the least room between two captions (`gap`). Each number is centred
 * on its mark, except the last quantity before a loss and the first loss beside it, which stand either side of the
 * middle of their two marks, `PAIR_GAP` apart. A caption is centred under its mark, except the first loss's, which
 * starts just after its mark, and the whole shipment's, which ends under it. Every box is kept inside the track before
 * any two are compared. Where two numbers would come closer than `NUMBER_GAP`, or one is wider than the track, the
 * mode is `buttons`; else where two captions would come closer than `gap`, or one is wider than the track, `legend`;
 * else `positioned`.
 */
export function placeTrack(p: {
  stops: TrackStop[];
  full: number;
  width: number;
  thumb: number;
  numberWidths: number[];
  captionWidths: (number | null)[];
  gap: number;
}): { mode: TrackMode; stops: PlacedStop[] } {
  const { stops, full, width, thumb, numberWidths, captionWidths, gap } = p;
  const centres = stops.map((s) => centreOf(s.quantity, full, width, thumb));
  const lefts = stops.map((_, i) => centres[i]! - numberWidths[i]! / 2);
  stops.forEach((s, i) => {
    const next = stops[i + 1];
    if (s.kinds.includes('safe') && next?.kinds.includes('loss') && next.quantity === s.quantity + 1) {
      const middle = (centres[i]! + centres[i + 1]!) / 2;
      lefts[i] = middle - PAIR_GAP / 2 - numberWidths[i]!;
      lefts[i + 1] = middle + PAIR_GAP / 2;
    }
  });
  const placed: PlacedStop[] = stops.map((s, i) => {
    const w = numberWidths[i]!;
    const cw = captionWidths[i] ?? null;
    const kind = captionKind(s);
    let captionLeft: number | null = null;
    if (cw !== null && kind !== null) {
      const c = centres[i]!;
      const at = kind === 'loss' ? c + 2 : kind === 'whole' ? c + thumb / 2 - cw : c - cw / 2;
      captionLeft = clamp(at, cw, width);
    }
    return { ...s, centre: centres[i]!, numberLeft: clamp(lefts[i]!, w, width), numberWidth: w, captionLeft };
  });
  const apart = (boxes: { left: number; w: number }[], least: number) => {
    const sorted = [...boxes].sort((a, b) => a.left - b.left);
    if (sorted.some((b) => b.w > width + 0.01)) return false;
    return sorted.every(
      (b, i) => i === 0 || b.left - (sorted[i - 1]!.left + sorted[i - 1]!.w) >= least - 0.01,
    );
  };
  const numbers = placed.map((s) => ({ left: s.numberLeft, w: s.numberWidth }));
  if (width <= 0 || !apart(numbers, NUMBER_GAP)) return { mode: 'buttons', stops: placed };
  const captions = placed.flatMap((s, i) =>
    s.captionLeft === null ? [] : [{ left: s.captionLeft, w: captionWidths[i]! }],
  );
  return { mode: apart(captions, gap) ? 'positioned' : 'legend', stops: placed };
}
