import { MantineProvider } from '@mantine/core';
import { QueryClientProvider } from '@tanstack/react-query';
import { act, fireEvent, render, screen, waitFor, within } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { afterEach, describe, expect, it, vi } from 'vitest';
import { MemoryRouter } from 'react-router';
import { ApiError } from '@/api/client';
import { count } from '@/api/format';
import { createQueryClient, keys } from '@/api/hooks';
import { theme } from '@/kit/theme';
import { axeViolations } from '@/test/a11y';
import { renderUi } from '@/test/render';
import { dashboardTargetOf, type DashboardTarget } from './boardFigures';
import type { HumidityStatus } from './figures';
import * as F from './fixture';
import { Strip, StripView, type StripViewProps } from './Strip';
import * as S from './words';

/** The short month names the tile's dates use. */
const MONTHS = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];

afterEach(() => {
  vi.unstubAllGlobals();
  vi.restoreAllMocks();
});

// The reference's figures for the Friday snapshot, by key.
const ref = F.extras.fridayStrip;
const all = F.board.suppliers.find((s) => s.supplierId === 'ALL')!;
const episode = F.weather.expected.exposureEpisodes[0];
const shelfLifeDays = F.extras.meta.shelfLifeDays;

function show(props: Partial<StripViewProps> = {}, path = '/') {
  const onRetry = vi.fn();
  const view = renderUi(
    <StripView
      board={F.ready()}
      info={F.info()}
      dashboard={F.BI}
      humidityPanel={F.replayLabel}
      onRetry={onRetry}
      {...props}
    />,
    { path },
  );
  return { ...view, onRetry };
}

describe('the tiles', () => {
  it('hold the reference figures, in the order and words of the drawing', async () => {
    show();
    const tiles = within(screen.getByTestId('strip'))
      .getAllByRole('group')
      .map((g) => g.getAttribute('data-testid'));
    expect(tiles).toEqual([
      'tile-supplier_on_time',
      'tile-stock_inside_window',
      'tile-orders_past_committed',
      'tile-humidity',
    ]);

    const suppliers = screen.getByRole('group', { name: 'Suppliers on time' });
    expect(suppliers).toHaveTextContent(
      `Suppliers on time · ${count(ref.supplier_on_time.denominator)} deliveries`,
    );
    expect(screen.getByTestId('tile-supplier_on_time-committed')).toHaveTextContent(
      `${all.pctVsCommitted.toFixed(1)}% by the promised date (${count(ref.supplier_on_time.secondNumerator)})`,
    );
    expect(screen.getByTestId('tile-supplier_on_time-requested')).toHaveTextContent(
      `${all.pctVsRequested.toFixed(1)}% by the date we asked (${count(ref.supplier_on_time.numerator)})`,
    );
    // The promised date first, then the date we asked.
    expect(suppliers.textContent!.indexOf('promised')).toBeLessThan(
      suppliers.textContent!.indexOf('we asked'),
    );
    // The small line names the most often late supplier, the reference's first row by the share late against the
    // promised date, with both of its figures (here, with nothing laid out, as on a tile wide enough for it).
    const pct = (n: number, d: number) => `${(Math.floor((2000 * n + d) / (2 * d)) / 10).toFixed(1)}%`;
    const worst = F.board.suppliers
      .filter((r) => r.supplierId !== 'ALL')
      .sort(
        (a, b) =>
          (b.delivered - b.onTimeVsCommitted) / b.delivered -
          (a.delivered - a.onTimeVsCommitted) / a.delivered,
      )[0];
    expect(screen.getByTestId('tile-supplier_on_time-late-in-ten')).toHaveTextContent(
      `${worst.supplier}: ${pct(worst.delivered - worst.onTimeVsCommitted, worst.delivered)} after its promise · ` +
        `${pct(worst.delivered - worst.onTimeVsRequested, worst.delivered)} after our date`,
    );
    expect(worst.supplier).toBe(F.suppliersList().rows[0].supplierName);
    expect(screen.getByRole('link', { name: 'Late deliveries by supplier' })).toHaveAttribute(
      'href',
      '/suppliers',
    );

    const stock = screen.getByRole('group', { name: 'Stock too close to expiry to ship' });
    expect(stock).toHaveTextContent(`${count(ref.stock_inside_window.value)} units`);
    expect(screen.getByTestId('tile-stock_inside_window-lots')).toHaveTextContent(
      `${ref.stock_inside_window.lots} lots expire by ${Number(ref.stock_inside_window.to.slice(8))} ${MONTHS[Number(ref.stock_inside_window.to.slice(5, 7)) - 1]}`,
    );
    expect(stock).toHaveTextContent(`· the ${shelfLifeDays / 7}-week rule`);

    const past = screen.getByRole('group', { name: 'Orders past their ship date' });
    expect(screen.getByTestId('tile-orders_past_committed-value')).toHaveTextContent(
      String(ref.orders_past_committed.value),
    );
    expect(past).toHaveTextContent('past the committed date, released orders included');

    const humidity = screen.getByRole('group', { name: 'Humidity' });
    expect(screen.getByTestId('tile-humidity-label')).toHaveTextContent(
      'Replay of recorded humidity (13 to 15 Nov 2026), shown as 9 to 11 Dec',
    );
    expect(screen.getByTestId('tile-humidity-line')).toHaveTextContent(
      `1 damp spell, ${episode.hours} h, peak ${episode.peakPct}%`,
    );
    expect(within(humidity).getByRole('link', { name: 'Humidity alerts' })).toHaveAttribute(
      'href',
      '/humidity',
    );
    expect(await axeViolations(screen.getByTestId('strip'))).toEqual([]);
  });

  it("words the humidity line and label from the status the header's chip shows, not the workspace's older one", () => {
    const older = F.humidity();
    const newer: HumidityStatus = {
      ...F.humidity(),
      episode: { ...older.episode!, exposureEpisodeId: 'ex-2', hours: 3, peak: 91 },
      episodesInWindow: 2,
    };
    // The board's figure and the workspace's status still give the first spell.
    show({ info: F.info({ humidity: older }), humidity: newer });
    expect(screen.getByTestId('tile-humidity-line')).toHaveTextContent('2 damp spells, 3 h, peak 91%');
    expect(screen.getByTestId('tile-humidity-label')).toHaveTextContent(
      'Replay of recorded humidity (13 to 15 Nov 2026), shown as 9 to 11 Dec',
    );
  });

  it('shows units alone for a plan stored before the lot count was kept, and still says the rule', () => {
    show({ board: F.ready({ lots: null }) });
    expect(screen.queryByTestId('tile-stock_inside_window-lots')).toBeNull();
    const stock = screen.getByTestId('tile-stock_inside_window');
    expect(stock).toHaveTextContent(`${count(ref.stock_inside_window.value)} units`);
    expect(stock).toHaveTextContent(`the ${shelfLifeDays / 7}-week rule`);
    // No separator is left in front of the rule where the lots are missing.
    expect(stock).not.toHaveTextContent(/·\s*the \d+-(week|day) rule/);
  });

  it('writes the rule from the shelf life in force, in days when it is not whole weeks', () => {
    const info = F.info();
    show({ info: { ...info, rules: { ...info.rules, shelfLifeDays: 10 } } });
    expect(screen.getByTestId('tile-stock_inside_window')).toHaveTextContent('the 10-day rule');
    expect(S.shelfRule(28)).toBe('the 4-week rule');
  });

  it('draws no link to the supplier list, and no "in 10 late", before the list is built', () => {
    show({ board: F.ready({ bySupplier: null }) });
    expect(screen.queryByTestId('open-suppliers')).toBeNull();
    expect(screen.queryByTestId('tile-supplier_on_time-late-in-ten')).toBeNull();
    expect(screen.getByTestId('tile-supplier_on_time-committed')).toBeInTheDocument();
  });

  it('marks a figure from another plan than the board as older than the board', () => {
    show({ board: F.ready({ planId: 'pl-1-0' }) });
    expect(screen.getByTestId('tile-stock_inside_window-older')).toHaveTextContent('older than the board');
    expect(screen.getByTestId('tile-orders_past_committed-older')).toBeInTheDocument();
    // The open orders are the board's plan's, so an older count is not shown as a share of them.
    expect(screen.getByTestId('tile-orders_past_committed-value')).not.toHaveTextContent('open orders');
    expect(screen.queryByTestId('tile-orders_past_committed-bar')).toBeNull();
    // A figure that no plan calculated is never older.
    expect(screen.queryByTestId('tile-supplier_on_time-older')).toBeNull();
    expect(screen.queryByTestId('tile-humidity-older')).toBeNull();
  });

  it('says how each figure is calculated on demand, with its formula id and time', async () => {
    const user = userEvent.setup();
    show();
    const button = screen.getByRole('button', {
      name: 'How Stock too close to expiry to ship is calculated',
    });
    expect(screen.queryByTestId('tile-stock_inside_window-formula-text')).toBeNull();
    await user.hover(button);
    const text = await screen.findByTestId('tile-stock_inside_window-formula-text');
    expect(text).toHaveTextContent(
      `Units whose expiry date is from the planning date to the day before the planning date plus ${shelfLifeDays} days. ` +
        'Formula stock_inside_window_v1, calculated 13:59 EST.',
    );
    for (const name of ['Suppliers on time', 'Orders past their ship date', 'Humidity'])
      expect(screen.getByRole('button', { name: `How ${name} is calculated` })).toBeInTheDocument();
  });

  it("explains the suppliers' figure in the tile's own names for its two dates, the promised one first", async () => {
    const user = userEvent.setup();
    show();
    await user.hover(screen.getByRole('button', { name: 'How Suppliers on time is calculated' }));
    const text = await screen.findByTestId('tile-supplier_on_time-formula-text');
    expect(text).toHaveTextContent(
      /^Delivered shipments that arrived on or before the promised date, over delivered shipments; the second figure counts them against the date we asked\. Formula supplier_on_time_v1, calculated /,
    );
    expect(text).not.toHaveTextContent('requested');
    expect(screen.getByTestId('tile-supplier_on_time-committed')).toHaveTextContent('by the promised date');
    expect(screen.getByTestId('tile-supplier_on_time-requested')).toHaveTextContent('by the date we asked');
  });

  it('says "no readings" when no humidity reading is stored, with no link to a damp spell', () => {
    show({ board: F.ready({ humidityHours: null }), info: F.info({ humidity: null }) });
    expect(screen.getByTestId('tile-humidity-line')).toHaveTextContent('no readings');
    expect(screen.queryByTestId('tile-humidity-label')).toBeNull();
    expect(screen.queryByTestId('open-damp-spell')).toBeNull();
  });

  it('gives the hours as 0 when there are readings but no damp spell, never "no readings"', () => {
    const dry = { ...F.humidity(), episode: null, episodesInWindow: 0 };
    show({ board: F.ready({ humidityHours: 0 }), info: F.info({ humidity: dry }) });
    const line = screen.getByTestId('tile-humidity-line');
    expect(line).not.toHaveTextContent('no readings');
    expect(line).toHaveTextContent(S.humidityLine(0, 0, undefined));
  });

  it('draws no label line and no link while the humidity panel is not in the build', () => {
    show({ humidityPanel: undefined });
    expect(screen.queryByTestId('tile-humidity-label')).toBeNull();
    expect(screen.queryByTestId('open-damp-spell')).toBeNull();
    expect(screen.getByTestId('tile-humidity-line')).toHaveTextContent(
      `1 damp spell, ${episode.hours} h, peak ${episode.peakPct}%`,
    );
  });

  it('leaves out the count of damp spells while the weather status does not carry it', () => {
    const { episodesInWindow: _, ...status } = F.humidity();
    // An answer from before the count was described: the line still reads without it.
    show({ info: F.info({ humidity: status as HumidityStatus }) });
    expect(screen.getByTestId('tile-humidity-line')).toHaveTextContent(
      new RegExp(`^${episode.hours} h, peak ${episode.peakPct}%$`),
    );
  });
});

describe('the yardsticks under the figures', () => {
  // A share in tenths rounded half up, written with one decimal, as the page writes it.
  const share = (n: number, d: number) => `${(Math.floor((2000 * n + d) / (2 * d)) / 10).toFixed(1)}%`;
  const fill = (el: HTMLElement) => (el.querySelector('.strip-bar-fill') as HTMLElement).style.width;

  it('say what each figure is part of, how it compares and which way is better, from the answers alone', async () => {
    show();
    // Suppliers: the least and the most often on time by the promised date, beside the all-supplier figure's bar.
    const shares = F.board.suppliers
      .filter((r) => r.supplierId !== 'ALL' && r.delivered > 0)
      .map((r) => r.onTimeVsCommitted / r.delivered);
    const byShare = F.board.suppliers
      .filter((r) => r.supplierId !== 'ALL' && r.delivered > 0)
      .sort((a, b) => a.onTimeVsCommitted / a.delivered - b.onTimeVsCommitted / b.delivered);
    const worst = byShare[0];
    const best = byShare[byShare.length - 1];
    expect(worst.onTimeVsCommitted / worst.delivered).toBe(Math.min(...shares));
    const suppliersBar = screen.getByTestId('tile-supplier_on_time-bar');
    expect(suppliersBar).toHaveTextContent(
      `By supplier: ${share(worst.onTimeVsCommitted, worst.delivered)} to ${share(best.onTimeVsCommitted, best.delivered)} · higher is better`,
    );
    expect(fill(suppliersBar)).toBe(`${all.pctVsCommitted}%`);
    expect(suppliersBar.querySelectorAll('.strip-bar-tick')).toHaveLength(2);

    // Stock: the units out of every unit in stock, its share drawn, and its plain meaning out of ten.
    const units = ref.stock_inside_window.value;
    expect(screen.getByTestId('tile-stock_inside_window-value')).toHaveTextContent(
      `${count(units)} units of ${count(F.ON_HAND)} in stock`,
    );
    const stockBar = screen.getByTestId('tile-stock_inside_window-bar');
    expect(stockBar).toHaveTextContent(`${share(units, F.ON_HAND)} · lower is better`);
    expect(fill(stockBar)).toBe(`${Math.floor((2000 * units + F.ON_HAND) / (2 * F.ON_HAND)) / 10}%`);
    expect(screen.getByTestId('tile-stock_inside_window-meaning')).toHaveTextContent(
      `${Math.floor((20 * units + F.ON_HAND) / (2 * F.ON_HAND))} in 10 units in stock expire too soon to ship`,
    );

    // Orders: the count out of every open order of the plan, with its share drawn.
    const past = ref.orders_past_committed.value;
    expect(screen.getByTestId('tile-orders_past_committed-value')).toHaveTextContent(
      `${past} of ${count(F.OPEN_ORDERS)} open orders`,
    );
    expect(screen.getByTestId('tile-orders_past_committed-bar')).toHaveTextContent(
      `${share(past, F.OPEN_ORDERS)} · lower is better`,
    );

    // Humidity: what counts as a damp spell, from the workspace's rules.
    expect(screen.getByTestId('tile-humidity-rule')).toHaveTextContent(
      `A damp spell: ${F.weather.expected.with.CONTRAST_HUMIDITY_THRESHOLD_PCT}% or more for ` +
        `${F.weather.expected.with.CONTRAST_HUMIDITY_MIN_HOURS} h in a row · lower is better`,
    );
    // The bars are pictures of the words beside them, hidden from a screen reader.
    for (const bar of screen.getByTestId('strip').querySelectorAll('.strip-bar'))
      expect(bar).toHaveAttribute('aria-hidden', 'true');
    expect(await axeViolations(screen.getByTestId('strip'))).toEqual([]);
  });

  it('leaves a whole out, with its bar and its meaning, where the answer does not carry it', () => {
    show({ board: F.ready({ stockWhole: false, openOrders: null, bySupplier: null }) });
    expect(screen.getByTestId('tile-stock_inside_window-value')).toHaveTextContent(
      new RegExp(`^${count(ref.stock_inside_window.value)} units$`),
    );
    expect(screen.getByTestId('tile-orders_past_committed-value')).toHaveTextContent(
      new RegExp(`^${ref.orders_past_committed.value}$`),
    );
    for (const id of ['stock_inside_window', 'orders_past_committed']) {
      expect(screen.queryByTestId(`tile-${id}-whole`)).toBeNull();
      expect(screen.queryByTestId(`tile-${id}-bar`)).toBeNull();
    }
    expect(screen.queryByTestId('tile-stock_inside_window-meaning')).toBeNull();
    // Without the list there is no supplier to compare: the bar stays, with the direction alone and no ticks.
    const suppliersBar = screen.getByTestId('tile-supplier_on_time-bar');
    expect(suppliersBar).toHaveTextContent(/^higher is better$/);
    expect(suppliersBar.querySelectorAll('.strip-bar-tick')).toHaveLength(0);
  });
});

describe('the states before the figures', () => {
  it('says the figures are loading with the board', () => {
    show({ board: { state: 'loading' } });
    expect(screen.getByRole('status')).toHaveTextContent('Loading the figures with the board');
  });

  it('says why the figures could not be read, and reads the board again on Try again', async () => {
    const user = userEvent.setup();
    const { onRetry } = show({ board: { state: 'error', message: 'The plan could not be calculated.' } });
    expect(screen.getByRole('alert')).toHaveTextContent(
      'The figures come with the board, and the board could not be read: The plan could not be calculated.',
    );
    await user.click(screen.getByRole('button', { name: 'Try again' }));
    expect(onRetry).toHaveBeenCalledTimes(1);
  });

  it('says when an answer holds no figures yet', () => {
    show({ board: { state: 'ready', figures: [], boardPlanId: F.PLAN_ID } });
    expect(screen.getByRole('alert')).toHaveTextContent(S.NO_FIGURES);
    expect(screen.getByRole('button', { name: 'Try again' })).toBeInTheDocument();
  });
});

describe('the dashboard', () => {
  it('opens the IRIS BI dashboard in a new tab on an installation', () => {
    show({ dashboard: F.BI });
    const link = screen.getByRole('link', { name: 'Dashboard' });
    expect(link).toHaveAttribute('href', F.BI_ADDRESS);
    expect(link).toHaveAttribute('target', '_blank');
    expect(link).toHaveAttribute('rel', 'noopener');
    expect(link).toHaveAttribute('data-testid', 'open-bi-dashboard');
    expect(screen.queryByTestId('bi-dashboard-picture')).toBeNull();
    const signIn = screen.getByTestId('open-bi-dashboard-sign-in');
    expect(signIn).toHaveTextContent(
      "Opens the product's sign-in page: sign in as contrast_viewer (the install guide says where its password is).",
    );
    expect(link).toHaveAccessibleDescription(signIn.textContent!);
  });

  it("says where the dashboard's sign-in is when the workspace's answer carries it: the password is shown once, under Contest tasks", () => {
    const info = {
      ...F.info({ biDashboard: F.BI_ADDRESS }),
      dashboardSignIn: { userName: 'contrast_viewer' as const, password: 'test-only-pw-9' },
    };
    show({ dashboard: F.BI, info });
    const link = screen.getByRole('link', { name: 'Dashboard' });
    const signIn = screen.getByTestId('open-bi-dashboard-sign-in');
    expect(signIn).toHaveTextContent(
      /^Opens a sign-in page: its user and password are under Contest tasks\.$/,
    );
    expect(link).toHaveAccessibleDescription(signIn.textContent!);
    // No second password block here: the one under Contest tasks is the page's only one.
    expect(screen.queryByTestId('open-bi-dashboard-sign-in-password')).toBeNull();
    expect(screen.queryByRole('button', { name: 'Show the password' })).toBeNull();
  });

  it('shows a picture on the demo, said to be a picture, which opens at its own address', async () => {
    const user = userEvent.setup();
    show({ dashboard: F.PICTURE });
    const cell = screen.getByTestId('bi-dashboard-picture');
    expect(cell).toHaveAttribute('href', '/dashboard');
    expect(cell).toHaveTextContent('Picture of the dashboard; install to open it');
    expect(within(cell).getByRole('img')).toHaveAttribute('alt', S.PICTURE_ALT);
    expect(screen.queryByTestId('open-bi-dashboard')).toBeNull();
    await user.click(cell);
    const dialog = await screen.findByRole('dialog', { name: 'Picture of the IRIS BI dashboard' });
    expect(within(dialog).getByRole('img', { name: S.PICTURE_ALT })).toBeInTheDocument();
    expect(dialog).toHaveTextContent('Picture of the dashboard; install to open it');
    await user.click(within(dialog).getByRole('button', { name: 'Close' }));
    await waitFor(() => expect(screen.queryByRole('dialog')).toBeNull(), { timeout: 20_000 });
  });

  it('draws neither picture nor link when the demo build holds no picture', () => {
    show({ dashboard: null });
    expect(screen.queryByTestId('bi-dashboard-picture')).toBeNull();
    expect(screen.queryByTestId('open-bi-dashboard')).toBeNull();
    expect(screen.queryByText(/sign-in page/)).toBeNull();
    expect(screen.queryByRole('img')).toBeNull();
  });

  it('never leaves a broken image: a picture that fails to load takes its cell away', () => {
    show({ dashboard: F.PICTURE });
    fireEvent.error(within(screen.getByTestId('bi-dashboard-picture')).getByRole('img'));
    expect(screen.queryByTestId('bi-dashboard-picture')).toBeNull();
  });

  it('shows the board alone at the picture address on an installation', () => {
    show({ dashboard: F.BI }, '/dashboard');
    expect(screen.queryByRole('dialog')).toBeNull();
    expect(screen.getByTestId('strip')).toBeInTheDocument();
  });

  it('chooses the target from the workspace and the build', () => {
    const target = (
      info: Parameters<typeof dashboardTargetOf>[0],
      picture: boolean,
    ): DashboardTarget | null => dashboardTargetOf(info, picture);
    expect(target(F.info({ biDashboard: F.BI_ADDRESS }), false)).toEqual(F.BI);
    expect(target(F.info({ mode: 'demo' }), true)).toEqual(F.PICTURE);
    expect(target(F.info({ mode: 'demo' }), false)).toBeNull();
    expect(target(F.info({ mode: 'local' }), true)).toBeNull();
    expect(target(undefined, true)).toBeNull();
  });
});

describe('by keyboard', () => {
  it('reaches every control of the strip, and opens and closes the supplier list', async () => {
    const user = userEvent.setup();
    show();
    const order: string[] = [];
    for (let i = 0; i < 8; i++) {
      await user.tab();
      const el = document.activeElement as HTMLElement;
      order.push(el.getAttribute('aria-label') ?? el.textContent ?? '');
    }
    expect(order).toEqual([
      'How Suppliers on time is calculated',
      'Late deliveries by supplier',
      'How Stock too close to expiry to ship is calculated',
      'How Orders past their ship date is calculated',
      'How Humidity is calculated',
      'Humidity alerts',
      'Dashboard',
      expect.any(String),
    ]);
    // Back to the link, then Enter opens the list over the board; Escape closes it and gives the focus back.
    const link = screen.getByTestId('open-suppliers');
    act(() => link.focus());
    await user.keyboard('{Enter}');
    const dialog = await screen.findByRole('dialog', { name: 'Late deliveries by supplier' });
    expect(dialog).toBeInTheDocument();
    await user.keyboard('{Escape}');
    await waitFor(() => expect(screen.queryByRole('dialog')).toBeNull(), { timeout: 20_000 });
    await waitFor(() => expect(screen.getByTestId('open-suppliers')).toHaveFocus());
  });
});

describe('the strip on the page', () => {
  const context = { planId: F.PLAN_ID } as never;

  function page(board: (client: ReturnType<typeof createQueryClient>) => unknown) {
    vi.stubGlobal('fetch', () => Promise.reject(new Error('the strip sends no request of its own')));
    const client = createQueryClient();
    client.setQueryData(keys.start, { created: false, context });
    client.setQueryData(keys.info, F.info());
    void board(client);
    return render(
      <MantineProvider theme={theme}>
        <QueryClientProvider client={client}>
          <MemoryRouter>
            <Strip />
          </MemoryRouter>
        </QueryClientProvider>
      </MantineProvider>,
    );
  }

  it("reads the newest board answer's figures from the cache", async () => {
    page((client) =>
      client.setQueryData(keys.board('due_now'), {
        pages: [{ context: { planId: F.PLAN_ID }, figures: F.figures() }],
        pageParams: [undefined],
      }),
    );
    expect(await screen.findByTestId('tile-supplier_on_time')).toHaveTextContent('1,667 deliveries');
    expect(screen.getByTestId('open-suppliers')).toBeInTheDocument();
    // An installation with no dashboard address and no picture in this build: no cell.
    expect(screen.queryByTestId('open-bi-dashboard')).toBeNull();
  });

  it("says so when the board's newest read failed", async () => {
    page((client) =>
      client
        .prefetchInfiniteQuery({
          queryKey: keys.board('due_now'),
          initialPageParam: undefined,
          queryFn: () => {
            throw new ApiError({
              status: 500,
              code: 'internal',
              message: 'The server could not answer.',
              correlationId: null,
              details: null,
              retryAfter: null,
            });
          },
          retry: false,
        })
        .catch(() => undefined),
    );
    expect(await screen.findByTestId('strip-error')).toHaveTextContent('The server could not answer.');
  });

  it('waits for the board while it has not answered', () => {
    page(() => undefined);
    expect(screen.getByTestId('strip-loading')).toBeInTheDocument();
  });
});

describe("the suppliers' tile's small line", () => {
  it('shows the share late out of ten in short, described whole, where the answer lacks a figure of the most often late supplier', () => {
    const list = F.suppliersList();
    const [first, ...rest] = list.rows;
    const all = F.board.suppliers.find((r) => r.supplierId === 'ALL')!;
    const late = all.delivered - all.onTimeVsCommitted;
    const inTen = Math.floor((20 * late + all.delivered) / (2 * all.delivered));
    const none = { ...first.lateRequested, tenths: null };
    show({ board: F.ready({ bySupplier: { ...list, rows: [{ ...first, lateRequested: none }, ...rest] } }) });
    const note = screen.getByTestId('tile-supplier_on_time-late-in-ten');
    expect(note).toHaveTextContent(`${inTen} in 10 arrived late`);
    expect(note).toHaveAccessibleDescription(`${inTen} in 10 late against the promised date`);
  });
});
