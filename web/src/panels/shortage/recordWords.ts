// The words of the panel that shows the shortage's decision issue as Supply Chain Orchestrator holds it: read only,
// through Contrast's own route, so it works where the product's own pages cannot be opened.
import type { ProductRecord } from '@/api/types';

export const SHOW_RECORD = "Show the product's record";
export const READ_AGAIN = 'Read again';
export const CLOSE = 'Close';
export const READING = 'Reading the record';
export const SHOW_STORED_TEXT = 'Show the stored text';
export const READ_ONLY = 'Read only. Decisions are made on this page; Contrast records them on this task.';

/** The panel's heading, with when the record shown was read. */
export const recordHeading = (time: string | null) =>
  time
    ? `The issue as Supply Chain Orchestrator holds it, read ${time}`
    : 'The issue as Supply Chain Orchestrator holds it';

export const NOT_HELD_YET = 'Supply Chain Orchestrator does not hold this issue yet: it is being raised.';
export const NO_ANALYSIS_YET = 'The analysis has not written its record yet.';
export const RESOLVED_NOT_CLOSED =
  'Shortage resolved here; Supply Chain Orchestrator has not closed this issue yet: Contrast keeps trying.';
export const REPLACED_NOT_CLOSED =
  'This issue was replaced here; Supply Chain Orchestrator has not closed it yet: Contrast keeps trying.';
export const FAILED = 'The analysis did not finish; this is the record as the product holds it.';
export const SIMULATED =
  'This demo simulates Supply Chain Orchestrator for visitors: there is no product record for this issue.';
/** The product did not answer this read in time: the last good read is shown, or there is none. */
export const noAnswer = (time: string | null) =>
  time
    ? `Supply Chain Orchestrator did not answer within 5 seconds. Shown: its record as read at ${time}.`
    : 'Supply Chain Orchestrator did not answer within 5 seconds. Read again.';

// The rows, each named as the product's own record names its part.
export const ROW_ISSUE = 'Issue';
export const ROW_ANALYSIS = 'Analysis';
export const ROW_OPTIONS = 'Options';
export const ROW_TASK = 'Decision task';
export const ROW_ACTION = 'Action taken';
export const ROW_RUN = 'Scenario analysis';
export const runRow = (uid: string, status: string) => `ContrastDeliveries, run ${uid}: ${status}`;
export const ROOT_CAUSE = 'Root cause';
export const IMPACT = 'Impact';
export const RECOMMENDATION = 'Recommendation';

type Issue = NonNullable<ProductRecord['issue']>;
type Analysis = NonNullable<ProductRecord['analysis']>;
type Task = NonNullable<ProductRecord['task']>;

/** How the product says the issue was raised: by its trigger, and the KPI or object that raised it. */
const raisedBy = (i: Issue) =>
  i.triggerType ? `raised by ${[i.triggerType, i.triggerObjectId].filter(Boolean).join(' ')}` : null;

/** The issue's row: its id in the product, its status (with how it was closed), and how it was raised. */
export const issueRow = (i: Issue) =>
  [i.uid, i.resolutionType ? `${i.status ?? ''} (${i.resolutionType})` : i.status, raisedBy(i)]
    .filter(Boolean)
    .join(' · ');

/** "A, B, C; A recommended (as above)": the scenarios' letters, the recommended one, and whether it is the page's pick. */
export function optionsRow(a: Analysis, pagePick: string | null): string {
  const letters = a.options.map((o) => o.letter).join(', ');
  const recommended = a.options.filter((o) => o.recommended).map((o) => o.letter);
  if (!recommended.length) return letters;
  const same = recommended.length === 1 && recommended[0] === pagePick ? ' (as above)' : '';
  return `${letters}; ${recommended.join(', ')} recommended${same}`;
}

/** The task's row: its id in the worklist, its status and its role; when it was read where that differs. */
export const taskRow = (t: Task, readAt: string | null) =>
  [t.workflowTaskId, t.status, t.role ? `role ${t.role}` : null, readAt ? `read ${readAt}` : null]
    .filter(Boolean)
    .join(' · ');

/** The action the task was answered with: its letter, and the scenario's name where the record gives it. */
export function actionRow(letter: string, a: Analysis | null): string {
  const name = a?.options.find((o) => o.letter === letter)?.name;
  return name ? `${letter}: ${name}` : letter;
}

/** One scenario's stored text: "A. Ask the dock: Ask the dock whether ...". */
export const scenarioText = (o: Analysis['options'][number]) =>
  [`${o.letter}.`, o.name ? `${o.name}:` : null, o.description].filter(Boolean).join(' ');

/** The other stored fields, in the product's own names and values, one line. */
export function storedFields(i: Issue | null, a: Analysis | null): string {
  const parts = [
    i?.impactedObjectType || i?.impactedObjectId
      ? `impacted ${[i.impactedObjectType, i.impactedObjectId].filter(Boolean).join(' ')}`
      : null,
    i?.processName ? `process ${i.processName}` : null,
    i?.severity !== null && i?.severity !== undefined ? `severity ${i.severity}` : null,
    i?.urgency !== null && i?.urgency !== undefined ? `urgency ${i.urgency}` : null,
    a?.resolution ? `resolution ${a.resolution}` : null,
  ].filter(Boolean);
  const line = parts.join(', ');
  return line ? `${line.charAt(0).toUpperCase()}${line.slice(1)}.` : '';
}
