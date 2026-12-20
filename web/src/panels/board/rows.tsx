// The board's lines: the head of the table, an order's row, the folded run of rows and the line where a short part's
// usable units run out. Each order row keeps one height whatever it holds, and the fold and the run-out line sit on the
// same grid as their own kind of row (board.css). Each state is drawn in its own colour with its icon and its word.
import { Anchor, Badge, Button, Checkbox, Group, Table, Text } from '@mantine/core';
import {
  IconAlertTriangle,
  IconChevronDown,
  IconChevronRight,
  IconCircleCheck,
  IconHourglassLow,
  IconPackage,
} from '@tabler/icons-react';
import { useEffect, useRef, type HTMLAttributes, type MouseEvent, type ReactNode, type Ref } from 'react';
import { actionTime, cellDate, count } from '@/api/format';
import type { BoardRow, NextAction as NextActionId, OrderState, PackingState, Shortage } from '@/api/types';
import * as W from '@/api/words';
import { Hint } from '@/kit/components/Hint';
import { packingListHref } from '@/routes';
import { DueDate } from './DueDate';
import { QueueBreakMark, breakpointParts } from './QueueBreakMark';
import { dueCell } from './dueWords';
import type { BoardLine } from './fold';
import { rowMarkText } from './markWords';
import { canTick, rowsToToggle, shownTicks, tickableShown } from './selectShown';
import * as B from './words';

/** Each state's icon; its colour comes from the kit's state tokens through `data-state` (board.css). */
export const STATE_ICONS: Record<OrderState, (size: number) => ReactNode> = {
  ready: (size) => <IconCircleCheck size={size} aria-hidden />,
  short: (size) => <IconAlertTriangle size={size} aria-hidden />,
  no_lasting_stock: (size) => <IconHourglassLow size={size} aria-hidden />,
  released: (size) => <IconPackage size={size} aria-hidden />,
};

export const notReady = (state: OrderState) => state === 'short' || state === 'no_lasting_stock';

/** The class of each column, which sets its width (board.css), in the order of the words' columns. */
const COLUMN_CLASS: Record<(typeof W.COLUMNS)[number], string> = {
  Select: 'board-col-select',
  Queue: 'board-col-queue',
  Store: 'board-col-store',
  Baskets: 'board-col-baskets',
  'Committed ship date': 'board-col-date',
  State: 'board-col-state',
  'Blocking ingredient': 'board-col-blocking',
  'Next action': 'board-col-next',
};

export interface SelectShownProps {
  /** The orders the table draws. */
  drawn: readonly BoardRow[];
  /** Every ticked order, those the table does not draw included. */
  ticked: ReadonlyMap<string, BoardRow>;
  onToggleRelease(row: BoardRow): void;
}

/**
 * The box over the rows' tick boxes: one press ticks every order shown that can be ticked, a press with all of them
 * ticked unticks them, and with only some ticked it shows the mixed state and a press ticks the rest. Its name carries
 * the count; with no such order shown it is disabled and says so.
 */
function SelectShown({ drawn, ticked, onToggleRelease }: SelectShownProps) {
  const tickable = tickableShown(drawn);
  const state = shownTicks(tickable, ticked);
  const name = tickable.length ? B.selectShown(tickable.length) : B.NONE_SELECTABLE_SHOWN;
  const box = useRef<HTMLInputElement>(null);
  // The browser tells a screen reader "mixed" from the box's own property, which no attribute sets.
  useEffect(() => {
    if (box.current) box.current.indeterminate = state === 'some';
  }, [state]);
  return (
    <Hint label={name} focusable={false} describes={false}>
      <label className="board-tick board-tick-shown">
        <Checkbox
          ref={box}
          aria-label={name}
          data-testid="select-shown"
          checked={state === 'all'}
          indeterminate={state === 'some'}
          disabled={tickable.length === 0}
          onChange={() => rowsToToggle(tickable, ticked).forEach(onToggleRelease)}
        />
      </label>
    </Hint>
  );
}

/** The table's heading row. Where it is given the rows drawn, the Select column's heading holds the box for them all. */
export function TableHead({ select }: { select?: SelectShownProps }) {
  return (
    <Table.Thead>
      <Table.Tr>
        {W.COLUMNS.map((c) => (
          <Table.Th
            key={c}
            scope="col"
            className={COLUMN_CLASS[c]}
            // With the box in the tick column's heading, the word Queue starts at its own column (board.css).
            ta={c === 'Baskets' || (c === 'Queue' && !select) ? 'right' : undefined}
            // The column keeps its one-word name, whatever the box in its heading is named.
            aria-label={c === 'Select' && select ? c : undefined}
          >
            {c === 'Select' ? (
              <>
                <span className="app-sr">{c}</span>
                {select ? <SelectShown {...select} /> : null}
              </>
            ) : (
              <span className="board-th">{c}</span>
            )}
          </Table.Th>
        ))}
      </Table.Tr>
    </Table.Thead>
  );
}

/**
 * The mark of the question "Why not?", on the button; the sentence that tells the reader to press it carries the same
 * mark (app.css). It is drawn by the style sheet, so the button's text stays "Why not?" and its name begins with it.
 */
export function QuestionMark() {
  return <span className="app-question-mark" aria-hidden />;
}

/** The Next action a Released row takes from its release's packing task. */
const PACKING_ACTION: Partial<Record<PackingState, NextActionId>> = {
  pending: 'packing_pending',
  open: 'packing_open',
  started: 'packing_started',
};

export type PackingByRelease = Map<
  string,
  { task: string; state: PackingState; startedAt: string | null; beingMade: boolean; held: string | null }
>;

/** The Next action cell: words, or the link to the row's shortage where it has one to open. */
function NextAction({
  row,
  shortages,
  packing,
  timeZone,
  lastDay,
}: {
  row: BoardRow;
  shortages: Shortage[] | undefined;
  packing: PackingByRelease;
  timeZone: string | undefined;
  lastDay: W.LastDay | undefined;
}) {
  if (row.nextAction === 'decide_shortage' || row.nextAction === 'action_outstanding') {
    // Until the shortage list has answered the cell names the action and offers nothing to press.
    if (!shortages) return <>{W.SEE_THE_SHORTAGE}</>;
    const partId = row.primaryBlocker?.partId;
    const episode = shortages.find((s) => s.partId === partId && s.state !== 'resolved');
    if (!episode)
      return (
        <Text span size="sm" c="dimmed">
          {W.NO_SHORTAGE_OPEN}
        </Text>
      );
    return (
      <Anchor href={`#/shortages/${encodeURIComponent(episode.episodeId)}`} size="sm" className="board-link">
        {W.SEE_THE_SHORTAGE}
      </Anchor>
    );
  }
  const release = row.releaseId ? packing.get(row.releaseId) : undefined;
  // From the reader's own press on this release's packing task until it is read again: the press's own line.
  if (release?.held) return <>{release.held}</>;
  // A packing task the product did not accept is still pending in the row's own words: the release says it was not sent.
  // It is sent again from the banner or the packing list, not from each of the release's rows.
  if (release?.state === 'failed' && row.releaseId) return <>{W.PACKING_NOT_SENT}</>;
  // A Released row's packing follows the release as the banner reads it, so the two agree while the board's own
  // answer is read again.
  const action =
    release && row.nextAction.startsWith('packing_')
      ? (PACKING_ACTION[release.state] ?? row.nextAction)
      : row.nextAction;
  const started = release?.startedAt && timeZone ? actionTime(release.startedAt, timeZone) : null;
  const words = W.nextActionWords(action, {
    lastingTo: cellDate(row.expiryBoundary),
    lastDay,
    packingTask: release?.task ?? null,
    packingStarted: started,
  });
  // A released order whose packing has not started: the banner says once where the release's packing task stands, so
  // the row's next step is the release's packing list, the same link on each of its rows. Once the product has given
  // the task its number, the number follows, small and grey, and the whole sentence is kept for a reader of words.
  if ((action === 'packing_pending' || action === 'packing_open') && row.releaseId && !started)
    return (
      <span className="board-next-packing">
        <Anchor href={packingListHref(row.releaseId)} size="sm" data-testid={`next-packing-${row.position}`}>
          {W.PACKING_LIST}
        </Anchor>
        {action === 'packing_open' && release?.task && !release.beingMade ? (
          <>
            <span className="app-sr">{words}</span>
            <span className="board-next-task" aria-hidden="true" data-testid={`next-task-${row.position}`}>
              {W.taskShort(release.task)}
            </span>
          </>
        ) : null}
      </span>
    );
  return started ? (
    <Hint label={W.ACTION_TIME_TITLE}>
      <span>{words}</span>
    </Hint>
  ) : (
    <>{words}</>
  );
}

/**
 * The line under the row where a short part's usable units run out: the queue's breakpoint. A fine rule crosses the
 * table there, the breakpoint's mark stands in the queue's column, and the first sentence, which names the place,
 * stands in a pill; the rest of the line follows it. Read aloud, the line is the same sentence whole.
 */
export function RunOutLine({ line }: { line: Extract<BoardLine, { kind: 'runOut' }> }) {
  const r = line.runOut;
  const words = W.runOutLine(r.partName, r.position, r.usableUnits);
  const parts = breakpointParts(words);
  return (
    <Table.Tr data-testid={`run-out-${r.partId}`} className="board-run-out">
      <Table.Td colSpan={W.COLUMNS.length}>
        <span className="board-run-out-text">
          <span className="board-line-icon board-break-gutter">
            <QueueBreakMark />
          </span>
          {parts ? (
            <span className="board-break-words">
              <span className="board-break-pill">{parts.head}</span>
              <span className="app-sr">{parts.mark.trim()}</span> {parts.rest}
            </span>
          ) : (
            words
          )}
        </span>
      </Table.Td>
    </Table.Tr>
  );
}

/** A folded run of rows, by the queue positions it holds, with the button that shows them. */
export function FoldLine({
  line,
  onShow,
}: {
  line: Extract<BoardLine, { kind: 'fold' }>;
  onShow(firstPosition: number): void;
}) {
  return (
    <Table.Tr
      data-testid={`fold-${line.first}-${line.last}`}
      className="board-fold"
      data-released={line.released || undefined}
    >
      <Table.Td colSpan={W.COLUMNS.length}>
        <Group gap={0} wrap="nowrap" className="board-fold-content">
          <span className="board-line-icon">
            <IconChevronDown size={16} aria-hidden className="app-dim" />
          </span>
          <Text size="sm" fw={600} className="board-fold-words">
            {line.released
              ? W.releasedFoldLine(line.count, line.baskets)
              : B.foldRange(line.first, line.last, line.count)}
          </Text>
          <Button size="compact-xs" variant="default" onClick={() => onShow(line.first)}>
            {W.SHOW_THEM}
          </Button>
        </Group>
      </Table.Td>
    </Table.Tr>
  );
}

/**
 * An order's state as a pill in the state's colour, with its icon and its word. Whatever else it is given (a
 * tooltip's ref and pointer handlers) goes to the pill itself.
 */
export function StateBadge({
  state,
  ...rest
}: { state: OrderState; ref?: Ref<HTMLDivElement> } & HTMLAttributes<HTMLDivElement>) {
  return (
    <Badge
      {...rest}
      variant="light"
      radius="xl"
      tt="none"
      leftSection={STATE_ICONS[state](14)}
      className="state-badge"
      data-state={state}
    >
      {W.STATE_WORDS[state]}
    </Badge>
  );
}

export interface OrderRowProps {
  row: BoardRow;
  selected: boolean;
  isStart: boolean;
  startMark: 'shown' | 'room' | 'none';
  ticked: boolean;
  onToggleRelease(row: BoardRow): void;
  /** The store's name pressed. */
  onShowOrder(event: MouseEvent, orderId: string): void;
  /** "Why not?" pressed. */
  onWhyNot(event: MouseEvent, orderId: string): void;
  planningDate: string | undefined;
  shortages: Shortage[] | undefined;
  packing: PackingByRelease;
  timeZone: string | undefined;
  /** The workspace's reading of the shelf life's last day, for the words of a row whose stock expires too soon. */
  lastDay?: W.LastDay;
}

export function OrderRow({
  row: r,
  selected,
  isStart,
  startMark,
  ticked,
  onToggleRelease,
  onShowOrder,
  onWhyNot,
  planningDate,
  shortages,
  packing,
  timeZone,
  lastDay,
}: OrderRowProps) {
  const b = r.primaryBlocker;
  const due = dueCell(r.committedShipDate, planningDate, r.state === 'released');
  const mark = rowMarkText(r, lastDay);
  return (
    <Table.Tr
      data-testid={`order-row-${r.position}`}
      data-order-id={r.orderId}
      data-state={r.state}
      aria-selected={selected ? 'true' : undefined}
      className={selected ? 'board-row-selected' : undefined}
    >
      <Table.Td className="board-col-select">
        {canTick(r) ? (
          // The box's own label around it: on a touch screen it is a finger wide and high, and a tap anywhere in it ticks.
          <label className="board-tick">
            <Checkbox
              aria-label={W.selectLabel(r.position, r.customerName)}
              data-testid={`select-order-${r.position}`}
              checked={ticked}
              onChange={() => onToggleRelease(r)}
            />
          </label>
        ) : null}
      </Table.Td>
      <Table.Td ta="right" className="app-num board-col-queue" c="dimmed" data-label={W.COLUMNS[1]}>
        {r.position}
      </Table.Td>
      <Table.Td fw={600} className="board-col-store">
        <span className="board-store">
          <a
            href={`#/orders/${encodeURIComponent(r.orderId)}`}
            onClick={(event) => onShowOrder(event, r.orderId)}
            className="board-store-name"
          >
            {r.customerName}
          </a>
          {isStart && startMark !== 'none' ? (
            // "Start here" is a button: pressed, it opens this order's window, as its "Why not?" does. While it only
            // holds its room (hidden until the board's answers are in) it is out of the keyboard's way.
            <Hint label={W.START_HERE_TITLE} focusable={startMark === 'shown'}>
              <button
                type="button"
                className="board-start"
                data-testid="start-here"
                data-shown={startMark === 'shown' || undefined}
                aria-hidden={startMark === 'room' || undefined}
                tabIndex={startMark === 'shown' ? 0 : -1}
                style={startMark === 'room' ? { visibility: 'hidden' } : undefined}
                onClick={(event) => onWhyNot(event, r.orderId)}
              >
                <IconChevronRight size={14} stroke={2.5} aria-hidden />
                {W.START_HERE}
              </button>
            </Hint>
          ) : null}
        </span>
      </Table.Td>
      <Table.Td ta="right" className="app-num board-col-baskets" data-label={W.COLUMNS[3]}>
        {count(r.remainingBaskets)}
      </Table.Td>
      <Table.Td
        className="app-nowrap board-col-date"
        data-label={W.COLUMNS[4]}
        data-when={due.when ?? undefined}
      >
        <DueDate cell={due} committedShipDate={r.committedShipDate} position={r.position} />
      </Table.Td>
      <Table.Td
        className="board-col-state"
        aria-label={notReady(r.state) ? W.STATE_WORDS[r.state] : undefined}
      >
        <span className="board-state">
          {/* The mark explains itself to a pointer and a tap, with no tab stop of its own: by keyboard and to a screen
              reader the same note comes with the row's Why not?, or the state's word is all there is to say. */}
          <Hint
            label={mark}
            focusable={false}
            describes={false}
            position="top-end"
            testId={`state-note-${r.position}`}
          >
            <StateBadge state={r.state} />
          </Hint>
          {notReady(r.state) ? (
            <Hint label={mark} touch={false} position="top-end" testId={`why-not-note-${r.position}`}>
              <Button
                size="compact-xs"
                variant="outline"
                className="board-why-not"
                data-testid={`why-not-${r.position}`}
                data-kit-tour={isStart ? 'why-not' : undefined}
                aria-label={B.whyNotName(r.customerName, r.position, isStart && startMark === 'shown')}
                leftSection={<QuestionMark />}
                onClick={(event) => onWhyNot(event, r.orderId)}
              >
                {W.WHY_NOT}
              </Button>
            </Hint>
          ) : null}
        </span>
      </Table.Td>
      <Table.Td
        className="board-blocking board-col-blocking"
        data-label={W.COLUMNS[6]}
        data-none={b ? undefined : ''}
      >
        {b ? (
          <>
            {b.partName} · <span className="board-cause">{W.CAUSE_WORDS[b.cause]}</span>
            {r.blockerCount > 1 ? ` +${r.blockerCount - 1} more` : ''}
          </>
        ) : (
          <Text span c="dimmed">
            {W.NONE}
          </Text>
        )}
      </Table.Td>
      <Table.Td className="board-next board-col-next" data-label={W.COLUMNS[7]} data-next={r.nextAction}>
        <NextAction row={r} shortages={shortages} packing={packing} timeZone={timeZone} lastDay={lastDay} />
      </Table.Td>
    </Table.Tr>
  );
}
