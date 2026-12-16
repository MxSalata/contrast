// The short message the reader copies for the call a decision leaves to them: to the receiving dock ("Ask the dock")
// or to the supplier ("Chase the supplier"). Contrast sends it to nobody. Every figure and date in it comes from the
// shortage's answer and the workspace's rules. The shipment is named by its id, as the page names it, and by the
// purchase orders its lines belong to, as the product's data holds them, so the dock and the supplier can find it.
import { cellDate, quantityWithUnit, unitsName } from '@/api/format';

/** The two options whose call the message is for. */
export type BriefOption = 'ask_dock' | 'chase_supplier';

/** The shelf-life rule the plan uses, and the date a lot must last to (or past) to ship on the planning date. */
export interface BriefShelfLife {
  days: number;
  lastDay: 'counts' | 'too_soon';
  keepTo: string;
}

/** What the message says, all of it read from the answer. */
export interface BriefFacts {
  optionId: BriefOption;
  shipmentId: string;
  /** The purchase orders the shipment's lines belong to, each once, in the lines' order; empty where none is named. */
  purchaseOrders: string[];
  supplierName: string;
  /** The units of the short ingredient the shipment carries. */
  quantity: number;
  partName: string;
  /** The arrival the supplier promised, and the one expected. */
  committed: string;
  eta: string;
  /** True when the promised arrival is before the planning date and nothing was received. */
  pastCommitted: boolean;
  /** Given when it matters: orders due now are stopped, and the workspace's rules are read. */
  shelfLife: BriefShelfLife | null;
}

/** The shipment as the page names it: its id's first eight characters. */
export const shipmentName = (shipmentId: string) => `shipment ${shipmentId.slice(0, 8)}`;

/**
 * The purchase orders in words: each by its id's first eight characters, as the page names a shipment, or by the whole
 * id where another order named beside it shares those eight. Empty where there are none.
 */
export function purchaseOrdersName(ids: string[]): string {
  if (ids.length === 0) return '';
  const short = (id: string) =>
    ids.some((o) => o !== id && o.slice(0, 8) === id.slice(0, 8)) ? id : id.slice(0, 8);
  const names = ids.map(short);
  const list =
    names.length === 1 ? names[0] : `${names.slice(0, -1).join(', ')} and ${names[names.length - 1]}`;
  return `${ids.length === 1 ? 'purchase order' : 'purchase orders'} ${list}`;
}

/** The shelf-life rule in words, for the end of a sentence. */
export const shelfLifeRule = (days: number, lastDay: 'counts' | 'too_soon') =>
  `shelf life ${days} days, last day ${lastDay === 'too_soon' ? 'does not count' : 'counts'}`;

/** What the units' expiry date must be for them to ship with today's orders, with the rule it comes from. */
export function expiryLine(s: BriefShelfLife, units: string): string {
  const date = cellDate(s.keepTo);
  const last = s.lastDay === 'too_soon' ? `last past ${date}` : `last to ${date} or later`;
  return `To ship with today's orders the ${units} must ${last} (${shelfLifeRule(s.days, s.lastDay)}).`;
}

/** The message, in two or three short sentences. */
export function briefText(f: BriefFacts): string {
  const orders = purchaseOrdersName(f.purchaseOrders);
  const what = `${shipmentName(f.shipmentId)}${orders ? ` (${orders})` : ''} from ${f.supplierName}`;
  const carries = quantityWithUnit(f.quantity, f.partName);
  const promised = cellDate(f.committed);
  const units = unitsName(f.partName);
  const lines =
    f.optionId === 'ask_dock'
      ? [
          `Has ${what} arrived? It carries ${carries}, expected ${cellDate(f.eta)} and promised by ${promised}.`,
          `If it is in, please check it and tell me the expiry date on the ${units}.`,
        ]
      : f.pastCommitted
        ? [
            `${what.charAt(0).toUpperCase()}${what.slice(1)}, ${carries}, was promised for ${promised} and has not been received.`,
            'When will it arrive?',
          ]
        : [
            `${what.charAt(0).toUpperCase()}${what.slice(1)}, ${carries}, is promised for ${promised}.`,
            'Can you confirm it will arrive by then?',
          ];
  if (f.shelfLife) lines.push(expiryLine(f.shelfLife, units));
  return lines.join(' ');
}

/** The button, named by whom the message is for. */
export const copyFor = (optionId: BriefOption) =>
  optionId === 'ask_dock' ? 'Copy a message for the dock' : 'Copy a message for the supplier';
/** After the press: what happened, and that the page sends nothing itself. */
export const COPIED = 'Copied. Contrast sends nothing: paste it into your own message.';
export const COPY_REFUSED = 'This browser did not let the page copy: select the message below and copy it.';
/** The name of the field that shows the message after the press. */
export const MESSAGE_LABEL = 'The message';
