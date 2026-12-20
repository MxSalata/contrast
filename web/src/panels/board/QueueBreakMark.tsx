/**
 * The queue's breakpoint: the place in the queue where a short ingredient's usable units run out. The board draws it
 * as a fine rule across the table with this small solid mark in the queue's column, and the same mark stands wherever
 * a sentence names that place, so the eye finds one idea in one shape. The mark is a drawing: the words beside it
 * name the place.
 */
export function QueueBreakMark() {
  return <span className="queue-break-mark" aria-hidden="true" data-testid="queue-break-mark" />;
}

/**
 * The run-out line's words split where its first sentence ends: "Candy canes run out at position 89", the mark that
 * stands between them (": " or ". "), and the rest. Null when the words do not have that shape, so the line is drawn
 * whole.
 */
export function breakpointParts(line: string): { head: string; mark: string; rest: string } | null {
  const m = /^(.+? at position [\d,]+)([:.] )(.+)$/.exec(line);
  return m ? { head: m[1], mark: m[2], rest: m[3] } : null;
}

/**
 * A sentence that names the breakpoint at its end ("... by position 89."): the words before the place, and the place
 * itself. Null when the sentence does not end so, or names another position.
 */
export function namedBreakpoint(
  sentence: string,
  position: number | null,
): { before: string; place: string } | null {
  if (position === null) return null;
  const m = /^(.+ by )(position [\d,]+\.)$/.exec(sentence);
  if (!m || m[2].replace(/\D/g, '') !== String(position)) return null;
  return { before: m[1], place: m[2] };
}
