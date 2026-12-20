// "In Supply Chain Orchestrator now": a read-only window over the page that shows what the product itself holds of this
// workspace's work, read live from the product through Contrast's own route, so it works where the product's own pages
// cannot be opened (the hosted demo, with no sign-in to the product). Five groups, each read by a request of its own
// only while the window is open (the issues and tasks again every 10 seconds while an issue has no record or no decision task yet): the Business KPIs Contrast defined there with the product's own counts, the issues
// with their analysis and decision task, the tasks in its worklist, the lots the releases reserved, and the lots
// Contrast added for the receipts recorded at the dock (again every 10 seconds while one is being added or removed). Each group
// names the product's own call or table it was read from, and a group whose read fails says so in one line while the
// others still show. Beside each KPI, issue and task the page also shows, a line says whether the two agree as read
// (agreement.ts). Nothing is written by looking.
import { Button, Code, Drawer, Group, Loader, Stack, Text, Title } from '@mantine/core';
import { IconCircleCheck } from '@tabler/icons-react';
import { WindowClose } from '@/kit/components/WindowClose';
import { useMediaQuery, useReducedMotion } from '@mantine/hooks';
import { useQuery, useQueryClient, type UseQueryResult } from '@tanstack/react-query';
import { useEffect, useId, useRef, type ReactNode } from 'react';
import { ApiError, getProductHeld } from '@/api/client';
import { cellDate, clockSeconds } from '@/api/format';
import { useShortages, useTasks, useWorkspaceInfo } from '@/api/hooks';
import type { ProductHeld, ProductHeldGroup, ShortageList, TaskList } from '@/api/types';
import { type Agreement, issueAgreement, kpiAgreement, taskAgreement } from './agreement';
import * as P from './words';
import './product.css';

/** The KPI whose count of ingredients that need a decision follows the warehouse's own workspace. */
const DECISION_KPI = 'ContrastDecisionRequired';
/** How often the issues and tasks are read again while an issue has no record or no decision task yet. */
export const STILL_ANALYSING_AGAIN_MS = 10_000;
/** How often the received lots are read again while one of them is being added or removed. */
export const RECEIPTS_AGAIN_MS = 10_000;

/** When to read the received lots again: while one is being added or removed, else not. */
export function receiptsAgainMs(answer: ProductHeld | undefined): number | false {
  return answer?.receipts?.items.some((i) => i.state === 'adding' || i.state === 'removing')
    ? RECEIPTS_AGAIN_MS
    : false;
}

/**
 * One group, read when the window opens and on "Read again", and every `againMs` while that is given (the issues and
 * tasks, while an issue has no record or no decision task yet); forgotten once the window closes.
 */
export function useProductHeld(
  group: ProductHeldGroup,
  opened: boolean,
  againMs: number | false | ((answer: ProductHeld | undefined) => number | false) = false,
) {
  return useQuery({
    queryKey: ['productHeld', group],
    queryFn: () => getProductHeld(group),
    enabled: opened,
    staleTime: 0,
    gcTime: 0,
    retry: false,
    refetchOnWindowFocus: false,
    refetchInterval: (query) =>
      !opened ? false : typeof againMs === 'function' ? againMs(query.state.data) : againMs,
  });
}

type Issue = NonNullable<ProductHeld['issues']>['items'][number];
type Task = NonNullable<ProductHeld['tasks']>['items'][number];
/** Contrast's states of an issue that still waits for its decision task, or holds it open. */
const BEFORE_DECISION = new Set(['raising', 'analysing', 'awaiting_decision']);
/** Whether the issue's decision task is in the worklist read: by its number, or as the open task of its kind. */
const taskListed = (i: Issue, tasks: readonly Task[]) =>
  tasks.some((t) => t.taskId === i.workflowTaskId || (t.open && t.kind === `${i.about}_decision`));
/**
 * Where an issue stands in the minutes after a start or a reset. `raising`: the product does not hold it yet.
 * `analysing`: the product holds it and gave no record, and its decision task is not listed yet, since a decision task
 * exists only once the analysis ends. `unreturned`: no record yet, but its decision task is already listed. `noTask`:
 * it has its record, but no decision task yet. `shown`: its own row, with nothing to wait for.
 */
export type IssueWait = 'raising' | 'analysing' | 'unreturned' | 'noTask' | 'shown';
export function issueWait(i: Issue, refused: boolean, tasks: readonly Task[] | undefined): IssueWait {
  if (i.uid === null) return 'raising';
  if (refused || !i.answered) return 'shown';
  const listed = tasks ? taskListed(i, tasks) : i.workflowTaskId !== null;
  if (i.status === null) return listed ? 'unreturned' : 'analysing';
  if (i.resolutionType === null && BEFORE_DECISION.has(i.state) && !listed && i.workflowTaskId === null)
    return 'noTask';
  return 'shown';
}
/** Whether any issue of the answer still waits for its record or its decision task. */
export function stillWaiting(answer: ProductHeld | undefined, tasks?: ProductHeld | undefined): boolean {
  const items = answer?.issues?.items ?? [];
  const refused = answer?.failure?.reason === 'refused';
  return items.some((i) => issueWait(i, refused, tasks?.tasks?.items) !== 'shown');
}

type Query = UseQueryResult<ProductHeld>;

/** When the page's own read of a list was answered, as an instant; null before it was. */
const pageReadAt = (query: { data?: unknown; dataUpdatedAt: number }) =>
  query.data && query.dataUpdatedAt ? new Date(query.dataUpdatedAt).toISOString() : null;

/** The page's own list of the shortages, as it shows it, and when it was read. */
function usePageShortages(): { shortages: ShortageList | undefined; shortagesAt: string | null } {
  const read = useShortages();
  return { shortages: read.data, shortagesAt: pageReadAt(read) };
}

/**
 * Beside a KPI, an issue or a task the page also shows: the mark where the two agree, both values with the time each was
 * read where they do not, or why they are not compared. Nothing where there is no answer worked out from both.
 */
export function AgreementLine({ agreement, timeZone }: { agreement: Agreement | null; timeZone: string }) {
  if (!agreement) return null;
  if (agreement.kind === 'agrees')
    return (
      <span className="ph-agree ph-block" data-testid="product-held-agreement" data-agreement="agrees">
        <IconCircleCheck size={14} aria-hidden className="ph-agree-icon" />
        {P.AGREES}
      </span>
    );
  if (agreement.kind === 'notCompared')
    return (
      <span className="ph-dim ph-block" data-testid="product-held-agreement" data-agreement="not-compared">
        {P.KPI_NOT_COMPARED}
      </span>
    );
  const { page, product } = agreement;
  return (
    <span className="ph-differs ph-block" data-testid="product-held-agreement" data-agreement="differs">
      {P.differs(
        page.value,
        clockSeconds(page.at, timeZone),
        product.value,
        clockSeconds(product.at, timeZone),
      )}
    </span>
  );
}

/** A group: its heading, what it was read from and when, and its rows, its failure line or that it is being read. */
function Section({
  group,
  title,
  query,
  timeZone,
  at = null,
  summaryId,
  drawn = '',
  children,
}: {
  group: ProductHeldGroup;
  title: string;
  query: Query;
  timeZone: string;
  /** The group the window was opened at: its heading takes the focus and is scrolled into view. */
  at?: ProductHeldGroup | null;
  /** The id of the group's summary line, which the focused heading names as its description. */
  summaryId?: string;
  /** When each group was last drawn: as the groups above fill in or grow, the heading opened at is kept in view. */
  drawn?: string;
  children: (answer: ProductHeld) => ReactNode;
}) {
  const headingId = useId();
  const heading = useRef<HTMLHeadingElement>(null);
  const answer = query.data;
  const here = at === group;
  useEffect(() => {
    if (!here) return;
    // After the window's own first focus, so the focus stays on this heading.
    const timer = window.setTimeout(() => {
      heading.current?.scrollIntoView?.({ block: 'start' });
      heading.current?.focus({ preventScroll: true });
    }, 50);
    return () => window.clearTimeout(timer);
  }, [here]);
  useEffect(() => {
    // While the focus stays on it, the heading stays at the top as the groups above it are drawn.
    if (here && document.activeElement === heading.current)
      heading.current?.scrollIntoView?.({ block: 'start' });
  }, [here, drawn]);
  return (
    <section className="ph-group" aria-labelledby={headingId} data-testid={`product-held-${group}`}>
      <Title
        order={3}
        className="ph-heading"
        id={headingId}
        ref={heading}
        tabIndex={here ? -1 : undefined}
        data-autofocus={here ? true : undefined}
        aria-describedby={here && answer && summaryId ? summaryId : undefined}
      >
        {title}
      </Title>
      {answer ? (
        <Text size="xs" c="dimmed" data-testid={`product-held-${group}-source`}>
          {P.READ_FROM}{' '}
          {answer.readFrom.map((s, i) => (
            <span key={s}>
              {i ? ', ' : null}
              <Code>{s}</Code>
            </span>
          ))}
          {'. '}
          {P.readAt(clockSeconds(answer.readAt, timeZone))}
        </Text>
      ) : null}
      {query.isFetching && !answer ? (
        <Group gap={6} role="status">
          <Loader size="xs" aria-hidden />
          <Text size="sm">{P.READING}</Text>
        </Group>
      ) : null}
      {query.isError ? (
        <Text size="sm" data-testid={`product-held-${group}-failure`}>
          {P.couldNotAsk(query.error instanceof ApiError ? query.error.message : String(query.error))}
        </Text>
      ) : null}
      {answer?.failure ? (
        <Text size="sm" data-testid={`product-held-${group}-failure`}>
          {P.failureLine(answer.failure)}
        </Text>
      ) : null}
      {answer ? children(answer) : null}
    </section>
  );
}

/**
 * The KPIs, under one line that says whose figures they are: the installation's, read the same in every workspace,
 * while the issues and tasks below are this workspace's. Outside the warehouse's own workspace the line adds that a
 * decision here does not change them, and the decision KPI says where its count comes from, so that "1 ingredient needs
 * a decision" beside a decision this workspace made reads as what it is. A KPI the page also counts says whether the
 * page's count agrees, or, outside the warehouse's own workspace, why the two are not compared.
 */
function Kpis({ answer, practice, timeZone }: { answer: ProductHeld; practice: boolean; timeZone: string }) {
  // The page's own list of the shortages, as it shows it, and when it was read: what the KPIs are compared with. It is
  // read here, so that it is asked for only once the window is open.
  const { shortages, shortagesAt } = usePageShortages();
  const items = answer.kpis?.items;
  if (!items) return null;
  if (!items.length) return <Text size="sm">{P.NO_KPIS}</Text>;
  return (
    <>
      <Text size="sm" data-testid="product-held-kpis-whose">
        {practice ? P.KPIS_WHOSE_PRACTICE : P.KPIS_WHOSE}
      </Text>
      <ul className="ph-list" data-testid="product-held-kpis-rows">
        {items.map((k) => (
          <li key={k.name}>
            <Code>{k.name}</Code>
            <span className="ph-value">{P.kpiFigure(k)}</span>
            {k.issueKpi ? <span className="ph-dim"> · {P.ISSUE_KPI}</span> : null}
            {practice && k.name === DECISION_KPI ? (
              <span className="ph-dim ph-block" data-testid="product-held-decision-kpi-whose">
                {P.DECISION_KPI_PRACTICE}
              </span>
            ) : null}
            <AgreementLine
              agreement={kpiAgreement(k, answer.readAt, shortages, shortagesAt, practice)}
              timeZone={timeZone}
            />
          </li>
        ))}
      </ul>
    </>
  );
}

/**
 * The issues. Those the product does not hold yet, still analyses, or has not returned the record of while their
 * decision task is listed are said so once for each kind (in the minutes after a start or a reset), with how the window
 * reads again; the others each have their row.
 */
function Issues({
  answer,
  tasks,
  timeZone,
  nudge,
}: {
  answer: ProductHeld;
  tasks: readonly Task[] | undefined;
  timeZone: string;
  /** Whether an empty list says how an issue comes to be here: where a decision raises one in the product. */
  nudge: boolean;
}) {
  // The page's own list of the shortages, and when it was read: each issue's decision as the page shows it.
  const { shortages, shortagesAt } = usePageShortages();
  const issues = answer.issues;
  if (!issues) return null;
  const refused = answer.failure?.reason === 'refused';
  const wait = (w: IssueWait) => issues.items.filter((i) => issueWait(i, refused, tasks) === w);
  const notHeld = wait('raising');
  const inAnalysis = wait('analysing');
  const unreturned = wait('unreturned');
  const rows = issues.items.filter((i) => {
    const w = issueWait(i, refused, tasks);
    return w === 'shown' || w === 'noTask';
  });
  const anyWait = issues.items.some((i) => issueWait(i, refused, tasks) !== 'shown');
  const ids = (list: Issue[]) =>
    list.map((i, k) => (
      <span key={i.decisionIssueId}>
        {k ? ' ' : null}
        <Code>{i.uid}</Code>
      </span>
    ));
  return (
    <>
      {anyWait ? (
        <div data-testid="product-held-issues-waiting">
          {notHeld.length ? <Text size="sm">{P.stillRaising(notHeld.length)}</Text> : null}
          {inAnalysis.length ? (
            <Text size="sm">
              {P.stillAnalysing(inAnalysis.length)} {ids(inAnalysis)}
            </Text>
          ) : null}
          {unreturned.length ? (
            <Text size="sm">
              {P.recordNotYet(unreturned.length)} {ids(unreturned)}
            </Text>
          ) : null}
          <Text size="xs" c="dimmed">
            {P.readsAgain(STILL_ANALYSING_AGAIN_MS / 1000)}
          </Text>
        </div>
      ) : null}
      {rows.length ? (
        <ul className="ph-list" data-testid="product-held-issues-rows">
          {rows.map((i) => {
            const second = P.issueSecond(i);
            return (
              <li key={i.decisionIssueId}>
                {i.uid ? <Code>{i.uid}</Code> : null}
                <span className="ph-value">{P.issueLine(i, refused)}</span>
                {second ? <span className="ph-dim ph-block">{second}</span> : null}
                {!i.answered && i.status !== null && i.readAt ? (
                  <span className="ph-dim ph-block">{P.olderRead(clockSeconds(i.readAt, timeZone))}</span>
                ) : null}
                <AgreementLine agreement={issueAgreement(i, shortages, shortagesAt)} timeZone={timeZone} />
              </li>
            );
          })}
        </ul>
      ) : notHeld.length || inAnalysis.length || unreturned.length ? null : (
        <Text size="sm" data-testid="product-held-no-issues">
          {nudge && !issues.simulated ? P.NO_ISSUES_YET : P.NO_ISSUES}
        </Text>
      )}
      {issues.more ? <Text size="sm">{P.moreIssues(issues.more)}</Text> : null}
      {issues.simulated ? <Text size="sm">{P.simulatedLine(issues.simulated)}</Text> : null}
    </>
  );
}

/**
 * The tasks, each with its state, role and answer. A decision's answer is a letter, so its choice's name is taken from
 * the workflow tasks the page already reads (GET /tasks, the same tasks with their choices); a task not found there
 * shows the letter alone.
 */
function Tasks({
  answer,
  waiting,
  nudge,
  timeZone,
}: {
  answer: ProductHeld;
  waiting: boolean;
  nudge: boolean;
  timeZone: string;
}) {
  // The page's own workflow tasks: each task's choices, and what each task is compared with.
  const page = useTasks();
  const list: TaskList | undefined = page.data;
  const listAt = pageReadAt(page);
  const tasks = answer.tasks;
  if (!tasks) return null;
  if (!tasks.items.length)
    return (
      <Text size="sm" data-testid="product-held-no-tasks">
        {waiting ? P.NO_TASK_YET : nudge ? P.NO_TASKS_YET : P.NO_TASKS}
      </Text>
    );
  const choicesOf = (taskId: string) =>
    [...(list?.items ?? []), ...(list?.recent ?? [])].find((t) => t.taskId === taskId)?.choices;
  return (
    <ul className="ph-list" data-testid="product-held-tasks-rows">
      {tasks.items.map((t) => (
        <li key={t.taskId} data-testid={`product-held-task-${t.taskId}`}>
          <Code>{t.taskId}</Code> <span>{t.title}</span>
          <span className="ph-dim ph-block">{P.taskLine(t, choicesOf(t.taskId))}</span>
          <AgreementLine agreement={taskAgreement(t, answer.readAt, list, listAt)} timeZone={timeZone} />
        </li>
      ))}
    </ul>
  );
}

function Lots({ answer, summaryId }: { answer: ProductHeld; summaryId: string }) {
  const lots = answer.lots;
  if (!lots) return null;
  if (!lots.mirrored)
    return (
      <Text size="sm" id={summaryId}>
        {lots.why === 'practice' ? P.PRACTICE : P.MIRROR_OFF}
      </Text>
    );
  const behind = lots.lots !== lots.contrast.lots || lots.units !== lots.contrast.units;
  return (
    <>
      <Text size="sm" fw={600} id={summaryId} data-testid="product-held-lots-line">
        {lots.lots ? P.lotsLine(lots.lots, lots.units) : P.NO_LOTS}
      </Text>
      <Text size="sm" data-testid="product-held-lots-contrast">
        {P.contrastLine(lots.contrast.lots, lots.contrast.units)}
        {behind ? ` ${P.WRITING}` : null}
      </Text>
      {lots.items.length ? (
        <details className="ph-fold">
          <summary>{P.showLots(lots.lots)}</summary>
          <ul className="ph-list">
            {lots.items.map((l) => (
              <li key={l.uid}>
                <Code>{l.uid}</Code> <span>{P.lotLine(l.productId, l.quantityReserved, l.quantity)}</span>
              </li>
            ))}
          </ul>
          {lots.more ? <Text size="sm">{P.moreLots(lots.more)}</Text> : null}
        </details>
      ) : null}
    </>
  );
}

/**
 * The lots received at the dock: the summary line, then each lot with where its write stands. The state words sit in
 * one polite live region; an equal read draws the same words, so nothing is said again.
 */
export function ReceivedLots({ answer, summaryId }: { answer: ProductHeld; summaryId: string }) {
  const receipts = answer.receipts;
  if (!receipts) return null;
  if (!receipts.mirrored)
    return (
      <Text size="sm" id={summaryId}>
        {receipts.why === 'practice' ? P.RECEIPTS_PRACTICE : P.RECEIPTS_OFF}
      </Text>
    );
  return (
    <>
      <Text size="sm" fw={600} id={summaryId} data-testid="product-held-receipts-line">
        {receipts.items.length ? P.receiptsLine(receipts.lots, receipts.units) : P.NO_RECEIPTS}
      </Text>
      {receipts.items.length ? (
        <ul className="ph-list" aria-live="polite" data-testid="product-held-receipts-rows">
          {receipts.items.map((l) => (
            <li key={l.uid} data-testid={`product-held-receipt-${l.uid}`}>
              <Code>{l.uid}</Code>{' '}
              <span>{P.receivedLot(l.productId, l.quantity, cellDate(l.expiryDate), l.reserved)}</span>
              <span className="ph-dim ph-block" data-testid="product-held-receipt-state">
                {l.state === 'written'
                  ? P.IN_ITS_INVENTORY
                  : l.state === 'adding'
                    ? P.BEING_ADDED
                    : l.state === 'removing'
                      ? P.BEING_REMOVED
                      : P.notAdded(l.message ?? '', l.again)}
              </span>
            </li>
          ))}
        </ul>
      ) : null}
    </>
  );
}

export function ProductHeldWindow({
  opened,
  at = null,
  onClose,
}: {
  opened: boolean;
  /** The group to open at, with the focus on its heading; null opens at the top. */
  at?: ProductHeldGroup | null;
  onClose(): void;
}) {
  const lotsSummary = useId();
  const receiptsSummary = useId();
  const phone = useMediaQuery('(max-width: 36em)', false);
  const reduced = useReducedMotion();
  const info = useWorkspaceInfo().data;
  const timeZone = info?.rules.timeZone ?? 'UTC';
  // Outside the warehouse's own workspace the KPIs are another workspace's figures, and where this workspace's
  // analyses raise their issues in the product (not simulated by a changed switch), an empty list says how to fill it.
  const practice = !!info && info.context.kind !== 'base';
  const nudge =
    practice &&
    !(info.switches ?? []).some((s) => s.name === 'CONTRAST_VISITOR_ISSUES' && s.value === 'simulated');
  const kpis = useProductHeld('kpis', opened);
  // While an issue has no record yet, the issues and tasks are read again by themselves until each has one.
  // While an issue has no record or no decision task yet, the issues and tasks are read again by themselves until
  // each has both. Where an issue stands needs both answers, so each read looks up the other group's last answer.
  const client = useQueryClient();
  const last = (group: ProductHeldGroup) => client.getQueryData<ProductHeld>(['productHeld', group]);
  const issues = useProductHeld('issues', opened, (a) =>
    stillWaiting(a, last('tasks')) ? STILL_ANALYSING_AGAIN_MS : false,
  );
  const tasks = useProductHeld('tasks', opened, (t) =>
    stillWaiting(last('issues'), t) ? STILL_ANALYSING_AGAIN_MS : false,
  );
  const nowWaiting = stillWaiting(issues.data, tasks.data);
  const lots = useProductHeld('lots', opened);
  const receipts = useProductHeld('receipts', opened, receiptsAgainMs);
  const all = [kpis, issues, tasks, lots, receipts];
  const drawn = all.map((q) => `${q.dataUpdatedAt}:${q.errorUpdatedAt}`).join(' ');
  return (
    // The window's own title row, not the drawer's header: the page has its own banner, and a second one would be
    // a landmark of the same name.
    <Drawer.Root
      opened={opened}
      onClose={onClose}
      position="right"
      size={phone ? '100%' : 'lg'}
      transitionProps={reduced ? { duration: 0 } : undefined}
    >
      <Drawer.Overlay />
      <Drawer.Content data-testid="product-held">
        <Drawer.Body>
          <Stack gap="lg" pt="md">
            <Group justify="space-between" align="center" wrap="nowrap" gap="sm">
              <Drawer.Title className="ph-title">{P.TITLE}</Drawer.Title>
              <Group gap="xs" wrap="nowrap">
                <Button
                  size="compact-sm"
                  variant="default"
                  onClick={() => all.forEach((q) => void q.refetch())}
                  disabled={all.some((q) => q.isFetching)}
                  data-testid="product-held-again"
                >
                  {P.READ_AGAIN}
                </Button>
                <WindowClose onClick={onClose} label={P.CLOSE} />
              </Group>
            </Group>
            <Text size="sm" data-testid="product-held-intro">
              {P.INTRO}
            </Text>
            <Section group="kpis" title={P.KPIS} query={kpis} timeZone={timeZone}>
              {(a) => <Kpis answer={a} practice={practice} timeZone={timeZone} />}
            </Section>
            <Section group="issues" title={P.ISSUES} query={issues} timeZone={timeZone} at={at} drawn={drawn}>
              {(a) => (
                <Issues answer={a} tasks={tasks.data?.tasks?.items} timeZone={timeZone} nudge={nudge} />
              )}
            </Section>
            <Section group="tasks" title={P.TASKS} query={tasks} timeZone={timeZone}>
              {(a) => <Tasks answer={a} waiting={nowWaiting} nudge={nudge} timeZone={timeZone} />}
            </Section>
            <Section
              group="lots"
              title={P.LOTS}
              query={lots}
              timeZone={timeZone}
              at={at}
              drawn={drawn}
              summaryId={lotsSummary}
            >
              {(a) => <Lots answer={a} summaryId={lotsSummary} />}
            </Section>
            <Section
              group="receipts"
              title={P.RECEIPTS}
              query={receipts}
              timeZone={timeZone}
              at={at}
              drawn={drawn}
              summaryId={receiptsSummary}
            >
              {(a) => <ReceivedLots answer={a} summaryId={receiptsSummary} />}
            </Section>
          </Stack>
        </Drawer.Body>
      </Drawer.Content>
    </Drawer.Root>
  );
}
