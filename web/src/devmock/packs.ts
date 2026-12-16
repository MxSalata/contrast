// How many packs are enough (GET /shortages/{episodeId}/packs) in the mock. The mock plans nothing, so it answers from
// packs.json: what a real start of the instance answered on the Friday data for the late 440 packs and for the 117 packs
// expected today (every quantity's figures whole; the orders at the quantities kept there, their lists cut as the
// file's own counts say).
import type { Context, PacksAt, ShortagePacks } from '@/api/types';
import fixture from './packs.json';

type Kept = { packs: ShortagePacks['packs']; order: ShortagePacks['order']; at: PacksAt[] };
const KEPT = (fixture as unknown as { shipments: Kept[] }).shipments;

/** The quantities whose orders the mock holds, for each shipment it holds. */
export const keptQuantities = (shipmentId: string): number[] =>
  KEPT.find((k) => k.packs.shipmentId === shipmentId)?.at.map((a) => a.quantity) ?? [];

export type PacksReply =
  | { status: 200; body: ShortagePacks }
  | { status: 400 | 404; code: string; message: string; details?: object };

/**
 * The answer to one request: as the route answers it for the shipments the mock holds; a shipment received in this
 * workspace is refused as the route refuses it, and any other shipment, or a quantity whose orders the mock does not
 * hold, answers 404 with a message that says why.
 */
export function packsReply(
  params: URLSearchParams,
  context: Context,
  received: ReadonlySet<string>,
): PacksReply {
  const shipmentId = params.get('shipmentId') ?? '';
  const kept = KEPT.find((k) => k.packs.shipmentId === shipmentId);
  if (!shipmentId)
    return {
      status: 400,
      code: 'bad_request',
      message: 'shipmentId is required.',
      details: { field: 'shipmentId', reason: 'required' },
    };
  if (received.has(shipmentId))
    return {
      status: 400,
      code: 'bad_request',
      message: 'This shipment is not on its way.',
      details: { field: 'shipmentId', reason: 'out_of_range' },
    };
  if (!kept)
    return { status: 404, code: 'not_found', message: 'The mock holds no answer for this shipment.' };
  const asked = params.get('quantity');
  if (asked !== null && !/^\d+$/.test(asked))
    return {
      status: 400,
      code: 'bad_request',
      message: 'quantity is not a whole number.',
      details: { field: 'quantity', reason: 'malformed' },
    };
  const quantity = asked === null ? null : Number(asked);
  if (quantity !== null && quantity > kept.packs.fullQuantity)
    return {
      status: 400,
      code: 'bad_request',
      message: 'quantity is more than the shipment carries.',
      details: { field: 'quantity', reason: 'out_of_range' },
    };
  const orderId = params.get('orderId');
  const order = orderId
    ? kept.order && kept.order.orderId === orderId
      ? kept.order
      : { orderId, position: null, customerName: null, fewest: null, readyFrom: null }
    : null;
  const wanted = quantity ?? order?.fewest ?? kept.packs.fullQuantity;
  const at = kept.at.find((a) => a.quantity === wanted);
  if (!at)
    return {
      status: 404,
      code: 'not_found',
      message: `The mock holds the orders at ${keptQuantities(shipmentId).join(', ')} only.`,
    };
  return { status: 200, body: { context, packs: kept.packs, order, at } };
}
