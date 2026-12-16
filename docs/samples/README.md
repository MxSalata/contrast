# Sample delivery notes

`delivery-notes.csv` is a small synthetic dataset authored for Contrast: the delivery notes a supplier would hand over at the dock with each shipment of candy canes that has not arrived yet. The contest's data lists the shipments but no delivery notes and no expiry dates, so the note numbers, the delivery day and the label dates here are invented by the rule below; the suppliers, shipments and quantities are the contest's own.

The receipt dialog reads this set in the browser, from the page's own copy of it (`web/src/panels/shortage/delivery-notes.csv`, the same bytes, since the page's build reads no file outside `web/`): on a shipment that has a note here it offers "Try the sample note", which fills every line of the form from that shipment's note for the reader to review. Nothing is recorded by reading it.

## What it holds

One note for each undelivered shipment that carries PART001 (Candy Canes) in the contest's `supplyShipments.csv` and `supplyShipmentLines.csv`, in order of shipment id: ten notes. A note has one line for each ingredient its shipment lists, in order of part id, so reading it fills every line of the receipt: 18 lines in all, of which the ten notes' candy canes are ten.

| Column | What it is | Where it comes from |
|---|---|---|
| `delivery_note` | The note's number, `DN-<the supplier's three letters>-20261211-<the note's place, two digits>`, the same on every line of a note | Authored |
| `supplier` | The supplier's name | The contest's data |
| `shipment_id` | The shipment the note belongs to | The contest's data |
| `delivered_on` | The day it is delivered: 2026-12-11, the planning date | Authored |
| `part_id` | The ingredient, such as `PART001` | The contest's data |
| `description` | The ingredient's name, such as `Candy Canes (12 ct)` | The contest's data |
| `quantity` | The units of that ingredient the shipment lists | The contest's data |
| `unit` | `pack` where the name gives a count, such as `(12 ct)`; otherwise `unit` | Authored |
| `expiry_date` | The date on the packs' labels | Authored, by the rule below |

## The rule for the label dates

Every note carries a different date, the same on each of its lines, each the last day of a month between 30 Jun 2027 and 31 Dec 2028. In order of shipment id, the first note carries 30 Jun 2027 and each next note the last day of the following month, except the note of shipment `a91f55ee-528e-43a5-9dfc-97b445ea05e6` (Prairie Crunch Snacks, 117 packs), which carries 31 Dec 2028: the date the judges' guide enters for that shipment, so the sample note and a reader who types the guide's date see the same figures. Every one of these dates keeps long enough for every order waiting for candy canes on the supplied Friday (the latest any of them needs is 15 Feb 2027).

## Making it again

From the repository's root, once the contest's data files are in `data/dataset` (the image build fetches them, or `python3 python/contrast_dataset/fetch.py data/dataset --route hand`):

```
node web/scripts/delivery-notes.mjs data/dataset --write
```

The script needs nothing but Node.js. It writes this file and the page's copy, byte for byte the same, and without `--write` prints the file instead. The page's unit tests hold the two files equal and, whenever the data files are present, compare them with the script's output.
