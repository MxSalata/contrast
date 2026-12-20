// The figures under the board: suppliers on time, stock too close to expiry to ship, orders past their ship date and
// humidity, then the dashboard. Each figure comes from the board's own answer or the workspace's; each tile says how it
// is calculated on demand. The supplier list and the dashboard's picture open over the board at their own addresses.
import { ActionIcon, Anchor, Button, Group, Loader, Paper, Text, Tooltip } from '@mantine/core';
import { IconChevronRight, IconDroplet, IconInfoCircle } from '@tabler/icons-react';
import { useRef, type ReactNode } from 'react';
import { Link, useLocation, useNavigate } from 'react-router';
import { count, percent } from '@/api/format';
import { useWorkspaceInfo } from '@/api/hooks';
import type { WorkspaceInfo } from '@/api/types';
import * as W from '@/api/words';
import { Hint } from '@/kit/components/Hint';
import { useOneLineOf } from '@/panels/board/oneLine';
import {
  useBoardFigures,
  useDashboardTarget,
  useReadBoardAgain,
  type BoardFigures,
  type DashboardTarget,
} from './boardFigures';
import { DashboardCell, DashboardPicture } from './DashboardCell';
import {
  barWidth,
  figureById,
  inTen,
  olderThanBoard,
  shareOf,
  supplierSpread,
  TILE_ORDER,
  type FigureId,
  type HumidityStatus,
  type StripFigure,
  type WeatherStatus,
} from './figures';
import { SupplierList } from './SupplierList';
import './strip.css';
import * as S from './words';

/** The supplier list's address, and the dashboard picture's on the demo. Both show the board under their dialog. */
export const SUPPLIERS_PATH = '/suppliers';
export const DASHBOARD_PATH = '/dashboard';

/**
 * What the humidity panel offers the strip once it is in the build: the line that says where the readings come from
 * (the replay's recorded window, or the live source), so the tile and the panel word it once. Without it the tile
 * draws no label line and no link to the panel.
 */
export interface HumidityPanelLink {
  labelOf(status: WeatherStatus, timeZone: string): string | null;
}

export interface StripProps {
  humidityPanel?: HumidityPanelLink;
  /**
   * The humidity status the header's chip shows, given by the page so the tile describes the same spell; without it the
   * tile reads the workspace's own status.
   */
  humidity?: HumidityStatus | null;
}

/** The strip, read from the answers the page already holds. */
export function Strip({ humidityPanel, humidity }: StripProps = {}) {
  const board = useBoardFigures();
  const info = useWorkspaceInfo().data;
  const dashboard = useDashboardTarget();
  const readAgain = useReadBoardAgain();
  return (
    <StripView
      board={board}
      info={info}
      dashboard={dashboard}
      humidityPanel={humidityPanel}
      humidity={humidity}
      onRetry={readAgain}
    />
  );
}

export interface StripViewProps extends StripProps {
  board: BoardFigures;
  info: WorkspaceInfo | undefined;
  dashboard: DashboardTarget | null;
  onRetry(): void;
}

/** The strip from its data, with the two dialogs its addresses open. */
export function StripView({ board, info, dashboard, humidityPanel, humidity, onRetry }: StripViewProps) {
  const location = useLocation();
  const navigate = useNavigate();
  // Close goes back to where the dialog was opened from; an address typed or shared goes to the board.
  const close = () => (location.key !== 'default' ? navigate(-1) : navigate('/'));
  return (
    <section className="app-strip" aria-labelledby="strip-heading" data-testid="strip" data-kit-tour="strip">
      <h2 id="strip-heading" className="strip-hidden">
        {S.STRIP_HEADING}
      </h2>
      <StripBody
        board={board}
        info={info}
        dashboard={dashboard}
        humidityPanel={humidityPanel}
        humidity={humidity}
        onRetry={onRetry}
      />
      <SupplierList
        opened={location.pathname === SUPPLIERS_PATH}
        onClose={close}
        board={board}
        timeZone={info?.rules.timeZone}
        onRetry={onRetry}
      />
      <DashboardPicture
        opened={location.pathname === DASHBOARD_PATH && dashboard?.kind === 'picture'}
        onClose={close}
      />
    </section>
  );
}

function StripBody({ board, info, dashboard, humidityPanel, humidity, onRetry }: StripViewProps) {
  if (board.state === 'loading')
    return (
      <Group gap="xs" role="status" className="strip-state" data-testid="strip-loading">
        <Loader size="sm" aria-hidden />
        <Text size="sm">{S.LOADING_FIGURES}</Text>
      </Group>
    );
  if (board.state === 'held')
    return (
      <Group gap="xs" role="status" className="strip-state" data-testid="strip-planning">
        <Text size="sm">{board.line}</Text>
      </Group>
    );
  if (board.state === 'error' || board.figures.length === 0)
    return (
      <Group gap="sm" className="strip-state" role="alert" data-testid="strip-error" wrap="nowrap">
        <Text size="sm">
          {board.state === 'error' ? `${S.FIGURES_NOT_READ}${board.message}` : S.NO_FIGURES}
        </Text>
        <Button size="xs" variant="default" onClick={onRetry}>
          {W.TRY_AGAIN}
        </Button>
      </Group>
    );
  const tiles = TILE_ORDER.map((id) => figureById(board.figures, id)).filter(
    (f): f is StripFigure => f !== undefined,
  );
  return (
    <div className="strip-row">
      {tiles.map((figure) => (
        <Tile key={figure.id} figure={figure} info={info} older={olderThanBoard(figure, board.boardPlanId)}>
          <TileBody
            figure={figure}
            info={info}
            humidityPanel={humidityPanel}
            humidity={humidity}
            openOrders={olderThanBoard(figure, board.boardPlanId) ? undefined : board.openOrders}
          />
        </Tile>
      ))}
      <DashboardCell target={dashboard} signIn={info?.dashboardSignIn} />
    </div>
  );
}

const titleOf = (figure: StripFigure): string => figure.label || S.TILE_TITLES[figure.id as FigureId];

function Tile({
  figure,
  info,
  older,
  children,
}: {
  figure: StripFigure;
  info: WorkspaceInfo | undefined;
  older: boolean;
  children: ReactNode;
}) {
  const id = figure.id;
  const title = titleOf(figure);
  const titleId = `tile-${id}-title`;
  return (
    <Paper
      withBorder
      radius="md"
      role="group"
      aria-labelledby={titleId}
      className={`strip-tile strip-tile-${id}`}
      data-testid={`tile-${id}`}
    >
      <div className="strip-tile-head">
        <Text component="div" className="strip-tile-title">
          {id === 'humidity' ? <IconDroplet size={14} aria-hidden className="strip-title-icon" /> : null}
          <span id={titleId}>{title}</span>
          {id === 'supplier_on_time' && figure.denominator !== null ? (
            // The separator stays at the end of the title's first line: a wrap never starts a line with it.
            <span className="strip-faint">
              {'\u00a0· '}
              {S.deliveries(figure.denominator)}
            </span>
          ) : null}
        </Text>
        <Tooltip
          label={S.formulaText(
            S.tileFormula(id, figure.formula, !!figure.secondary),
            figure.formulaId,
            figure.calculatedAt,
            info?.rules.timeZone,
          )}
          events={{ hover: true, focus: true, touch: true }}
          multiline
          w={280}
          withArrow
          position="top"
          data-testid={`tile-${id}-formula-text`}
        >
          <ActionIcon
            variant="subtle"
            color="gray"
            size="sm"
            aria-label={S.formulaButton(title)}
            className="strip-info"
            data-testid={`tile-${id}-formula`}
          >
            <IconInfoCircle size={15} aria-hidden />
          </ActionIcon>
        </Tooltip>
      </div>
      {children}
      {older ? (
        <Text className="strip-older" data-testid={`tile-${id}-older`}>
          {S.OLDER_THAN_THE_BOARD}
        </Text>
      ) : null}
    </Paper>
  );
}

function TileBody({
  figure,
  info,
  humidityPanel,
  humidity,
  openOrders,
}: {
  figure: StripFigure;
  info: WorkspaceInfo | undefined;
  humidityPanel?: HumidityPanelLink;
  humidity?: HumidityStatus | null;
  openOrders?: number;
}) {
  switch (figure.id) {
    case 'supplier_on_time':
      return <SuppliersBody figure={figure} />;
    case 'stock_inside_window':
      return <StockBody figure={figure} shelfLifeDays={info?.rules.shelfLifeDays} />;
    case 'orders_past_committed':
      return <OrdersBody figure={figure} openOrders={openOrders} />;
    case 'humidity':
      return <HumidityBody figure={figure} info={info} humidityPanel={humidityPanel} humidity={humidity} />;
  }
}

function Value({
  figure,
  children,
  whole,
}: {
  figure: StripFigure;
  children: ReactNode;
  whole?: string | null;
}) {
  return (
    <Text className="strip-value" data-testid={`tile-${figure.id}-value`}>
      {children ?? <span className="strip-faint">{S.NO_FIGURE}</span>}
      {children && whole ? (
        <>
          {' '}
          <span className="strip-whole" data-testid={`tile-${figure.id}-whole`}>
            {whole}
          </span>
        </>
      ) : null}
    </Text>
  );
}

/**
 * A share drawn as a bar in the neutral ink, its percentage and which way is better beside it. The bar is a picture of
 * the words beside it, so it is hidden from a screen reader; the ticks, where given, mark other shares on the same
 * scale (the least and most often on time of the suppliers).
 */
function ShareBar({
  testId,
  tenths,
  words,
  better,
  ticks = [],
}: {
  testId: string;
  tenths: number | null;
  words: string | null;
  better: string;
  ticks?: (number | null)[];
}) {
  return (
    <div className="strip-share" data-testid={testId}>
      <span className="strip-bar" aria-hidden>
        <span className="strip-bar-fill" style={{ width: barWidth(tenths) }} />
        {ticks.map((t, i) => (
          <span key={i} className="strip-bar-tick" style={{ left: barWidth(t) }} />
        ))}
      </span>
      <span>
        {words ? `${words} · ` : null}
        <span className="strip-better">{better}</span>
      </span>
    </div>
  );
}

function SuppliersBody({ figure }: { figure: StripFigure }) {
  const id: FigureId = figure.id;
  const list = figure.bySupplier;
  // The small line names the most often late supplier with both of its figures where that fits on one line at the
  // tile's width; elsewhere, and where the answer lacks a figure, the share late out of ten in short, with the
  // whole sentence as its explanation and description. Where neither fits on one line, the one that takes fewer
  // lines is drawn.
  const worst = list?.rows[0];
  const inTenLine = list ? S.lateInTenAgainstPromised(list.allLateInTen) : '';
  const inTenShort = list ? S.lateInTenArrived(list.allLateInTen) : '';
  const named =
    worst && worst.lateCommitted.tenths !== null && worst.lateRequested.tenths !== null
      ? S.mostOftenLateNote(worst.supplierName, percent(worst.lateCommitted), percent(worst.lateRequested))
      : inTenShort;
  const noteBox = useRef<HTMLParagraphElement>(null);
  const note = useOneLineOf(noteBox, [named, inTenShort], { fewestLines: true }) === 1 ? inTenShort : named;
  const spread = supplierSpread(list);
  return (
    <>
      {figure.secondary ? (
        <>
          <Text className="strip-pair" data-testid={`tile-${id}-committed`}>
            <span className="strip-pair-main">
              <b>{S.onTimeFigure(figure.secondary)}</b> {S.BY_PROMISED}
            </span>{' '}
            <span className="strip-faint">{S.onTimeCount(figure.secondary)}</span>
          </Text>
          <ShareBar
            testId={`tile-${id}-bar`}
            tenths={figure.secondary.tenths}
            words={spread ? S.supplierRange(percent(spread.worst), percent(spread.best)) : null}
            better={S.HIGHER_IS_BETTER}
            ticks={spread ? [spread.worst.tenths, spread.best.tenths] : []}
          />
        </>
      ) : null}
      {figure.numerator !== null && figure.denominator !== null ? (
        <Text className="strip-pair" data-testid={`tile-${id}-requested`}>
          <span className="strip-pair-main">
            <b>
              {S.onTimeFigure({
                numerator: figure.numerator,
                denominator: figure.denominator,
                tenths: figure.tenths,
              })}
            </b>{' '}
            {S.BY_ASKED}
          </span>{' '}
          <span className="strip-faint">({count(figure.numerator)})</span>
        </Text>
      ) : null}
      {list ? (
        <>
          <Hint label={note === inTenShort ? inTenLine : null}>
            <Text ref={noteBox} className="strip-small" data-testid={`tile-${id}-late-in-ten`}>
              {note}
            </Text>
          </Hint>
          <Anchor
            component={Link}
            to={SUPPLIERS_PATH}
            className="strip-link"
            data-testid="open-suppliers"
            data-kit-tour="suppliers"
          >
            {S.LATE_DELIVERIES_BY_SUPPLIER}
            <IconChevronRight size={12} aria-hidden className="strip-link-icon" />
          </Anchor>
        </>
      ) : null}
    </>
  );
}

function StockBody({ figure, shelfLifeDays }: { figure: StripFigure; shelfLifeDays: number | undefined }) {
  const lots =
    figure.lots !== undefined && figure.lots !== null && figure.lotsExpireBy
      ? S.lotsExpire(figure.lots, figure.lotsExpireBy)
      : null;
  const rule = shelfLifeDays !== undefined ? S.shelfRule(shelfLifeDays) : null;
  // The whole the units are part of: every unit in stock, when the answer carries it.
  const share =
    figure.numerator !== null && figure.denominator !== null && figure.denominator > 0
      ? shareOf(figure.numerator, figure.denominator)
      : null;
  return (
    <>
      <Value figure={figure} whole={share ? S.ofInStock(share.denominator) : null}>
        {figure.value !== null ? S.units(figure.value) : null}
      </Value>
      {share ? (
        <>
          <ShareBar
            testId={`tile-${figure.id}-bar`}
            tenths={share.tenths}
            words={percent(share)}
            better={S.LOWER_IS_BETTER}
          />
          <Text className="strip-meaning" data-testid={`tile-${figure.id}-meaning`}>
            {S.stockInTen(inTen(share))}
          </Text>
        </>
      ) : null}
      {lots || rule ? (
        <Text className="strip-small strip-foot">
          {lots ? <span data-testid={`tile-${figure.id}-lots`}>{lots}</span> : null}
          {/* The separator stays at the end of the lots' line: a wrap never starts a line with it. */}
          {lots && rule ? '\u00a0· ' : null}
          {rule ? <span className="strip-nowrap">{rule}</span> : null}
        </Text>
      ) : null}
    </>
  );
}

/** The orders past their ship date, out of every open order of the plan when the board's answer carries the count. */
function OrdersBody({ figure, openOrders }: { figure: StripFigure; openOrders?: number }) {
  const share =
    figure.value !== null && openOrders !== undefined && openOrders > 0
      ? shareOf(figure.value, openOrders)
      : null;
  return (
    <>
      <Value figure={figure} whole={share ? S.ofOpenOrders(share.denominator) : null}>
        {figure.value !== null ? count(figure.value) : null}
      </Value>
      {share ? (
        <ShareBar
          testId={`tile-${figure.id}-bar`}
          tenths={share.tenths}
          words={percent(share)}
          better={S.LOWER_IS_BETTER}
        />
      ) : null}
      <Text className="strip-small strip-foot">{S.PAST_COMMITTED}</Text>
    </>
  );
}

/**
 * The humidity tile: the label, the spells, the hours and the peak all from one status (the one the header's chip
 * shows), so the line never joins figures of two answers read at different times. Only without any status (the weather
 * service has not reported) are the hours the board's figure.
 */
function HumidityBody({
  figure,
  info,
  humidityPanel,
  humidity,
}: {
  figure: StripFigure;
  info: WorkspaceInfo | undefined;
  humidityPanel?: HumidityPanelLink;
  humidity?: HumidityStatus | null;
}) {
  const status = humidity !== undefined ? humidity : ((info?.humidity ?? null) as HumidityStatus | null);
  const label = status && info && humidityPanel ? humidityPanel.labelOf(status, info.rules.timeZone) : null;
  // With no spell, the hours are none when the status holds readings, and unknown when it holds no reading at all.
  const readings = status ? status.latestReading !== null || (status.readings ?? []).length > 0 : false;
  const hours = status ? (status.episode ? status.episode.hours : readings ? 0 : null) : figure.value;
  const line =
    hours === null ? S.NO_READINGS : S.humidityLine(status?.episodesInWindow, hours, status?.episode?.peak);
  const link = !!humidityPanel && hours !== null && !!status?.episode;
  return (
    <>
      {label ? (
        <Text className="strip-label" data-testid="tile-humidity-label">
          {label}
        </Text>
      ) : null}
      <Text className="strip-line" data-testid="tile-humidity-line">
        {line}
      </Text>
      {status ? (
        // The rule is the tile's last line where no link to the panel follows it.
        <Text className={link ? 'strip-small' : 'strip-small strip-foot'} data-testid="tile-humidity-rule">
          {S.dampRule(status.threshold, status.minHours)} ·{' '}
          <span className="strip-better">{S.LOWER_IS_BETTER}</span>
        </Text>
      ) : null}
      {link ? (
        <Anchor component={Link} to="/humidity" className="strip-link" data-testid="open-damp-spell">
          {S.HUMIDITY_ALERTS}
          <IconChevronRight size={12} aria-hidden className="strip-link-icon" />
        </Anchor>
      ) : null}
    </>
  );
}
