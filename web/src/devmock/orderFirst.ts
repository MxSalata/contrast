// What if this order went first (GET /orders/{orderId}/first) in the mock. The mock plans nothing, so it answers from
// orderFirst.json: what a real start of the instance answered on the Friday data for six orders (Lakeview Supermarket,
// Main Street Market and Riverbend Pharmacy, due today; Snowcap Outfitters, due the next day; Riverbend Pharmacy, due a
// week later; Hilltop General Store, whose stock expires too soon), each with the mock's own context.
import type { Context } from '@/api/types';
import type { OrderFirstLook } from '@/panels/evidence/firstTypes';
import fixture from './orderFirst.json';

const KEPT = (fixture as unknown as { looks: Omit<OrderFirstLook, 'context'>[] }).looks;

/** The order ids the mock holds a look for. */
export const lookOrders = (): string[] => KEPT.map((l) => l.order.orderId);

export type FirstReply =
  { status: 200; body: OrderFirstLook } | { status: 404; code: string; message: string };

/**
 * The answer for one order: the route's own for an order the mock holds, with the mock's context; an order released in
 * this workspace answers 404 as the route answers it, and any other order 404 with a message that says why.
 */
export function orderFirstReply(orderId: string, context: Context, released: boolean): FirstReply {
  if (released)
    return {
      status: 404,
      code: 'not_found',
      message: 'This order is released: it no longer waits in the queue.',
    };
  const kept = KEPT.find((l) => l.order.orderId === orderId);
  if (!kept)
    return { status: 404, code: 'not_found', message: 'The development data holds no look for this order.' };
  return { status: 200, body: { context, ...kept } };
}
