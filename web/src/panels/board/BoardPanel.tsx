// The board: the summary, the four tabs and the orders in queue order, each not-ready row with its reason and its
// "Why not?". On a first visit it selects the start order and brings its row into view. The leading ready rows are
// folded so the first rows that are not ready reach the first screen, and a line under the row where a short part's
// usable units run out shows where the queue stops being served. The Released tab opens with its releases' banner.
import {
  Alert,
  Button,
  CloseButton,
  Group,
  Loader,
  NativeSelect,
  Paper,
  Skeleton,
  Table,
  Tabs,
  Text,
  TextInput,
  Title,
  UnstyledButton,
  VisuallyHidden,
} from '@mantine/core';
import { IconAlertTriangle, IconSearch } from '@tabler/icons-react';
import { useQuery, useQueryClient } from '@tanstack/react-query';
import { useMediaQuery } from '@mantine/hooks';
import { useEffect, useEffectEvent, useId, useLayoutEffect, useRef, useState } from 'react';
import { createPortal } from 'react-dom';
import { ApiError, getBoard, getOrderEvidence } from '@/api/client';
import { addDays, count, shortDate } from '@/api/format';
import { useHeldLine, useHeldUnread, useOwnPresses } from '@/api/ownChange';
import { showOrdersLinePlanning } from '@/api/shownReleaseBox';
import {
  keys,
  useBoard,
  useBoardAnswerHeld,
  useContextReady,
  useGenerationChange,
  useHeldReceipt,
  packingBeingMade,
  needsReadyRoute,
  usePackingRoute,
  usePlanError,
  useStarting,
  useReleases,
  useReleasesHeld,
  useShortages,
  useWorkspaceInfo,
} from '@/api/hooks';
import type { BoardRow, BoardTab, OrderState, RunOut } from '@/api/types';
import * as W from '@/api/words';
import { askToSeeCalendar, CalendarPanel, type DayFilter } from '@/panels/calendar/CalendarPanel';
import { onBoardAsked, peekBoardAsked, setBoardView, takeBoardAsked } from '@/panels/menu/store';
import * as C from '@/panels/calendar/words';
import { ReadAgain } from '@/panels/ReadAgain';
import { Starting } from '@/panels/Starting';
import { StillWaiting, stillWaiting } from '@/panels/StillWaiting';
import { ScrollTable } from '@/ScrollTable';
import { AllDatesLine, DueCards, DueNowLine, PlanLine } from './BoardSummary';
import { DoneTab, dueNowDone } from './DoneTab';
import { dayName } from './firstLine';
import { useHeadlineSlot } from './headline';
import { foldRows } from './fold';
import { FoldLine, OrderRow, RunOutLine, STATE_ICONS, TableHead, type PackingByRelease } from './rows';
import { ReleasedBanner } from './ReleasedBanner';
import { endRowAsked, isFirstVisitOnReturn, rowAskedWithin } from '@/routes';
import { readStoredSelection, storeSelection } from './selection';
import { setSelectionSlot, setTicksAway, ticksAway } from './selectionPlace';
import { RECEIPT_TARGET } from '@/tour';
import * as B from './words';
import './board.css';

/** What the evidence panel needs of the board it sits beside: the plan shown and the figures of its sentences. */
export interface BoardView {
  planId: string;
  openOrders: number;
  runOut: RunOut[] | undefined;
}

export interface BoardPanelProps {
  /** The selected order, from the address. */
  selectedOrderId: string | null;
  /** Selects an order: the page sets `#/orders/<orderId>`. */
  onSelectOrder(orderId: string): void;
  /** The ticked ready rows, for the release controls. */
  releaseSelection: Map<string, BoardRow>;
  onToggleRelease(row: BoardRow): void;
  /** The plan and figures the board now shows, or null while it shows none (loading, or a read that failed). */
  onBoardView?(view: BoardView | null): void;
  onSelectedRow?(row: BoardRow | null): void;
  /**
   * True while the address opens a view of its own over the home page (a list or panel a link names): a first visit
   * then waits to select the start order until the address is the board's again.
   */
  holdFirstSelection?: boolean;
  /**
   * Grows by one with each approval made on this page: the board then opens its Released tab, with the banner and its
   * "Packing list" in view, except after the release that leaves no order due now unreleased, when it stays on the
   * tab the reader had. The selected order stays selected.
   */
  approvals?: number;
  /** "Why not?" pressed on a row; without it the press selects the row as its store's name does. */
  onWhyNot?(orderId: string): void;
  /** A store's name pressed: the order's panel is selected and brought into view, as "Why not?" brings it. */
  onShowOrder?(orderId: string): void;
}

const TABS: BoardTab[] = ['due_now', 'next_7_days', 'later', 'released'];
/** The states the filter above the table offers on a tab of open orders. */
const FILTER_STATES: OrderState[] = ['ready', 'short', 'no_lasting_stock'];
const LOADING_ROWS = 6;

interface DataErrorItem {
  code: string;
  table: string;
  id: string | null;
  field: string | null;
  value: string | null;
}

function BoardError({ error, onRetry }: { error: unknown; onRetry: () => void }) {
  const dataError = error instanceof ApiError && error.code === 'data_error';
  const items = dataError ? ((error.details?.errors as DataErrorItem[] | undefined) ?? []) : [];
  const title = dataError ? W.DATA_ERROR : error instanceof ApiError ? error.message : W.NO_ANSWER;
  return (
    <Alert
      role="alert"
      color="red"
      icon={<IconAlertTriangle size={18} aria-hidden />}
      title={title}
      mt="xs"
      data-testid="board-error"
    >
      {items.length ? (
        <ul className="board-error-items">
          {items.map((e, i) => (
            <li key={i}>{W.dataErrorItem(e)}</li>
          ))}
        </ul>
      ) : null}
      <Button size="xs" variant="light" color="red" onClick={onRetry}>
        {W.TRY_AGAIN}
      </Button>
    </Alert>
  );
}

/**
 * Before the board's answer: the table's frame, labelled as loading, with no figure and no empty answer. On the board's
 * first load the headline's place says what is being read (`ReadingLine`), so the frame says nothing of its own; for a
 * day picked on the calendar, and in the calendar's own frame, where the headline already stands, it says "Loading the
 * board" above the frame.
 */
function LoadingRows({ first = false }: { first?: boolean }) {
  return (
    <div data-testid="board-loading" data-first={first || undefined}>
      {first ? null : (
        <Group gap="xs" role="status" py={6}>
          <Loader size="xs" aria-hidden />
          <Text size="sm">{W.LOADING_BOARD}</Text>
        </Group>
      )}
      <ScrollTable minWidth={940}>
        <Table aria-label={W.LOADING_BOARD} verticalSpacing={4} className="app-board" aria-busy="true">
          <TableHead />
          <Table.Tbody aria-hidden>
            {Array.from({ length: LOADING_ROWS }, (_, i) => (
              <Table.Tr key={i}>
                {W.COLUMNS.map((c) => (
                  <Table.Td key={c}>
                    <Skeleton height={12} radius="sm" animate={false} />
                  </Table.Td>
                ))}
              </Table.Tr>
            ))}
          </Table.Tbody>
        </Table>
      </ScrollTable>
    </div>
  );
}

/**
 * In the headline's place while the board is read for the first time: one line, as a status, that says what is being
 * read, for the day the workspace plans (no figure: none is in yet). The headline then takes the same place.
 */
function ReadingLine() {
  const planningDate = useContextReady()?.planningDate ?? null;
  return (
    <Text data-testid="board-reading" role="status" className="board-due-now board-reading">
      <Loader size="xs" aria-hidden className="board-reading-mark" />
      {B.readingOrders(planningDate ? dayName(planningDate) : null)}
    </Text>
  );
}

/** The due groups a due box stands for, in the order the boxes stand. */
const DUE_BOXES = ['due_now', 'next_7_days', 'later'] as const;

/**
 * The room of the line of every open order and of the due boxes, kept while the board is read for the first time, so
 * the table under them does not move when they come: empty boxes of the same make, neither seen nor read out.
 */
function SummaryWait({ of }: { of: 'line' | 'boxes' }) {
  if (of === 'line')
    return (
      <Text size="xs" className="board-all-dates board-wait" aria-hidden data-testid="board-all-dates-wait">
        {'\u00a0'}
      </Text>
    );
  return (
    <div className="board-cards board-wait" aria-hidden data-testid="board-cards-wait">
      {DUE_BOXES.map((id) => (
        <UnstyledButton component="div" key={id} className="board-card">
          <span className="board-card-title board-card-title-short">{'\u00a0'}</span>
          <span className="board-card-title board-card-title-long">{'\u00a0'}</span>
          <span className="board-card-figure">
            <span className="board-card-num">{'\u00a0'}</span>
          </span>
          <span className="board-card-bar" />
          {/* A caption may take two lines (three states and the baskets): the room of two is kept. */}
          <span className="board-card-states">
            {'\u00a0'}
            <br />
            {'\u00a0'}
          </span>
        </UnstyledButton>
      ))}
    </div>
  );
}

/** How long after "Show on the board" the board still opens on the order's tab. */
const ROW_ASKED_MS = 10_000;
/** Where the evidence panel stands beside the board rather than below it. */
const PANEL_BESIDE_BOARD = '(min-width: 68em)';

export function BoardPanel({
  selectedOrderId,
  onSelectOrder,
  releaseSelection,
  onToggleRelease,
  onBoardView,
  onSelectedRow,
  holdFirstSelection = false,
  approvals = 0,
  onWhyNot,
  onShowOrder,
}: BoardPanelProps) {
  // The menu marks the view the board draws, and may ask for the other one: the board turns to it as its own switch
  // would, as it is drawn after the menu opened it and at once while it is on the page.
  const [view, setView] = useState<'table' | 'calendar'>(() => peekBoardAsked() ?? 'table');
  useEffect(() => {
    if (takeBoardAsked() === 'calendar') askToSeeCalendar();
    return onBoardAsked((want) => {
      takeBoardAsked();
      if (want === 'calendar') askToSeeCalendar();
      setView(want);
    });
  }, []);
  useEffect(() => setBoardView(view), [view]);
  useEffect(() => () => setBoardView(null), []);
  // The search by store's name and the filter by state, above the table: kept as the reader moves between tabs.
  const [search, setSearch] = useState('');
  const [stateFilter, setStateFilter] = useState<OrderState | ''>('');
  const [dates, setDates] = useState<DayFilter | null>(null);
  const dateControl = useRef<HTMLButtonElement>(null);
  const tabList = useRef<HTMLDivElement>(null);
  useEffect(() => {
    if (view === 'table' && dates) dateControl.current?.focus();
  }, [view, dates]);
  const headingId = useId();
  const received = useHeldReceipt();
  // An order "Show on the board" asked for from another view: the board opens on its tab, and its row comes into view.
  const [asked] = useState(() => rowAskedWithin(ROW_ASKED_MS));
  const [tab, setTab] = useState<BoardTab>(() => asked?.tab ?? 'due_now');
  const [open, setOpen] = useState<Set<BoardTab>>(() => new Set());
  // A first visit: this browser holds no selection and the address names no order, or "Back to the board" was pressed
  // on a page loaded at another view (a reload of the shortage view). Decided once, before anything is stored.
  const [firstVisit] = useState(
    () => selectedOrderId === null && (readStoredSelection() === null || isFirstVisitOnReturn()),
  );
  const started = useRef(false);
  const focusAfterFold = useRef<number | null>(null);
  const tableBox = useRef<HTMLDivElement>(null);
  const bannerBox = useRef<HTMLDivElement>(null);
  const bannerIntoView = useRef(false);

  // A reset or an expiry starts a new workspace: the board opens on its first tab again.
  useGenerationChange(() => {
    setTab('due_now');
    setDates(null);
    setSearch('');
    setStateFilter('');
  });
  // A tab or a due box pressed: the table shows that group, with no day filter from the calendar.
  const chooseTab = (next: BoardTab) => {
    setTab(next);
    setDates(null);
  };

  const info = useWorkspaceInfo();
  const startOrderId = info.data?.startOrderId ?? null;
  // On a first visit the start order's page is read around it, only when the tab's first page does not hold it and
  // the tab has more pages; if that read is refused the board stays at its first page. A tab read whole that does not
  // hold the order (the start order once it is released) is not asked about it at all.
  // So is the page around an order asked for from another view, on its tab.
  const base = useBoard(tab);
  const aroundId =
    asked && tab === asked.tab ? asked.orderId : firstVisit && tab === 'due_now' ? startOrderId : null;
  const baseHolds = !!base.data?.pages.some((p) => p.items.some((r) => r.orderId === aroundId));
  const wantAround = !!aroundId && !!base.data && !base.isError && !baseHolds && base.hasNextPage;
  const aroundQuery = useBoard(tab, wantAround ? (aroundId ?? undefined) : undefined);
  const q = wantAround && !aroundQuery.isError ? aroundQuery : base;
  // From the reader's own receipt, release, cancel or reset until the board is read again, its lines say the plan is
  // made again.
  const drawnKey = keys.board(tab, wantAround && !aroundQuery.isError ? (aroundId ?? undefined) : undefined);
  const ownLine = useHeldLine(drawnKey);
  const shortages = useShortages();
  const releases = useReleases();
  // Nor is "Start here" drawn from a list read before that change.
  const shortagesHeld = useHeldLine(keys.shortages) !== null;
  const releasesHeld = useHeldLine(keys.releases) !== null;
  const marksHeld = shortagesHeld || releasesHeld;
  // "Start here" marks the start order until the first decision or release is made in this workspace. Both are read
  // from the workspace's own answers, so a reload never brings the mark back; until both have answered its room is
  // kept, unseen, so the row does not grow as they arrive. A decision made before a receipt asked for another one still
  // counts: the shortage keeps it as its previous action. So does a decision being saved, from the answer to the choice.
  const workBegun =
    !!shortages.data?.items.some(
      (s) =>
        s.state === 'action_outstanding' ||
        !!s.decisionIssue?.chosen ||
        s.decisionIssue?.state === 'deciding' ||
        !!s.previousAction,
    ) || (releases.data?.items.length ?? 0) > 0;
  const startMark: 'shown' | 'room' | 'none' = workBegun
    ? 'none'
    : shortages.data && releases.data && !marksHeld
      ? 'shown'
      : 'room';
  const timeZone = info.data?.rules.timeZone;

  // A read that failed shows no figure from an earlier answer: the plan behind it may not stand. A data error on
  // another tab is the plan's too, so a tab read earlier shows it as well.
  const planError = usePlanError();
  // A read after the reader's own action that failed while the board holds an answer keeps the held form, with the line
  // that it could not be read again and "Read again"; the error is for a board that has read nothing.
  const unread = useHeldUnread(drawnKey);
  // So does a read after the reader's own action that failed with no hold left on it, or a tab never read whose read
  // failed, while the board holds an answer of any tab: the held form, from that answer, with the line and Read again.
  const presses = useOwnPresses();
  const held = useBoardAnswerHeld(drawnKey);
  const keptUnread =
    presses > 0 &&
    q.isError &&
    !(unread && q.data) &&
    !(q.error instanceof ApiError && q.error.code === 'data_error') &&
    !!held;
  const heldLine = keptUnread ? W.HELD_UNREAD : ownLine;
  const planning = heldLine !== null;
  const headlineSlot = useHeadlineSlot();
  const phone = useMediaQuery('(max-width: 36em)', false, { getInitialValueInEffect: false });
  // While the application is starting the board says so, and keeps asking by itself.
  const starting = useStarting();
  const failed = (q.isError && !(unread && q.data) && !keptUnread) || !!planError;
  const first = failed ? undefined : keptUnread ? held : q.data?.pages[0];
  // An approval opens the Released tab, where the new release's banner says what was released. The release that leaves
  // no order due now unreleased is the route's end: the board then stays on the tab the reader had, under the headline
  // that says every order due now is released. Where the board before the approval says it could be that release (every
  // open order due now is in today's release), the tab waits for the board's first answer after it, and moves to the
  // Released tab if an order due now is still open there.
  const seenApprovals = useRef(approvals);
  const awaitingEnd = useRef(false);
  const openReleased = () => {
    bannerIntoView.current = true;
    setTab('released');
    setView('table');
    setDates(null);
  };
  const approved = useEffectEvent(() => {
    const d = first?.summary.dueNow;
    const open = d ? d.orders - d.released.orders : 0;
    awaitingEnd.current = !!first && open > 0 && first.summary.todaysRelease.orders >= open;
    if (!awaitingEnd.current) openReleased();
  });
  useEffect(() => {
    if (approvals === seenApprovals.current) return;
    seenApprovals.current = approvals;
    approved();
  }, [approvals]);
  const answered = useEffectEvent(() => {
    if (!awaitingEnd.current || planning || !first) return;
    awaitingEnd.current = false;
    const d = first.summary.dueNow;
    if (!(d.orders > 0 && d.released.orders >= d.orders)) openReleased();
  });
  useEffect(() => {
    if (awaitingEnd.current) answered();
  }, [first, planning]);
  // The plan the calendar draws: the answer's, and, while the first read of a tab chosen with the calendar open is
  // under way, the plan last drawn for the tab before it. So choosing a tab moves the calendar's strip to that tab's
  // first day instead of drawing the calendar again from scratch; a new plan of the same tab is never held.
  const [drawnPlan, setDrawnPlan] = useState<{ planId: string; planningDate: string; tab: BoardTab } | null>(
    null,
  );
  if (
    first &&
    (drawnPlan?.planId !== first.context.planId ||
      drawnPlan.planningDate !== first.context.planningDate ||
      drawnPlan.tab !== tab)
  )
    setDrawnPlan({ planId: first.context.planId, planningDate: first.context.planningDate, tab });
  const calendarPlan = first
    ? first.context
    : !failed && q.isPending && drawnPlan !== null && drawnPlan.tab !== tab
      ? drawnPlan
      : null;
  // The tour's seventh card follows the orders line as drawn here, from this one read, told before the frame is painted.
  const client = useQueryClient();
  const ordersLine = first ? planning : null;
  useLayoutEffect(() => showOrdersLinePlanning(client, ordersLine), [client, ordersLine]);
  useLayoutEffect(() => () => showOrdersLinePlanning(client, null), [client]);
  const dated = useQuery({
    queryKey: ['calendar', 'orders', first?.context.planId, dates],
    enabled: !!dates && !!first && !planning && view === 'table',
    queryFn: async () => {
      if (!dates || !first) return [];
      const due: BoardTab =
        dates.from <= first.context.planningDate
          ? 'due_now'
          : dates.from <= addDays(first.context.planningDate, 7)
            ? 'next_7_days'
            : 'later';
      const items: BoardRow[] = [];
      for (const group of [due, 'released'] as BoardTab[]) {
        let cursor: string | undefined;
        do {
          const answer = await getBoard({ tab: group, limit: 500, cursor });
          if (answer.context.planId !== first.context.planId) throw new Error(C.PLAN_CHANGED);
          items.push(
            ...answer.items.filter(
              (r) => r.committedShipDate >= dates.from && r.committedShipDate <= dates.to,
            ),
          );
          cursor = answer.page.nextCursor ?? undefined;
        } while (cursor);
      }
      // The tab's rows and the released ones are read apart: together they are put back in queue order.
      return items.sort((a, b) => a.position - b.position);
    },
  });
  const tabRows = failed ? [] : dates ? (dated.data ?? []) : (q.data?.pages.flatMap((p) => p.items) ?? []);
  // A search or a filter reads every page of the tab, as "Show the other" does, so no order is missed for being on a
  // page not read yet; the rows it finds are shown in queue order, none folded.
  const needle = search.trim().toLowerCase();
  const state = tab === 'released' ? '' : stateFilter;
  const filtering = needle !== '' || state !== '';
  const readingRest = filtering && !dates && !failed && !planning && q.hasNextPage;
  useEffect(() => {
    if (readingRest && !q.isFetchingNextPage) void q.fetchNextPage();
  });
  const rows = filtering
    ? tabRows.filter(
        (r) => (!needle || r.customerName.toLowerCase().includes(needle)) && (!state || r.state === state),
      )
    : tabRows;
  const tabTotal = first && !planning ? first.tabs[tab] : null;

  const selectedRow = rows.find((row) => row.orderId === selectedOrderId);
  // An address that names an order the board has not drawn is asked about once (the answer's window reads the same):
  // when the plan does not hold it, the board says so rather than showing itself as if nothing were asked.
  const unknownAsked = useQuery({
    queryKey: keys.orderEvidence(selectedOrderId ?? ''),
    queryFn: () => getOrderEvidence(selectedOrderId!),
    enabled: !!selectedOrderId && !!first && !planning && !tabRows.some((r) => r.orderId === selectedOrderId),
  });
  const notInPlan =
    !!selectedOrderId && unknownAsked.error instanceof ApiError && unknownAsked.error.status === 404;
  useEffect(() => {
    onSelectedRow?.(selectedRow ?? null);
  }, [selectedRow, onSelectedRow]);

  const route = usePackingRoute(
    (releases.data?.items ?? []).some((r) => r.state === 'released' && needsReadyRoute(r.packingTask)),
  );
  const releasesHolder = useReleasesHeld();
  const packing: PackingByRelease = new Map(
    (releases.data?.items ?? []).map((r) => [
      r.releaseId,
      {
        held:
          // A row has no "Read again" beside it: it keeps the action's own line, and the banner says the rest.
          releasesHolder && (releasesHolder.only === null || releasesHolder.only === r.releaseId)
            ? releasesHolder.plain
            : null,
        task: r.packingTask.workflowTaskId ?? r.packingTask.packingTaskId,
        state: r.packingTask.state,
        startedAt: r.packingStartedAt ?? null,
        beingMade: packingBeingMade(r.packingTask, route),
      },
    ]),
  );

  useEffect(() => {
    if (selectedOrderId) storeSelection(selectedOrderId);
  }, [selectedOrderId]);

  const planId = first?.context.planId;
  const planningDate = first?.context.planningDate;
  const openOrders = first?.summary.openOrders;
  const runOut = first?.runOut ?? undefined;
  useEffect(() => {
    if (!onBoardView) return;
    onBoardView(planId !== undefined && openOrders !== undefined ? { planId, openOrders, runOut } : null);
  }, [onBoardView, planId, openOrders, runOut]);

  // A first visit selects the start order once the board and the workspace have answered. The page is not scrolled to
  // its row: the page opens at its top, with the shortages and the orders' line in view, whatever the shortage's state.
  // A selection made before that (a click, an address) wins.
  const loaded = !!first;
  useEffect(() => {
    if (!firstVisit || started.current || !startOrderId || !loaded || tab !== 'due_now') return;
    if (holdFirstSelection && selectedOrderId === null) return;
    started.current = true;
    if (selectedOrderId !== null) return;
    onSelectOrder(startOrderId);
  }, [firstVisit, startOrderId, loaded, tab, selectedOrderId, onSelectOrder, holdFirstSelection]);

  // The row of the order asked for, once it is drawn: brought into view where the panel stands beside the board (below
  // it, the panel is what the window moves to).
  const rowShown = useRef(false);
  useEffect(() => {
    if (!asked || rowShown.current || tab !== asked.tab) return;
    const row = tableBox.current?.querySelector<HTMLElement>(`tr[data-order-id="${asked.orderId}"]`);
    if (!row) return;
    rowShown.current = true;
    endRowAsked();
    if (window.matchMedia?.(PANEL_BESIDE_BOARD).matches) row.scrollIntoView?.({ block: 'center' });
  });

  useEffect(() => {
    if (!bannerIntoView.current) return;
    // Once the banner shows a release (its "Packing list" is drawn), it is brought into view if it is not already.
    const banner = bannerBox.current?.querySelector<HTMLElement>('[data-testid="released-banner"]');
    if (!banner?.querySelector('[data-testid^="released-packing-list-"]')) return;
    bannerIntoView.current = false;
    const box = banner.getBoundingClientRect();
    if (box.top < 0 || box.bottom > window.innerHeight) banner.scrollIntoView?.({ block: 'nearest' });
  });

  useEffect(() => {
    const position = focusAfterFold.current;
    if (position === null) return;
    // An effect of an earlier render can run before the opened rows are drawn: wait for the row before moving focus.
    const target = tableBox.current?.querySelector<HTMLElement>(
      `[data-testid="order-row-${position}"] input, [data-testid="order-row-${position}"] a`,
    );
    if (!target) return;
    focusAfterFold.current = null;
    target.focus();
  });

  // "Show the other N": every page of the tab still unread, one after another, as one press.
  const readRest = async () => {
    let more = q.hasNextPage;
    while (more) {
      const next = await q.fetchNextPage();
      if (next.isError) return;
      more = next.hasNextPage;
    }
  };

  const lines = foldRows(rows, {
    // On a phone, where each order is a card, the ready run folds from the first card, so the first orders that are
    // not ready stand within the first screens. So it does at every width on a tab that holds the order the tour starts
    // from, so that order's row is on the first screen of a laptop.
    kept: phone || (!!startOrderId && rows.some((r) => r.orderId === startOrderId)) ? 0 : undefined,
    open: !!dates || open.has(tab) || filtering,
    selectedOrderId,
    runOut: first?.runOut,
    released: tab === 'released',
  });
  // The ticked orders the table does not draw now (another tab, a search, a filter, a day, the calendar): the bar of the
  // ticked orders says how many, so none is released unseen.
  const tableDrawn =
    view === 'table' &&
    !!first &&
    !planning &&
    !(dates && (dated.isError || dated.isPending)) &&
    rows.length > 0;
  const drawnIds = new Set(
    tableDrawn ? lines.flatMap((line) => (line.kind === 'row' ? [line.row.orderId] : [])) : [],
  );
  const away = ticksAway(releaseSelection.values(), tab, drawnIds);
  useEffect(() => {
    setTicksAway(away);
  });
  const showThem = (firstPosition: number) => {
    focusAfterFold.current = firstPosition;
    setOpen((s) => new Set(s).add(tab));
  };

  const body =
    starting && !first ? (
      <Starting onRetry={() => void q.refetch()} testId="board-starting" />
    ) : failed ? (
      <BoardError error={q.isError ? q.error : planError} onRetry={() => void q.refetch()} />
    ) : !first ? (
      stillWaiting(q) ? (
        <StillWaiting readKeys={[drawnKey]} testId="board-still-waiting" />
      ) : (
        <LoadingRows first={!!headlineSlot} />
      )
    ) : planning ? (
      // After the reader's own receipt or release, until the board is read again, its rows are those of the plan before:
      // none is shown. The tour's first step still stands here.
      <div data-kit-tour="board-queue">
        <Text py="sm" data-testid="board-planning">
          {heldLine}
        </Text>
        <ReadAgain readKey={drawnKey} testId="board-planning-read-again" always={keptUnread} />
      </div>
    ) : dates && dated.isError ? (
      <>
        <Text role="alert">{C.DAY_NOT_READ}</Text>
        <Button onClick={() => void dated.refetch()}>{W.READ_AGAIN}</Button>
      </>
    ) : dates && dated.isPending ? (
      <LoadingRows />
    ) : rows.length === 0 && filtering ? (
      <div data-kit-tour="board-queue" />
    ) : rows.length === 0 ? (
      // The tour's first step stands here too once every order of the tab is released. Once every order due now is
      // released, the Due now tab says so and gives their packing lists, rather than an empty tab.
      <div data-kit-tour="board-queue">
        {tab === 'due_now' && !dates && dueNowDone(first.summary.dueNow) ? (
          <DoneTab dueNow={first.summary.dueNow} released={first.tabs.released} onTab={chooseTab} />
        ) : (
          <Text py="sm">{W.NO_ORDERS_IN_TAB}</Text>
        )}
      </div>
    ) : (
      <div ref={tableBox} data-kit-tour="board-queue">
        <ScrollTable minWidth={940}>
          <Table aria-label={W.ORDERS} highlightOnHover verticalSpacing={4} className="app-board">
            <TableHead
              select={{
                drawn: lines.flatMap((line) => (line.kind === 'row' ? [line.row] : [])),
                ticked: releaseSelection,
                onToggleRelease,
              }}
            />
            <Table.Tbody>
              {lines.map((line) => {
                if (line.kind === 'runOut')
                  return <RunOutLine key={`run-out-${line.runOut.partId}`} line={line} />;
                if (line.kind === 'fold')
                  return <FoldLine key={`fold-${line.first}`} line={line} onShow={showThem} />;
                const r = line.row;
                return (
                  <OrderRow
                    key={r.orderId}
                    row={r}
                    selected={r.orderId === selectedOrderId}
                    isStart={r.orderId === startOrderId}
                    startMark={startMark}
                    ticked={releaseSelection.has(r.orderId)}
                    onToggleRelease={onToggleRelease}
                    onShowOrder={(event, orderId) => {
                      event.preventDefault();
                      (onShowOrder ?? onSelectOrder)(orderId);
                    }}
                    onWhyNot={(event, orderId) => {
                      event.preventDefault();
                      (onWhyNot ?? onSelectOrder)(orderId);
                    }}
                    planningDate={planningDate}
                    shortages={shortages.data?.items}
                    packing={packing}
                    timeZone={timeZone}
                    lastDay={info.data?.rules.shelfLifeLastDay}
                  />
                );
              })}
            </Table.Tbody>
          </Table>
        </ScrollTable>
        {!dates && !filtering && q.hasNextPage && tabTotal !== null ? (
          <Group gap="sm" mt="sm" data-testid="board-shown-of">
            <Text size="sm">{B.shownOf(tabRows.length, tabTotal)}</Text>
            <Button variant="default" onClick={() => void readRest()} loading={q.isFetchingNextPage}>
              {B.showRest(Math.max(0, tabTotal - tabRows.length))}
            </Button>
          </Group>
        ) : null}
      </div>
    );

  // The headline is drawn as the first line of the page's first card where the page has that place, and beside the
  // Orders heading where the board is shown without it.
  // Until the board's first answer, the headline's place on the first card says what is being read, while the
  // table's frame stands below; the headline takes that place when the answer comes.
  const firstRead = !first && !failed && !(starting && !first) && !stillWaiting(q);
  const headline = first ? (
    <DueNowLine
      answer={first}
      planning={planning}
      line={heldLine}
      readKey={drawnKey}
      readAgainAlways={keptUnread}
    />
  ) : firstRead && headlineSlot ? (
    <ReadingLine />
  ) : null;
  return (
    <div className="app-orders">
      <Paper
        component="section"
        aria-labelledby={headingId}
        data-kit-tour="board"
        withBorder
        radius="md"
        className="app-region"
      >
        {/* Once a receipt is recorded, the tour's seventh step shows the orders' heading and the lines under it. */}
        <div data-kit-tour={received ? RECEIPT_TARGET : undefined}>
          <div className="board-head">
            <Title order={2} id={headingId} className="app-h2" tabIndex={-1} data-testid="board-heading">
              {W.ORDERS}
            </Title>
            {headline && headlineSlot ? createPortal(headline, headlineSlot) : headline}
            <span className="board-head-end">
              {first && !planning ? (
                <Text span size="xs" c="dimmed" className="board-plan">
                  <PlanLine answer={first} timeZone={timeZone} />
                </Text>
              ) : null}
              <Group
                gap={0}
                role="group"
                aria-label={C.ORDER_VIEW}
                wrap="nowrap"
                className="board-view-switch"
              >
                <Button
                  size="compact-sm"
                  variant="default"
                  aria-pressed={view === 'table'}
                  onClick={() => setView('table')}
                >
                  {C.TABLE}
                </Button>
                <Button
                  size="compact-sm"
                  variant="default"
                  aria-pressed={view === 'calendar'}
                  onClick={() => {
                    // Turned on, the calendar is brought into view once drawn when it starts out of sight.
                    askToSeeCalendar();
                    setView('calendar');
                  }}
                >
                  {C.CALENDAR}
                </Button>
              </Group>
            </span>
          </div>
          {first && !planning ? (
            <AllDatesLine answer={first} />
          ) : firstRead && headlineSlot ? (
            <SummaryWait of="line" />
          ) : null}
        </div>
        {notInPlan ? (
          <Alert
            color="yellow"
            role="status"
            icon={<IconAlertTriangle size={18} aria-hidden />}
            title={B.NOT_IN_PLAN}
            my={6}
            py={6}
            data-testid="board-not-in-plan"
          />
        ) : null}
        {/* The three due cards hold the plan's figures: none until the board is read again after his own change. Each
            is the tab it looks like. */}
        {first && !planning ? (
          <DueCards answer={first} tab={tab} onTab={chooseTab} />
        ) : firstRead && headlineSlot ? (
          <SummaryWait of="boxes" />
        ) : null}
        <Tabs
          value={tab}
          onChange={(v) => {
            if (v) chooseTab(v as BoardTab);
          }}
          keepMounted={false}
          className="board-tabs"
        >
          <div className="board-tabs-row">
            <Tabs.List ref={tabList} aria-label={W.BOARD_TABS_LABEL}>
              {TABS.map((t) => (
                // Its name is its visible words and its count; on a phone, where it shows its short name, the whole
                // name with the count, which holds the words shown. Home and End choose the first and the last tab, as
                // the arrows choose the next one; the tabs move the focus there themselves.
                <Tabs.Tab
                  key={t}
                  value={t}
                  data-testid={`board-tab-${t}`}
                  aria-label={
                    phone
                      ? `${W.TAB_WORDS[t]}${first && !planning ? ` ${count(first.tabs[t])}` : ''}`
                      : undefined
                  }
                  onKeyDown={(e) => {
                    if (e.key === 'Home') chooseTab(TABS[0]);
                    else if (e.key === 'End') chooseTab(TABS[TABS.length - 1]);
                  }}
                >
                  {/* On a phone the short name, so the four tabs and their counts fit across the screen. */}
                  {phone ? B.TAB_SHORT[t] : W.TAB_WORDS[t]}{' '}
                  {/* The Released tab counts a state, in its colour; the others count a due group of every state. */}
                  <Text
                    span
                    c="dimmed"
                    fw={500}
                    className="board-tab-count"
                    data-state={
                      t === 'released' && first && !planning && first.tabs[t] > 0 ? 'released' : undefined
                    }
                  >
                    {first && !planning ? count(first.tabs[t]) : ''}
                  </Text>
                </Tabs.Tab>
              ))}
            </Tabs.List>
            {view === 'table' ? (
              <div className="board-find" data-testid="board-find">
                <TextInput
                  size="xs"
                  className="board-search"
                  aria-label={B.SEARCH_LABEL}
                  placeholder={phone ? B.SEARCH_PLACEHOLDER_SHORT : B.SEARCH_PLACEHOLDER}
                  leftSection={<IconSearch size={14} aria-hidden />}
                  value={search}
                  onChange={(e) => setSearch(e.currentTarget.value)}
                  type="search"
                  data-testid="board-search"
                />
                {tab !== 'released' ? (
                  <NativeSelect
                    size="xs"
                    className="board-state-filter"
                    aria-label={B.STATE_FILTER_LABEL}
                    value={stateFilter}
                    // The state chosen wears its mark when closed: its icon and its word in its colour (board.css).
                    leftSection={stateFilter ? STATE_ICONS[stateFilter](14) : undefined}
                    wrapperProps={{ 'data-state': stateFilter || undefined }}
                    onChange={(e) => setStateFilter(e.currentTarget.value as OrderState | '')}
                    data={[
                      { value: '', label: B.ALL_STATES },
                      ...FILTER_STATES.map((st) => ({ value: st, label: W.STATE_WORDS[st] })),
                    ]}
                    data-testid="board-state-filter"
                  />
                ) : null}
                {filtering ? (
                  <CloseButton
                    size="sm"
                    aria-label={B.CLEAR_SEARCH}
                    onClick={() => {
                      setSearch('');
                      setStateFilter('');
                    }}
                    data-testid="board-find-clear"
                  />
                ) : null}
              </div>
            ) : null}
          </div>
          <Tabs.Panel value={tab}>
            {/* The Released tab lists what has left the queue: the two definitions are about the queue, not it. */}
            {tab !== 'released' ? (
              <Text size="sm" className="board-definitions" data-testid="board-definitions">
                <span className="board-definition">
                  <strong>Ready:</strong> {W.READY_DEFINITION}
                </span>{' '}
                <span className="board-definition">
                  <strong>Queue:</strong> {W.queueDefinition(info.data?.rules.priorityRule)}
                </span>
              </Text>
            ) : null}
            {tab === 'released' && !failed ? (
              <div ref={bannerBox}>
                <ReleasedBanner timeZone={timeZone} />
              </div>
            ) : null}
            {filtering && view === 'table' && tabTotal !== null && (!dates || dated.isSuccess) ? (
              <Text size="sm" className="board-find-line" role="status" data-testid="board-find-line">
                {readingRest
                  ? B.READING_REST
                  : dates
                    ? // A day picked on the calendar narrows the table to that day: the count is of its orders.
                      B.matchingDay(
                        rows.length,
                        tabRows.length,
                        C.dayRange(shortDate(dates.from), shortDate(dates.to)),
                      )
                    : B.matching(rows.length, tabTotal)}
              </Text>
            ) : null}
            {view === 'calendar' && calendarPlan && !planning ? (
              <CalendarPanel
                planId={calendarPlan.planId}
                tab={tab}
                loading={<LoadingRows />}
                onShowOrder={(orderId) => (onShowOrder ?? onSelectOrder)(orderId)}
                onShow={(range) => {
                  setDates(range);
                  setTab(
                    range.from <= calendarPlan.planningDate
                      ? 'due_now'
                      : range.from <= addDays(calendarPlan.planningDate, 7)
                        ? 'next_7_days'
                        : 'later',
                  );
                  setView('table');
                }}
              />
            ) : (
              <>
                {dates && (
                  <Button
                    variant="default"
                    my="sm"
                    ref={dateControl}
                    onClick={() => {
                      setDates(null);
                      // The chip goes with the filter: the keyboard's place moves to the tab it filtered.
                      tabList.current?.querySelector<HTMLElement>('[aria-selected="true"]')?.focus();
                    }}
                  >
                    {/* Its name is its visible words and what pressing it does, read as one phrase. */}
                    <VisuallyHidden component="span">
                      {C.due(C.dayRange(shortDate(dates.from), shortDate(dates.to)))}
                      {C.CLEAR_FILTER}
                    </VisuallyHidden>
                    <span aria-hidden="true">
                      {C.due(C.dayRange(shortDate(dates.from), shortDate(dates.to)))} ×
                    </span>
                  </Button>
                )}
                {body}
              </>
            )}
          </Tabs.Panel>
        </Tabs>
        {/* The bar of the ticked orders stands here, after the table: the Release region draws it while any is ticked. */}
        <div ref={setSelectionSlot} className="selection-slot" data-testid="selection-slot" />
      </Paper>
    </div>
  );
}
