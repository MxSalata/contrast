// When a table that may be wider than the screen hides something to the side of its box (ScrollTable).

/**
 * How many pixels a table may run past its box and still count as fitting. The engines lay a table out a few pixels
 * apart: where Chromium fits the board's table to its box exactly, Firefox draws it 2 to 3 px wider. Those pixels are
 * the last cell's own padding, so nothing is hidden and no line says there is more to the side.
 */
export const SIDEWAYS_SLACK = 4;

/**
 * Whether a table hides something to the side of its box: its width against the box's inner width, with the edge the
 * box draws while it says so given back (that edge narrows the box, so without it the box would hold itself wider).
 */
export function hidesSideways(tableWidth: number, boxWidth: number, edge = 0): boolean {
  return tableWidth > boxWidth + edge + SIDEWAYS_SLACK;
}
