// The body of one task's page, under its title and the line of where it is routed: the task's form (a decision's
// choices, a packing task's own actions, or an inspection's Mark inspected), then its facts as the product holds them
// (what it is about, its own status, when it was opened and answered, its answer and the workflow user the product
// recorded), then the task itself, folded.
import { Anchor } from '@mantine/core';
import { fullDateTime } from '@/api/format';
import type { Task } from '@/api/types';
import { ShortageDecisionForm } from './DecisionForm';
import { HumidityDecisionForm } from './HumidityForm';
import { InspectionForm } from './InspectionForm';
import { PackingTaskForm } from './PackingForm';
import { Details } from '@/panels/Details';
import { releaseDetail } from '@/panels/shortage/afterWords';
import { belongsHref } from './parts';
import { ProductFold } from './ProductFold';
import * as T from './words';

/** The link to what the task belongs to, in words that say where it goes. */
function aboutWords(task: Task): string {
  const b = task.belongsTo;
  if (b.type === 'decision_issue') return T.SEE_SHORTAGE;
  if (b.type === 'release') return T.OPEN_PACKING_LIST;
  return T.SEE_HUMIDITY;
}

export function TaskBody({ task, timeZone }: { task: Task; timeZone: string }) {
  const answer = T.answerWords(task);
  return (
    <>
      {task.kind === 'shortage_decision' ? <ShortageDecisionForm task={task} timeZone={timeZone} /> : null}
      {task.kind === 'humidity_decision' ? <HumidityDecisionForm task={task} timeZone={timeZone} /> : null}
      {task.kind === 'packing' ? <PackingTaskForm task={task} timeZone={timeZone} /> : null}
      {task.kind === 'inspection' ? <InspectionForm task={task} timeZone={timeZone} /> : null}
      <TaskFacts task={task} timeZone={timeZone} answer={answer} />
      <ProductFold task={task} />
    </>
  );
}

function TaskFacts({ task, timeZone, answer }: { task: Task; timeZone: string; answer: string | null }) {
  return (
    <dl className="task-facts" data-testid="task-facts">
      <dt>{T.FACT_ABOUT}</dt>
      <dd>
        <Anchor href={belongsHref(task)} size="sm" data-testid="task-about">
          {aboutWords(task)}
        </Anchor>
        {task.belongsTo.type === 'release' ? (
          <Details lines={[releaseDetail(task.belongsTo.releaseId)]} testId="task-about-ids" />
        ) : null}
      </dd>
      <dt>{T.FACT_STATUS}</dt>
      <dd data-testid="task-product-status">{task.state}</dd>
      <dt>{T.FACT_OPENED}</dt>
      <dd>{fullDateTime(task.createdAt, timeZone)}</dd>
      <dt>{T.FACT_ANSWERED}</dt>
      <dd data-testid="task-answered">
        {task.completedAt ? fullDateTime(task.completedAt, timeZone) : T.NOT_YET}
      </dd>
      {answer ? (
        <>
          <dt>{T.FACT_ANSWER}</dt>
          <dd data-testid="task-answer">{answer}</dd>
        </>
      ) : null}
      {task.userName ? (
        <>
          <dt>{T.FACT_RECORDED}</dt>
          <dd>{T.workflowUser(task.userName)}</dd>
        </>
      ) : null}
    </dl>
  );
}
