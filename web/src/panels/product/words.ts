// The words of the window "In Supply Chain Orchestrator now": what the product holds of this workspace's work, read
// live from the product when the window opens, each group under the name of the product's own call or table it was
// read from.
import type { ProductHeld, ProductHeldIssue, ProductHeldKpi, ProductHeldTask } from '@/api/types';

const n = (x: number) => x.toLocaleString('en-GB', { maximumFractionDigits: 2 });
const plural = (x: number, one: string, many: string) => `${n(x)} ${x === 1 ? one : many}`;

/** The quiet line that opens the window, and its second line. */
export const LINE = 'In Supply Chain Orchestrator now';
export const LINE_SUB = 'Its own KPIs, issues, tasks and lots, read live';
/** The link beside a saved decision that opens the window at the issues. */
export const SEE_ISSUE = 'See the issue in Supply Chain Orchestrator now';
/** The link beside a recorded receipt that opens the window at its lot. */
export const SEE_IT = 'See it in Supply Chain Orchestrator now';
/** The link in the release banner that opens the window at the reserved lots. */
export const SEE_RESERVED_LOTS = 'See the reserved lots in Supply Chain Orchestrator now';

export const TITLE = 'In Supply Chain Orchestrator now';
export const INTRO =
  "Supply Chain Orchestrator's own records of this work, read live from the product when this window opened. Read only: looking changes nothing.";
export const READ_AGAIN = 'Read again';
export const CLOSE = 'Close';
export const READING = 'Reading';
/** When a group was read. */
export const readAt = (time: string) => `Read ${time}`;
/** Under each group: the product's own calls or tables it was read from. */
export const READ_FROM = 'Read from';

export const KPIS = 'Business KPIs Contrast defined';
export const ISSUES = 'Issues';
export const TASKS = 'Tasks in its worklist';
export const LOTS = 'Lots reserved by releases';
export const RECEIPTS = 'Lots received at the dock';

/** The one line a group says when it could not be read; the other groups still show. */
export function failureLine(failure: NonNullable<ProductHeld['failure']>): string {
  if (failure.reason === 'no_answer') return 'Supply Chain Orchestrator did not answer within 5 seconds.';
  if (failure.reason === 'refused')
    return failure.httpStatus
      ? `Supply Chain Orchestrator refused this read (HTTP ${failure.httpStatus}).`
      : 'Supply Chain Orchestrator refused this read.';
  return 'Contrast could not read this from Supply Chain Orchestrator.';
}
/** The line of a group whose request to Contrast itself failed. */
export const couldNotAsk = (message: string) => `This could not be read: ${message}`;

// The KPIs: each by its name in the product, with what its value counts.
/** A KPI's figure in words: a percentage as its two counts, never a rounded percentage; a count with what it counts. */
export function kpiFigure(k: ProductHeldKpi): string {
  if (!k.read) return 'Its value was not read.';
  if (k.valueType === 'percentage' && k.rawValue !== null && k.baseValue !== null) {
    const counts = `${n(k.rawValue)} of ${n(k.baseValue)}`;
    if (k.name === 'ContrastSupplierOnTimeCommitted')
      return `${counts} deliveries on time by the promised date`;
    if (k.name === 'ContrastSupplierOnTimeRequested') return `${counts} deliveries on time by the date asked`;
    return counts;
  }
  const v = k.rawValue ?? k.value;
  if (v === null) return 'No value.';
  switch (k.name) {
    case 'ContrastPartsShort':
      return `${plural(v, 'ingredient', 'ingredients')} short in the warehouse's plan`;
    case 'ContrastStockInsideWindow':
      return `${plural(v, 'unit', 'units')} in lots that expire within the shelf-life window`;
    case 'ContrastDampHours':
      return `${plural(v, 'hour', 'hours')} in the newest damp spell`;
    case 'ContrastDecisionRequired':
      return `${plural(v, 'ingredient needs', 'ingredients need')} a decision`;
    case 'ContrastDampSpell':
      return `${plural(v, 'location', 'locations')} in a damp spell`;
    default:
      return n(v);
  }
}
export const ISSUE_KPI = 'raises an issue for each';
/**
 * Under the KPIs' heading: whose figures they are. The product works the KPIs out for the whole installation, so they
 * read the same in every workspace, while the issues and tasks below are this workspace's own; outside the warehouse's
 * own workspace a decision does not change them.
 */
export const KPIS_WHOSE =
  "The installation's own figures, the same in every workspace; the issues and tasks below are this workspace's.";
export const KPIS_WHOSE_PRACTICE =
  "The installation's own figures, the same in every workspace, so a decision here does not change them; the issues and tasks below are this workspace's.";
/** Beside the decision KPI outside the warehouse's own workspace: where its count comes from. */
export const DECISION_KPI_PRACTICE = "counted in the warehouse's own workspace, not this one";
export const NO_KPIS = 'Supply Chain Orchestrator holds no KPI whose name starts Contrast.';

// Beside a KPI, an issue or a task the page also shows: whether the two agree as read.
/** Where the product's value and the page's are equal as read. */
export const AGREES = 'Agrees with this page';
/** Where they are not: both values side by side, each with the time it was read. */
export const differs = (page: string, pageAt: string, product: string, productAt: string) =>
  `Not the same as this page: this page ${page}, read ${pageAt}; Supply Chain Orchestrator ${product}, read ${productAt}.`;
/** Outside the warehouse's own workspace, beside a KPI the page also counts: why the two are not compared. */
export const KPI_NOT_COMPARED =
  "Not compared with this page: this figure is the installation's, and the page counts this workspace's shortages.";

// The issues.
/**
 * One issue as the product holds it: its status, what raised it and what it is about. `refused` when the product
 * refused the group's reads, so that no record is said to come in a minute.
 */
export function issueLine(i: ProductHeldIssue, refused = false): string {
  if (i.uid === null) return 'Being raised: Supply Chain Orchestrator does not hold it yet.';
  if (!i.answered && i.status === null) return 'Supply Chain Orchestrator did not answer for this issue.';
  if (i.status === null && refused) return 'Supply Chain Orchestrator gave no record of this issue.';
  if (i.status === null)
    return 'Supply Chain Orchestrator gave no record of this issue just now. Read again in a minute.';
  const parts = [
    i.status ? (i.resolutionType ? `${i.status} (${i.resolutionType})` : i.status) : null,
    i.triggerType ? `raised by ${[i.triggerType, i.triggerObjectId].filter(Boolean).join(' ')}` : null,
    i.impactedObjectId ? `on ${[i.impactedObjectType, i.impactedObjectId].filter(Boolean).join(' ')}` : null,
  ].filter(Boolean);
  return parts.join(' · ');
}
/** The issue's analysis and decision task, as the product holds them. */
export function issueSecond(i: ProductHeldIssue): string | null {
  const parts = [
    i.analysisStatus ? `analysis ${i.analysisStatus}` : null,
    i.processName ? `by ${i.processName}` : null,
    i.workflowTaskId ? `task ${i.workflowTaskId}` : null,
  ].filter(Boolean);
  return parts.length ? parts.join(' · ') : null;
}
/** An issue whose last good read is shown because the product did not answer this time, or refused it. */
export const olderRead = (time: string) => `Not read now; as read at ${time}.`;
export const NO_ISSUES = 'This workspace has no issue in Supply Chain Orchestrator.';
/**
 * Outside the warehouse's own workspace, where analysing a shortage raises its issue in the product and opening the
 * shortage asks for that analysis: how one comes to be here.
 */
export const NO_ISSUES_YET =
  'This workspace has no issue in Supply Chain Orchestrator yet. Open a shortage, and its issue shows here.';
/**
 * Said once for the issues the product holds no record of yet, in the minutes after a start or a reset: those it does
 * not hold yet, and those it holds while it still analyses them.
 */
export const stillRaising = (count: number) =>
  count === 1
    ? 'Being raised: Supply Chain Orchestrator does not hold this issue yet.'
    : `Being raised: Supply Chain Orchestrator does not hold these ${plural(count, 'issue', 'issues')} yet.`;
export const stillAnalysing = (count: number) =>
  count === 1
    ? 'Supply Chain Orchestrator is still analysing this issue.'
    : `Supply Chain Orchestrator is still analysing these ${plural(count, 'issue', 'issues')}.`;
/** Said once for the issues whose decision task is already listed while the product has not returned their record. */
export const recordNotYet = (count: number) =>
  count === 1
    ? "Supply Chain Orchestrator has not returned this issue's record yet."
    : `Supply Chain Orchestrator has not returned the records of these ${plural(count, 'issue', 'issues')} yet.`;
/** How the window reads again while an issue has no record or no decision task yet. */
export const readsAgain = (seconds: number) =>
  `This window reads its issues and tasks again every ${n(seconds)} seconds until each issue has its record and its decision task.`;
export const simulatedLine = (count: number) =>
  `${plural(count, 'decision is', 'decisions are')} simulated for this demo and not in Supply Chain Orchestrator.`;
export const moreIssues = (count: number) => `And ${plural(count, 'older issue', 'older issues')}.`;

// The tasks.
/**
 * The action a task was answered with, and beside a decision's letter the name of that choice where the task's choices
 * give it: "answered A (Ask the dock)"; any other action as the product records it, "answered Started".
 */
export function answeredLine(
  answer: string,
  choices?: readonly { letter: string; name: string }[] | null,
): string {
  const name = choices?.find((c) => c.letter === answer)?.name;
  return name ? `answered ${answer} (${name})` : `answered ${answer}`;
}
/** A task's state in the worklist, and the action it was answered with, named as `answeredLine` names it. */
export function taskLine(
  t: ProductHeldTask,
  choices?: readonly { letter: string; name: string }[] | null,
): string {
  return [t.state, `role ${t.role}`, t.answer ? answeredLine(t.answer, choices) : null]
    .filter(Boolean)
    .join(' · ');
}
export const NO_TASKS = 'No task of this workspace is open or was completed in the last 24 hours.';
/**
 * Outside the warehouse's own workspace, where the product's analysis of an opened shortage creates its decision task
 * and a decision answers it: how one comes to be here.
 */
export const NO_TASKS_YET =
  'No task of this workspace is open or was completed in the last 24 hours. Open a shortage, and its decision task shows here once the product has analysed it.';
/** Where an issue is still raised or analysed, or has its record but no decision task yet. */
export const NO_TASK_YET = 'No decision task yet.';

// The lots.
export const lotsLine = (lots: number, units: number) =>
  `${plural(lots, 'lot holds', 'lots hold')} ${plural(units, 'unit', 'units')} reserved.`;
export const NO_LOTS = "No lot holds a quantity this workspace's releases reserved.";
export const contrastLine = (lots: number, units: number) =>
  `Contrast's own reservations on the product's lots: ${plural(lots, 'lot', 'lots')}, ${plural(units, 'unit', 'units')}.`;
/** Said while the product's figures are behind Contrast's own, as each lot is still being written. */
export const WRITING = 'Contrast writes each lot to the product in turn, within a minute of a release.';
export const PRACTICE =
  "Releases in a practice workspace reserve nothing in Supply Chain Orchestrator: only the warehouse's own workspace writes its lots.";
export const MIRROR_OFF =
  'This installation does not write reserved quantities to Supply Chain Orchestrator.';
export const showLots = (count: number) => `Show the ${plural(count, 'lot', 'lots')}`;
export const lotLine = (productId: string, reserved: number, quantity: number) =>
  `${productId} · ${n(reserved)} of ${n(quantity)} reserved`;
export const moreLots = (count: number) => `And ${plural(count, 'more lot', 'more lots')}.`;

// The lots received at the dock: what Contrast added to the product's inventory for this workspace's receipts.
export const receiptsLine = (lots: number, units: number) =>
  `${plural(lots, 'received lot holds', 'received lots hold')} ${plural(units, 'unit', 'units')}.`;
export const NO_RECEIPTS = "No lot of this workspace's receipts is in Supply Chain Orchestrator.";
export const RECEIPTS_PRACTICE =
  "Receipts in a practice workspace stay in Contrast: only the warehouse's own workspace adds lots to Supply Chain Orchestrator.";
export const RECEIPTS_OFF = 'This installation does not write receipts to Supply Chain Orchestrator.';
/** One received lot: its ingredient, its quantity, its expiry and what is reserved on it. */
export const receivedLot = (productId: string, quantity: number, expiry: string, reserved: number) =>
  `${productId} · ${plural(quantity, 'unit', 'units')} · expires ${expiry} · ${n(reserved)} reserved`;
export const IN_ITS_INVENTORY = 'In its inventory';
export const BEING_ADDED = 'Being added: Supply Chain Orchestrator does not hold this lot yet.';
export const BEING_REMOVED = 'Being removed: a reset took this receipt out of the plan.';
/** A lot whose write failed: tried again while the worker has attempts left. */
export const notAdded = (message: string, again: boolean) =>
  again ? `Not added yet: ${message}. Contrast tries again.` : `Not added: ${message}.`;
