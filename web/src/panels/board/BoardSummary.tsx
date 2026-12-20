// The board's summary: the one-line count of every open order, the plan it was read from, and one card per due group
// as the tabs split the orders. Every figure is the board's answer; nothing here is counted on the page.
import { Text, UnstyledButton } from '@mantine/core';
import { useId, useLayoutEffect, useRef, useState, type RefObject } from 'react';
import type { QueryKey } from '@tanstack/react-query';
import { useShortages } from '@/api/hooks';
import { addDays, clockTime, count, dayMonth, fullDateTime, zoneName } from '@/api/format';
import type { BoardResponse, BoardTab, OrderState } from '@/api/types';
import * as W from '@/api/words';
import { ReadAgain } from '@/panels/ReadAgain';
import { HiddenText, Hint } from '@/kit/components/Hint';
import { STATE_MEANING } from './markWords';
import { notReady, STATE_ICONS } from './rows';
import { figureSpans, headlineWords, stateWords } from './stateWords';
import { ALL_DATES, calculatedParts, DUE_GROUPS, openBaskets, planTitle } from './words';
import './dueNow.css';
import './firstScreen.css';

type Counts = { orders: number; baskets: number };
type StateCounts = Record<'ready' | 'short' | 'no_lasting_stock' | 'released', Counts> & Counts;

const STATE_ORDER = ['released', 'ready', 'short', 'no_lasting_stock'] as const;
const CAPTION_ORDER = ['released', 'short', 'no_lasting_stock'] as const;
/** After a release, the caption's states: those still open, in the order a reader works through them. */
const OPEN_ORDER = ['ready', 'short', 'no_lasting_stock'] as const;

/** "Plan <planId>, calculated <HH:MM> <zone>": the time is that of a figure calculated from this plan. */
export function planText(answer: BoardResponse, timeZone: string | undefined): string | null {
  return planTime(answer, timeZone)?.text ?? null;
}

/** The plan's line, its time and zone, and, for its title, the day of the same moment. */
function planTime(
  answer: BoardResponse,
  timeZone: string | undefined,
): { text: string; day: string; time: string; zone: string } | null {
  const planId = answer.context.planId;
  const figure = answer.figures.find((f) => f.planId === planId);
  if (!figure || !timeZone) return null;
  const at = figure.calculatedAt;
  const time = clockTime(at, timeZone);
  const zone = zoneName(at, timeZone);
  // The moment in full is "Fri 11 Dec 2026, 16:09 EST": its day is what stands before the comma.
  const day = fullDateTime(at, timeZone).split(', ')[0];
  return { text: W.planLine(planId, time, zone), day, time, zone };
}

/**
 * The caption's basket words: the longer ones ("120 open baskets"), unless they would make the caption a line taller than
 * the shorter ones would ("120 baskets"), so a due box never grows for the word. Measured on a hidden copy of the
 * caption, again whenever its width changes; where nothing is laid out, the longer ones.
 */
function useBasketWords(ref: RefObject<HTMLElement | null>, longer: string, shorter: string): string {
  const [taller, setTaller] = useState(false);
  useLayoutEffect(() => {
    const el = ref.current;
    if (!el || longer === shorter) {
      setTaller(false);
      return;
    }
    const check = () => {
      const width = el.getBoundingClientRect().width;
      if (width <= 0 || !el.parentElement) return setTaller(false);
      const heightWith = (words: string) => {
        const copy = el.cloneNode(true) as HTMLElement;
        copy.setAttribute('aria-hidden', 'true');
        copy.style.cssText = `position:absolute;visibility:hidden;left:0;top:0;width:${width}px;pointer-events:none`;
        const baskets = copy.querySelector('.board-card-baskets');
        if (baskets) baskets.textContent = words;
        el.parentElement!.appendChild(copy);
        const height = copy.getBoundingClientRect().height;
        copy.remove();
        return height;
      };
      setTaller(heightWith(longer) > heightWith(shorter) + 0.5);
    };
    check();
    if (typeof ResizeObserver !== 'function') return;
    const watch = new ResizeObserver(check);
    watch.observe(el);
    return () => watch.disconnect();
  }, [ref, longer, shorter]);
  return taller ? shorter : longer;
}

function DueCard({
  id,
  title,
  range,
  counts,
  pressed,
  onPress,
}: {
  id: BoardTab;
  title: string;
  range: string;
  counts: StateCounts;
  pressed: boolean;
  onPress?(tab: BoardTab): void;
}) {
  // The figure is what is ready out of what is still open to release, as the group's tab counts it; the bar under it
  // shows every state's share of the group's orders, and the caption names the other states and the open baskets.
  // Once some of the group's orders are released, the figure is the released orders and the caption says what is
  // still open, so a release never reads as "0 of 3 ready".
  const open = {
    orders: counts.orders - counts.released.orders,
    baskets: counts.baskets - counts.released.baskets,
  };
  const released = counts.released.orders > 0;
  const shares = STATE_ORDER.filter((s) => counts[s].orders > 0);
  const caption: { state: OrderState | null; words: string }[] = released
    ? open.orders === 0
      ? [{ state: null, words: W.CARD_NONE_LEFT }]
      : OPEN_ORDER.filter((s) => counts[s].orders > 0).map((s) => ({
          state: s,
          words: W.cardOpenStates[s](counts[s].orders),
        }))
    : CAPTION_ORDER.filter((s) => counts[s].orders > 0).map((s) => ({
        state: s,
        words: W.cardStates[s](counts[s].orders),
      }));
  // The open baskets close the caption while an order is open; with none open, the last state closes it, with no dot
  // after it.
  const baskets = open.orders > 0 || caption.length === 0;
  const states = useRef<HTMLSpanElement>(null);
  const basketWords = useBasketWords(states, openBaskets(open.baskets), W.cardBaskets(open.baskets));
  // The warning states the caption names explain themselves: each mark to a mouse resting on it (a tap presses the
  // box), and the box's description gives their sentences to the keyboard and a screen reader.
  const warnings = caption.flatMap((c) => (c.state && notReady(c.state) ? [STATE_MEANING[c.state]] : []));
  const describedBy = useId();
  const figure = released ? (
    <>
      {figureSpans(count(counts.released.orders), 'board-card-num')}{' '}
      <span className="board-card-state" data-state="released">
        {STATE_ICONS.released(14)}
        {W.CARD_RELEASED}
      </span>
    </>
  ) : open.orders === 0 ? (
    W.cardReady(0, 0)
  ) : (
    <>
      {/* "94 of 97": the orders ready as the box's figure, "of 97" in the regular weight after it. */}
      <span className="board-card-ratio">
        <span className="board-card-num">{count(counts.ready.orders)}</span>
        {' of '}
        <span className="board-card-num board-card-of">{count(open.orders)}</span>
      </span>{' '}
      <span className="board-card-state" data-state="ready">
        {STATE_ICONS.ready(14)}
        {W.CARD_READY}
      </span>
    </>
  );
  // A due box is the tab it looks like: pressing it shows its group's orders in the table, and it says whether it is
  // the group shown. Its words are spans, the only content a button may hold.
  return (
    <UnstyledButton
      className="board-card"
      data-testid={`due-card-${id}`}
      aria-pressed={pressed}
      aria-describedby={warnings.length ? describedBy : undefined}
      onClick={() => onPress?.(id)}
    >
      {warnings.length ? <HiddenText id={describedBy} text={warnings.join(' ')} /> : null}
      {/* On a phone the label is the tab's own short name, in capitals; wider, the group's full name and its dates. */}
      <span className="board-card-title board-card-title-short">
        {W.TAB_WORDS[id as keyof typeof W.TAB_WORDS]}
      </span>
      <span className="board-card-title board-card-title-long">
        {title} · {range}
      </span>
      <span
        className="board-card-figure"
        data-testid={`due-card-${id}-headline`}
        data-figure={released ? 'released' : 'ready'}
      >
        {figure}
      </span>
      <span className="board-card-bar" aria-hidden>
        {shares.map((s) => (
          <span key={s} className="board-card-share" data-state={s} style={{ flexGrow: counts[s].orders }} />
        ))}
      </span>
      <span className="board-card-states" ref={states}>
        {caption.map((c, i) => (
          <Hint
            key={c.state ?? 'none'}
            label={c.state && notReady(c.state) ? STATE_MEANING[c.state] : null}
            focusable={false}
            describes={false}
            touch={false}
            position="top-end"
            testId={`due-card-${id}-note-${c.state}`}
          >
            <span
              className={c.state ? 'board-card-state' : 'board-card-none'}
              data-state={c.state ?? undefined}
            >
              {c.state ? STATE_ICONS[c.state](14) : null}
              {figureSpans(c.words, 'board-card-count')}
              {i < caption.length - 1 || baskets ? <span className="board-card-dot"> · </span> : null}
            </span>
          </Hint>
        ))}
        {baskets ? <span className="board-card-baskets">{basketWords}</span> : null}
      </span>
    </UnstyledButton>
  );
}

/** "12 to 18 Dec", or "28 Dec to 3 Jan" across a month's end. */
function between(from: string, to: string): string {
  const sameMonth = from.slice(0, 7) === to.slice(0, 7);
  return W.dueRange.between(sameMonth ? String(Number(from.slice(8, 10))) : dayMonth(from), dayMonth(to));
}

/**
 * The page's headline: today's orders, ready and not, in one sentence. The board draws it as the first line of the
 * page's first card, or beside its own heading where it is shown without that card.
 */
export function DueNowLine({
  answer,
  planning = false,
  line,
  readKey,
  readAgainAlways = false,
}: {
  answer: BoardResponse;
  planning?: boolean;
  /** The held form to show while planning, when it is not the plain one (the read could not be made again). */
  line?: string | null;
  /** The read this line is drawn from, read again by "Read again" when it failed after the reader's own change. */
  readKey?: QueryKey;
  /** "Read again" whether or not an action of the reader's holds the read: the board's own read again failed. */
  readAgainAlways?: boolean;
}) {
  const d = answer.summary.dueNow;
  const later = useLaterShortages(answer.context.planId);
  // After the reader's own receipt or release, until the board is read again, its figures are those before it.
  if (planning)
    return (
      <>
        <Text data-testid="board-due-now" role="status" fw={700} className="board-due-now">
          {line ?? W.PLANNING_AGAIN}
        </Text>
        {readKey ? <ReadAgain readKey={readKey} testId="board-read-again" always={readAgainAlways} /> : null}
      </>
    );
  const figures = {
    ready: d.ready.orders,
    open: d.orders - d.released.orders,
    short: d.short.orders,
    noLastingStock: d.no_lasting_stock.orders,
    released: d.released.orders,
  };
  // With nothing due now blocked and shortages open only for later dates, the line says so calmly: no warning, and
  // what is left for later in the sentence's own weight, in place of "none short".
  const calm = later ? W.dueNowCalmLine({ ...figures, ...later }) : null;
  if (calm)
    return (
      <Text data-testid="board-due-now" data-calm fw={700} className="board-due-now">
        {headlineWords(calm.head, null)}{' '}
        <span className="board-due-now-later" data-testid="board-due-now-later">
          {figureSpans(calm.tail, 'headline-num', 'later')}
        </span>
      </Text>
    );
  return (
    <Text data-testid="board-due-now" fw={700} className="board-due-now">
      {headlineWords(W.dueNowLine(figures), STATE_ICONS.short(22))}
    </Text>
  );
}

/**
 * The shortages open on the board's plan, each blocking only orders due later, and how many of them wait for a
 * decision; null until the shortage list of the same plan is read, or where one of them blocks an order due now.
 */
function useLaterShortages(planId: string): { laterShortages: number; laterDecisions: number } | null {
  const q = useShortages();
  const list = q.data;
  if (!list || q.isError || list.context.planId !== planId) return null;
  const open = list.items.filter((s) => s.state !== 'resolved');
  const blocked = (s: (typeof open)[number]) =>
    s.figures.blockedOrders.overdue + s.figures.blockedOrders.today;
  if (open.some((s) => blocked(s) > 0)) return null;
  return {
    laterShortages: open.length,
    laterDecisions: open.filter((s) => s.state === 'decision_required').length,
  };
}

/** The count of every open order, in one sentence. */
export function SummaryLine({ answer }: { answer: BoardResponse }) {
  const s = answer.summary;
  return (
    <Text span inherit data-testid="board-summary">
      {stateWords(
        W.summaryLine({
          openOrders: s.openOrders,
          ready: s.byState.ready.orders,
          short: s.byState.short.orders,
          noLastingStock: s.byState.no_lasting_stock.orders,
          released: s.byState.released.orders,
        }),
      )}
    </Text>
  );
}

/**
 * When the plan the board shows was calculated, "Calculated 18:51 warehouse time (EST)", so a figure on screen can be
 * held to the plan it came from: the plan's id and the moment in full are in its title. Where the heading's line has no
 * room for whose clock it is (board.css), the line reads "Calculated 18:51 EST" and its title still says it.
 */
export function PlanLine({ answer, timeZone }: { answer: BoardResponse; timeZone: string | undefined }) {
  const plan = planTime(answer, timeZone);
  const planId = answer.context.planId;
  const parts = plan ? calculatedParts(plan.time, plan.zone) : null;
  const line = (
    <Text span inherit data-testid="board-plan" data-plan={planId}>
      {parts ? (
        <>
          {parts[0]}
          <span className="board-plan-whose">{parts[1]}</span>
          {parts[2]}
          <span className="board-plan-whose">{parts[3]}</span>
        </>
      ) : (
        `Plan ${planId}`
      )}
    </Text>
  );
  return plan ? <Hint label={planTitle(planId, plan.day, plan.time, plan.zone)}>{line}</Hint> : line;
}

/**
 * Under the first line, small and muted: every open order in one sentence, labelled "All dates:" so it never reads as
 * a second count of the orders due now. The plan it comes from stands at the end of the heading's line.
 */
export function AllDatesLine({ answer }: { answer: BoardResponse }) {
  return (
    <Text size="xs" c="dimmed" className="board-all-dates" data-testid="board-all-dates">
      <span className="board-all-dates-label">{ALL_DATES}</span> <SummaryLine answer={answer} />
    </Text>
  );
}

/**
 * One card per due group, as the tabs split the open orders. Each is pressed to show its group, and the one whose
 * group the table shows is marked as pressed; none is while the Released tab is shown.
 */
export function DueCards({
  answer,
  tab,
  onTab,
}: {
  answer: BoardResponse;
  tab?: BoardTab;
  onTab?(tab: BoardTab): void;
}) {
  const s = answer.summary;
  const p = answer.context.planningDate;
  const group = (g: 'next_7_days' | 'later') => s.dueGroups.find((d) => d.group === g);
  const next = group('next_7_days');
  const later = group('later');
  return (
    <div className="board-cards" role="group" aria-label={DUE_GROUPS}>
      <DueCard
        id="due_now"
        title={W.DUE_CARD_TITLES.due_now}
        range={W.dueRange.upTo(dayMonth(p))}
        counts={s.dueNow}
        pressed={tab === 'due_now'}
        onPress={onTab}
      />
      {next ? (
        <DueCard
          id="next_7_days"
          title={W.DUE_CARD_TITLES.next_7_days}
          range={between(addDays(p, 1), addDays(p, 7))}
          counts={next}
          pressed={tab === 'next_7_days'}
          onPress={onTab}
        />
      ) : null}
      {later ? (
        <DueCard
          id="later"
          title={W.DUE_CARD_TITLES.later}
          range={W.dueRange.onwards(dayMonth(addDays(p, 8)))}
          counts={later}
          pressed={tab === 'later'}
          onPress={onTab}
        />
      ) : null}
    </div>
  );
}
