// The words of the link under "Next lot to use" and of the preview it opens when nothing is released yet: the lot to
// use first and a later lot of the same ingredient, and what the packing list's scan bar answers for each. Every lot,
// date and name in them comes from the answer of GET /lots/next; the refusal itself is the scan bar's own sentence.

/** The quiet link under the next lot's row. */
export const SEE_A_SCAN = 'See a scan refuse a later lot';

/** The preview's heading: it says what the preview is before anything else. */
export const PREVIEW_HEADING = 'Preview: nothing is released or recorded';
/** The first line under it. */
export const previewLead = (ingredient: string) =>
  `What the packing list's scan bar answers for two lots of ${ingredient}, from today's next-lot answer.`;
export const LOADING = 'Asking for the next lot';
/** The two lots, each with its code as the sheet prints it. */
export const USE_FIRST = 'Lot to use first';
export const LATER = 'A later lot';
export const LOTS_LABEL = 'The two lots';
export const lotCode = (lot: string) => `Lot ${lot}`;
export const expires = (date: string) => `expires ${date}`;
/** The two buttons. */
export const SCAN_RIGHT = 'Scan the right lot';
export const SCAN_LATER = 'Scan a later lot';
export const TRY_GROUP = 'Try a scan in the preview';
/**
 * What the right lot's scan does. On a release the scan bar names the line it picked, its queue position and its store;
 * nothing is released here, so the line is said by its rule and no queue position is given.
 */
export const rightLotTaken = (lot: string) =>
  `Taken: lot ${lot} is the lot to use first, so on a packing list this scan picks the next line, in queue order, that takes from it.`;
/** Where no lot of the ingredient may still ship, or none later than the first. */
export const noLotMayShip = (ingredient: string) =>
  `No lot of ${ingredient} may still ship today, so there is no scan to show.`;
export const noLaterLot = (ingredient: string) =>
  `No later lot of ${ingredient} with free units may ship today, so there is no refusal to show.`;
/** The line that says what the preview does not do. */
export const RECORDS_NOTHING =
  'This preview sends no scan and records nothing: the workspace is as it was. Release orders on the board to scan their packing list for real.';
/** Where a release turned up while the preview was open: the dialog's heading, and its packing list holds the real scan bar. */
export const RELEASED_HEADING = "Your release's packing list";
export const RELEASED_NOW = 'You have a release now: its packing list holds the real scan bar.';
export const OPEN_PACKING_LIST = 'Open the packing list';
export const CLOSE = 'Close';
