// The block of the four tasks the contest names, in the right-hand column under Release (after the shortages on a
// phone): late deliveries by supplier, the next lot to use, humidity alerts and the dashboard. Each row is the
// contest's own name for the task and one figure from an answer the page already holds, or what the task answers;
// each opens its task. The four rows are always drawn, in the same order and at the same height, so nothing moves as
// the answers arrive; a row whose task has nothing to open yet is not a link and says why in its second line.
// Nothing here sends a request of its own.
import { Button, Paper, Title } from '@mantine/core';
import { IconChevronDown, IconChevronRight, IconExternalLink } from '@tabler/icons-react';
import { useId, useState, type ReactNode } from 'react';
import { Link } from 'react-router';
import { percent } from '@/api/format';
import { useWorkspaceInfo } from '@/api/hooks';
import * as W from '@/api/words';
import { chipFigure, chipState, HUMIDITY_PATH, useHumidityStatus } from '@/panels/humidity';
import { NEXT_LOT_PATH } from '@/panels/nextlot';
import { OPENS_NEW_TAB } from '@/panels/shortage/words';
import { DASHBOARD_PATH, SUPPLIERS_PATH, useBoardFigures, useDashboardTarget } from '@/panels/strip';
import { SignInLine, type ProductAccount, type ViewerSignIn } from '@/SignInLine';
import { splitFigure } from '@/taskFigure';
import { dashboardSignInAs, HIDE_SIGN_IN, SHOW_SIGN_IN } from '@/contestTasksWords';

function Task({
  testId,
  href,
  newTab = false,
  name,
  figure,
  signIn,
  credentials,
}: {
  testId: string;
  /** Where the row opens its task; null while there is nothing to open yet (the row is then plain text). */
  href: string | null;
  newTab?: boolean;
  name: string;
  figure: ReactNode;
  /** A row that opens one of the product's own pages: the account its sign-in page asks for, said under the row. */
  signIn?: ProductAccount;
  /** The dashboard's read-only sign-in, under its row behind "Show the sign-in" when the workspace's answer carries it. */
  credentials?: ViewerSignIn | null;
}) {
  const signInId = useId();
  const signInBox = useId();
  // The dashboard's read-only sign-in (its user and password) is folded under the row until it is asked for, so no
  // password stands on the first screen; the line that only names the account is drawn as it is.
  const [signInShown, setSignInShown] = useState(false);
  const folded = !!(signIn && newTab && credentials);
  const lineDrawn = !!(signIn && newTab) && (!folded || signInShown);
  // A figure that holds a number stands at the row's right end, the number large over its words; the words keep
  // their order for a reader of words. A figure of words only stays the row's second line.
  const split = typeof figure === 'string' ? splitFigure(figure) : null;
  const value = split ? (
    <span className="app-task-figure app-task-value" data-testid={`${testId}-figure`}>
      {split.before ? (
        <>
          <span className="app-task-unit">{split.before}</span>
          <span className="app-hidden">{split.join}</span>
        </>
      ) : null}
      <span className="app-task-num">{split.number}</span>
      <span className={`app-task-unit${split.before ? '' : ' app-task-unit-all'}`}>{split.after}</span>
    </span>
  ) : null;
  // The second line keeps its room while its figure is to come.
  const second = value ? null : (
    <span className="app-task-figure" data-testid={figure ? `${testId}-figure` : undefined}>
      {figure || '\u00a0'}
    </span>
  );
  if (href === null)
    return (
      <li className="app-task-row">
        <span data-testid={testId} className="app-task app-task-waiting">
          <span className="app-task-text">
            <span className="app-task-name">{name}</span>
            {second}
          </span>
          {value}
        </span>
      </li>
    );
  const body = (
    <>
      <span className="app-task-text">
        <span className="app-task-name">{name}</span>
        {second}
      </span>
      {value}
      {newTab ? (
        <>
          <IconExternalLink size={14} aria-hidden className="app-task-icon" />
          <span className="app-hidden">{OPENS_NEW_TAB}</span>
        </>
      ) : (
        <IconChevronRight size={14} aria-hidden className="app-task-icon" />
      )}
    </>
  );
  // An address of the page is followed by the router, so the view it opens can go back to where it was opened from.
  return (
    <li className="app-task-row">
      {newTab ? (
        <a
          href={href}
          target="_blank"
          rel="noopener"
          data-testid={testId}
          className="app-task"
          aria-describedby={lineDrawn ? signInId : undefined}
        >
          {body}
        </a>
      ) : (
        <Link to={href} data-testid={testId} className="app-task">
          {body}
        </Link>
      )}
      {folded ? (
        <>
          <Button
            size="compact-xs"
            variant="subtle"
            color="gray"
            className="app-sign-in-toggle"
            aria-expanded={signInShown}
            aria-controls={signInBox}
            rightSection={<IconChevronDown size={12} aria-hidden className="app-sign-in-chevron" />}
            onClick={() => setSignInShown((shown) => !shown)}
            data-testid={`${testId}-sign-in-toggle`}
          >
            {signInShown ? HIDE_SIGN_IN : SHOW_SIGN_IN}
          </Button>
          <div id={signInBox}>
            {signInShown && signIn ? (
              <SignInLine id={signInId} account={signIn} testId={`${testId}-sign-in`} signIn={credentials} />
            ) : null}
          </div>
        </>
      ) : lineDrawn && signIn ? (
        <SignInLine id={signInId} account={signIn} testId={`${testId}-sign-in`} signIn={credentials} />
      ) : null}
    </li>
  );
}

/** Where the dashboard's row opens, and its second line. */
function dashboardRow(
  info: { mode: string; dashboardSignIn?: { userName: string } } | undefined,
  target: ReturnType<typeof useDashboardTarget>,
): { href: string | null; newTab: boolean; figure: string | null } {
  // The product's dashboards, and the user to sign in as where the workspace's answer gives it (its password stays
  // behind "Show the sign-in").
  if (target?.kind === 'bi')
    return {
      href: target.href,
      newTab: true,
      figure: info?.dashboardSignIn ? dashboardSignInAs(info.dashboardSignIn.userName) : W.DASHBOARD_BI,
    };
  if (target?.kind === 'picture') return { href: DASHBOARD_PATH, newTab: false, figure: W.DASHBOARD_PICTURE };
  if (!info) return { href: null, newTab: false, figure: null };
  // The hosted demo cannot open the product's own dashboard, and this build holds no picture of it.
  if (info.mode === 'demo') return { href: null, newTab: false, figure: W.DASHBOARD_ON_AN_INSTALL };
  // An installation whose dashboard's check has not passed yet.
  return { href: null, newTab: false, figure: W.DASHBOARD_BEING_BUILT };
}

/** The four rows, always in the same order; each a link once its task has something to open. */
export function ContestTasks() {
  const headingId = useId();
  const info = useWorkspaceInfo();
  const board = useBoardFigures();
  const dashboard = dashboardRow(info.data, useDashboardTarget());
  const humidity = useHumidityStatus();
  const timeZone = info.data?.rules.timeZone;
  const suppliers =
    board.state === 'ready'
      ? (board.figures.find((f) => f.id === 'supplier_on_time')?.bySupplier ?? null)
      : null;
  // No readings yet: the weather service has not reported, or reported none.
  const noReadings = !!info.data && (!humidity || chipState(humidity) === 'none');
  return (
    <Paper
      withBorder
      radius="md"
      className="app-region app-tasks"
      data-testid="contest-tasks"
      data-kit-tour="contest-tasks"
    >
      <Title order={2} id={headingId} className="app-tasks-title">
        {W.CONTEST_TASKS}
      </Title>
      <nav aria-labelledby={headingId}>
        <ul className="app-tasks-rows">
          <Task
            testId="contest-task-suppliers"
            href={SUPPLIERS_PATH}
            name={W.CONTEST_TASK_WORDS.suppliers}
            figure={suppliers ? W.lateAgainstPromised(percent(suppliers.all.lateCommitted)) : null}
          />
          <Task
            testId="contest-task-next-lot"
            href={NEXT_LOT_PATH}
            name={W.CONTEST_TASK_WORDS.nextLot}
            figure={W.NEXT_LOT_ANSWERS}
          />
          <Task
            testId="contest-task-humidity"
            href={info.data && !noReadings ? HUMIDITY_PATH : null}
            name={W.CONTEST_TASK_WORDS.humidity}
            figure={
              noReadings ? W.NO_READINGS_YET : humidity && timeZone ? chipFigure(humidity, timeZone) : null
            }
          />
          <Task
            testId="contest-task-dashboard"
            href={dashboard.href}
            newTab={dashboard.newTab}
            signIn={dashboard.newTab ? 'viewer' : undefined}
            credentials={info.data?.dashboardSignIn}
            name={W.CONTEST_TASK_WORDS.dashboard}
            figure={dashboard.figure}
          />
        </ul>
      </nav>
    </Paper>
  );
}
