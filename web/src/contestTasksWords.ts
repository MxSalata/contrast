// The words of the contest tasks' block that are its own: the dashboard's row where the workspace names its read-only
// user, and the control under that row that shows the sign-in on a local install, so the password is not on the first
// screen until it is asked for; and the answers the next lot's row and the humidity row state.

/** The control while the sign-in is folded away, and while it is shown. */
export const SHOW_SIGN_IN = 'Show the sign-in';
export const HIDE_SIGN_IN = 'Hide the sign-in';

/** The dashboard's row on a local install whose answer names the read-only user: what it opens, and as whom. */
export const dashboardSignInAs = (userName: string) => `IRIS BI dashboards · sign in as ${userName}`;

// The rows' answers
/** The next lot's id on its row: "Lot 7c6c1fec", the first eight characters as the header and the view name a lot. */
export const lotNamed = (shortId: string) => `Lot ${shortId}`;
/** Under it, the lot's expiry: "expires 4 Jan 2027". */
export const expiresOn = (date: string) => `expires ${date}`;
/** The next lot's row where no lot of the ingredient may still ship. */
export const NO_LOT = 'No lot';
export const MAY_STILL_SHIP = 'may still ship';
/** Under "Humidity alerts", the state of the issue the damp spell raised in Supply Chain Orchestrator. */
export const ISSUE_OPEN = 'issue open';
export const ISSUE_CLOSED = 'issue closed';
