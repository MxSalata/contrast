// The words of the run under the two-delivery table: the shown deliveries tried in Supply Chain Orchestrator's
// Scenario Analysis, its status as the product gives it, its figures beside Contrast's plan, and the run as the
// product holds it. The product tries, runs, stores and makes snapshots; the rule it runs is Contrast's.

export const LEAD = 'Would Supply Chain Orchestrator agree?';
/** Under the heading, before anything is pressed and after: what a run does, and what it leaves alone. */
export const WHAT_A_RUN_DOES =
  'Supply Chain Orchestrator makes a snapshot per delivery, receives the delivery in that snapshot and nowhere else, ' +
  'and runs the same rule there. Your stock is not touched.';
export const START_TWO = 'Try both deliveries in Supply Chain Orchestrator';
export const START_ONE = 'Try this delivery in Supply Chain Orchestrator';
export const RUN_MINE = 'Run it for my workspace';
/** The link under the two-delivery table that leads down to this panel: its heading's words, and for a screen reader
 * what pressing it leads to. */
export const JUMP = LEAD;
export const jumpName = (two: boolean) => `${LEAD} ${two ? START_TWO : START_ONE}, further down this view`;
export const RUN_AGAIN = 'Run it again';
export const STARTING = 'Asking Supply Chain Orchestrator to start the run';

/** The run waits in the product's queue; the product picks queued runs on its own schedule. A number and its unit
 * never part at the end of a line. */
export const queued = (s: number) =>
  `Queued in Supply Chain Orchestrator, ${s}\u00a0s. The product starts queued runs on its own schedule; this can take up to about 30\u00a0s.`;
/** What a screen reader is told once per change, without the seconds that count on in the line it can see. */
export const QUEUED = 'Queued in Supply Chain Orchestrator.';
export const RUNNING = 'Running in Supply Chain Orchestrator.';
export const running = (s: number) => `Running in Supply Chain Orchestrator, ${s}\u00a0s`;
export const complete = (s: number) => `Complete in Supply Chain Orchestrator after ${s}\u00a0s`;
/** The last read of the run did not answer in time: what is shown is the read before it. */
export const notAnswering = (time: string) =>
  `Supply Chain Orchestrator did not answer the last read; shown as read at ${time}.`;

// The table: one row per delivery as the two-delivery table names it, then Neither.
export const CAPTION = 'If received alone';
export const COL_CONTRAST = "Contrast's plan";
export const COL_RUN = "Supply Chain Orchestrator's run";
export const ROW_NEITHER = 'Neither';

/** One cell: "+104 ready, 9 short", "+56 ready, none short", or "no change". */
export const cell = (ready: number, short: number) =>
  ready === 0 && short === 0 ? 'no change' : `+${ready} ready, ${short === 0 ? 'none' : short} short`;
export const NOT_STORED = 'not stored';

// The sentence under the table, one per delivery, row name first.
/** The run and the plan changed the same orders, compared id by id. */
export const sameOrders = (ready: number, short: number) =>
  short === 0
    ? `Every changed order matches: the same ${ready} made ready.`
    : `Every changed order matches: the same ${ready} made ready and the same ${short} ready ${short === 1 ? 'order' : 'orders'} made short.`;
export const SAME_COUNTS = 'Same counts; the orders were not compared.';
/** The run and the plan differ: both cells, as the table shows them. */
export const differs = (run: string, plan: string) =>
  `The run differs: ${run} in the run, ${plan} in Contrast's plan.`;
export const firstDiffering = (orderId: string) => `First order that differs: ${orderId}.`;
export const DIFF_MISSING = 'The run stored no figure for this delivery.';
export const rowFailed = (reason: string) => `Not tried in the run: ${reason}`;
export const ROW_REASON: Record<string, string> = {
  no_option: 'the product left this delivery out of its report.',
  multi_part:
    'this delivery carries more than one ingredient, and the run is set to try deliveries of one ingredient.',
};
/** The delivery whose snapshot the run's recommendation names, and the order the rule compares in. */
export const recommended = (name: string) =>
  `Recommended by the run: ${name} (fewest ready orders made short, then most made ready).`;
/** The run recommends receiving neither delivery: the snapshot that received nothing. */
export const RECOMMENDED_NEITHER =
  'Recommended by the run: neither delivery (fewest ready orders made short, then most made ready).';
/** A complete run of other deliveries than the table now shows, such as one made before the table had its lead row. */
export const OTHER_DELIVERIES = 'This run tried other deliveries than the table above: run it again.';
/** Under a run's figures: whose each part is (what a run does is said once, under the heading). */
export const NOTE =
  "The rule is Contrast's allocation rule; the snapshots, the run, its stored figures and its recommendation are " +
  "the product's.";

// The product's run for the untouched snapshot, shown before a workspace runs its own.
export const baseShown = (time: string) =>
  `This is the product's run for the untouched snapshot, made at ${time}.`;
export const busy = (time: string) =>
  `The product is busy; here is its run for the untouched snapshot, made at ${time}.`;
export const BUSY_NONE = 'Supply Chain Orchestrator is busy; try again in a moment.';

// A run made before the workspace changed, and a run that did not complete.
export const STALE_PLAN = 'Made before your release or receipt: run it again.';
export const STALE_RESET = 'Made before your reset: run it again.';
export const FAILED_LEAD = 'The run did not complete in Supply Chain Orchestrator: ';
export const FAILED_REASON: Record<string, string> = {
  start_refused: 'the run could not be started.',
  product_failed: 'the product reported it as failed.',
  timeout: 'it took longer than the time allowed.',
  no_option: 'the product stored no option.',
  result_unreadable: 'its stored figures could not be read.',
  reset: 'the workspace was reset while it ran.',
  expired: 'the workspace expired while it ran.',
};
export const FAILED_TAIL = "The table above is Contrast's plan and stands.";
/** A run that did not complete, while the product still counts it as going (a reset during the run): no button yet. */
export const AGAIN_SOON = 'You can run it again in a moment.';
export const ACTIVE = 'A run for this workspace is still going; its result will show here.';

// The inspect panel: the run as the product holds it, read through Contrast.
export const INSPECT = 'Inspect the run';
export const INSPECT_CLOSE = 'Close';
export const inspectHeading = (time: string) =>
  `The run as Supply Chain Orchestrator holds it, read through Contrast at ${time}`;
export const F_TEMPLATE = 'Template';
export const F_RUN = 'Run';
export const F_STATUS = 'Status, as the product gives it';
export const F_TIMES = 'Requested, started, ended';
export const F_SNAPSHOT = 'Snapshot';
export const F_RECEIVED = 'Received in this snapshot, as the run noted it';
/** One lot the run received in its snapshot, with the expiry the run gave it. */
export const receivedLot = (qty: string, expiry: string) =>
  `${qty}, expiry ${expiry} (one day after the latest lot of it held)`;
export const NOTHING_RECEIVED = 'Nothing received';
export const F_MADE_READY = 'OrdersMadeReady, as stored';
export const F_MADE_SHORT = 'ReadyOrdersMadeShort, as stored';
export const F_RECOMMENDED = 'Recommended';
export const F_READY_IDS = 'Orders the run noted made ready';
export const F_SHORT_IDS = 'Ready orders the run noted made short';
export const NO_ORDER_IDS = 'The run noted no order ids; the counts alone are compared.';
export const WORKSPACE_ROWS = 'Your practice releases are read from your workspace.';
export const CALL_LOCAL = 'On a local start, read it yourself:';
/** The product's own call that reads the run record, on a local start. */
export const callLine = (uid: string) => `GET /api/SC/scsam/v1/scenarioanalysis/${uid}`;
