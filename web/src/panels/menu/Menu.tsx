// The menu: one list of every view of the page, opened from the header's "Menu" button wherever the reader is, that
// says which view is open and what else there is: the board, the shortage with its state, the workflow tasks with
// their count, the calendar, the four tasks the contest names (the humidity with its live state), then what explains
// the page. Every entry opens what the page's own control for it opens: the same address, or the same control asked
// to open (the board's Calendar, the header's "How this was calculated", the tour's button). It sends no request of
// its own: each figure is from an answer the page already holds.
import { Drawer, UnstyledButton, VisuallyHidden } from '@mantine/core';
import { useMediaQuery } from '@mantine/hooks';
import {
  IconAlertTriangle,
  IconApi,
  IconCalendar,
  IconChartBar,
  IconDroplet,
  IconExternalLink,
  IconLayoutList,
  IconListCheck,
  IconMathFunction,
  IconMenu2,
  IconPackage,
  IconRoute,
  IconTruckDelivery,
} from '@tabler/icons-react';
import { useId, type ReactNode } from 'react';
import { Link, useLocation, useNavigate } from 'react-router';
import { API_PAGE } from '@/api/client';
import { useShortages, useTasks, useWorkspaceInfo } from '@/api/hooks';
import * as W from '@/api/words';
import { dashboardRow } from '@/dashboardRow';
import { Hint } from '@/kit/components/Hint';
import { usePrefersReducedMotion } from '@/kit/theme';
import { orderInPath } from '@/panels/board/selection';
import * as C from '@/panels/calendar/words';
import { CLOSE } from '@/panels/drawer/words';
import { API_LINK } from '@/panels/header/words';
import { chipFigure, chipState, HUMIDITY_PATH, useHumidityStatus } from '@/panels/humidity';
import { NEXT_LOT_PATH } from '@/panels/nextlot';
import { DASHBOARD_PATH, SUPPLIERS_PATH, useDashboardTarget } from '@/panels/strip';
import * as T from '@/panels/tasks/words';
import { SHORTAGES_PATH } from '@/panels/FirstShortage';
import { TASKS_PATH } from '@/routes';
import { useOpenTour } from '@/openTour';
import { askBoard, askHow, setMenuOpened, useBoardView, useMenuOpened } from './store';
import * as M from './words';
import './menu.css';

/** The entries the menu can mark as the view open now. */
export type MenuPlace =
  'board' | 'shortage' | 'workflow' | 'calendar' | 'suppliers' | 'next-lot' | 'humidity' | 'dashboard' | null;

/** Which entry is the view open now, from the address and the board's own view. */
export function placeOf(pathname: string, boardView: 'table' | 'calendar' | null): MenuPlace {
  if (pathname.startsWith('/shortages')) return 'shortage';
  if (pathname === TASKS_PATH || pathname.startsWith(`${TASKS_PATH}/`)) return 'workflow';
  if (pathname === SUPPLIERS_PATH) return 'suppliers';
  if (pathname === NEXT_LOT_PATH) return 'next-lot';
  if (pathname === HUMIDITY_PATH) return 'humidity';
  if (pathname === DASHBOARD_PATH) return 'dashboard';
  if (pathname === '/' || pathname === '' || orderInPath(pathname) !== null)
    return boardView === 'calendar' ? 'calendar' : 'board';
  return null;
}

/** The shortage's state under its entry: the first shortage of the list, in the words the page uses for it. */
export function shortageNote(
  items:
    | readonly {
        state: 'decision_required' | 'action_outstanding' | 'resolved';
        decisionIssue?: { state: string; chosen?: unknown; failureCause?: string | null } | null;
      }[]
    | undefined,
): string | null {
  const first = items?.[0];
  if (!first) return null;
  if (first.state === 'resolved') return M.NO_LONGER_SHORT;
  const issue = first.decisionIssue?.state;
  // While a choice is being saved, or after a save that failed with the choice kept or answered in the worklist, the
  // shortage's own line asks for no decision, so the menu says no state rather than a different one.
  if (issue === 'deciding') return null;
  if (issue === 'failed' && (first.decisionIssue?.chosen || first.decisionIssue?.failureCause === 'worklist'))
    return null;
  // A choice reads "Decided" once the product has taken it, as the shortage's own line says it.
  if (first.state === 'action_outstanding' && issue !== 'deciding' && issue !== 'failed') return M.DECIDED;
  return M.DECISION_NEEDED;
}

/** One entry's face: its icon, its name, and the line under it where it has one. */
function Face({
  icon,
  name,
  note,
  badge,
}: {
  icon: ReactNode;
  name: string;
  note?: ReactNode;
  badge?: ReactNode;
}) {
  return (
    <>
      <span className="menu-icon" aria-hidden>
        {icon}
      </span>
      <span className="menu-text">
        <span className="menu-name">
          {name}
          {badge}
        </span>
        {note ? <span className="menu-note">{note}</span> : null}
      </span>
    </>
  );
}

/** An entry that is an address of the page, followed by the router. */
function PageEntry({
  to,
  here,
  testId,
  children,
}: {
  to: string;
  here: boolean;
  testId: string;
  children: ReactNode;
}) {
  return (
    <li>
      <Link
        to={to}
        className="menu-entry"
        aria-current={here ? 'page' : undefined}
        data-testid={testId}
        onClick={() => setMenuOpened(false)}
      >
        {children}
      </Link>
    </li>
  );
}

/**
 * An entry that asks a control of the page to open what it opens. One whose control opens no dialog of its own (the
 * board's two views) gives the focus back to the menu's button, so a keyboard reader is not left on nothing.
 */
function ControlEntry({
  onPress,
  here = false,
  refocus = false,
  testId,
  children,
}: {
  onPress(): void;
  here?: boolean;
  refocus?: boolean;
  testId: string;
  children: ReactNode;
}) {
  return (
    <li>
      <UnstyledButton
        className="menu-entry"
        aria-current={here ? 'true' : undefined}
        data-testid={testId}
        onClick={() => {
          setMenuOpened(false);
          onPress();
          if (refocus) requestAnimationFrame(focusBack);
        }}
      >
        {children}
      </UnstyledButton>
    </li>
  );
}

/** The menu's list of views, with the one open now marked. */
export function MenuNav() {
  const { pathname } = useLocation();
  const navigate = useNavigate();
  const place = placeOf(pathname, useBoardView());
  const onBoard = place === 'board' || place === 'calendar';
  const info = useWorkspaceInfo();
  const shortages = useShortages();
  const tasks = useTasks();
  const open = (tasks.data?.items ?? []).filter(T.answerable).length;
  const humidity = useHumidityStatus();
  const timeZone = info.data?.rules.timeZone;
  const noReadings = !!info.data && (!humidity || chipState(humidity) === 'none');
  const dashboard = dashboardRow(info.data, useDashboardTarget());
  const openTour = useOpenTour();
  const reduced = usePrefersReducedMotion();
  const tasksId = useId();
  const helpId = useId();
  // The board's two views: on the board the board is asked at once; elsewhere the board is opened and takes the
  // request as it is drawn.
  const showBoard = (view: 'table' | 'calendar') => {
    askBoard(view);
    if (!onBoard) navigate('/');
    // The board's entry on the board does what the mark and name do there: back to the top of the page.
    else if (view === 'table') window.scrollTo({ top: 0, behavior: reduced ? 'auto' : 'smooth' });
  };
  const shortageState = shortageNote(shortages.data?.items);
  const humidityNote = noReadings
    ? W.NO_READINGS_YET
    : humidity && timeZone
      ? chipFigure(humidity, timeZone)
      : null;
  return (
    <nav aria-label={M.MENU_NAV} className="menu" data-testid="menu">
      <ul className="menu-list">
        <ControlEntry onPress={() => showBoard('table')} here={place === 'board'} refocus testId="menu-board">
          <Face icon={<IconLayoutList size={18} />} name={M.BOARD} note={M.BOARD_NOTE} />
        </ControlEntry>
        <PageEntry to={SHORTAGES_PATH} here={place === 'shortage'} testId="menu-shortage">
          <Face
            icon={<IconAlertTriangle size={18} />}
            name={M.SHORTAGE}
            note={shortageState ? <span data-testid="menu-shortage-state">{shortageState}</span> : null}
          />
        </PageEntry>
        <PageEntry to={TASKS_PATH} here={place === 'workflow'} testId="menu-workflow">
          <Face
            icon={<IconListCheck size={18} />}
            name={T.WORKFLOW}
            badge={
              open > 0 ? (
                <span className="menu-count" data-testid="menu-workflow-count">
                  {open}
                  <VisuallyHidden>{T.TO_ANSWER}</VisuallyHidden>
                </span>
              ) : null
            }
          />
        </PageEntry>
        <ControlEntry
          onPress={() => showBoard('calendar')}
          here={place === 'calendar'}
          refocus
          testId="menu-calendar"
        >
          <Face icon={<IconCalendar size={18} />} name={C.CALENDAR} />
        </ControlEntry>
      </ul>
      <p className="menu-group" id={tasksId}>
        {W.CONTEST_TASKS}
      </p>
      <ul className="menu-list" aria-labelledby={tasksId}>
        <PageEntry to={SUPPLIERS_PATH} here={place === 'suppliers'} testId="menu-suppliers">
          <Face icon={<IconTruckDelivery size={18} />} name={W.CONTEST_TASK_WORDS.suppliers} />
        </PageEntry>
        <PageEntry to={NEXT_LOT_PATH} here={place === 'next-lot'} testId="menu-next-lot">
          <Face icon={<IconPackage size={18} />} name={W.CONTEST_TASK_WORDS.nextLot} />
        </PageEntry>
        {info.data && !noReadings ? (
          <PageEntry to={HUMIDITY_PATH} here={place === 'humidity'} testId="menu-humidity">
            <Face
              icon={<IconDroplet size={18} />}
              name={W.CONTEST_TASK_WORDS.humidity}
              note={humidityNote ? <span data-testid="menu-humidity-state">{humidityNote}</span> : null}
            />
          </PageEntry>
        ) : (
          <li>
            <span className="menu-entry menu-entry-waiting" data-testid="menu-humidity">
              <Face
                icon={<IconDroplet size={18} />}
                name={W.CONTEST_TASK_WORDS.humidity}
                note={humidityNote}
              />
            </span>
          </li>
        )}
        {dashboard.href === null ? (
          <li>
            <span className="menu-entry menu-entry-waiting" data-testid="menu-dashboard">
              <Face
                icon={<IconChartBar size={18} />}
                name={W.CONTEST_TASK_WORDS.dashboard}
                note={dashboard.figure}
              />
            </span>
          </li>
        ) : dashboard.newTab ? (
          <li>
            <a
              href={dashboard.href}
              target="_blank"
              rel="noopener"
              className="menu-entry"
              data-testid="menu-dashboard"
              onClick={() => setMenuOpened(false)}
            >
              <Face
                icon={<IconChartBar size={18} />}
                name={W.CONTEST_TASK_WORDS.dashboard}
                badge={
                  <>
                    <IconExternalLink size={13} aria-hidden className="menu-out" />
                    <span className="app-sr">{W.OPENS_NEW_TAB}</span>
                  </>
                }
              />
            </a>
          </li>
        ) : (
          <PageEntry to={dashboard.href} here={place === 'dashboard'} testId="menu-dashboard">
            <Face icon={<IconChartBar size={18} />} name={W.CONTEST_TASK_WORDS.dashboard} />
          </PageEntry>
        )}
      </ul>
      <p className="menu-group" id={helpId}>
        {M.HELP}
      </p>
      <ul className="menu-list" aria-labelledby={helpId}>
        <ControlEntry onPress={askHow} testId="menu-how">
          <Face icon={<IconMathFunction size={18} />} name={W.HOW_CALCULATED} />
        </ControlEntry>
        <li>
          <a
            href={API_PAGE}
            target="_blank"
            rel="noopener"
            className="menu-entry"
            data-testid="menu-api"
            onClick={() => setMenuOpened(false)}
          >
            <Face
              icon={<IconApi size={18} />}
              name={API_LINK}
              badge={
                <>
                  <IconExternalLink size={13} aria-hidden className="menu-out" />
                  <span className="app-sr">{W.OPENS_NEW_TAB}</span>
                </>
              }
            />
          </a>
        </li>
        <ControlEntry onPress={openTour} testId="menu-tour">
          <Face icon={<IconRoute size={18} />} name={W.TAKE_THE_TOUR} />
        </ControlEntry>
      </ul>
    </nav>
  );
}

/** Where the focus goes as the drawer closes by Escape, its close button or a press beside it: the "Menu" button where
 * it is drawn, else "More", inside whose folded part it stood on a phone. */
function focusBack() {
  const button = document.querySelector<HTMLElement>('[data-testid="menu-button"]');
  (button ?? document.querySelector<HTMLElement>('[data-testid="header-more"]'))?.focus();
}

/** The window width from which the header's second line shows the button's word beside its icon (menu.css). */
export const MENU_WORD_QUERY = '(min-width: 1440px)';

/** The header's "Menu" button: it opens the menu's drawer, and says whether it is open. Where it shows only its icon,
 * its name shows in the page's own tooltip under the pointer and on the keyboard's focus. */
export function MenuButton() {
  const opened = useMenuOpened();
  const wordShown = useMediaQuery(MENU_WORD_QUERY, false, { getInitialValueInEffect: false });
  return (
    <Hint label={wordShown ? null : M.MENU} describes={false} touch={false} testId="menu-button-hint">
      <UnstyledButton
        className="menu-button"
        data-testid="menu-button"
        aria-expanded={opened}
        aria-controls={opened ? MENU_DRAWER_ID : undefined}
        onClick={() => setMenuOpened(!opened)}
      >
        <IconMenu2 size={16} aria-hidden />
        <span className="menu-button-word">{M.MENU}</span>
      </UnstyledButton>
    </Hint>
  );
}

/** The id of the drawer's content, which the button names as what it controls. */
const MENU_DRAWER_ID = 'menu-drawer';

/**
 * The menu's drawer, from the left, drawn once for the page whichever place its button stands in. An entry used closes
 * it and leaves the focus to what the entry opened; closed any other way it gives the focus back to its button.
 */
export function MenuDrawer() {
  const opened = useMenuOpened();
  const reduced = usePrefersReducedMotion();
  return (
    <Drawer
      opened={opened}
      onClose={() => {
        setMenuOpened(false);
        requestAnimationFrame(focusBack);
      }}
      returnFocus={false}
      position="left"
      size={300}
      title={M.MENU}
      closeButtonProps={{ 'aria-label': `${CLOSE} ${M.MENU.toLowerCase()}` }}
      transitionProps={reduced ? { duration: 0 } : undefined}
      classNames={{ title: 'menu-title', body: 'menu-body' }}
      data-testid="menu-drawer"
    >
      <div id={MENU_DRAWER_ID}>
        <MenuNav />
      </div>
    </Drawer>
  );
}
