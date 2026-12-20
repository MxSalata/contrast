import { Alert, Box, Button, Group, Loader, MantineProvider, Paper, Stack, Text, Title } from '@mantine/core';
import { IconAlertTriangle, IconChevronRight, IconCircleCheck, IconClock } from '@tabler/icons-react';
import { notifyManager, QueryClientProvider, useQueryClient } from '@tanstack/react-query';
import {
  useCallback,
  useEffect,
  useId,
  useLayoutEffect,
  useMemo,
  useRef,
  useState,
  useSyncExternalStore,
  type ReactNode,
} from 'react';
import { HashRouter, Route, Routes, useLocation, useNavigate, useParams } from 'react-router';
import { API_PAGE, ApiError, decideHumidity, getWeatherStatus, retryHumidity } from '@/api/client';
import {
  createQueryClient,
  keys,
  useContextReady,
  useGenerationChange,
  useHeldOrderShort,
  useHeldReceipt,
  useHeldTodaysRelease,
  useHeldShortage,
  useHeldWork,
  usePlanError,
  useBoardAnsweredOnce,
  useStarting,
  useShortageInBackground,
  useShortages,
  useWorkspaceExpired,
  useWorkspaceInfo,
  useWorkspaceStart,
  startRefusal,
} from '@/api/hooks';
import type { BoardRow, Shortage, ShortageDetail } from '@/api/types';
import { useReachLine } from '@/api/reach';
import { useReleaseBoxPlanning } from '@/api/shownReleaseBox';
import * as W from '@/api/words';
import { Hint } from '@/kit/components/Hint';
import { MAIN_ID, SkipLink } from '@/kit/components/SkipLink';
import { categoryVariables, themeFor, useApplyAppearance } from '@/kit/theme';
import { TourProvider, useTour, useTourContext } from '@/kit/tour';
import {
  BoardPanel,
  orderInPath,
  pathOfView,
  questionWords,
  useReadPlanAgain,
  viewInPath,
  type BoardView,
  type EvidenceView,
  setHeadlineSlot,
} from '@/panels/board';
import {
  actionFor,
  answerBehind,
  boardAction,
  clearsDueNowOf,
  lineParts,
  lineWithAction,
  withOrdersNamed,
} from '@/panels/board/firstLine';
import { useAskAhead, workingOutLine } from '@/panels/board/askAhead';
import { useOneLineOf } from '@/panels/board/oneLine';
import { READING_ACTION_TITLE } from '@/panels/board/words';
import { EvidencePanel } from '@/panels/evidence';
import { FloatingWindow } from '@/panels/evidence/FloatingWindow';
import { DASHBOARD_PATH, Strip, SUPPLIERS_PATH } from '@/panels/strip';
import { ContestTasks } from '@/ContestTasks';
import { ExpiredPage } from '@/ExpiredPage';
import { StartRefused } from '@/StartRefused';
import { FreshWorkspaceLine } from '@/FreshWorkspaceLine';
import { GuideNote } from '@/GuideNote';
import { CalculationDrawer } from '@/panels/drawer';
import { ProductHeldLine } from '@/panels/product';
import { DayAheadLine } from '@/panels/ahead';
import { Header } from '@/panels/header';
import {
  connectHumidity,
  HUMIDITY_PATH,
  HumidityView,
  labelLine,
  useHumidityChip,
  useHumidityStatus,
} from '@/panels/humidity';
import { NEXT_LOT_PATH, NextLotView } from '@/panels/nextlot';
import { PackingList } from '@/panels/packing';
import { ReleasePanel } from '@/panels/release';
import { MenuButton, MenuDrawer } from '@/panels/menu';
import { TasksView, TaskView, WorkflowEntry } from '@/panels/tasks';
import { Starting } from '@/panels/Starting';
import { FirstShortage, SHORTAGES_PATH } from '@/panels/FirstShortage';
import { isBoardAddress, PageFrame } from '@/panels/PageFrame';
import {
  boardScrollY,
  endReturn,
  isPackingPath,
  keepMarkInEntry,
  markInEntry,
  PACKING_ROUTE,
  rememberBoardScroll,
  rememberHome,
  returningWithin,
  rowAskedWithin,
  TASK_ROUTE,
  TASKS_PATH,
} from '@/routes';
import {
  analysed,
  boardLineOf,
  ShortagePanel,
  ShortageTrade,
  shownPick,
  TryAgain,
  useRecordedEpisode,
} from '@/panels/shortage';
import {
  decisionOf,
  HEADLINE_TARGET,
  PACKING_PAGE,
  RECEIPT_STEP,
  RECEIPT_TARGET,
  roleOf,
  SHORTAGE_PAGE,
  TOUR,
  WHY_NOT_STEP,
} from '@/tour';
import { rowScroll } from '@/rowScroll';
import './app.css';
import './phone-fit.css';

// The humidity chip and panel read the weather through the API client's two requests.
connectHumidity({ getWeatherStatus, decideHumidity, retryHumidity });

/** The strip's humidity tile names the source in use with the humidity panel's own label line. */
const HUMIDITY_LABEL = { labelOf: labelLine };

/** The strip with the humidity status the header's chip shows, so both describe the same spell. */
function StripWithHumidity() {
  const humidity = useHumidityStatus();
  return <Strip humidityPanel={HUMIDITY_LABEL} humidity={humidity} />;
}

/** How long the panel stays marked after "Why not?" for the order it already shows (the outline's fade, in app.css). */
export const ANSWER_MARK_MS = 1_600;
/** How long the focus follows the board as it is drawn after "Back to the board". */
const BACK_FOCUS_MS = 30_000;
/** How long the page is still before the focus is put on the board, so it does not pass through a control on the way. */
const BACK_SETTLE_MS = 250;

/**
 * What the focus was last put on after "Back to the board": it follows the board as it is drawn (the home page may be
 * drawn more than once on the way back), but never takes the focus from anything the reader chose.
 */
let backPlaced: HTMLElement | null = null;

/** The bottom of the sticky header, where the free part of the screen starts. */
const headerBottom = () => document.querySelector('.app-header')?.getBoundingClientRect().bottom ?? 0;

/** The room kept between the sticky header, or the screen's foot, and an element brought into view. */
const VIEW_GAP = 8;

/**
 * Brings an element into view by the least move, below the sticky header, the same in every browser: focus() left to
 * scroll by itself puts it at the top in WebKit, under the header's edge, where Chromium moves it the least.
 */
function revealNearest(el: Element): void {
  const box = el.getBoundingClientRect();
  if (!box.height) return;
  const top = headerBottom() + VIEW_GAP;
  const by =
    box.top < top
      ? box.top - top
      : box.bottom > window.innerHeight - VIEW_GAP
        ? box.bottom - window.innerHeight + VIEW_GAP
        : 0;
  if (by) window.scrollTo({ top: Math.max(0, window.scrollY + by), behavior: 'instant' });
}

/** How long after a release the headline waits for the new release's Packing list to take the focus. */
const HEADLINE_AFTER_RELEASE_MS = 2_000;

/** The board's headline: the sentence that says how today's orders stand. */
const headlineOf = () => document.querySelector<HTMLElement>('[data-testid="headline"]');

/**
 * After a release, and on the way back to the board, the headline says what changed: it is brought whole into view
 * under the sticky header when the page stands near the top (the header's edge cuts it, or it stands within its own
 * height above that edge). It is not a control, so it draws no ring and takes no focus: the focus stays on the control
 * the page put it on. A board scrolled further down is left where the reader had it. `always` brings it into view
 * however far down the page stands (after a release, whose news it is).
 */
function showHeadline(always: boolean): void {
  const el = headlineOf();
  if (!el) return;
  const box = el.getBoundingClientRect();
  if (!box.height) return;
  const top = headerBottom() + VIEW_GAP;
  if (box.top < top && (always || box.bottom > headerBottom() - box.height))
    window.scrollTo({ top: Math.max(0, window.scrollY + box.top - top), behavior: 'instant' });
}

/**
 * Where the focus goes back on the board: the tour's card while the tour is open; else "Review today's release" while
 * orders are ready to release, at every width, since releasing them is what a person does next; otherwise the board's
 * heading.
 */
function backFocusTarget(): HTMLElement | null {
  // With the tour open, its card's title holds the focus, as the tour's own rule has it for every card it places.
  const card = document.querySelector<HTMLElement>('[data-kit-tour-card] .kit-tour-title');
  if (card) return card;
  const review = document.querySelector<HTMLButtonElement>('[data-testid="review-today"]');
  if (review && !review.disabled) return review;
  return document.querySelector<HTMLElement>('[data-testid="board-heading"]');
}

/** Whether an element is a control a person presses or types in, rather than one made focusable by tabindex -1. */
const isControl = (el: HTMLElement) =>
  el.matches(
    'button, a[href], input, select, textarea, summary, [role="button"], [role="tab"], [role="link"]',
  );

/**
 * Puts the focus on an element, brought into view below the sticky header when out of sight. A control shows the
 * page's focus mark while it holds the focus, however the press before came (a click leaves a focus moved by script
 * without the browser's own ring). An element that is not a control, such as the board's heading, takes the focus
 * so that a screen reader starts reading there, and shows no ring.
 */
function focusWithMark(el: HTMLElement): void {
  if (isControl(el)) {
    el.dataset.focusMark = 'true';
    el.addEventListener('blur', () => delete el.dataset.focusMark, { once: true });
  }
  el.focus({ preventScroll: true });
  revealNearest(el);
}

/**
 * Puts the focus where the page puts it back: on the tour card's title as the tour itself does on every card, with no
 * mark of the page's (the title shows its ring to a keyboard user, on every card alike); on a control with the page's
 * focus mark; on the board's heading with none.
 */
function focusPlaced(el: HTMLElement): void {
  if (!el.closest('[data-kit-tour-card]')) return focusWithMark(el);
  if (!el.hasAttribute('tabindex')) el.tabIndex = -1;
  el.focus({ preventScroll: true });
  revealNearest(el);
}

/** Addresses that open a view of their own over the home page: a first visit leaves them as they are. */
const OWN_VIEWS = new Set([HUMIDITY_PATH, SUPPLIERS_PATH, DASHBOARD_PATH, NEXT_LOT_PATH]);

function RegionError({ error, onRetry }: { error: unknown; onRetry: () => void }) {
  const message = error instanceof ApiError ? error.message : W.NO_ANSWER;
  return (
    <Alert
      role="alert"
      color="red"
      icon={<IconAlertTriangle size={18} aria-hidden />}
      title={message}
      mt="xs"
    >
      <Button size="xs" variant="light" color="red" onClick={onRetry}>
        {W.TRY_AGAIN}
      </Button>
    </Alert>
  );
}

function RegionLoading() {
  return (
    <Group gap="xs" role="status" py="sm">
      <Loader size="sm" aria-hidden />
      <Text size="sm">{W.LOADING}</Text>
    </Group>
  );
}

/**
 * The shortage list's place before the list is read: the room of one shortage's two lines, so the board under it does
 * not move when the list comes. Silent while the board is read for the first time (the headline's place then says what
 * is being read); "Loading the plan" once the board has answered and the list has not.
 */
function ShortagesWait({ words }: { words: boolean }) {
  return (
    <div className="app-shortage-wait" data-testid="shortages-wait">
      {words ? (
        <Group gap="xs" role="status">
          <Loader size="xs" aria-hidden />
          <Text size="sm">{W.LOADING}</Text>
        </Group>
      ) : null}
    </div>
  );
}

/** A region of the page: a section named by its heading, which a tour step can point at. */
function Region({
  title,
  tour,
  area,
  className,
  children,
  aside,
  first,
  titleHidden = false,
}: {
  title: string;
  tour: string;
  area?: string;
  className?: string;
  children: ReactNode;
  aside?: ReactNode;
  /** What stands directly under the heading, before the region's own content. */
  first?: ReactNode;
  /** The heading names the region for a screen reader only: nothing of it is drawn, and it takes no room. */
  titleHidden?: boolean;
}) {
  const id = useId();
  const section = (
    <Paper
      component="section"
      aria-labelledby={id}
      data-kit-tour={tour}
      withBorder
      radius="md"
      className={className}
    >
      {titleHidden ? (
        <Title order={2} id={id} className="app-h2 app-hidden">
          {title}
        </Title>
      ) : (
        <Group justify="space-between" align="center" gap="xs" wrap="wrap" className="app-region-head">
          <Title order={2} id={id} className="app-h2">
            {title}
          </Title>
          {aside}
        </Group>
      )}
      {first}
      {children}
    </Paper>
  );
  // On the home page each region sits in its own cell of the grid, so the tour's card, which is put just before the
  // section, stays in that cell beside its section.
  return area ? <div className={area}>{section}</div> : section;
}

function ShortageList({ openOrders }: { openOrders: number | null }) {
  const q = useShortages();
  const received = useHeldReceipt();
  const info = useWorkspaceInfo();
  const planError = usePlanError();
  const timeZone = info.data?.rules.timeZone;
  // Shown once the board beside it has answered, or failed, and the application is no longer starting: a list read
  // before its plan was there (empty, or not yet analysed) is never shown, and is read again once the board answers.
  const starting = useStarting();
  const boardAnswered = useBoardAnsweredOnce();
  // While no plan could be calculated, the shortage lines' figures belong to an earlier plan: none is shown.
  return (
    <Region
      title={W.SHORTAGES}
      // The headline under it says what the card is: its name is for a screen reader alone, and the room it took goes
      // to the rows below.
      titleHidden
      tour="shortage-list"
      area="app-shortages"
      className="app-region"
      first={
        <div
          className="app-headline"
          ref={setHeadlineSlot}
          data-testid="headline"
          // The tour's last card stands above the headline and marks it: the line that says the route is done.
          data-kit-tour={HEADLINE_TARGET}
        />
      }
    >
      {planError ? (
        <Text size="sm" data-testid="shortages-no-plan">
          {W.NO_PLAN_SEE_BOARD}
        </Text>
      ) : starting ? (
        <RegionLoading />
      ) : !boardAnswered ? (
        <ShortagesWait words={false} />
      ) : q.isError ? (
        <RegionError error={q.error} onRetry={() => void q.refetch()} />
      ) : !q.data || !timeZone ? (
        info.isError ? (
          <RegionError error={info.error} onRetry={() => void info.refetch()} />
        ) : (
          <ShortagesWait words />
        )
      ) : q.data.items.length === 0 ? (
        <Group gap="xs">
          <IconCircleCheck size={18} aria-hidden className="app-ok" />
          <Text>{W.NO_SHORTAGE}</Text>
        </Group>
      ) : (
        <Stack gap="sm">
          {q.data.items.map((listed, i) => (
            <ShortageLine
              key={listed.episodeId}
              listed={listed}
              timeZone={timeZone}
              openOrders={openOrders}
              tourTarget={i === 0 && !received}
              first={i === 0}
            />
          ))}
        </Stack>
      )}
    </Region>
  );
}

/**
 * Reads the shortage's answer again where it is older than the line it completes (read while the issue was raised,
 * analysed or failed, which the list, read again on its own, has moved past): once for each state of the line. 'done'
 * once that read has answered and the answer is still behind, so the line keeps its own words rather than wait.
 */
function useAnswerCaughtUp(
  listed: Shortage,
  answer: { data?: ShortageDetail; refetch: () => unknown },
): 'no' | 'asked' | 'done' {
  const asked = useRef<string | null>(null);
  const [answeredFor, setAnsweredFor] = useState<string | null>(null);
  const behind = !!answer.data && answerBehind(listed, answer.data);
  const key = `${listed.decisionIssue?.decisionIssueId ?? ''}:${listed.decisionIssue?.state ?? ''}`;
  const { refetch } = answer;
  useEffect(() => {
    if (!behind || asked.current === key) return;
    asked.current = key;
    const answered = () => setAnsweredFor(key);
    void Promise.resolve(refetch()).then(answered, answered);
  }, [behind, key, refetch]);
  if (!behind) return 'no';
  return answeredFor === key ? 'done' : 'asked';
}

/**
 * One shortage's line on the board: from the list, or from the shortage's own answer where that was read later (the
 * view reads it, the list is read again only on the board), so the board never shows an older line than the view did.
 * Until what it comes from is read again after the reader's own receipt, release or reset, it says "Planning again.".
 */
function ShortageLine({
  listed,
  timeZone,
  openOrders,
  tourTarget,
  first,
}: {
  listed: Shortage;
  timeZone: string;
  openOrders: number | null;
  tourTarget: boolean;
  /** The board's first card, which asks for its shortage's analysis by itself where none was started for it. */
  first: boolean;
}) {
  const newest = useHeldShortage(listed.episodeId);
  const s = newest.shortage ?? listed;
  const planning = newest.held;
  const lineId = `shortage-line-${s.episodeId}`;
  const open = s.state === 'decision_required';
  // A shortage that blocks no order due now waits for a later day: its line is calm, with no warning and no filled
  // button, so the board's end (every order due now released) reads as finished.
  const dueNow = s.figures.blockedOrders.overdue + s.figures.blockedOrders.today;
  const urgent = open && dueNow > 0;
  // Where the line would end "Decision needed.", it names the action the rules put first, from the shortage's own
  // answer (the one the view and the line under this one read), as the view's "What to do first" does.
  const answer = useShortageInBackground(s.episodeId, !planning && s.state !== 'resolved');
  const askedAhead = useAskAhead(s, first && !planning);
  const own = planning
    ? W.PLANNING_AGAIN
    : askedAhead
      ? workingOutLine(boardLineOf(s, timeZone))
      : boardLineOf(s, timeZone);
  const readAgain = useAnswerCaughtUp(s, answer);
  const action = actionFor(s, { data: answer.data, failed: answer.isError || readAgain === 'done' });
  const lineBox = useRef<HTMLParagraphElement>(null);
  // The line's forms, longest first; the first that keeps to one line shows. Where the line names the act (the action
  // the rules put first, or the decision in force), the act opens it in weight 700 and one short sentence in the
  // regular weight follows: what the act's shipment clears ("They clear all 3 orders due now.", with the ingredient
  // named in the act), else the orders the shortage blocks. Where neither keeps to one line, the line as it was: the
  // orders blocked first, then the act. A line that names no act (the wait, the analysis, a resolved shortage) keeps
  // its own words and the regular weight.
  const decided =
    s.state === 'action_outstanding' &&
    !!s.actionOutstanding &&
    s.decisionIssue?.state !== 'deciding' &&
    s.decisionIssue?.state !== 'failed';
  const withAction = lineWithAction(own, action);
  const detail = typeof action === 'string' && withAction !== own ? answer.data : undefined;
  const actNamed = detail ? boardAction(detail, true) : null;
  const clears = detail ? clearsDueNowOf(detail) : null;
  type Piece = { text: string; strong?: boolean };
  const lineForms: { text: string; pieces: Piece[]; actFirst: boolean }[] = [];
  const add = (text: string, pieces: Piece[], actFirst = false) => lineForms.push({ text, pieces, actFirst });
  if (actNamed && clears) add(withAction, [{ text: actNamed, strong: true }, { text: ` ${clears}` }], true);
  for (const text of [withAction, own]) {
    const { first, rest } = lineParts(text);
    const strong = !!rest && ((text !== own && !!action) || decided);
    const heads = [withOrdersNamed(first, s), first];
    if (strong)
      for (const head of heads) add(text, [{ text: rest, strong: true }, { text: ` ${head}` }], true);
    for (const head of heads)
      add(text, rest ? [{ text: `${head} ` }, { text: rest, strong }] : [{ text: head }]);
  }
  const chosen = useOneLineOf(
    lineBox,
    lineForms.map((f) =>
      f.pieces.map((p) =>
        p.strong ? { text: p.text, weight: 700, className: 'app-act' } : { text: p.text },
      ),
    ),
    // Where no form keeps to one line (a phone), the one that takes the fewest lines, so the line takes no more room
    // than its wait for the action did and the board under it does not move.
    { fewestLines: true },
  );
  const shownLine = lineForms[chosen];
  const line = shownLine.text;
  const waiting = line !== own && action === undefined;
  // While the advice is worked out (the issue raised or analysed, the board's own request for it, the act on its way),
  // the line under this one waits in its kept room: the late delivery's cost never shows before the act it weighs.
  const adviceComing =
    open &&
    !planning &&
    (waiting || askedAhead || s.decisionIssue?.state === 'raising' || s.decisionIssue?.state === 'analysing');
  return (
    <Box
      data-testid={`shortage-${s.episodeId}`}
      className={`app-shortage${open ? ' app-shortage-open' : ''}`}
      // Until a receipt is recorded, the tour's seventh step shows the shortage its "See the shortage" opens.
      data-kit-tour={tourTarget ? RECEIPT_TARGET : undefined}
    >
      <Group justify="space-between" align="center" gap="sm" wrap="wrap">
        <Group gap="sm" wrap="nowrap" align="flex-start" style={{ flex: '1 1 260px' }}>
          {dueNow === 0 && s.state !== 'resolved' ? (
            <IconClock
              size={22}
              aria-hidden
              className="app-dim"
              data-testid={`shortage-later-${s.episodeId}`}
            />
          ) : (
            <IconAlertTriangle size={22} aria-hidden className={urgent ? 'app-warn' : 'app-dim'} />
          )}
          <Box className="app-shortage-lines">
            <Text fw={400} className="app-shortage-line" ref={lineBox}>
              <Hint
                label={
                  s.state === 'action_outstanding' && s.decisionIssue?.state !== 'deciding'
                    ? W.ACTION_TIME_TITLE
                    : null
                }
              >
                <span
                  id={lineId}
                  data-testid={lineId}
                  data-action={line === own ? 'none' : waiting ? 'waiting' : 'shown'}
                  data-act={shownLine.actFirst ? 'first' : undefined}
                >
                  {shownLine.pieces.map((p, i) =>
                    p.strong ? (
                      <Text
                        key={i}
                        component="span"
                        inherit
                        fw={700}
                        className="app-act"
                        data-testid={`board-line-action-${s.episodeId}`}
                      >
                        {p.text}
                      </Text>
                    ) : waiting && i === shownLine.pieces.length - 1 && shownLine.pieces.length > 1 ? (
                      // While the action is read: what is being waited for, as the page's tooltip.
                      <Hint key={i} label={READING_ACTION_TITLE} focusable={false}>
                        <span data-testid={`board-line-wait-${s.episodeId}`}>{p.text}</span>
                      </Hint>
                    ) : (
                      p.text
                    ),
                  )}
                </span>
              </Hint>
              {/* A failed analysis, or a kept choice the product did not take, is tried again from here. */}
              {s.decisionIssue?.state === 'failed' && !planning ? (
                <>
                  {' '}
                  <TryAgain episodeId={s.episodeId} issue={s.decisionIssue} compact />
                </>
              ) : null}
            </Text>
            {s.state === 'resolved' || planning ? null : (
              <ShortageTrade
                episodeId={s.episodeId}
                openOrders={openOrders}
                actionNamed={line !== own && !!action}
                waitForAct={adviceComing}
              />
            )}
          </Box>
        </Group>
        <Button
          component="a"
          href={`#/shortages/${encodeURIComponent(s.episodeId)}`}
          aria-describedby={lineId}
          data-testid="shortage-list-link"
          variant={urgent ? 'filled' : 'default'}
          rightSection={<IconChevronRight size={16} aria-hidden />}
        >
          {W.SEE_THE_SHORTAGE}
        </Button>
      </Group>
    </Box>
  );
}

function Home({ mark, onMark }: { mark: string | null; onMark(orderId: string | null): void }) {
  const [selected, setSelected] = useState<Map<string, BoardRow>>(() => new Map());
  // Each approval made here opens the board's Released tab.
  const [approvals, setApprovals] = useState(0);
  // The ticks belong to the generation they were made in: a reset or an expiry drops them with the rest.
  useGenerationChange(() => setSelected(new Map()));
  const location = useLocation();
  const navigate = useNavigate();
  // The address names an order while that order's window is open, and at no other time: #/orders/<orderId>, also
  // with the lots view after it. With no window open the address is the board's, and the order marked on the board
  // (the start order a first visit marks, or the order whose window was closed) is the page's own, kept in the
  // address's entry.
  const windowOrderId = orderInPath(location.pathname);
  const selectedOrderId = windowOrderId ?? mark;
  const windowShown = windowOrderId !== null;
  useEffect(() => {
    if (windowOrderId !== null) onMark(windowOrderId);
  }, [windowOrderId, onMark]);
  useEffect(() => {
    keepMarkInEntry(mark);
  }, [mark, location.key]);
  // "Back to the board" from the shortage view comes back to the board's address, with the same order marked and no
  // window (going to another view closes it); a view of its own over the board is not a place to come back to. An
  // address the page does not know shows the board, so it is replaced by the board's own.
  const knownHere = location.pathname === '/' || windowShown || OWN_VIEWS.has(location.pathname);
  useEffect(() => {
    if (!knownHere) navigate('/', { replace: true });
    else if (!OWN_VIEWS.has(location.pathname)) rememberHome('/');
  }, [location.pathname, knownHere, navigate]);
  // An order's window opens at its own address, a new step for Back; closing the window goes to the board's address.
  const openOrder = useCallback(
    (orderId: string) => navigate(`/orders/${encodeURIComponent(orderId)}`),
    [navigate],
  );
  // "Why not?" always answers: for the order the answer's window already shows, the focus moves to the answer's heading
  // and the answer is marked for a moment; for another order the window shows that order's answer.
  const evidenceCell = useRef<HTMLDivElement>(null);
  const markTimer = useRef<ReturnType<typeof setTimeout> | null>(null);
  // How many times "Why not?" was pressed on the order the panel already showed: the panel then says, in words a screen
  // reader announces, that what it shows is the answer.
  const [answered, setAnswered] = useState<{ orderId: string; presses: number }>({ orderId: '', presses: 0 });
  useEffect(() => () => clearTimeout(markTimer.current ?? undefined), []);
  // Back from the shortage view, the focus goes to today's release to review, or to the board's heading when no order is
  // ready to release (backFocusTarget), rather than to the top of the page. The board and its release may be drawn
  // after a wait, so the focus follows them until the reader acts or a while has passed, and only while nothing else
  // holds it.
  useEffect(() => {
    if (!returningWithin(BACK_FOCUS_MS)) return;
    // The choice is made once the page is laid out and the board's scroll put back, and has been still for a moment
    // after each change to the page and each scroll, so the focus does not pass through a control on the way.
    let frame = 0;
    let settle: ReturnType<typeof setTimeout> | undefined;
    // The headline is shown once, when the focus first lands back on the board.
    let headlineShown = false;
    const headline = () => {
      if (headlineShown) return;
      headlineShown = true;
      showHeadline(false);
    };
    const land = (settled: boolean) => {
      if (!settled) {
        clearTimeout(settle);
        settle = setTimeout(() => land(true), BACK_SETTLE_MS);
        return;
      }
      const target = backFocusTarget();
      const now = document.activeElement;
      // The tour's card takes the focus itself each time it is placed, and keeps it as it is.
      if (target && now === target && target.closest('[data-kit-tour-card]')) {
        backPlaced = target;
        headline();
        return;
      }
      if (!target || now === target || (now && now !== document.body && now !== backPlaced)) return;
      focusPlaced(target);
      backPlaced = target;
      headline();
    };
    const soon = () => {
      cancelAnimationFrame(frame);
      frame = requestAnimationFrame(() => land(false));
    };
    const watch = new MutationObserver(soon);
    // The reader acted or the while has passed: the focus is theirs from now on.
    const done = () => {
      endReturn();
      backPlaced = null;
      stop();
    };
    const stop = () => {
      watch.disconnect();
      clearTimeout(limit);
      cancelAnimationFrame(frame);
      clearTimeout(settle);
      window.removeEventListener('scroll', soon);
      document.removeEventListener('keydown', done, true);
      document.removeEventListener('pointerdown', done, true);
    };
    const limit = setTimeout(done, BACK_FOCUS_MS);
    document.addEventListener('keydown', done, true);
    document.addEventListener('pointerdown', done, true);
    window.addEventListener('scroll', soon, { passive: true });
    watch.observe(document.body, { childList: true, subtree: true });
    land(false);
    return stop;
  }, []);
  // The board's scroll is kept as the reader moves it, and as they click (a link that opens a view over the board), so
  // "Back to the board" can return to it: at once, and again as the board is drawn, until it is there, the reader acts
  // or a while has passed.
  useLayoutEffect(() => {
    const keep = () => rememberBoardScroll(window.scrollY);
    window.addEventListener('scroll', keep, { passive: true });
    document.addEventListener('click', keep, true);
    let stop = () => {};
    // An order "Show on the board" asked for brings its own row into view instead (the board does).
    if (returningWithin(BACK_FOCUS_MS) && !rowAskedWithin(BACK_FOCUS_MS)) {
      const target = boardScrollY();
      const place = () => {
        if (Math.abs(window.scrollY - target) > 1) window.scrollTo(0, target);
        if (Math.abs(window.scrollY - target) <= 1) stop();
      };
      const watch = new MutationObserver(place);
      const limit = setTimeout(() => stop(), 5_000);
      stop = () => {
        watch.disconnect();
        clearTimeout(limit);
        document.removeEventListener('keydown', stop, true);
        document.removeEventListener('pointerdown', stop, true);
        document.removeEventListener('wheel', stop, true);
      };
      document.addEventListener('keydown', stop, true);
      document.addEventListener('pointerdown', stop, true);
      document.addEventListener('wheel', stop, true);
      watch.observe(document.body, { childList: true, subtree: true });
      place();
    }
    return () => {
      stop();
      window.removeEventListener('scroll', keep);
      document.removeEventListener('click', keep, true);
    };
  }, []);
  // The window is open exactly while the address names its order: an order's link, Back or Forward to an order's
  // address, or a reload of one opens it; closing it goes to the board's address. The tour's "Why not?" step on the
  // board goes to the start order's address (WhyNotStepFollower).
  const closeWindow = useCallback(() => navigate('/'), [navigate]);
  const [windowRequest, setWindowRequest] = useState(0);
  const [windowRow, setWindowRow] = useState<BoardRow | null>(null);
  const whyNot = useCallback(
    (orderId: string) => {
      setWindowRequest((n) => n + 1);
      if (location.pathname !== `/orders/${encodeURIComponent(orderId)}`) return openOrder(orderId);
      setAnswered((a) => ({ orderId, presses: a.orderId === orderId ? a.presses + 1 : 1 }));
    },
    [location.pathname, openOrder],
  );
  useLayoutEffect(() => {
    if (!windowShown || answered.orderId !== selectedOrderId || !answered.presses) return;
    const cell = evidenceCell.current;
    if (!cell) return;
    cell.classList.remove('app-evidence-answer');
    void cell.offsetWidth;
    cell.classList.add('app-evidence-answer');
    clearTimeout(markTimer.current ?? undefined);
    markTimer.current = setTimeout(() => cell.classList.remove('app-evidence-answer'), ANSWER_MARK_MS);
    cell.querySelector<HTMLElement>('[data-testid="evidence-heading"]')?.focus({ preventScroll: true });
  }, [answered, selectedOrderId, windowShown]);
  const showOrder = useCallback(
    (orderId: string) => {
      setAnswered({ orderId: '', presses: 0 });
      evidenceCell.current?.classList.remove('app-evidence-answer');
      setWindowRequest((n) => n + 1);
      openOrder(orderId);
    },
    [openOrder],
  );
  const lastRowShown = useRef('');
  const revealRow = useCallback(
    (row: HTMLElement) => {
      const key = `${selectedOrderId}:${windowRequest}`;
      if (!windowRequest || lastRowShown.current === key) return;
      lastRowShown.current = key;
      const box = row.getBoundingClientRect();
      if (!box.height) return;
      const to = rowScroll({
        top: box.top,
        bottom: box.bottom,
        pageHeader: document.querySelector('.app-header')?.getBoundingClientRect().bottom ?? 86,
        tableHead: row.closest('table')?.querySelector('thead')?.getBoundingClientRect().height ?? 0,
        width: window.innerWidth,
        height: window.innerHeight,
        scrollY: window.scrollY,
      });
      if (to !== null)
        window.scrollTo({
          top: to,
          behavior: window.matchMedia('(prefers-reduced-motion: reduce)').matches ? 'instant' : 'smooth',
        });
    },
    [selectedOrderId, windowRequest],
  );
  // After each release the headline says what it did: once the new release's Packing list has taken the focus (the
  // last move of the approval, which may scroll the page), or after a moment when it does not, the headline is
  // brought into view under the header, with no ring: the focus stays on the Packing list.
  useEffect(() => {
    if (!approvals) return;
    let done = false;
    const show = () => {
      if (done) return;
      done = true;
      stop();
      showHeadline(true);
    };
    const took = (e: FocusEvent) => {
      const id = e.target instanceof HTMLElement ? (e.target.dataset.testid ?? '') : '';
      if (/^release-.+-packing-list$/.test(id)) setTimeout(show, 0);
    };
    const stop = () => {
      document.removeEventListener('focusin', took);
      clearTimeout(late);
    };
    document.addEventListener('focusin', took);
    const late = setTimeout(show, HEADLINE_AFTER_RELEASE_MS);
    return stop;
  }, [approvals]);
  const toggle = (row: BoardRow) =>
    setSelected((m) => {
      const next = new Map(m);
      if (next.has(row.orderId)) next.delete(row.orderId);
      else next.set(row.orderId, row);
      return next;
    });
  // The board tells the panel which plan it shows, so the panel's sentences use the board's figures and a newer plan
  // behind the panel's answer makes the page read both again.
  const [boardView, setBoardView] = useState<BoardView | null>(null);
  const readPlanAgain = useReadPlanAgain();
  // A view of its own opened over the board (humidity, the suppliers, the next lot, the dashboard) takes the address
  // while it is open and leaves the window beneath it as it was, minimised or not, so closing that view (Back) finds the
  // order's address and its window as the reader left them.
  const [windowPath, setWindowPath] = useState(windowShown ? location.pathname : null);
  const shownPath = windowShown ? location.pathname : OWN_VIEWS.has(location.pathname) ? windowPath : null;
  if (shownPath !== windowPath) setWindowPath(shownPath);
  const shownOrderId = shownPath === null ? null : orderInPath(shownPath);
  const view = (shownPath === null ? null : viewInPath(shownPath)) ?? { kind: 'evidence' };
  const showView = useCallback(
    (next: EvidenceView) => {
      if (windowOrderId !== null) navigate(pathOfView(windowOrderId, next));
    },
    [navigate, windowOrderId],
  );
  // The right column keeps the instruction for choosing an order, drawn as guidance rather than as a card of figures.
  return (
    <div className="app-home">
      <ShortageList openOrders={boardView?.openOrders ?? null} />
      <Region title={W.RELEASE} tour="release" area="app-release" className="app-region">
        <ReleasePanel
          selected={selected}
          onReleased={() => {
            setSelected(new Map());
            setApprovals((n) => n + 1);
          }}
          onClear={() => setSelected(new Map())}
          onWhyNot={whyNot}
        />
      </Region>
      <div className="app-tasks-cell">
        <ContestTasks />
        <ProductHeldLine />
        <DayAheadLine />
      </div>
      <BoardPanel
        selectedOrderId={selectedOrderId}
        onSelectOrder={onMark}
        releaseSelection={selected}
        onToggleRelease={toggle}
        onBoardView={setBoardView}
        onSelectedRow={setWindowRow}
        holdFirstSelection={OWN_VIEWS.has(location.pathname)}
        approvals={approvals}
        onWhyNot={whyNot}
        onShowOrder={showOrder}
      />
      <div className="app-evidence">
        <GuideNote className="app-region" testId={selectedOrderId === null ? 'evidence-none' : undefined}>
          <Text size="sm">{questionWords(W.EVIDENCE_NONE_SELECTED, W.WHY_NOT)}</Text>
        </GuideNote>
      </div>
      {shownOrderId !== null && (
        <FloatingWindow
          orderId={shownOrderId}
          row={windowRow?.orderId === shownOrderId ? windowRow : null}
          request={windowRequest}
          revealRow={revealRow}
          onClose={closeWindow}
        >
          <div ref={evidenceCell} data-testid="evidence-cell">
            <EvidencePanel
              orderId={shownOrderId}
              board={boardView}
              view={view}
              onView={showView}
              onPlanMismatch={readPlanAgain}
              answered={answered.orderId === shownOrderId ? answered.presses : 0}
            />
          </div>
        </FloatingWindow>
      )}
      <StripWithHumidity />
      <HumidityView />
      <NextLotView />
    </div>
  );
}

function TaskRoute() {
  const { taskId = '' } = useParams();
  // A new page for each task, so nothing drawn for one is shown under another's address.
  return <TaskView key={taskId} taskId={taskId} />;
}

function PackingRoute() {
  const { releaseId = '' } = useParams();
  return <PackingList releaseId={releaseId} />;
}

/**
 * The shortage's state as its view last read it, taken from the store of answers without asking for it (a query with no
 * function of its own would be one the development build warns about at every render). The page's style sheet draws the
 * view's heading, first line and fix in the short state's colour while it is open.
 */
function useShortageState(episodeId: string): Shortage['state'] | undefined {
  const client = useQueryClient();
  const subscribe = useCallback(
    (changed: () => void) => client.getQueryCache().subscribe(notifyManager.batchCalls(changed)),
    [client],
  );
  const read = useCallback(
    () => client.getQueryData<ShortageDetail>(keys.shortage(episodeId))?.shortage.state,
    [client, episodeId],
  );
  return useSyncExternalStore(subscribe, read, read);
}

function ShortageRoute() {
  const { episodeId = '' } = useParams();
  const state = useShortageState(episodeId);
  // A new panel for each shortage, so nothing kept for one is shown under another's address.
  return (
    <div className="app-shortage-view" data-shortage-state={state}>
      <ShortagePanel key={episodeId} episodeId={episodeId} />
    </div>
  );
}

/**
 * The one line under the header while reads the page shows cannot reach Contrast: the page keeps what it last read and
 * keeps trying, then says it is updating until what is on screen has been read again. Before the workspace has answered
 * the first load's own sentence stands instead. The region is always there and empty while nothing is to be said, so a
 * reader of the screen hears each change of state once, never each try.
 */
function ReachLine() {
  const line = useReachLine();
  const shown = useContextReady() ? line : null;
  return (
    <div
      className="app-reach"
      role={shown ? 'status' : undefined}
      aria-live="polite"
      aria-atomic="true"
      data-testid="reach-line"
      data-reach={shown ?? 'none'}
    >
      {shown === 'unreachable' ? W.CANNOT_REACH : shown === 'updating' ? W.UPDATING : null}
    </div>
  );
}

/** The whole page's states before the workspace answers: loading, then not ready, then the page. */
function Gate({ children }: { children: ReactNode }) {
  const start = useWorkspaceStart();
  const ctx = useContextReady();
  const { pathname } = useLocation();
  if (ctx)
    return (
      <>
        {children}
        <FreshWorkspaceLine />
      </>
    );
  const reason = start.error ?? start.failureReason;
  // A start refused with 429 has a card of its own, with no frame of grey placeholders around it.
  if (startRefusal(reason)) return <StartRefused reason={reason as ApiError} />;
  // Not ready yet: the start keeps asking by itself, and the page says it is starting.
  const state =
    reason instanceof ApiError && reason.status === 503 && reason.code === 'not_ready' && !start.error ? (
      <Starting onRetry={() => void start.refetch()} testId="page-starting" />
    ) : reason ? (
      <Alert
        role="alert"
        color="yellow"
        icon={<IconAlertTriangle size={18} aria-hidden />}
        title={reason instanceof ApiError ? reason.message : W.NO_ANSWER}
        maw={560}
      >
        <Button size="xs" variant="outline" onClick={() => void start.refetch()}>
          {W.TRY_AGAIN}
        </Button>
      </Alert>
    ) : null;
  // On the home page's addresses every state stands in the home page's own frame, its cards drawn at once.
  if (isBoardAddress(pathname)) return <PageFrame state={state ?? undefined} />;
  if (state) return state;
  return (
    <Group gap="sm" role="status" py="xl" justify="center">
      <Loader size="sm" aria-hidden />
      <Text>{W.LOADING}</Text>
    </Group>
  );
}

/** How long a release approved at the seventh step waits for its Packing list to take the focus before the card moves. */
const AFTER_RELEASE_MS = 2_000;
/**
 * The tour's second step stands by the answer's window, which shows the selected order. With no order selected
 * (the board's address alone), the step selects the order the tour follows itself, so its card has the panel at once.
 * It does so once as the step is reached: a window the reader then closes (or leaves by Back) stays closed.
 */
function WhyNotStepFollower() {
  const at = useTour((s) => (s.phase === 'step' ? s.progress.at : null));
  const orderId = useWorkspaceInfo().data?.startOrderId ?? null;
  const { pathname } = useLocation();
  const navigate = useNavigate();
  // The order this visit of the step has already shown (opened here, or found open); cleared when the tour leaves the
  // step. Reached on another page, the step waits for the board before it opens the window.
  const followed = useRef<string | null>(null);
  useEffect(() => {
    if (at !== WHY_NOT_STEP) {
      followed.current = null;
      return;
    }
    if (!orderId || followed.current === orderId) return;
    if (orderInPath(pathname) !== null) followed.current = orderId;
    else if (pathname === '/') {
      followed.current = orderId;
      navigate(`/orders/${encodeURIComponent(orderId)}`);
    }
  }, [at, orderId, pathname, navigate]);
  return null;
}

/** How long the Packing list's taking of the focus is still waited for, to place the card again after it. */
const AFTER_RELEASE_WATCH_MS = 15_000;

/**
 * The tour's seventh step points at one element at a time (RECEIPT_TARGET): on the board the shortage, then once a
 * receipt is recorded the orders' heading; on the shortage view its shipments, then the confirmation of a receipt
 * recorded there. When the element that carries it changes while the tour stands there, the step is opened again so
 * its card is placed by the new one. When a release is approved there (the last orders, after the receipt), the new
 * release's Packing list takes the focus first and may scroll the card off the screen where the release stands above
 * the orders; the step is then opened again, so its card comes back into view by the orders' line it speaks of.
 * `released` counts the releases approved, null until they are read.
 */
function ReceiptStepFollower({ holder, released }: { holder: string | null; released: number | null }) {
  const { store } = useTourContext();
  const last = useRef(holder);
  useEffect(() => {
    if (last.current === holder) return;
    last.current = holder;
    const s = store.getState();
    if (holder && s.phase === 'step' && s.progress.at === RECEIPT_STEP) s.resume();
  }, [holder, store]);
  const lastReleased = useRef(released);
  useEffect(() => {
    const before = lastReleased.current;
    lastReleased.current = released;
    if (before === null || released === null || released <= before) return;
    const atStep = () => {
      const s = store.getState();
      return s.phase === 'step' && s.progress.at === RECEIPT_STEP ? s : null;
    };
    if (!atStep()) return;
    // The card is brought back into view where it stands and its title takes the focus; it is not placed again, so a
    // press on it at that moment (Next, Finish) is never lost to a card taken away and drawn anew. Only a card that
    // is not on the page is placed again.
    const resume = () => {
      if (!atStep()) return;
      const title = document.querySelector<HTMLElement>('[data-kit-tour-card] .kit-tour-title');
      // The card placed again takes the focus itself, on its title.
      if (!title) {
        atStep()?.resume();
        return;
      }
      title.closest<HTMLElement>('[data-kit-tour-card]')?.scrollIntoView?.({ block: 'nearest' });
      focusPlaced(title);
    };
    const stop = () => {
      document.removeEventListener('focusin', took);
      clearTimeout(first);
      clearTimeout(last);
    };
    // The Packing list taking the focus is the last move of the approval: the card is placed after it. On a slow
    // machine it may come after the card was already placed again, which then happens once more.
    function took(e: FocusEvent) {
      const id = e.target instanceof HTMLElement ? (e.target.dataset.testid ?? '') : '';
      if (!/^release-.+-packing-list$/.test(id)) return;
      stop();
      setTimeout(resume, 0);
    }
    document.addEventListener('focusin', took);
    const first = setTimeout(resume, AFTER_RELEASE_MS);
    const last = setTimeout(stop, AFTER_RELEASE_WATCH_MS);
    return stop;
  }, [released, store]);
  return null;
}

// The link to the instance's own API page at the foot. It opens in a new tab, so the board and its ticks stay as they
// are.
const API_PAGE_LINK = 'For developers: API';

function Page() {
  const navigate = useNavigate();
  const location = useLocation();
  // The order marked on the board with no window open, kept here while a view of its own replaces the home page; on a
  // load, the one this tab's entry for the address holds.
  const [mark, setMark] = useState<string | null>(markInEntry);
  const client = useQueryClient();
  const expired = useWorkspaceExpired();
  // The foot waits for the page: while the workspace is loading or starting, no lone link stands under an empty page.
  const pageReady = !!useContextReady();
  // The humidity chip, once the workspace's answer carries a humidity status; nothing is drawn before.
  const humidity = useHumidityChip();
  // The tour's words follow what the workspace already holds: a decision made, today's release approved, a receipt,
  // orders still to release, and whether the order in the answer's window is short.
  const held = useHeldWork();
  const received = useHeldReceipt();
  // The shortage view a receipt was recorded from: there the seventh step points at the receipt's confirmation.
  const recordedOn = useRecordedEpisode();
  const todays = useHeldTodaysRelease();
  const boxPlanning = useReleaseBoxPlanning(client);
  const onShortageView = location.pathname.startsWith('/shortages/');
  // The order the answer's window shows is the one the address names; on the board with no window, the marked one.
  const orderShort = useHeldOrderShort(
    orderInPath(location.pathname) ?? (location.pathname === '/' ? mark : null),
  );
  // The releases as the page shows them: the one the reader's own approval answered counts from that answer.
  const released = !!held.releases?.items.some((r) => r.state === 'released');
  // The shortage the tour's fourth card stands over: the one the view shows, or else the first of the list, as the page
  // shows it (the reader's own decision included from its press).
  const tourShortage = useHeldShortage(
    location.pathname.startsWith('/shortages/')
      ? decodeURIComponent(location.pathname.slice('/shortages/'.length))
      : null,
  );
  // The cards read the same holds as the page: what a read held before the reader's own change is not their source.
  const tourIssue = tourShortage.shortage?.decisionIssue;
  const tourRole = roleOf({
    decision: decisionOf(tourShortage.shortage, tourShortage.changed),
    decidedBefore: !!tourShortage.shortage?.previousAction,
    released,
    // A receipt recorded here counts from its answer, when the view shows its confirmation, before any read.
    received: received || recordedOn !== null,
    toRelease: todays.orders === undefined ? !released : todays.orders > 0,
    orderReady: orderShort === false,
    planning: tourShortage.held || todays.held || orderShort === null,
    // The sixth card is held while the release box reads "Planning again.", from what the box itself draws.
    releasesHeld: held.releasesHeld || boxPlanning,
    shortageHeld: tourShortage.held,
    // The third card names the options and their pick only while the view's pick line does; off the view, while the
    // issue says that line would.
    noOptions: tourShortage.shown ? !shownPick(tourShortage.shown) : !tourIssue || !analysed(tourIssue),
    // The orders line is on the board alone, and shows counts once read and not held.
    noCounts: onShortageView || todays.held || todays.orders === undefined,
    // The view draws its loading or error form: the third and fourth cards speak of nothing it would show.
    shortageUnread: tourShortage.unread,
  });
  // Whatever address the page was on (a packing list among them) belonged to the old generation: back to the board.
  useGenerationChange(() => {
    setMark(null);
    navigate('/');
  });
  // The selected order's address is the home page with an order selected, so the tour's home steps stand there too.
  // Every release's Packing list is one page to the tour.
  const tourLocation = location.pathname.startsWith('/shortages/')
    ? SHORTAGE_PAGE
    : orderInPath(location.pathname)
      ? '/'
      : isPackingPath(location.pathname)
        ? PACKING_PAGE
        : location.pathname;
  const go = (to: string) => {
    // A home step shown while an order is selected stays on that order: the answer's window keeps its answer.
    if (to === '/' && tourLocation === '/') return;
    if (to !== SHORTAGE_PAGE) return navigate(to);
    const first = client.getQueryData<{ items: { episodeId: string }[] }>(keys.shortages)?.items[0];
    navigate(first ? `/shortages/${encodeURIComponent(first.episodeId)}` : '/');
  };
  // Once the workspace has expired the notice is the whole page: no region, read, poll or tour stays on it.
  if (expired)
    return (
      <>
        <SkipLink />
        <ExpiredPage />
      </>
    );
  return (
    <TourProvider
      tour={TOUR}
      welcomeTitle={W.TAKE_THE_TOUR}
      autoWelcome={false}
      navigate={go}
      location={tourLocation}
      role={tourRole}
    >
      <SkipLink />
      <WhyNotStepFollower />
      <ReceiptStepFollower
        released={held.releases ? held.releases.items.filter((r) => r.state === 'released').length : null}
        holder={
          tourLocation === '/'
            ? received
              ? 'board-received'
              : 'board'
            : tourLocation === SHORTAGE_PAGE
              ? recordedOn && location.pathname === `/shortages/${encodeURIComponent(recordedOn)}`
                ? 'shortage-recorded'
                : 'shortage'
              : null
        }
      />
      <Header
        menu={<MenuButton />}
        workflow={<WorkflowEntry />}
        humidity={humidity}
        drawer={(slot) => <CalculationDrawer {...slot} />}
      />
      <MenuDrawer />
      <ReachLine />
      <main id={MAIN_ID} tabIndex={-1} className="app-main">
        <Gate>
          <Routes>
            <Route path="/shortages/:episodeId" element={<ShortageRoute />} />
            <Route path={SHORTAGES_PATH} element={<FirstShortage />} />
            <Route path={PACKING_ROUTE} element={<PackingRoute />} />
            <Route path={TASKS_PATH} element={<TasksView />} />
            <Route path={TASK_ROUTE} element={<TaskRoute />} />
            <Route path="*" element={<Home mark={mark} onMark={setMark} />} />
          </Routes>
        </Gate>
      </main>
      {pageReady ? (
        <footer className="app-footer">
          <div className="app-footer-row">
            <a href={API_PAGE} target="_blank" rel="noopener">
              {API_PAGE_LINK}
              <span className="app-sr">{W.OPENS_NEW_TAB}</span>
            </a>
          </div>
        </footer>
      ) : null}
    </TourProvider>
  );
}

export function App({ client }: { client?: ReturnType<typeof createQueryClient> }) {
  const contrast = useApplyAppearance();
  const [queryClient] = useState(() => client ?? createQueryClient());
  const theme = useMemo(() => themeFor(contrast), [contrast]);
  const variables = useMemo(() => categoryVariables(contrast), [contrast]);
  return (
    <MantineProvider theme={theme} cssVariablesResolver={variables} defaultColorScheme="auto">
      <QueryClientProvider client={queryClient}>
        <HashRouter>
          <Page />
        </HashRouter>
      </QueryClientProvider>
    </MantineProvider>
  );
}

export default App;
