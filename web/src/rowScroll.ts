// Where the page scrolls to when the answer's window opens for an order, so its row on the board is in sight behind it.

/** Where a row shown behind the answer's window is measured from, in CSS pixels of the browser's window. */
export interface RowPlace {
  /** The row's top and bottom on the screen. */
  top: number;
  bottom: number;
  /** The bottom of the page's sticky header, and the height of the table's own head under it. */
  pageHeader: number;
  tableHead: number;
  /** The browser's window. */
  width: number;
  height: number;
  /** The page's scroll now. */
  scrollY: number;
}

/**
 * Where the page scrolls to so the row of the order the answer's window shows is in sight behind it, or null where it
 * stays. Under 900 px the answer is a sheet over the lower 60% of the screen, so the row goes just under the page
 * header unless it is already above the sheet. Wider, the window opens over the middle of the screen: a row already
 * whole on the screen, under the header and the table's head, stays where it is, and one out of sight comes 120 px
 * under them, as far as the page goes (the browser stops a scroll at the page's end). A row in view near the board's
 * foot is no reason to scroll the page to its end.
 */
export function rowScroll(p: RowPlace): number | null {
  const sheet = p.width < 900;
  const under = sheet ? p.pageHeader : p.pageHeader + p.tableHead;
  const shown = sheet
    ? p.top >= p.pageHeader && p.bottom <= p.height * 0.4 - 8
    : p.top >= under && p.bottom <= p.height;
  if (shown) return null;
  const aim = sheet ? p.pageHeader + 8 : under + 120;
  const to = Math.max(0, p.scrollY + p.top - aim);
  return Math.abs(to - p.scrollY) < 1 ? null : to;
}
