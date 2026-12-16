// A contest task's figure, split for the row that shows its number large over its words.

/**
 * A figure's number with its unit ("40.4%", "11 hours") and the words before and after it, or null where the figure
 * holds no number. The words before lose the comma that joined them to the number; it is kept apart, unseen. A clock
 * time ("live, 20:00") is not a number of the figure: neither of its halves is taken, so the row never shows an hour
 * large.
 */
export function splitFigure(
  text: string,
): { before: string; join: string; number: string; after: string } | null {
  const found = /^(.*?)(?<![\d:.,])(\d[\d.,]*(?:%| hours?\b)?)(?![\d:])(.*)$/.exec(text);
  if (!found) return null;
  const lead = /^(.*?)([,:]?\s*)$/.exec(found[1])!;
  return { before: lead[1], join: lead[2], number: found[2], after: found[3] };
}
