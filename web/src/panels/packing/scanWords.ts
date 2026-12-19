// The words of the scan bar on the packing list, and of the picks it records. Every figure and name in them comes from
// the answer of the scan or of the release.

/** The field's label. */
export const LABEL = 'Scan or type a lot';
/** The button that sends what the field holds. */
export const PICK = 'Pick';
/** The one line under the field, before the first pick. */
export const HINT =
  "One scan picks a line's whole quantity: the next line, in queue order, that takes from that lot.";
/** The button that takes the last pick back. */
export const UNDO = 'Undo';

/** Before the two buttons that try a scan without a scanner, and their group's name. */
export const TRY = 'Try a scan:';
export const TRY_GROUP = 'Try a scan without a scanner';
/** The button that sends the lot of the next line not yet picked. */
export const tryNext = (lot: string) => `Next lot due ${lot}`;
export const tryNextHint = (lot: string, position: number, store: string) =>
  `Sends lot ${lot} as a scanner would: the lot of the next line not picked, queue ${position}, ${store}.`;
/** The button that sends a later lot the release does not take. */
export const tryLater = (lot: string) => `A later lot ${lot}`;
export const tryLaterHint = (lot: string, ingredient: string) =>
  `Sends lot ${lot} as a scanner would: a later lot of ${ingredient} that this release does not take.`;

/** The reference of a scan's message in the product's production, beside the pick it recorded. */
export const traceRef = (sessionId: number) => `Message ${sessionId}`;
export const traceLabel = (sessionId: number) =>
  `Message ${sessionId}: this scan's session in Supply Chain Orchestrator's message trace`;

/** How many of the release's lines are picked: "1 of 120 lines picked". */
export const linesPicked = (picked: number, lines: number) => `${picked} of ${lines} lines picked`;

/** An order's progress at the end of its heading: "1 of 5 picked". */
export const orderPicked = (picked: number, lines: number) => `${picked} of ${lines} picked`;
/** An order whose every line is picked: "All 5 picked". */
export const orderAllPicked = (lines: number) => `All ${lines} picked`;

/** A picked line's cell, for the tooltip and the accessible name. */
export const pickedAt = (time: string, fromPage: boolean) =>
  `Picked at ${time}, ${fromPage ? 'on this page' : 'through the API'}`;
/** A line not picked, said to a screen reader where the sheet draws an empty box. */
export const NOT_PICKED = 'Not picked';

/** The line after a pick. */
export function picked(p: {
  quantity: number;
  lot: string;
  ingredient: string;
  position: number;
  store: string;
  picked: number;
  lines: number;
}): string {
  const head = `Picked ${p.quantity} from lot ${p.lot}: ${p.ingredient} for queue ${p.position}, ${p.store}`;
  return p.picked >= p.lines ? `${head}: every line picked.` : `${head} (${p.picked} of ${p.lines} lines).`;
}
/** Added once every line of the release is picked. */
export const RELEASE_DONE = 'Every line of this release is picked.';

/** The line after an undo. */
export const undone = (lot: string, position: number, store: string) =>
  `Pick undone: lot ${lot} for queue ${position}, ${store}.`;

/** The refusals, each one sentence or two. */
export const alreadyPicked = (lot: string) => `Not picked. Every line that takes from lot ${lot} is picked.`;
export const mayNotShip = (lot: string, shipDay: string, expiry: string, days: number) =>
  `Not picked. Lot ${lot} may not ship on ${shipDay}: it expires on ${expiry}, too soon for the ${days}-day shelf-life rule.`;
export const expired = (lot: string, shipDay: string, expiry: string) =>
  `Not picked. Lot ${lot} may not ship on ${shipDay}: it expired on ${expiry}.`;
export const earlierLotFirst = (useLot: string, useExpiry: string, lot: string, expiry: string) =>
  `Not picked. Use lot ${useLot} first: it expires on ${useExpiry}, before lot ${lot} (${expiry}).`;
export const notInRelease = (lot: string) => `Not picked. Lot ${lot} is not in this release.`;
export const partNotInRelease = (ingredient: string) =>
  `Not picked. No line of this release takes ${ingredient}.`;
export const anotherRelease = (releaseId: string) =>
  `Not picked. This code is from release ${releaseId}'s list.`;
export const ambiguous = (typed: string) =>
  `Not picked. More than one lot starts with ${typed}. Type the whole lot.`;
export const unknown = (typed: string) =>
  `Not picked. No lot ${typed} is known. Type the lot as the Lot column shows it.`;
export const ALREADY_UNDONE = 'Not undone: this pick was undone already.';
export const PRODUCTION_STOPPED =
  "Not picked. Scans go through Supply Chain Orchestrator's production, which is not running.";
/** After the page's own sentence for a scan that met no answer or an error. */
export const NOTHING_PICKED = 'Nothing was picked.';

/** The footer's line, on screen only. */
export const RECORD_ONLY =
  'A scan records a pick and nothing else: stock, reservations and the plan do not change. Reset this workspace clears the picks.';

/** The lot codes at the end of the list: one QR code per lot, folded on screen and a page of its own on paper. */
export const CODES_TITLE = 'Lot codes';
export const codesToggle = (lots: number) => `Lot codes: ${lots} ${lots === 1 ? 'lot' : 'lots'} as QR codes`;
/** The lead of the lot codes, either side of the field's label, which the page sets in bold between them. */
export const CODES_LEAD = 'One code for each lot of this release. A code scanned into';
export const CODES_LEAD_END = 'picks the next line that takes from its lot.';
export const codesTry = (n: number) =>
  `${n === 1 ? 'A lot' : 'Two lots'} this release does not take, to see a refusal:`;
export const codeRelease = (releaseId: string) => `Release ${releaseId}`;
export const codeRefused = (reason: 'earlier_lot_first' | 'may_not_ship') =>
  reason === 'earlier_lot_first' ? 'Refused: a later lot' : 'Refused: may not ship';
export const qrLabel = (lot: string) => `QR code of lot ${lot}`;
