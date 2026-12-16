import type { ShipmentLine } from '@/api/types';
// The page's copy of the set of sample delivery notes, docs/samples/delivery-notes.csv: the script that makes the set
// writes both, and a unit test holds them equal.
import sampleText from './delivery-notes.csv?raw';

export const PHOTO_MESSAGE = 'Sample photo: read from a prepared result; no model was called.';
export const PHOTO_REFUSAL = 'Reading other photos needs a model, which is not configured.';
export const PHOTO_SHIPMENT = 'a91f55ee-528e-43a5-9dfc-97b445ea05e6';
export const preparedPhoto = [{ partId: 'PART001', quantity: 117, expiryDate: '2028-12-31' }];
export interface NoteLine {
  partId: string;
  quantity: number;
  expiryDate: string;
}

/**
 * The note's rows, its fields separated by `separator`: a comma, or a semicolon where a spreadsheet saved it so (as in
 * much of Europe, where the comma marks decimals).
 */
export function csvRows(text: string, separator: ',' | ';' = ','): string[][] {
  const rows: string[][] = [];
  let row: string[] = [],
    field = '',
    quoted = false,
    closed = false;
  for (let i = 0; i < text.length; i += 1) {
    const c = text[i];
    if (quoted) {
      if (c === '"' && text[i + 1] === '"') {
        field += '"';
        i += 1;
      } else if (c === '"') {
        quoted = false;
        closed = true;
      } else field += c;
    } else if (c === separator || c === '\n' || c === '\r') {
      row.push(field);
      field = '';
      closed = false;
      if (c !== separator) {
        if (row.some((v) => v.trim())) rows.push(row);
        row = [];
        if (c === '\r' && text[i + 1] === '\n') i += 1;
      }
    } else if (c === '"' && !field && !closed) quoted = true;
    else {
      if (closed || c === '"') throw new Error('The note has an invalid quoted field.');
      field += c;
    }
  }
  if (quoted) throw new Error('The note has an unfinished quoted field.');
  row.push(field);
  if (row.some((v) => v.trim())) rows.push(row);
  return rows;
}

export function readNote(
  text: string,
  shipmentId: string,
  lines: Pick<ShipmentLine, 'partId' | 'quantity'>[],
): NoteLine[] {
  const body = text.replace(/^\uFEFF/, '');
  const [header, ...rows] = csvRows(body, separatorOf(body));
  if (!header || !rows.length) throw new Error('The note has no delivery lines.');
  // Column names are read as written by hand or by a spreadsheet: spaces around them and their case do not matter.
  for (let i = 0; i < header.length; i += 1) header[i] = header[i].trim().toLowerCase();
  const required = ['shipment_id', 'part_id', 'quantity', 'expiry_date'];
  for (const key of required) {
    if (header.filter((h) => h === key).length !== 1) throw new Error(`The note needs one ${key} column.`);
  }
  const seen = new Set<string>();
  return rows.map((row) => {
    if (row.length !== header.length) throw new Error('A delivery line has the wrong number of columns.');
    const value = (key: string) => row[header.indexOf(key)].trim();
    if (value('shipment_id') !== shipmentId) throw new Error('The note belongs to another shipment.');
    const partId = value('part_id');
    const line = lines.find((l) => l.partId === partId);
    if (!line) throw new Error('The note includes a part that is not on this shipment.');
    if (seen.has(partId)) throw new Error('The note repeats a part on this shipment.');
    seen.add(partId);
    const quantity = Number(value('quantity'));
    if (!/^\d+$/.test(value('quantity')) || quantity < 1 || quantity > line.quantity)
      throw new Error('The note quantity must be a whole number from one to the shipped amount.');
    const expiryDate = value('expiry_date');
    const date = new Date(`${expiryDate}T00:00:00Z`);
    if (
      !/^\d{4}-\d{2}-\d{2}$/.test(expiryDate) ||
      !Number.isFinite(date.getTime()) ||
      date.toISOString().slice(0, 10) !== expiryDate
    )
      throw new Error('The note needs a valid expiry date in YYYY-MM-DD form.');
    return { partId, quantity, expiryDate };
  });
}

/** The note's separator, from its first line: a semicolon where that line has one and no comma, else a comma. */
function separatorOf(text: string): ',' | ';' {
  const first = text.split(/\r?\n/, 1)[0] ?? '';
  return first.includes(';') && !first.includes(',') ? ';' : ',';
}

export function sampleNote(shipmentId: string): string | null {
  const [header, ...rows] = csvRows(sampleText);
  const matches = rows.filter((row) => row[header.indexOf('shipment_id')] === shipmentId);
  const encode = (row: string[]) => row.map((v) => `"${v.replaceAll('"', '""')}"`).join(',');
  return matches.length ? [header, ...matches].map(encode).join('\n') : null;
}
