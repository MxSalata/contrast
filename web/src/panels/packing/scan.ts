// What a scan or a typed code says, and the order scans are sent in. A code is the lot as the sheet prints it (its
// first 8 characters), the whole lot id, or a printed code's three words: the release, the ingredient and the lot,
// separated by spaces (a scanner that types under another keyboard layout garbles symbols, never a space).

export type Code =
  | { kind: 'lot'; lot: string; text: string }
  | { kind: 'printed'; releaseId: string; partId: string; lot: string; text: string };

/** The code a field holds, its spaces and case put straight; null when it holds nothing. */
export function readCode(raw: string): Code | null {
  const words = raw.trim().split(/\s+/).filter(Boolean);
  if (words.length === 0) return null;
  if (words.length === 3) {
    const [releaseId, partId, lot] = words;
    const text = `${releaseId.toLowerCase()} ${partId.toUpperCase()} ${lot.toLowerCase()}`;
    return {
      kind: 'printed',
      releaseId: releaseId.toLowerCase(),
      partId: partId.toUpperCase(),
      lot: lot.toLowerCase(),
      text,
    };
  }
  const lot = words.join('').toLowerCase();
  return { kind: 'lot', lot, text: lot };
}

/**
 * One scan after another: each job starts once the one before it has answered, so a burst from a scanner is sent in
 * the order it was read and two scans of one lot never race. A job that fails does not stop the ones after it.
 */
export function scanQueue() {
  let last: Promise<unknown> = Promise.resolve();
  return <T>(job: () => Promise<T>): Promise<T> => {
    const next = last.then(job, job);
    last = next.catch(() => undefined);
    return next;
  };
}
