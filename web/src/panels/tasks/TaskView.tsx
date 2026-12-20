// One workflow task at #/tasks/<taskId>, read from GET /tasks/{taskId} and asked again every 5 seconds while it is
// open: what kind it is and its number in the product, its title, its state, how long it has waited, the role it is
// routed to (a role, never a person: nobody signs in as it) and its facts.
import { Alert, Anchor, Group, Loader, Paper, Stack, Text, Title } from '@mantine/core';
import { IconAlertTriangle, IconArrowLeft, IconUser } from '@tabler/icons-react';
import { useLayoutEffect, useRef, type RefObject } from 'react';
import { ApiError } from '@/api/client';
import { actionTime } from '@/api/format';
import { useTask, useWorkspaceInfo } from '@/api/hooks';
import type { Task } from '@/api/types';
import * as W from '@/api/words';
import { TASKS_HREF } from '@/routes';
import { BackToBoard, StateBadge, useNow, Waiting } from './parts';
import { useTaskPageShown } from './state';
import { TaskBody } from './TaskBody';
import { rememberOpened } from './opened';
import * as T from './words';
import './tasks.css';

export function TaskView({ taskId }: { taskId: string }) {
  const task = useTask(taskId);
  const info = useWorkspaceInfo();
  const timeZone = info.data?.rules.timeZone;
  const heading = useRef<HTMLHeadingElement>(null);
  const shown = task.data?.task;
  const missing = task.error instanceof ApiError && task.error.status === 404;

  // The page opens at its top; its title takes the focus once it is drawn, or the sentence in its place.
  useLayoutEffect(() => {
    window.scrollTo(0, 0);
  }, []);
  const drawn = shown && timeZone ? 'task' : task.isError ? 'error' : null;
  useLayoutEffect(() => {
    if (drawn) heading.current?.focus({ preventScroll: true });
  }, [drawn]);

  return (
    <section className="tasks-view" aria-labelledby="task-heading" data-testid="task-view">
      <Group gap="lg" className="tasks-back">
        <Anchor
          href={TASKS_HREF}
          size="sm"
          className="tasks-back-link"
          onClick={() => rememberOpened(taskId)}
          data-testid="all-tasks"
        >
          <IconArrowLeft size={15} aria-hidden />
          {T.ALL_TASKS}
        </Anchor>
        <BackToBoard />
      </Group>
      <Paper withBorder radius="md" className="tasks-paper">
        {shown && timeZone ? (
          <TaskPage task={shown} timeZone={timeZone} heading={heading} />
        ) : task.isError && (missing || !shown) ? (
          <>
            <Title order={2} id="task-heading" ref={heading} tabIndex={-1} className="tasks-title">
              {missing ? T.NO_SUCH_TASK : T.TASK_NOT_READ}
            </Title>
            <Alert
              role="alert"
              color="yellow"
              icon={<IconAlertTriangle size={18} aria-hidden />}
              maw={560}
              mt="sm"
            >
              <Stack gap="xs" align="flex-start">
                <Text size="sm">{task.error instanceof ApiError ? task.error.message : W.NO_ANSWER}</Text>
                {missing ? null : (
                  <Anchor component="button" type="button" size="sm" onClick={() => void task.refetch()}>
                    {W.TRY_AGAIN}
                  </Anchor>
                )}
              </Stack>
            </Alert>
          </>
        ) : (
          <>
            <Title order={2} id="task-heading" className="tasks-title">
              {T.workflowTask(taskId)}
            </Title>
            <Group gap="sm" role="status" py="md">
              <Loader size="sm" aria-hidden />
              <Text size="sm">{T.LOADING_TASK}</Text>
            </Group>
          </>
        )}
      </Paper>
    </section>
  );
}

function TaskPage({
  task,
  timeZone,
  heading,
}: {
  task: Task;
  timeZone: string;
  heading: RefObject<HTMLHeadingElement | null>;
}) {
  const { shown, words } = useTaskPageShown(task);
  const now = useNow();
  return (
    <div className="task-page" data-shown={shown}>
      <div className="task-head">
        <div className="task-head-main">
          <p className="tasks-eyebrow" data-testid="task-eyebrow">
            {T.eyebrowOf(task)}
          </p>
          <Title
            order={2}
            id="task-heading"
            ref={heading}
            tabIndex={-1}
            className="tasks-title"
            data-testid="task-heading"
          >
            {task.title}
          </Title>
        </div>
        <div className="task-head-side">
          <StateBadge shown={shown} kind={task.kind} words={words} testId="task-state" />
          {task.open ? (
            <span className="task-times">
              {T.opened(actionTime(task.createdAt, timeZone))} ·{' '}
              <Waiting task={task} timeZone={timeZone} now={now} />
            </span>
          ) : task.completedAt ? (
            <span className="task-times">{T.answeredAt(actionTime(task.completedAt, timeZone))}</span>
          ) : null}
        </div>
      </div>
      {/* The line names the workflow user the product records for the task's kind. An inspection task's form names the
          user its button records, and the product's own inbox records whoever signs in there, so it has no such line. */}
      <p className="task-routed" data-testid="task-routed">
        <IconUser size={16} aria-hidden className="task-routed-icon" />
        <span>
          {T.routedTo(task)}.
          {task.readOnly || task.kind === 'inspection' ? null : ` ${T.routedNoSignIn(task.kind)}`}
        </span>
      </p>
      <TaskBody task={task} timeZone={timeZone} />
    </div>
  );
}
