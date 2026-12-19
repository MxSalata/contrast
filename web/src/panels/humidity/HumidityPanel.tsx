// The panel "Humidity alerts" at #/humidity, wide over the board as the supplier list is: first one sentence that says
// what the readings show, then the inspection decision, then the 48 hourly readings as a chart beside the spell's
// place, hours, peak and start, the readings as a table, the source and the replay's own check. Every figure, time,
// date and name comes from GET /weather/status and the workspace's answer.
import { Alert, Badge, Button, Group, Loader, Modal, Stack, Text, Title } from '@mantine/core';
import { IconAlertTriangle, IconDroplet, IconInfoCircle, IconX } from '@tabler/icons-react';
import { useId, useState } from 'react';
import { useLocation, useNavigate } from 'react-router';
import { ApiError } from '@/api/client';
import { clockTime } from '@/api/format';
import { keys, useWorkspaceInfo } from '@/api/hooks';
import { useHeldLine } from '@/api/ownChange';
import * as W from '@/api/words';
import { ReadAgain } from '@/panels/ReadAgain';
import { askedHere, DecideArea, Options, stateSentence } from './DecideArea';
import { HUMIDITY_PATH } from './HumidityChip';
import { useWeatherStatus } from './hooks';
import { ReadingsChart } from './ReadingsChart';
import {
  dayDate,
  expectedLine,
  inSpell,
  labelLine,
  placeName,
  placeTitle,
  sourceLine,
  timeDay,
  timeDayDate,
  zoneName,
  type WeatherStatus,
} from './status';
import * as H from './words';
import './humidity.css';

/** The spell's place, and whether it was still above at the last reading. */
function Head({ status, timeZone }: { status: WeatherStatus; timeZone: string }) {
  const e = status.episode;
  return (
    <div className="hum-head">
      <Group justify="space-between" align="center" gap={8} wrap="wrap">
        <Title order={3} className="hum-title" data-testid="humidity-place">
          {e ? H.spellAt(placeTitle(status)) : placeTitle(status)}
        </Title>
        {e ? (
          <Badge
            variant="light"
            color={e.state === 'active' ? 'yellow' : 'gray'}
            radius="xl"
            tt="none"
            leftSection={<IconDroplet size={14} aria-hidden />}
            className="hum-badge"
            data-state={e.state}
            data-testid="humidity-spell-state"
          >
            {e.state === 'active' || !e.endedAt ? H.STILL_ABOVE : H.endedAt(timeDay(e.endedAt, timeZone))}
          </Badge>
        ) : null}
      </Group>
    </div>
  );
}

/** How the alert was raised and where its decision stands; without a spell, that there is none. */
function StateLine({ status, timeZone }: { status: WeatherStatus; timeZone: string }) {
  const d = status.humidityDecision;
  const raisedBy = d?.route === 'kpi' ? H.RAISED_BY_KPI : d?.route === 'api' ? H.RAISED_BY_API : null;
  if (!status.episode)
    return (
      <Text size="sm" data-testid="humidity-no-spell">
        {H.NO_SPELL}
      </Text>
    );
  return (
    <Text size="sm" c="dimmed" className="hum-raised">
      {raisedBy ? <span data-testid="humidity-raised-by">{raisedBy} </span> : null}
      {/* Once Inspect is pressed here, the line where the buttons were says what was asked and where it stands. */}
      {d && askedHere(d) ? null : (
        <span role="status" data-testid="humidity-state">
          {d ? stateSentence(d, timeZone, placeName(status)) : H.NO_DECISION_HERE}
        </span>
      )}
    </Text>
  );
}

/**
 * The first line: what the readings show near the warehouse, at or above the threshold for so many hours with the
 * peak, begun "Humidity alert:" when they hold a damp spell; then the source in use and the last reading's time.
 */
function FirstLine({ status, timeZone }: { status: WeatherStatus; timeZone: string }) {
  const e = status.episode;
  const last = status.latestReading?.observedAt ?? null;
  const estimated = status.sourceFacts ? status.sourceFacts.modelled : status.source === 'fixture';
  const place = placeName(status);
  const sentence = e
    ? H.firstSpell(estimated, place, status.threshold, e.hours, e.peak, e.state === 'active' || !e.endedAt)
    : last
      ? H.firstNoSpell(estimated, place, status.threshold, status.minHours)
      : H.CHIP_EMPTY_TITLE;
  const when =
    status.source === 'fixture'
      ? H.FIRST_REPLAY
      : !last
        ? null
        : status.freshness === 'stale'
          ? H.firstStale(clockTime(last, timeZone))
          : H.firstLive(clockTime(last, timeZone));
  return (
    <p className="hum-first" data-testid="humidity-first-line" data-alert={e ? '' : undefined}>
      <strong className="hum-first-sentence">{sentence}</strong>
      {when ? <span className="hum-first-when"> {when}</span> : null}
      {last ? (
        <span className="hum-first-last">
          {' '}
          {H.lastReading(clockTime(last, timeZone), dayDate(last, timeZone), zoneName(last, timeZone))}
        </span>
      ) : null}
    </p>
  );
}

function Facts({ status, timeZone }: { status: WeatherStatus; timeZone: string }) {
  const e = status.episode;
  const last = status.latestReading?.observedAt;
  if (!e) return null;
  return (
    <div className="hum-facts">
      <div role="group" aria-label={H.HOURS_GROUP} className="hum-fact" data-testid="humidity-hours">
        <b>{H.hoursText(e.hours)}</b>
        <span>{H.hoursAbove(status.threshold, status.minHours)}</span>
      </div>
      <div role="group" aria-label={H.PEAK_GROUP} className="hum-fact" data-testid="humidity-peak">
        <b>{H.percentText(e.peak)}</b>
        <span>{H.peakAt(e.peakAt ? timeDayDate(e.peakAt, timeZone) : null)}</span>
      </div>
      <div role="group" aria-label={H.STARTED_GROUP} className="hum-fact" data-testid="humidity-start">
        <b>{timeDay(e.startedAt, timeZone)}</b>
        <span>
          {last
            ? H.startedLine(clockTime(last, timeZone), dayDate(last, timeZone), zoneName(last, timeZone))
            : null}
        </span>
      </div>
    </div>
  );
}

function ReadingsTable({ status, timeZone }: { status: WeatherStatus; timeZone: string }) {
  const [open, setOpen] = useState(false);
  const tableId = useId();
  const readings = status.readings ?? [];
  if (!readings.length) return null;
  return (
    <div className="hum-table-block">
      <Button
        variant="subtle"
        size="compact-sm"
        onClick={() => setOpen((o) => !o)}
        aria-expanded={open}
        aria-controls={tableId}
        data-testid="humidity-readings-toggle"
      >
        {open ? H.HIDE_TABLE : H.SHOW_TABLE}
      </Button>
      {open ? (
        <div className="hum-table-scroll">
          <table id={tableId} className="hum-table" data-testid="humidity-readings">
            <caption>{H.TABLE_CAPTION}</caption>
            <thead>
              <tr>
                <th scope="col">{H.TABLE_TIME}</th>
                <th scope="col">{H.TABLE_HUMIDITY}</th>
              </tr>
            </thead>
            <tbody>
              {readings.map((r) => (
                <tr key={r.observedAt} data-spell={inSpell(status, r) ? '' : undefined}>
                  <td>{timeDayDate(r.observedAt, timeZone)}</td>
                  <td>{H.percentText(r.relativeHumidity)}</td>
                </tr>
              ))}
            </tbody>
          </table>
        </div>
      ) : null}
    </div>
  );
}

/** The panel's body once the status and the warehouse's time zone are known. */
export function SpellView({
  status,
  timeZone,
  mode,
}: {
  status: WeatherStatus;
  timeZone: string;
  mode: 'demo' | 'local' | undefined;
}) {
  const label = labelLine(status, timeZone);
  const source = status.sourceFacts ? sourceLine(status.sourceFacts, status.source) : null;
  // The feed's sentence says the readings are read over HTTP: not so when the replay was read from the package's own
  // copy (an install by the package manager), which the source line already says.
  const fromPackage = status.source === 'fixture' && status.sourceFacts?.readFrom === null;
  const expected = expectedLine(status);
  // From the press of a reset until the status is read again, its decision is that of the workspace before: held.
  const held = useHeldLine(keys.weather);
  return (
    <div className="hum-body">
      {status.episode ? (
        <p className="hum-intro" data-testid="humidity-intro">
          {status.source === 'fixture' ? H.INTRO_REPLAY : H.INTRO_LIVE}
        </p>
      ) : null}
      <FirstLine status={status} timeZone={timeZone} />
      <div className="hum-decision" data-testid="humidity-decision">
        <StateLine status={status} timeZone={timeZone} />
        <div role="note" className="hum-not-damage" data-testid="humidity-not-damage">
          <IconInfoCircle size={16} aria-hidden className="hum-icon" />
          <span>{H.NOT_DAMAGE}</span>
        </div>
        {/* Where the decision is drawn, it draws the options above it, as its choice while it is open. */}
        {status.episode && (held || !status.humidityDecision) ? <Options place={placeName(status)} /> : null}
        {held ? (
          <div>
            <Text size="sm" role="status" data-testid="humidity-planning">
              {held}
            </Text>
            <ReadAgain readKey={keys.weather} testId="humidity-read-again" />
          </div>
        ) : status.humidityDecision ? (
          <DecideArea
            decision={status.humidityDecision}
            mode={mode}
            timeZone={timeZone}
            place={placeName(status)}
            withOptions={!!status.episode}
          />
        ) : null}
      </div>
      <div className="hum-evidence">
        <div className="hum-chart-col">
          <ReadingsChart status={status} timeZone={timeZone} />
          <ReadingsTable status={status} timeZone={timeZone} />
        </div>
        <div className="hum-facts-col">
          <Head status={status} timeZone={timeZone} />
          {label ? (
            <div role="note" className="hum-label" data-testid="humidity-label">
              <IconInfoCircle size={16} aria-hidden className="hum-icon" />
              <span>{label}</span>
            </div>
          ) : null}
          <Facts status={status} timeZone={timeZone} />
          {source || expected ? (
            <div className="hum-sources">
              {source ? <span data-testid="humidity-source">{source}</span> : null}
              {/* How the readings named above come in, by the production's business service. */}
              {source && !fromPackage ? (
                <span data-testid="humidity-feed">
                  {H.FEED_HOW} {H.FEED_FAILS}
                </span>
              ) : null}
              {expected ? <span data-testid="humidity-expected">{expected}</span> : null}
            </div>
          ) : null}
        </div>
      </div>
    </div>
  );
}

/** The readings and the decision, or why they cannot be shown yet. */
function PanelBody() {
  const info = useWorkspaceInfo();
  const query = useWeatherStatus();
  const status = query.data;
  const timeZone = info.data?.rules.timeZone;

  const noAnswer = (
    <Alert
      role="alert"
      color="red"
      icon={<IconAlertTriangle size={18} aria-hidden />}
      title={query.error instanceof ApiError ? query.error.message : W.NO_ANSWER}
      data-testid="humidity-no-answer"
    >
      <Button
        size="xs"
        variant="light"
        color="red"
        onClick={() => {
          void query.refetch();
          if (info.isError) void info.refetch();
        }}
      >
        {W.TRY_AGAIN}
      </Button>
    </Alert>
  );

  // A read again that failed keeps the facts last read on screen, with the line above them that they could not be read
  // again and "Read again", so they are never taken for current.
  if (status && timeZone)
    return (
      <>
        {query.isError ? (
          <ReadAgain readKey={keys.weather} testId="humidity-not-read-again" withLine always />
        ) : null}
        <SpellView status={status} timeZone={timeZone} mode={info.data?.mode} />
      </>
    );
  if (query.isError || info.isError) return noAnswer;
  return (
    <Group gap="xs" role="status" py="md" data-testid="humidity-loading">
      <Loader size="sm" aria-hidden />
      <Text>{H.LOADING}</Text>
    </Group>
  );
}

export interface HumidityPanelProps {
  /** Whether the panel is open; it is by default. */
  opened?: boolean;
  /** Close and Escape: the panel's opener decides where they go. */
  onClose?(): void;
}

/**
 * The panel over the board. Opened, the focus moves to its heading, so a keyboard or screen reader starts reading
 * there; closed, the focus goes back to what held it before, such as the link that opened it.
 */
export function HumidityPanel({ opened = true, onClose = () => {} }: HumidityPanelProps) {
  return (
    <Modal.Root
      opened={opened}
      onClose={onClose}
      size="min(1180px, calc(100vw - 32px))"
      centered
      returnFocus
      data-testid="humidity-dialog"
    >
      <Modal.Overlay />
      <Modal.Content className="hum-dialog" data-testid="humidity-panel" data-kit-tour="humidity-panel">
        <Modal.Header component="div" className="hum-dialog-header">
          <Stack gap={2}>
            <Text className="hum-source">{H.PANEL_HEADING}</Text>
            <Modal.Title className="hum-heading" tabIndex={-1} data-autofocus data-testid="humidity-heading">
              {H.DIALOG_TITLE}
            </Modal.Title>
          </Stack>
          {/* The title bar stays in view while the panel scrolls, with its Close at the top. */}
          <Button
            variant="default"
            onClick={onClose}
            leftSection={<IconX size={18} aria-hidden />}
            className="hum-close"
            data-testid="humidity-close"
          >
            {H.CLOSE}
          </Button>
        </Modal.Header>
        <Modal.Body className="hum-dialog-body">{opened ? <PanelBody /> : null}</Modal.Body>
      </Modal.Content>
    </Modal.Root>
  );
}

/** The panel at its own address, #/humidity; Close and Escape go back to where it was opened from. */
export function HumidityView() {
  const location = useLocation();
  const navigate = useNavigate();
  const close = () => (location.key !== 'default' ? navigate(-1) : navigate('/'));
  return <HumidityPanel opened={location.pathname === HUMIDITY_PATH} onClose={close} />;
}
