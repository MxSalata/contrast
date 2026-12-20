// The development mock's runs of a shortage's deliveries in Supply Chain Orchestrator's Scenario Analysis (POST
// /shortages/{episodeId}/sco-runs and GET .../sco-runs/latest). The mock runs no product: a run is requested, waits in
// the queue, runs, and ends as the test's options say, with the figures of each delivery's own effect in the shortage's
// answer on both sides (the run's and Contrast's), so the page can be worked on and tested without an instance.
import type {
  Context,
  InboundView,
  ScoFigures,
  ScoRun,
  ScoRunAnswer,
  ScoRunRow,
  ShortageDetail,
} from '@/api/types';

export interface ScoMockOptions {
  /**
   * How a run ends: `same` (every changed order matches; the default), `counts` (the counts match, no order ids were
   * noted), `differs` (the second delivery's run makes one more order short), `failed` (the product reported the run as
   * failed), `row-failed` (the second delivery is missing from the report, as a delivery of several ingredients is when
   * the run is set to try single-ingredient deliveries).
   */
  outcome?: 'same' | 'counts' | 'differs' | 'failed' | 'row-failed';
  /** How long a run stays queued, and then running, in milliseconds. Default 1500. */
  stepMs?: number;
  /** The product's run for the untouched snapshot, offered while the workspace has no run of its own. */
  baseRun?: boolean;
  /** Every press answers 503 product_busy. */
  busy?: boolean;
  /** The wait a busy answer names, in seconds (Retry-After). Default 15. */
  busyRetryAfter?: number;
  /** The product does not answer the reads of a run still going: the last stored read stands. */
  notAnswering?: boolean;
  /** The shortage starts with a complete run made before the workspace's reset, or before its latest plan. */
  staleRun?: 'reset' | 'plan_changed';
}

/** The candy canes' two deliveries in the table on the supplied data: today's 117 packs and the late 440. */
const STORY_PAIR = ['a91f55ee-528e-43a5-9dfc-97b445ea05e6', 'd9882c88-e199-4d8b-a7c6-42243814230c'];

/** The order the `differs` outcome's run makes short and Contrast's plan does not. */
export const DIFFERING_ORDER = '0d1ffe25-7a3c-4c0e-9e51-3f2b6d8a4c10';

/** One run the mock keeps, per shortage. */
interface MockRun {
  runId: string;
  uid: string;
  shipmentIds: string[];
  requestedAt: number;
  generation: number;
  planId: string;
  kind: 'own' | 'base';
}

const iso = (ms: number) => new Date(ms).toISOString().replace(/\.\d{3}Z$/, 'Z');
const productUid = (h: string) =>
  [h.slice(0, 8), h.slice(8, 12), h.slice(12, 16), h.slice(16, 20), h.slice(20, 32)].join('-');

const hex = (n: number, seed: number) => {
  let out = '';
  let x = seed;
  while (out.length < n) {
    x = (x * 1103515245 + 12345) % 2147483648;
    out += (x % 16).toString(16);
  }
  return out;
};

/** A delivery's figures from its own effect in the shortage's answer: the orders it makes ready and makes short. */
function figuresOf(ship: InboundView | undefined): ScoFigures {
  const e = ship?.whatItFrees;
  return {
    ordersMadeReady: e?.ordersGained ?? 0,
    readyOrdersMadeShort: e?.ordersLost ?? 0,
    // The shortage's answer lists the orders a delivery makes short, not those it makes ready.
    madeReadyOrderIds: [],
    madeShortOrderIds: e?.lostOrders?.orders.map((o) => o.orderId) ?? [],
  };
}

/** What the mock reads of a shortage's answer: its context, its id and its deliveries. */
type Detail = Pick<ShortageDetail, 'context' | 'shortage'> & { evidence: { inbound: InboundView[] } };

const NONE: ScoFigures = {
  ordersMadeReady: 0,
  readyOrdersMadeShort: 0,
  madeReadyOrderIds: [],
  madeShortOrderIds: [],
};

export function createScoRuns(options: ScoMockOptions | undefined, now: () => number) {
  const stepMs = options?.stepMs ?? 1500;
  const outcome = options?.outcome ?? 'same';
  const runs = new Map<string, MockRun>();
  let made = 0;

  function newRun(kind: 'own' | 'base', shipmentIds: string[], context: Context, at = now()): MockRun {
    made += 1;
    return {
      runId: `sr-${context.generation}-${hex(12, made)}`,
      // The product names a run with an id of its own, whatever id the run's request carried.
      uid: productUid(hex(32, made + 7).toUpperCase()),
      shipmentIds,
      requestedAt: at,
      generation: context.generation,
      planId: context.planId,
      kind,
    };
  }

  /** The run as the routes give it, at this moment. */
  function view(r: MockRun, detail: Detail): ScoRun {
    const age = now() - r.requestedAt;
    const done = r.kind === 'base' || age >= 2 * stepMs;
    const going = done ? null : age < stepMs ? 'queued' : 'running';
    const failed = done && r.kind === 'own' && outcome === 'failed';
    const state: ScoRun['state'] = going ?? (failed ? 'failed' : 'complete');
    const complete = state === 'complete';
    const inbound = detail.evidence.inbound;
    const ended = r.requestedAt + 2 * stepMs;
    const rows: ScoRunRow[] = r.shipmentIds.map((id, i): ScoRunRow => {
      const plan = figuresOf(inbound.find((s) => s.shipmentId === id));
      const left = r.kind === 'own' && outcome === 'row-failed' && i === 1;
      let run: ScoFigures | null = complete && !left ? { ...plan, recommended: false } : null;
      if (run && r.kind === 'own' && outcome === 'differs' && i === 1)
        run = {
          ...run,
          readyOrdersMadeShort: (run.readyOrdersMadeShort ?? 0) + 1,
          madeShortOrderIds: [...(run.madeShortOrderIds ?? []), DIFFERING_ORDER],
        };
      if (run && outcome === 'counts' && r.kind === 'own')
        run = { ...run, madeReadyOrderIds: [], madeShortOrderIds: [] };
      const differs = !!run && run.readyOrdersMadeShort !== plan.readyOrdersMadeShort;
      return {
        role: 'receive',
        shipmentId: id,
        snapshotId: complete ? `${hex(8, i + 3).toUpperCase()}-SNAP` : null,
        failure: left
          ? { code: 'multi_part', text: 'This delivery carries more than one ingredient.' }
          : null,
        received:
          complete && !left
            ? (inbound.find((s) => s.shipmentId === id)?.lines ?? []).map((l, n) => ({
                lotUid: `sam-${hex(8, n + i * 10 + 1)}`,
                partId: l.partId,
                quantity: l.quantity,
                expiry: '2027-01-28 09:56:00',
              }))
            : [],
        run,
        contrast: plan,
        agreement: !run
          ? null
          : differs
            ? 'differs'
            : outcome === 'counts' && r.kind === 'own'
              ? 'same_counts'
              : 'same_orders',
        difference: differs ? { code: 'orders', firstOrderId: DIFFERING_ORDER } : null,
      };
    });
    // The run recommends the delivery with the fewest ready orders made short, then the most made ready.
    const tried = rows.filter((x) => x.run);
    const best = tried.reduce<ScoRunRow | null>((a, x) => {
      if (!a) return x;
      const [as, xs] = [a.run!.readyOrdersMadeShort ?? 0, x.run!.readyOrdersMadeShort ?? 0];
      if (xs !== as) return xs < as ? x : a;
      return (x.run!.ordersMadeReady ?? 0) > (a.run!.ordersMadeReady ?? 0) ? x : a;
    }, null);
    // Receiving neither makes nothing short: it wins over a delivery that makes a ready order short.
    const neitherWins = complete && (!best || (best.run!.readyOrdersMadeShort ?? 0) > 0);
    if (best?.run && !neitherWins) best.run.recommended = true;
    rows.push({
      role: 'neither',
      shipmentId: null,
      snapshotId: complete ? 'HOLD-SNAP' : null,
      failure: null,
      received: [],
      run: complete ? { ...NONE, recommended: neitherWins } : null,
      contrast: NONE,
      agreement: complete ? 'same_orders' : null,
      difference: null,
    });
    // As the API says it: by the deliveries' rows, and null when a delivery was not tried or not compared.
    const receives = rows.filter((x) => x.role === 'receive');
    const agreement = !complete
      ? null
      : receives.some((x) => x.agreement === 'differs')
        ? 'differs'
        : receives.some((x) => x.agreement === null)
          ? null
          : receives.every((x) => x.agreement === 'same_orders')
            ? 'same_orders'
            : 'same_counts';
    return {
      runId: r.runId,
      productRunUid: r.uid,
      templateName: 'ContrastDeliveries',
      kind: r.kind,
      state,
      productStatus:
        state === 'queued' ? 'Created' : state === 'running' ? 'In Progress' : failed ? null : 'Complete',
      requestedAt: iso(r.requestedAt),
      startedAt: age >= stepMs || done ? iso(r.requestedAt + stepMs) : null,
      endedAt: done ? iso(ended) : null,
      readAt: iso(options?.notAnswering && !done ? r.requestedAt : now()),
      elapsedSeconds: Math.round((done ? ended - r.requestedAt : age) / 1000),
      generation: r.generation,
      planId: r.planId,
      failure: failed ? { code: 'product_failed', text: 'The product reported the run as failed.' } : null,
      rows,
      agreement,
      recommendedShipmentId: complete && best && !neitherWins ? best.shipmentId : null,
      orderIdsCompared: complete && outcome !== 'counts',
    };
  }

  /**
   * The shipments of the base run: the two the candy canes' table shows on the supplied data (today's 117 packs, then the
   * late 440), else the shortage's first two.
   */
  function pairOf(detail: Detail): string[] {
    const ids = detail.evidence.inbound.map((s) => s.shipmentId);
    const story = STORY_PAIR.filter((id) => ids.includes(id));
    return story.length === 2 ? story : ids.slice(0, 2);
  }

  function answer(detail: Detail): ScoRunAnswer {
    const context = detail.context;
    let own = runs.get(detail.shortage.episodeId) ?? null;
    if (!own && options?.staleRun) {
      const c = detail.context;
      own = newRun('own', pairOf(detail), c, now() - 60_000);
      if (options.staleRun === 'reset') own.generation = c.generation - 1;
      else own.planId = `pl-${c.generation}-0`;
      runs.set(detail.shortage.episodeId, own);
    }
    const run = own ? view(own, detail) : null;
    const going = !!run && ['requested', 'queued', 'running'].includes(run.state);
    const base = options?.baseRun
      ? view(newRun('base', pairOf(detail), context, now() - 60_000), detail)
      : null;
    const stale = !!own && (own.generation !== context.generation || own.planId !== context.planId);
    return {
      context,
      state: run ? run.state : 'idle',
      stale,
      staleReason: !own || !stale ? null : own.generation !== context.generation ? 'reset' : 'plan_changed',
      untouched: context.planRevision === 1,
      canStart: !going,
      // A busy product is met at the press (503 product_busy), as when other workspaces fill the cap meanwhile.
      cannotStart: going ? 'active' : null,
      productAnswered: !(options?.notAnswering && going),
      run,
      baseRun: run ? null : base,
    };
  }

  /** POST: the checks the route makes that the page can meet, then the run requested. */
  function start(
    detail: Detail,
    body: { shipmentIds?: unknown },
  ): { status: number; body: unknown; code?: string; message?: string; retryAfter?: number } {
    const ids = body.shipmentIds;
    if (!Array.isArray(ids) || ids.length < 1 || ids.length > 2 || ids.some((x) => typeof x !== 'string'))
      return {
        status: 400,
        body: null,
        code: 'bad_request',
        message: 'shipmentIds must name one or two shipments.',
      };
    const known = new Set(detail.evidence.inbound.map((s) => s.shipmentId));
    if (ids.some((x) => !known.has(x as string)))
      return {
        status: 404,
        body: null,
        code: 'not_found',
        message: 'That delivery is not on its way for this shortage.',
      };
    const current = runs.get(detail.shortage.episodeId);
    if (current && ['queued', 'running'].includes(view(current, detail).state))
      return {
        status: 409,
        body: null,
        code: 'run_active',
        message: 'A run for this workspace is still going; its result will show here.',
      };
    if (options?.busy)
      return {
        status: 503,
        body: null,
        code: 'product_busy',
        message: 'Supply Chain Orchestrator is busy; try again in a moment.',
        retryAfter: options.busyRetryAfter ?? 15,
      };
    runs.set(detail.shortage.episodeId, newRun('own', ids as string[], detail.context));
    const a = answer(detail);
    return {
      status: 202,
      body: { ...a, state: 'requested', run: a.run && { ...a.run, state: 'requested' } },
    };
  }

  return { answer, start };
}
