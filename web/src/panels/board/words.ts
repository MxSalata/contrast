// The board's own words: the label of its line of every open order, the tabs' short names on a phone, the search and the filter above the table, the
// count of a tab not read whole and of the orders a search finds, and the line for an address that names an order the
// plan does not hold. Words other panels also show are in the shared words. No figure is typed here.
import { count } from '@/api/format';
import { WHY_NOT } from '@/api/words';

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
export const SEARCH_PLACEHOLDER = "Store's name";
/** The same hint on a phone, where the field shares its row with the filter by state and the clear button. */
export const SEARCH_PLACEHOLDER_SHORT = 'Store';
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

/**
 * The name a screen reader and a voice give each row's "Why not?": the visible words first, then the store and its place
 * in the queue, so the buttons in a list of controls are told apart; the start order's says it is the one to start at.
 */
export const whyNotName = (customerName: string, position: number, start: boolean) =>
  `${WHY_NOT} ${customerName}, queue ${count(position)}${start ? ', start here' : ''}`;

/**
 * Under the Released tab's release lines, once one stands: what releasing did, in the warehouse's words, said once for
 * all the released rows below it.
 */
export const releaseDid = (releases: number) =>
  releases === 1
    ? 'Releasing held the stock for these orders on their lots and gave them one packing list. Nothing is shipped and no production is posted.'
    : 'Each release held the stock for its orders on their lots and gave them one packing list. Nothing is shipped and no production is posted.';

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

// Once packs of the short ingredient are received, the grey line opens with that receipt, so the delivery's new figures
// read as on top of it: "With today's 117 packs received, the late 440 packs free 48 more orders, but leave 9 ready
// orders short."; where that would wrap, "With today's 117 received, the late 440 free 48 more, leave 9 ready short.".
// The receipt's quantity and day, and every figure, come from the shortage's answer.
export const withTodaysReceived = (what: string) => `With today's ${what} received, `;
export const withReceivedOn = (what: string, day: string) => `With the ${what} received ${day}, `;
/** What a delivery frees on top of the receipt: "free 48 more orders", or "free 48 more" where room is short. */
export const freesMore = (quantity: number, gained: number, withNoun: boolean) => {
  const verb = quantity === 1 ? 'frees' : 'free';
  if (gained === 0) return `${verb} no more orders`;
  return withNoun
    ? `${verb} ${count(gained)} more ${gained === 1 ? 'order' : 'orders'}`
    : `${verb} ${count(gained)} more`;
};
/**
 * Before the count of ready orders the delivery leaves short: "but leave 9 ready orders short", or "leave 9 ready
 * short" where room is short. The cost is drawn from its verb on, so "but" stays with the sentence before it.
 */
export const BUT_LEAVE = 'but leave ';
export const LEAVE = 'leave ';
export const readyOrdersLeftShort = (n: number) => `${count(n)} ready ${n === 1 ? 'order' : 'orders'} short`;
export const readyLeftShortShort = (n: number) => `${count(n)} ready short`;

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

/**
 * On the Orders card: when the plan it shows was calculated, the first time the page shows, so it says whose clock it
 * is ("Calculated 16:09 warehouse time (EST)"). Its parts: the words whose clock it is go round the zone's short name,
 * so that where the heading's line has no room for them (a phone) the line can leave them out and still read
 * "Calculated 16:09 EST". In its title the plan's id and the moment in full, whose clock it is said there too.
 */
export const calculatedParts = (time: string, zone: string) =>
  [`Calculated ${time} `, 'warehouse time (', zone, ')'] as const;
export const calculatedAt = (time: string, zone: string) => calculatedParts(time, zone).join('');
export const planTitle = (planId: string, day: string, time: string, zone: string) =>
  `Plan ${planId}, calculated ${day}, ${time} warehouse time (${zone})`;
