import { clockSeconds, zoneName } from '@/api/format';
import type { InboundView, ScoRunAnswer, ScoRunRow } from '@/api/types';
import * as W from './scoWords';

/**
 * What the panel of the deliveries tried in Supply Chain Orchestrator shows: nothing (`off`); the button (`idle`); the
 * product's run for the untouched snapshot with a button for the reader's own (`base`); a run waiting in the product's
 * queue (`queued`) or running (`running`); a complete run whose every changed order matches Contrast's plan
 * (`complete-same`), whose counts match where the orders were not compared (`complete-counts`), or that differs in a
 * row (`differs`); a run that did not complete (`failed`); a run made before the reader's release, receipt or reset
 * (`stale`); and the product busy with other runs (`busy`).
 */
export type ScoView =
  | 'off'
  | 'idle'
  | 'base'
  | 'queued'
  | 'running'
  | 'complete-same'
  | 'complete-counts'
  | 'differs'
  | 'failed'
  | 'stale'
  | 'busy';

/**
 * The view of an answer of the run's routes. `refusedBusy` is the last press refused with 503 product_busy; the answer
 * itself says busy with `cannotStart` when the reader has no run of this generation to show instead.
 */
export function scoViewOf(answer: ScoRunAnswer | undefined, refusedBusy = false): ScoView {
  if (!answer || answer.state === 'off') return 'off';
  const run = answer.run;
  const ownNow = !!run && run.generation === answer.context.generation && !answer.stale;
  if (refusedBusy || (answer.cannotStart === 'busy' && !ownNow)) return 'busy';
  if (!run) return answer.baseRun?.state === 'complete' ? 'base' : 'idle';
  // A run that ended without its figures says why, even when a reset or a new plan came after it: only a complete
  // run is shown as made before them.
  if (run.state === 'failed' || run.state === 'retired') return 'failed';
  if (answer.stale) return 'stale';
  switch (run.state) {
    case 'requested':
    case 'queued':
      return 'queued';
    case 'running':
      return 'running';
    default:
      return run.agreement === 'differs'
        ? 'differs'
        : run.agreement === 'same_orders'
          ? 'complete-same'
          : 'complete-counts';
  }
}

/** Whether a view shows a complete run's table with its sentences under it. */
export const showsResult = (view: ScoView): boolean =>
  view === 'complete-same' || view === 'complete-counts' || view === 'differs' || view === 'stale';

/** When the run was read or made, to the second, with the zone's short name: "14:02:18 GMT". */
export const scoTime = (instant: string, timeZone: string) =>
  `${clockSeconds(instant, timeZone)} ${zoneName(instant, timeZone)}`;

/** A row's name as the table above names its delivery; the neither row's own name. */
export function rowName(row: ScoRunRow, ships: InboundView[], names: string[]): string {
  if (row.role === 'neither' || !row.shipmentId) return W.ROW_NEITHER;
  const at = ships.findIndex((s) => s.shipmentId === row.shipmentId);
  return at >= 0 && names[at] ? names[at] : row.shipmentId;
}

/** A row's test id ending: its shipment's id, or `neither`. */
export const rowKey = (row: ScoRunRow) =>
  row.role === 'neither' || !row.shipmentId ? 'neither' : row.shipmentId;
