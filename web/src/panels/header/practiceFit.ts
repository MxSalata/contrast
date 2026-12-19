// How much of the header's practice line a one-row second line has room for. The line is three sentences; where the
// row is too narrow for all of them beside "Limits", the reset and the links, the middle one goes first and the last
// one after it, so the reset and the links keep their place on the row. Where not even the first sentence fits (larger
// text, or a zoom), the row gives up being one row and wraps as it does on a narrow screen.

/**
 * How many sentences are left out: none, the middle one, or the middle one and the last; or `'wrap'` where the row
 * has no room even for the first sentence, so the whole line goes on a row of its own and wraps there.
 */
export type PracticeStep = 0 | 1 | 2 | 'wrap';

/** The room kept free beside the sentences, so a width rounded to a pixel never sends the row to a second line. */
const SLACK = 8;

/**
 * The longest form of the line that fits in `room` pixels. `sentences` holds the drawn width of each sentence in
 * order: the first, the middle, and the last where the line has one (a read-only workspace's line has no last
 * sentence, and goes from whole to its first sentence alone). Where nothing has been measured yet the line stays whole;
 * where not even the first sentence fits the answer is `'wrap'`.
 */
export function practiceStep(room: number, sentences: readonly number[]): PracticeStep {
  const [first = 0, middle = 0, last = 0] = sentences;
  if (!(first > 0)) return 0;
  const fits = (width: number) => width + SLACK <= room;
  if (fits(first + middle + last)) return 0;
  if (last > 0 && fits(first + last)) return 1;
  if (fits(first)) return 2;
  return 'wrap';
}
