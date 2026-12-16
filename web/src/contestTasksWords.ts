// The words of the contest tasks' block that are its own: the dashboard's row where the workspace names its read-only
// user, and the control under that row that shows the sign-in on a local install, so the password is not on the first
// screen until it is asked for.

/** The control while the sign-in is folded away, and while it is shown. */
export const SHOW_SIGN_IN = 'Show the sign-in';
export const HIDE_SIGN_IN = 'Hide the sign-in';

/** The dashboard's row on a local install whose answer names the read-only user: what it opens, and as whom. */
export const dashboardSignInAs = (userName: string) => `IRIS BI dashboards · sign in as ${userName}`;
