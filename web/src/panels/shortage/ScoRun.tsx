import { Alert, Box, Button, Group, Loader, Text, VisuallyHidden } from '@mantine/core';
import { IconCircleCheck } from '@tabler/icons-react';
import { useEffect, useRef, useState } from 'react';
import { ApiError, newAction } from '@/api/client';
import { actionTime } from '@/api/format';
import { scoRunGoing, useScoRun, useStartScoRun } from '@/api/hooks';
import type { InboundView, ScoFigures, ScoRun, ScoRunAnswer, ScoRunRow, ShortageDetail } from '@/api/types';
import { tableSettled, useWider } from './Compare';
import { ScoInspect } from './ScoInspect';
import { SCO_HEAD_ID } from './scoJump';
import { rowKey, rowName, scoTime, scoViewOf, showsResult, type ScoView } from './scoView';
import * as W from './scoWords';
import './sco.css';

export type ScoRunPanelProps = {
  detail: ShortageDetail;
  /** The table's rows in row order: [lead, shown] or [shown]. */
  ships: InboundView[];
  /** Each row's name as the table shows it ("Today's 117 packs"). */
  names: string[];
  partName: string;
  timeZone: string;
};

/** How long a press refused because the product is busy keeps the button away, when the answer names no wait. */
const BUSY_WAIT_S = 15;

/** A cell of figures, or null when the figures are not there to show. */
const cellOf = (f: ScoFigures | null | undefined): string | null =>
  f && f.ordersMadeReady !== null && f.readyOrdersMadeShort !== null
    ? W.cell(f.ordersMadeReady, f.readyOrdersMadeShort)
    : null;

/**
 * The sentence under the table for one delivery's row, row name first: every changed order matches, the counts match,
 * the run differs (with both figures and the first order that differs), the run stored no figure, or the delivery was
 * not tried. None while the run has not compared the row.
 */
export function rowSentence(row: ScoRunRow, name: string): string | null {
  let text: string | null = null;
  if (row.failure) text = W.rowFailed(W.ROW_REASON[row.failure.code] ?? row.failure.text);
  else if (row.agreement === 'same_orders' && row.run)
    text = W.sameOrders(row.run.ordersMadeReady ?? 0, row.run.readyOrdersMadeShort ?? 0);
  else if (row.agreement === 'same_counts') text = W.SAME_COUNTS;
  else if (row.agreement === 'differs') {
    const run = cellOf(row.run);
    const plan = cellOf(row.contrast);
    if (row.difference?.code === 'run_value_missing' || run === null || plan === null) text = W.DIFF_MISSING;
    else
      text = [
        W.differs(run, plan),
        row.difference?.firstOrderId ? W.firstDiffering(row.difference.firstOrderId) : null,
      ]
        .filter(Boolean)
        .join(' ');
  }
  return text === null ? null : `${name}: ${text}`;
}

/** The table of a run: a row per delivery tried and one for neither, Contrast's plan beside the product's run. */
function RunTable({
  run,
  ships,
  names,
  going,
  stale = false,
}: {
  run: ScoRun;
  ships: InboundView[];
  names: string[];
  /** The run is still to finish: its cells wait rather than say nothing was stored. */
  going: boolean;
  /** The run was made before a release, a receipt or a reset: the plan it was set beside is gone, so its column is left out. */
  stale?: boolean;
}) {
  // Should the table still be wider than the panel, its box can be scrolled by the keyboard and is named.
  const { ref, wider } = useWider();
  return (
    <div
      className="sco-wrap"
      ref={ref}
      tabIndex={wider ? 0 : undefined}
      role={wider ? 'region' : undefined}
      aria-label={wider ? W.CAPTION : undefined}
    >
      <table className="sco-table" data-testid="sco-table">
        <caption className="sco-caption">{W.CAPTION}</caption>
        <thead>
          <tr>
            <td />
            {stale ? null : <th scope="col">{W.COL_CONTRAST}</th>}
            <th scope="col">{W.COL_RUN}</th>
          </tr>
        </thead>
        <tbody>
          {run.rows.map((row) => {
            const key = rowKey(row);
            const plan = cellOf(row.contrast);
            const mine = cellOf(row.run);
            return (
              <tr
                key={key}
                data-testid={`sco-row-${key}`}
                className={row.run?.recommended ? 'sco-pick' : undefined}
              >
                <th scope="row" className="sco-name">
                  {rowName(row, ships, names)}
                </th>
                {/* "Not stored" is the run's word; a plan whose figures are not read here, such as the plan before a
                    reset, leaves its cell empty. */}
                {stale ? null : (
                  <td className="sco-cell" data-testid={`sco-cell-contrast-${key}`}>
                    {plan ?? ''}
                  </td>
                )}
                <td
                  className="sco-cell"
                  data-testid={`sco-cell-run-${key}`}
                  aria-busy={going && !mine ? true : undefined}
                >
                  {mine ?? (going && !row.failure ? '…' : W.NOT_STORED)}
                </td>
              </tr>
            );
          })}
        </tbody>
      </table>
    </div>
  );
}

/**
 * Under a complete run's table: a sentence per delivery, the recommended delivery, and what the run did. A stale run's
 * table no longer shows Contrast's plan, so no sentence compares the two.
 */
function RunSentences({
  run,
  ships,
  names,
  stale = false,
}: {
  run: ScoRun;
  ships: InboundView[];
  names: string[];
  stale?: boolean;
}) {
  const recommendedRow = run.recommendedShipmentId
    ? run.rows.find((r) => r.role === 'receive' && r.shipmentId === run.recommendedShipmentId)
    : undefined;
  const neitherRecommended =
    !recommendedRow && !!run.rows.find((r) => r.role === 'neither' && r.run?.recommended);
  return (
    <>
      {run.rows
        .filter((r) => !stale && r.role === 'receive')
        .map((row) => {
          const line = rowSentence(row, rowName(row, ships, names));
          return line ? (
            <Text
              size="sm"
              key={rowKey(row)}
              className="sco-line"
              data-testid={`sco-agreement-${rowKey(row)}`}
            >
              {line}
            </Text>
          ) : null;
        })}
      {recommendedRow ? (
        <Text size="sm" fw={600} className="sco-line sco-recommended" data-testid="sco-recommended">
          {W.recommended(rowName(recommendedRow, ships, names))}
        </Text>
      ) : neitherRecommended ? (
        <Text size="sm" fw={600} className="sco-line sco-recommended" data-testid="sco-recommended">
          {W.RECOMMENDED_NEITHER}
        </Text>
      ) : null}
      <Text size="xs" c="dimmed" className="sco-line sco-note" data-testid="sco-note">
        {W.NOTE}
      </Text>
    </>
  );
}

/** Seconds since the run was requested: the answer's count, moved on by the page's clock while the run goes on. */
function useElapsed(run: ScoRun | null, readAt: number, going: boolean): number {
  const [now, setNow] = useState(() => Date.now());
  useEffect(() => {
    if (!going) return;
    const t = setInterval(() => setNow(Date.now()), 1000);
    return () => clearInterval(t);
  }, [going]);
  if (!run) return 0;
  return going ? run.elapsedSeconds + Math.max(0, Math.floor((now - readAt) / 1000)) : run.elapsedSeconds;
}

/**
 * "Would Supply Chain Orchestrator agree?": under the options, a button that asks Supply Chain Orchestrator to try
 * the same deliveries in its own Scenario Analysis, each received alone in a snapshot of its own, and then the run's
 * figures beside Contrast's plan with one sentence per delivery saying whether they agree. Nothing when the feature is
 * off on this installation, or the route is not there.
 */
export function ScoRunPanel({ detail, ships, names, partName, timeZone }: ScoRunPanelProps) {
  const episodeId = detail.shortage.episodeId;
  const query = useScoRun(episodeId);
  const start = useStartScoRun();
  const [busyUntil, setBusyUntil] = useState<number | null>(null);
  // After a press the button goes; the reader's focus moves to the panel's heading instead of falling to the page.
  const headRef = useRef<HTMLParagraphElement>(null);
  const answer: ScoRunAnswer | undefined = query.data;
  const going = scoRunGoing(answer);
  const elapsed = useElapsed(answer?.run ?? null, query.dataUpdatedAt, going);
  // A new plan or a reset makes the run stale: the run's read follows the shortage's own plan.
  const planKey = `${detail.context.generation} ${detail.context.planId}`;
  const seenPlan = useRef(planKey);
  const { refetch } = query;
  useEffect(() => {
    if (seenPlan.current === planKey) return;
    seenPlan.current = planKey;
    void refetch();
  }, [planKey, refetch]);
  // A press refused because the product is busy keeps the button away for the wait the answer names, then reads the
  // run's answer again, so the button comes back once the product has room.
  useEffect(() => {
    if (busyUntil === null) return;
    const t = setTimeout(
      () => {
        setBusyUntil(null);
        void refetch();
      },
      Math.max(0, busyUntil - Date.now()),
    );
    return () => clearTimeout(t);
  }, [busyUntil, refetch]);
  if (!ships.length) return null;
  const view: ScoView = scoViewOf(answer, busyUntil !== null);
  if (view === 'off') return null;
  const run = answer!.run;
  const base = answer!.baseRun;
  const press = () => {
    headRef.current?.focus();
    start.mutate(
      { episodeId, shipmentIds: ships.map((s) => s.shipmentId), action: newAction() },
      {
        onError: (e) => {
          if (e instanceof ApiError && e.code === 'product_busy')
            setBusyUntil(Date.now() + (e.retryAfter ?? BUSY_WAIT_S) * 1000);
        },
      },
    );
  };
  const refusal =
    start.error instanceof ApiError && start.error.code !== 'product_busy' && !start.isPending
      ? start.error.message
      : start.error && !(start.error instanceof ApiError)
        ? String(start.error)
        : null;
  const active = answer!.cannotStart === 'active';
  // Until the decision is raised and the table holds its lead row with figures, the press waits: a press in the first
  // seconds would try the one row the table shows before the lead row comes.
  const settled = tableSettled(detail, ships);
  // A complete run of other deliveries than the table shows now offers to run again for the table's.
  const tried = (r: ScoRun) =>
    r.rows
      .filter((x) => x.role === 'receive')
      .map((x) => x.shipmentId)
      .sort()
      .join(',');
  const shown = ships
    .map((x) => x.shipmentId)
    .sort()
    .join(',');
  const otherDeliveries =
    !!run && run.state === 'complete' && showsResult(view) && view !== 'stale' && tried(run) !== shown;
  const button = (label: string, disabled = false) => (
    <Button
      size="compact-sm"
      variant="default"
      onClick={press}
      disabled={disabled || start.isPending}
      className="sco-start"
      data-testid="sco-start"
    >
      {label}
    </Button>
  );
  // The base and busy views show the product's run for the untouched snapshot; every other view the reader's own run.
  const shownRun: ScoRun | null =
    view === 'base' || view === 'busy' ? (base?.state === 'complete' ? base : null) : run;
  const madeAt = (r: ScoRun) => actionTime(r.endedAt ?? r.requestedAt, timeZone);
  let status: string | null = null;
  if (start.isPending) status = W.STARTING;
  // A run asked for and not yet taken by the product is still starting; queued once the product holds it.
  else if (view === 'queued') status = run?.state === 'requested' ? W.STARTING : W.queued(elapsed);
  else if (view === 'running') status = W.running(elapsed);
  else if (showsResult(view) && run?.state === 'complete') status = W.complete(run.elapsedSeconds);
  const staleLine = answer!.staleReason === 'reset' ? W.STALE_RESET : W.STALE_PLAN;
  const failedLine =
    view === 'failed' && run
      ? `${W.FAILED_LEAD}${(run.failure && W.FAILED_REASON[run.failure.code]) ?? run.failure?.text ?? ''}`
      : '';
  // One sentence per change of view for a screen reader, in a region that is always there: the seconds stay out of it.
  let announce = '';
  if (start.isPending) announce = W.STARTING;
  else if (view === 'queued') announce = run?.state === 'requested' ? W.STARTING : W.QUEUED;
  else if (view === 'running') announce = W.RUNNING;
  else if (view === 'stale') announce = staleLine;
  else if (view === 'failed') announce = failedLine;
  else if (view === 'busy') announce = shownRun ? W.busy(madeAt(shownRun)) : W.BUSY_NONE;
  else if (status) announce = status;
  // A complete run whose status line says what the region announces: the region itself is drawn as that line.
  const complete = !start.isPending && showsResult(view) && run?.state === 'complete' && announce === status;
  return (
    <Box className={view === 'stale' ? 'sco sco-stale' : 'sco'} data-testid="sco-run" data-view={view}>
      <Group gap="xs" justify="space-between" align="center" wrap="wrap">
        <Text fw={600} size="sm" className="sco-lead" ref={headRef} tabIndex={-1} id={SCO_HEAD_ID}>
          {W.LEAD}
        </Text>
        {view === 'idle' && !active && settled ? button(ships.length > 1 ? W.START_TWO : W.START_ONE) : null}
      </Group>
      <Text size="sm" c="dimmed" className="sco-line" data-testid="sco-what">
        {W.WHAT_A_RUN_DOES}
      </Text>
      {/* A finished run's sentence is said once, to the eye and to a screen reader alike: the status region that announced
          it is drawn as the panel's status line, led by a tick in the ready state's colour, and no second copy is drawn.
          While the run goes on the region stays hidden and the line beside it counts the seconds. */}
      <VisuallyHidden
        role="status"
        data-testid="sco-live"
        className={complete ? 'sco-live sco-status sco-done' : 'sco-live'}
      >
        {complete ? <IconCircleCheck size={16} aria-hidden className="sco-done-icon" /> : null}
        {announce}
      </VisuallyHidden>
      {status && !complete ? (
        <Group
          gap={6}
          wrap="nowrap"
          data-testid="sco-status"
          className="sco-status"
          aria-hidden={status === announce ? true : undefined}
        >
          {start.isPending || view === 'queued' || view === 'running' ? (
            <Loader size="xs" aria-hidden />
          ) : null}
          <Text size="sm">{status}</Text>
        </Group>
      ) : null}
      {answer!.productAnswered === false && run?.readAt ? (
        <Text size="sm" className="sco-line">
          {W.notAnswering(scoTime(run.readAt, timeZone))}
        </Text>
      ) : null}
      {active && view === 'idle' ? (
        <Text size="sm" className="sco-line">
          {W.ACTIVE}
        </Text>
      ) : null}
      {view === 'busy' ? (
        <Text size="sm" className="sco-line" data-testid="sco-busy">
          {shownRun ? W.busy(madeAt(shownRun)) : W.BUSY_NONE}
        </Text>
      ) : null}
      {view === 'base' && shownRun ? (
        <Text size="sm" className="sco-line">
          {W.baseShown(madeAt(shownRun))}
        </Text>
      ) : null}
      {view === 'stale' ? (
        <Text size="sm" className="sco-line" data-testid="sco-stale">
          {staleLine}
        </Text>
      ) : null}
      {shownRun &&
      (showsResult(view) || view === 'base' || view === 'busy' || view === 'queued' || view === 'running') ? (
        <div className="sco-result">
          <RunTable
            run={shownRun}
            ships={ships}
            names={names}
            going={view === 'queued' || view === 'running'}
            stale={view === 'stale'}
          />
          {showsResult(view) || view === 'base' || view === 'busy' ? (
            <RunSentences run={shownRun} ships={ships} names={names} stale={view === 'stale'} />
          ) : null}
          {showsResult(view) || view === 'base' || view === 'busy' ? (
            <ScoInspect
              run={shownRun}
              ships={ships}
              names={names}
              partId={detail.shortage.partId}
              partName={partName}
              timeZone={timeZone}
            />
          ) : null}
        </div>
      ) : null}
      {view === 'failed' && run ? (
        <Box className="sco-line" data-testid="sco-failed">
          <Text size="sm">
            {W.FAILED_LEAD}
            {(run.failure && W.FAILED_REASON[run.failure.code]) ?? run.failure?.text ?? ''}
          </Text>
          <Text size="sm">{W.FAILED_TAIL}</Text>
          {active ? <Text size="sm">{W.AGAIN_SOON}</Text> : null}
        </Box>
      ) : null}
      {/* "Run it for my workspace" sets the reader's run against the base run: beside one, or not at all. */}
      {(view === 'base' || view === 'busy') && shownRun ? (
        <Group mt={6}>{button(W.RUN_MINE, view === 'busy' || !settled)}</Group>
      ) : null}
      {otherDeliveries ? (
        <Text size="sm" className="sco-line" data-testid="sco-other">
          {W.OTHER_DELIVERIES}
        </Text>
      ) : null}
      {view === 'stale' ||
      (view === 'failed' && answer!.canStart) ||
      (otherDeliveries && answer!.canStart) ? (
        <Group mt={6}>{button(W.RUN_AGAIN, !settled)}</Group>
      ) : null}
      {refusal ? (
        <Alert color="red" role="alert" mt={6} data-testid="sco-refused">
          {refusal}
        </Alert>
      ) : null}
    </Box>
  );
}
