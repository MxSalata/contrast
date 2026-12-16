// Writes the set of sample delivery notes, docs/samples/delivery-notes.csv, again from the contest's data files: one
// note for each undelivered shipment that carries candy canes (PART001), in order of shipment id, from the two shipment
// files, with the supplier's name from suppliers.csv and each part's description from products.csv. A note has one line
// for each ingredient its shipment lists, in order of part id, so reading it fills every line of the receipt. What the
// data does not give is authored by a fixed rule, so the file comes out the same, byte for byte, every time:
//
//   delivery_note  DN-<the supplier's three letters>-20261211-<the note's place in the set, two digits>
//   delivered_on   2026-12-11, the planning date
//   quantity       the units of the part the shipment lists
//   unit           pack where the part's name gives a count ("Candy Canes (12 ct)"), else unit
//   expiry_date    the last day of a month, one date for every line of a note: June 2027 for the first note, then one
//                  month later for each next note, except the note of shipment a91f55ee-528e-43a5-9dfc-97b445ea05e6,
//                  which carries 2028-12-31, the date the judges' guide enters for it (and takes no month of the run)
//
// The page reads the set from a copy of its own, web/src/panels/shortage/delivery-notes.csv, because the page's build
// and tests read no file outside web/; --write writes both, the same bytes, and a unit test holds them equal.
//
//   node web/scripts/delivery-notes.mjs data/dataset --write
//   node web/scripts/delivery-notes.mjs data/dataset          prints the file instead
import { readFileSync, writeFileSync } from 'node:fs';
import { join } from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';

const HEADER = [
  'delivery_note',
  'supplier',
  'shipment_id',
  'delivered_on',
  'part_id',
  'description',
  'quantity',
  'unit',
  'expiry_date',
];
/** Where the set is written by --write, from the repository's root: the dataset, then the page's copy. */
export const TARGETS = ['docs/samples/delivery-notes.csv', 'web/src/panels/shortage/delivery-notes.csv'];
const ROOT = fileURLToPath(new URL('../../', import.meta.url));
const PART = 'PART001';
const DELIVERED_ON = '2026-12-11';
const GUIDE_SHIPMENT = 'a91f55ee-528e-43a5-9dfc-97b445ea05e6';
const GUIDE_DATE = '2028-12-31';
/** The first month of the run (June 2027) and the last month a note may carry (December 2028), as months since year 0. */
const FIRST_MONTH = 2027 * 12 + 5;
const LAST_MONTH = 2028 * 12 + 11;
/**
 * The three letters of a note's number for each supplier of the undelivered shipments that carry candy canes, by the
 * supplier's id in the data. The data gives no such letters, so this is the one table the script authors.
 */
const CODES = {
  'SUP-0002': 'GOB',
  'SUP-0003': 'CRC',
  'SUP-0004': 'HHN',
  'SUP-0005': 'PCS',
  'SUP-0006': 'RBP',
};

/** The rows of a CSV text, each an object by the header's names; quoted fields may hold commas, quotes and line ends. */
export function readCsv(text) {
  const rows = [];
  let row = [];
  let field = '';
  let quoted = false;
  for (let i = 0; i < text.length; i += 1) {
    const c = text[i];
    if (quoted) {
      if (c === '"' && text[i + 1] === '"') {
        field += '"';
        i += 1;
      } else if (c === '"') quoted = false;
      else field += c;
    } else if (c === '"') quoted = true;
    else if (c === ',') {
      row.push(field);
      field = '';
    } else if (c === '\n' || c === '\r') {
      if (c === '\r' && text[i + 1] === '\n') i += 1;
      row.push(field);
      field = '';
      if (row.some((v) => v !== '')) rows.push(row);
      row = [];
    } else field += c;
  }
  row.push(field);
  if (row.some((v) => v !== '')) rows.push(row);
  const [header, ...body] = rows;
  return body.map((r) => Object.fromEntries(header.map((name, i) => [name, r[i] ?? ''])));
}

const cell = (v) => (/[",\r\n]/.test(String(v)) ? `"${String(v).replaceAll('"', '""')}"` : String(v));
const lastDay = (month) => {
  const year = Math.floor(month / 12);
  const m = (month % 12) + 1;
  const day = new Date(Date.UTC(year, m, 0)).getUTCDate();
  return `${year}-${String(m).padStart(2, '0')}-${day}`;
};

/** The set's text from the rows of supplyShipments.csv, supplyShipmentLines.csv, suppliers.csv and products.csv. */
export function deliveryNotes(shipments, lines, suppliers, products) {
  const names = new Map(suppliers.map((s) => [s.ID, s.Name]));
  const descriptions = new Map(products.map((p) => [p.ID, p.Name]));
  if (!descriptions.has(PART)) throw new Error(`products.csv has no ${PART}.`);
  const undelivered = new Map(
    shipments.filter((s) => s.Status !== 'Delivered' && !s.DeliveryDate).map((s) => [s.ID, s]),
  );
  // Each undelivered shipment's units by part, for the shipments that carry candy canes.
  const byShipment = new Map();
  for (const l of lines) {
    if (!undelivered.has(l.ShipmentId)) continue;
    const parts = byShipment.get(l.ShipmentId) ?? new Map();
    parts.set(l.ProductId, (parts.get(l.ProductId) ?? 0) + Number(l.Quantity));
    byShipment.set(l.ShipmentId, parts);
  }
  const out = [HEADER.join(',')];
  let month = FIRST_MONTH;
  const carrying = [...byShipment.keys()].filter((id) => byShipment.get(id).has(PART));
  carrying.sort().forEach((id, i) => {
    const supplierId = undelivered.get(id).SupplierId;
    const code = CODES[supplierId];
    if (!code) throw new Error(`Shipment ${id} names a supplier this script has no three letters for.`);
    const name = names.get(supplierId);
    if (!name) throw new Error(`Shipment ${id} names a supplier that is not in suppliers.csv.`);
    let expiry = GUIDE_DATE;
    if (id !== GUIDE_SHIPMENT) {
      if (month > LAST_MONTH)
        throw new Error('More shipments than months between June 2027 and December 2028.');
      expiry = lastDay(month);
      month += 1;
    }
    const note = `DN-${code}-${DELIVERED_ON.replaceAll('-', '')}-${String(i + 1).padStart(2, '0')}`;
    const parts = byShipment.get(id);
    for (const part of [...parts.keys()].sort()) {
      const description = descriptions.get(part);
      if (!description) throw new Error(`Shipment ${id} lists ${part}, which is not in products.csv.`);
      const unit = /\(\d+ ct\)/.test(description) ? 'pack' : 'unit';
      out.push(
        [note, name, id, DELIVERED_ON, part, description, parts.get(part), unit, expiry].map(cell).join(','),
      );
    }
  });
  return `${out.join('\n')}\n`;
}

if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) {
  const [folder, flag] = process.argv.slice(2);
  if (!folder || (flag && flag !== '--write')) {
    console.error('usage: node web/scripts/delivery-notes.mjs DATA_FOLDER [--write]');
    process.exit(2);
  }
  const read = (name) => readCsv(readFileSync(join(folder, name), 'utf8'));
  const text = deliveryNotes(
    read('supplyShipments.csv'),
    read('supplyShipmentLines.csv'),
    read('suppliers.csv'),
    read('products.csv'),
  );
  if (flag) for (const target of TARGETS) writeFileSync(join(ROOT, target), text);
  else process.stdout.write(text);
}
