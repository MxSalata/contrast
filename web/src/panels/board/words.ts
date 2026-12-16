// The board's own words: the label of its line of every open order, the tabs' short names on a phone, the search and the filter above the table, the
// count of a tab not read whole and of the orders a search finds, and the line for an address that names an order the
// plan does not hold. Words other panels also show are in the shared words. No figure is typed here.
import { count } from '@/api/format';

/** Before the count of every open order, so it never reads as a second count of the orders due now. */
export const ALL_DATES = 'All dates:';

/** The board's tabs on a phone: names short enough that the four, with their counts, fit across the screen. */
export const TAB_SHORT = {
  due_now: 'Now',
  next_7_days: '7 days',
  later: 'Later',
  released: 'Released',
} as const;

/** The due boxes together: each shows its group's orders in the table when pressed. */
export const DUE_GROUPS = 'Orders by due date';

/** The search by store's name above the table, and its visible hint. */
export const SEARCH_LABEL = "Search by store's name";
export const SEARCH_PLACEHOLDER = 'Store';
/** The filter by state above the table, and its first choice, which filters nothing. */
export const STATE_FILTER_LABEL = 'Show orders in state';
export const ALL_STATES = 'All states';

/**
 * The box in the table's heading, over the rows' tick boxes: its name counts the orders shown that can be ticked, and
 * says so where the table shows none.
 */
export const selectShown = (n: number) => `Select the ${count(n)} shown`;
export const NONE_SELECTABLE_SHOWN = 'No selectable orders shown';

/** Under a tab not read whole: how many of its orders are shown, and the button that reads the rest. */
export const shownOf = (shown: number, total: number) => `Showing ${count(shown)} of ${count(total)} orders.`;
export const showRest = (n: number) => `Show the other ${count(n)}`;

/** While a search or a filter is in force: how many of the tab's orders it finds, or that it finds none. */
export const matching = (found: number, total: number) =>
  found === 0
    ? `No order of the ${count(total)} in this tab matches.`
    : `${count(found)} of ${count(total)} orders match.`;
/** The same while a day picked on the calendar is in force: it counts against that day's orders and names the day. */
export const matchingDay = (found: number, total: number, day: string) =>
  found === 0
    ? `No order of the ${count(total)} due ${day} matches.`
    : `${count(found)} of the ${count(total)} ${total === 1 ? 'order' : 'orders'} due ${day} match.`;
/** While the rest of the tab is still being read for a search or a filter. */
export const READING_REST = 'Reading the rest of this tab.';
/** Takes the search and the filter away. */
export const CLEAR_SEARCH = 'Clear the search';

/** On the board when its address names an order this plan does not hold. */
export const NOT_IN_PLAN = 'That order is not in this plan.';

/** In the headline's place before the board's first answer: what is being read, for the day the workspace plans. */
export const readingOrders = (weekday: string | null) =>
  weekday ? `Reading ${weekday}'s orders and their lots.` : 'Reading the orders and their lots.';

// The board's short form of the action the rules put first, in place of "Decision needed.", and the shipment it names:
// "today's 117 packs" where it is expected on the planning date, "the late 440 packs" once past its promised date, else
// the day it is expected. The figures and the day come from the shortage's answer.
export const todaysShipment = (what: string) => `today's ${what}`;
export const lateShipment = (what: string) => `the late ${what}`;
export const shipmentExpected = (what: string, day: string) => `the ${what} expected ${day}`;
export const askDockAbout = (shipment: string) => `Ask the dock about ${shipment}.`;
export const chaseSupplierAbout = (shipment: string) => `Chase the supplier about ${shipment}.`;
/** The shipment with its ingredient, for the line that opens on the act: "today's 117 packs of candy canes". */
export const shipmentOf = (shipment: string, part: string) => `${shipment} of ${part}`;
/**
 * After the act, where the shipment it names makes every order due now that the shortage blocks ready and costs none of
 * them: "They clear all 3 orders due now." (one pack: "It clears"; one order: "the order due now").
 */
export const clearsDueNow = (single: boolean, due: number) =>
  `${single ? 'It clears' : 'They clear'} ${due === 1 ? 'the order due now' : `all ${count(due)} orders due now`}.`;

// The grey line under a shortage: each delivery whose effect is worked out, with the orders it makes ready, the ready
// orders it costs and the net: "Recommended, today's 117: +56 ready, none lost, net +56. Late 440: +104 ready, 9 lost,
// net +95." The one the board leads with is said to be the rules' recommendation (or the decision in force) only where
// the line above already names that action. The cost is said as orders lost from ready, never as "short", which the
// lines above use for the orders short now; in these few words, so both deliveries keep to one line at 1280 wide. The
// quantities are of the short ingredient, whose unit the line above names.
export const RECOMMENDED = 'Recommended';
export const YOUR_DECISION = 'Your decision';
export const todaysCount = (n: string) => `today's ${n}`;
export const lateCount = (n: string) => `late ${n}`;
export const expectedCount = (n: string, day: string) => `${n} expected ${day}`;
export const readyLost = (n: number) => (n === 0 ? 'none lost' : `${count(n)} lost`);
export const deliveryEffect = (gained: string, lost: number, net: string) =>
  `${gained} ready, ${readyLost(lost)}, net ${net}`;

// The due box's caption closes with the baskets of the group's orders still open, so the figure never reads as the
// baskets of the state before it: "3 short · 120 open baskets" (where the word would make the box a line taller, the
// caption keeps "120 baskets").
export const openBaskets = (n: number) => `${count(n)} open ${n === 1 ? 'basket' : 'baskets'}`;

// The grey line under a shortage in plain words: what each delivery frees and the ready orders it loses, nets left to
// the shortage view's tiles. "Today's 117 packs free 56 orders, none lost. The late 440 free 104, but lose 9 ready
// orders." (a default start's figures); where that would wrap, "Today's 117 free 56 orders, none lost. The late 440
// free 104, lose 9 ready.". The delivery's name and quantity, and every figure, come from the shortage's answer.
export const todaysDelivery = (what: string) => `Today's ${what}`;
export const lateDelivery = (what: string) => `The late ${what}`;
export const expectedDelivery = (what: string, day: string) => `The ${what} expected ${day}`;
/** What a delivery frees: "free 56 orders", or "free 104" where the sentence before has named the orders. */
export const frees = (quantity: number, gained: number, withNoun: boolean) => {
  const verb = quantity === 1 ? 'frees' : 'free';
  if (gained === 0) return `${verb} no orders`;
  return withNoun
    ? `${verb} ${count(gained)} ${gained === 1 ? 'order' : 'orders'}`
    : `${verb} ${count(gained)}`;
};
export const NONE_LOST = 'none lost';
/**
 * Before the count of ready orders a delivery loses: "but lose 9 ready orders", or "lose 9 ready" where room is short.
 * The cost is drawn from its verb on ("lose 9 ready orders"), so "but" stays with the sentence before it.
 */
export const BUT_LOSE = 'but lose ';
export const LOSE = 'lose ';
export const readyOrdersLost = (n: number) => `${count(n)} ready ${n === 1 ? 'order' : 'orders'}`;
export const readyLostShort = (n: number) => `${count(n)} ready`;

// The board's line above the grey line: its first sentence names the orders due now that the shortage blocks, "Candy
// canes short: 3 orders due now blocked.", then the action or the decision.
export const dueNowBlocked = (name: string, due: number) =>
  `${name} short: ${count(due)} ${due === 1 ? 'order' : 'orders'} due now blocked.`;
/** While the action is read, in its place: the wait, and what it is waiting for. */
export const READING_ACTION = 'Reading the recommended action...';
export const READING_ACTION_TITLE = 'The recommended action is being read. It appears here next.';

/** A folded run of open orders, by the queue positions it holds: "Positions 1 to 89: 89 ready orders". */
export const foldRange = (first: number, last: number, n: number) =>
  `Positions ${count(first)} to ${count(last)}: ${count(n)} ready ${n === 1 ? 'order' : 'orders'}`;

/** On the Orders card: when the plan it shows was calculated, and in its title the plan's id and the moment in full. */
export const calculatedAt = (time: string, zone: string) => `Calculated ${time} ${zone}`;
export const planTitle = (planId: string, full: string) => `Plan ${planId}, calculated ${full}`;
