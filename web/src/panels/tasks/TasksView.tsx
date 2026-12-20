// The workflow view at #/tasks: Contrast's own list of the workflow tasks Supply Chain Orchestrator holds for the
// workspace, read from GET /tasks and asked again every 5 seconds while the view is open. Open tasks come first, in the
// product's order, one row each with its state, what it belongs to, how many answers it takes, its number and the role
// it is routed to; the tasks answered in the last 24 hours are folded under them. At the foot, on an installation, the
// same tasks in the product's own list, which an administrator opens.
import {
  Alert,
  Anchor,
  Button,
  Group,
  Loader,
  Paper,
  SegmentedControl,
  Text,
  Title,
  VisuallyHidden,
} from '@mantine/core';
import { IconAlertTriangle, IconChevronDown, IconChevronRight, IconExternalLink } from '@tabler/icons-react';
import { useEffect, useId, useLayoutEffect, useRef, useState } from 'react';
import { ApiError } from '@/api/client';
import { actionTime } from '@/api/format';
import { TASKS_VIEW_MS, useShortages, useTasks, useWorkspaceInfo } from '@/api/hooks';
import type { Task } from '@/api/types';
import * as W from '@/api/words';
import { taskHref } from '@/routes';
import { SignInLine } from '@/SignInLine';
import { BackToBoard, belongsHref, belongsWords, KindChip, StateBadge, useNow, Waiting } from './parts';
import { forgetOpened, openedTask, rememberOpened } from './opened';
import { useTaskShown } from './state';
import * as T from './words';
import './tasks.css';

/** The roles a task is routed to, in plain words, as the filter offers them. */
const ROLES: Task['roleLabel'][] = ['Warehouse manager', 'Packer'];
type Filter = 'all' | Task['roleLabel'];

export function TasksView() {
  const headingId = useId();
  const heading = useRef<HTMLHeadingElement>(null);
  const tasks = useTasks(TASKS_VIEW_MS);
  const info = useWorkspaceInfo();
  const timeZone = info.data?.rules.timeZone;
  const links = info.data?.mode === 'local' ? (info.data.links as { worklist?: string | null }) : undefined;
  const worklist = links?.worklist ?? null;
  const [filter, setFilter] = useState<Filter>('all');
  const now = useNow();
  const data = tasks.data;

  // The view opens at its top with its heading focused, as the page's other views do; back from a task, once the list
  // is drawn, that task's row takes the focus instead, once.
  const returnTo = useRef(openedTask());
  const placed = useRef(false);
  useLayoutEffect(() => {
    window.scrollTo(0, 0);
    if (returnTo.current === null) heading.current?.focus({ preventScroll: true });
  }, []);
  useEffect(() => {
    if (returnTo.current === null || placed.current || !data || !timeZone) return;
    placed.current = true;
    forgetOpened();
    const link = document.querySelector<HTMLElement>(`[data-task-link="${CSS.escape(returnTo.current)}"]`);
    (link ?? heading.current)?.focus({ preventScroll: !link });
  }, [data, timeZone]);

  return (
    <section className="tasks-view" aria-labelledby={headingId} data-testid="tasks-view">
      <Group gap="lg" className="tasks-back">
        <BackToBoard arrow />
      </Group>
      <Paper withBorder radius="md" className="tasks-paper">
        <p className="tasks-eyebrow">{T.TASKS_EYEBROW}</p>
        <Title
          order={2}
          id={headingId}
          ref={heading}
          tabIndex={-1}
          className="tasks-title"
          data-testid="tasks-heading"
        >
          {T.TASKS_TITLE}
        </Title>
        <Text size="sm" c="dimmed" className="tasks-intro">
          {T.TASKS_INTRO}
        </Text>
        {tasks.isError && !data ? (
          <Alert
            role="alert"
            color="yellow"
            icon={<IconAlertTriangle size={18} aria-hidden />}
            maw={560}
            mt="sm"
          >
            <Text size="sm">{tasks.error instanceof ApiError ? tasks.error.message : W.NO_ANSWER}</Text>
            <Button size="xs" variant="light" mt="xs" onClick={() => void tasks.refetch()}>
              {W.TRY_AGAIN}
            </Button>
          </Alert>
        ) : !data || !timeZone ? (
          <Group gap="sm" role="status" py="md">
            <Loader size="sm" aria-hidden />
            <Text size="sm">{T.LOADING_TASKS}</Text>
          </Group>
        ) : (
          <TaskLists
            items={data.items}
            recent={data.recent}
            timeZone={timeZone}
            now={now}
            filter={filter}
            onFilter={setFilter}
          />
        )}
        {worklist ? <AdministratorList url={worklist} /> : null}
      </Paper>
    </section>
  );
}

function TaskLists({
  items,
  recent,
  timeZone,
  now,
  filter,
  onFilter,
}: {
  items: Task[];
  recent: Task[];
  timeZone: string;
  now: number;
  filter: Filter;
  onFilter: (f: Filter) => void;
}) {
  const shown = filter === 'all' ? items : items.filter((t) => t.roleLabel === filter);
  const answered = filter === 'all' ? recent : recent.filter((t) => t.roleLabel === filter);
  // A visitor's issues the demo simulates open no task in the product: the empty list says why, from the board's own
  // read of the shortages, so it says so however the view was reached.
  const shortages = useShortages().data;
  const simulated = !!shortages?.items.some((s) => s.decisionIssue?.simulated);
  const empty = filter !== 'all' ? T.noTaskForRole(filter) : simulated ? T.NO_TASK_SIMULATED : T.NO_OPEN_TASK;
  // Under an empty list, how its tasks come to exist; and where a decision would make one, the way to the shortage that
  // waits for it. Where the issues are simulated no decision task comes, but a release still opens a packing task.
  const how = simulated && filter !== 'Packer' ? null : T.howTasksCome(filter);
  const waiting = shortages?.items.find((s) => s.state === 'decision_required');
  const toShortage =
    filter !== 'Packer' && waiting ? `#/shortages/${encodeURIComponent(waiting.episodeId)}` : null;
  return (
    <>
      <div className="tasks-tools">
        <SegmentedControl
          size="sm"
          value={filter}
          onChange={(v) => onFilter(v as Filter)}
          aria-label={T.FILTER_LABEL}
          data-testid="tasks-filter"
          data={[
            { value: 'all', label: T.filterAll(items.length) },
            ...ROLES.map((role) => ({
              value: role,
              label: T.filterRole(role, items.filter((t) => t.roleLabel === role).length),
            })),
          ]}
        />
        <Text size="sm" fw={600} className="tasks-waiting-count" data-testid="tasks-waiting-for-you">
          {T.waitingLine(items, items.filter((t) => !T.answerable(t)).length)}
        </Text>
        <Text size="sm" c="dimmed" className="tasks-order">
          {T.TASKS_ORDER}
        </Text>
      </div>
      {shown.length === 0 ? (
        <div className="tasks-empty-box">
          <Text className="tasks-empty" data-testid="tasks-empty">
            {empty}
          </Text>
          {how || toShortage ? (
            <Group gap="sm" wrap="wrap" className="tasks-empty-how">
              {how ? (
                <Text size="sm" data-testid="tasks-empty-how">
                  {how}
                </Text>
              ) : null}
              {toShortage ? (
                <Button
                  component="a"
                  href={toShortage}
                  size="xs"
                  variant="default"
                  rightSection={<IconChevronRight size={14} aria-hidden />}
                  data-testid="tasks-empty-shortage"
                >
                  {W.SEE_THE_SHORTAGE}
                </Button>
              ) : null}
            </Group>
          ) : null}
        </div>
      ) : (
        <ul className="tasks-list" aria-label={T.TASKS_TITLE} data-testid="tasks-open">
          {shown.map((task) => (
            <TaskRow key={task.taskId} task={task} timeZone={timeZone} now={now} />
          ))}
        </ul>
      )}
      <Answered tasks={answered} timeZone={timeZone} filter={filter} />
    </>
  );
}

/** One task in the list: its kind and title, what it belongs to and where it is routed, its state and "Open task". */
function TaskRow({ task, timeZone, now }: { task: Task; timeZone: string; now: number }) {
  const { shown, words } = useTaskShown(task);
  const titleId = useId();
  const answers = T.answersWords(task);
  return (
    <li className="tasks-row" data-shown={shown} data-testid={`task-row-${task.taskId}`}>
      <div className="tasks-row-main">
        <div className="tasks-row-line">
          <KindChip kind={task.kind} />
          <span className="tasks-row-title" id={titleId}>
            {task.title}
          </span>
        </div>
        <div className="tasks-row-meta">
          <Anchor href={belongsHref(task)} size="sm" aria-describedby={titleId} data-testid="task-belongs">
            {belongsWords(task)}
          </Anchor>
          {answers ? <span>{answers}</span> : null}
          <span>{T.taskNumber(task.taskId)}</span>
          <span data-testid="task-routed">{T.routedTo(task)}</span>
          {/* A read-only copy of an inspection is answered in the product's own Workflow inbox. */}
          {task.kind === 'inspection' && task.readOnly ? (
            <span data-testid="task-answered-in">{T.answeredIn(task)}</span>
          ) : null}
        </div>
      </div>
      <div className="tasks-row-side">
        <div className="tasks-row-state">
          <StateBadge shown={shown} kind={task.kind} words={words} testId="task-state" />
          {task.open ? (
            <Waiting task={task} timeZone={timeZone} now={now} />
          ) : task.completedAt ? (
            <span className="tasks-waiting">{T.answeredAt(actionTime(task.completedAt, timeZone))}</span>
          ) : null}
        </div>
        <Button
          component="a"
          href={taskHref(task.taskId)}
          onClick={() => rememberOpened(task.taskId)}
          size="sm"
          variant={task.open && T.answerable(task) ? 'filled' : 'default'}
          rightSection={<IconChevronRight size={16} aria-hidden />}
          aria-label={T.openTaskName(task, words, T.answerable(task) ? T.OPEN_TASK : T.VIEW_TASK)}
          data-task-link={task.taskId}
          data-testid="task-open"
        >
          {T.answerable(task) ? T.OPEN_TASK : T.VIEW_TASK}
        </Button>
      </div>
    </li>
  );
}

/** The tasks answered in the last 24 hours, folded under the open ones. */
function Answered({ tasks, timeZone, filter }: { tasks: Task[]; timeZone: string; filter: Filter }) {
  const [open, setOpen] = useState(false);
  const listId = useId();
  return (
    <div className="tasks-answered" data-testid="tasks-answered">
      <button
        type="button"
        className="tasks-fold"
        aria-expanded={open}
        aria-controls={listId}
        onClick={() => setOpen((o) => !o)}
        data-testid="tasks-answered-fold"
      >
        {open ? <IconChevronDown size={16} aria-hidden /> : <IconChevronRight size={16} aria-hidden />}
        <span>{T.ANSWERED_LATELY}</span>
        <span className="tasks-count">{T.answeredCount(tasks.length)}</span>
      </button>
      <div id={listId} hidden={!open}>
        {!open ? null : tasks.length === 0 ? (
          <Text size="sm" c="dimmed" className="tasks-empty">
            {T.noneAnswered(filter)}
          </Text>
        ) : (
          <ul className="tasks-list tasks-list-answered" aria-label={T.ANSWERED_LATELY}>
            {tasks.map((task) => (
              <AnsweredRow key={task.taskId} task={task} timeZone={timeZone} />
            ))}
          </ul>
        )}
      </div>
    </div>
  );
}

function AnsweredRow({ task, timeZone }: { task: Task; timeZone: string }) {
  const { shown, words } = useTaskShown(task);
  const answer = T.answerWords(task);
  return (
    <li className="tasks-row" data-shown={shown} data-testid={`task-row-${task.taskId}`}>
      <div className="tasks-row-main">
        <div className="tasks-row-line">
          <KindChip kind={task.kind} />
          <span className="tasks-row-title">{task.title}</span>
        </div>
        <div className="tasks-row-meta">
          <span>{T.taskNumber(task.taskId)}</span>
          {answer ? <span>{T.answerLine(answer)}</span> : null}
          {task.completedAt ? <span>{T.answeredAt(actionTime(task.completedAt, timeZone))}</span> : null}
          {task.userName ? <span>{T.recordedOn(task.userName)}</span> : null}
          <span>{T.routedTo(task)}</span>
        </div>
      </div>
      <div className="tasks-row-side">
        <StateBadge shown={shown} kind={task.kind} words={words} testId="task-state" />
        <Button
          component="a"
          href={taskHref(task.taskId)}
          onClick={() => rememberOpened(task.taskId)}
          size="sm"
          variant="default"
          rightSection={<IconChevronRight size={16} aria-hidden />}
          aria-label={T.openTaskName(task, words)}
          data-task-link={task.taskId}
          data-testid="task-open"
        >
          {T.OPEN_TASK}
        </Button>
      </div>
    </li>
  );
}

/** The same tasks in the product's own list, an administrator's page: only on an installation that gives its address. */
function AdministratorList({ url }: { url: string }) {
  const signInId = useId();
  return (
    <Text size="sm" c="dimmed" className="tasks-foot" data-testid="tasks-admin-list">
      {T.ADMIN_LIST_LEAD}
      <Anchor
        href={url}
        target="_blank"
        rel="noopener"
        inherit
        aria-describedby={signInId}
        data-testid="tasks-admin-link"
      >
        {T.ADMIN_LIST_LINK}
        <IconExternalLink size={13} aria-hidden className="tasks-external" />
        <VisuallyHidden>{W.OPENS_NEW_TAB}</VisuallyHidden>
      </Anchor>
      .
      <SignInLine id={signInId} account="worklist" testId="tasks-admin-sign-in" />
    </Text>
  );
}
