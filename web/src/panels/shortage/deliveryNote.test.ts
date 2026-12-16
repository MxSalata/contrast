import { execFileSync } from 'node:child_process';
import { existsSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join, resolve } from 'node:path';
import { describe, expect, it } from 'vitest';
import { csvRows, PHOTO_SHIPMENT, preparedPhoto, readNote, sampleNote } from './deliveryNote';

const header = 'shipment_id,part_id,quantity,expiry_date,description\n';
const lines = [{ partId: 'PART001', quantity: 117 }];
const row = 'shipment,PART001,117,2028-12-31,"Candy, canes"';

const ROOT = resolve(__dirname, '../../../..');
const SCRIPT = join(ROOT, 'web/scripts/delivery-notes.mjs');
const SET = join(ROOT, 'docs/samples/delivery-notes.csv');
const DATA = join(ROOT, 'data/dataset');

/** The script's output for a folder that holds the two shipment files, suppliers.csv and products.csv. */
const generate = (folder: string) => execFileSync(process.execPath, [SCRIPT, folder], { encoding: 'utf8' });

/** The suppliers' and the products' files of a made folder, with the names the contest's data gives. */
const SUPPLIERS_CSV = [
  'ID,Name,Type,Status,PrimaryLocation',
  'SUP-0003,Cocoa Ridge Chocolatiers,operational,Active,SUP-0003',
  'SUP-0004,Harvest Hollow Nut Co.,operational,Active,SUP-0004',
  'SUP-0005,Prairie Crunch Snacks,commodity,Active,SUP-0005',
  'SUP-0006,Ribbon & Box Packaging,commodity,Active,SUP-0006',
].join('\n');
const PRODUCTS_CSV = [
  'ID,Name,Type,Brand,Category,Family,ImageUrl',
  'PART001,Candy Canes (12 ct),Part,,Candy,Peppermint,USD',
  'PART002,Gingerbread Cookies,Part,,Cookies,Gingerbread,USD',
].join('\n');

describe('delivery note reading', () => {
  it('reads quoted commas, escaped quotes and line endings', () => {
    expect(csvRows('a,b\r\n"one, two","say ""hello"""\r\n')).toEqual([
      ['a', 'b'],
      ['one, two', 'say "hello"'],
    ]);
    expect(readNote(header + row, 'shipment', lines)).toEqual([
      { partId: 'PART001', quantity: 117, expiryDate: '2028-12-31' },
    ]);
  });
  it.each([
    ['', 'The note has no delivery lines.'],
    [header.replace('quantity', 'amount') + row, 'The note needs one quantity column.'],
    [header + row.replace('shipment,', 'other,'), 'The note belongs to another shipment.'],
    [header + row.replace('PART001', 'PART002'), 'The note includes a part that is not on this shipment.'],
    [
      header + row.replace('117', '118'),
      'The note quantity must be a whole number from one to the shipped amount.',
    ],
    [
      header + row.replace('2028-12-31', '2028-02-30'),
      'The note needs a valid expiry date in YYYY-MM-DD form.',
    ],
  ])('refuses invalid input without returning values', (text, sentence) => {
    expect(() => readNote(text, 'shipment', lines)).toThrow(sentence);
  });
  it('reads column names written with spaces around them or in capitals, and a note separated by semicolons', () => {
    const read = [{ partId: 'PART001', quantity: 117, expiryDate: '2028-12-31' }];
    expect(
      readNote(
        'shipment_id, part_id, quantity, expiry_date\nshipment,PART001,117,2028-12-31',
        'shipment',
        lines,
      ),
    ).toEqual(read);
    expect(
      readNote(
        'Shipment_ID,Part_ID,Quantity,Expiry_Date\nshipment,PART001,117,2028-12-31',
        'shipment',
        lines,
      ),
    ).toEqual(read);
    // Saved by a spreadsheet where the comma marks decimals: fields separated by semicolons, quoted or not.
    expect(
      readNote(
        'shipment_id;part_id;quantity;expiry_date\r\nshipment;PART001;117;2028-12-31\r\n',
        'shipment',
        lines,
      ),
    ).toEqual(read);
    expect(
      readNote(
        '"shipment_id";"part_id";"quantity";"expiry_date";"description"\n"shipment";"PART001";"117";"2028-12-31";"Candy, canes"',
        'shipment',
        lines,
      ),
    ).toEqual(read);
    // A comma-separated note keeps a semicolon inside its values.
    expect(readNote(`${header}shipment,PART001,117,2028-12-31,Candy; canes`, 'shipment', lines)).toEqual(
      read,
    );
  });

  it('selects the current shipment only, and the prepared photo result reads as its note', () => {
    expect(sampleNote('absent')).toBeNull();
    expect(readNote(sampleNote(PHOTO_SHIPMENT)!, PHOTO_SHIPMENT, lines)).toEqual([
      { partId: 'PART001', quantity: 117, expiryDate: '2028-12-31' },
    ]);
    expect(preparedPhoto).toEqual(readNote(sampleNote(PHOTO_SHIPMENT)!, PHOTO_SHIPMENT, lines));
  });
});

describe('the set of sample delivery notes', () => {
  const committed = readFileSync(SET, 'utf8');

  it("is made by the script's rule: a note per undelivered shipment with candy canes, a line per ingredient, a month end each", () => {
    const folder = mkdtempSync(join(tmpdir(), 'notes-'));
    try {
      writeFileSync(
        join(folder, 'supplyShipments.csv'),
        [
          'ID,SupplierId,Status,DeliveryDate,LatestCoordinate',
          'zzz,SUP-0006,Shipped,,"41.0,-91.0"',
          `${PHOTO_SHIPMENT},SUP-0005,Shipped,,`,
          'a00,SUP-0005,Shipped,,',
          'bbb,SUP-0003,Delivered,2026-12-01 09:00:00,',
          'ccc,SUP-0004,Shipped,,',
        ].join('\n'),
      );
      writeFileSync(
        join(folder, 'supplyShipmentLines.csv'),
        [
          'ID,ShipmentId,ProductId,Quantity',
          '1,a00,PART001,40',
          `2,${PHOTO_SHIPMENT},PART001,117`,
          '3,zzz,PART001,10',
          '4,zzz,PART001,5',
          '5,zzz,PART002,99',
          '6,bbb,PART001,70',
          '7,ccc,PART002,30',
        ].join('\n'),
      );
      writeFileSync(join(folder, 'suppliers.csv'), SUPPLIERS_CSV);
      writeFileSync(join(folder, 'products.csv'), PRODUCTS_CSV);
      expect(generate(folder)).toBe(
        [
          'delivery_note,supplier,shipment_id,delivered_on,part_id,description,quantity,unit,expiry_date',
          'DN-PCS-20261211-01,Prairie Crunch Snacks,a00,2026-12-11,PART001,Candy Canes (12 ct),40,pack,2027-06-30',
          `DN-PCS-20261211-02,Prairie Crunch Snacks,${PHOTO_SHIPMENT},2026-12-11,PART001,Candy Canes (12 ct),117,pack,2028-12-31`,
          'DN-RBP-20261211-03,Ribbon & Box Packaging,zzz,2026-12-11,PART001,Candy Canes (12 ct),15,pack,2027-07-31',
          // Every ingredient of the shipment, so the note fills every line of its receipt, with the note's one date.
          'DN-RBP-20261211-03,Ribbon & Box Packaging,zzz,2026-12-11,PART002,Gingerbread Cookies,99,unit,2027-07-31',
          '',
        ].join('\n'),
      );
    } finally {
      rmSync(folder, { recursive: true, force: true });
    }
  });

  it("takes the supplier's name and the part's description from the data files, and only the three letters from itself", () => {
    const folder = mkdtempSync(join(tmpdir(), 'notes-'));
    try {
      writeFileSync(
        join(folder, 'supplyShipments.csv'),
        ['ID,SupplierId,Status,DeliveryDate,LatestCoordinate', 'a00,SUP-0005,Shipped,,'].join('\n'),
      );
      writeFileSync(
        join(folder, 'supplyShipmentLines.csv'),
        ['ID,ShipmentId,ProductId,Quantity', '1,a00,PART001,40'].join('\n'),
      );
      writeFileSync(
        join(folder, 'suppliers.csv'),
        SUPPLIERS_CSV.replace('Prairie Crunch Snacks', '"Prairie Crunch Snacks, Ltd"'),
      );
      writeFileSync(
        join(folder, 'products.csv'),
        PRODUCTS_CSV.replace('Candy Canes (12 ct)', 'Candy Canes (24 ct)'),
      );
      expect(generate(folder).split('\n')[1]).toBe(
        'DN-PCS-20261211-01,"Prairie Crunch Snacks, Ltd",a00,2026-12-11,PART001,Candy Canes (24 ct),40,pack,2027-06-30',
      );
      // A supplier with no three letters in the script, or none in suppliers.csv, stops it rather than guess.
      writeFileSync(
        join(folder, 'supplyShipments.csv'),
        ['ID,SupplierId,Status,DeliveryDate,LatestCoordinate', 'a00,SUP-0001,Shipped,,'].join('\n'),
      );
      expect(() => execFileSync(process.execPath, [SCRIPT, folder], { stdio: 'pipe' })).toThrow(
        /no three letters/,
      );
      writeFileSync(
        join(folder, 'supplyShipments.csv'),
        ['ID,SupplierId,Status,DeliveryDate,LatestCoordinate', 'a00,SUP-0002,Shipped,,'].join('\n'),
      );
      expect(() => execFileSync(process.execPath, [SCRIPT, folder], { stdio: 'pipe' })).toThrow(
        /not in suppliers\.csv/,
      );
    } finally {
      rmSync(folder, { recursive: true, force: true });
    }
  });

  it("has the header, the judges' shipment on 31 Dec 2028 and a different month end on every note", () => {
    const rows = csvRows(committed);
    expect(rows[0].join(',')).toBe(
      'delivery_note,supplier,shipment_id,delivered_on,part_id,description,quantity,unit,expiry_date',
    );
    const guide = rows.findIndex((r) => r[2] === PHOTO_SHIPMENT);
    // The note's number is its place in the set: shipments in order, a note each, however many lines each note has.
    const place = [...new Set(rows.slice(1).map((r) => r[2]))].indexOf(PHOTO_SHIPMENT) + 1;
    expect(rows[guide]).toEqual([
      `DN-PCS-20261211-${String(place).padStart(2, '0')}`,
      'Prairie Crunch Snacks',
      PHOTO_SHIPMENT,
      '2026-12-11',
      'PART001',
      'Candy Canes (12 ct)',
      '117',
      'pack',
      '2028-12-31',
    ]);
    // One date per note, every line of a note carrying it, and a different date on every note.
    const notes = new Map<string, Set<string>>();
    for (const r of rows.slice(1)) notes.set(r[0], (notes.get(r[0]) ?? new Set()).add(r[8]));
    for (const dated of notes.values()) expect(dated.size).toBe(1);
    const dates = [...notes.values()].map((d) => [...d][0]);
    expect(new Set(dates).size).toBe(dates.length);
    for (const d of dates) {
      expect(d >= '2027-06-30' && d <= '2028-12-31').toBe(true);
      const next = new Date(`${d}T00:00:00Z`);
      next.setUTCDate(next.getUTCDate() + 1);
      expect(next.getUTCDate()).toBe(1);
    }
  });

  it('fills every line of a shipment with several ingredients from its sample note', () => {
    const rows = csvRows(committed).slice(1);
    const ids = [...new Set(rows.map((r) => r[2]))];
    expect(ids).toHaveLength(10);
    const several = ids.filter((id) => rows.filter((r) => r[2] === id).length > 1);
    expect(several.length).toBeGreaterThan(0);
    for (const id of several) {
      const shipped = rows.filter((r) => r[2] === id).map((r) => ({ partId: r[4], quantity: Number(r[6]) }));
      expect(readNote(sampleNote(id)!, id, shipped).map((l) => l.partId)).toEqual(
        shipped.map((l) => l.partId),
      );
    }
  });

  it("is the page's copy, byte for byte", () => {
    expect(readFileSync(join(__dirname, 'delivery-notes.csv'), 'utf8')).toBe(committed);
  });

  // Where the contest's data files are fetched (the page's checks fetch them first), the whole file is compared.
  it.runIf(existsSync(join(DATA, 'supplyShipments.csv')))("is the script's output, byte for byte", () => {
    expect(generate(DATA)).toBe(committed);
  });
});
