// The words of the page's start: while it is refused because the demo is busy, and once a fresh workspace takes the
// place of one that was gone.

/** While the page waits out a busy refusal, with the seconds left before it sends the start again. */
export const busyIn = (seconds: number) =>
  `The demo is busy: trying again in ${seconds} ${seconds === 1 ? 'second' : 'seconds'}.`;
/** While the start that follows the wait is on its way. */
export const BUSY_NOW = 'The demo is busy: trying again now.';
/** After the last try the page makes by itself, above Try again. */
export const BUSY_GAVE_UP = 'The demo is still busy. Wait a minute, then press Try again.';

/** While the page starts a fresh workspace by itself, the one it showed being gone. */
export const FRESH_STARTING = 'Starting a fresh demo workspace.';
/** The one quiet line on the board once a fresh workspace has taken the place of one that was gone. */
export const FRESH_LINE =
  'Your earlier demo workspace was no longer here, so this is a fresh one. Nothing from before is kept.';
/** The name of the cross that takes that line away. */
export const FRESH_DISMISS = 'Dismiss';
