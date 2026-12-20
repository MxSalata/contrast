import { act, fireEvent, screen, waitFor, within } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { useState } from 'react';
import { afterEach, beforeAll, describe, expect, it, vi } from 'vitest';
import { renderUi } from '@/test/render';
import { tourCard } from './dock';
import { ASK_TOUR, TEST_TOUR } from './fixtures';
import { showAcross } from './reveal';
import { createTourStorage, tourKey, welcomeSnoozeEntry } from './storage';
import { useTour } from './context';
import { TourDock } from './TourDock';
import { TourMenu } from './TourMenu';
import { BAR_ATTR, BAR_HEIGHT, TourProvider, type TourProviderProps } from './TourProvider';
import { defineTour } from './types';
import { HOOD_KEY } from './TourCard';

const KEY = tourKey('provider-test');

beforeAll(() => {
  window.scrollTo = () => {};
});
afterEach(() => {
  vi.useRealTimers();
  vi.restoreAllMocks();
  localStorage.clear();
});

/** The tour's phase, drawn in the same pass as the provider's own parts, so a test can see what its mount decided. */
function Phase() {
  const phase = useTour((s) => s.phase);
  return <output data-testid="tour-phase" data-phase={phase} />;
}

/** A page carrying every section of the test tour, or all but those left out. */
function Page({ without = [] }: { without?: string[] }) {
  const targets = ['a-one', 'a-two', 'b-one', 'b-two', 'c-one'].filter((t) => !without.includes(t));
  return (
    <main>
      <h1>Test page</h1>
      <Phase />
      <TourMenu />
      {targets.map((t) => (
        <section key={t} data-kit-tour={t}>
          <h2>Section {t}</h2>
          {t === 'b-one' ? <button data-kit-tour-action="b-press">Press</button> : null}
        </section>
      ))}
    </main>
  );
}

function renderTour(props: Partial<TourProviderProps> = {}, without: string[] = []) {
  return renderUi(
    <TourProvider tour={TEST_TOUR} storageKey={KEY} welcomeTitle="Welcome to the test" {...props}>
      <Page without={without} />
    </TourProvider>,
  );
}

const card = () => screen.findByRole('region', { name: 'Tour' });
const stepTitle = async (name: string, timeout?: number) =>
  within(await card()).findByRole('heading', { name }, timeout ? { timeout } : undefined);

describe('TourProvider', () => {
  it('welcomes a first visit with a choice of routes, and starts the one chosen', async () => {
    const user = userEvent.setup();
    renderTour();
    const dialog = await screen.findByRole('dialog', { name: 'Welcome to the test' });
    expect(within(dialog).getByText(/3 steps, about 1 min/)).toBeInTheDocument();
    await user.click(within(dialog).getByRole('radio', { name: /Every screen/ }));
    await user.click(within(dialog).getByRole('button', { name: 'Start the tour' }));
    expect(await stepTitle('A one')).toBeInTheDocument();
    expect(within(await card()).getByText('Step 1 of 5')).toBeInTheDocument();
    expect(within(await card()).getByText('Full tour: First chapter')).toBeInTheDocument();
  });

  it("puts the welcome off for the visit on Explore on my own, and for good on Don't show again", async () => {
    const user = userEvent.setup();
    const first = renderTour();
    // The provider decides on its mount: a first visit opens the welcome.
    await waitFor(() => expect(screen.getByTestId('tour-phase')).toHaveAttribute('data-phase', 'welcome'));
    await user.click(await screen.findByRole('button', { name: 'Explore on my own' }));
    await waitFor(() => expect(screen.queryByRole('dialog')).toBeNull(), { timeout: 20_000 });
    expect(createTourStorage(KEY).welcomeSnoozed()).toBe(true);
    first.unmount();
    // A reload within the visit: no welcome
    const second = renderTour();
    // The provider has decided on its mount, and the tour stays closed: no welcome opens.
    await waitFor(() => expect(screen.getByTestId('tour-phase')).toHaveAttribute('data-phase', 'closed'));
    expect(screen.queryByRole('dialog')).toBeNull();
    second.unmount();
    localStorage.clear();
    renderTour();
    await user.click(await screen.findByRole('button', { name: "Don't show again" }));
    expect(JSON.parse(localStorage.getItem(KEY)!).dismissed).toBe(true);
  });

  it("opens no welcome by itself where the welcome's snooze entry was written first, as a browser test does", async () => {
    const [key, value] = welcomeSnoozeEntry(KEY);
    localStorage.setItem(key, value);
    renderTour();
    await waitFor(() => expect(screen.getByTestId('tour-phase')).toHaveAttribute('data-phase', 'closed'));
    expect(screen.queryByRole('dialog')).toBeNull();
    expect(createTourStorage(KEY).welcomeSnoozed()).toBe(true);
  });

  it('places the step card just before its section, focuses its title, rings the section and announces the step', async () => {
    renderTour({ start: 'quick' });
    const title = await stepTitle('A one');
    const section = document.querySelector('[data-kit-tour="a-one"]')!;
    const host = section.previousElementSibling as HTMLElement;
    expect(host).toHaveClass('kit-tour-host');
    expect(host).toContainElement(title);
    await waitFor(() => expect(title).toHaveFocus());
    await waitFor(() => expect(section).toHaveAttribute('data-kit-tour-active', 'true'));
    expect(document.querySelector('[data-kit-tour-announcer]')).toHaveTextContent(
      'Step 1 of 3, first chapter. A one.',
    );
    expect(tourCard.get()).toBe(true);
  });

  it("says the step in the route's own line when the route gives one, and no reading time in the welcome", async () => {
    const user = userEvent.setup();
    const lined = defineTour({
      routes: [
        {
          id: 'quick',
          label: 'The test tour',
          stepLine: 'The test tour: step {n} of {m}',
          estimate: false,
          finish: 'You saw the test tour.',
        },
      ],
      chapters: TEST_TOUR.chapters.map((c) => ({
        ...c,
        steps: c.steps.map((step) => ({ ...step, routes: ['quick'] })),
      })),
    });
    renderTour({ tour: lined });
    const dialog = await screen.findByRole('dialog', { name: 'Welcome to the test' });
    expect(within(dialog).getByText('5 steps.')).toBeInTheDocument();
    expect(dialog).not.toHaveTextContent(/min/);
    await user.click(within(dialog).getByRole('button', { name: 'Start the tour' }));
    await stepTitle('A one');
    expect(within(await card()).getByText('The test tour: step 1 of 5')).toBeInTheDocument();
    expect(within(await card()).queryByText('Step 1 of 5')).toBeNull();
    expect(within(await card()).queryByText(/First chapter/)).toBeNull();
    await waitFor(() =>
      expect(document.querySelector('[data-kit-tour-announcer]')).toHaveTextContent(
        'The test tour: step 1 of 5. A one.',
      ),
    );
    await user.click(within(await card()).getByRole('button', { name: 'Next' }));
    await stepTitle('A two');
    expect(within(await card()).getByText('The test tour: step 2 of 5')).toBeInTheDocument();
  });

  it('steps on with Next and back with Back, and finishes on the finish card', async () => {
    const user = userEvent.setup();
    renderTour({ start: 'quick' });
    await stepTitle('A one');
    expect(within(await card()).getByRole('button', { name: 'Back' })).toBeDisabled();
    await user.click(within(await card()).getByRole('button', { name: 'Next' }));
    await stepTitle('B one');
    await user.click(within(await card()).getByRole('button', { name: 'Back' }));
    await stepTitle('A one');
    await user.click(within(await card()).getByRole('button', { name: 'Next' }));
    await stepTitle('B one');
    await user.click(within(await card()).getByRole('button', { name: 'Next' }));
    await stepTitle('B two');
    await user.click(within(await card()).getByRole('button', { name: 'Finish' }));
    expect(await screen.findByRole('heading', { name: 'That is the tour.' })).toBeInTheDocument();
    expect(screen.getByText('You saw the quick route.')).toBeInTheDocument();
    expect(JSON.parse(localStorage.getItem(KEY)!)).toMatchObject({
      at: null,
      dismissed: true,
      completed: ['a', 'b'],
    });
  });

  it('exits on Escape without finishing, and the Tour menu resumes where it stopped', async () => {
    const user = userEvent.setup();
    renderTour({ start: 'quick' });
    await stepTitle('A one');
    await user.click(within(await card()).getByRole('button', { name: 'Next' }));
    const title = await stepTitle('B one');
    await waitFor(() => expect(title).toHaveFocus());
    await user.keyboard('{Escape}');
    await waitFor(() => expect(screen.queryByRole('region', { name: 'Tour' })).toBeNull());
    await user.click(screen.getByRole('button', { name: 'Resume tour' }));
    await user.click(await screen.findByRole('menuitem', { name: 'Resume the tour' }));
    expect(await stepTitle('B one')).toBeInTheDocument();
  });

  it('gives a role its own words, and offers its try-it only to the roles that may press', async () => {
    const editor = renderTour({ start: 'quick', role: 'editor' });
    const user = userEvent.setup();
    await stepTitle('A one');
    await user.click(within(await card()).getByRole('button', { name: 'Next' }));
    await stepTitle('B one');
    expect(await within(await card()).findByRole('button', { name: 'Show me' })).toBeInTheDocument();
    editor.unmount();
    localStorage.clear();
    renderTour({ start: 'quick', role: 'viewer' });
    await stepTitle('A one');
    await user.click(within(await card()).getByRole('button', { name: 'Next' }));
    await stepTitle('B one');
    expect(within(await card()).getByText('You may look, not press.')).toBeInTheDocument();
    expect(within(await card()).queryByRole('button', { name: 'Show me' })).toBeNull();
  });

  it('lists the chapters by group, the current one marked, and opens one on another route', async () => {
    const user = userEvent.setup();
    renderTour({ start: 'quick' });
    await stepTitle('A one');
    await user.click(within(await card()).getByRole('button', { name: 'Tour menu' }));
    await user.click(await screen.findByRole('menuitem', { name: 'Choose a chapter' }));
    const dialog = await screen.findByRole('dialog', { name: 'Choose a chapter' });
    expect(within(dialog).getByRole('button', { name: 'First chapter 1 step Current' })).toBeInTheDocument();
    const more = within(dialog).getByRole('group', { name: 'More' });
    await user.click(within(more).getByRole('button', { name: /^Third chapter/ }));
    expect(await stepTitle('C one')).toBeInTheDocument();
    expect(within(await card()).getByText('Step 5 of 5')).toBeInTheDocument();
  });

  it('moves the card into a dock a covering panel offers, without its notch', async () => {
    renderUi(
      <TourProvider tour={TEST_TOUR} storageKey={KEY} welcomeTitle="W" start="quick">
        <Page />
        <TourDock />
      </TourProvider>,
    );
    const dock = await screen.findByTestId('kit-tour-dock');
    await waitFor(() => expect(dock).toContainElement(screen.getByRole('region', { name: 'Tour' })));
    expect(dock.querySelector('.kit-tour-notch')).toBeNull();
    // A dock is a bar unless the panel asks for the whole card: the card is drawn as the dock says.
    expect(dock).toHaveAttribute('data-form', 'bar');
    expect(screen.getByRole('region', { name: 'Tour' })).toHaveAttribute('data-form', 'bar');
    expect(within(dock).getByRole('heading', { name: 'A one' })).toBeInTheDocument();
    expect(within(dock).getByRole('button', { name: 'Next' })).toBeInTheDocument();
  });

  it('leaves Escape to a modal dialog whose dock holds the card: the tour stays where it is', async () => {
    renderUi(
      <TourProvider tour={TEST_TOUR} storageKey={KEY} welcomeTitle="W" start="quick">
        <Page />
        <div role="dialog" aria-modal="true" aria-label="Review">
          <TourDock />
        </div>
      </TourProvider>,
    );
    const dock = await screen.findByTestId('kit-tour-dock');
    await waitFor(() => expect(dock).toContainElement(screen.getByRole('region', { name: 'Tour' })));
    fireEvent.keyDown(within(dock).getByRole('heading', { name: 'A one' }), { key: 'Escape' });
    expect(within(dock).getByRole('region', { name: 'Tour' })).toBeInTheDocument();
  });

  it("says the dock's own words while the card is in it, with the halo on the control they name", async () => {
    function Panel() {
      const [open, setOpen] = useState(true);
      return open ? (
        <div>
          <TourDock words={{ say: 'Press Fill it in.', press: ['[data-testid="fill"]'] }} />
          <button type="button" data-testid="fill" onClick={() => setOpen(false)}>
            Fill it in
          </button>
        </div>
      ) : null;
    }
    renderUi(
      <TourProvider tour={TEST_TOUR} storageKey={KEY} welcomeTitle="W" start="quick">
        <Page />
        <Panel />
      </TourProvider>,
    );
    const dock = await screen.findByTestId('kit-tour-dock');
    await waitFor(() => expect(dock).toContainElement(screen.getByRole('region', { name: 'Tour' })));
    expect(within(dock).getByText('Press Fill it in.')).toBeInTheDocument();
    await waitFor(() => expect(screen.getByTestId('fill')).toHaveAttribute('data-kit-tour-try'));
    // The panel gone, the card is back before its section with the step's own words.
    await userEvent.click(screen.getByTestId('fill'));
    await waitFor(() => expect(screen.queryByText('Press Fill it in.')).toBeNull());
    expect(await stepTitle('A one')).toBeInTheDocument();
  });

  it('draws the whole card in a dock that asks for it', async () => {
    renderUi(
      <TourProvider tour={TEST_TOUR} storageKey={KEY} welcomeTitle="W" start="quick">
        <Page />
        <TourDock form="card" />
      </TourProvider>,
    );
    const dock = await screen.findByTestId('kit-tour-dock');
    await waitFor(() => expect(dock).toContainElement(screen.getByRole('region', { name: 'Tour' })));
    expect(screen.getByRole('region', { name: 'Tour' })).toHaveAttribute('data-form', 'card');
    expect(within(dock).getByRole('button', { name: 'Exit tour' })).toBeInTheDocument();
  });

  it('draws the reveal overlay when asked to, and none by default', async () => {
    const plain = renderTour({ start: 'quick' });
    await stepTitle('A one');
    expect(screen.queryByTestId('kit-tour-overlay')).toBeNull();
    plain.unmount();
    localStorage.clear();
    renderTour({ start: 'quick', dim: true });
    await stepTitle('A one');
    expect(await screen.findByTestId('kit-tour-overlay')).toHaveAttribute('aria-hidden', 'true');
  });

  it('waits for a missing target for the time it is given, then skips the step and says so', async () => {
    vi.useFakeTimers({ shouldAdvanceTime: false });
    renderTour({ start: 'quick', targetWaitMs: 3000 }, ['b-one']);
    await act(() => vi.advanceTimersByTimeAsync(400));
    expect(screen.getByRole('heading', { name: 'A one' })).toBeInTheDocument();
    act(() => screen.getByRole('button', { name: 'Next' }).click());
    // Still waiting for B one's section: no card, and no move on
    await act(() => vi.advanceTimersByTimeAsync(2800));
    expect(screen.queryByRole('region', { name: 'Tour' })).toBeNull();
    expect(JSON.parse(localStorage.getItem(KEY)!).at).toBe('b/one');
    // Past the wait: on to B two
    await act(() => vi.advanceTimersByTimeAsync(600));
    expect(JSON.parse(localStorage.getItem(KEY)!).at).toBe('b/two');
    await act(() => vi.advanceTimersByTimeAsync(400));
    expect(screen.getByRole('heading', { name: 'B two' })).toBeInTheDocument();
    expect(document.querySelector('[data-kit-tour-announcer]')).toHaveTextContent(
      'B one is not on the page, so it was skipped. Step 3 of 3, second chapter. B two.',
    );
  });
});

/** A page for the asking tour: the second step's section shows only once its opener is pressed, unless `open`. */
function AskPage({ open = false, other = false }: { open?: boolean; other?: boolean }) {
  const [shown, setShown] = useState(open);
  const [pressed, setPressed] = useState(0);
  const resume = useTour((s) => s.resume);
  return (
    <main>
      <h1>Asking page</h1>
      <button onClick={resume}>Take the tour up</button>
      <section data-kit-tour="look">
        <h2>Look</h2>
      </section>
      <button data-kit-tour="act-open" onClick={() => setShown(true)}>
        Open the act
      </button>
      {shown ? (
        <section data-kit-tour="act">
          <h2>Act</h2>
          <button data-testid="act-press" onClick={() => setPressed((n) => n + 1)}>
            Act now
          </button>
          <output data-testid="act-pressed">{pressed}</output>
        </section>
      ) : null}
      {other ? (
        <section data-kit-tour="other">
          <h2>Other</h2>
        </section>
      ) : null}
      <section data-kit-tour="last">
        <h2>Last</h2>
      </section>
    </main>
  );
}

function renderAsk(props: Partial<TourProviderProps> = {}, page: Parameters<typeof AskPage>[0] = {}) {
  return renderUi(
    <TourProvider tour={ASK_TOUR} storageKey={KEY} welcomeTitle="Asking" start="only" {...props}>
      <AskPage {...page} />
    </TourProvider>,
  );
}

describe('what a card asks of the reader', () => {
  const forward = async () => within(await card()).getByTestId('kit-tour-forward');

  it('presses the control that opens a step section when the page does not show it by itself', async () => {
    const user = userEvent.setup();
    renderAsk({ targetWaitMs: 4000 });
    await stepTitle('Look');
    expect(screen.queryByRole('heading', { name: 'Act' })).toBeNull();
    await user.click(await forward());
    // The section is not there: the tour presses its opener, and the card stands before the section it opened.
    const title = await within(
      await screen.findByRole('region', { name: 'Tour' }, { timeout: 4000 }),
    ).findByRole('heading', { name: 'Act' });
    expect(title.closest('.kit-tour-host')?.nextElementSibling).toHaveAttribute('data-kit-tour', 'act');
    expect(JSON.parse(localStorage.getItem(KEY)!).at).toBe('ask/act');
  });

  it('leaves the opener alone when the section is already on the page', async () => {
    const user = userEvent.setup();
    const pressed = vi.fn();
    renderAsk({}, { open: true });
    screen.getByRole('button', { name: 'Open the act' }).addEventListener('click', pressed);
    await stepTitle('Look');
    await user.click(await forward());
    await stepTitle('Act');
    expect(pressed).not.toHaveBeenCalled();
  });

  it('marks a step that asks for an act, says that its forward button skips, and says Next once the act is done', async () => {
    const user = userEvent.setup();
    renderAsk({}, { open: true });
    await stepTitle('Look');
    // A step that only shows: no mark, and Next in the tour's own colour.
    expect(within(await card()).queryByTestId('kit-tour-turn')).toBeNull();
    expect(await forward()).toHaveTextContent('Next');
    await user.click(await forward());
    await stepTitle('Act');
    expect(within(await card()).getByTestId('kit-tour-turn')).toHaveTextContent('Your turn');
    expect(await forward()).toHaveTextContent('Skip this step');
    // The first of the named controls that is on the page carries the halo.
    const control = screen.getByTestId('act-press');
    await waitFor(() => expect(control).toHaveAttribute('data-kit-tour-try'));
    // The act is that press: once pressed, the mark goes and the button says Next. The press itself is the page's.
    await user.click(control);
    expect(screen.getByTestId('act-pressed')).toHaveTextContent('1');
    await waitFor(async () => expect(await forward()).toHaveTextContent('Next'));
    expect(within(await card()).queryByTestId('kit-tour-turn')).toBeNull();
    await user.click(await forward());
    await stepTitle('Last');
    // The halo leaves the control with the step that named it.
    expect(control).not.toHaveAttribute('data-kit-tour-try');
    // The last step's act still to do: the button says that pressing it ends the tour here.
    expect(await forward()).toHaveTextContent('End the tour here');
    expect(within(await card()).getByTestId('kit-tour-turn')).toBeInTheDocument();
  });

  it('says Finish on the last step once its act is done, and never locks a step whose act is not', async () => {
    const user = userEvent.setup();
    localStorage.setItem(
      KEY,
      JSON.stringify({ version: 1, route: 'only', at: 'ask/last', completed: [], dismissed: false }),
    );
    const view = renderUi(
      <TourProvider tour={ASK_TOUR} storageKey={KEY} welcomeTitle="Asking" autoWelcome={false}>
        <AskPage />
      </TourProvider>,
    );
    await user.click(screen.getByRole('button', { name: 'Take the tour up' }));
    await stepTitle('Last');
    expect(await forward()).toHaveTextContent('End the tour here');
    expect(await forward()).toBeEnabled();
    view.rerender(
      <TourProvider tour={ASK_TOUR} storageKey={KEY} welcomeTitle="Asking" autoWelcome={false} role="done">
        <AskPage />
      </TourProvider>,
    );
    await waitFor(async () => expect(await forward()).toHaveTextContent('Finish'));
    expect(await card()).toHaveTextContent('The last thing is done.');
    expect(within(await card()).queryByTestId('kit-tour-turn')).toBeNull();
    await user.click(await forward());
    expect(await screen.findByRole('heading', { name: 'That is the tour.' })).toBeInTheDocument();
  });

  it('reads a page its own words, and stands the card above the section they name', async () => {
    localStorage.setItem(
      KEY,
      JSON.stringify({ version: 1, route: 'only', at: 'ask/act', completed: [], dismissed: false }),
    );
    renderAsk({ location: '/other', start: undefined, autoWelcome: false }, { open: true, other: true });
    await userEvent.setup().click(screen.getByRole('button', { name: 'Take the tour up' }));
    const title = await stepTitle('Act');
    expect(await card()).toHaveTextContent('On the other page, by the other section.');
    expect(title.closest('.kit-tour-host')?.nextElementSibling).toHaveAttribute('data-kit-tour', 'other');
    // There the act holds until other words take its place, whatever is pressed.
    expect(await forward()).toHaveTextContent('Skip this step');
  });

  it('stands the card by the step own section when the section its words name is not on the page', async () => {
    localStorage.setItem(
      KEY,
      JSON.stringify({ version: 1, route: 'only', at: 'ask/act', completed: [], dismissed: false }),
    );
    renderAsk({ location: '/other', start: undefined, autoWelcome: false }, { open: true });
    await userEvent.setup().click(screen.getByRole('button', { name: 'Take the tour up' }));
    const title = await within(
      await screen.findByRole('region', { name: 'Tour' }, { timeout: 4000 }),
    ).findByRole('heading', { name: 'Act' });
    expect(title.closest('.kit-tour-host')?.nextElementSibling).toHaveAttribute('data-kit-tour', 'act');
  });
});

describe('a control inside a box that scrolls sideways', () => {
  /** A box 300 px wide showing a 900 px table, with a control whose left edge is at `left` in the table. */
  function boxed(left: number, scrollLeft = 0) {
    const box = document.createElement('div');
    const control = document.createElement('button');
    box.append(control);
    document.body.append(box);
    Object.defineProperty(box, 'scrollWidth', { value: 900 });
    Object.defineProperty(box, 'clientWidth', { value: 300 });
    box.scrollLeft = scrollLeft;
    box.getBoundingClientRect = () => ({ left: 20, right: 320, top: 0, bottom: 40 }) as DOMRect;
    control.getBoundingClientRect = () =>
      ({
        left: 20 + left - box.scrollLeft,
        right: 20 + left + 90 - box.scrollLeft,
        top: 0,
        bottom: 30,
      }) as DOMRect;
    return { box, control };
  }

  it('scrolls the box across until the control is whole in it, and leaves a control already in view alone', () => {
    const far = boxed(700);
    showAcross(far.control);
    // The control's right edge, 790 px into the table, stands 8 px inside the box's right edge.
    expect(far.box.scrollLeft).toBe(498);
    const before = boxed(40, 300);
    showAcross(before.control);
    expect(before.box.scrollLeft).toBe(32);
    const seen = boxed(100);
    showAcross(seen.control);
    expect(seen.box.scrollLeft).toBe(0);
    for (const x of [far, before, seen]) x.box.remove();
  });
});

describe('the Tour menu on the card', () => {
  it('closes on Escape and leaves the tour where it is; Escape on the card then exits', async () => {
    const user = userEvent.setup();
    renderTour({ start: 'quick' });
    await stepTitle('A one');
    await user.click(within(await card()).getByRole('button', { name: 'Next' }));
    await stepTitle('B one');
    await user.click(within(await card()).getByRole('button', { name: 'Tour menu' }));
    expect(await screen.findByRole('menuitem', { name: 'Explore on my own' })).toBeInTheDocument();
    await user.keyboard('{Escape}');
    await waitFor(() => expect(screen.queryByRole('menuitem', { name: 'Explore on my own' })).toBeNull());
    // The card is still there, on the same step.
    expect(await stepTitle('B one')).toBeInTheDocument();
    expect(screen.getByTestId('tour-phase')).toHaveAttribute('data-phase', 'step');
    // The same with the focus inside the menu, on one of its items.
    await user.click(within(await card()).getByRole('button', { name: 'Tour menu' }));
    (await screen.findByRole('menuitem', { name: 'Explore on my own' })).focus();
    await user.keyboard('{Escape}');
    await waitFor(() => expect(screen.queryByRole('menuitem', { name: 'Explore on my own' })).toBeNull());
    expect(screen.getByTestId('tour-phase')).toHaveAttribute('data-phase', 'step');
    // With the menu closed, Escape on the card exits, and the step is kept.
    (await stepTitle('B one')).focus();
    await user.keyboard('{Escape}');
    await waitFor(() => expect(screen.getByTestId('tour-phase')).toHaveAttribute('data-phase', 'closed'));
    expect(JSON.parse(localStorage.getItem(KEY)!).at).toBe('b/one');
  });

  it('starts the route again at its first step, and offers that only past the first', async () => {
    const user = userEvent.setup();
    renderTour({ start: 'quick' });
    await stepTitle('A one');
    await user.click(within(await card()).getByRole('button', { name: 'Tour menu' }));
    expect(await screen.findByRole('menuitem', { name: 'Start again at step 1' })).toBeDisabled();
    await user.keyboard('{Escape}');
    await user.click(within(await card()).getByRole('button', { name: 'Next' }));
    await stepTitle('B one');
    await user.click(within(await card()).getByRole('button', { name: 'Tour menu' }));
    await user.click(await screen.findByRole('menuitem', { name: 'Start again at step 1' }));
    expect(await stepTitle('A one')).toBeInTheDocument();
    expect(JSON.parse(localStorage.getItem(KEY)!).at).toBe('a/one');
  });

  it('offers no chapter move in a tour of one chapter', async () => {
    const user = userEvent.setup();
    renderAsk({}, { open: true });
    await stepTitle('Look');
    await user.click(within(await card()).getByRole('button', { name: 'Tour menu' }));
    expect(await screen.findByRole('menuitem', { name: 'Explore on my own' })).toBeInTheDocument();
    expect(screen.getAllByRole('menuitem').map((i) => i.textContent)).toEqual([
      'Start again at step 1',
      'Explore on my own',
    ]);
  });
});

describe('the tour on a phone', () => {
  const phone = () =>
    vi.spyOn(window, 'matchMedia').mockImplementation(
      (query: string) =>
        ({
          matches: /max-width: 47\.99em/.test(query),
          media: query,
          onchange: null,
          addEventListener: () => {},
          removeEventListener: () => {},
          addListener: () => {},
          removeListener: () => {},
          dispatchEvent: () => false,
        }) as MediaQueryList,
    );

  it('draws the card as a bar at the foot of the screen, tells the page its height, and takes both away on exit', async () => {
    phone();
    renderTour({ start: 'quick' });
    const bar = await screen.findByTestId('kit-tour-phone-bar');
    await waitFor(() => expect(bar).toContainElement(screen.getByRole('region', { name: 'Tour' })));
    const shown = screen.getByRole('region', { name: 'Tour' });
    expect(shown).toHaveAttribute('data-form', 'bar');
    expect(shown.querySelector('.kit-tour-notch')).toBeNull();
    // The whole card's parts, small: the step line, the title, the words, Back, the Tour menu and Next.
    expect(within(shown).getByRole('heading', { name: 'A one' })).toBeInTheDocument();
    expect(within(shown).getByText('The first section.')).toBeInTheDocument();
    for (const name of ['Back', 'Tour menu', 'Next'])
      expect(within(shown).getByRole('button', { name })).toBeInTheDocument();
    // The section it is about keeps its place in the page, with the card's empty host before it.
    expect(document.querySelector('.kit-tour-host')?.nextElementSibling).toHaveAttribute(
      'data-kit-tour',
      'a-one',
    );
    expect(document.documentElement).toHaveAttribute(BAR_ATTR, 'true');
    expect(document.documentElement.style.getPropertyValue(BAR_HEIGHT)).toMatch(/^\d+px$/);
    fireEvent.keyDown(within(shown).getByRole('heading', { name: 'A one' }), { key: 'Escape' });
    await waitFor(() => expect(screen.queryByTestId('kit-tour-phone-bar')).toBeNull());
    expect(document.documentElement).not.toHaveAttribute(BAR_ATTR);
    expect(document.documentElement.style.getPropertyValue(BAR_HEIGHT)).toBe('');
  });

  it("leaves the card to a panel's dock when one is offered", async () => {
    phone();
    renderUi(
      <TourProvider tour={TEST_TOUR} storageKey={KEY} welcomeTitle="W" start="quick">
        <Page />
        <TourDock />
      </TourProvider>,
    );
    const dock = await screen.findByTestId('kit-tour-dock');
    await waitFor(() => expect(dock).toContainElement(screen.getByRole('region', { name: 'Tour' })));
    expect(screen.getByTestId('kit-tour-phone-bar')).toBeEmptyDOMElement();
  });

  it('draws no bar on a wider screen', async () => {
    renderTour({ start: 'quick' });
    await stepTitle('A one');
    expect(screen.queryByTestId('kit-tour-phone-bar')).toBeNull();
    expect(screen.getByRole('region', { name: 'Tour' })).toHaveAttribute('data-form', 'card');
  });
});

describe('the card while the page moves under it', () => {
  it("pins the card to a corner of the screen while its place is off it, keeping its place's room and its focus", async () => {
    renderTour({ start: 'quick' });
    const title = await stepTitle('A one');
    await waitFor(() => expect(title).toHaveFocus());
    const host = title.closest<HTMLElement>('.kit-tour-host')!;
    let top = 100;
    host.getBoundingClientRect = () => ({ top, bottom: top + 280, height: 280 }) as DOMRect;
    // Scrolled past it: the same card stands in the right corner, and its place keeps the card's height.
    top = -400;
    fireEvent.scroll(window);
    await waitFor(() => expect(host).toHaveAttribute('data-kit-tour-pinned', 'right'));
    expect(host.style.minHeight).toBe('280px');
    expect(title).toHaveFocus();
    expect(host).toContainElement(title);
    // Back at its place: it stands there again.
    top = 100;
    fireEvent.scroll(window);
    await waitFor(() => expect(host).not.toHaveAttribute('data-kit-tour-pinned'));
    expect(host.style.minHeight).toBe('');
  });

  it('places the card again before a section the page draws anew, as a list that has loaded replaces its loading line', async () => {
    const page = (drawn: number) => (
      <TourProvider tour={TEST_TOUR} storageKey={KEY} welcomeTitle="Welcome" start="quick">
        <main>
          <section key={drawn} data-kit-tour="a-one" data-drawn={drawn}>
            <h2>Section a-one</h2>
          </section>
        </main>
      </TourProvider>
    );
    const view = renderUi(page(1));
    const placed = async () => (await stepTitle('A one')).closest('.kit-tour-host')?.nextElementSibling;
    await waitFor(async () => expect(await placed()).toHaveAttribute('data-drawn', '1'));
    view.rerender(page(2));
    await waitFor(async () => expect(await placed()).toHaveAttribute('data-drawn', '2'));
    expect(document.querySelectorAll('.kit-tour-host')).toHaveLength(1);
  });

  it("brings the control the card asks for clear of the screen's foot once it can be pressed", async () => {
    const scrollTo = vi.spyOn(window, 'scrollTo');
    const page = (off: boolean) => (
      <TourProvider tour={ASK_TOUR} storageKey={KEY} welcomeTitle="Asking" start="only">
        <main>
          <section data-kit-tour="look">
            <h2>Look</h2>
          </section>
          <section data-kit-tour="act">
            <h2>Act</h2>
            <button data-testid="act-press" disabled={off}>
              Act now
            </button>
          </section>
        </main>
      </TourProvider>
    );
    const view = renderUi(page(true));
    await userEvent.setup().click(within(await card()).getByTestId('kit-tour-forward'));
    await stepTitle('Act');
    const control = screen.getByTestId('act-press');
    await waitFor(() => expect(control).toHaveAttribute('data-kit-tour-try'));
    // Under the screen's foot while it cannot be pressed: left there.
    const h = window.innerHeight;
    control.getBoundingClientRect = () => ({ top: h + 40, bottom: h + 84, height: 44 }) as DOMRect;
    scrollTo.mockClear();
    await act(() => new Promise((r) => setTimeout(r, 450)));
    expect(scrollTo).not.toHaveBeenCalled();
    // Once the reader's choice makes it pressable, it is brought up just clear of the foot.
    view.rerender(page(false));
    await waitFor(() => expect(scrollTo).toHaveBeenCalledWith({ top: 84 + 16, behavior: 'smooth' }));
  });
});

/** A tour of two steps on one page, the first a bubble with both lines and its hood, the second in the page's flow. */
const PAGE_TOUR = defineTour({
  routes: [{ id: 'page', label: 'One page', finish: 'Done.' }],
  chapters: [
    {
      id: 'p',
      title: 'One page',
      steps: [
        {
          id: 'one',
          target: 'a-one',
          title: 'Beside',
          say: 'What you see.',
          next: 'Next opens the second section.',
          hood: { say: 'What runs it.', link: { text: 'Its page', href: '#/its-page', newTab: true } },
          place: 'beside',
          page: '/list',
          routes: ['page'],
        },
        { id: 'two', target: 'a-two', title: 'Above', say: 'In the flow.', page: '/list', routes: ['page'] },
      ],
    },
  ],
});

function renderPageTour(location: string, navigate = vi.fn()) {
  renderUi(
    <TourProvider
      tour={PAGE_TOUR}
      storageKey={KEY}
      welcomeTitle="Welcome"
      autoWelcome={false}
      start="page"
      navigate={navigate}
      location={location}
    >
      <Page />
    </TourProvider>,
  );
  return navigate;
}

describe('the bubble', () => {
  it('draws a step placed beside its section outside the page flow, first in the body, and a step without in the flow', async () => {
    const user = userEvent.setup();
    renderPageTour('/list');
    expect(await stepTitle('Beside')).toBeInTheDocument();
    const bubble = await card();
    expect(bubble.closest('.kit-tour-host')).toBeNull();
    expect(bubble.closest('[data-kit-tour-bubble]')).toBe(document.body.firstElementChild);
    await user.click(within(bubble).getByRole('button', { name: 'Next' }));
    expect(await stepTitle('Above')).toBeInTheDocument();
    expect((await card()).closest('.kit-tour-host')).not.toBeNull();
    expect(document.querySelector('[data-kit-tour-bubble]')).toBeNull();
  });

  it('says what you see, then what happens next, then under the hood, in that order', async () => {
    renderPageTour('/list');
    const bubble = await card();
    await within(bubble).findByRole('heading', { name: 'Beside' });
    const say = within(bubble).getByText('What you see.');
    const next = within(bubble).getByText('Next opens the second section.');
    const hood = within(bubble).getByTestId('kit-tour-hood');
    expect(say.compareDocumentPosition(next) & Node.DOCUMENT_POSITION_FOLLOWING).toBeTruthy();
    expect(next.compareDocumentPosition(hood) & Node.DOCUMENT_POSITION_FOLLOWING).toBeTruthy();
    expect(within(hood).getByText('Under the hood').tagName).toBe('SUMMARY');
    expect(within(hood).getByRole('link', { name: /Its page/ })).toHaveAttribute('target', '_blank');
  });
});

/** Two steps in the page's flow, each with its hood. */
const HOOD_TOUR = defineTour({
  routes: [{ id: 'hood', label: 'Hood', finish: 'Done.' }],
  chapters: [
    {
      id: 'h',
      title: 'Hood',
      steps: [
        {
          id: 'h1',
          target: 'a-one',
          title: 'First',
          say: 'One.',
          hood: { say: 'First engine.' },
          routes: ['hood'],
        },
        {
          id: 'h2',
          target: 'a-two',
          title: 'Second',
          say: 'Two.',
          hood: { say: 'Second engine.' },
          routes: ['hood'],
        },
      ],
    },
  ],
});

describe('"Under the hood"', () => {
  // A window with room for it: a desktop's.
  const roomy = () =>
    vi.spyOn(window, 'matchMedia').mockImplementation(
      (query: string) =>
        ({
          matches: /min-width: 48em/.test(query),
          media: query,
          onchange: null,
          addEventListener: () => {},
          removeEventListener: () => {},
          addListener: () => {},
          removeListener: () => {},
          dispatchEvent: () => false,
        }) as MediaQueryList,
    );
  const renderHoodTour = () =>
    renderUi(
      <TourProvider tour={HOOD_TOUR} storageKey={KEY} welcomeTitle="Welcome" autoWelcome={false} start="hood">
        <Page />
      </TourProvider>,
    );
  const hood = async () => within(await card()).getByTestId('kit-tour-hood') as HTMLDetailsElement;

  it('is folded on a desktop until opened, then open on later cards and pages opened again', async () => {
    roomy();
    const user = userEvent.setup();
    const view = renderHoodTour();
    expect(await stepTitle('First')).toBeInTheDocument();
    expect((await hood()).open).toBe(false);
    await user.click(within(await hood()).getByText('Under the hood'));
    await waitFor(() => expect(localStorage.getItem(HOOD_KEY)).toBe('true'));
    await user.click(within(await card()).getByRole('button', { name: 'Next' }));
    expect(await stepTitle('Second')).toBeInTheDocument();
    expect((await hood()).open).toBe(true);
    // A page opened again keeps the choice: the route begun anew, its first card has the hood open.
    view.unmount();
    renderHoodTour();
    expect(await stepTitle('First')).toBeInTheDocument();
    expect((await hood()).open).toBe(true);
  });

  it('folded again by the reader, it stays folded on the next card', async () => {
    roomy();
    localStorage.setItem(HOOD_KEY, 'true');
    const user = userEvent.setup();
    renderHoodTour();
    expect(await stepTitle('First')).toBeInTheDocument();
    expect((await hood()).open).toBe(true);
    await user.click(within(await hood()).getByText('Under the hood'));
    await waitFor(() => expect(localStorage.getItem(HOOD_KEY)).toBeNull());
    await user.click(within(await card()).getByRole('button', { name: 'Next' }));
    expect(await stepTitle('Second')).toBeInTheDocument();
    expect((await hood()).open).toBe(false);
  });

  it('stays folded where there is no room for it (a phone, a short window), whatever was chosen', async () => {
    localStorage.setItem(HOOD_KEY, 'true');
    renderHoodTour();
    expect(await stepTitle('First')).toBeInTheDocument();
    expect((await hood()).open).toBe(false);
  });
});

describe('a step on the page the reader is already on', () => {
  it('leaves the page as it is: neither it nor the next step on that page moves the reader', async () => {
    const user = userEvent.setup();
    const navigate = renderPageTour('/list');
    expect(await stepTitle('Beside')).toBeInTheDocument();
    await user.click(within(await card()).getByRole('button', { name: 'Next' }));
    expect(await stepTitle('Above')).toBeInTheDocument();
    expect(navigate).not.toHaveBeenCalled();
  });

  it("still takes a reader who is elsewhere to the step's page", async () => {
    const navigate = renderPageTour('/');
    await waitFor(() => expect(navigate).toHaveBeenCalledWith('/list'));
  });
});

/** The asking page's tour, each step with a second line: the act's names the press still to make. */
const LINE_TOUR = defineTour({
  routes: [{ id: 'only', label: 'Lines', finish: 'Done.' }],
  chapters: [
    {
      id: 'lines',
      title: 'Second lines',
      steps: [
        {
          id: 'act',
          target: 'act',
          title: 'Act',
          say: 'Press the act button.',
          next: 'Your turn: press Act now.',
          turn: 'press',
          press: ['[data-testid="act-press"]'],
          routes: ['only'],
        },
        { id: 'last', target: 'last', title: 'Last', say: 'The end.', routes: ['only'] },
      ],
    },
  ],
});

describe("the card's second line", () => {
  it('names the press while it is still to make, and is gone once the reader has made it', async () => {
    const user = userEvent.setup();
    renderUi(
      <TourProvider tour={LINE_TOUR} storageKey={KEY} welcomeTitle="W" start="only">
        <AskPage open />
      </TourProvider>,
    );
    await stepTitle('Act');
    expect(within(await card()).getByTestId('kit-tour-next')).toHaveTextContent('Your turn: press Act now.');
    const control = screen.getByTestId('act-press');
    await waitFor(() => expect(control).toHaveAttribute('data-kit-tour-try'));
    await user.click(control);
    await waitFor(async () => expect(within(await card()).queryByTestId('kit-tour-next')).toBeNull());
    expect(within(await card()).getByText('Press the act button.')).toBeInTheDocument();
  });

  it("leaves the step's second line out while a dock says the panel's own words", async () => {
    renderUi(
      <TourProvider tour={LINE_TOUR} storageKey={KEY} welcomeTitle="W" start="only">
        <AskPage open />
        <TourDock words={{ say: 'Press Record in this form.' }} />
      </TourProvider>,
    );
    const dock = await screen.findByTestId('kit-tour-dock');
    await waitFor(() => expect(dock).toContainElement(screen.getByRole('region', { name: 'Tour' })));
    expect(within(dock).getByText('Press Record in this form.')).toBeInTheDocument();
    expect(within(dock).queryByTestId('kit-tour-next')).toBeNull();
    expect(within(dock).queryByText('Your turn: press Act now.')).toBeNull();
  });

  /**
   * The act's page with a panel over it that offers the card a dock, as a release's review does: the act's press opens
   * it, and so does another button, which is not the press the step asks for. The panel's own button closes it.
   */
  function PanelPage() {
    const [open, setOpen] = useState(false);
    return (
      <main>
        <section data-kit-tour="act">
          <h2>Act</h2>
          <button type="button" data-testid="act-press" onClick={() => setOpen(true)}>
            Act now
          </button>
          <button type="button" data-testid="other-open" onClick={() => setOpen(true)}>
            Open the panel another way
          </button>
        </section>
        <section data-kit-tour="last">
          <h2>Last</h2>
        </section>
        {open ? (
          <div data-testid="panel">
            <button type="button" data-testid="panel-close" onClick={() => setOpen(false)}>
              Close
            </button>
            <TourDock />
          </div>
        ) : null}
      </main>
    );
  }

  it('is not asked again on Back onto the step while the panel its press opened is still open', async () => {
    const user = userEvent.setup();
    renderUi(
      <TourProvider tour={LINE_TOUR} storageKey={KEY} welcomeTitle="W" start="only">
        <PanelPage />
      </TourProvider>,
    );
    await stepTitle('Act');
    const control = screen.getByTestId('act-press');
    await waitFor(() => expect(control).toHaveAttribute('data-kit-tour-try'));
    await user.click(control);
    const dock = await screen.findByTestId('kit-tour-dock');
    await waitFor(() => expect(dock).toContainElement(screen.getByRole('region', { name: 'Tour' })));
    await user.click(within(dock).getByTestId('kit-tour-forward'));
    await stepTitle('Last');
    await user.click(within(await card()).getByRole('button', { name: 'Back' }));
    await stepTitle('Act');
    // Back on the step, in the panel its press opened: the press is made, so neither the mark nor the line asks for it.
    const back = await card();
    expect(dock).toContainElement(back);
    expect(within(back).queryByTestId('kit-tour-turn')).toBeNull();
    expect(within(back).queryByTestId('kit-tour-next')).toBeNull();
    expect(within(back).getByTestId('kit-tour-forward')).toHaveTextContent('Next');
  });

  it('asks for the press again on Back onto the step once the panel its press opened is closed', async () => {
    const user = userEvent.setup();
    renderUi(
      <TourProvider tour={LINE_TOUR} storageKey={KEY} welcomeTitle="W" start="only">
        <PanelPage />
      </TourProvider>,
    );
    await stepTitle('Act');
    const control = screen.getByTestId('act-press');
    await waitFor(() => expect(control).toHaveAttribute('data-kit-tour-try'));
    await user.click(control);
    const dock = await screen.findByTestId('kit-tour-dock');
    await waitFor(() => expect(dock).toContainElement(screen.getByRole('region', { name: 'Tour' })));
    await user.click(screen.getByTestId('panel-close'));
    await waitFor(() => expect(screen.queryByTestId('panel')).toBeNull());
    await user.click(within(await card()).getByTestId('kit-tour-forward'));
    await stepTitle('Last');
    await user.click(within(await card()).getByRole('button', { name: 'Back' }));
    await stepTitle('Act');
    // The panel the press opened is gone, so the step asks for the press again, by its mark and its line.
    const back = await card();
    expect(within(back).getByTestId('kit-tour-turn')).toHaveTextContent('Your turn');
    expect(within(back).getByTestId('kit-tour-next')).toHaveTextContent('Your turn: press Act now.');
  });

  it('still asks for the press in a panel that opened without it, on the step and back on it', async () => {
    const user = userEvent.setup();
    renderUi(
      <TourProvider tour={LINE_TOUR} storageKey={KEY} welcomeTitle="W" start="only">
        <PanelPage />
      </TourProvider>,
    );
    await stepTitle('Act');
    await user.click(screen.getByTestId('other-open'));
    const dock = await screen.findByTestId('kit-tour-dock');
    await waitFor(() => expect(dock).toContainElement(screen.getByRole('region', { name: 'Tour' })));
    const asks = async () => {
      const now = await card();
      expect(dock).toContainElement(now);
      expect(within(now).getByTestId('kit-tour-turn')).toHaveTextContent('Your turn');
      expect(within(now).getByTestId('kit-tour-next')).toHaveTextContent('Your turn: press Act now.');
      expect(within(now).getByTestId('kit-tour-forward')).toHaveTextContent('Skip this step');
    };
    await asks();
    await user.click(within(dock).getByTestId('kit-tour-forward'));
    await stepTitle('Last');
    await user.click(within(await card()).getByRole('button', { name: 'Back' }));
    await stepTitle('Act');
    await asks();
  });
});

describe("the hood's link", () => {
  it('is underlined, so a reader tells it from its sentence by more than its colour', async () => {
    renderPageTour('/list');
    const bubble = await card();
    const link = within(within(bubble).getByTestId('kit-tour-hood')).getByRole('link', { name: /Its page/ });
    expect(link).toHaveAttribute('data-underline', 'always');
  });
});

/** Two steps marking the same sections: the first's words number them, the second's do not. */
const MARK_TOUR = defineTour({
  routes: [{ id: 'marks', label: 'Marks', finish: 'Done.' }],
  chapters: [
    {
      id: 'm',
      title: 'Marks',
      steps: [
        {
          id: 'numbered',
          target: 'a-one',
          title: 'Numbered',
          say: '(1) The second section, (2) the third.',
          marks: ['a-two', 'b-one'],
          routes: ['marks'],
        },
        {
          id: 'plain',
          target: 'c-one',
          title: 'Plain',
          say: 'Words that number nothing.',
          marks: ['a-two', 'b-one'],
          routes: ['marks'],
        },
      ],
    },
  ],
});

describe("a step's numbered marks", () => {
  it('are drawn where the words number them, and not where they number nothing', async () => {
    const user = userEvent.setup();
    renderTour({ tour: MARK_TOUR, start: 'marks' });
    await stepTitle('Numbered');
    await waitFor(() => expect(document.querySelectorAll('[data-kit-tour-mark]')).toHaveLength(2));
    await user.click(within(await card()).getByTestId('kit-tour-forward'));
    await stepTitle('Plain');
    expect(document.querySelectorAll('[data-kit-tour-mark]')).toHaveLength(0);
  });
});

describe('a card in the flow', () => {
  it('is at most 720 px wide, as wide as the page allows up to that', async () => {
    const user = userEvent.setup();
    renderPageTour('/list');
    await user.click(within(await card()).getByRole('button', { name: 'Next' }));
    expect(await stepTitle('Above')).toBeInTheDocument();
    expect((await card()).style.maxWidth).toMatch(/^calc\(45rem \* var\(--mantine-scale\)\)$|^720px$/);
  });
});

/**
 * A tour whose first step's Next presses a control that opens a panel (the next step's section), whose third step names
 * a control that writes, and whose last step waits.
 */
const PRESS_TOUR = defineTour({
  writes: ['[data-testid="write"]'],
  routes: [{ id: 'only', label: 'Only', finish: 'Done.' }],
  chapters: [
    {
      id: 'p',
      title: 'Presses',
      steps: [
        {
          id: 'open',
          target: 'row',
          title: 'The row',
          say: 'A row.',
          next: 'Next presses Open on this row.',
          nextPress: {
            control: ['[data-testid="open"]'],
            name: 'Open',
            of: () => " on Ann's row",
            done: '[data-kit-tour="panel"]',
            doneNext: 'The panel is open: Next goes to it.',
          },
          routes: ['only'],
        },
        { id: 'panel', target: 'panel', title: 'The panel', say: 'The panel.', routes: ['only'] },
        {
          id: 'write',
          target: 'row',
          title: 'Write',
          say: 'Write it.',
          next: 'Next presses Write.',
          nextPress: { control: ['[data-testid="write"]'], name: 'Write' },
          routes: ['only'],
        },
        {
          id: 'wait',
          target: 'row',
          title: 'Wait',
          say: 'Reading.',
          wait: true,
          next: 'Next waits until the row is read.',
          routes: ['only'],
        },
      ],
    },
  ],
});

/** The presses the page has heard, counted outside the page. */
const clicks = { open: 0, write: 0 };

/** The card's title once it is the one named: the card is drawn anew for each step. */
const titleSoon = (name: string) =>
  waitFor(() => within(screen.getByRole('region', { name: 'Tour' })).getByRole('heading', { name }), {
    timeout: 3000,
  });

function PressPage({ opened = false }: { opened?: boolean }) {
  const [open, setOpen] = useState(opened);
  return (
    <main>
      <section data-kit-tour="row">
        <h2>Row</h2>
        <button
          type="button"
          data-testid="open"
          onClick={() => {
            clicks.open += 1;
            setOpen(true);
          }}
        >
          Open
        </button>
        <button type="button" data-testid="write" onClick={() => (clicks.write += 1)}>
          Write
        </button>
      </section>
      {open ? (
        <section data-kit-tour="panel">
          <h2>Panel</h2>
        </section>
      ) : null}
    </main>
  );
}

function renderPress(opened = false, waitAtMostMs?: number) {
  clicks.open = 0;
  clicks.write = 0;
  renderUi(
    <TourProvider
      tour={PRESS_TOUR}
      storageKey={KEY}
      welcomeTitle="W"
      start="only"
      waitAtMostMs={waitAtMostMs}
    >
      <PressPage opened={opened} />
    </TourProvider>,
  );
  return clicks;
}

const reducedMotion = () =>
  vi.spyOn(window, 'matchMedia').mockImplementation(
    (query: string) =>
      ({
        matches: /prefers-reduced-motion: reduce/.test(query),
        media: query,
        onchange: null,
        addEventListener: () => {},
        removeEventListener: () => {},
        addListener: () => {},
        removeListener: () => {},
        dispatchEvent: () => false,
      }) as MediaQueryList,
  );

describe('Next shows its press, then makes it', () => {
  it('draws the pointer, makes the press once, goes on, and the next card says what Next pressed', async () => {
    const user = userEvent.setup();
    const clicks = renderPress();
    await stepTitle('The row');
    expect(within(await card()).getByTestId('kit-tour-next')).toHaveTextContent(
      'Next presses Open on this row.',
    );
    await user.click(within(await card()).getByTestId('kit-tour-forward'));
    expect(screen.getByTestId('kit-tour-press-pointer')).toBeInTheDocument();
    expect(within(await card()).getByTestId('kit-tour-forward')).toBeDisabled();
    expect(clicks.open).toBe(0);
    expect(await titleSoon('The panel')).toBeInTheDocument();
    expect(clicks.open).toBe(1);
    expect(screen.queryByTestId('kit-tour-press-pointer')).toBeNull();
    expect(within(await card()).getByTestId('kit-tour-came')).toHaveTextContent(
      "Next pressed Open on Ann's row.",
    );
    expect(screen.getByText(/^Next pressed Open on Ann's row\. Step 2 of 4/)).toBeInTheDocument();
  });

  it("takes the reader's own press of the control as the step's, and says so", async () => {
    const user = userEvent.setup();
    const clicks = renderPress();
    await stepTitle('The row');
    await waitFor(() => expect(screen.getByTestId('open')).toHaveAttribute('data-kit-tour-try'));
    await user.click(screen.getByTestId('open'));
    expect(await titleSoon('The panel')).toBeInTheDocument();
    expect(clicks.open).toBe(1);
    expect(within(await card()).getByTestId('kit-tour-came')).toHaveTextContent(
      "You pressed Open on Ann's row.",
    );
  });

  it('under reduced motion draws no pointer: the second line says what it is pressing, then it presses', async () => {
    reducedMotion();
    const user = userEvent.setup();
    const clicks = renderPress();
    await stepTitle('The row');
    await user.click(within(await card()).getByTestId('kit-tour-forward'));
    expect(within(await card()).getByTestId('kit-tour-next')).toHaveTextContent(
      "Pressing Open on Ann's row.",
    );
    expect(screen.queryByTestId('kit-tour-press-pointer')).toBeNull();
    expect(await titleSoon('The panel')).toBeInTheDocument();
    expect(clicks.open).toBe(1);
  });

  it('makes no press once Escape closes the tour while the pointer is on its way', async () => {
    const user = userEvent.setup();
    const clicks = renderPress();
    await stepTitle('The row');
    await user.click(within(await card()).getByTestId('kit-tour-forward'));
    fireEvent.keyDown(await stepTitle('The row'), { key: 'Escape' });
    await waitFor(() => expect(screen.queryByRole('region', { name: 'Tour' })).toBeNull());
    await new Promise((r) => setTimeout(r, 900));
    expect(clicks.open).toBe(0);
    expect(screen.queryByTestId('kit-tour-press-pointer')).toBeNull();
  });

  it('goes on without a press where the press is made already, and says so instead of naming it', async () => {
    const user = userEvent.setup();
    const clicks = renderPress(true);
    await stepTitle('The row');
    await waitFor(async () =>
      expect(within(await card()).getByTestId('kit-tour-next')).toHaveTextContent(
        'The panel is open: Next goes to it.',
      ),
    );
    await user.click(within(await card()).getByTestId('kit-tour-forward'));
    expect(screen.queryByTestId('kit-tour-press-pointer')).toBeNull();
    expect(await stepTitle('The panel')).toBeInTheDocument();
    expect(clicks.open).toBe(0);
    expect(within(await card()).queryByTestId('kit-tour-came')).toBeNull();
  });

  it("still names its press in a window's dock that the press did not open, and not in one it did", async () => {
    const plain = defineTour({
      ...PRESS_TOUR,
      chapters: [{ ...PRESS_TOUR.chapters[0], steps: [PRESS_TOUR.chapters[0].steps[0]] }],
    });
    const opener = {
      ...plain,
      chapters: [
        {
          ...plain.chapters[0],
          steps: [
            {
              ...plain.chapters[0].steps[0],
              nextPress: { ...plain.chapters[0].steps[0].nextPress!, opensDock: true },
            },
          ],
        },
      ],
    };
    for (const [tour, named] of [
      [plain, true],
      [opener, false],
    ] as const) {
      const view = renderUi(
        <TourProvider tour={tour} storageKey={KEY} welcomeTitle="W" start="only">
          <PressPage />
          <TourDock form="card" />
        </TourProvider>,
      );
      const dock = await screen.findByTestId('kit-tour-dock');
      await waitFor(() => expect(dock).toContainElement(screen.getByRole('region', { name: 'Tour' })));
      if (named)
        expect(within(dock).getByTestId('kit-tour-next')).toHaveTextContent('Next presses Open on this row.');
      else expect(within(dock).queryByTestId('kit-tour-next')).toBeNull();
      view.unmount();
      localStorage.clear();
    }
  });

  it('never presses a control that writes, and a step that waits cannot be passed by Next', async () => {
    const user = userEvent.setup();
    const clicks = renderPress(true);
    await stepTitle('The row');
    await user.click(within(await card()).getByTestId('kit-tour-forward'));
    await stepTitle('The panel');
    await user.click(within(await card()).getByTestId('kit-tour-forward'));
    await stepTitle('Write');
    await user.click(within(await card()).getByTestId('kit-tour-forward'));
    expect(screen.queryByTestId('kit-tour-press-pointer')).toBeNull();
    expect(await stepTitle('Wait')).toBeInTheDocument();
    expect(clicks.write).toBe(0);
    const forward = within(await card()).getByTestId('kit-tour-forward');
    expect(forward).toBeDisabled();
    expect(forward).toHaveAttribute('data-waiting', 'true');
  });

  it('lets a step that has waited its longest be passed, with the button saying so', async () => {
    const user = userEvent.setup();
    renderPress(true, 600);
    await stepTitle('The row');
    await user.click(within(await card()).getByTestId('kit-tour-forward'));
    await stepTitle('The panel');
    await user.click(within(await card()).getByTestId('kit-tour-forward'));
    await stepTitle('Write');
    await user.click(within(await card()).getByTestId('kit-tour-forward'));
    await stepTitle('Wait');
    const forward = () =>
      within(screen.getByRole('region', { name: 'Tour' })).getByTestId('kit-tour-forward');
    expect(forward()).toBeDisabled();
    expect(forward()).toHaveTextContent('Finish');
    // Still marked waiting, so what reads the page can tell the step's own end from its skip.
    await waitFor(() => expect(forward()).toBeEnabled(), { timeout: 3000 });
    expect(forward()).toHaveAttribute('data-waiting', 'true');
    expect(forward()).toHaveTextContent('End the tour here');
    await user.click(forward());
    expect(await screen.findByRole('heading', { name: 'That is the tour.' })).toBeInTheDocument();
  });

  it('says on the second line what the forward button does once the step has waited its longest', async () => {
    const user = userEvent.setup();
    renderPress(true, 600);
    await stepTitle('The row');
    await user.click(within(await card()).getByTestId('kit-tour-forward'));
    await stepTitle('The panel');
    await user.click(within(await card()).getByTestId('kit-tour-forward'));
    await stepTitle('Write');
    await user.click(within(await card()).getByTestId('kit-tour-forward'));
    await stepTitle('Wait');
    const line = () => within(screen.getByRole('region', { name: 'Tour' })).getByTestId('kit-tour-next');
    expect(line()).toHaveTextContent('Next waits until the row is read.');
    await waitFor(
      () =>
        expect(
          within(screen.getByRole('region', { name: 'Tour' })).getByTestId('kit-tour-forward'),
        ).toBeEnabled(),
      { timeout: 3000 },
    );
    // The line no longer says Next waits: it says what the button, now "End the tour here", does.
    expect(line()).toHaveTextContent('End the tour here closes it without waiting.');
    expect(screen.getByRole('region', { name: 'Tour' })).not.toHaveTextContent('Next waits');
  });
});
