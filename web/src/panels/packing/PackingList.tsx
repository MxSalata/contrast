// The packing list of one release, at its own address: what a warehouse prints and packs from. Everything printed
// comes from the release's own answer (GET /releases/{releaseId}): its totals, its totals by ingredient and each
// order in queue order with its picks; the rules line is the workspace's. Off the printed page: where the packing
// stands, the packing start, the cancel and Print.
import {
  Alert,
  Anchor,
  Button,
  Group,
  Loader,
  Paper,
  Stack,
  Text,
  Title,
  VisuallyHidden,
} from '@mantine/core';
import { IconAlertTriangle, IconArrowLeft, IconPrinter } from '@tabler/icons-react';
import { useQueryClient } from '@tanstack/react-query';
import { useMediaQuery } from '@mantine/hooks';
import { useEffect, useState, type ReactNode } from 'react';
import { ApiError, isStaleAnswer } from '@/api/client';
import { actionTime, cellDate, count } from '@/api/format';
import {
  keys,
  packingBeingMade,
  PENDING_READ_MS,
  useAudit,
  useContextReady,
  needsReadyRoute,
  routeOfTask,
  usePackingRoute,
  useRelease,
  useResetting,
  useWorkspaceInfo,
} from '@/api/hooks';
import { useHeldLine } from '@/api/ownChange';
import { standingPicks, usePicks } from '@/api/picks';
import { ReadAgain } from '@/panels/ReadAgain';
import { TaskNamed } from '@/panels/TaskNamed';
import type { Release } from '@/api/types';
import * as W from '@/api/words';
import { Hint } from '@/kit/components/Hint';
import { rulesInForce } from '@/panels/header';
import { backToBoardPressed, homeAddress, markReturn, releaseGeneration } from '@/routes';
import { PACKING_BACK_TARGET } from '@/tour';
import { ScrollTable } from '@/ScrollTable';
import { CancelReleaseDialog } from './CancelReleaseDialog';
import { orderHeading, partNames, partRows, shortId, type PartCell } from './manifest';
import { SendAgain } from './SendAgain';
import { PackingStart } from './PackingStart';
import { OrderProgress, PickedMark, ScanBar } from './ScanBar';
import * as S from './scanWords';
import { LotCodes } from './LotCodes';
import { useStartUnderWay } from './startState';
import * as P from './words';
import './packing.css';

/** The widths below which each table scrolls sideways in its own box on a narrow screen, with a line saying so. */
const PARTS_MIN_WIDTH = 560;
const ORDERS_MIN_WIDTH = 480;
/**
 * A phone's width, as the scan bar and the supplier list take it: there no table scrolls sideways. Each pick is a
 * card with its quantity and its box beside the ingredient, and the totals are one list down the page.
 */
const PHONE = '(max-width: 36em)';

export interface PackingListProps {
  /** The release id of the address, decoded. */
  releaseId: string;
}

export function PackingList({ releaseId }: PackingListProps) {
  const ctx = useContextReady();
  const g = releaseGeneration(releaseId);
  // An address kept from before a reset names a release of an older generation: it is not asked for.
  const older = ctx !== null && g !== null && g < ctx.generation;
  const release = useRelease(releaseId);
  const info = useWorkspaceInfo();

  if (older) return <Gone lines={[P.releaseNotHere(releaseId)]} />;
  const error = release.error;
  // A list already read whose read again failed keeps what it holds, with Read again: the error below is for a list
  // that has read nothing.
  const readFailed = !!error && !isStaleAnswer(error) && !!release.data;
  if (error && !isStaleAnswer(error) && !(readFailed && !isGone(error))) {
    if (isGone(error)) return <Gone lines={[P.releaseNotHere(releaseId)]} />;
    return (
      <Shell>
        <Alert role="alert" color="yellow" icon={<IconAlertTriangle size={18} aria-hidden />} maw={560}>
          <Stack gap="xs" align="flex-start">
            <Text size="sm">{error instanceof ApiError ? error.message : W.NO_ANSWER}</Text>
            <Button size="xs" variant="light" onClick={() => void release.refetch()}>
              {W.TRY_AGAIN}
            </Button>
          </Stack>
        </Alert>
      </Shell>
    );
  }
  // The workspace's rules did not come: the same words and "Try again", rather than loading for ever.
  if (info.isError && !isStaleAnswer(info.error))
    return (
      <Shell>
        <Alert role="alert" color="yellow" icon={<IconAlertTriangle size={18} aria-hidden />} maw={560}>
          <Stack gap="xs" align="flex-start">
            <Text size="sm">{info.error instanceof ApiError ? info.error.message : W.NO_ANSWER}</Text>
            <Button size="xs" variant="light" onClick={() => void info.refetch()}>
              {W.TRY_AGAIN}
            </Button>
          </Stack>
        </Alert>
      </Shell>
    );
  const r = release.data?.release;
  const timeZone = info.data?.rules.timeZone;
  if (!r || !info.data || !timeZone)
    return (
      <Shell>
        <Group gap="sm" role="status" py="xl">
          <Loader size="sm" aria-hidden />
          <Text>{P.LOADING_LIST}</Text>
        </Group>
      </Shell>
    );
  if (r.state === 'cancelled') return <Cancelled release={r} timeZone={timeZone} readFailed={readFailed} />;
  return (
    <Sheet
      release={r}
      timeZone={timeZone}
      rules={rulesInForce(info.data).filter((x) => x.id !== 'snapshot')}
      readFailed={readFailed}
    />
  );
}

/** An answer that says the release is not in this workspace. */
const isGone = (error: unknown) =>
  error instanceof ApiError &&
  (error.status === 404 || error.code === 'generation_ended' || error.code === 'not_found');

/** The page's frame: its heading and the way back, for every case. */
function Shell({ children, back = true }: { children: ReactNode; back?: boolean }) {
  return (
    <section className="packing-list" aria-labelledby="packing-heading" data-testid="packing-list">
      {back ? <Back /> : null}
      <Title order={2} id="packing-heading" className="app-h2 packing-eyebrow">
        {W.PACKING_LIST}
      </Title>
      {children}
    </section>
  );
}

/**
 * "Back to the board" pressed: the board comes back as the shortage view's Back brings it, at the place it was scrolled
 * to, with the focus on what a person does next rather than at the top of the page.
 */
const backPressed = () => {
  backToBoardPressed();
  markReturn();
};

function Back() {
  // The board as it was left: its selected order, and the answer's window if it was open.
  return (
    <Anchor
      href={`#${homeAddress()}`}
      onClick={backPressed}
      className="packing-noprint packing-back"
      data-testid="packing-back"
      // The tour's sixth card stands above the way back while the person is on this page.
      data-kit-tour={PACKING_BACK_TARGET}
    >
      <IconArrowLeft size={16} aria-hidden />
      {W.BACK_TO_BOARD}
    </Anchor>
  );
}

/**
 * Moves focus to the list's heading once, when what the address shows is drawn: a person who opened the list from the
 * keyboard, or whose list turned into a sentence (a cancel), hears where they are.
 */
function useFocusHeading() {
  useEffect(() => {
    const heading = document.getElementById('packing-heading');
    if (!heading || heading.contains(document.activeElement)) return;
    heading.tabIndex = -1;
    heading.focus();
  }, []);
}

/** No list to pack from: one sentence, or two, and the way back to the board. */
function Gone({ lines, after }: { lines: string[]; after?: ReactNode }) {
  useFocusHeading();
  return (
    <Shell back={false}>
      <Paper withBorder radius="md" p="md" maw={640} data-testid="packing-gone">
        <Stack gap="sm" align="flex-start">
          {lines.map((line) => (
            <Text key={line}>{line}</Text>
          ))}
          {after}
          <Anchor href={`#${homeAddress()}`} onClick={backPressed} data-kit-tour={PACKING_BACK_TARGET}>
            {W.BACK_TO_BOARD}
          </Anchor>
        </Stack>
      </Paper>
    </Shell>
  );
}

/**
 * A cancelled release has no list to pack from. It says when it was cancelled and, when a packer marked packing
 * started after the cancel, that the shelf needs a look.
 */
function Cancelled({
  release,
  timeZone,
  readFailed,
}: {
  release: Release;
  timeZone: string;
  readFailed: boolean;
}) {
  const late = useAudit({ type: 'late_work_refused', subject: release.packingTask.packingTaskId });
  const cancelledAt = release.cancelledAt ? actionTime(release.cancelledAt, timeZone) : null;
  const lines = cancelledAt ? [W.cancelledLine(cancelledAt)] : [];
  const item = late.data?.items.find(
    (e) => e.type === 'late_work_refused' && e.subject.id === release.packingTask.packingTaskId,
  );
  if (item && cancelledAt) lines.push(P.lateStartLine(actionTime(item.at, timeZone), cancelledAt));
  return (
    <Gone
      lines={lines}
      after={
        readFailed ? (
          <ReadAgain readKey={keys.release(release.releaseId)} testId="packing-read-again" withLine always />
        ) : null
      }
    />
  );
}

/** The list itself, with the controls above it that the print leaves out. */
/** The screen from which the orders stand in columns. */
const WIDE_SCREEN = 'screen and (min-width: 120em)';
const ORDER_COLUMNS_WIDE = 3;

/**
 * The orders cut into `n` runs in queue order, each with about the same number of lines (an order's heading and its
 * picks), so the columns end near one height; no run is empty while there are orders enough.
 */
export function orderColumns<T extends { picks: unknown[] }>(orders: T[], n: number): T[][] {
  const lines = (o: T) => 1 + o.picks.length;
  const total = orders.reduce((sum, o) => sum + lines(o), 0);
  const runs: T[][] = [[]];
  let done = 0;
  for (const o of orders) {
    const run = runs[runs.length - 1];
    if (run.length > 0 && runs.length < n && done >= (total * runs.length) / n) runs.push([o]);
    else run.push(o);
    done += lines(o);
  }
  return runs;
}

function Sheet({
  release,
  timeZone,
  rules,
  readFailed,
}: {
  release: Release;
  timeZone: string;
  rules: { id: string; text: string }[];
  readFailed: boolean;
}) {
  const t = release.totals;
  const names = partNames(release);
  const orders = [...(release.orders ?? [])].sort((a, b) => a.position - b.position);
  // On a screen from 1920 px wide the orders take the sheet's width in three columns, in queue order down each, with
  // about as many lines in each; narrower, and printed, they are one table.
  const wide = useMediaQuery(WIDE_SCREEN, false);
  const columns = wide ? orderColumns(orders, ORDER_COLUMNS_WIDE) : [orders];
  // Read at the first render, so a phone never draws the wide orders box for a frame before it knows its width.
  const phone = useMediaQuery(PHONE, false, { getInitialValueInEffect: false });
  // The totals in two halves side by side, as printed; read down the left half, then the right, they are one list in
  // the same order, with the total last.
  const parts = partRows(release);
  const partList = [...parts.map(([left]) => left), ...parts.map(([, right]) => right)].filter(
    (cell): cell is PartCell => cell !== null,
  );
  const day = cellDate(release.planningDate);
  // What is picked, from the scans: the release's own read of its picks, set again by each scan's answer.
  const picks = usePicks(release.releaseId);
  const standing = standingPicks(picks.data);
  const progress = new Map((picks.data?.orders ?? []).map((o) => [o.orderId, o]));
  useFocusHeading();
  return (
    <section className="packing-list" aria-labelledby="packing-heading" data-testid="packing-list">
      <Back />
      <Controls release={release} timeZone={timeZone} readFailed={readFailed} />
      <ScanBar release={release} />

      <Paper withBorder radius="md" className="packing-sheet">
        <header className="packing-head">
          <div>
            <Title order={2} id="packing-heading" className="packing-eyebrow">
              <span className="packing-print-only" aria-hidden>
                {W.APP_NAME} ·{' '}
              </span>
              {W.PACKING_LIST}
            </Title>
            <Title order={3} className="packing-title">
              {P.releaseFor(day)}
            </Title>
          </div>
          <div className="packing-who">
            <Text data-testid="packing-release-id">{P.releaseId(release.releaseId)}</Text>
            <Hint label={W.ACTION_TIME_TITLE}>
              <Text data-testid="packing-approver">
                {P.approvedLine(release.approvedBy, actionTime(release.approvedAt, timeZone))}
              </Text>
            </Hint>
          </div>
        </header>

        <dl className="packing-totals" data-testid="packing-totals">
          <div>
            <dt>{P.TOTAL_LABELS.orders}</dt>
            <dd>{count(t.orders)}</dd>
          </div>
          <div>
            <dt>{P.TOTAL_LABELS.baskets}</dt>
            <dd>{count(t.baskets)}</dd>
          </div>
          <div>
            <dt>{P.TOTAL_LABELS.units}</dt>
            <dd>{P.unitsFromLots(t.units, t.lots)}</dd>
          </div>
          <div>
            <dt>{P.TOTAL_LABELS.snapshot}</dt>
            <dd>{day}</dd>
          </div>
        </dl>
        <ul className="packing-rules" data-testid="packing-rules">
          {rules.map((rule) => (
            <li key={rule.id}>{rule.text}</li>
          ))}
        </ul>

        <h3 id="packing-parts-heading" className="packing-h3">
          {P.PARTS_HEADING}
        </h3>
        {/* Two ingredients a row, as printed; on a phone's screen one ingredient a row instead, the print unchanged. */}
        <div className="packing-parts-two">
          <ScrollTable minWidth={PARTS_MIN_WIDTH}>
            <table
              className="packing-table packing-parts"
              aria-labelledby="packing-parts-heading"
              data-testid="packing-parts"
            >
              <thead>
                <tr>
                  {[0, 1].map((side) => (
                    <PartHeads key={side} side={side} />
                  ))}
                </tr>
              </thead>
              <tbody>
                {parts.map(([left, right], i) => (
                  <tr key={i}>
                    <PartCells cell={left} side={0} />
                    <PartCells cell={right} side={1} />
                  </tr>
                ))}
              </tbody>
            </table>
          </ScrollTable>
        </div>
        {phone ? (
          <div className="packing-parts-one">
            <table
              className="packing-table packing-parts"
              aria-labelledby="packing-parts-heading"
              data-testid="packing-parts-one"
            >
              <thead>
                <tr>
                  <PartHeads side={0} />
                </tr>
              </thead>
              <tbody>
                {partList.map((cell, i) => (
                  <tr key={i}>
                    <PartCells cell={cell} side={0} />
                  </tr>
                ))}
              </tbody>
            </table>
          </div>
        ) : null}

        <h3 id="packing-orders-heading" className="packing-h3">
          {P.ORDERS_HEADING}
        </h3>
        <div className="packing-order-columns" data-columns={columns.length}>
          {columns.map((part, n) => (
            <ScrollTable minWidth={phone ? 0 : ORDERS_MIN_WIDTH} key={n}>
              <table
                className="packing-table packing-orders"
                aria-labelledby="packing-orders-heading"
                data-testid={n === 0 ? 'packing-orders' : `packing-orders-${n + 1}`}
              >
                <colgroup>
                  <col className="packing-col-queue" />
                  <col />
                  <col className="packing-col-lot" />
                  <col className="packing-col-qty" />
                  <col className="packing-col-picked" />
                </colgroup>
                <thead>
                  <tr>
                    <th scope="col">{P.ORDER_COLUMNS.queue}</th>
                    <th scope="col">{P.ORDER_COLUMNS.part}</th>
                    <th scope="col">{P.ORDER_COLUMNS.lot}</th>
                    <th scope="col" className="packing-num">
                      {P.ORDER_COLUMNS.qty}
                    </th>
                    <th scope="col" className="packing-num">
                      {P.ORDER_COLUMNS.picked}
                    </th>
                  </tr>
                </thead>
                {part.map((o) => {
                  const heading = orderHeading(o);
                  return (
                    <tbody
                      key={o.orderId}
                      className="packing-order"
                      data-testid={`packing-order-${o.position}`}
                    >
                      <tr className="packing-order-head">
                        <th scope="rowgroup" className="packing-queue">
                          {count(o.position)}
                        </th>
                        <th scope="rowgroup" colSpan={4} className="packing-order-title">
                          <span className="packing-order-name">{heading.title}</span>{' '}
                          <span className="packing-order-id">
                            {P.ORDER_WORD} <code>{shortId(o.orderId)}</code>
                          </span>
                          {heading.kinds.map((line) => (
                            <span key={line} className="packing-order-kind">
                              {line}
                            </span>
                          ))}
                          <OrderProgress
                            picked={progress.get(o.orderId)?.picked ?? 0}
                            lines={progress.get(o.orderId)?.lines ?? o.picks.length}
                          />
                        </th>
                      </tr>
                      {o.picks.map((k, i) => {
                        const part = names.get(k.partId) ?? k.partId;
                        const lot = shortId(k.lotId);
                        const pickedLine = standing.get(`${o.orderId} ${k.lotId}`);
                        return (
                          <tr
                            key={`${k.partId}-${k.lotId}-${i}`}
                            data-testid={`packing-pick-${o.position}-${i}`}
                          >
                            <td className="packing-queue-cell" />
                            {/* Each cell carries its column's name, which a phone's card shows beside it. */}
                            <td className="packing-part-cell">{part}</td>
                            <td className="packing-lot-cell" data-label={P.ORDER_COLUMNS.lot}>
                              <code className="packing-lot">{lot}</code>
                            </td>
                            <td className="packing-num packing-qty-cell" data-label={P.ORDER_COLUMNS.qty}>
                              {count(k.quantity)}
                            </td>
                            <td
                              className="packing-num packing-picked-cell"
                              data-label={P.ORDER_COLUMNS.picked}
                              data-pick-line={`${o.orderId} ${k.lotId}`}
                            >
                              {/* A scanned line shows its tick and time on screen; on paper every line keeps the box. */}
                              {pickedLine ? (
                                <PickedMark pick={pickedLine} timeZone={timeZone} />
                              ) : (
                                <VisuallyHidden>{S.NOT_PICKED}</VisuallyHidden>
                              )}
                              {/* A box drawn to tick with a pen on paper: no control, so the keyboard passes it by. */}
                              <span
                                className={pickedLine ? 'packing-tick packing-tick-picked' : 'packing-tick'}
                                aria-hidden="true"
                              />
                            </td>
                          </tr>
                        );
                      })}
                    </tbody>
                  );
                })}
              </table>
            </ScrollTable>
          ))}
        </div>

        <footer className="packing-footer" data-testid="packing-footer">
          <p>{W.NO_POSTING}</p>
          <p>{W.NO_PACKING_RECORD}</p>
          <p className="packing-noprint" data-testid="packing-scan-note">
            {S.RECORD_ONLY}
          </p>
        </footer>
        <LotCodes release={release} />
      </Paper>
    </section>
  );
}

function PartHeads({ side }: { side: number }) {
  return (
    <>
      <th scope="col" className={side === 1 ? 'packing-gap' : undefined}>
        {P.PART_COLUMNS.part}
      </th>
      <th scope="col" className="packing-num">
        {P.PART_COLUMNS.units}
      </th>
      <th scope="col" className="packing-num">
        {P.PART_COLUMNS.lots}
      </th>
    </>
  );
}

function PartCells({ cell, side }: { cell: PartCell | null; side: number }) {
  const gap = side === 1 ? 'packing-gap' : undefined;
  if (!cell)
    return (
      <>
        <td className={gap} />
        <td />
        <td />
      </>
    );
  if (cell.kind === 'total')
    return (
      <>
        <th scope="row" className={`packing-total ${gap ?? ''}`} data-testid="packing-parts-total">
          {P.TOTAL}
        </th>
        <td className="packing-num packing-total">{count(cell.units)}</td>
        <td className="packing-num packing-total">{count(cell.lots)}</td>
      </>
    );
  return (
    <>
      <th
        scope="row"
        className={`packing-part ${gap ?? ''}`}
        data-testid={`packing-part-${cell.part.partId}`}
      >
        {cell.part.partName}
      </th>
      <td className="packing-num">{count(cell.part.units)}</td>
      <td className="packing-num">{count(cell.part.lots)}</td>
    </>
  );
}

/**
 * Where the packing stands, said in words, and what can be done: the start while the task is open, the cancel until
 * packing starts, and Print. None of it is printed.
 */
function Controls({
  release,
  timeZone,
  readFailed,
}: {
  release: Release;
  timeZone: string;
  readFailed: boolean;
}) {
  const client = useQueryClient();
  const resetting = useResetting();
  // A start on its way and a cancel would be two changes that contradict each other: one at a time.
  const starting = useStartUnderWay(release.releaseId);
  const [cancelling, setCancelling] = useState(false);
  const task = release.packingTask;
  const state = task.state;
  // An open task with no product id is either kept by Contrast (its own table) or still being made in the product:
  // only the packing route tells them apart, as the release gives it (else the installation's, from readiness).
  const route = routeOfTask(task, usePackingRoute(needsReadyRoute(task)));
  const beingMade = packingBeingMade(task, route);
  // From the reader's own press here (packing started, sent again, a cancel) until the release is read again, the
  // task's state is the one before it: the press's own line says what is under way instead, and no cancel, which would
  // contradict a start that may still be running, is offered meanwhile.
  const held = useHeldLine(keys.release(release.releaseId));

  // The product creates the packing task a moment after the approval: until it has, this release and the list of
  // releases are read again on one beat, so the banner, the Released rows and this list say the same. A read still
  // under way when the timer comes round is left to finish, so a slow answer is still shown.
  useEffect(() => {
    if (!beingMade) return;
    const timer = setInterval(() => {
      void client.invalidateQueries({ queryKey: keys.release(release.releaseId) }, { cancelRefetch: false });
      void client.invalidateQueries({ queryKey: keys.releases }, { cancelRefetch: false });
    }, PENDING_READ_MS);
    return () => clearInterval(timer);
  }, [client, beingMade, release.releaseId]);

  const lines: string[] = held
    ? [held]
    : state === 'failed'
      ? [W.PACKING_NOT_SENT]
      : state === 'pending'
        ? [P.STATE_PENDING]
        : state === 'open'
          ? task.workflowTaskId
            ? [P.stateOpen(task.workflowTaskId)]
            : route === 'table'
              ? [P.stateOpen(null), P.TABLE_ROUTE_NOTE]
              : beingMade
                ? [W.CREATING_PACKING_TASK]
                : [P.stateOpen(null)]
          : state === 'started'
            ? [
                ...(release.packingStartedAt
                  ? [P.packingStarted(actionTime(release.packingStartedAt, timeZone))]
                  : []),
                P.NO_CANCEL_AFTER_START,
              ]
            : [];
  const canCancel = state === 'pending' || state === 'open' || state === 'failed';

  return (
    <Paper withBorder radius="md" p="sm" className="packing-noprint packing-controls">
      <Group justify="space-between" align="center" gap="sm" wrap="wrap">
        <Stack gap={2} role="status" data-testid="packing-state">
          {lines.map((line) => (
            <Hint
              key={line}
              label={
                state === 'started' && release.packingStartedAt && line === lines[0]
                  ? W.ACTION_TIME_TITLE
                  : null
              }
            >
              <Text size="sm" fw={line === lines[0] ? 600 : undefined}>
                {/* The product's task, where the line names it, opens in Contrast's workflow view. */}
                {task.workflowTaskId && line === P.stateOpen(task.workflowTaskId) ? (
                  <TaskNamed
                    sentence={line}
                    tasks={[
                      {
                        words: P.taskWords(task.workflowTaskId),
                        taskId: task.workflowTaskId,
                        testId: 'packing-task-link',
                      },
                    ]}
                  />
                ) : (
                  line
                )}
              </Text>
            </Hint>
          ))}
          {/* The held line already says it could not be read again; otherwise the line comes with the button. */}
          <ReadAgain
            readKey={keys.release(release.releaseId)}
            always={readFailed}
            withLine={readFailed && held !== W.HELD_UNREAD}
          />
        </Stack>
        <Group gap="sm" wrap="wrap">
          {state === 'open' ? <PackingStart releaseId={release.releaseId} /> : null}
          {state === 'failed' ? <SendAgain releaseId={release.releaseId} /> : null}
          <Button
            variant="default"
            size="sm"
            leftSection={<IconPrinter size={16} aria-hidden />}
            onClick={() => window.print()}
            data-testid="packing-print"
          >
            {P.PRINT}
          </Button>
          {/* The step back, drawn as it is on the board's released line (a quiet red text button, apart from the step
              forward); its dialog asks before anything is sent. */}
          {canCancel ? (
            <Button
              variant="subtle"
              color="red"
              size="sm"
              onClick={() => setCancelling(true)}
              disabled={resetting || starting || held !== null}
              data-testid="packing-cancel"
              className="packing-cancel"
            >
              {W.CANCEL_RELEASE}
            </Button>
          ) : null}
        </Group>
      </Group>
      <CancelReleaseDialog release={release} opened={cancelling} onClose={() => setCancelling(false)} />
    </Paper>
  );
}
