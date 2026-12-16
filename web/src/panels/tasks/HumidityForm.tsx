// The form of a decision task on a damp spell, as the shortage's: the decision's two choices, Inspect and Dismiss, by
// letter, each with what it means and what it does as the humidity alert says it. A press decides through the humidity
// alert's own decision call. Where this workspace may not make the decision, the alert's own read-only sentence stands
// in place of the buttons.
import { Alert, Box, Group, Text } from '@mantine/core';
import { IconAlertTriangle, IconLock } from '@tabler/icons-react';
import { useState } from 'react';
import { ApiError, newAction } from '@/api/client';
import { actionTime } from '@/api/format';
import { keys, useWorkspaceInfo } from '@/api/hooks';
import { isLost } from '@/api/ownChange';
import type { Task } from '@/api/types';
import * as W from '@/api/words';
import { LostLine } from '@/panels/LostLine';
import { HUMIDITY_HREF, useDecideHumidity, useWeatherStatus } from '@/panels/humidity';
import { stateSentence } from '@/panels/humidity/DecideArea';
import { placeName, placeTitle, type HumidityOptionId, type WeatherStatus } from '@/panels/humidity/status';
import * as H from '@/panels/humidity/words';
import { ChoiceForm, useAnsweredElsewhere, type ChoiceCard, type FormStage } from './ChoiceForm';
import { useReadSinceClosed, useRecording } from './state';
import * as T from './words';

/** The humidity alert's first line about the spell, under its place. */
export function SpellAround({ status }: { status: WeatherStatus }) {
  const e = status.episode;
  if (!e) return null;
  const estimated = status.sourceFacts ? status.sourceFacts.modelled : status.source === 'fixture';
  return (
    <section className="task-around" aria-label={T.AROUND_HEADING} data-testid="task-around">
      <Text size="sm" fw={600}>
        {H.spellAt(placeTitle(status))}
      </Text>
      <Text size="sm" mt={4} data-testid="task-around-spell">
        {H.firstSpell(
          estimated,
          placeName(status),
          status.threshold,
          e.hours,
          e.peak,
          e.state === 'active' || !e.endedAt,
        )}
      </Text>
      <a href={HUMIDITY_HREF} className="task-around-link" data-testid="task-see-humidity">
        {T.SEE_HUMIDITY}
      </a>
    </section>
  );
}

export function HumidityDecisionForm({ task, timeZone }: { task: Task; timeZone: string }) {
  const belongs = task.belongsTo;
  const status = useWeatherStatus();
  const info = useWorkspaceInfo();
  const decide = useDecideHumidity();
  const recording = useRecording(task);
  const readSince = useReadSinceClosed(task, keys.weather, status);
  const [pressed, setPressed] = useState<{ optionId: HumidityOptionId; at: number } | null>(null);
  const sent = recording || (pressed !== null && !(decide.error instanceof ApiError));
  const elsewhere = useAnsweredElsewhere(task, sent);
  const place = { href: HUMIDITY_HREF, words: T.SEE_HUMIDITY };
  if (belongs.type !== 'humidity_decision') return null;

  const data = status.data;
  const decision =
    data?.humidityDecision?.decisionIssueId === belongs.decisionIssueId ? data.humidityDecision : null;
  const spellShown = !!data?.episode && data.episode.exposureEpisodeId === belongs.episodeId;
  const where = data ? placeName(data) : H.THE_WAREHOUSE;
  const cards: ChoiceCard[] = (task.choices ?? []).map((c) => ({
    letter: c.letter,
    optionId: c.optionId,
    name: c.name,
    lines:
      c.optionId === 'inspect' ? [H.inspectMeans(where), H.INSPECT_DOES] : [H.DISMISS_MEANS, H.DISMISS_DOES],
  }));
  const nameOf = (letter: string) => task.choices?.find((c) => c.letter === letter)?.name ?? null;
  const readOnly = task.readOnly || !!decision?.readOnly;

  const send = (optionId: HumidityOptionId) => {
    setPressed({ optionId, at: Date.now() });
    decide.mutate({ decisionIssueId: belongs.decisionIssueId, request: { optionId }, action: newAction() });
  };

  let stage: FormStage;
  // The card the decision names, for its label once the press is sent or the task answered.
  let decided: { optionId: string; time: string | null } | null = null;
  // As a shortage's: a task the product has closed with one of its choices waits for the humidity alert's read, asked
  // after the decision, before it says Done, and is drawn as being recorded, below, while the decision still reads
  // deciding.
  if (!task.open && !readSince && decision?.state !== 'deciding' && task.answer && nameOf(task.answer)) {
    stage = status.isError
      ? {
          stage: 'still',
          line: T.closedHumidityNotRead(task.taskId, task.answer),
          retry: () => void status.refetch(),
        }
      : { stage: 'still', line: T.LOADING_HUMIDITY, busy: true };
  } else if (!task.open && decision?.state !== 'deciding') {
    const name = task.answer ? nameOf(task.answer) : null;
    if (task.answer && name) {
      // The alert's own sentence for the decision where it is read and decided; else the choice and its time.
      const own = decision?.state === 'decided' ? stateSentence(decision, timeZone, where) : null;
      const when = decision?.chosen?.decidedAt ?? task.completedAt;
      const head = own ?? (when ? W.decidedLine(actionTime(when, timeZone), name, task.answer) : '');
      const answered = task.choices?.find((c) => c.letter === task.answer);
      decided = answered
        ? { optionId: answered.optionId, time: when ? actionTime(when, timeZone) : null }
        : null;
      stage = {
        stage: 'done',
        line: `${head} ${T.taskAnswered(task.taskId, task.answer)}`.trim(),
        elsewhere,
      };
    } else if (task.answer && task.answer !== 'Withdrawn') {
      stage = {
        stage: 'ended',
        line: decision ? stateSentence(decision, timeZone, where) : H.DECIDED_IN_WORKLIST,
      };
    } else return null;
  } else if (readOnly && task.open) {
    stage = { stage: 'still', line: '' };
  } else if (recording || decision?.state === 'deciding' || decision?.state === 'decided') {
    const mine = pressed ? task.choices?.find((c) => c.optionId === pressed.optionId) : null;
    const chosen = decision?.chosen
      ? task.choices?.find((c) => c.optionId === decision.chosen!.optionId)
      : null;
    const shown = mine ?? chosen ?? null;
    const at = mine ? new Date(pressed!.at).toISOString() : (decision?.chosen?.decidedAt ?? null);
    decided = shown ? { optionId: shown.optionId, time: null } : null;
    stage = {
      stage: 'recording',
      pressed:
        shown && at
          ? { choice: T.choiceButton(shown.letter, shown.name), time: actionTime(at, timeZone) }
          : null,
      others: cards.filter((c) => c.optionId !== shown?.optionId),
    };
  } else if (!data) {
    stage = status.isError
      ? { stage: 'still', line: T.HUMIDITY_NOT_READ, retry: () => void status.refetch() }
      : { stage: 'still', line: T.LOADING_HUMIDITY, busy: true };
  } else if (decision?.state === 'failed') {
    stage = { stage: 'still', line: W.failedSentence(decision.failureCause, !!decision.chosen) };
  } else if (!decision || decision.state !== 'awaiting_decision' || cards.length === 0) {
    stage = { stage: 'still', line: T.NOT_DECIDABLE_HUMIDITY };
  } else stage = { stage: 'choose' };

  const around = data && spellShown ? <SpellAround status={data} /> : null;
  if (stage.stage === 'still' && stage.line === '') {
    // Read only: the alert's own sentence, and no button.
    return (
      <div className="task-form" data-testid="task-form" data-stage="read_only">
        {around}
        <Group gap={6} wrap="nowrap" align="flex-start" className="task-still">
          <IconLock size={16} aria-hidden />
          <Text size="sm" data-testid="task-read-only">
            {info.data?.mode === 'demo' ? H.READ_ONLY_DEMO : H.READ_ONLY_WORKSPACE}
          </Text>
        </Group>
      </div>
    );
  }

  const error = decide.error instanceof ApiError ? decide.error.message : null;
  const below = isLost(decide.error) ? (
    <LostLine pressed={decide.context} words={W.LOST_DECIDE} />
  ) : error && stage.stage === 'choose' ? (
    <Alert
      role="alert"
      color="red"
      variant="light"
      icon={<IconAlertTriangle size={18} aria-hidden />}
      data-testid="task-refused"
    >
      {error}
    </Alert>
  ) : null;

  return (
    <ChoiceForm
      task={task}
      around={around}
      sentence={T.CHOOSE_HUMIDITY}
      cards={cards}
      stage={stage}
      place={place}
      pending={decide.isPending ? (pressed?.optionId ?? null) : null}
      onPress={(c) => send(c.optionId as HumidityOptionId)}
      note={() => T.HUMIDITY_RECORDS}
      decided={decided}
      below={below ? <Box mt="sm">{below}</Box> : null}
    />
  );
}
