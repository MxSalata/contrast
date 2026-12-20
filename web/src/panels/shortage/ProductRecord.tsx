import { Alert, Box, Button, Group, Loader, Text } from '@mantine/core';
import { useEffect, useRef, type ReactNode } from 'react';
import { ApiError } from '@/api/client';
import { clockSeconds, zoneName } from '@/api/format';
import { keys, useProductRecord, useScoRun } from '@/api/hooks';
import { useHolder } from '@/api/ownChange';
import type { DecisionIssue, ProductRecord, ScoRun, ShortageDetail } from '@/api/types';
import { shownProposal } from './proposal';
import { useSavingLine } from './savingLine';
import * as C from './recordWords';

/** When a record was read, to the second, with the zone's short name after it: "14:02:11 GMT". */
const readTime = (instant: string, timeZone: string) =>
  `${clockSeconds(instant, timeZone)} ${zoneName(instant, timeZone)}`;

/**
 * The sentence above the record, by what the record is: an issue the product does not hold yet, a simulated one, one
 * the product did not answer for, a failed analysis, an issue that ended here but is still open in the product, or an
 * analysis that has not written its record. None when the record speaks for itself.
 */
export function notesOf(record: ProductRecord, shortageResolved: boolean, timeZone: string): string[] {
  if (record.simulated) return [C.SIMULATED];
  if (record.productIssueUid === null) return [C.NOT_HELD_YET];
  const notes: string[] = [];
  if (!record.answered) notes.push(C.noAnswer(record.readAt ? readTime(record.readAt, timeZone) : null));
  if (!record.answered && !record.readAt) return notes;
  const closed = record.issue?.status === 'closed';
  if (record.state === 'failed') notes.push(C.FAILED);
  else if (record.state === 'superseded' && !closed) notes.push(C.REPLACED_NOT_CLOSED);
  else if (record.state === 'cancelled' && shortageResolved && !closed) notes.push(C.RESOLVED_NOT_CLOSED);
  else if (
    (record.state === 'raising' || record.state === 'analysing') &&
    (!record.analysis || (record.analysis.options.length === 0 && !record.analysis.rootCause))
  )
    notes.push(C.NO_ANALYSIS_YET);
  return notes;
}

/**
 * The record's rows, as the product holds them; a row the record has nothing for is left out. After the action, the
 * reader's own run of the shortage's deliveries in Scenario Analysis, with its id and status in the product.
 */
function Rows({
  record,
  pagePick,
  timeZone,
  run = null,
}: {
  record: ProductRecord;
  pagePick: string | null;
  timeZone: string;
  run?: ScoRun | null;
}) {
  const { issue, analysis, task } = record;
  const readAt = record.readAt ? readTime(record.readAt, timeZone) : null;
  const taskReadAt = task ? readTime(task.readAt, timeZone) : null;
  const action = analysis?.actionTaken ?? task?.action ?? null;
  const rows: [string, string, string | null][] = [];
  if (issue) rows.push([C.ROW_ISSUE, C.issueRow(issue), issue.resolutionNote]);
  if (analysis?.status) rows.push([C.ROW_ANALYSIS, analysis.status, null]);
  if (analysis && analysis.options.length) rows.push([C.ROW_OPTIONS, C.optionsRow(analysis, pagePick), null]);
  if (task) rows.push([C.ROW_TASK, C.taskRow(task, taskReadAt !== readAt ? taskReadAt : null), null]);
  if (action) rows.push([C.ROW_ACTION, C.actionRow(action, analysis), null]);
  if (run) rows.push([C.ROW_RUN, C.runRow(run.productRunUid, run.productStatus ?? run.state), null]);
  if (!rows.length) return null;
  return (
    <dl className="sh-prodrec-rows" data-testid="product-record-rows">
      {rows.map(([label, value, note]) => (
        <div key={label} className="sh-prodrec-row">
          <dt>{label}</dt>
          <dd>
            {value}
            {note ? <q className="sh-prodrec-note">{note}</q> : null}
          </dd>
        </div>
      ))}
    </dl>
  );
}

/** The texts the product stored for the issue's analysis, as stored, folded until asked for. */
function StoredText({ record }: { record: ProductRecord }) {
  const a = record.analysis;
  const fields = C.storedFields(record.issue, a);
  const texts: [string, string][] = [];
  if (a?.rootCause) texts.push([C.ROOT_CAUSE, a.rootCause]);
  if (a?.impact) texts.push([C.IMPACT, a.impact]);
  if (a?.recommendation) texts.push([C.RECOMMENDATION, a.recommendation]);
  if (!texts.length && !a?.options.length && !fields) return null;
  return (
    <details className="sh-prodrec-stored" data-testid="product-record-stored">
      <summary>{C.SHOW_STORED_TEXT}</summary>
      <blockquote className="sh-prodrec-quote">
        {texts.map(([label, text]) => (
          <Text size="sm" key={label}>
            {label}: {text}
          </Text>
        ))}
        {a?.options.map((o) => (
          <Text size="sm" key={o.letter}>
            {C.scenarioText(o)}
          </Text>
        ))}
        {fields ? (
          <Text size="xs" c="dimmed">
            {fields}
          </Text>
        ) : null}
      </blockquote>
    </details>
  );
}

/**
 * The decision issue as Supply Chain Orchestrator holds it, under the product's three steps: read only, through
 * Contrast's own route, never through the product's pages. An issue the product does not hold yet, and a simulated one,
 * are never read. The record is read when the panel opens, again when the issue's state moves on, and on "Read again".
 */
export function ProductRecordPanel({
  id,
  detail,
  issue,
  state,
  timeZone,
  onClose,
  places = null,
}: {
  id: string;
  detail: ShortageDetail;
  issue: DecisionIssue;
  state: DecisionIssue['state'];
  timeZone: string;
  onClose: () => void;
  /** Where the product holds each step: the issue's id, the analysis's process, the worklist, and their own pages. */
  places?: ReactNode;
}) {
  const noRead = !!issue.simulated || issue.productIssueUid === null;
  const query = useProductRecord(detail.shortage.episodeId, issue.decisionIssueId, state, !noRead);
  // From the press of a choice until the record is read again after its answer, its rows are those before the choice:
  // the page's saving line stands in their place (a new plan's held line after a receipt or release).
  const holder = useHolder(keys.productRecord(detail.shortage.episodeId, issue.decisionIssueId, state));
  const savingLine = useSavingLine(holder?.kind === 'decision');
  const heldLine = holder ? (holder.kind === 'decision' ? savingLine : holder.line) : null;
  const record = heldLine ? undefined : query.data;
  const proposal = shownProposal(detail);
  const pagePick = proposal
    ? (issue.options.find((o) => o.optionId === proposal.ranking[0])?.letter ?? null)
    : null;
  const notes = noRead
    ? [issue.simulated ? C.SIMULATED : C.NOT_HELD_YET]
    : heldLine
      ? [heldLine]
      : record
        ? notesOf(record, detail.shortage.state === 'resolved', timeZone)
        : [];
  const readAt = record?.readAt ? readTime(record.readAt, timeZone) : null;
  // The reader's own run of the deliveries in Scenario Analysis, while it is of the plan shown.
  const sco = useScoRun(detail.shortage.episodeId).data;
  const run = sco?.run && sco.run.kind === 'own' && !sco.stale ? sco.run : null;
  const headingId = `${id}-heading`;
  // It opens under the steps, often below the fold: once opened it is brought into view, as "Not here yet" brings its
  // panel, so the press is seen to do something.
  const ref = useRef<HTMLDivElement>(null);
  useEffect(() => {
    const still = window.matchMedia?.('(prefers-reduced-motion: reduce)').matches ?? false;
    ref.current?.scrollIntoView?.({ block: 'nearest', behavior: still ? 'auto' : 'smooth' });
  }, []);
  return (
    <Box
      id={id}
      ref={ref}
      className="sh-prodrec"
      data-testid="product-record"
      role="region"
      aria-labelledby={headingId}
    >
      <Group justify="space-between" align="center" gap="xs" wrap="wrap">
        <Text fw={600} size="sm" id={headingId} data-testid="product-record-heading">
          {C.recordHeading(noRead ? null : readAt)}
        </Text>
        <Group gap={6} wrap="nowrap">
          {noRead ? null : (
            <Button
              size="compact-xs"
              variant="default"
              onClick={() => void query.refetch()}
              disabled={query.isFetching}
              data-testid="product-record-again"
            >
              {C.READ_AGAIN}
            </Button>
          )}
          <Button size="compact-xs" variant="subtle" onClick={onClose} data-testid="product-record-close">
            {C.CLOSE}
          </Button>
        </Group>
      </Group>
      {places}
      {!noRead && query.isFetching && !record && !heldLine ? (
        <Group gap={6} role="status" mt={6}>
          <Loader size="xs" aria-hidden />
          <Text size="sm">{C.READING}</Text>
        </Group>
      ) : null}
      {!noRead && query.isError ? (
        <Alert color="red" role="alert" mt={6} data-testid="product-record-error">
          {query.error instanceof ApiError ? query.error.message : String(query.error)}
        </Alert>
      ) : null}
      {notes.map((n) => (
        <Text size="sm" mt={6} key={n} data-testid="product-record-note">
          {n}
        </Text>
      ))}
      {record && !noRead ? (
        <>
          <Rows record={record} pagePick={pagePick} timeZone={timeZone} run={run} />
          <StoredText record={record} />
        </>
      ) : null}
      <Text size="xs" c="dimmed" mt={6} data-testid="product-record-read-only">
        {C.READ_ONLY}
      </Text>
    </Box>
  );
}
