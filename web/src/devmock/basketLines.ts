// The baskets each open order still holds, read from the supplied order lines and shipment lines, so the mock's
// packing list can name them: an order line's remaining quantity is what it ordered less what its shipments carried,
// and only lines with something remaining are listed, in line order. The names come from the supplied products.
import productsText from '../../../data/dataset/products.csv?raw';
import orderLinesText from '../../../data/dataset/salesOrderLines.csv?raw';
import shipmentLinesText from '../../../data/dataset/salesShipmentLines.csv?raw';

/** One kind of basket in an order: its id, its name and how many of it the order still holds. */
export interface MockBasketLine {
  basketId: string;
  basketName: string;
  quantity: number;
}

/** The rows of a supplied file as records by its header's names. The files hold no quoted commas. */
function rows(text: string): Record<string, string>[] {
  const [head, ...lines] = text.split(/\r?\n/).filter((l) => l.trim() !== '');
  const names = head.split(',');
  return lines.map((line) => {
    const cells = line.split(',');
    return Object.fromEntries(names.map((n, i) => [n, cells[i] ?? '']));
  });
}

let byOrder: Map<string, MockBasketLine[]> | null = null;

function build(): Map<string, MockBasketLine[]> {
  const names = new Map(rows(productsText).map((p) => [p.ID, p.Name]));
  const shipped = new Map<string, number>();
  for (const l of rows(shipmentLinesText))
    shipped.set(l.OrderLineId, (shipped.get(l.OrderLineId) ?? 0) + Number(l.Quantity));
  const lines = rows(orderLinesText).sort((a, b) => Number(a.lineNumber) - Number(b.lineNumber));
  const out = new Map<string, MockBasketLine[]>();
  for (const l of lines) {
    const quantity = Number(l.Quantity) - (shipped.get(l.ID) ?? 0);
    if (quantity <= 0) continue;
    const list = out.get(l.OrderId) ?? [];
    list.push({ basketId: l.ProductId, basketName: names.get(l.ProductId) ?? l.ProductId, quantity });
    out.set(l.OrderId, list);
  }
  return out;
}

/** The order's remaining basket lines, in line order; empty for an order the files do not hold. */
export function basketLinesOf(orderId: string): MockBasketLine[] {
  byOrder ??= build();
  return byOrder.get(orderId) ?? [];
}
