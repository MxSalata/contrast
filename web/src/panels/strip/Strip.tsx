// The figures under the board: suppliers on time, stock too close to expiry to ship, orders past their ship date and
// humidity, then the dashboard. Each figure comes from the board's own answer or the workspace's; each tile says how it
// is calculated on demand. The supplier list and the dashboard's picture open over the board at their own addresses.
import { ActionIcon, Anchor, Button, Group, Loader, Paper, Text, Tooltip } from '@mantine/core';
import { IconChevronRight, IconInfoCircle } from '@tabler/icons-react';
import { useRef, type ReactNode } from 'react';
import { Link, useLocation, useNavigate } from 'react-router';
import { count, percent } from '@/api/format';
import { useWorkspaceInfo } from '@/api/hooks';
import type { WorkspaceInfo } from '@/api/types';
import * as W from '@/api/words';
import { useOneLineOr } from '@/panels/board/oneLine';
import {
  useBoardFigures,
  useDashboardTarget,
  useReadBoardAgain,
  type BoardFigures,
  type DashboardTarget,
} from './boardFigures';
import { DashboardCell, DashboardPicture } from './DashboardCell';
import {
  figureById,
  olderThanBoard,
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
          <TileBody figure={figure} info={info} humidityPanel={humidityPanel} humidity={humidity} />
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
          <span id={titleId}>{title}</span>
          {id === 'supplier_on_time' && figure.denominator !== null ? (
            <span className="strip-faint"> · {S.deliveries(figure.denominator)}</span>
          ) : null}
        </Text>
        <Tooltip
          label={S.formulaText(figure.formula, figure.formulaId, figure.calculatedAt, info?.rules.timeZone)}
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
}: {
  figure: StripFigure;
  info: WorkspaceInfo | undefined;
  humidityPanel?: HumidityPanelLink;
  humidity?: HumidityStatus | null;
}) {
  switch (figure.id) {
    case 'supplier_on_time':
      return <SuppliersBody figure={figure} />;
    case 'stock_inside_window':
      return <StockBody figure={figure} shelfLifeDays={info?.rules.shelfLifeDays} />;
    case 'orders_past_committed':
      return (
        <>
          <Value figure={figure}>{figure.value !== null ? count(figure.value) : null}</Value>
          <Text className="strip-small">{S.PAST_COMMITTED}</Text>
        </>
      );
    case 'humidity':
      return <HumidityBody figure={figure} info={info} humidityPanel={humidityPanel} humidity={humidity} />;
  }
}

function Value({ figure, children }: { figure: StripFigure; children: ReactNode }) {
  return (
    <Text className="strip-value" data-testid={`tile-${figure.id}-value`}>
      {children ?? <span className="strip-faint">{S.NO_FIGURE}</span>}
    </Text>
  );
}

function SuppliersBody({ figure }: { figure: StripFigure }) {
  const id: FigureId = figure.id;
  const list = figure.bySupplier;
  // The small line names the most often late supplier with both of its figures where that fits on one line at the
  // tile's width; elsewhere, and where the answer lacks a figure, the share late out of ten.
  const worst = list?.rows[0];
  const inTen = list ? S.lateInTenAgainstPromised(list.allLateInTen) : '';
  const named =
    worst && worst.lateCommitted.tenths !== null && worst.lateRequested.tenths !== null
      ? S.mostOftenLateNote(worst.supplierName, percent(worst.lateCommitted), percent(worst.lateRequested))
      : inTen;
  const noteBox = useRef<HTMLParagraphElement>(null);
  const note = useOneLineOr(noteBox, named, inTen);
  return (
    <>
      {figure.secondary ? (
        <Text className="strip-pair" data-testid={`tile-${id}-committed`}>
          <b>{S.onTimeFigure(figure.secondary)}</b> {S.BY_PROMISED}{' '}
          <span className="strip-faint">{S.onTimeCount(figure.secondary)}</span>
        </Text>
      ) : null}
      {figure.numerator !== null && figure.denominator !== null ? (
        <Text className="strip-pair" data-testid={`tile-${id}-requested`}>
          <b>
            {S.onTimeFigure({
              numerator: figure.numerator,
              denominator: figure.denominator,
              tenths: figure.tenths,
            })}
          </b>{' '}
          {S.BY_ASKED} <span className="strip-faint">({count(figure.numerator)})</span>
        </Text>
      ) : null}
      {list ? (
        <>
          <Text ref={noteBox} className="strip-small" data-testid={`tile-${id}-late-in-ten`}>
            {note}
          </Text>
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
  return (
    <>
      <Value figure={figure}>{figure.value !== null ? S.units(figure.value) : null}</Value>
      {lots || rule ? (
        <Text className="strip-small">
          {lots ? <span data-testid={`tile-${figure.id}-lots`}>{lots}</span> : null}
          {lots && rule ? ' · ' : null}
          {rule ? <span className="strip-nowrap">{rule}</span> : null}
        </Text>
      ) : null}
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
      {humidityPanel && hours !== null && status?.episode ? (
        <Anchor component={Link} to="/humidity" className="strip-link" data-testid="open-damp-spell">
          {S.HUMIDITY_ALERTS}
          <IconChevronRight size={12} aria-hidden className="strip-link-icon" />
        </Anchor>
      ) : null}
    </>
  );
}
