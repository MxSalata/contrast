import { MantineProvider } from '@mantine/core';
import { QueryClientProvider } from '@tanstack/react-query';
import { act, fireEvent, render, screen, waitFor, within } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { afterEach, describe, expect, it, vi } from 'vitest';
import { App } from '@/App';
import { createQueryClient, keys } from '@/api/hooks';
import { TourProvider } from '@/kit/tour';
import { TOUR } from '@/tour';
import type { WorkspaceInfo } from '@/api/types';
import * as W from '@/api/words';
import { createMockApi } from '@/devmock/api';
import { gate, mockApi } from '@/devmock/testing';
import { axeViolations } from '@/test/a11y';
import { Header, HEADER_HEIGHT_PROPERTY, rulesInForce, type CalculationDrawerSlot } from './Header';
import { renderHeaderPage } from './test-page';
import { CHIP_TITLES, DEMO_WORKSPACE, PRIORITY_TOOLTIP, RESET_IDLE } from './words';

afterEach(() => {
  vi.unstubAllGlobals();
  window.location.hash = '';
  localStorage.clear();
});

function renderPage(options: Parameters<typeof mockApi>[0] = {}) {
  const mock = mockApi(options);
  document.documentElement.lang = 'en-GB';
  document.title = 'Contrast';
  window.scrollTo = () => {};
  localStorage.setItem('contrast.board.selectedOrder', 'an-earlier-visit');
  render(<App client={createQueryClient()} />);
  return mock;
}

async function workspace(api: ReturnType<typeof mockApi>['api']): Promise<WorkspaceInfo> {
  return (await api.handle(new Request('http://localhost/contrast/api/v1/workspace'))).json();
}

/** The shelf-life chip's sentence for the reading of the shelf life's last day the workspace answers with. */
const shelfLifeSentence = (info: WorkspaceInfo) =>
  CHIP_TITLES[info.rules.shelfLifeLastDay === 'too_soon' ? 'shelf-life-too-soon' : 'shelf-life'];

describe('the header on the Friday snapshot (AC-16)', () => {
  it("lists the rules in force in AC-16's words, each from the workspace's answer", async () => {
    const { api } = renderPage();
    const list = await screen.findByRole('list', { name: W.RULES_IN_FORCE }, { timeout: 20_000 });
    const info = await workspace(api);
    const items = within(list)
      .getAllByRole('listitem')
      .map((li) => li.textContent);
    expect(items).toEqual([
      'Snapshot: Fri 11 Dec 2026 (supplied data)',
      'Priority: committed ship date, then date placed',
      'Shelf life: 21 days, last day does not count',
      'Ranked by rules, no language model',
    ]);
    expect(info.context.planningDate).toBe(api.reference.planningDate);
    expect(items[2]).toContain(`${api.reference.shelfLifeDays} days, last day does not count`);
    // The engine's version is listed in "How this was calculated", with the plan, not among the chips.
    expect(screen.queryByText(/Engine \d+\.\d+\.\d+/)).toBeNull();
    expect(rulesInForce(info).map((r) => r.text)).toContain(`Engine ${info.rules.engineVersion}`);
  });

  it("explains every chip with the page's one tooltip and none with a native title: one plain sentence each, the priority chip its own", async () => {
    renderPage();
    const list = await screen.findByRole('list', { name: W.RULES_IN_FORCE }, { timeout: 20_000 });
    const chips = within(list).getAllByRole('listitem');
    expect(chips.length).toBeGreaterThanOrEqual(3);
    for (const chip of chips) {
      const id = chip.dataset.testid!.slice('header-rule-'.length);
      // The browser's own tooltip looks and behaves unlike the page's: no chip carries one, nor anything inside it.
      expect(chip).not.toHaveAttribute('title');
      expect(chip.querySelector('[title]')).toBeNull();
      // Every fact is a button, and its sentence describes the button (the shelf life's also opens both readings). The
      // shelf life's sentence is the workspace's reading's: the development workspace's last day is too soon.
      const button = within(chip).getByRole('button');
      expect(button.tagName).toBe('BUTTON');
      const hint =
        id === 'priority'
          ? PRIORITY_TOOLTIP
          : id === 'shelf-life'
            ? CHIP_TITLES['shelf-life-too-soon']
            : CHIP_TITLES[id];
      expect(button).toHaveAccessibleDescription(hint);
      // Rules mode names what is not asked as the options' own chip and How this was calculated do.
      if (id === 'mode') expect(hint).toContain('no language model is asked');
      if (id === 'priority') continue;
      // One sentence, with no figure in it: the chip itself carries the workspace's figures.
      expect(hint).toMatch(/^[A-Z][^.]*\.$/);
      expect(hint).not.toMatch(/\d/);
    }
  });

  it("opens the same tooltip for every chip on hover and on keyboard focus, the shelf life's on its button", async () => {
    const { api } = renderPage();
    const list = await screen.findByRole('list', { name: W.RULES_IN_FORCE }, { timeout: 20_000 });
    const sentence = shelfLifeSentence(await workspace(api));
    for (const li of within(list).getAllByRole('listitem')) {
      const id = li.dataset.testid!.slice('header-rule-'.length);
      // Each fact is a button: the button is what takes the focus and the pointer.
      const target = within(li).getByRole('button');
      const hint = id === 'priority' ? PRIORITY_TOOLTIP : id === 'shelf-life' ? sentence : CHIP_TITLES[id];
      act(() => target.focus());
      const shown = await screen.findByRole('tooltip');
      expect(shown).toHaveTextContent(hint);
      expect(shown).toHaveAttribute('data-testid', `header-${id}-tooltip`);
      act(() => target.blur());
      await waitFor(() => expect(screen.queryByRole('tooltip')).toBeNull());
      fireEvent.mouseEnter(target);
      expect(await screen.findByRole('tooltip')).toHaveTextContent(hint);
      fireEvent.mouseLeave(target);
      await waitFor(() => expect(screen.queryByRole('tooltip')).toBeNull());
    }
  });

  it("keeps the shelf-life chip's tooltip shut while its panel is open, and the panel a named dialog", async () => {
    const { api } = renderPage();
    const button = await screen.findByTestId('header-last-day-open', {}, { timeout: 20_000 });
    const sentence = shelfLifeSentence(await workspace(api));
    expect(button).toHaveAttribute('aria-haspopup', 'dialog');
    fireEvent.mouseEnter(button);
    expect(await screen.findByRole('tooltip')).toHaveTextContent(sentence);
    await userEvent.click(button);
    const panel = await screen.findByRole('dialog', { name: "The shelf life's last day, read both ways" });
    expect(button).toHaveAttribute('aria-controls', panel.id);
    expect(button).toHaveAttribute('aria-expanded', 'true');
    await waitFor(() => expect(screen.queryByRole('tooltip')).toBeNull());
    // The sentence still describes the button while its panel is open.
    expect(button).toHaveAccessibleDescription(sentence);
    fireEvent.mouseLeave(button);
    fireEvent.mouseEnter(button);
    await new Promise((r) => setTimeout(r, 500));
    expect(screen.queryByRole('tooltip')).toBeNull();
    await userEvent.keyboard('{Escape}');
    await waitFor(() => expect(screen.queryByTestId('header-last-day')).toBeNull());
    expect(button).toHaveAttribute('aria-expanded', 'false');
  }, 60_000);

  it('keeps AC-16\'s three limits one press away, behind "Limits" on the header\'s second line', async () => {
    renderPage();
    const header = await screen.findByRole('banner');
    const limits = await within(header).findByRole('button', { name: 'Limits' }, { timeout: 20_000 });
    expect(within(header).getByTestId('header-limits')).toContainElement(limits);
    await userEvent.click(limits);
    const list = await screen.findByTestId('header-limits-list');
    for (const sentence of [
      'Friday snapshot, no weekend events.',
      'Ready is not a capacity or delivery promise.',
      'Expected shipments are not stock.',
    ])
      expect(list).toHaveTextContent(sentence);
  });

  it('shows no rule before the workspace has answered, and has no axe violation once it has', async () => {
    // The workspace's answer waits until the header has been read without it.
    const workspaceAnswer = gate();
    renderPage({ delayMs: (path) => (path === '/workspace' ? workspaceAnswer.closed : 0) });
    await screen.findByRole('banner');
    expect(screen.queryByRole('list', { name: W.RULES_IN_FORCE })).toBeNull();
    workspaceAnswer.open();
    await screen.findByRole('list', { name: W.RULES_IN_FORCE }, { timeout: 20_000 });
    await screen.findByTestId('header-tour', {}, { timeout: 20_000 });
    // One check once the header is whole: a busy machine runs it slowly, never wrongly.
    expect(await axeViolations()).toEqual([]);
  }, 60_000);

  it('shows nothing for the humidity, and no empty chip, while the workspace answer carries none', async () => {
    const { api } = renderPage();
    const header = await screen.findByRole('banner');
    const list = await within(header).findByRole('list', { name: W.RULES_IN_FORCE }, { timeout: 20_000 });
    expect((await workspace(api)).humidity).toBeNull();
    expect(header.textContent).not.toMatch(/humidity/i);
    expect(header.textContent).not.toMatch(/\bRH\b|\d\s?%/);
    expect(header.querySelector('[data-testid*="humidity"]')).toBeNull();
    for (const item of within(list).getAllByRole('listitem')) expect(item.textContent?.trim()).not.toBe('');
    for (const chip of header.querySelectorAll('.mantine-Badge-root, [class*="chip"]'))
      expect(chip.textContent?.trim()).not.toBe('');
  });

  it('names the other priority rule, leaves out Rules mode when the live mode answers, and the engine when none is given', () => {
    const info = {
      context: { planningDate: '2026-12-14' },
      rules: { priorityRule: 'requested_placed_id', shelfLifeDays: 14 },
      ai: { effectiveMode: 'live' },
    } as unknown as WorkspaceInfo;
    expect(rulesInForce(info).map((i) => i.text)).toEqual([
      'Snapshot: Mon 14 Dec 2026 (supplied data)',
      'Priority: requested ship date, then date placed',
      'Shelf life: 14 days, last day counts',
    ]);
  });
});

describe("the shelf life's last day, as the loaded workspace holds it", () => {
  it('words the chip and its explanation by the workspace that is loaded, one workspace after the other', () => {
    const base = {
      context: { planningDate: '2026-12-11' },
      rules: { priorityRule: 'committed_placed_id', shelfLifeDays: 21, shelfLifeLastDay: 'counts' },
      ai: { effectiveMode: 'live' },
    } as unknown as WorkspaceInfo;
    const other = { ...base, rules: { ...base.rules, shelfLifeLastDay: 'too_soon' } } as WorkspaceInfo;
    const shelf = (info: WorkspaceInfo) => rulesInForce(info).find((r) => r.id === 'shelf-life')?.text;
    expect(shelf(base)).toBe('Shelf life: 21 days, last day counts');
    expect(shelf(other)).toBe('Shelf life: 21 days, last day does not count');
    expect(shelf(base)).toBe('Shelf life: 21 days, last day counts');
  });

  it('reads "last day counts" on the page, with its own explanation, when the workspace says counts', async () => {
    // The mock answers as the base workspace with the default; its workspace answer is read here and given counts.
    const own = createMockApi();
    renderHeaderPage('#/', {
      before: async (path, request) => {
        if (path !== '/workspace' || request.method !== 'GET') return undefined;
        const body = (await (await own.handle(request)).json()) as WorkspaceInfo;
        body.rules = { ...body.rules, shelfLifeLastDay: 'counts' };
        return new Response(JSON.stringify(body), {
          status: 200,
          headers: { 'Content-Type': 'application/json' },
        });
      },
    });
    const header = await screen.findByRole('banner');
    const list = await within(header).findByRole('list', { name: W.RULES_IN_FORCE }, { timeout: 20_000 });
    const chip = within(list).getByTestId('header-rule-shelf-life');
    await waitFor(() => expect(chip).toHaveTextContent('Shelf life: 21 days, last day counts'));
    expect(within(chip).getByRole('button')).toHaveAccessibleDescription(CHIP_TITLES['shelf-life']);
    expect(CHIP_TITLES['shelf-life']).toMatch(/^[A-Z][^.]*\.$/);
  }, 60_000);

  it('changes the chip on the page when the workspace is read again with the other value, with no reload', async () => {
    // The mock answers as the base workspace; each read of the workspace is given the value the test has set.
    const own = createMockApi();
    let lastDay: WorkspaceInfo['rules']['shelfLifeLastDay'] = 'counts';
    vi.stubGlobal('fetch', async (input: RequestInfo | URL, init?: RequestInit) => {
      const request =
        typeof input === 'string' || input instanceof URL
          ? new Request(new URL(String(input), 'http://localhost'), init)
          : new Request(input, init);
      const answer = await own.handle(request);
      if (new URL(request.url).pathname !== '/contrast/api/v1/workspace' || request.method !== 'GET')
        return answer;
      const body = (await answer.json()) as WorkspaceInfo;
      body.rules = { ...body.rules, shelfLifeLastDay: lastDay };
      return new Response(JSON.stringify(body), {
        status: 200,
        headers: { 'Content-Type': 'application/json' },
      });
    });
    document.documentElement.lang = 'en-GB';
    window.scrollTo = () => {};
    const client = createQueryClient();
    render(<App client={client} />);
    const header = await screen.findByRole('banner');
    await within(header).findByRole('list', { name: W.RULES_IN_FORCE }, { timeout: 20_000 });
    const chip = () => within(screen.getByRole('banner')).getByTestId('header-last-day-open');
    await waitFor(() => expect(chip()).toHaveTextContent('Shelf life: 21 days, last day counts'));
    expect(chip()).toHaveAccessibleDescription(CHIP_TITLES['shelf-life']);
    lastDay = 'too_soon';
    await act(() => client.invalidateQueries({ queryKey: keys.info }));
    await waitFor(() => expect(chip()).toHaveTextContent('Shelf life: 21 days, last day does not count'));
    expect(chip()).toHaveAccessibleDescription(CHIP_TITLES['shelf-life-too-soon']);
    lastDay = 'counts';
    await act(() => client.invalidateQueries({ queryKey: keys.info }));
    await waitFor(() => expect(chip()).toHaveTextContent('Shelf life: 21 days, last day counts'));
    expect(chip()).toHaveAccessibleDescription(CHIP_TITLES['shelf-life']);
  }, 60_000);
});

describe("the header's explanations and slots", () => {
  it('explains the priority rule when its item is focused or hovered, and describes the item by it at all times', async () => {
    renderPage();
    const item = within(await screen.findByTestId('header-rule-priority', {}, { timeout: 20_000 })).getByRole(
      'button',
    );
    expect(item).toHaveAccessibleDescription(PRIORITY_TOOLTIP);
    expect(screen.queryByRole('tooltip')).toBeNull();

    act(() => item.focus());
    expect(await screen.findByRole('tooltip')).toHaveTextContent(PRIORITY_TOOLTIP);
    act(() => item.blur());
    await waitFor(() => expect(screen.queryByRole('tooltip')).toBeNull());

    fireEvent.mouseEnter(item);
    expect(await screen.findByRole('tooltip')).toHaveTextContent(PRIORITY_TOOLTIP);
    fireEvent.mouseLeave(item);
    await waitFor(() => expect(screen.queryByRole('tooltip')).toBeNull());
  });

  it('measures its own height onto the page, so a focused control is scrolled into view below it, and again as it changes', async () => {
    mockApi();
    // jsdom lays nothing out and has no ResizeObserver: the header's height is given, and the observer is a stand-in.
    let resized = () => {};
    vi.stubGlobal(
      'ResizeObserver',
      class {
        constructor(callback: () => void) {
          resized = callback;
        }
        observe() {}
        disconnect() {}
      },
    );
    let height = 96.8;
    const rects = vi.spyOn(HTMLElement.prototype, 'getBoundingClientRect').mockImplementation(function (
      this: HTMLElement,
    ) {
      const h = this.classList.contains('app-header') ? height : 0;
      return { top: 0, bottom: h, left: 0, right: 0, width: 0, height: h } as DOMRect;
    });
    const { unmount } = render(
      <MantineProvider>
        <QueryClientProvider client={createQueryClient()}>
          <TourProvider tour={TOUR} welcomeTitle={W.TAKE_THE_TOUR} autoWelcome={false}>
            <Header />
          </TourProvider>
        </QueryClientProvider>
      </MantineProvider>,
    );
    const root = document.documentElement.style;
    expect(root.getPropertyValue(HEADER_HEIGHT_PROPERTY)).toBe('97px');
    // A narrower window wraps the chips onto more lines.
    height = 166.2;
    act(() => resized());
    expect(root.getPropertyValue(HEADER_HEIGHT_PROPERTY)).toBe('167px');
    unmount();
    expect(root.getPropertyValue(HEADER_HEIGHT_PROPERTY)).toBe('');
    rects.mockRestore();
  });

  it('draws no Monday switch while the workspace lists the Friday scenario only', async () => {
    const { api } = renderPage();
    const header = await screen.findByRole('banner');
    await within(header).findByRole('list', { name: W.RULES_IN_FORCE }, { timeout: 20_000 });
    expect((await workspace(api)).scenarios).toEqual(['friday']);
    expect(within(header).queryByRole('switch')).toBeNull();
    expect(within(header).queryByRole('checkbox')).toBeNull();
    expect(header.textContent).not.toMatch(/monday/i);
  });

  it('draws the humidity chip it is given after the rules, and "How this was calculated" only with a drawer to open', async () => {
    mockApi();
    const client = createQueryClient();
    const opened: boolean[] = [];
    const drawer = ({ opened: open, onClose }: CalculationDrawerSlot) => {
      opened.push(open);
      return open ? (
        <div role="dialog" aria-label={W.HOW_CALCULATED}>
          <button type="button" onClick={onClose}>
            Close
          </button>
        </div>
      ) : null;
    };
    const ui = (withDrawer: boolean) => (
      <MantineProvider>
        <QueryClientProvider client={client}>
          <TourProvider tour={TOUR} welcomeTitle={W.TAKE_THE_TOUR} autoWelcome={false}>
            <Header
              humidity={<span data-testid="humidity-chip">Humidity: replay</span>}
              drawer={withDrawer ? drawer : undefined}
            />
          </TourProvider>
        </QueryClientProvider>
      </MantineProvider>
    );
    const view = render(ui(false));
    const list = await screen.findByRole('list', { name: W.RULES_IN_FORCE }, { timeout: 20_000 });
    const chip = screen.getByTestId('humidity-chip');
    expect(list.compareDocumentPosition(chip) & Node.DOCUMENT_POSITION_FOLLOWING).toBeTruthy();
    expect(screen.queryByTestId('header-how')).toBeNull();

    view.rerender(ui(true));
    const how = screen.getByTestId('header-how');
    expect(how).toHaveAccessibleName(W.HOW_CALCULATED);
    expect(within(screen.getByTestId('header-limits')).getByTestId('header-how')).toBe(how);
    await userEvent.click(how);
    expect(screen.getByRole('dialog', { name: W.HOW_CALCULATED })).toBeInTheDocument();
    expect(how).toHaveAttribute('aria-expanded', 'true');
    await userEvent.click(screen.getByRole('button', { name: 'Close' }));
    expect(screen.queryByRole('dialog', { name: W.HOW_CALCULATED })).toBeNull();
    expect(opened.at(-1)).toBe(false);
  });
});

describe('the header of each kind of workspace', () => {
  it("a base workspace: no demo label, no reset time before a reset, and the reset offered in the header's own line", async () => {
    renderHeaderPage();
    const header = await screen.findByRole('banner');
    await within(header).findByRole('list', { name: W.RULES_IN_FORCE }, { timeout: 20_000 });
    const line = within(header).getByTestId('header-workspace');
    const reset = await within(line).findByRole('button', { name: RESET_IDLE });
    expect(reset).toBeEnabled();
    expect(within(header).queryByTestId('header-demo')).toBeNull();
    expect(within(header).queryByTestId('header-reset-time')).toBeNull();
    expect(header).not.toHaveTextContent(DEMO_WORKSPACE);
    // Each try runs axe over the whole page, which takes seconds on a busy machine.
    await waitFor(async () => expect(await axeViolations()).toEqual([]), { timeout: 20_000 });
  }, 60_000);

  it("a visitor's workspace on the demo: the demo label beside the reset, the same rules, and no humidity", async () => {
    renderHeaderPage('#/', { workspace: 'visitor' });
    const header = await screen.findByRole('banner');
    const list = await within(header).findByRole('list', { name: W.RULES_IN_FORCE }, { timeout: 20_000 });
    const line = within(header).getByTestId('header-workspace');
    expect(await within(line).findByTestId('header-demo')).toHaveTextContent(DEMO_WORKSPACE);
    const demo = within(line).getByTestId('header-demo');
    expect(demo).not.toHaveAttribute('title');
    expect(demo).toHaveAccessibleDescription(CHIP_TITLES.demo);
    expect(within(line).getByRole('button', { name: RESET_IDLE })).toBeEnabled();
    expect(
      within(list)
        .getAllByRole('listitem')
        .map((li) => li.textContent),
    ).toEqual([
      'Snapshot: Fri 11 Dec 2026 (supplied data)',
      'Priority: committed ship date, then date placed',
      'Shelf life: 21 days, last day does not count',
      'Ranked by rules, no language model',
    ]);
    expect(header.textContent).not.toMatch(/Engine/);
    expect(header.textContent).not.toMatch(/humidity/i);
    expect(header.querySelector('[data-testid*="humidity"]')).toBeNull();
    // Each try runs axe over the whole page, which takes seconds on a busy machine.
    await waitFor(async () => expect(await axeViolations()).toEqual([]), { timeout: 20_000 });
  }, 60_000);

  it("the demo's shared read-only view offers no reset", async () => {
    renderHeaderPage('#/', { workspace: 'shared' });
    const header = await screen.findByRole('banner');
    await within(header).findByRole('list', { name: W.RULES_IN_FORCE }, { timeout: 20_000 });
    expect(within(header).queryByTestId('header-reset')).toBeNull();
    expect(within(header).queryByTestId('header-demo')).toBeNull();
  });
});
