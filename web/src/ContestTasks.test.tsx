import { fireEvent, screen, waitFor, within } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { afterEach, describe, expect, it, onTestFinished, vi } from 'vitest';
import { readFileSync } from 'node:fs';
import { resolve } from 'node:path';
import { getNextLot } from '@/api/client';
import { cellDate } from '@/api/format';
import { infoAgainMs, INFO_AGAIN_MS } from '@/api/hooks';
import type { WorkspaceInfo } from '@/api/types';
import { splitFigure } from '@/taskFigure';
import { standInDashboardPicture } from '@/panels/strip';
import { gate } from '@/devmock/testing';
import { axeViolations } from '@/test/a11y';
import { renderPage } from '@/test/app';

afterEach(() => {
  vi.unstubAllGlobals();
  standInDashboardPicture(null);
  window.location.hash = '';
  localStorage.clear();
});

const BI = '/contrast/bi/viewer';
const tasks = () => screen.getByRole('navigation', { name: 'Contest tasks' });
const figure = (id: string) => screen.getByTestId(`contest-task-${id}-figure`).textContent;
/** A link's name as a screen reader hears it; jsdom puts a space between the spans before the comma a browser does not. */
const spoken = (name: string) =>
  new RegExp(`^${name.replace(/[.*+?^${}()|[\]\\]/g, '\\$&').replace(/,/g, ' ?,')}$`);

describe('a figure split into its number and its words', () => {
  it('keeps every word in its order and takes the number with its unit', () => {
    expect(splitFigure('40.4% late against the promised date')).toEqual({
      before: '',
      join: '',
      number: '40.4%',
      after: ' late against the promised date',
    });
    expect(splitFigure('damp spell, 11 hours (replay)')).toEqual({
      before: 'damp spell',
      join: ', ',
      number: '11 hours',
      after: ' (replay)',
    });
    expect(splitFigure('first to expire that may still ship')).toBeNull();
  });
});

describe('the block of contest tasks', () => {
  it("draws four rows, each the contest's name for the task and one figure from an answer", async () => {
    renderPage('#/', { biDashboard: BI, humidity: 'replay' });
    await waitFor(() => expect(within(tasks()).getAllByRole('link')).toHaveLength(4), { timeout: 20_000 });
    expect(screen.getByRole('heading', { level: 2, name: 'Contest tasks' })).toBeInTheDocument();
    const names = within(tasks())
      .getAllByRole('link')
      .map((a) => a.querySelector('.app-task-name')?.textContent);
    expect(names).toEqual(['Late deliveries by supplier', 'Next lot to use', 'Humidity alerts', 'Dashboard']);
    // The share late over all suppliers, as the supplier list's "All suppliers" row has it.
    expect(figure('suppliers')).toBe('40.4% late against the promised date');
    expect(figure('next-lot')).toBe('first to expire that may still ship');
    // The header chip's own words less their first.
    expect(screen.getByTestId('humidity-chip').textContent).toBe('Humidity: damp spell, 11 hours (replay)');
    expect(figure('humidity')).toBe('damp spell, 11 hours (replay)');
    // The row says before the press that a sign-in page comes first.
    expect(figure('dashboard')).toBe('IRIS BI, opens a sign-in page');
    expect(await axeViolations(screen.getByTestId('contest-tasks'))).toEqual([]);
  }, 60_000);

  it('opens each task from its row: the supplier list, the next lot, humidity and the dashboard in a new tab', async () => {
    renderPage('#/', { biDashboard: BI, humidity: 'replay' });
    await screen.findByTestId('contest-task-humidity-figure', {}, { timeout: 20_000 });
    await screen.findByTestId('contest-task-dashboard-figure', {}, { timeout: 20_000 });
    expect(screen.getByTestId('contest-task-suppliers')).toHaveAttribute('href', '#/suppliers');
    expect(screen.getByTestId('contest-task-next-lot')).toHaveAttribute('href', '#/next-lot');
    expect(screen.getByTestId('contest-task-humidity')).toHaveAttribute('href', '#/humidity');
    const dashboard = screen.getByTestId('contest-task-dashboard');
    expect(dashboard).toHaveAttribute('href', BI);
    expect(dashboard).toHaveAttribute('target', '_blank');
    expect(dashboard).toHaveAttribute('rel', 'noopener');
    // A screen reader hears that it opens a new tab too.
    expect(
      screen.getByRole('link', { name: /^Dashboard IRIS BI, opens a sign-in page \(opens a new tab\)$/ }),
    ).toBe(dashboard);
    // Under the row, before the press: the account the product's sign-in page asks for. The other rows have none.
    const signIn = screen.getByTestId('contest-task-dashboard-sign-in');
    expect(signIn).toHaveTextContent(
      "Opens the product's sign-in page: sign in as contrast_viewer (the install guide says where its password is).",
    );
    expect(dashboard).toHaveAccessibleDescription(signIn.textContent!);
    // Only the dashboard's row speaks of a sign-in page: its second line and the account line under it.
    for (const id of ['suppliers', 'next-lot', 'humidity'])
      expect(screen.getByTestId(`contest-task-${id}`).closest('li')).not.toHaveTextContent(/sign-in page/);
    expect(within(tasks()).getAllByText(/sign-in page/)).toHaveLength(2);
  });

  it('draws the dashboard row as plain text on an installation whose dashboard is not ready yet', async () => {
    renderPage('#/', { humidity: 'replay' });
    await screen.findByTestId('contest-task-suppliers-figure', {}, { timeout: 20_000 });
    await screen.findByTestId('contest-task-humidity-figure', {}, { timeout: 20_000 });
    const row = screen.getByTestId('contest-task-dashboard');
    expect(row.tagName).toBe('SPAN');
    expect(row).not.toHaveAttribute('href');
    expect(figure('dashboard')).toBe('ready in a minute');
    expect(screen.queryByTestId('open-bi-dashboard')).toBeNull();
    expect(screen.queryByTestId('contest-task-dashboard-sign-in')).toBeNull();
    expect(within(tasks()).getAllByRole('link')).toHaveLength(3);
    expect(within(tasks()).getAllByRole('listitem')).toHaveLength(4);
  });

  it('keeps its four rows in their order on a first start with no reading and no dashboard, and says why', async () => {
    renderPage('#/', { startState: 'raising', analysisMs: 86_400_000 });
    // The four rows are there from the box's first drawing, before any answer, so nothing moves.
    const box = await screen.findByTestId('contest-tasks', {}, { timeout: 20_000 });
    const names = () => [...box.querySelectorAll('.app-task-name')].map((n) => n.textContent);
    expect(names()).toEqual([
      'Late deliveries by supplier',
      'Next lot to use',
      'Humidity alerts',
      'Dashboard',
    ]);
    await screen.findByTestId('contest-task-humidity-figure', {}, { timeout: 20_000 });
    expect(figure('humidity')).toBe('no readings yet');
    expect(screen.getByTestId('contest-task-humidity')).not.toHaveAttribute('href');
    expect(figure('dashboard')).toBe('ready in a minute');
    expect(names()).toEqual([
      'Late deliveries by supplier',
      'Next lot to use',
      'Humidity alerts',
      'Dashboard',
    ]);
    await screen.findByTestId('contest-task-suppliers-figure', {}, { timeout: 20_000 });
    expect(
      within(tasks())
        .getAllByRole('link')
        .map((a) => a.getAttribute('data-testid')),
    ).toEqual(['contest-task-suppliers', 'contest-task-next-lot']);
    expect(await axeViolations(box)).toEqual([]);
  }, 60_000);

  it("reads an installation's workspace again while its weather pass or its dashboard is to come", () => {
    const info = (mode: string, humidity: unknown, biDashboard: string | null) =>
      ({ mode, humidity, links: { biDashboard } }) as unknown as WorkspaceInfo;
    expect(infoAgainMs(info('local', null, null))).toBe(INFO_AGAIN_MS);
    expect(infoAgainMs(info('local', {}, null))).toBe(INFO_AGAIN_MS);
    expect(infoAgainMs(info('local', null, BI))).toBe(INFO_AGAIN_MS);
    expect(infoAgainMs(info('local', {}, BI))).toBe(false);
    expect(infoAgainMs(info('demo', null, null))).toBe(false);
    expect(infoAgainMs(undefined)).toBe(false);
  });

  it('says on the demo, with no picture in the build, what the dashboard is on an installation', async () => {
    renderPage('#/', { workspace: 'visitor' });
    await screen.findByTestId('contest-task-dashboard-figure', {}, { timeout: 20_000 });
    expect(figure('dashboard')).toBe('Not in this demo: on an installation it opens the IRIS BI dashboard');
    const row = screen.getByTestId('contest-task-dashboard');
    expect(row).not.toHaveAttribute('href');
    expect(row).toHaveClass('app-task-waiting');
    // The demo never sends the dashboard's sign-in, so no password line is drawn.
    expect(screen.queryByTestId('contest-task-dashboard-sign-in')).toBeNull();
    // A row with nothing to open takes no link's hover: its style sheet says so.
    const css = readFileSync(resolve(__dirname, 'app.css'), 'utf8');
    expect(css).toMatch(/\.app-task\.app-task-waiting:hover \{\s*background: none;\s*\}/);
    expect(css).toMatch(
      /\.app-task\.app-task-waiting:hover \.app-task-name \{\s*text-decoration: none;\s*\}/,
    );
  });

  it('keeps the dashboard\'s sign-in folded under its row until "Show the sign-in" is pressed: no password, Show or Copy before', async () => {
    const user = userEvent.setup();
    renderPage('#/', { biDashboard: BI, humidity: 'replay', viewerPassword: 'test-only-pw-6' });
    const toggle = await screen.findByRole('button', { name: 'Show the sign-in' }, { timeout: 20_000 });
    const block = screen.getByTestId('contest-tasks');
    // The row's link and its second line stay; the sign-in, its password and its buttons are not drawn yet.
    expect(screen.getByTestId('contest-task-dashboard')).toHaveAttribute('target', '_blank');
    // The row names the user to sign in as; the password stays folded.
    expect(figure('dashboard')).toBe('IRIS BI dashboards · sign in as contrast_viewer');
    expect(toggle).toHaveAttribute('aria-expanded', 'false');
    const box = document.getElementById(toggle.getAttribute('aria-controls')!);
    expect(box).not.toBeNull();
    expect(screen.queryByTestId('contest-task-dashboard-sign-in')).toBeNull();
    expect(block).not.toHaveTextContent('test-only-pw-6');
    expect(block).not.toHaveTextContent('\u2022'.repeat(12));
    expect(block).not.toHaveTextContent('user contrast_viewer');
    expect(within(block).queryByRole('button', { name: 'Show the password' })).toBeNull();
    expect(within(block).queryByRole('button', { name: 'Copy the password' })).toBeNull();
    // Nothing describes the link by a line that is not there.
    expect(screen.getByTestId('contest-task-dashboard')).not.toHaveAttribute('aria-describedby');
    expect(await axeViolations(block)).toEqual([]);

    await user.click(toggle);
    expect(toggle).toHaveAttribute('aria-expanded', 'true');
    expect(toggle).toHaveAccessibleName('Hide the sign-in');
    const line = within(box!).getByTestId('contest-task-dashboard-sign-in');
    expect(line).toHaveTextContent('user contrast_viewer');
    expect(within(line).getByRole('button', { name: 'Show the password' })).toBeInTheDocument();
    expect(within(line).getByRole('button', { name: 'Copy the password' })).toBeInTheDocument();
    expect(within(line).getByTestId('contest-task-dashboard-sign-in-password')).toHaveTextContent(
      '\u2022'.repeat(12),
    );
    expect(block).not.toHaveTextContent('test-only-pw-6');
    expect(await axeViolations(block)).toEqual([]);

    // Folded again by the same button.
    await user.click(toggle);
    expect(toggle).toHaveAttribute('aria-expanded', 'false');
    expect(toggle).toHaveAccessibleName('Show the sign-in');
    expect(screen.queryByTestId('contest-task-dashboard-sign-in')).toBeNull();
  }, 60_000);

  it("gives the dashboard's read-only sign-in under its row on a local install: the user, the password hidden, Show and Copy", async () => {
    // user-event stands in for the clipboard, so what Copy writes can be read back.
    const user = userEvent.setup();
    renderPage('#/', { biDashboard: BI, humidity: 'replay', viewerPassword: 'test-only-pw-7' });
    await user.click(await screen.findByRole('button', { name: 'Show the sign-in' }, { timeout: 20_000 }));
    const line = await screen.findByTestId('contest-task-dashboard-sign-in', {}, { timeout: 20_000 });
    await waitFor(() => expect(line).toHaveTextContent('user contrast_viewer'), { timeout: 20_000 });
    expect(line).toHaveTextContent(
      'The dashboard asks you to sign in: user contrast_viewer, with this password.',
    );
    // The sentence about the install guide is gone where the password is given.
    expect(line).not.toHaveTextContent('install guide');
    const password = screen.getByTestId('contest-task-dashboard-sign-in-password');
    expect(password).toHaveTextContent('\u2022'.repeat(12));
    expect(line).not.toHaveTextContent('test-only-pw-7');
    // The link is described by the sentence alone, never by the password.
    expect(screen.getByTestId('contest-task-dashboard')).toHaveAccessibleDescription(
      'The dashboard asks you to sign in: user contrast_viewer, with this password.',
    );
    await user.click(within(line).getByRole('button', { name: 'Show the password' }));
    expect(password).toHaveTextContent('test-only-pw-7');
    expect(within(line).getByRole('button', { name: 'Hide the password' })).toHaveAttribute(
      'aria-pressed',
      'true',
    );
    await user.click(within(line).getByRole('button', { name: 'Hide the password' }));
    expect(password).not.toHaveTextContent('test-only-pw-7');
    await user.click(within(line).getByRole('button', { name: 'Copy the password' }));
    expect(await navigator.clipboard.readText()).toBe('test-only-pw-7');
    expect(screen.getByTestId('contest-task-dashboard-sign-in-copied')).toHaveTextContent('Copied.');
    expect(await axeViolations(screen.getByTestId('contest-tasks'))).toEqual([]);
  }, 60_000);

  it('shows the password to copy by hand where the browser refuses the clipboard', async () => {
    const kept = Object.getOwnPropertyDescriptor(navigator, 'clipboard');
    Object.defineProperty(navigator, 'clipboard', {
      configurable: true,
      value: { writeText: () => Promise.reject(new Error('denied')) },
    });
    onTestFinished(() => {
      if (kept) Object.defineProperty(navigator, 'clipboard', kept);
      else delete (navigator as { clipboard?: unknown }).clipboard;
    });
    renderPage('#/', { biDashboard: BI, humidity: 'replay', viewerPassword: 'test-only-pw-8' });
    fireEvent.click(await screen.findByRole('button', { name: 'Show the sign-in' }, { timeout: 20_000 }));
    const line = await screen.findByTestId('contest-task-dashboard-sign-in', {}, { timeout: 20_000 });
    await waitFor(() => expect(line).toHaveTextContent('user contrast_viewer'), { timeout: 20_000 });
    // A plain click: user-event would put its own clipboard back in place of the refusing one.
    fireEvent.click(within(line).getByRole('button', { name: 'Copy the password' }));
    await waitFor(() =>
      expect(screen.getByTestId('contest-task-dashboard-sign-in-password')).toHaveTextContent(
        'test-only-pw-8',
      ),
    );
    expect(screen.getByTestId('contest-task-dashboard-sign-in-copied')).toHaveTextContent(
      'This browser does not allow copying here: select the password and copy it.',
    );
  }, 60_000);

  it("draws the dashboard row on the demo once the build holds the dashboard's picture, and opens the picture", async () => {
    standInDashboardPicture(
      'data:image/svg+xml,%3Csvg%20xmlns%3D%22http%3A%2F%2Fwww.w3.org%2F2000%2Fsvg%22%2F%3E',
    );
    const user = userEvent.setup();
    renderPage('#/', { workspace: 'visitor' });
    await screen.findByTestId('contest-task-dashboard-figure', {}, { timeout: 20_000 });
    const row = screen.getByTestId('contest-task-dashboard');
    expect(row).toHaveAttribute('href', '#/dashboard');
    expect(row).not.toHaveAttribute('target');
    expect(figure('dashboard')).toBe('IRIS BI, picture');
    await user.click(row);
    expect(
      await screen.findByRole('dialog', { name: 'Picture of the IRIS BI dashboard' }),
    ).toBeInTheDocument();
  });

  it('opens the supplier list from its row over the board, and Close comes back with the board as it was', async () => {
    const user = userEvent.setup();
    renderPage('#/');
    const link = await screen.findByTestId('contest-task-suppliers', {}, { timeout: 20_000 });
    await user.click(await screen.findByRole('link', { name: 'Lakeview Supermarket' }));
    await screen.findByTestId('evidence-panel', {}, { timeout: 20_000 });
    await user.click(link);
    const dialog = await screen.findByRole('dialog', { name: 'Late deliveries by supplier' });
    expect(window.location.hash).toBe('#/suppliers');
    await user.click(within(dialog).getByRole('button', { name: 'Close' }));
    await waitFor(
      () => expect(screen.queryByRole('dialog', { name: 'Late deliveries by supplier' })).toBeNull(),
      { timeout: 20_000 },
    );
    expect(window.location.hash).toMatch(/^#\/orders\//);
  }, 60_000);

  it('opens humidity wide over the board from the keyboard: focus on its heading, Escape back to the row', async () => {
    const user = userEvent.setup();
    renderPage('#/', { humidity: 'replay' });
    await screen.findByTestId('contest-task-humidity-figure', {}, { timeout: 20_000 });
    const row = screen.getByTestId('contest-task-humidity');
    await user.click(await screen.findByRole('link', { name: 'Lakeview Supermarket' }));
    await screen.findByTestId('evidence-panel', {}, { timeout: 20_000 });
    // The window is minimised first: the board behind the open window cannot be reached.
    await user.click(screen.getByRole('button', { name: 'Minimise' }));
    // The tab takes the focus a frame after Minimise; the row is focused only once it has.
    await waitFor(() => expect(screen.getByRole('button', { name: /^Restore Why not\?/ })).toHaveFocus());
    const before = window.location.hash;
    row.focus();
    await user.keyboard('{Enter}');
    const dialog = await screen.findByRole('dialog', { name: 'Humidity alerts' });
    expect(window.location.hash).toBe('#/humidity');
    await waitFor(() =>
      expect(within(dialog).getByRole('heading', { name: 'Humidity alerts' })).toHaveFocus(),
    );
    expect((await within(dialog).findByTestId('humidity-first-line')).textContent).toMatch(
      /^Humidity alert: /,
    );
    await user.keyboard('{Escape}');
    await waitFor(() => expect(screen.queryByRole('dialog', { name: 'Humidity alerts' })).toBeNull(), {
      timeout: 20_000,
    });
    expect(window.location.hash).toBe(before);
    await waitFor(() => expect(screen.getByTestId('contest-task-humidity')).toHaveFocus());
  }, 60_000);

  it('opens the next lot with the focus on its heading, and Close comes back to the row', async () => {
    const user = userEvent.setup();
    renderPage('#/');
    const row = await screen.findByTestId('contest-task-next-lot', {}, { timeout: 20_000 });
    await user.click(await screen.findByRole('link', { name: 'Lakeview Supermarket' }));
    await screen.findByTestId('evidence-panel', {}, { timeout: 20_000 });
    // The window is minimised first: the board behind the open window cannot be reached.
    await user.click(screen.getByRole('button', { name: 'Minimise' }));
    await user.click(row);
    const dialog = await screen.findByRole('dialog', { name: 'Next lot to use' });
    await waitFor(() =>
      expect(within(dialog).getByRole('heading', { name: 'Next lot to use' })).toHaveFocus(),
    );
    await within(dialog).findByTestId('next-lot-answer', {}, { timeout: 20_000 });
    await user.click(within(dialog).getByTestId('next-lot-close'));
    await waitFor(() => expect(screen.queryByRole('dialog', { name: 'Next lot to use' })).toBeNull(), {
      timeout: 20_000,
    });
    expect(window.location.hash).toMatch(/^#\/orders\//);
    await waitFor(() => expect(screen.getByTestId('contest-task-next-lot')).toHaveFocus());
  }, 60_000);

  it('keeps an address that opens a view of its own on a first visit, and the view over the board after it', async () => {
    const user = userEvent.setup();
    renderPage('#/humidity', { humidity: 'replay' });
    expect(await screen.findByRole('dialog', { name: 'Humidity alerts' })).toBeInTheDocument();
    await screen.findByTestId('order-row-93', {}, { timeout: 20_000 });
    // The board and the workspace (which names the start order) have both answered, so the first visit has had its
    // chance: the view stays.
    await screen.findByTestId('contest-task-humidity-figure', {}, { timeout: 20_000 });
    expect(window.location.hash).toBe('#/humidity');
    expect(screen.getByRole('dialog', { name: 'Humidity alerts' })).toBeInTheDocument();
    await user.click(screen.getByTestId('humidity-close'));
    await waitFor(() => expect(screen.queryByRole('dialog', { name: 'Humidity alerts' })).toBeNull(), {
      timeout: 20_000,
    });
    // Opened straight from its address, Close goes to the board, which then selects the start order.
    expect(window.location.hash).toMatch(/^#\/(orders\/[^/]+)?$/);
  });

  it('comes at the foot on a phone, after Release, the board and its figures', () => {
    const css = readFileSync(resolve(process.cwd(), 'src', 'app.css'), 'utf8');
    // The first grid of app.css is the narrow screen's; the wide screen's comes inside its media query.
    const narrow = /\.app-home \{[^}]*grid-template-areas: ([^;]+);/.exec(css)?.[1];
    expect(narrow).toBe("'shortages' 'release' 'orders' 'strip' 'tasks'");
    const withEvidence = /\.app-home:has\(> \.app-evidence\) \{[^}]*grid-template-areas: ([^;]+);/.exec(
      css,
    )?.[1];
    expect(withEvidence).toBe("'shortages' 'release' 'orders' 'strip' 'evidence' 'tasks'");
  });

  it("names the dashboard's user on its row where the workspace's answer gives it, and not where it does not", async () => {
    renderPage('#/', { biDashboard: BI, humidity: 'replay', viewerPassword: 'test-only-pw-10' });
    await screen.findByRole('button', { name: 'Show the sign-in' }, { timeout: 20_000 });
    expect(figure('dashboard')).toBe('IRIS BI dashboards · sign in as contrast_viewer');
    expect(screen.getByTestId('contest-tasks')).not.toHaveTextContent('test-only-pw-10');
    expect(
      screen.getByRole('link', {
        name: /^Dashboard IRIS BI dashboards · sign in as contrast_viewer \(opens a new tab\)$/,
      }),
    ).toBe(screen.getByTestId('contest-task-dashboard'));
  }, 60_000);

  it('keeps the plain words on the row of a dashboard whose answer gives no sign-in', async () => {
    renderPage('#/', { biDashboard: BI, humidity: 'replay' });
    await screen.findByTestId('contest-task-dashboard-figure', {}, { timeout: 20_000 });
    expect(figure('dashboard')).toBe('IRIS BI, opens a sign-in page');
    expect(figure('dashboard')).not.toContain('contrast_viewer');
  }, 60_000);
});

describe("the contest tasks' rows state their answers", () => {
  const WAIT = 20_000;
  const PART = 'PART004';
  const row = (id: string) => screen.getByTestId(`contest-task-${id}`);
  const note = (id: string) => screen.queryByTestId(`contest-task-${id}-note`)?.textContent ?? null;
  /** The mock's own answer to GET /lots/next for one unit of the example ingredient, as the row's words. */
  async function lotWords() {
    const answer = await getNextLot({ part: PART, quantity: 1 });
    const lot = answer.lot!;
    return {
      number: `Lot ${lot.lotId.slice(0, 8)}`,
      words: `expires ${cellDate(lot.expiry!).replace(/^\w+ /, '')}`,
      partName: answer.partName,
    };
  }

  it('names the next lot and its expiry on the row, the ingredient under its name, read from the board', async () => {
    renderPage('#/', { humidity: 'replay', lotExample: PART });
    await waitFor(() => expect(row('next-lot').querySelector('.app-task-num')).not.toBeNull(), {
      timeout: WAIT,
    });
    const want = await lotWords();
    // The figures come from the answer, never typed here: the first eight characters of the lot and its date.
    expect(want.number).toMatch(/^Lot [0-9a-f]{8}$/);
    expect(row('next-lot').querySelector('.app-task-num')?.textContent).toBe(want.number);
    expect(row('next-lot').querySelector('.app-task-unit')?.textContent).toBe(want.words);
    expect(figure('next-lot')).toBe(`${want.number}, ${want.words}`);
    expect(note('next-lot')).toBe(want.partName);
    expect(
      screen.getByRole('link', {
        name: spoken(`Next lot to use ${want.partName} ${want.number}, ${want.words}`),
      }),
    ).toBe(row('next-lot'));
    expect(screen.getByTestId('contest-tasks')).not.toHaveTextContent('first to expire that may still ship');
    // The row still opens the next lot's view.
    expect(row('next-lot')).toHaveAttribute('href', '#/next-lot');
    expect(await axeViolations(screen.getByTestId('contest-tasks'))).toEqual([]);
  }, 60_000);

  it("keeps the row's words, with no note, where the board gives no next lot", async () => {
    renderPage('#/', { humidity: 'replay' });
    await screen.findByTestId('contest-task-suppliers-figure', {}, { timeout: WAIT });
    expect(figure('next-lot')).toBe('first to expire that may still ship');
    expect(note('next-lot')).toBeNull();
    expect(row('next-lot').querySelector('.app-task-num')).toBeNull();
  }, 60_000);

  it('says "No lot" over "may still ship" where no lot of the ingredient may ship', async () => {
    const { api, client } = renderPage('#/', { humidity: 'replay', lotExample: PART });
    // The board's answer as an instance gives it for an ingredient none of whose lots may ship, read again.
    vi.stubGlobal('fetch', async (input: RequestInfo | URL, init?: RequestInit) => {
      const url =
        typeof input === 'string' || input instanceof URL
          ? new URL(String(input), 'http://localhost')
          : input.url;
      const answer = await api.handle(new Request(url, init));
      if (!new URL(String(url)).pathname.endsWith('/board') || answer.status !== 200) return answer;
      const body = (await answer.json()) as { nextLot: Record<string, unknown> | null };
      body.nextLot = { ...body.nextLot, lotId: null, expiry: null };
      return new Response(JSON.stringify(body), { status: 200, headers: answer.headers });
    });
    await screen.findByTestId('contest-task-suppliers-figure', {}, { timeout: WAIT });
    await client.refetchQueries({ queryKey: ['board'] });
    await waitFor(() => expect(row('next-lot').querySelector('.app-task-num')?.textContent).toBe('No lot'), {
      timeout: WAIT,
    });
    expect(row('next-lot').querySelector('.app-task-unit')?.textContent).toBe('may still ship');
    expect(note('next-lot')).toBe((await getNextLot({ part: PART, quantity: 1 })).partName);
    expect(screen.getByRole('link', { name: /^Next lot to use .+ No lot may still ship$/ })).toBe(
      row('next-lot'),
    );
  }, 60_000);

  it("shows no lot after the reader's own release until the board is read again, then the lot after it", async () => {
    const user = userEvent.setup();
    let armed = false;
    const held = gate();
    renderPage('#/', {
      humidity: 'replay',
      lotExample: PART,
      answerDelayMs: (path, method) => (armed && method === 'GET' && path === '/board' ? held.closed : 0),
    });
    await waitFor(() => expect(row('next-lot').querySelector('.app-task-num')).not.toBeNull(), {
      timeout: WAIT,
    });
    await user.click(
      within(screen.getByRole('region', { name: 'Release' })).getByRole('button', {
        name: /^Review today's release/,
      }),
    );
    const review = await screen.findByRole('dialog', { name: 'Release review' }, { timeout: WAIT });
    armed = true;
    await user.click(within(review).getByRole('button', { name: /^Release these [\d,]+ orders$/ }));
    await waitFor(() => expect(row('next-lot').querySelector('.app-task-num')).toBeNull(), { timeout: WAIT });
    // Held: the row keeps its two lines and shows neither a lot nor the words it shows where the board gives none.
    expect(row('next-lot').querySelectorAll('.app-task-figure')).toHaveLength(1);
    expect(screen.getByTestId('contest-tasks')).not.toHaveTextContent('first to expire that may still ship');
    expect(note('next-lot')).toBeNull();
    held.open();
    await waitFor(() => expect(row('next-lot').querySelector('.app-task-num')).not.toBeNull(), {
      timeout: WAIT,
    });
    // Once the board answers again, the lot of the plan after the release: the call's answer read now.
    const want = await lotWords();
    expect(figure('next-lot')).toBe(`${want.number}, ${want.words}`);
    expect(screen.getByTestId('contest-tasks')).not.toHaveTextContent('first to expire that may still ship');
  }, 60_000);
});

describe("the humidity row names the spell's issue", () => {
  const WAIT = 20_000;
  const note = () => screen.queryByTestId('contest-task-humidity-note')?.textContent ?? null;
  /** The page as it is, with the spell's issue in every answer that carries it (the workspace's and the status's) set to `issue`. */
  async function withIssue(issue: { uid: string; status: string } | null) {
    const { api, client } = renderPage('#/', { humidity: 'replay' });
    vi.stubGlobal('fetch', async (input: RequestInfo | URL, init?: RequestInit) => {
      const url =
        typeof input === 'string' || input instanceof URL
          ? new URL(String(input), 'http://localhost')
          : input.url;
      const answer = await api.handle(new Request(url, init));
      const path = new URL(String(url)).pathname;
      if (answer.status !== 200 || !/\/(workspace|weather\/status)$/.test(path)) return answer;
      const body = (await answer.json()) as {
        humidity?: { humidityIssue?: unknown } | null;
        humidityIssue?: unknown;
      };
      if (body.humidity) body.humidity.humidityIssue = issue;
      if ('humidityIssue' in body) body.humidityIssue = issue;
      return new Response(JSON.stringify(body), { status: 200, headers: answer.headers });
    });
    await screen.findByTestId('contest-task-humidity-figure', {}, { timeout: WAIT });
    await client.refetchQueries();
  }

  it('says "issue open" under its name while the replay\'s issue is in its workflow', async () => {
    renderPage('#/', { humidity: 'replay' });
    await waitFor(() => expect(note()).toBe('issue open'), { timeout: WAIT });
    // The hours and their words stay at the right as before.
    expect(figure('humidity')).toBe('damp spell, 11 hours (replay)');
    expect(
      screen.getByRole('link', { name: spoken('Humidity alerts issue open damp spell, 11 hours (replay)') }),
    ).toBe(screen.getByTestId('contest-task-humidity'));
    expect(await axeViolations(screen.getByTestId('contest-tasks'))).toEqual([]);
  }, 60_000);

  it('says "issue closed" once the issue is closed', async () => {
    await withIssue({ uid: 'CONTRAST-H-closed', status: 'closed' });
    await waitFor(() => expect(note()).toBe('issue closed'), { timeout: WAIT });
    expect(figure('humidity')).toBe('damp spell, 11 hours (replay)');
  }, 60_000);

  it('says nothing of an issue where the spell has none', async () => {
    await withIssue(null);
    await waitFor(() => expect(screen.getByTestId('contest-task-humidity')).not.toHaveTextContent('issue'), {
      timeout: WAIT,
    });
    expect(note()).toBeNull();
    expect(figure('humidity')).toBe('damp spell, 11 hours (replay)');
  }, 60_000);

  it('says nothing of an issue where there are no readings yet', async () => {
    renderPage('#/', { humidity: 'no_readings' });
    await waitFor(() => expect(figure('humidity')).toBe('no readings yet'), { timeout: WAIT });
    expect(note()).toBeNull();
  }, 60_000);
});
