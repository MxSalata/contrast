// The board's figures as the strip reads them, and the pure helpers it uses on them. Fields the API description is
// still gaining (the lot count and its date, Supply Chain Orchestrator's own figure, the damp spells in the window)
// are read when an answer carries them and left out of the page when it does not.
import type { components } from '@/api/schema';
import type { Percent } from '@/api/types';
import type { ProductRead } from './words';

type Schemas = components['schemas'];
// The API's own types for what the strip reads, by the names the API description gives them.
export type Figure = Schemas['Figure'];
export type SupplierLateList = Schemas['SupplierLateList'];
export type WeatherStatus = Schemas['WeatherStatus'];
/**
 * One supplier's row, with the count of its shipments still on the way, and of those past their promised date, when
 * the answer carries them (a list stored by an earlier plan may not).
 */
export type SupplierLate = Omit<Schemas['SupplierLate'], 'inTransit' | 'overdueShipments'> & {
  inTransit?: number;
  overdueShipments?: number;
};

export type FigureId = Figure['id'];

/** The four tiles, in the order the board draws them. */
export const TILE_ORDER: readonly FigureId[] = [
  'supplier_on_time',
  'stock_inside_window',
  'orders_past_committed',
  'humidity',
];

/** The late-deliveries list, with the count of shipments still on the way when the answer carries it. */
export type SuppliersList = Omit<SupplierLateList, 'rows' | 'all' | 'inTransit'> & {
  rows: SupplierLate[];
  all: SupplierLate;
  inTransit?: number;
};

type Secondary = NonNullable<Figure['secondary']> & { product?: ProductRead | null };

/** One figure of the answer of GET /board, with the fields the strip reads when they are there. */
export type StripFigure = Omit<Figure, 'secondary' | 'bySupplier'> & {
  secondary: Secondary | null;
  bySupplier: SuppliersList | null;
  /** On supplier_on_time: Supply Chain Orchestrator's own figure by the date we asked. */
  product?: ProductRead | null;
};

/** The weather status, with the count of damp spells in the readings' window when the answer carries it. */
export type HumidityStatus = WeatherStatus & { episodesInWindow?: number };

export const figureById = (figures: readonly StripFigure[], id: FigureId): StripFigure | undefined =>
  figures.find((f) => f.id === id);

/** A figure calculated from a plan other than the one the board shows. */
export const olderThanBoard = (figure: StripFigure, boardPlanId: string | null): boolean =>
  figure.planId !== null && boardPlanId !== null && figure.planId !== boardPlanId;

/** The two Business KPI figures, promised date first, once the answer carries both; else null. */
export function productReads(figure: StripFigure): { promised: ProductRead; asked: ProductRead } | null {
  const promised = figure.secondary?.product;
  const asked = figure.product;
  if (!promised || !asked) return null;
  return { promised, asked };
}

/** A share of two counts of an answer, in tenths of a per cent rounded half up, as the routes round theirs. */
export function shareOf(numerator: number, denominator: number): Percent {
  return {
    numerator,
    denominator,
    tenths: denominator > 0 ? Math.floor((2000 * numerator + denominator) / (2 * denominator)) : null,
  };
}

/** A share out of ten, rounded half up: 64,569 of 122,783 is 5 in 10. */
export const inTen = (p: Percent): number =>
  p.denominator > 0 ? Math.floor((20 * p.numerator + p.denominator) / (2 * p.denominator)) : 0;

/** A supplier's share delivered by the date it promised: its deliveries less those late against that date. */
export const onTimeByPromised = (row: SupplierLate): Percent =>
  shareOf(row.delivered - row.lateCommitted.numerator, row.delivered);

/**
 * The least and the most often on time by the promised date, from the list's rows (ranked most often late first, so
 * the first row is the least on time and the last the most); null while the list holds fewer than two suppliers.
 */
export function supplierSpread(list: SuppliersList | null): { worst: Percent; best: Percent } | null {
  if (!list || list.rows.length < 2) return null;
  return { worst: onTimeByPromised(list.rows[0]), best: onTimeByPromised(list.rows[list.rows.length - 1]) };
}

/** A bar's length, in per cent of its track, from the tenths the answer gives. */
export const barWidth = (tenths: number | null): string =>
  `${Math.min(100, Math.max(0, (tenths ?? 0) / 10))}%`;
