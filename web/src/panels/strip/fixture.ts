// The strip's local fixture: the board's four figures and the workspace's rules and humidity as the routes send them,
// built from the reference outputs by key (tests/reference). The reference computes no humidity, so the replay's own
// figures are written here as data/weather/fixture.json states them (its windows and its expected block). The list of
// late deliveries is built from the reference's supplier rows by the list's own rule: late is delivered less on time,
// ranked by the share late against the promised date as an exact fraction, most often late first, ties by supplier id.
// Only the strip's tests and its test page read this file.
import type { Percent, WorkspaceInfo } from '@/api/types';
import boardText from '../../../../tests/reference/board.json?raw';
import extrasText from '../../../../tests/reference/extras.json?raw';
import locationsText from '../../../../data/dataset/locations.csv?raw';
import weatherText from '../../../../data/weather/fixture.json?raw';
import { weatherFixture } from '../humidity/replay';
import type { BoardFigures, DashboardTarget } from './boardFigures';
import type { HumidityStatus, StripFigure, SupplierLate, SuppliersList } from './figures';
import type { HumidityPanelLink } from './Strip';
import type { ProductRead } from './words';

interface RefSupplierRow {
  supplierId: string;
  supplier: string;
  delivered: number;
  onTimeVsRequested: number;
  onTimeVsCommitted: number;
  pctVsRequested: number;
  pctVsCommitted: number;
}

export const board = JSON.parse(boardText) as {
  planningDate: string;
  summary: { V2: { open: number } };
  parts: { part: string; onHand: number }[];
  suppliers: RefSupplierRow[];
  suppliersDateRange: [string, string];
  inbound: { supplierId: string; pastCommitted: boolean }[];
};
export const extras = JSON.parse(extrasText) as {
  meta: { shelfLifeDays: number };
  fridayStrip: {
    planningDate: string;
    supplier_on_time: { formulaId: string; numerator: number; denominator: number; secondNumerator: number };
    stock_inside_window: { formulaId: string; value: number; lots: number; to: string };
    orders_past_committed: { formulaId: string; value: number };
  };
};
/** The replayed weather file's windows and expected damp spell (data/weather/fixture.json). */
export const weather = {
  recordedWindowUtc: { first: '2026-11-13T14:00:00Z', last: '2026-11-15T13:00:00Z' },
  shownAsUtc: { first: '2026-12-09T14:00:00Z', last: '2026-12-11T13:00:00Z' },
  expected: {
    with: { CONTRAST_HUMIDITY_THRESHOLD_PCT: 80, CONTRAST_HUMIDITY_MIN_HOURS: 3 },
    exposureEpisodes: [
      {
        id: 'ex-fixture-2026121103',
        firstHourAt: '2026-12-11T03:00:00Z',
        lastHourAt: '2026-12-11T13:00:00Z',
        hours: 11,
        peakPct: 86,
      },
    ],
  },
};

export const PLAN_ID = 'pl-1-1';
export const CALCULATED_AT = '2026-12-11T18:59:00Z';
export const TIME_ZONE = 'America/New_York';
export const BI_ADDRESS =
  '/contrast/bi/_DeepSee.UserPortal.DashboardViewer.zen?DASHBOARD=Contrast/Warehouse.dashboard';

const tenths = (n: number, d: number): number | null =>
  d === 0 ? null : Math.floor((2000 * n + d) / (2 * d));
const pct = (n: number, d: number): Percent => ({ numerator: n, denominator: d, tenths: tenths(n, d) });

function lateRow(r: RefSupplierRow, rank: number | null): SupplierLate {
  // The undelivered shipments of the row's supplier, or every one of them on the row of all suppliers.
  const onTheWay = board.inbound.filter((x) => rank === null || x.supplierId === r.supplierId);
  return {
    rank,
    supplierId: rank === null ? null : r.supplierId,
    supplierName: r.supplier,
    delivered: r.delivered,
    lateCommitted: pct(r.delivered - r.onTimeVsCommitted, r.delivered),
    lateRequested: pct(r.delivered - r.onTimeVsRequested, r.delivered),
    inTransit: onTheWay.length,
    overdueShipments: onTheWay.filter((x) => x.pastCommitted).length,
  };
}

/** The list of late deliveries by supplier, by its rule, from the reference's supplier rows. */
export function suppliersList(): SuppliersList {
  const all = board.suppliers.find((s) => s.supplierId === 'ALL') as RefSupplierRow;
  const late = (s: RefSupplierRow) => s.delivered - s.onTimeVsCommitted;
  const rows = board.suppliers
    .filter((s) => s.supplierId !== 'ALL' && s.delivered > 0)
    .sort(
      (a, b) =>
        late(b) * a.delivered - late(a) * b.delivered ||
        (a.supplierId < b.supplierId ? -1 : a.supplierId > b.supplierId ? 1 : 0),
    )
    .map((s, i) => lateRow(s, i + 1));
  const allLate = late(all);
  return {
    ranking: 'late_committed_share',
    dateRange: [...board.suppliersDateRange],
    rule: 'same_day_on_time',
    rows,
    all: lateRow(all, null),
    allLateInTen: Math.floor((20 * allLate + all.delivered) / (2 * all.delivered)),
  };
}

/** Supply Chain Orchestrator's own figure for a pair: the percentage rounded up to a whole number, read at a time. */
export const productRead = (numerator: number, denominator: number, readAt = CALCULATED_AT): ProductRead => ({
  value: Math.ceil((100 * numerator) / denominator),
  readAt,
  reason: null,
});

/** Every unit in stock on the snapshot: the units of every ingredient's lots, by the reference's parts. */
export const ON_HAND = board.parts.reduce((sum, p) => sum + p.onHand, 0);
/** Every open order of the plan on the snapshot. */
export const OPEN_ORDERS = board.summary.V2.open;

export interface FixtureOptions {
  /** The list of late deliveries; null as before it is built. */
  bySupplier?: SuppliersList | null;
  /** Supply Chain Orchestrator's two figures; leave out for an answer that does not carry them. */
  product?: { promised: ProductRead; asked: ProductRead } | 'absent';
  /** The lot count and its date; null for a plan stored before the count was kept. */
  lots?: null;
  /** The plan of the stock and orders figures; another than the board's marks them older. */
  planId?: string;
  /** Hours of the newest damp spell; null when no reading is stored. */
  humidityHours?: number | null;
  /** false: the stock figure without the units in stock, as a route before it sent them. */
  stockWhole?: false;
  /** null: a board answer without the count of open orders. */
  openOrders?: null;
}

/** The four figures, as GET /board sends them on the Friday snapshot. */
export function figures(options: FixtureOptions = {}): StripFigure[] {
  const strip = extras.fridayStrip;
  const s = strip.supplier_on_time;
  const planId = options.planId ?? PLAN_ID;
  const episode = weather.expected.exposureEpisodes[0];
  const product =
    options.product === 'absent'
      ? undefined
      : (options.product ?? {
          promised: productRead(s.secondNumerator, s.denominator),
          asked: productRead(s.numerator, s.denominator),
        });
  const blank = {
    numerator: null,
    denominator: null,
    tenths: null,
    value: null,
    secondary: null,
    bySupplier: null,
    lots: null,
    lotsExpireBy: null,
    calculatedAt: CALCULATED_AT,
    source: 'ours' as const,
  };
  const lots =
    options.lots === null
      ? { lots: null, lotsExpireBy: null }
      : { lots: strip.stock_inside_window.lots, lotsExpireBy: strip.stock_inside_window.to };
  return [
    {
      ...blank,
      id: 'supplier_on_time',
      label: 'Suppliers on time',
      numerator: s.numerator,
      denominator: s.denominator,
      tenths: tenths(s.numerator, s.denominator),
      unit: 'percent',
      formulaId: 'supplier_on_time_v1',
      formula: 'Delivered shipments delivered on or before the target date, over delivered shipments',
      planId: null,
      secondary: {
        label: 'Supplier on time (committed date)',
        ...pct(s.secondNumerator, s.denominator),
        ...(product ? { product: product.promised } : {}),
      } as StripFigure['secondary'],
      bySupplier: options.bySupplier === undefined ? suppliersList() : options.bySupplier,
      ...(product ? { product: product.asked } : {}),
    },
    {
      ...blank,
      id: 'stock_inside_window',
      label: 'Stock too close to expiry to ship',
      value: strip.stock_inside_window.value,
      // The same units over every unit in stock, as the route sends them.
      ...(options.stockWhole === false ? {} : pct(strip.stock_inside_window.value, ON_HAND)),
      unit: 'units',
      formulaId: 'stock_inside_window_v1',
      formula: `Units whose expiry date is from the planning date to the day before the planning date plus ${extras.meta.shelfLifeDays} days`,
      planId,
      ...lots,
    },
    {
      ...blank,
      id: 'orders_past_committed',
      label: 'Orders past their ship date',
      value: strip.orders_past_committed.value,
      unit: 'orders',
      formulaId: 'orders_past_committed_v1',
      formula: 'Open orders whose committed ship date is before the planning date',
      planId,
    },
    {
      ...blank,
      id: 'humidity',
      label: 'Humidity',
      value: options.humidityHours === undefined ? episode.hours : options.humidityHours,
      unit: 'hours',
      formulaId: 'humidity_v1',
      formula:
        options.humidityHours === null
          ? 'no readings'
          : `Hours of the newest exposure episode (${episode.id})`,
      planId: null,
    },
  ];
}

/** The weather status of the replay, as the humidity of GET /workspace sends it, with the damp spells in its window. */
export function humidity(): HumidityStatus {
  const episode = weather.expected.exposureEpisodes[0];
  // The hour of the peak, the readings, the warehouse and the source's facts, as the replay of the weather file gives them.
  const replay = weatherFixture(weatherText, locationsText).replay();
  return {
    source: 'fixture',
    freshness: 'replay',
    threshold: weather.expected.with.CONTRAST_HUMIDITY_THRESHOLD_PCT,
    minHours: weather.expected.with.CONTRAST_HUMIDITY_MIN_HOURS,
    latestReading: null,
    episode: {
      exposureEpisodeId: episode.id,
      state: 'active',
      startedAt: episode.firstHourAt,
      endedAt: null,
      hours: episode.hours,
      peak: episode.peakPct,
      peakAt: replay.episode!.peakAt,
    },
    humidityIssue: null,
    humidityDecision: null,
    expected: null,
    fixtureWindow: {
      recordedFirst: weather.recordedWindowUtc.first,
      recordedLast: weather.recordedWindowUtc.last,
      shownFirst: weather.shownAsUtc.first,
      shownLast: weather.shownAsUtc.last,
    },
    label: 'replay_labelled_fixture',
    readings: replay.readings,
    episodesInWindow: weather.expected.exposureEpisodes.length,
    location: replay.location,
    sourceFacts: replay.sourceFacts,
    fetchFailure: null,
  };
}

/** The answer of GET /workspace, as far as the strip reads it. */
export function info(
  options: { mode?: 'demo' | 'local'; biDashboard?: string | null; humidity?: HumidityStatus | null } = {},
): WorkspaceInfo {
  return {
    mode: options.mode ?? 'local',
    rules: {
      priorityRule: 'committed_placed_id',
      shelfLifeDays: extras.meta.shelfLifeDays,
      shelfLifeLastDay: 'counts',
      overdueBasis: 'past_committed',
      timeZone: TIME_ZONE,
      boundaryForPlanningDate: extras.fridayStrip.planningDate,
    },
    humidity: options.humidity === undefined ? humidity() : options.humidity,
    links: { lotApiExample: '', biDashboard: options.biDashboard === undefined ? null : options.biDashboard },
  } as unknown as WorkspaceInfo;
}

export const ready = (options: FixtureOptions = {}, boardPlanId = PLAN_ID): BoardFigures => ({
  state: 'ready',
  figures: figures(options),
  boardPlanId,
  ...(options.openOrders === null ? {} : { openOrders: OPEN_ORDERS }),
});

export const BI: DashboardTarget = { kind: 'bi', href: BI_ADDRESS };
export const PICTURE: DashboardTarget = { kind: 'picture', href: '#/dashboard' };

/**
 * A stand-in for the humidity panel's label line in the strip's own tests and test page: the replay's recorded window
 * and the days it is shown as, in the warehouse's time zone, as the panel words it.
 */
export const replayLabel: HumidityPanelLink = {
  labelOf(status, timeZone) {
    const w = status.fixtureWindow;
    if (!w) return null;
    const day = (iso: string, withMonth: boolean, withYear: boolean) => {
      const parts = new Intl.DateTimeFormat('en-GB', {
        day: 'numeric',
        month: 'short',
        year: 'numeric',
        timeZone,
      }).formatToParts(new Date(iso));
      const get = (t: string) => parts.find((p) => p.type === t)?.value ?? '';
      return [get('day'), withMonth ? get('month') : '', withYear ? get('year') : '']
        .filter(Boolean)
        .join(' ');
    };
    return (
      `Replay of recorded humidity (${day(w.recordedFirst, false, false)} to ${day(w.recordedLast, true, true)}), ` +
      `shown as ${day(w.shownFirst, false, false)} to ${day(w.shownLast, true, false)}`
    );
  },
};
