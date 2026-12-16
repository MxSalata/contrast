// The answer of GET /orders/{orderId}/first, as docs/api/openapi.yaml describes it (schema OrderFirst).
import type { Context, DueGroup, OrderState, PartRef } from '@/api/types';
import type { LastDay, PRIORITY_WORDS } from '@/api/words';

/** One order of the look's lists, as the current plan places it. */
export type FirstListOrder = {
  orderId: string;
  position: number;
  customerName: string;
  committedShipDate: string;
  dueGroup: DueGroup;
  remainingBaskets: number;
  shortOf: PartRef[];
};

/** A list cut at listLimit: the orders named, how many in all, and how many are not named. */
export type FirstList = { total: number; orders: FirstListOrder[]; more: number };

/** The ready orders of a plan, their baskets, and the open orders due now that are ready. */
export type ReadyCounts = { orders: number; baskets: number; dueNow: number; dueNowReady: number };

/** The order put first, as the current plan has it and as it would be. */
export type OrderFirstOrder = {
  orderId: string;
  customerName: string;
  position: number;
  positionFirst: number;
  committedShipDate: string;
  shipDateForPlanning: string;
  boundary: string;
  dueGroup: DueGroup;
  remainingBaskets: number;
  state: OrderState;
  stateFirst: OrderState;
  helps: boolean;
  keepsShipDate: boolean;
  shortOf: PartRef[];
};

export type OrderFirstLook = {
  context: Context;
  rulesInForce: {
    priorityRule: keyof typeof PRIORITY_WORDS;
    shelfLifeDays: number;
    planningDate: string;
    shelfLifeLastDay: LastDay;
  };
  order: OrderFirstOrder;
  ordersGained: number;
  gainedDueNow: number;
  basketsGained: number;
  ordersLost: number;
  lostDueNow: number;
  basketsLost: number;
  netOrders: number;
  netBaskets: number;
  otherChanged: number;
  readyBefore: ReadyCounts;
  readyAfter: ReadyCounts;
  gained: FirstList;
  lost: FirstList;
  recorded: false;
};
