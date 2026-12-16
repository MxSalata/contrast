// Every fixed sentence and label of the page, once, so each panel says the same thing in the same words.
import { count, minutesSeconds, quantityWithUnit, shortPartName, unitsName } from './format';
import type {
  BlockerCause,
  DecisionIssueState,
  LostPart,
  NextAction,
  OptionId,
  OrderState,
  PackingState,
  ProposalReason,
} from './types';

export const APP_NAME = 'Contrast';
export const COMPANY = 'CrunchCo';
export const LOADING = 'Loading the plan';
export const TRY_AGAIN = 'Try again';
/** Shown when nothing answers, or an answer is not the application's own (a gateway's page, an empty error). */
export const NO_ANSWER =
  'Contrast is not answering yet. If it has just been started, give it a minute and try again.';
/** While the application is starting (it answers "not ready"): the page keeps asking and draws the board by itself. */
export const STARTING = 'Contrast is starting. The board appears here by itself once it is ready.';
/** The same form after the reader's own reset, while the new workspace's plan is read. */
export const READING_NEW_PLAN =
  'Contrast is reading the new plan. The board appears here by itself once it is ready.';
/** A part's first read that has had no answer for a minute: the page keeps asking, and Try again asks at once. */
export const STILL_WAITING = 'Still waiting for Contrast to answer. The page keeps asking by itself.';
/** Under the header while reads the page shows fail at the network or at a gateway: the page keeps what it last read. */
export const CANNOT_REACH =
  'This page cannot reach Contrast just now. It shows what it last read and keeps trying.';
/** The same line once Contrast answers again, until the reads of what is on screen have answered. */
export const UPDATING = 'Updating.';
export const TAKE_THE_TOUR = 'Take the tour';
/** The page in place of everything once the demo workspace has expired, and its one way on. */
export const EXPIRED_NOTICE =
  'This demo workspace has expired after 24 hours without use. Nothing you did is kept.';
/** In place of the notice when the browser did not keep the cookie of the visit it had just been given. */
export const COOKIE_NOT_KEPT =
  "This browser did not keep the demo's cookie, so your demo workspace cannot be found. Allow cookies for this site, then reload the page.";
export const START_AGAIN = 'Start again';
/** The reset button while a reset is in flight. */
export const RESETTING = 'Resetting';
export const HOW_CALCULATED = 'How this was calculated';
export const PACKING_LIST = 'Packing list';
export const CANCEL_RELEASE = 'Cancel release';
/** A cancelled release's line, in the Release region, on the banner and on its packing list's address. */
export const cancelledLine = (time: string) => `Cancelled ${time}. The stock is free again.`;
export const SCROLL_SIDEWAYS = 'Scroll sideways for every column.';

/** The limits of what the page claims, shown on one line under the header. */
export const LIMITS = [
  'Friday snapshot, no weekend events.',
  'Ready is not a capacity or delivery promise.',
  'Expected shipments are not stock.',
] as const;
export const LIMITS_LINE = LIMITS.join(' · ');

// Region headings
export const SHORTAGES = 'Shortages';
export const ORDERS = 'Orders';
export const RELEASE = 'Release';
export const EVIDENCE_ISSUE = 'Evidence · issue';

// The shortage list
export const SEE_THE_SHORTAGE = 'See the shortage';
export const NO_SHORTAGE = 'No shortage in this plan.';
export const DECISION_NEEDED = 'Decision needed.';
export const STILL_SHORT = 'Still short.';
// The board
export const STATE_WORDS: Record<OrderState, string> = {
  ready: 'Ready',
  short: 'Short',
  no_lasting_stock: 'Stock expires too soon',
  released: 'Released',
};
export const STATE_IN_SENTENCE: Record<OrderState, string> = {
  ready: 'ready',
  short: 'short',
  no_lasting_stock: 'stock expires too soon',
  released: 'released',
};
export const CAUSE_WORDS: Record<BlockerCause, string> = {
  taken_by_earlier_orders: 'taken by earlier orders',
  no_free_stock: 'no free stock',
  shelf_life: 'stock expires too soon',
};
export const READY_DEFINITION = 'at its turn, every ingredient is on the shelf in lots that may still ship.';
type PriorityRule = 'committed_placed_id' | 'requested_placed_id';
/**
 * The queue's order under the workspace's priority rule: by committed ship date, unless the start set the requested
 * ship date instead.
 */
export const queueDefinition = (rule: PriorityRule = 'committed_placed_id') =>
  `${rule === 'requested_placed_id' ? 'requested' : 'committed'} ship date first, then date placed.`;
export const BOARD_TABS_LABEL = 'Board tabs';
export const TAB_WORDS = {
  due_now: 'Due now',
  next_7_days: 'Next 7 days',
  later: 'Later',
  released: 'Released',
} as const;
export const COLUMNS = [
  'Select',
  'Queue',
  'Store',
  'Baskets',
  'Committed ship date',
  'State',
  'Blocking ingredient',
  'Next action',
] as const;
export const NONE = 'None';
export const SHOW_MORE_ORDERS = 'Show more orders';
export const NO_ORDERS_IN_TAB = 'No order is in this tab.';
export const LOADING_BOARD = 'Loading the board';
export const WHY_NOT = 'Why not?';
/** The right column's sentence: how to open the answer to "Why not?". */
export const EVIDENCE_NONE_SELECTED =
  "Press Why not? on an order that is not ready, or a store's name, to see why it can or cannot be packed today.";
export const START_HERE = 'Start here';
/** The title of "Start here": why it marks this order. */
export const START_HERE_TITLE = 'The order the tour follows';
/**
 * The title of every time a person's own action carries (a decision, a release, packing started, a receipt, a reset):
 * the plan is for the snapshot's day, while the actions happen now.
 */
export const ACTION_TIME_TITLE =
  "The real time in the warehouse's time zone; the plan is for the snapshot's day.";
/** On a row whose committed ship date is before the planning date. */
export const OVERDUE = 'Overdue';
/** Under a link to the product's worklist, issue or production: the account its sign-in page asks for. */
export const SIGN_IN_AS_ADMINISTRATOR =
  "Opens the product's sign-in page: sign in as SuperUser with your installation's administrator password (the install guide says where it is).";
/** Under a link to the product's dashboard, where the workspace's answer gives no sign-in for it. */
export const SIGN_IN_AS_VIEWER =
  "Opens the product's sign-in page: sign in as contrast_viewer (the install guide says where its password is).";
/** Under the dashboard's link on a local install whose answer gives the dashboard's read-only sign-in. */
export const signInAsViewerWith = (userName: string) =>
  `The dashboard asks you to sign in: user ${userName}, with this password.`;
/**
 * Beside the dashboard's link under the figures, where the contest tasks already give the user and the password: the
 * password is shown once, there.
 */
export const SIGN_IN_UNDER_TASKS = 'Opens a sign-in page: its user and password are under Contest tasks.';
/** The password before Show, and its name for a screen reader. */
export const PASSWORD_DOTS = '\u2022'.repeat(12);
export const PASSWORD_HIDDEN = 'Password, hidden';
export const SHOW = 'Show';
export const HIDE = 'Hide';
export const SHOW_PASSWORD = 'Show the password';
export const HIDE_PASSWORD = 'Hide the password';
export const COPY = 'Copy';
export const COPY_PASSWORD = 'Copy the password';
export const COPIED = 'Copied.';
export const COPY_BY_HAND = 'This browser does not allow copying here: select the password and copy it.';
/** The State cell's name where it holds "Why not?": the state, and that the order is overdue where it is. */
export const stateCellLabel = (state: OrderState, overdue: boolean) =>
  overdue ? `${STATE_WORDS[state]}, ${OVERDUE.toLowerCase()}` : STATE_WORDS[state];
/** The overdue word's title text: "6 days past its committed ship date". */
export const overdueTitle = (days: number) =>
  `${count(days)} ${days === 1 ? 'day' : 'days'} past its committed ship date`;
export const SHOW_THEM = 'Show them';
export const foldLine = (n: number) => `${count(n)} ready orders`;
/** The fold of the Released tab, after its first rows: "84 more released orders, 106 baskets". */
export const releasedFoldLine = (n: number, baskets: number) =>
  `${count(n)} more released orders, ${count(baskets)} baskets`;
/**
 * The line under the row where a short part's usable units run out, and what it means for the rows under it: "Candy
 * canes run out at position 89: the 70 usable packs are taken. Later orders that need them are short." The units are
 * packs where the part's name gives a count, else the last word of its short name.
 */
export function runOutLine(partName: string, position: number, usableUnits: number | null): string {
  const head = `${shortPartName(partName, true)} run out at position ${position}`;
  const after = 'Later orders that need them are short.';
  if (usableUnits === null) return `${head}. ${after}`;
  return `${head}: the ${count(usableUnits)} usable ${unitsName(partName)} are taken. ${after}`;
}
/** "Plan pl-1-1, calculated 16:09 EST": the time with its zone's short name. */
export const planLine = (planId: string, time: string, zone: string) =>
  `Plan ${planId}, calculated ${time} ${zone}`;
/**
 * The Orders region's first line, about today: "Due now: 94 of 97 orders ready to pack, 3 short." The orders whose stock
 * expires too soon are counted only when there are any. After a release it leads with the released orders, out of
 * all the orders due now: "Due now: 94 of 97 orders released, 3 short."; `open` is then the orders not released.
 */
export function dueNowLine(s: {
  ready: number;
  open: number;
  short: number;
  noLastingStock: number;
  released?: number;
}): string {
  const lasting = s.noLastingStock > 0 ? `, ${count(s.noLastingStock)} whose stock expires too soon` : '';
  const released = s.released ?? 0;
  const short = s.short === 0 ? 'none short' : `${count(s.short)} short`;
  if (released === 0)
    return `Due now: ${count(s.ready)} of ${count(s.open)} orders ready to pack, ${short}${lasting}.`;
  // Once today's orders are released the line counts them first, out of every order due now; a part that is zero is
  // left out, except the short ones.
  const ready = s.ready > 0 ? `, ${count(s.ready)} ready to release` : '';
  return `Due now: ${count(released)} of ${count(s.open + released)} orders released${ready}, ${short}${lasting}.`;
}
/**
 * The headline once nothing due now is blocked while shortages stay open for later dates: the same count of today's
 * orders, then, calmly, what is left for later, both from the answers. "Due now: 94 of 97 orders released, 3 ready to
 * release, none blocked." and "1 shortage is for later dates."; once every order due now is released and a later
 * shortage waits for a decision, "Due now: 97 of 97 orders released." and "Today's release is done; 1 decision for
 * later dates stays open.". Null where an order due now is blocked, or no shortage is open: the plain line stands.
 */
export function dueNowCalmLine(s: {
  ready: number;
  open: number;
  short: number;
  noLastingStock: number;
  released: number;
  /** The open shortages, none of which blocks an order due now. */
  laterShortages: number;
  /** Of those, the ones that wait for a decision. */
  laterDecisions: number;
}): { head: string; tail: string } | null {
  const due = s.open + s.released;
  if (s.short > 0 || s.noLastingStock > 0 || s.laterShortages === 0 || due === 0) return null;
  if (s.open === 0 && s.laterDecisions > 0)
    return {
      head: `Due now: ${count(s.released)} of ${count(due)} orders released.`,
      tail:
        s.laterDecisions === 1
          ? "Today's release is done; 1 decision for later dates stays open."
          : `Today's release is done; ${count(s.laterDecisions)} decisions for later dates stay open.`,
    };
  const today =
    s.released === 0
      ? `${count(s.ready)} of ${count(due)} orders ready to pack`
      : `${count(s.released)} of ${count(due)} orders released${s.ready > 0 ? `, ${count(s.ready)} ready to release` : ''}`;
  return {
    head: `Due now: ${today}, none blocked.`,
    tail:
      s.laterShortages === 1
        ? '1 shortage is for later dates.'
        : `${count(s.laterShortages)} shortages are for later dates.`,
  };
}
/** A short row whose part has no shortage open, so there is nothing to open from its Next action cell. */
export const NO_SHORTAGE_OPEN = 'No shortage open for this part';
/** Shown in place of the board when the data breaks a rule the plan needs (a 422 data error). */
export const DATA_ERROR =
  'No plan could be calculated, because the data breaks a rule the plan needs: correct the rows named below, ' +
  'load the data again, then press Try again.';
/** Beside the board's data error, in the shortage list and the evidence panel: they show no figure of an earlier plan. */
export const NO_PLAN_SEE_BOARD =
  'No plan could be calculated, so nothing is shown here. The Orders list names the rows to correct.';
export const dataErrorItem = (e: {
  code: string;
  table: string;
  id: string | null;
  field: string | null;
  value: string | null;
}) =>
  `${e.table}${e.id ? ` ${e.id}` : ''}${e.field ? `, ${e.field}` : ''}: ` +
  `${e.value === null ? 'missing' : `"${e.value}"`} (${e.code.replace(/_/g, ' ')})`;

/** The three cards above the tabs, one per due group as the tabs split the open orders. */
export const DUE_CARD_TITLES = {
  due_now: 'Due today or overdue',
  next_7_days: 'Next 7 days',
  later: 'Later',
} as const;
export const dueRange = {
  upTo: (day: string) => `to ${day}`,
  between: (from: string, to: string) => `${from} to ${to}`,
  onwards: (day: string) => `${day} onwards`,
};
/** A due box's figure: the orders ready out of those still open to release, or that none is left. */
export const CARD_NONE_LEFT = 'No orders left';
export const cardReadyOf = (ready: number, open: number) => `${count(ready)} of ${count(open)}`;
export const CARD_READY = 'ready';
export const cardReady = (ready: number, open: number) =>
  open === 0 ? CARD_NONE_LEFT : `${cardReadyOf(ready, open)} ${CARD_READY}`;
export const cardBaskets = (n: number) => `${count(n)} ${n === 1 ? 'basket' : 'baskets'}`;
/** A due box's caption: each other state its orders are in, by count. Ready is the figure above it. */
export const cardStates = {
  short: (o: number) => `${count(o)} short`,
  no_lasting_stock: (o: number) => `${count(o)} whose stock expires too soon`,
  released: (o: number) => `${count(o)} released`,
} as const;
/**
 * A due box once some of its orders are released leads with them, "94 released", and its caption says what is still
 * open: "3 still short · 4 baskets", "3 ready · 4 baskets", or that none is left.
 */
export const CARD_RELEASED = 'released';
export const cardOpenStates = {
  ready: (o: number) => `${count(o)} ready`,
  short: (o: number) => `${count(o)} still short`,
  no_lasting_stock: (o: number) => `${count(o)} whose stock expires too soon`,
} as const;

export function summaryLine(s: {
  openOrders: number;
  ready: number;
  short: number;
  noLastingStock: number;
  released: number;
}): string {
  return (
    `${count(s.openOrders)} open orders: ${count(s.ready)} ready, ${count(s.short)} short, ` +
    `${count(s.noLastingStock)} whose stock expires too soon, ${count(s.released)} released.`
  );
}

export const selectLabel = (position: number, customerName: string) =>
  `Select queue ${position}, ${customerName}`;

export function nextActionWords(
  action: NextAction,
  extra: {
    lastingTo?: string;
    lastDay?: LastDay;
    packingTask?: string | null;
    packingStarted?: string | null;
  } = {},
): string {
  switch (action) {
    case 'release_today':
      return 'Release today';
    case 'ready_not_due':
      return 'Waits for its ship date';
    case 'decide_shortage':
    case 'action_outstanding':
      return SEE_THE_SHORTAGE;
    case 'wait_for_lasting_stock':
      return extra.lastingTo
        ? `Needs stock lasting ${extra.lastDay === 'too_soon' ? 'past' : 'to'} ${extra.lastingTo}`
        : 'Needs stock lasting longer';
    case 'packing_pending':
      return 'Released; packing task pending';
    case 'packing_open':
      return extra.packingTask
        ? `Released; packing task open (task ${extra.packingTask})`
        : 'Released; packing task open';
    case 'packing_started':
      return extra.packingStarted ? `Packing started ${extra.packingStarted}` : 'Packing started';
  }
}

// The release controls
/** With orders ticked, the button that reviews only them, and today's button, which then names all of today's. */
export const previewSelected = (n: number) =>
  n === 1 ? 'Review only the ticked order (1)' : `Review only the ticked orders (${count(n)})`;
export const reviewToday = (n: number) => `Review today's release (${count(n)} orders)`;
export const reviewAllToday = (n: number) => `Review all of today's release (${count(n)} orders)`;
/** The button before the board has answered: off, and with no count until there is one. */
export const REVIEW_TODAY = "Review today's release";
export const TODAYS_RELEASE_APPROVED = "Today's orders are released";
export const RELEASE_REVIEW = 'Release review';
/** The review's totals before the release: what the release would take, and that its units are not reserved yet. */
export const previewTotals = (t: { orders: number; baskets: number; units: number; lots: number }) =>
  `${count(t.orders)} ${t.orders === 1 ? 'order' : 'orders'}, ${count(t.baskets)} ${t.baskets === 1 ? 'basket' : 'baskets'}; ` +
  `${count(t.units)} units will be reserved from ${count(t.lots)} ${t.lots === 1 ? 'lot' : 'lots'}`;
export const LEFT_OUT = 'Left out:';
export const expiresChip = (secondsLeft: number) =>
  `${minutesSeconds(secondsLeft)} left, then review again; nothing is lost`;
export const previewHolds = (minutes: number) =>
  `The preview holds for ${minutes} minutes; after that, review again.`;
export const NO_POSTING = 'The release does not post production or shipment.';
export const WHOLE_ORDERS = 'Contrast releases whole orders only.';
export const NO_PACKING_RECORD = 'Packing completion and stock use are not recorded.';
/** The review's one button that changes anything, with the count of the orders it releases. */
export const releaseThese = (orders: number) =>
  orders === 1 ? 'Release this order' : `Release these ${count(orders)} orders`;
export const DISCARD = 'Discard this preview';
export const EXPIRED = 'This preview has expired; review again.';
export const NO_RELEASE_YET = 'No release yet. To release only some orders, tick them first.';
/** The same line once orders are ticked: only they go into the preview. */
export const tickedPreviewLine = (n: number) =>
  n === 1
    ? 'Only the 1 ticked order is in this preview. Nothing is released yet.'
    : `Only the ${count(n)} ticked orders are in this preview. Nothing is released yet.`;
/** A figure with its noun, in the singular for one: "1 order", "94 orders". */
const counted = (n: number, noun: string) => `${count(n)} ${noun}${n === 1 ? '' : 's'}`;
export function releaseLine(r: {
  releaseId: string;
  totals: { orders: number; baskets: number; units: number; lots: number };
}): string {
  const t = r.totals;
  return `Release ${r.releaseId}: ${releasedTotals(t)}`;
}
/**
 * The Release region's line for one release: its figures and what it reserved, without its id, which the Released
 * tab's banner and the packing list carry. "94 orders released, 116 baskets; 813 units reserved from 23 lots."
 */
export function releasedTotals(t: { orders: number; baskets: number; units: number; lots: number }): string {
  return `${counted(t.orders, 'order')} released, ${counted(t.baskets, 'basket')}; ${counted(t.units, 'unit')} reserved from ${counted(t.lots, 'lot')}.`;
}
/** A cancelled release's figures: its reservations are given back, so the line does not say they are held. */
export function cancelledTotals(t: { orders: number; baskets: number; units: number; lots: number }): string {
  return `${counted(t.orders, 'order')} released, ${counted(t.baskets, 'basket')}, ${counted(t.units, 'unit')} from ${counted(t.lots, 'lot')}.`;
}
/** Who released, without a name: nobody signs in. */
export function approvedLine(actor: string, time: string): string {
  return actor === 'visitor'
    ? `Released ${time} in this demo workspace`
    : `Released ${time} on this installation`;
}
export const packingLine = (taskId: string, state: string) => `Packing task ${taskId} ${state}.`;
/** The banner's packing task while Contrast is handing it to the product, and once the product holds it. */
export const CREATING_PACKING_TASK = 'Creating the packing task in Supply Chain Orchestrator.';
/** A packing task whose hand-off to the product failed for good, wherever the release's packing is said. */
export const PACKING_NOT_SENT = 'Packing task not sent: Supply Chain Orchestrator did not accept it.';
/** Beside that sentence: sends the packing task again. */
export const SEND_AGAIN = 'Send again';
/** A packing task as the banner names it; those words open the task in Contrast's workflow view. */
export const packingTaskWords = (taskId: string) => `Packing task ${taskId}`;
export const packingTaskIn = (taskId: string) => `${packingTaskWords(taskId)} is open in`;
export const PRODUCT_WORKLIST = "Supply Chain Orchestrator's worklist";
/** After the worklist, the role that holds the packing task where the product gives it: ", for ContrastPacking". */
export const forRole = (role: string) => `, for ${role}`;
/** Said to a screen reader after a link that opens in a new tab. */
export const OPENS_NEW_TAB = ' (opens a new tab)';
/**
 * Where a release's packing stands, in the Next action words of a released row: "Packing task pending.", "Packing task
 * open (task 12).", "Packing started 14:05.", or that the task was not sent. The time is given only once the packing
 * task was taken.
 */
export function releasePacking(p: {
  state: PackingState;
  workflowTaskId: string | null;
  startedAt: string | null;
}): string | null {
  if (p.state === 'failed') return PACKING_NOT_SENT;
  if (p.startedAt) return `Packing started ${p.startedAt}.`;
  if (p.state === 'open' || p.state === 'started')
    return p.workflowTaskId ? `Packing task open (task ${p.workflowTaskId}).` : 'Packing task open.';
  if (p.state === 'pending') return 'Packing task pending.';
  return null;
}

// The header: the rules the plan was calculated under, as the workspace states them.
export const RULES_IN_FORCE = 'Rules in force';
export const snapshotLabel = (day: string) => `Snapshot: ${day} (supplied data)`;
export const PRIORITY_WORDS = {
  committed_placed_id: 'committed ship date, then date placed',
  requested_placed_id: 'requested ship date, then date placed',
} as const;
export const priorityLabel = (rule: keyof typeof PRIORITY_WORDS) => `Priority: ${PRIORITY_WORDS[rule]}`;
/** The workspace's reading of the shelf life's last day: whether a lot that expires on that day may still ship. */
export type LastDay = 'counts' | 'too_soon';
export const shelfLifeLabel = (days: number, lastDay: LastDay = 'counts') =>
  `Shelf life: ${count(days)} days, last day ${lastDay === 'too_soon' ? 'does not count' : 'counts'}`;
export const RULES_MODE = 'Rules mode';
export const engineLabel = (version: string) => `Engine ${version}`;

// The shortage view
export const BACK_TO_BOARD = 'Back to the board';
export const shortHeading = (partName: string) => `${shortPartName(partName, true)}: short`;
export const analysingInProduct = (uid: string | null) =>
  uid ? `Analysing in Supply Chain Orchestrator (issue ${uid})` : 'Analysing in Supply Chain Orchestrator';
/** While the product raises the shortage's decision issue, in the words of the shortage list's tail. */
export const RAISING_IN_PRODUCT = 'Supply Chain Orchestrator is raising the issue.';
export const FIGURES = 'The shortage in figures';
export const ORDERS_IT_BLOCKS = 'Orders it blocks';
export const blockedBy = (partName: string) => `Blocked by ${shortPartName(partName, false)}`;
export const DUE_ROWS = ['Today or overdue', 'Next 7 days', 'Later', 'All'] as const;
export const unitsShortLine = (units: number, partName: string) =>
  `${quantityWithUnit(units, partName)} short over all blocked orders.`;
/** Under the shortage's figures: why its count of orders can exceed the board's count of short orders. */
export const FIRST_REASON_ON_BOARD =
  'An order counted here may show another reason on the board: the board shows the first thing that stops it.';
export const inboundHeading = (partName: string) =>
  `Undelivered shipments with ${shortPartName(partName, false)}`;
export const EXPECTED_NOT_STOCK = 'Expected, not stock';
/** The column that gives each shipment's own effect, worked out as if it were the only one received. */
export const IF_RECEIVED_ALONE = 'If received alone';
export const inboundColumns = (planningShort: string) =>
  ['Supplier', 'Quantity', 'Promised', 'Expected', `Status on ${planningShort}`, IF_RECEIVED_ALONE] as const;
/**
 * One shipment's own effect in the table: "56 more ready, none become short", "104 more ready, 9 become short". The
 * cost is the ready orders that would become short, never "none short", which reads as if no order stayed short.
 */
export const receivedAloneCell = (ordersGained: number, ordersLost: number) =>
  `${ordersGained === 0 ? 'no' : count(ordersGained)} more ready, ` +
  (ordersLost === 0
    ? 'none become short'
    : `${count(ordersLost)} ${ordersLost === 1 ? 'becomes' : 'become'} short`);
export const INBOUND_STATUS = {
  pastCommitted: 'Past its promised date',
  pastEta: 'Past its expected date, not yet its promised date',
  dueToday: 'Due today',
  expectedToday: 'Expected today',
  notYetDue: 'Not yet due',
} as const;
/** Added to a shipment's status when the date it is expected is after the date its supplier promised. */
export const EXPECTED_AFTER_PROMISED = 'expected after its promised date';
export const withExpectedLater = (status: string) => `${status}, ${EXPECTED_AFTER_PROMISED}`;
/** How late a shipment past its promised date is on the planning date: "2 days late". */
export const daysLate = (days: number) => (days === 1 ? '1 day late' : `${count(days)} days late`);
export const RECEIPTS_NOT_RECORDED =
  "Only the quantities recorded as received here count as stock in this plan; Supply Chain Orchestrator's lots are unchanged.";
export const NO_INBOUND = 'No undelivered shipment carries this part.';
export const OPTIONS_HEADING = 'Options the rules produce';
export const OPTIONS_LIST = 'Options';
export const OPTION_LABELS: Record<OptionId, string> = {
  ask_dock: 'Ask the dock',
  chase_supplier: 'Chase the supplier',
  hold_review: 'Hold and review tomorrow',
};
/** A released row's packing task, as the row shows it beside the Released chip. */
export const taskShort = (task: string | number) => `Task ${task}`;
export const RULES_PICK = 'Recommended by the rules';
export const RULES_PICK_COMING = 'Recommended by the rules (proposal coming)';
export const NOT_OPEN = 'Not open for this decision.';
export const supplierRecordLine = (r: {
  committed: { numerator: number; denominator: number; text: string };
  requested: { numerator: number; denominator: number; text: string };
}) =>
  `Their record: ${count(r.committed.numerator)} of ${count(r.committed.denominator)} on time by the date promised ` +
  `(${r.committed.text}), ${count(r.requested.numerator)} of ${count(r.requested.denominator)} by the date we asked ` +
  `(${r.requested.text}).`;
export const PROPOSAL = 'Proposal';
export const ANALYSING = 'Analysing';
export const REASON_WORDS: Record<ProposalReason, string> = {
  no_key: 'no key is set',
  switched_off: 'switched off',
  budget_spent: "the day's AI budget is spent",
  timeout: 'the model did not answer in time',
  provider_error: "the model's provider answered with an error",
  output_refused: "the model's answer was refused",
  model_not_priced: "the model's price is not listed, so it was not asked",
};
export const rankLine = (letters: string[]) => `Rank: ${letters.join(', then ')}.`;
export const effectHeading = (partName: string) => `If the ${shortPartName(partName, false)} are received`;
export const CONDITIONAL = 'Conditional: after a verified receipt with an expiry date';
/**
 * The cost of an effect, named: "10 others short of gingerbread cookies". Two ingredients are both named, more read
 * "of <the first> and <n> other ingredients" with the list under the sentence, and with no list from the answer the
 * ingredient is left out: "10 others short". The count is of orders, each counted once.
 */
export function othersShort(ordersLost: number, lostByPart: LostPart[] | null | undefined): string {
  const lost = `${count(ordersLost)} ${ordersLost === 1 ? 'other' : 'others'} short`;
  return ordersLost === 0 ? lost : `${lost}${shortOf(lostByPart)}`;
}
/** " of gingerbread cookies", " of A and B", " of A and 2 other ingredients"; nothing when the answer names none. */
export function shortOf(lostByPart: LostPart[] | null | undefined): string {
  if (!lostByPart || lostByPart.length === 0) return '';
  const names = lostByPart.map((p) => (p.partName ? shortPartName(p.partName, false) : p.partId));
  if (names.length === 1) return ` of ${names[0]}`;
  if (names.length === 2) return ` of ${names[0]} and ${names[1]}`;
  return ` of ${names[0]} and ${count(names.length - 1)} other ingredients`;
}
/**
 * The first line of the shortage view's block: the shipment it weighs, "Shipment from Cocoa Ridge Chocolatiers: 440
 * candy canes, promised Wed 9 Dec, 2 days late." The status is how late it is, or its status on the planning date.
 */
export const fixShipmentLine = (s: {
  supplierName: string;
  what: string;
  promised: string;
  status: string;
}) => `Shipment from ${s.supplierName}: ${s.what}, promised ${s.promised}, ${s.status}.`;
/**
 * An ingredient as stock in a sentence: its short name without the word for the pieces it is counted in, where it has
 * more than one word ("gingerbread" for "Gingerbread Cookies (10 ct)").
 */
export function stockName(partName: string): string {
  const words = shortPartName(partName, false).split(' ');
  return words.length > 1 ? words.slice(0, -1).join(' ') : words[0];
}
/**
 * The block's second line, the shipment's effect, gain and cost together, with why the cost falls where it does:
 * "If it is received: 104 more orders become ready, and 9 that are ready now become short of gingerbread cookies,
 * because the gingerbread that keeps long enough for them is now used up by orders ahead of them in the queue. Net:
 * 95 more orders ready, 210 baskets." The orders ahead are not all newly ready, so the sentence never says the newly
 * ready ones take it. A cost of none is left out with its reason.
 */
export function fixEffectLine(e: FixEffect): string {
  const p = fixEffectParts(e);
  return `${p.before}${p.count ?? ''}${p.after}`;
}
type FixEffect = {
  ordersGained: number;
  ordersLost: number;
  netOrders: number;
  netBaskets: number;
  lostByPart?: LostPart[] | null;
};
/**
 * The same line in three parts, so the words that count the orders it costs ("10 that are ready now") can open the
 * list of those orders: the words before them, those words (null when it costs none), and the words after them.
 */
export function fixEffectParts(e: FixEffect): { before: string; count: string | null; after: string } {
  const gain =
    e.ordersGained === 1 ? '1 more order becomes ready' : `${count(e.ordersGained)} more orders become ready`;
  const named = e.lostByPart ?? [];
  // What is used up: the one ingredient named, or the stock where several or none are named.
  const stock = named.length === 1 && named[0].partName ? `the ${stockName(named[0].partName)}` : 'the stock';
  const them = e.ordersLost === 1 ? 'it' : 'them';
  const why = `, because ${stock} that keeps long enough for ${them} is now used up by orders ahead of ${them} in the queue`;
  const head = `If it is received: ${gain}`;
  const net = `. Net: ${netReady(e.netOrders)}, ${count(e.netBaskets)} baskets.`;
  if (e.ordersLost === 0) return { before: `${head}${net}`, count: null, after: '' };
  const one = e.ordersLost === 1;
  return {
    before: `${head}, and `,
    count: one ? '1 that is ready now' : `${count(e.ordersLost)} that are ready now`,
    after: ` ${one ? 'becomes' : 'become'} short${shortOf(e.lostByPart)}${why}${net}`,
  };
}
/**
 * Over the list the effect's count opens: "Ready now; short of gingerbread cookies if this shipment is received".
 */
export const lostListHeading = (lostByPart: LostPart[] | null | undefined) =>
  `Ready now; short${shortOf(lostByPart)} if this shipment is received`;
/** Beside each order of a list: it opens that order on the board with its "Why not?". */
export const SHOW_ON_BOARD = 'Show on the board';
/** Its name for a reader, with the queue position: one store may have several orders in a list. */
export const showOnBoardName = (customerName: string, position: number) =>
  `${SHOW_ON_BOARD}: ${customerName}, position ${count(position)}`;
/** One order of a list: "Evergreen Grocers · position 255 · ships Fri 25 Dec · 1 basket". */
export const orderListRow = (
  o: { customerName: string; position: number; remainingBaskets: number },
  ships: string,
) =>
  `${o.customerName} · position ${count(o.position)} · ships ${ships} · ${count(o.remainingBaskets)} ${o.remainingBaskets === 1 ? 'basket' : 'baskets'}`;
/** The end of a list cut at its limit: "and 63 more", with ", all due later" when none of the rest is due now. */
export const andMoreOrders = (n: number, allDueLater: boolean) =>
  `and ${count(n)} more${allDueLater ? ', all due later' : ''}`;
/** "95 more orders ready", "1 more order ready", "no more orders ready", "3 fewer orders ready". */
export function netReady(n: number): string {
  if (n === 0) return 'no more orders ready';
  const more = n > 0 ? 'more' : 'fewer';
  const k = Math.abs(n);
  return `${count(k)} ${more} ${k === 1 ? 'order' : 'orders'} ready`;
}
/** Under the block's effect, in small type: the condition the effect holds under. */
export const FIX_CONDITION = 'after a verified receipt with an expiry date';
/** The block's effect line for a shipment whose effect was not calculated. */
export const FIX_NOT_CALCULATED = 'If it is received: not calculated.';
/** One line of the list under a cost that names more than two ingredients: the ingredient and its orders. */
export const lostPartLine = (p: LostPart) =>
  `${p.partName ? shortPartName(p.partName, true) : p.partId}: ${count(p.orders)} ${p.orders === 1 ? 'order' : 'orders'}`;
/**
 * The lower box's effect line, under the chip that names its condition, so the sentence does not say the condition again.
 */
export const effectLine = (e: {
  ordersGained: number;
  ordersLost: number;
  netOrders: number;
  netBaskets: number;
  lostByPart?: LostPart[] | null;
}) =>
  `${count(e.ordersGained)} more orders ready, ${othersShort(e.ordersLost, e.lostByPart)}, net ${count(e.netOrders)} orders, ` +
  `${count(e.netBaskets)} baskets.`;
/**
 * The baskets the rules' pick's shipment would gain and cost, under the effect line of the box about it: "Baskets: 240
 * gained, 16 lost." The shipment itself is named by the block's first line and option A just above, so it is not named
 * again here.
 */
export const basketsLine = (r: { basketsGained: number; basketsLost: number }) =>
  `Baskets: ${count(r.basketsGained)} gained, ${count(r.basketsLost)} lost.`;
export const DECIDE = 'Decide';
export const RELEASES_ONLY_FROM_REVIEW = 'Orders are released only from the release review.';
/**
 * In place of the state before the reader's own receipt or release, until the state after it has been read: the plan
 * is being made again, and nothing of the old one is shown as current.
 */
export const PLANNING_AGAIN = 'Planning again.';
/**
 * In place of the held form once the read it waits for has failed or had no answer in time: what is held is not shown,
 * and "Read again" beside it asks once more.
 */
export const HELD_UNREAD = 'This could not be read again; Read again asks once more.';
export const READ_AGAIN = 'Read again';
/**
 * After the reader's own action whose answer was lost on its way (the request went out, nothing came back): first that
 * the page reads again whether it was done, then what it found, in one sentence each, with the action offered again
 * where it was not done.
 */
export interface LostWords {
  /** None where the page shows the action done in its own place (the dialog closes, the state moves on). */
  done?: string;
  notDone: string;
}
export const LOST_READING = 'No answer came, so the page is reading again whether it was done.';
export const LOST_DECIDE: LostWords = {
  done: 'No answer came, but your decision is recorded.',
  notDone: 'No answer came and your decision was not recorded: decide again here.',
};
// After a lost "Try again" or "Send again", a read that still finds the decision failed, or the task not sent, cannot
// tell a request that never arrived from one that was tried and failed again: the sentence says only what was read.
export const LOST_RETRY: LostWords = {
  notDone: 'No answer came and the decision still reads failed: press Try again once more.',
};
export const LOST_APPROVE: LostWords = {
  done: 'No answer came, but the orders are released.',
  notDone: "No answer came and nothing was reserved: Review today's release offers it again.",
};
export const LOST_CANCEL: LostWords = {
  notDone: 'No answer came and the release was not cancelled: you can cancel it again.',
};
// A start whose answer was lost may still be queued in Supply Chain Orchestrator after the reads that wait for it: the
// sentence says what was read, names the button drawn beside it and what the list shows once the start is done.
export const LOST_START: LostWords = {
  notDone:
    'No answer came and packing is not marked started yet: Try again sends the same start, never a second one, and this list says Packing started once it is.',
};
// The same on the workflow task page, which offers its own Mark packing started rather than Try again, and once the
// start is done says the task answered Started.
export const LOST_START_TASK: LostWords = {
  notDone:
    'No answer came and packing is not marked started yet: Mark packing started sends the start again, and this page says the task answered Started once it is.',
};
export const LOST_SEND: LostWords = {
  notDone: 'No answer came and the packing task still reads as not sent: press Send again once more.',
};
export const LOST_REFRESH: LostWords = {
  done: 'No answer came; the plan shown is the plan as read now.',
  notDone: 'No answer came; the plan shown is the plan as read now.',
};
export const LOST_RESET: LostWords = {
  notDone: 'No answer came and the workspace was not reset: you can reset it again.',
};
export const LOST_RECEIPT: LostWords = {
  notDone: 'No answer came and the receipt was not recorded: Record receipt sends it again.',
};
/** Over the shortage view when a read of it in the background failed: what is shown is what it said last. */
export const SHORTAGE_NOT_READ_AGAIN =
  'This shortage could not be read again, so this is what it said last; Try again reads it once more.';
/** What shows a release's packing task says from the press of "Mark packing started" until it is read again. */
export const MARKING_PACKING_STARTED = 'Marking packing started.';
/** The same, from the press of "Send again". */
export const SENDING_PACKING_AGAIN = 'Sending the packing task again.';
export const RECORDING_CHOICE =
  'Saving your decision in Supply Chain Orchestrator. This can take up to a minute.';
/** The same line once it has stood for its minute: what is still true, and what the reader may do. */
export const RECORDING_CHOICE_LONG =
  'Still saving your decision in Supply Chain Orchestrator. Your choice stays marked and nothing is lost: you can wait here or press Back to the board.';
/**
 * The product's issue id as the page shows it in a sentence: its prefix and the first eight characters after it
 * ("CONTRAST-D-A033EBA5…"); the whole id goes in the title text.
 */
export function shortIssueId(uid: string): string {
  const cut = uid.lastIndexOf('-') + 1;
  const rest = uid.slice(cut);
  return rest.length > 8 ? `${uid.slice(0, cut)}${rest.slice(0, 8)}…` : uid;
}
export const decidedLine = (time: string, label: string, letter: string) =>
  `Decided ${time}: ${label} (${letter}).`;
/**
 * Said after the decision's own sentence: that Contrast told nobody, naming whom the decision is about (the dock, or
 * the supplier for a chase); the part is still short and what asks for the next decision follow it.
 */
export const notContacted = (optionId: OptionId) =>
  `Contrast has not contacted the ${optionId === 'chase_supplier' ? 'supplier' : 'dock'}: that call is still yours.`;
/** Said after a decision to hold, in place of the sentence about a call: nothing goes anywhere, the orders wait. */
export const HOLD_NOTHING_SENT =
  "Nothing is sent and nothing is released. The orders wait for tomorrow's review.";
/** The first sentence after the decision's own: whom Contrast has not contacted, or for a hold that nothing is sent. */
export const afterDecided = (optionId: OptionId) =>
  optionId === 'hold_review' ? HOLD_NOTHING_SENT : notContacted(optionId);
export const EVIDENCE_CHANGED = 'Evidence changed since this proposal';
export const REFRESH = 'Refresh';
export const CLOSED_RESOLVED = 'Closed: the shortage was resolved';
/**
 * A decision made here that Supply Chain Orchestrator did not confirm while the page waited: what is true then. The
 * product may still have taken it (Try again then finds it recorded), may still hold the task (Try again sends it), or
 * may hold neither (Try again says so).
 */
export const PRODUCT_DID_NOT_ANSWER =
  'Your decision is not confirmed in Supply Chain Orchestrator yet. Contrast keeps it; Try again checks once more.';
/** After the decided line, when this page saw the same decision unconfirmed first: the product took it after all. */
export const CONFIRMED_AFTER_ALL = 'Supply Chain Orchestrator confirmed it after all.';
export const NO_SUCH_SHORTAGE = 'This shortage is not in the current plan.';
/** A decision issue whose analysis did not finish, on the board's line and in the Decide area: beside "Try again". */
export const ANALYSIS_DID_NOT_FINISH =
  'The analysis did not finish in Supply Chain Orchestrator. No decision has been made.';
/** A decision that failed because its task was answered in the product's worklist: said beside "Try again". */
export const ANSWERED_IN_WORKLIST =
  "The task was answered in Supply Chain Orchestrator's worklist. Decisions are made here: try again to open a new one.";
/** The same on the board's line, kept short so the line never wraps. */
export const BOARD_ANSWERED_IN_WORKLIST = 'Answered in the worklist.';
/** What a failed decision says: the worklist's sentence for that cause, else the one for what failed. */
export const failedSentence = (cause: string | null | undefined, choiceKept: boolean) =>
  cause === 'worklist' ? ANSWERED_IN_WORKLIST : choiceKept ? PRODUCT_DID_NOT_ANSWER : ANALYSIS_DID_NOT_FINISH;
/** In place of "Try again" where the installation's API has no route for it yet. */
export const RETRY_NOT_AVAILABLE = 'Try again is not available on this installation yet.';
/** In the reset's confirmation, where the installation does not have the reset yet. */
export const RESET_NOT_AVAILABLE = 'Reset is not available on this installation yet.';

/** The states in which the page reads the shortage again by itself. */
export const POLLING_STATES: readonly DecisionIssueState[] = ['raising', 'analysing', 'deciding'];

/** The first sentence of a shortage line (or the whole line) by the episode's and its decision issue's states. */
export function shortageLine(s: {
  partName: string;
  state: 'decision_required' | 'action_outstanding' | 'resolved';
  blocked: { overdue: number; today: number; total: number };
  issueState: DecisionIssueState | null;
  actionSentence: string | null;
  resolvedAt: string | null;
  /** A choice is kept on a decision issue that failed: the product did not take it. */
  choiceKept?: boolean;
  /** Why a failed decision failed, as the answer names it. */
  failureCause?: string | null;
}): string {
  if (s.state === 'resolved') return `No longer short since ${s.resolvedAt ?? ''}`.trim();
  // The shortage reads its action outstanding from the moment the choice is recorded in Contrast, while the decision
  // issue still reads "deciding" until Supply Chain Orchestrator has taken it, and "failed" when it did not confirm it
  // in time: the line says "Decided" only once it has, as the Decide row does.
  if (s.state === 'action_outstanding' && s.issueState !== 'deciding' && s.issueState !== 'failed')
    return `${s.actionSentence ?? ''} ${STILL_SHORT}`.trim();
  const name = shortPartName(s.partName, true);
  const due = s.blocked.overdue + s.blocked.today;
  const first =
    due === 0
      ? `${name} short: none due now; ${count(s.blocked.total)} ${s.blocked.total === 1 ? 'order' : 'orders'} due later blocked.`
      : `${name} short: ${count(due)} due now blocked.`;
  const tail: Partial<Record<DecisionIssueState, string>> = {
    raising: ` ${RAISING_IN_PRODUCT}`,
    analysing: ' Analysing in Supply Chain Orchestrator.',
    failed: ` ${ANALYSIS_DID_NOT_FINISH}`,
  };
  if (s.issueState === null) return `${first} ${DECISION_NEEDED} Open to analyse.`;
  // His decision is being saved: no decision is asked for any more.
  if (s.issueState === 'deciding') return `${first} ${SAVING_DECISION}`;
  if (s.issueState === 'failed' && (s.choiceKept || s.failureCause === 'worklist'))
    return `${first} ${failedSentence(s.failureCause, !!s.choiceKept)}`;
  return `${first} ${DECISION_NEEDED}${tail[s.issueState] ?? ''}`;
}

/** The short name of a decided option, as the board's shortage line ends with it: "Decided 20:25: ask the dock." */
export const OPTION_SHORT: Record<OptionId, string> = {
  ask_dock: 'ask the dock',
  chase_supplier: 'chase the supplier',
  hold_review: 'hold',
};
/** The board's tails, kept short so the shortage's first line never wraps; the shortage view keeps the full ones. */
export const BOARD_RAISING = 'Checking.';
/** The board's line while a decision made here is saved in the product. */
export const BOARD_SAVING_DECISION = 'Saving the decision.';
/** The view's state line while a decision made here is saved in the product. */
export const SAVING_DECISION = 'Saving the decision in Supply Chain Orchestrator.';
export const BOARD_ANALYSING = 'Analysing.';
export const BOARD_FAILED = 'The analysis did not finish.';
export const BOARD_CHOICE_KEPT = 'Not confirmed yet: your decision is kept.';
export const boardDecided = (time: string, optionId: OptionId) =>
  `Decided ${time}: ${OPTION_SHORT[optionId]}.`;
/** Beside "Review again: a receipt was recorded": the decision in force before it. "Decided 10:12, before the receipt: ask the dock." */
export const decidedBeforeReceipt = (time: string, optionId: OptionId) =>
  `Decided ${time}, before the receipt: ${OPTION_SHORT[optionId]}.`;

/**
 * The first line of a shortage on the board: the same first sentence as the shortage view's line, then a short tail
 * by the state ("Decision needed.", "Checking.", "Analysing.", "Decided 20:25: ask the dock.", "The analysis
 * did not finish.", "Not confirmed yet: your decision is kept."), so the line keeps to one line on the first screen.
 */
export function boardShortageLine(s: {
  partName: string;
  state: 'decision_required' | 'action_outstanding' | 'resolved';
  blocked: { overdue: number; today: number; total: number };
  issueState: DecisionIssueState | null;
  /** The decided option and its time (already in the workspace's clock), for a shortage whose action is outstanding. */
  decided: { optionId: OptionId; time: string } | null;
  resolvedAt: string | null;
  choiceKept?: boolean;
  failureCause?: string | null;
}): string {
  if (s.state === 'resolved') return `No longer short since ${s.resolvedAt ?? ''}`.trim();
  const name = shortPartName(s.partName, true);
  const due = s.blocked.overdue + s.blocked.today;
  const first =
    due === 0
      ? `${name} short: none due now; ${count(s.blocked.total)} ${s.blocked.total === 1 ? 'order' : 'orders'} due later blocked.`
      : `${name} short: ${count(due)} due now blocked.`;
  // A decision the product has not confirmed is not "Decided" on the board either.
  if (s.state === 'action_outstanding' && s.issueState !== 'deciding' && s.issueState !== 'failed')
    return s.decided
      ? `${first} ${boardDecided(s.decided.time, s.decided.optionId)}`
      : `${first} ${STILL_SHORT}`;
  if (s.issueState === null) return `${first} ${DECISION_NEEDED} Open to analyse.`;
  if (s.issueState === 'failed')
    return `${first} ${
      s.failureCause === 'worklist'
        ? BOARD_ANSWERED_IN_WORKLIST
        : s.choiceKept
          ? BOARD_CHOICE_KEPT
          : BOARD_FAILED
    }`;
  const tail: Partial<Record<DecisionIssueState, string>> = {
    raising: BOARD_RAISING,
    analysing: BOARD_ANALYSING,
    deciding: BOARD_SAVING_DECISION,
  };
  return `${first} ${tail[s.issueState] ?? DECISION_NEEDED}`;
}

// The block of the four tasks the contest names, in the right-hand column under Release: each row the contest's own
// name for the task, then one figure from an answer, or what the task answers.
export const CONTEST_TASKS = 'Contest tasks';
export const CONTEST_TASK_WORDS = {
  suppliers: 'Late deliveries by supplier',
  nextLot: 'Next lot to use',
  humidity: 'Humidity alerts',
  dashboard: 'Dashboard',
} as const;
/** The suppliers' row: the share of all deliveries late against the promised date, as the supplier list shows it. */
export const lateAgainstPromised = (share: string) => `${share} late against the promised date`;
export const NEXT_LOT_ANSWERS = 'first to expire that may still ship';
/** The dashboard's row on an installation: what it opens, and that a sign-in page comes first. */
export const DASHBOARD_BI = 'IRIS BI, opens a sign-in page';
export const DASHBOARD_PICTURE = 'IRIS BI, picture';
/** The dashboard's row on the hosted demo when the build holds no picture of it: what it opens on an installation. */
export const DASHBOARD_ON_AN_INSTALL = 'Not in this demo: on an installation it opens the IRIS BI dashboard';
/** The dashboard's row on an installation whose dashboard is not ready yet. */
export const DASHBOARD_BEING_BUILT = 'ready in a minute';
/** The humidity row while the weather service has given no reading. */
export const NO_READINGS_YET = 'no readings yet';
