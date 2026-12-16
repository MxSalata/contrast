// The form of a release's packing task: the release in four figures, then the task's own two actions as buttons
// named for what they do, each with the action the product records beside it, then the release's totals by
// ingredient. "Mark packing started" sends the packing list's own start, followed as the packing list follows it, so
// a press here and a press there are one and the same act; "Cancel release" opens the release's own cancel dialog,
// because cancelling the release is how Contrast withdraws its packing task. From the press until the product has
// answered the task, the strip that says it is being recorded; once answered, the strip that says what became of it.
import { Alert, Box, Button, Group, Table, Text } from '@mantine/core';
import { IconAlertTriangle } from '@tabler/icons-react';
import { useId, useState } from 'react';
import { newAction } from '@/api/client';
import { actionTime, count } from '@/api/format';
import { keys, useRelease } from '@/api/hooks';
import { useHeldLine } from '@/api/ownChange';
import type { Release, Task } from '@/api/types';
import * as W from '@/api/words';
import { LostLine } from '@/panels/LostLine';
import { releaseDetail } from '@/panels/shortage/afterWords';
import { CancelReleaseDialog, StartAsk, usePackingStart, useStartUnderWay } from '@/panels/packing';
import * as P from '@/panels/packing/words';
import { packingListHref } from '@/routes';
import { ChoiceForm, useAnsweredElsewhere, type FormStage } from './ChoiceForm';
import { useRecording } from './state';
import * as T from './words';

/** The release in four figures and the way to its whole packing list. */
function ReleaseAround({ release }: { release: Release }) {
  const t = release.totals;
  const figures: [string, number][] = [
    [T.RELEASE_FIGURES.orders, t.orders],
    [T.RELEASE_FIGURES.baskets, t.baskets],
    [release.state === 'cancelled' ? T.RELEASE_FIGURES.unitsCancelled : T.RELEASE_FIGURES.units, t.units],
    [T.RELEASE_FIGURES.lots, t.lots],
  ];
  return (
    <section
      className="task-around task-around-release"
      aria-label={T.AROUND_HEADING}
      data-testid="task-around"
    >
      <dl className="task-figures" data-testid="task-release-figures">
        {figures.map(([label, n]) => (
          <div key={label} className="task-figure">
            <dd>{count(n)}</dd>
            <dt>{label}</dt>
          </div>
        ))}
      </dl>
      <a
        href={packingListHref(release.releaseId)}
        className="task-around-link"
        data-testid="task-open-packing-list"
      >
        {T.OPEN_PACKING_LIST}
      </a>
    </section>
  );
}

/**
 * The release's totals by ingredient, under the actions: a release can hold many ingredients, and the actions stay
 * within the first screen above them.
 */
function ReleaseTotals({ release }: { release: Release }) {
  const t = release.totals;
  const headingId = useId();
  return (
    <section className="task-totals" aria-labelledby={headingId}>
      <h3 className="task-h3" id={headingId}>
        {P.PARTS_HEADING}
      </h3>
      <Table aria-labelledby={headingId} verticalSpacing={4} className="task-parts" data-testid="task-parts">
        <Table.Thead>
          <Table.Tr>
            <Table.Th scope="col">{P.PART_COLUMNS.part}</Table.Th>
            <Table.Th scope="col" ta="right">
              {P.PART_COLUMNS.units}
            </Table.Th>
            <Table.Th scope="col" ta="right">
              {P.PART_COLUMNS.lots}
            </Table.Th>
          </Table.Tr>
        </Table.Thead>
        <Table.Tbody>
          {release.perPart.map((p) => (
            <Table.Tr key={p.partId}>
              <Table.Th scope="row" fw={400}>
                {p.partName}
              </Table.Th>
              <Table.Td ta="right">{count(p.units)}</Table.Td>
              <Table.Td ta="right">{count(p.lots)}</Table.Td>
            </Table.Tr>
          ))}
          <Table.Tr>
            <Table.Th scope="row">{P.TOTAL}</Table.Th>
            <Table.Td ta="right" fw={600}>
              {count(t.units)}
            </Table.Td>
            <Table.Td ta="right" fw={600}>
              {count(t.lots)}
            </Table.Td>
          </Table.Tr>
        </Table.Tbody>
      </Table>
    </section>
  );
}

export function PackingTaskForm({ task, timeZone }: { task: Task; timeZone: string }) {
  const belongs = task.belongsTo;
  const releaseId = belongs.type === 'release' ? belongs.releaseId : '';
  const read = useRelease(releaseId === '' ? null : releaseId);
  const start = usePackingStart(releaseId);
  const starting = useStartUnderWay(releaseId);
  const held = useHeldLine(keys.release(releaseId));
  const recording = useRecording(task);
  const [cancelling, setCancelling] = useState(false);
  const headingId = useId();
  const startNoteId = useId();
  const startWordId = useId();
  const cancelNoteId = useId();
  const cancelWordId = useId();
  // An answer sent from this page: a start for this release (here or on its packing list) not refused, or a press of
  // the reader's own on the release still held (a start or a cancel). A release that only reads started or cancelled
  // was answered elsewhere.
  const sent = held !== null || start.underWay || (start.attempt !== null && start.message === null);
  const elsewhere = useAnsweredElsewhere(task, sent);
  if (belongs.type !== 'release') return null;

  const release = read.data?.release;
  const place = { href: packingListHref(releaseId), words: T.OPEN_PACKING_LIST };
  const at = (iso: string | null | undefined) => (iso ? actionTime(iso, timeZone) : null);

  let stage: FormStage;
  if (!task.open) {
    if (task.answer === 'Started') {
      const when = at(release?.packingStartedAt ?? task.completedAt);
      stage = {
        stage: 'done',
        line: `${when ? `${T.packingStartedAt(when)} ` : ''}${T.taskAnswered(task.taskId, 'Started')}`,
        elsewhere,
      };
    } else if (task.answer) {
      const cancelled = release?.state === 'cancelled' ? at(release.cancelledAt) : null;
      stage = {
        stage: 'ended',
        line: `${cancelled ? `${T.releaseCancelledAt(cancelled)} ` : ''}${T.taskAnswered(task.taskId, task.answer)}`,
        details: [releaseDetail(releaseId)],
      };
    } else return null;
  } else if (task.readOnly) {
    stage = { stage: 'read_only', line: T.READ_ONLY_SHARED };
  } else if (recording || start.underWay) {
    const line =
      release?.state === 'cancelled'
        ? T.recordingWithdrawn(task.taskId, at(release.cancelledAt))
        : T.recordingStarted(
            task.taskId,
            start.attempt ? actionTime(new Date(start.attempt.sentAt).toISOString(), timeZone) : null,
          );
    stage = { stage: 'recording', pressed: null, others: [], line };
  } else if (!release) {
    stage = read.isError
      ? { stage: 'still', line: T.RELEASE_NOT_READ, retry: () => void read.refetch() }
      : { stage: 'still', line: T.LOADING_RELEASE, busy: true };
  } else if (
    release.state !== 'released' ||
    release.packingTask.state !== 'open' ||
    release.packingStartedAt
  ) {
    stage = { stage: 'still', line: T.NOT_ANSWERABLE_PACKING };
  } else stage = { stage: 'choose' };

  const off = start.resetting || held !== null;
  const actions = (
    <section className="task-choose" aria-labelledby={headingId}>
      <h3 className="task-h3" id={headingId}>
        {T.ownActions(task.taskId)}
      </h3>
      <div role="group" aria-labelledby={headingId} className="task-choices" data-testid="task-actions-group">
        <div className="task-choice task-action" data-testid="task-action-Started">
          <div className="task-choice-head">
            <span className="task-action-word" id={startWordId}>
              {T.taskAction('Started')}
            </span>
          </div>
          <StartAsk
            onStart={() => start.send(newAction(), true)}
            disabled={off}
            testId="task-start"
            button={(ask, disabled) => (
              <Button
                fullWidth
                size="md"
                className="task-choice-button"
                onClick={ask}
                disabled={disabled}
                aria-describedby={`${startWordId} ${startNoteId}`}
                data-testid="task-press-Started"
              >
                {P.START_PACKING}
              </Button>
            )}
          />
          <Text size="sm" id={startNoteId} className="task-choice-lines">
            {P.START_CANNOT_CANCEL}
          </Text>
        </div>
        <div className="task-choice task-action" data-testid="task-action-Withdrawn">
          <div className="task-choice-head">
            <span className="task-action-word" id={cancelWordId}>
              {T.taskAction('Withdrawn')}
            </span>
          </div>
          <Button
            fullWidth
            size="md"
            variant="outline"
            color="red"
            className="task-choice-button task-withdraw"
            onClick={() => setCancelling(true)}
            disabled={off || starting}
            aria-describedby={`${cancelWordId} ${cancelNoteId}`}
            data-testid="task-press-Withdrawn"
          >
            {W.CANCEL_RELEASE}
          </Button>
          <Text size="sm" id={cancelNoteId} className="task-choice-lines">
            {T.withdrawsLine(release?.totals.orders ?? 0)}
          </Text>
        </div>
      </div>
    </section>
  );

  const below =
    stage.stage !== 'choose' ? null : start.lostAnswer ? (
      <LostLine pressed={start.pressedContext} words={W.LOST_START_TASK} testId="task-start-lost" />
    ) : start.message ? (
      <Alert
        role="alert"
        color={start.sameKeyAgain ? 'yellow' : 'red'}
        icon={<IconAlertTriangle size={18} aria-hidden />}
        data-testid="task-refused"
      >
        <Group gap="sm" align="center" wrap="wrap">
          <Text size="sm">{start.message}</Text>
          {start.sameKeyAgain && start.attempt ? (
            <Button
              size="xs"
              variant="light"
              onClick={() => start.send(start.attempt!.action, false)}
              disabled={start.resetting}
              data-testid="task-start-again"
            >
              {W.TRY_AGAIN}
            </Button>
          ) : null}
        </Group>
      </Alert>
    ) : null;

  return (
    <>
      <ChoiceForm
        task={task}
        around={release ? <ReleaseAround release={release} /> : null}
        sentence=""
        cards={[]}
        stage={stage}
        place={place}
        pending={null}
        onPress={() => undefined}
        below={below ? <Box mt="sm">{below}</Box> : null}
        choose={actions}
        after={release ? <ReleaseTotals release={release} /> : null}
      />
      {release ? (
        <CancelReleaseDialog release={release} opened={cancelling} onClose={() => setCancelling(false)} />
      ) : null}
    </>
  );
}
