// GET /days/next on the untouched data: the reference's Friday and its Monday with nothing received, as the instance
// answers on a fresh start. The development mock answers with it, and the page's tests build their answer from it.
import extrasText from '../../../tests/reference/extras.json?raw';
import type { DayAheadResponse } from '@/api/types';

type Cell = { orders: number };
type Groups = Record<string, Record<string, Cell>>;
const extras = JSON.parse(extrasText) as {
  meta: { planningDate: string; mondayPlanningDate: string };
  fridayStatesByDueGroup: Groups;
  mondayNothingReceived: {
    statesByDueGroup: Groups;
    shortParts: { part: string; name: string }[];
    againstFriday: {
      orders: { orderId: string; position: number; from: string; to: string; blockingParts: string[] }[];
    };
  };
};

/** One day's row as the reference counts it: the orders overdue or due that day, by state. */
function dueOn(date: string, groups: Groups): DayAheadResponse['today'] {
  const sum = (state: string) => groups.overdue[state].orders + groups.today[state].orders;
  const states = ['ready', 'short', 'no_lasting_stock', 'released'];
  return {
    date,
    due: states.reduce((n, s) => n + sum(s), 0),
    ready: sum('ready'),
    short: sum('short'),
    noLastingStock: sum('no_lasting_stock'),
    released: sum('released'),
  };
}

/** The answer GET /days/next gives on the untouched data, built from the reference's Friday and Monday. */
export function dayAheadReference(context: DayAheadResponse['context']): DayAheadResponse {
  const monday = extras.mondayNothingReceived;
  const lost = monday.againstFriday.orders
    .filter((o) => o.from === 'ready' && o.to === 'short')
    .sort((a, b) => a.position - b.position);
  const names = new Map(monday.shortParts.map((p) => [p.part, p.name]));
  const byPart = new Map<string, number>();
  for (const o of lost) for (const p of o.blockingParts) byPart.set(p, (byPart.get(p) ?? 0) + 1);
  return {
    context,
    today: dueOn(extras.meta.planningDate, extras.fridayStatesByDueGroup),
    next: dueOn(extras.meta.mondayPlanningDate, monday.statesByDueGroup),
    becomeShort: {
      orders: lost.length,
      orderIds: lost.map((o) => o.orderId),
      parts: [...byPart].map(([partId, orders]) => ({
        partId,
        partName: names.get(partId) ?? partId,
        orders,
      })),
    },
    recorded: false,
  };
}
