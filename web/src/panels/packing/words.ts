// The packing list's own words. Every figure in them is read from an answer: the release (GET /releases/{releaseId}),
// the workspace's rules and the audit record. The list types no number of its own.
import { count } from '@/api/format';

export const releaseFor = (day: string) => `Release for ${day}`;
export const releaseId = (id: string) => `Release ${id}`;

/** Who released, without a name: nobody signs in. The Release region says it in the same words. */
export { approvedLine } from '@/api/words';

/** The four figures over the list. */
export const TOTAL_LABELS = {
  orders: 'Orders',
  baskets: 'Baskets',
  units: 'Units to pick',
  snapshot: 'Snapshot (supplied data)',
} as const;
export const unitsFromLots = (units: number, lots: number) => `${count(units)} from ${count(lots)} lots`;

export const PARTS_HEADING = 'Totals for the release';
export const PART_COLUMNS = { part: 'Ingredient', units: 'Units', lots: 'Lots' } as const;
export const TOTAL = 'Total';

export const ORDERS_HEADING = 'By order, in queue order';
export const ORDER_COLUMNS = {
  queue: 'Queue',
  part: 'Ingredient',
  lot: 'Lot',
  qty: 'Qty',
  picked: 'Picked',
} as const;
export const baskets = (n: number) => (n === 1 ? '1 basket' : `${count(n)} baskets`);
/** Before an order's id in its heading: "order 6b5b39c2". */
export const ORDER_WORD = 'order';
export const basketLine = (quantity: number, name: string) => `${count(quantity)} × ${name}`;

// Off the printed page: where the packing stands, and what can be done about it.
export const PRINT = 'Print';
export const STATE_PENDING = 'Released; packing task pending';
/** The packing task as the state line names it; those words open the task in Contrast's workflow view. */
export const taskWords = (workflowTaskId: string) => `task ${workflowTaskId}`;
export const stateOpen = (workflowTaskId: string | null) =>
  workflowTaskId
    ? `Released; packing task open (${taskWords(workflowTaskId)})`
    : 'Released; packing task open';
/** Only where the installation keeps packing tasks in Contrast's own table. */
export const TABLE_ROUTE_NOTE = 'Packing list kept by Contrast.';
export const packingStarted = (time: string) => `Packing started ${time}`;
export const NO_CANCEL_AFTER_START =
  'Cancelling now needs a recorded correction, which Contrast does not offer';
export const START_PACKING = 'Mark packing started';
/** Beside "Mark packing started", before the press: what the press gives up. */
export const START_CANNOT_CANCEL = 'Once packing is marked started, the release cannot be cancelled.';
/** After the first press of "Mark packing started": the question it asks once, and its two answers. */
export const START_ASK = 'Mark packing started? After this, the release cannot be cancelled.';
export const START_YES = 'Yes, mark packing started';
export const START_NOT_YET = 'Not yet';
export const STARTING = 'Marking packing started';
export const START_UNCONFIRMED = 'The start was sent and is still being checked.';

// The cancel dialog.
export const CANCEL_TITLE = 'Cancel this release';
export const CANCEL_BODY = 'The stock is free again and the orders return to the board in their plan state.';
export const CANCEL_REASON = 'Reason (optional)';
export const reasonCount = (used: number, most: number) => `${count(used)} of ${count(most)} characters`;
export const KEEP_RELEASE = 'Keep the release';

// What the list's address shows when there is no list to pack from.
export const releaseNotHere = (id: string) => `Release ${id} is not in this workspace.`;
export const lateStartLine = (started: string, cancelled: string) =>
  `Packing was marked started at ${started}, after the release was cancelled at ${cancelled}. Check the shelf.`;
export const LOADING_LIST = 'Loading the packing list';
