// The page's header: the mark and name (the way home to the board), the rules the plan was calculated under, the
// humidity's place, the tour's button, and under them one plain line that the page is a demonstration on sample data,
// "Limits" (what the page does not claim, one press away), with the workspace's own line at its end: the demo workspace's
// label, when it was last reset, the reset itself and "How this was calculated". Everything shown is the workspace's
// own answer; until it has answered no rule is shown.
import {
  Fragment,
  useContext,
  useEffect,
  useId,
  useLayoutEffect,
  useRef,
  useState,
  type ReactNode,
  type RefObject,
} from 'react';
import {
  Alert,
  Anchor,
  Box,
  Button,
  Group,
  Loader,
  Popover,
  Table,
  Text,
  Title,
  Tooltip,
  UnstyledButton,
} from '@mantine/core';
import { createPortal } from 'react-dom';
import { useMediaQuery } from '@mantine/hooks';
import { useQuery } from '@tanstack/react-query';
import {
  IconBolt,
  IconCalendarEvent,
  IconChevronDown,
  IconHourglass,
  IconInfoCircle,
  IconListNumbers,
} from '@tabler/icons-react';
import { cellDate, shortDate } from '@/api/format';
import { API_PAGE, getLastDayReadings } from '@/api/client';
import { useContextReady, useGenerationChange, useWorkspaceInfo } from '@/api/hooks';
import type { Context, LastDayReadingsResponse, WorkspaceInfo } from '@/api/types';
import * as W from '@/api/words';
import { BrandMark } from '@/brand';
import {
  Hint,
  HINT_CLASS_NAMES,
  HINT_CLOSE_DELAY,
  HINT_MAX_WIDTH,
  HINT_OPEN_DELAY,
} from '@/kit/components/Hint';
import { usePrefersReducedMotion } from '@/kit/theme';
import { TourContext } from '@/kit/tour/context';
import { onHowAsked, takeHowAsked } from '@/panels/menu/store';
import { TourOffer } from '@/TourOffer';
import { practiceStep, type PracticeStep } from './practiceFit';
import { ResetControl, ResetTime } from './Reset';
import { SchemeSwitch } from './SchemeSwitch';
import {
  API_LINK,
  CHIP_TITLES,
  DEMO_WORKSPACE,
  HOME_LINK_WHERE,
  IN_FORCE,
  LAST_DAY_COLUMNS,
  LAST_DAY_FAILED,
  LAST_DAY_LOADING,
  LAST_DAY_NOTHING_KEPT,
  LAST_DAY_ROWS,
  LAST_DAY_TITLE,
  lastDayLead,
  lastDaySetting,
  LIMITS,
  LIMITS_LEAD,
  lotsOnTheDay,
  MORE,
  NO_LOT,
  nextLotOf,
  ordersAndBaskets,
  PRACTICE_FIRST,
  PRACTICE_LAST,
  PRACTICE_LINE,
  PRACTICE_LINE_READ_ONLY,
  PRACTICE_MIDDLE,
  practiceShort,
  PRIORITY_TOOLTIP,
} from './words';
import './header.css';

/** The items of the rules in force, in the order the header lists them. */
export function rulesInForce(info: WorkspaceInfo): { id: string; text: string }[] {
  const items: { id: string; text: string }[] = [
    {
      id: 'snapshot',
      text: W.snapshotLabel(cellDate(info.context.planningDate)),
    },
    {
      id: 'priority',
      text: W.priorityLabel(info.rules.priorityRule),
    },
    {
      id: 'shelf-life',
      text: W.shelfLifeLabel(info.rules.shelfLifeDays, info.rules.shelfLifeLastDay),
    },
  ];
  if (info.ai.effectiveMode === 'rules') items.push({ id: 'mode', text: W.RULES_MODE });
  if (info.rules.engineVersion)
    items.push({
      id: 'engine',
      text: W.engineLabel(info.rules.engineVersion),
    });
  return items;
}

/**
 * The header's facts: the rules in force less the engine's version, which "How this was calculated" lists with the
 * plan, so the facts and the tour button share one row at the page's usual width.
 */
export const headerChips = (info: WorkspaceInfo) => rulesInForce(info).filter((item) => item.id !== 'engine');

/**
 * Each fact's small mark before its words, so the four are told apart at a glance: monochrome, in the line's own grey,
 * hidden from screen readers (the words say it all), and no taller than the line, so the header keeps its height.
 */
const FACT_ICONS: Record<string, typeof IconBolt> = {
  snapshot: IconCalendarEvent,
  priority: IconListNumbers,
  'shelf-life': IconHourglass,
  mode: IconBolt,
};

function FactIcon({ id }: { id: string }) {
  const Icon = FACT_ICONS[id];
  return Icon ? <Icon size={10} stroke={2} aria-hidden className="header-fact-icon" /> : null;
}

/** A fact's explanation: the priority rule that names the committed ship date has its own, every other fact its sentence. */
const chipHint = (info: WorkspaceInfo, id: string) =>
  id === 'priority' && info.rules.priorityRule === 'committed_placed_id'
    ? PRIORITY_TOOLTIP
    : id === 'shelf-life' && info.rules.shelfLifeLastDay === 'too_soon'
      ? CHIP_TITLES['shelf-life-too-soon']
      : CHIP_TITLES[id];

/**
 * The rules in force as one quiet line of grey text, the facts apart by a dot (drawn by header.css, so it is no word of
 * the list): no fill, no hue and no edge, so the line is read as information and not as four more controls. Each fact
 * is led by its small grey mark and is still a button, underlined with dots, that explains itself in the page's one tooltip on a press, keyboard focus
 * and a tap; the shelf life's also opens both readings of its last day.
 */
function RulesInForce({ info }: { info: WorkspaceInfo }) {
  return (
    <ul className="header-rules" aria-label={W.RULES_IN_FORCE} data-testid="header-rules">
      {headerChips(info).map((item) =>
        item.id === 'shelf-life' ? (
          <ShelfLifeChip key={item.id} info={info} text={item.text} />
        ) : (
          <li key={item.id} className="header-rule" data-testid={`header-rule-${item.id}`}>
            <Hint label={chipHint(info, item.id)} testId={`header-${item.id}-tooltip`}>
              <UnstyledButton className="header-fact" data-testid={`header-fact-${item.id}`}>
                <FactIcon id={item.id} />
                {item.text}
              </UnstyledButton>
            </Hint>
          </li>
        ),
      )}
    </ul>
  );
}

/**
 * The shelf-life chip: a button that opens the two readings of the shelf life's last day side by side. They are worked
 * out by the server only when the chip is opened (GET /rules/last-day), never with the board, and nothing is recorded.
 * The chip's sentence, the reading in force, describes the button at all times and is shown as every other chip's is,
 * in the page's one tooltip on hover and keyboard focus; a tap opens the panel instead, and while the panel is open the
 * tooltip stays shut, so the two never cover each other.
 */
function ShelfLifeChip({ info, text }: { info: WorkspaceInfo; text: string }) {
  const panelId = useId();
  const describedBy = useId();
  const [opened, setOpened] = useState(false);
  // The room under the chip when it is pressed: the panel scrolls inside it rather than running past the screen.
  const [room, setRoom] = useState<number | undefined>(undefined);
  const button = useRef<HTMLButtonElement>(null);
  const hint = chipHint(info, 'shelf-life');
  return (
    <li className="header-rule header-rule-last-day" data-testid="header-rule-shelf-life">
      {/* The chip says its own roles (the button opens a dialog, which it names), so the tooltip between the popover's
          target and the button passes nothing of the popover's to the tooltip's own box. */}
      <Popover
        opened={opened}
        onChange={setOpened}
        position="bottom"
        withArrow
        shadow="md"
        width="min(480px, calc(100vw - 24px))"
        trapFocus={false}
        returnFocus
        withRoles={false}
      >
        <Popover.Target>
          <Tooltip
            label={hint ?? ''}
            disabled={!hint || opened}
            events={{ hover: true, focus: true, touch: false }}
            openDelay={HINT_OPEN_DELAY}
            closeDelay={HINT_CLOSE_DELAY}
            multiline
            maw={HINT_MAX_WIDTH}
            withArrow
            classNames={HINT_CLASS_NAMES}
            data-testid="header-shelf-life-tooltip"
          >
            <UnstyledButton
              className="header-fact header-last-day-open"
              data-testid="header-last-day-open"
              aria-haspopup="dialog"
              aria-expanded={opened}
              aria-controls={panelId}
              aria-describedby={describedBy}
              ref={button}
              onClick={() => {
                const bottom = button.current?.getBoundingClientRect().bottom ?? 0;
                setRoom(Math.max(200, window.innerHeight - bottom - 16));
                setOpened((o) => !o);
              }}
              onKeyDown={(event) => {
                if (event.key === 'Escape' && opened) setOpened(false);
              }}
            >
              <FactIcon id="shelf-life" />
              {text}
            </UnstyledButton>
          </Tooltip>
        </Popover.Target>
        <Popover.Dropdown
          id={panelId}
          role="dialog"
          tabIndex={-1}
          data-testid="header-last-day"
          aria-label={LAST_DAY_TITLE}
          className="header-last-day"
          style={{ maxHeight: room }}
        >
          <Text size="sm" fw={700} mb={4} component="h2" className="header-last-day-title">
            {LAST_DAY_TITLE}
          </Text>
          {opened ? <LastDayReadings /> : null}
        </Popover.Dropdown>
      </Popover>
      {/* The chip's sentence describes its button while the panel is closed too: a hidden copy outside the chip. */}
      {createPortal(
        <span id={describedBy} hidden>
          {hint}
        </span>,
        document.body,
      )}
    </li>
  );
}

/**
 * The two readings, asked for each time the panel opens and kept nowhere once it closes: a decision, a release or a
 * receipt publishes a new plan without changing the workspace's own answer, so a kept answer would speak of an old plan.
 */
function LastDayReadings() {
  const answer = useQuery({
    queryKey: ['rules', 'last-day'],
    queryFn: getLastDayReadings,
    staleTime: 0,
    gcTime: 0,
    retry: false,
  });
  if (answer.isPending)
    return (
      <Group gap="xs" role="status" py={6} data-testid="header-last-day-loading">
        <Loader size="xs" aria-hidden />
        <Text size="sm">{LAST_DAY_LOADING}</Text>
      </Group>
    );
  if (answer.isError || !answer.data)
    return (
      <Alert
        color="red"
        variant="light"
        p="xs"
        role="alert"
        data-testid="header-last-day-error"
        title={LAST_DAY_FAILED}
      >
        <Button size="xs" variant="light" color="red" onClick={() => void answer.refetch()}>
          {W.TRY_AGAIN}
        </Button>
      </Alert>
    );
  return <LastDayTable data={answer.data} />;
}

/**
 * Both readings side by side: the open orders by state under each, the next lot of each lot on the last day, and why.
 * Once orders are released they have a row of their own, the same under both readings, so each column adds up to the
 * open orders after a release as before it.
 */
function LastDayTable({ data }: { data: LastDayReadingsResponse }) {
  const [counts, tooSoon] = data.readings;
  const columns = [counts, tooSoon];
  const rows = columns.some((c) => c.released.orders > 0)
    ? (['ready', 'short', 'noLastingStock', 'released'] as const)
    : (['ready', 'short', 'noLastingStock'] as const);
  const day = cellDate(data.boundary).replace(/^\w+ /, '');
  return (
    <>
      <Text size="sm" mb={6}>
        {lastDayLead(data.shelfLifeDays)}
      </Text>
      <Table
        className="header-last-day-table"
        data-testid="header-last-day-table"
        verticalSpacing={3}
        horizontalSpacing={6}
      >
        <Table.Thead>
          <Table.Tr>
            <Table.Td />
            {columns.map((c) => (
              <Table.Th
                key={c.shelfLifeLastDay}
                scope="col"
                data-in-force={c.inForce || undefined}
                data-testid={`header-last-day-${c.shelfLifeLastDay}`}
              >
                {LAST_DAY_COLUMNS[c.shelfLifeLastDay]}
                {c.inForce ? <span className="header-last-day-in-force">{IN_FORCE}</span> : null}
              </Table.Th>
            ))}
          </Table.Tr>
        </Table.Thead>
        <Table.Tbody>
          {rows.map((row) => (
            <Table.Tr key={row} data-testid={`header-last-day-row-${row}`}>
              <Table.Th scope="row" fw={500}>
                {LAST_DAY_ROWS[row]}
              </Table.Th>
              {columns.map((c) => (
                <Table.Td key={c.shelfLifeLastDay} data-in-force={c.inForce || undefined}>
                  {/* A narrow panel breaks the line between the two figures, never inside one. */}
                  {ordersAndBaskets(c[row].orders, c[row].baskets)
                    .split(' · ')
                    .map((part, i) => (
                      <Fragment key={part}>
                        {i > 0 ? ' · ' : null}
                        <span className="header-last-day-figure">{part}</span>
                      </Fragment>
                    ))}
                </Table.Td>
              ))}
            </Table.Tr>
          ))}
          {data.lotsOnTheLastDay.map((lot) => (
            <Table.Tr key={lot.lotId} data-testid={`header-last-day-lot-${lot.partId}`}>
              <Table.Th scope="row" fw={500}>
                {nextLotOf(lot.partName)}
              </Table.Th>
              {columns.map((c) => {
                const next = lot.nextLot[c.shelfLifeLastDay];
                return (
                  <Table.Td
                    key={c.shelfLifeLastDay}
                    data-in-force={c.inForce || undefined}
                    className="header-last-day-lot"
                  >
                    {next ? next.slice(0, 8) : NO_LOT}
                  </Table.Td>
                );
              })}
            </Table.Tr>
          ))}
        </Table.Tbody>
      </Table>
      <Text size="xs" mt={6} data-testid="header-last-day-lots">
        {lotsOnTheDay(
          day,
          data.lotsOnTheLastDay.map((l) => l.lotId.slice(0, 8)),
        )}
      </Text>
      <Text size="xs" mt={4} data-testid="header-last-day-setting">
        {lastDaySetting(data.shelfLifeLastDay === 'too_soon')}
      </Text>
      <Text size="xs" mt={4} c="dimmed">
        {LAST_DAY_NOTHING_KEPT}
      </Text>
    </>
  );
}

/**
 * The plain line under the rules: a demonstration on sample data, which nothing pressed takes to a real warehouse, and
 * the reset that puts it all back where the workspace has one (a read-only view has none).
 */
export const practiceText = (info: WorkspaceInfo) =>
  info.context.readOnly ? PRACTICE_LINE_READ_ONLY : PRACTICE_LINE;

/**
 * From this width up the header's second line is one row: the practice line gives up its middle sentence and then its
 * last one before the reset, "How this was calculated" and the API link would go to a second row. Below it the line
 * is whole and wraps as it always did.
 */
export const ONE_ROW_NOTICE = '(min-width: 56.25em)';

/**
 * The mark the second line's row carries where it cannot be one row: where not even the practice line's first sentence
 * fits beside the controls (larger text, or a zoom), or in a browser that cannot measure the row. Under it the row
 * takes the form it has below 900 px (header.css): the line on a row of its own with its words wrapping, the controls
 * on the next, so nothing runs past the row's edge.
 */
export const PRACTICE_WRAP = 'data-practice-wrap';

/**
 * How much of the practice line the second line's row has room for, measured on the row as it is drawn: whenever
 * the row or the workspace's line changes size, and again once the web fonts have arrived (they can be narrower or
 * wider than the type drawn before them), the widths of the three sentences are set against the room left beside the
 * icon, "Limits", the colour scheme's switch and the workspace's line. A sentence left out stays in the document, out
 * of sight and out of the reading order, so it can still be measured. The row is always measured in its one-row form:
 * where it wraps, the mark is lifted for the reading and set again in the same task, on the element itself, so nothing
 * is drawn in between.
 */
function usePracticeStep(row: RefObject<HTMLDivElement | null>, text: string | null): PracticeStep {
  const [step, setStep] = useState<PracticeStep>(0);
  useLayoutEffect(() => {
    const el = row.current;
    if (!el || !text) return;
    if (typeof ResizeObserver === 'undefined') {
      // Never measured, so never cut: the row wraps as it does on a narrow screen.
      el.setAttribute(PRACTICE_WRAP, '');
      return () => el.removeAttribute(PRACTICE_WRAP);
    }
    const line = el.querySelector<HTMLElement>('.app-limits-text');
    if (!line) return;
    const measure = () => {
      el.removeAttribute(PRACTICE_WRAP);
      if (!window.matchMedia(ONE_ROW_NOTICE).matches) {
        setStep(0);
        return;
      }
      const style = getComputedStyle(el);
      const room =
        el.clientWidth - (parseFloat(style.paddingLeft) || 0) - (parseFloat(style.paddingRight) || 0);
      const gap = parseFloat(style.columnGap) || 0;
      let beside = 0;
      for (const child of el.children) {
        const width = child === line ? 0 : child.getBoundingClientRect().width;
        if (width > 0) beside += width + gap;
      }
      const widths = [...line.querySelectorAll<HTMLElement>('[data-sentence]')].map(
        (sentence) => sentence.getBoundingClientRect().width,
      );
      const next = practiceStep(room - beside, widths);
      if (next === 'wrap') el.setAttribute(PRACTICE_WRAP, '');
      setStep(next);
    };
    measure();
    const observer = new ResizeObserver(measure);
    observer.observe(el);
    const workspace = el.querySelector('.header-workspace');
    if (workspace) observer.observe(workspace);
    for (const scheme of el.querySelectorAll('.header-scheme')) observer.observe(scheme);
    // The web fonts: measured again once they are ready, and after each later load.
    const fonts: FontFaceSet | undefined = 'fonts' in document ? document.fonts : undefined;
    let live = true;
    const again = () => {
      if (live) measure();
    };
    fonts?.ready.then(again, () => undefined);
    fonts?.addEventListener('loadingdone', again);
    return () => {
      live = false;
      observer.disconnect();
      fonts?.removeEventListener('loadingdone', again);
      el.removeAttribute(PRACTICE_WRAP);
    };
  }, [row, text]);
  return step;
}

/**
 * The practice line as its sentences, so that the one-row header can leave the middle one and then the last one out
 * where the window is too narrow for them. `step` says how many are left out.
 */
function PracticeLine({ info, step }: { info: WorkspaceInfo; step: PracticeStep }) {
  // A row that wraps has room for the whole line, on a row of its own.
  const out = step === 'wrap' ? 0 : step;
  const sentences = [
    { words: PRACTICE_FIRST, out: false },
    { words: PRACTICE_MIDDLE, out: out >= 1 },
    ...(info.context.readOnly ? [] : [{ words: PRACTICE_LAST, out: out >= 2 }]),
  ];
  return (
    <>
      {sentences.map(({ words, out }) => (
        <span
          key={words}
          className="header-practice-sentence"
          data-sentence=""
          data-left-out={out || undefined}
        >
          {words}
        </span>
      ))}
    </>
  );
}

/**
 * "Limits": what the page does not claim, one short control on the header's second line that opens the three limits,
 * so they are there for whoever asks and are not the second thing a newcomer reads.
 */
function LimitsControl() {
  const listId = useId();
  const [opened, setOpened] = useState(false);
  return (
    <Popover
      opened={opened}
      onChange={setOpened}
      position="bottom-start"
      withArrow
      shadow="md"
      width={340}
      trapFocus={false}
      returnFocus
    >
      <Popover.Target>
        <UnstyledButton
          className="header-limits-control"
          data-testid="header-limits-control"
          aria-controls={listId}
          aria-expanded={opened}
          onClick={() => setOpened((o) => !o)}
          // Escape closes the list from the control too, where the focus stays while it is open.
          onKeyDown={(event) => {
            if (event.key === 'Escape' && opened) setOpened(false);
          }}
        >
          {LIMITS}
          <IconChevronDown size={14} aria-hidden className="header-limits-chevron" />
        </UnstyledButton>
      </Popover.Target>
      <Popover.Dropdown data-testid="header-limits-list" id={listId}>
        <Text size="sm" fw={650} mb={4}>
          {LIMITS_LEAD}
        </Text>
        <ul className="header-limits-items">
          {W.LIMITS.map((limit) => (
            <li key={limit}>{limit}</li>
          ))}
        </ul>
      </Popover.Dropdown>
    </Popover>
  );
}

/** What the drawer behind "How this was calculated" is given: whether it is open, and how to close it. */
export interface CalculationDrawerSlot {
  opened: boolean;
  onClose(): void;
}

export interface HeaderProps {
  /**
   * The menu's button: at the start of the second line in place of its icon, or, on a phone, the first thing the open
   * "More" shows; nothing is drawn where none is passed.
   */
  menu?: ReactNode;
  /** The entry to the workflow tasks, put after the rules and before the humidity chip. */
  workflow?: ReactNode;
  /** The humidity chip, put after the rules; nothing is drawn, and no empty chip, until one is passed. */
  humidity?: ReactNode;
  /** The drawer "How this was calculated" opens; the button is drawn only when there is one to open. */
  drawer?: (slot: CalculationDrawerSlot) => ReactNode;
}

function HowCalculated({ drawer, onUse }: { drawer: NonNullable<HeaderProps['drawer']>; onUse(): void }) {
  const [opened, setOpened] = useState(false);
  // The menu's entry asks for what this button opens: the button opens it, as if pressed.
  useEffect(
    () =>
      onHowAsked(() => {
        takeHowAsked();
        setOpened(true);
        onUse();
      }),
    [onUse],
  );
  return (
    <>
      <Anchor
        component="button"
        type="button"
        size="sm"
        underline="hover"
        className="header-how"
        onClick={() => {
          setOpened(true);
          onUse();
        }}
        aria-expanded={opened}
        data-testid="header-how"
      >
        {W.HOW_CALCULATED}
      </Anchor>
      {drawer({ opened, onClose: () => setOpened(false) })}
    </>
  );
}

/**
 * The workspace's own line: a visitor's demo label, the last reset's time, the reset, and the drawer's button.
 * `onUse` is called when one of its buttons or links is used (the reset closes the folded header by its own answer).
 */
function WorkspaceLine({
  context,
  info,
  drawer,
  onUse,
}: {
  context: Context | null;
  info: WorkspaceInfo | undefined;
  drawer: HeaderProps['drawer'];
  onUse(): void;
}) {
  return (
    <Group gap={8} wrap="nowrap" className="header-workspace" data-testid="header-workspace">
      {context?.kind === 'visitor' ? (
        <Hint label={CHIP_TITLES.demo} testId="header-demo-tooltip">
          <span className="header-rule header-demo" data-testid="header-demo">
            {DEMO_WORKSPACE}
          </span>
        </Hint>
      ) : null}
      {info ? <ResetTime info={info} /> : null}
      {context ? <ResetControl context={context} /> : null}
      {drawer ? <HowCalculated drawer={drawer} onUse={onUse} /> : null}
      {/* The API, for whoever looks for it from the board: the instance's own API page, in a new tab. It waits for
          the workspace, so it never stands alone over an empty page. */}
      {context ? (
        <Anchor
          href={API_PAGE}
          target="_blank"
          rel="noopener"
          size="sm"
          underline="hover"
          className="header-api"
          data-testid="header-api"
          onClick={onUse}
        >
          {API_LINK}
          <span className="app-sr">{W.OPENS_NEW_TAB}</span>
        </Anchor>
      ) : null}
    </Group>
  );
}

/** The property that holds the header's height as drawn; app.css keeps whatever takes the focus clear of it. */
export const HEADER_HEIGHT_PROPERTY = '--app-header-now';

/**
 * The sticky header's height, measured on the page's root as it changes (its chips wrap onto more lines on a narrower
 * window), so the browser scrolls a control that takes the focus into view below the header rather than under it.
 */
function useHeaderClearance() {
  const ref = useRef<HTMLElement>(null);
  useLayoutEffect(() => {
    const header = ref.current;
    if (!header) return;
    const root = document.documentElement;
    const measure = () =>
      root.style.setProperty(HEADER_HEIGHT_PROPERTY, `${Math.ceil(header.getBoundingClientRect().height)}px`);
    measure();
    if (typeof ResizeObserver === 'undefined') return () => root.style.removeProperty(HEADER_HEIGHT_PROPERTY);
    const watch = new ResizeObserver(measure);
    watch.observe(header);
    return () => {
      watch.disconnect();
      root.style.removeProperty(HEADER_HEIGHT_PROPERTY);
    };
  }, []);
  return ref;
}

/**
 * Marks the header while the page is scrolled, so its lower edge fades into the page (app.css): what passes under it is
 * seen to go under it, never cut off in the middle of its letters.
 */
function useScrolledMark(ref: RefObject<HTMLElement | null>) {
  useEffect(() => {
    const mark = () => {
      const header = ref.current;
      if (!header) return;
      if (window.scrollY > 0) header.dataset.scrolled = 'true';
      else delete header.dataset.scrolled;
    };
    mark();
    window.addEventListener('scroll', mark, { passive: true });
    return () => window.removeEventListener('scroll', mark);
  }, [ref]);
}

/**
 * The board's address, and whether the page shows the board: its own address, or an order selected on it
 * (#/orders/<orderId>, with its lots view after it). A view of its own over the board (the suppliers, the next lot,
 * the humidity, the dashboard) is not the board.
 */
const HOME_HREF = '#/';
export const onBoard = (hash: string) =>
  hash === '' || hash === '#' || /^#\/(orders\/[^?]+)?(\?.*)?$/.test(hash);

/**
 * The mark and the name: one link home to the board from every view. On the board itself it goes back to the top of
 * the page instead, at once where the reader asks for less motion. Its name is the words it shows, then where it goes
 * (for a screen reader only), so a reader who says what they see can follow it by voice.
 */
function HomeLink({ children }: { children: ReactNode }) {
  const reduced = usePrefersReducedMotion();
  return (
    <a
      href={HOME_HREF}
      className="header-home"
      data-testid="header-home"
      onClick={(event) => {
        if (!onBoard(window.location.hash)) return;
        event.preventDefault();
        window.scrollTo({ top: 0, behavior: reduced ? 'auto' : 'smooth' });
      }}
    >
      {children}
      <span className="app-sr">{`, ${HOME_LINK_WHERE}`}</span>
    </a>
  );
}

/**
 * Where the header is folded: a phone's width, or a screen as short as a phone on its side. There the header is one
 * row (the way home, the workflow tasks and "More"), and the rest of it is one press away, so the page under it has
 * the screen.
 */
export const FOLDED_HEADER = '(max-width: 36em), (max-height: 30em)';

/**
 * What a press counts as inside the open header besides the header itself: what its controls open over the page
 * ("Limits", the shelf-life readings, the reset's confirmation and its backdrop, a tooltip), drawn outside it.
 */
const OVER_THE_HEADER = '.mantine-Popover-dropdown, .mantine-Tooltip-tooltip, .mantine-Modal-root';
/** What Escape closes first, while it is open: a list a control of the header opened, or the reset's confirmation. */
const OPEN_INSIDE = '[aria-expanded="true"]:not(.header-more)';
const OPEN_CONFIRMATION = '.mantine-Modal-content';

/** The open header opens at its top, with "More" in sight, wherever it was scrolled to inside itself when it closed. */
function scrollToTop(el: HTMLElement) {
  el.scrollTop = 0;
}

/** How far the page may scroll, in pixels, before the open header closes: a finger's slip is not a scroll. */
export const FOLD_SCROLL_SLACK = 24;

/**
 * Whether the header is folded, and whether its folded part is open. It closes again when the reader goes to another
 * view, so a view never opens under half a screen of header, and when one of its buttons is used: the tour opens, the
 * reset gives the workspace its new generation, "How this was calculated" or the API is opened. A control that opens
 * something inside it ("Limits", the shelf-life chip) leaves it open. It also closes as a menu does: on Escape wherever
 * the focus is (once what a control inside it opened has closed), on a press anywhere outside it, and when the page is
 * scrolled, so it never follows the reader down the page. The page's own movement as the header grows or shrinks (the
 * browser keeping what is on screen in place) is not the reader's scroll: the place the page is scrolled to is taken
 * again once each such change has been drawn.
 */
function useFold(header: RefObject<HTMLElement | null>, moreButton: RefObject<HTMLButtonElement | null>) {
  const folded = !!useMediaQuery(FOLDED_HEADER, false, { getInitialValueInEffect: false });
  const [open, setOpen] = useState(false);
  useEffect(() => {
    if (!folded || !open) return;
    const close = () => setOpen(false);
    window.addEventListener('hashchange', close);
    return () => window.removeEventListener('hashchange', close);
  }, [folded, open]);
  useEffect(() => {
    const el = header.current;
    if (!folded || !open || !el) return;
    scrollToTop(el);
    const over = (target: EventTarget | null) =>
      target instanceof Element && (el.contains(target) || !!target.closest(OVER_THE_HEADER));
    // Escape is read before the page's own handlers, so a list a control inside opened is still drawn and closes alone.
    const onKey = (event: KeyboardEvent) => {
      if (event.key !== 'Escape' || event.defaultPrevented) return;
      if (el.querySelector(OPEN_INSIDE) || document.querySelector(OPEN_CONFIRMATION)) return;
      const inside = el.contains(document.activeElement);
      setOpen(false);
      if (inside) moreButton.current?.focus();
    };
    // A press outside closes it once the press is done (its click), never as the finger goes down: closed earlier, the
    // header would shrink under the finger and the press would land on whatever moved up beneath it.
    const onPress = (event: MouseEvent) => {
      if (!over(event.target)) setOpen(false);
    };
    let from = window.scrollY;
    let settled = false;
    let frame = 0;
    const settle = () => {
      settled = false;
      cancelAnimationFrame(frame);
      frame = requestAnimationFrame(() => {
        frame = requestAnimationFrame(() => {
          from = window.scrollY;
          settled = true;
        });
      });
    };
    const onScroll = () => {
      if (!settled) from = window.scrollY;
      else if (Math.abs(window.scrollY - from) > FOLD_SCROLL_SLACK) setOpen(false);
    };
    settle();
    const watch = typeof ResizeObserver === 'undefined' ? null : new ResizeObserver(settle);
    watch?.observe(el);
    document.addEventListener('keydown', onKey, true);
    document.addEventListener('click', onPress, true);
    window.addEventListener('scroll', onScroll, { passive: true });
    return () => {
      cancelAnimationFrame(frame);
      watch?.disconnect();
      document.removeEventListener('keydown', onKey, true);
      document.removeEventListener('click', onPress, true);
      window.removeEventListener('scroll', onScroll);
    };
  }, [folded, open, header, moreButton]);
  useGenerationChange(() => setOpen(false));
  // The tour's card needs the screen: what More opened closes as the tour opens, wherever it was opened from.
  const tour = useContext(TourContext);
  useEffect(() => {
    if (!tour) return;
    return tour.store.subscribe((now, before) => {
      if (before.phase === 'closed' && now.phase !== 'closed') setOpen(false);
    });
  }, [tour]);
  return { folded, open: folded && open, setOpen };
}

export function Header({ menu, workflow, humidity, drawer }: HeaderProps = {}) {
  // The tour points at the page's sections, so its button waits until the page has them to show.
  const ready = useContextReady();
  const info = useWorkspaceInfo();
  const ref = useHeaderClearance();
  useScrolledMark(ref);
  const moreButton = useRef<HTMLButtonElement>(null);
  const fold = useFold(ref, moreButton);
  const restId = useId();
  const second = useRef<HTMLDivElement>(null);
  const step = usePracticeStep(second, info.data ? practiceText(info.data) : null);
  return (
    <header
      ref={ref}
      className="app-header"
      data-kit-tour="header"
      data-kit-header=""
      data-folded={fold.folded ? (fold.open ? 'open' : 'closed') : undefined}
    >
      <div className="app-header-row header-row">
        <HomeLink>
          <Group gap="sm" wrap="nowrap" className="header-brand">
            <BrandMark size={36} />
            <Box>
              <Title order={1} className="app-h1">
                {W.APP_NAME}
              </Title>
              <Text size="xs" c="dimmed" lh={1.1}>
                {W.COMPANY}
              </Text>
            </Box>
          </Group>
        </HomeLink>
        {info.data ? <RulesInForce info={info.data} /> : <span className="header-rules" />}
        {workflow ? <div className="header-workflow">{workflow}</div> : null}
        {fold.folded ? (
          <UnstyledButton
            className="header-more"
            ref={moreButton}
            data-testid="header-more"
            aria-expanded={fold.open}
            aria-controls={restId}
            onClick={() => fold.setOpen((o) => !o)}
            onKeyDown={(event) => {
              if (event.key === 'Escape' && fold.open) fold.setOpen(false);
            }}
          >
            {MORE}
            <IconChevronDown size={16} aria-hidden className="header-more-chevron" />
          </UnstyledButton>
        ) : null}
        {menu && fold.folded && fold.open ? <div className="header-menu">{menu}</div> : null}
        {humidity ? <div className="header-humidity">{humidity}</div> : null}
        {/* On a phone, while the rest is folded behind More, one line still says the figures are practice data: on
            the row's second line, beside the tour's button where it is shown, so the header grows no taller. */}
        {fold.folded && !fold.open && info.data ? (
          <Text
            component="p"
            size="xs"
            lh={1.25}
            className="header-practice-short"
            data-testid="header-practice-short"
          >
            {practiceShort(shortDate(info.data.context.planningDate))}
          </Text>
        ) : null}
        {ready ? <TourOffer /> : null}
      </div>
      <Box className="app-limits header-limits" data-testid="header-limits" id={restId} ref={second}>
        {/* From where the header is one piece, the menu's button stands first on this line, in the room of the line's
            icon, so the practice line keeps every sentence it had; on a phone the icon stays and the button is in More. */}
        {menu && !fold.folded ? menu : <IconInfoCircle size={15} aria-hidden className="app-limits-icon" />}
        {/* Until the workspace has answered, the line keeps its room and says nothing it does not know. */}
        <Text size="sm" component="p" className="app-limits-text" data-testid="header-practice">
          {info.data ? <PracticeLine info={info.data} step={step} /> : null}
        </Text>
        <LimitsControl />
        <SchemeSwitch />
        <WorkspaceLine context={ready} info={info.data} drawer={drawer} onUse={() => fold.setOpen(false)} />
      </Box>
    </header>
  );
}
