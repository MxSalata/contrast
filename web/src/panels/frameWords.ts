// The words of the page's frame: the home page's cards, drawn at once while the workspace is still being opened, and
// the one line in the first card that says so. No figure is typed here: none is in before the workspace answers.

/** The frame's line once the workspace has not answered for a moment. */
export const OPENING = 'Opening the workspace.';
/** Under it, once the wait is long: the promise the starting form makes, with no duration named. */
export const OPENING_MORE = 'The board appears here by itself once it is ready.';
/** The two together, as a screen reader hears them. */
export const OPENING_LONG = `${OPENING} ${OPENING_MORE}`;

/** Until then the line is empty, so a fast start goes straight to the board's own reading line. */
export const OPENING_AFTER_MS = 400;
/** When the second sentence is added, if the workspace has neither answered nor failed. */
export const OPENING_LONG_AFTER_MS = 5_000;

/** How many still grey rows the frame's Orders card holds. */
export const FRAME_ROWS = 6;
