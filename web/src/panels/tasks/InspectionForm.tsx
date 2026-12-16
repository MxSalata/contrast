// The form of an inspection task, which follows the choice to inspect a damp spell's stock: the damp spell it follows,
// where the humidity alert still shows it, then one button, "Mark inspected", which answers the task Done in Supply
// Chain Orchestrator as the workflow user contrast_sam, as a person who answers it in the product's own Workflow inbox
// does. From the press until the product holds the answer, the strip that says it is being recorded; once answered,
// the strip that says when. Where this page cannot answer the task, one line says why in place of the button.
import { Alert, Box, Button, Group, Text } from '@mantine/core';
import { IconAlertTriangle, IconLock } from '@tabler/icons-react';
import { useMutation, useQueryClient } from '@tanstack/react-query';
import { useId } from 'react';
import { markInspected, newAction, type Action } from '@/api/client';
import { actionTime } from '@/api/format';
import { keys, useWorkspaceInfo } from '@/api/hooks';
import type { Task, TaskEnvelope } from '@/api/types';
import { HUMIDITY_HREF, useWeatherStatus } from '@/panels/humidity';
import { ChoiceForm, useAnsweredElsewhere, type FormStage } from './ChoiceForm';
import { SpellAround } from './HumidityForm';
import * as I from './inspectionWords';
import * as T from './words';
import './inspection.css';

/** The workflow role whose tasks wait for their answer, which this page can give. */
export const INSPECTORS_ROLE = 'ContrastInspectors';
/** The workflow user the button records; a task answered by another user was answered in the product's own inbox. */
export const MARKED_BY = 'contrast_sam';

/** POST /tasks/{taskId}/inspected; its answer, the task as the product now holds it, replaces the task's own read. */
export function useMarkInspected(taskId: string) {
  const client = useQueryClient();
  return useMutation<TaskEnvelope, Error, Action>({
    mutationFn: (action) => markInspected(taskId, action),
    onSuccess: (answer) => client.setQueryData(keys.task(taskId), answer),
    onSettled: () => {
      void client.invalidateQueries({ queryKey: keys.tasks });
      void client.invalidateQueries({ queryKey: keys.info });
    },
  });
}

export function InspectionForm({ task, timeZone }: { task: Task; timeZone: string }) {
  const status = useWeatherStatus();
  const info = useWorkspaceInfo();
  const mark = useMarkInspected(task.taskId);
  const headingId = useId();
  const wordId = useId();
  const noteId = useId();
  const sent = mark.isPending || mark.isSuccess;
  const elsewhere = useAnsweredElsewhere(task, sent);
  const belongs = task.belongsTo;
  if (belongs.type !== 'humidity_decision') return null;

  const data = status.data;
  const spellShown = !!data?.episode && data.episode.exposureEpisodeId === belongs.episodeId;
  const around = data && spellShown ? <SpellAround status={data} /> : null;

  if (task.open && task.readOnly) {
    const why =
      info.data?.mode === 'demo'
        ? I.READ_ONLY_DEMO
        : task.role !== INSPECTORS_ROLE
          ? I.NOBODY_WAITS
          : I.READ_ONLY_WORKSPACE;
    return (
      <div className="task-form" data-testid="task-form" data-stage="read_only">
        {around}
        <Group gap={6} wrap="nowrap" align="flex-start" className="task-still">
          <IconLock size={16} aria-hidden />
          <Text size="sm" data-testid="task-read-only">
            {why}
          </Text>
        </Group>
      </div>
    );
  }

  let stage: FormStage;
  if (!task.open) {
    if (!task.answer) return null;
    const when =
      task.completedAt && task.userName === MARKED_BY ? actionTime(task.completedAt, timeZone) : null;
    stage =
      task.answer === 'Done'
        ? {
            stage: 'done',
            line: `${when ? `${I.markedAt(when)} ` : ''}${T.taskAnswered(task.taskId, 'Done')}`,
            elsewhere,
          }
        : { stage: 'ended', line: T.taskAnswered(task.taskId, task.answer) };
  } else if (mark.isPending) {
    stage = { stage: 'recording', pressed: null, others: [], line: I.recordingDone(task.taskId) };
  } else stage = { stage: 'choose' };

  const choose = (
    <section className="task-choose" aria-labelledby={headingId}>
      <h3 className="task-h3" id={headingId}>
        {I.answerHeading(task.taskId)}
      </h3>
      <div className="task-choices inspection-choices" data-testid="task-actions-group">
        <div className="task-choice task-action" data-testid="task-action-Done">
          <div className="task-choice-head">
            <span className="task-action-word" id={wordId}>
              {T.taskAction('Done')}
            </span>
          </div>
          <Button
            fullWidth
            size="md"
            className="task-choice-button"
            onClick={() => mark.mutate(newAction())}
            aria-describedby={`${wordId} ${noteId}`}
            data-task-press
            data-testid="task-mark-inspected"
          >
            {I.MARK_INSPECTED}
          </Button>
          <Text size="sm" id={noteId} className="task-choice-lines">
            {I.marksDone(task.taskId)}
          </Text>
        </div>
      </div>
      <Text size="sm" className="inspection-inbox" data-testid="task-inbox-line">
        {I.INBOX_TOO}
      </Text>
    </section>
  );

  const below =
    stage.stage === 'choose' && mark.error ? (
      <Alert
        role="alert"
        color="red"
        variant="light"
        icon={<IconAlertTriangle size={18} aria-hidden />}
        data-testid="task-refused"
      >
        {mark.error.message}
      </Alert>
    ) : null;

  return (
    <ChoiceForm
      task={task}
      around={around}
      sentence=""
      cards={[]}
      stage={stage}
      place={{ href: HUMIDITY_HREF, words: T.SEE_HUMIDITY }}
      pending={null}
      onPress={() => undefined}
      below={below ? <Box mt="sm">{below}</Box> : null}
      choose={choose}
    />
  );
}
