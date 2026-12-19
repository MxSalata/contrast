// The one import of the QR library: a code drawn as the dark modules of a QR code. The packing page loads this file
// on its own, when it opens, so the library never comes with the first screen.
import { encode } from 'uqr';

/** A QR code as drawn: its width in modules, the quiet border included, and its dark modules as one SVG path. */
export type QrDrawing = { size: number; path: string };

/** How many light modules surround the code: the quiet zone a scanner needs to find it. */
export const QUIET = 2;

/** The QR code of <text>, with medium error correction so a creased or smudged sheet still scans. */
export function drawQr(text: string): QrDrawing {
  const { data } = encode(text, { ecc: 'M', border: QUIET });
  let path = '';
  data.forEach((row, y) =>
    row.forEach((dark, x) => {
      if (dark) path += `M${x} ${y}h1v1h-1z`;
    }),
  );
  return { size: data.length, path };
}
