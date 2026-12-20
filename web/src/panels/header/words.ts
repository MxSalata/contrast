// The header's own words: the reset, its confirmation, the demo workspace's line and the priority rule's explanation.
// Words the shell or another panel also shows (the expired notice, "Start again", "Resetting", "How this was
// calculated") are in the shared words. No figure is typed here: each comes from an answer.

/** The reset button when nothing is running. */
export const RESET_IDLE = 'Reset this workspace';
/** When the workspace was last reset, as HH:MM and the zone's short name, in the warehouse's time zone. */
export const resetAt = (time: string) => `Reset ${time}`;

/** The confirmation the reset button opens. */
export const RESET_CONFIRM_TITLE = 'Reset this workspace?';
export const RESET_CONFIRM_BODY =
  'Releases, reservations, receipts and decisions made here are removed: the workspace goes back to the snapshot, and its plan is calculated again.';
/** What the product does with what it holds of the workspace before the reset. */
export const RESET_CONFIRM_PRODUCT = 'Supply Chain Orchestrator keeps the earlier issues and tasks, closed.';
export const KEEP_WORKING = 'Keep working';
/**
 * In the confirmation, where the reset pressed here met a reset made first in another tab or browser: what happened,
 * and that the page already shows the workspace as that reset left it.
 */
export const RESET_ELSEWHERE =
  'This workspace had already been reset, in another tab or browser. The page now shows it as that reset left it.';

/**
 * Where the mark and the name go, said to a screen reader after the name it shows ("Contrast CrunchCo"), so the link's
 * name begins with its visible words.
 */
export const HOME_LINK_WHERE = 'back to the board';

/**
 * Beside the tour button on a first visit: the word it shows, and its name in full, which begins with that word and is
 * said on hover, focus and a tap.
 */
export const HIDE_TOUR = 'Hide';
export const HIDE_TOUR_HINT = 'Hide the tour hint';

/** The line a visitor's workspace carries in the header. */
export const DEMO_WORKSPACE = 'Demo workspace';

/**
 * One plain sentence for each chip of the header, as its title text: what the chip means. The priority chip that names
 * the committed ship date is explained by its own tooltip instead.
 */
export const CHIP_TITLES: Record<string, string> = {
  snapshot:
    'The plan is calculated from the supplied data as it stood on this day; nothing after it is known.',
  priority: 'Orders take the stock one after another, in this order of priority.',
  'shelf-life':
    'A lot is used for an order only if it expires this many days or more after the order ships; a lot that expires on the last of those days still counts.',
  'shelf-life-too-soon':
    'A lot is used for an order only if it expires more than this many days after the order ships; a lot that expires on the last of those days is too close to expiry.',
  mode: "Shortage options are ranked by Contrast's own rules; no language model is asked.",
  engine: "The version of Contrast's calculation that made this plan.",
  demo: 'A workspace of your own for trying the demo: a reset removes what you released or decided here.',
};

/** Explains the priority rule on focus and hover. */
export const PRIORITY_TOOLTIP =
  'Priority is committed ship date, then date placed. The start can set it to requested ship date, then date placed, instead.';

/** Said while "Start again" is waiting for its answer. */
export const STARTING_AGAIN = 'Starting a new workspace';

/**
 * The header's plain line under the rules: at one glance, that this is a demonstration on sample data, that nothing
 * pressed reaches a real warehouse, and that the reset puts it all back. A read-only view has no reset to name. The day
 * the plan treats as today is the snapshot chip's.
 */
export const SAMPLE_DATA = 'Demonstration on sample data';
/**
 * The line's three sentences, each with the space before it. Where the header's second line is one row and the window
 * has no room for all three, the middle one is left out first and then the last, so the line reads "Demonstration on
 * sample data. Reset puts it all back." and then "Demonstration on sample data."
 */
export const PRACTICE_FIRST = `${SAMPLE_DATA}.`;
export const PRACTICE_MIDDLE = ' Nothing you press reaches a real warehouse.';
export const PRACTICE_LAST = ' Reset puts it all back.';
export const PRACTICE_LINE = `${PRACTICE_FIRST}${PRACTICE_MIDDLE}${PRACTICE_LAST}`;
export const PRACTICE_LINE_READ_ONLY = `${PRACTICE_FIRST}${PRACTICE_MIDDLE}`;

/**
 * On a phone, while the rest of the header is folded behind More: the open line's own first words and the day, in
 * one short line. Where it wraps, the day stays whole on one line (its spaces do not break).
 */
export const practiceShort = (day: string) => `${SAMPLE_DATA} · today is ${day.replace(/ /g, '\u00a0')}`;

/** The control that opens what the page does not claim, and the heading of the list it opens. */
export const LIMITS = 'Limits';
/** The list's lead-in: the three limits follow it, one a line. */
export const LIMITS_LEAD = 'What this page does not claim:';

/** On a phone the header is one row: this control opens the rest of it (the rules, the practice line, the limits, the reset). */
export const MORE = 'More';

/** The header's link to the instance's own API page, beside "How this was calculated". */
export const API_LINK = 'API';

/**
 * The shelf-life chip opens the two readings of the shelf life's last day side by side, worked out when it is opened:
 * its heading, its lead, its columns and rows, and its lines on the setting and on what is kept. Every figure, date,
 * id and name comes from the answer of GET /rules/last-day.
 */
export const LAST_DAY_TITLE = "The shelf life's last day, read both ways";
export const lastDayLead = (days: number) =>
  `A lot that expires exactly ${days} days after the ship date: some count it, some find it too close to expiry.`;
export const LAST_DAY_COLUMNS = { counts: 'Last day counts', too_soon: 'Last day does not count' } as const;
/** Beside the heading of the reading this workspace follows, in words and not only by its mark. */
export const IN_FORCE = 'In force';
export const LAST_DAY_ROWS = {
  ready: 'Ready',
  short: 'Short',
  noLastingStock: 'Stock expires too soon',
  /** Shown once orders are released: the same under both readings, so each column adds up to the open orders. */
  released: 'Released',
} as const;
const plural = (n: number, one: string, many: string) =>
  `${n.toLocaleString('en-US')} ${n === 1 ? one : many}`;
/** "173 orders · 231 baskets" */
export const ordersAndBaskets = (orders: number, baskets: number) =>
  `${plural(orders, 'order', 'orders')} · ${plural(baskets, 'basket', 'baskets')}`;
/** The rows of the lots that expire on the last day: the next lot of each one's ingredient under each reading. */
export const nextLotOf = (partName: string) => `Next lot of ${partName}`;
export const NO_LOT = 'none';
/** Under the table: which lots expire on the last day, by the first eight characters of their ids. */
export const lotsOnTheDay = (day: string, lots: string[]) =>
  lots.length === 0
    ? `No lot expires on ${day}, so both readings use the same lots.`
    : `${lots.length === 1 ? 'Lot' : 'Lots'} ${lots.join(', ')} ${lots.length === 1 ? 'expires' : 'expire'} on ${day}, the last day for an order shipping on the planning date.`;
/** The rule in force and the setting that chooses it at the start. */
export const lastDaySetting = (tooSoon: boolean) =>
  `This workspace: last day ${tooSoon ? 'does not count' : 'counts'}. The start chooses with CONTRAST_SHELF_LIFE_LAST_DAY=counts or too_soon.`;
export const LAST_DAY_NOTHING_KEPT = 'Worked out when opened; nothing is recorded.';
export const LAST_DAY_LOADING = 'Working out both readings';
export const LAST_DAY_FAILED = 'Both readings could not be worked out.';

// The colour scheme's switch
export const SCHEME_GROUP = 'Colour scheme';
export const SCHEME_LIGHT = 'Light';
export const SCHEME_DARK = 'Dark';
export const SCHEME_FOLLOWS =
  "Follows this device's setting until you choose. Your choice is kept on this device.";
export const SCHEME_KEPT = 'Kept on this device.';
/** Where the switch shows its icons only, its hint says first what the two sides are. */
export const SCHEME_ICONS_LEAD = 'Light or Dark.';
export const SCHEME_MORE_CONTRAST = 'Higher contrast is on, as this device asks.';
/** The switch's hint: whether a side is kept, then, where the device asks for it, that higher contrast is on. */
export const schemeHint = ({
  stored,
  iconsOnly,
  moreContrast,
}: {
  stored: boolean;
  iconsOnly: boolean;
  moreContrast: boolean;
}) =>
  [
    iconsOnly ? SCHEME_ICONS_LEAD : null,
    stored ? SCHEME_KEPT : SCHEME_FOLLOWS,
    moreContrast ? SCHEME_MORE_CONTRAST : null,
  ]
    .filter(Boolean)
    .join(' ');
