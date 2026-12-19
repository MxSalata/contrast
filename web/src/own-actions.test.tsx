// Every action of the reader against every part of the page: from the press until every read it may change has
// answered again, no part shows a sentence, a figure, a link or a button of the state before, and no part goes from a
// later state back to an earlier one. The action itself answers late and every read after the press answers later
// still, each on its own delay, so the page is sampled while some reads have answered and others have not.
import { screen, waitFor, within } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { afterEach, describe, expect, it, vi } from 'vitest';
import { receiptReference } from '@/devmock/receipts';
import type { MockOptions } from '@/devmock/api';
import { renderPage } from '@/test/app';

afterEach(() => {
  vi.unstubAllGlobals();
  window.location.hash = '';
  localStorage.clear();
});

const WAIT = 20_000;
const EPISODE = 'se-1-PART001-1';
const A91 = receiptReference().shipments.a91f55ee.id;
const NOT_SENT = 'Packing task not sent: Supply Chain Orchestrator did not accept it.';

/** How long each read waits once armed, by its path: every read on its own delay, the action's answer first. */
function delayOf(path: string, method: string): number {
  if (method !== 'GET') return 400;
  if (path.startsWith('/board')) return 700;
  if (path === '/shortages') return 1300;
  if (path.startsWith('/shortages/')) return 1000;
  if (path === '/releases') return 1600;
  if (path.startsWith('/releases/')) return 1900;
  if (path.startsWith('/orders/')) return 900;
  if (path.startsWith('/weather')) return 1100;
  if (path.startsWith('/workspace')) return 800;
  return 600;
}

function slowAfterPress() {
  let armed = false;
  return {
    arm: () => (armed = true),
    answerDelayMs: (path: string, method: string) => (armed ? delayOf(path, method) : 0),
  };
}

interface Sample {
  at: number;
  text: string;
  /** Enabled buttons and links, by their names. */
  offered: string[];
}

/** The page's text and what it offers, on every change from the press on, until stopped. */
function sample() {
  const samples: Sample[] = [];
  const started = Date.now();
  const take = () => {
    const main = document.querySelector('main');
    const dialogs = [...document.querySelectorAll('[role="dialog"]')];
    const text = [main, ...dialogs].map((e) => e?.textContent ?? '').join(' | ');
    const offered = [
      ...document.querySelectorAll(
        'main button:not([disabled]), main a[href], [role="dialog"] button:not([disabled])',
      ),
    ].map((e) => e.getAttribute('aria-label') ?? e.textContent?.trim() ?? '');
    samples.push({ at: Date.now() - started, text, offered });
  };
  const observer = new MutationObserver(take);
  observer.observe(document.body, { subtree: true, childList: true, characterData: true, attributes: true });
  return { samples, take, stop: () => observer.disconnect() };
}

interface Case {
  name: string;
  options?: MockOptions;
  hash: string;
  /** Gets the page to the press: returns the press. */
  ready(user: ReturnType<typeof userEvent.setup>): Promise<() => Promise<void>>;
  /** The state before: none of these may show from the press until the page rests. */
  before: (string | RegExp)[];
  /** Buttons or links of the state before, by name: none may be offered meanwhile. */
  offeredBefore?: (string | RegExp)[];
  /**
   * The state before that the action's own dialog shows until its answer: from the first sample that shows the answer
   * (`shown`), none of `before` may show, the dialog closing on it included.
   */
  answered?: { shown: (s: Sample) => boolean; before: (string | RegExp)[] };
  /** The page at rest after the action, once every read has answered. */
  after(): void;
  /** States in their order: once one is shown, no earlier one shows again. */
  order?: RegExp[];
  /** What the reader does next while the reads are still slow, sampled the same way (Back to the board). */
  then?(user: ReturnType<typeof userEvent.setup>): Promise<void>;
  /** The state before what the reader did next. */
  thenBefore?: (string | RegExp)[];
  thenAfter?(): void;
}

const dueNow = () => screen.getByTestId('board-due-now');
const region = (name: string) => screen.getByRole('region', { name });

const CASES: Case[] = [
  {
    name: 'a decision, then back to the board',
    hash: `#/shortages/${EPISODE}`,
    ready: async (user) => {
      const area = await screen.findByTestId('decision-area', {}, { timeout: WAIT });
      // Choosing the card decides nothing: the button under the cards does.
      await user.click(await within(area).findByRole('radio', { name: /Ask the dock/ }, { timeout: WAIT }));
      const ask = within(area).getByRole('button', { name: 'Decide: ask the dock' });
      return () => user.click(ask);
    },
    before: [/Decision needed/, /waiting for the decision/],
    offeredBefore: ['Decide: ask the dock', /^Decide$/],
    after: () => expect(screen.getByTestId('decided-line')).toHaveTextContent(/^Decided/),
    order: [/Saving the decision|Saving your decision/, /Decided \d/],
    then: (user) => user.click(screen.getByTestId('back-to-board')),
    // The view has said "Decided": the board never says the decision is still awaited or being saved.
    thenBefore: [/Saving the decision/, /Decision needed/],
    thenAfter: () =>
      expect(screen.getByTestId(`shortage-line-${EPISODE}`)).toHaveTextContent(
        /Decided \d\d:\d\d [A-Z]+: ask the dock/,
      ),
  },
  {
    name: '"Try again" on a failed analysis',
    options: { startState: 'failed', analysisMs: 600 },
    hash: `#/shortages/${EPISODE}`,
    ready: async (user) => {
      const again = await screen.findByTestId(`try-again-${EPISODE}`, {}, { timeout: WAIT });
      return () => user.click(again);
    },
    before: [/did not finish/],
    offeredBefore: ['Try again'],
    after: () =>
      expect(
        within(screen.getByTestId('decision-area')).getByRole('radio', { name: /Ask the dock/ }),
      ).toBeEnabled(),
  },
  {
    name: "approving today's release",
    hash: '#/',
    ready: async (user) => {
      await waitFor(
        () => expect(dueNow()).toHaveTextContent('Due now: 94 of 97 orders ready to pack, 3 short.'),
        {
          timeout: WAIT,
        },
      );
      await user.click(within(region('Release')).getByRole('button', { name: /^Review today's release/ }));
      const review = await screen.findByRole('dialog', { name: 'Release review' }, { timeout: WAIT });
      const approve = within(review).getByRole('button', { name: /^Release these [\d,]+ orders$/ });
      return () => user.click(approve);
    },
    before: [/orders ready to pack/, /No release yet/, /Review today's release \(94 orders\)/],
    offeredBefore: [/^Review today's release \(94/],
    // The review is open until the approval answers; from its answer (the release's Packing list in the box) nothing of
    // the review before it shows, its exit included.
    answered: {
      shown: (s) => s.offered.includes('Packing list'),
      before: [/Nothing is reserved yet/i, /will be reserved/, /The preview holds for/],
    },
    after: () => expect(dueNow()).toHaveTextContent('Due now: 94 of 97 orders released, 3 short.'),
  },
  {
    name: 'cancelling a release',
    options: { startReleased: true },
    hash: '#/',
    ready: async (user) => {
      await waitFor(() => expect(dueNow()).toHaveTextContent('Due now: 94 of 97 orders released, 3 short.'), {
        timeout: WAIT,
      });
      await user.click(within(region('Orders')).getByRole('tab', { name: /Released/ }));
      const banner = await screen.findByTestId('released-banner', {}, { timeout: WAIT });
      await user.click(
        await within(banner).findByRole('button', { name: 'Cancel release' }, { timeout: WAIT }),
      );
      const dialog = await screen.findByRole('dialog', { name: /Cancel/ }, { timeout: WAIT });
      const confirm = within(dialog).getByRole('button', { name: 'Cancel release' });
      return () => user.click(confirm);
    },
    before: [/94 of 97 orders released/],
    offeredBefore: ['Cancel release'],
    after: () => expect(dueNow()).toHaveTextContent(/orders ready to pack/),
  },
  {
    name: 'recording a receipt, then back to the board',
    options: { startReleased: true },
    hash: `#/shortages/${EPISODE}`,
    ready: async (user) => {
      await user.click(await screen.findByTestId(`record-receipt-${A91}`, {}, { timeout: WAIT }));
      const dialog = await screen.findByRole('dialog');
      await user.selectOptions(within(dialog).getByLabelText('Expiry date: day'), '31');
      await user.selectOptions(within(dialog).getByLabelText('Expiry date: month'), 'Dec');
      await user.selectOptions(within(dialog).getByLabelText('Expiry date: year'), '2028');
      await user.click(within(dialog).getByTestId('receipt-see'));
      await within(dialog).findByTestId('receipt-preview', {}, { timeout: WAIT });
      const record = within(dialog).getByTestId('receipt-record');
      return () => user.click(record);
    },
    before: [/3 (orders )?due now blocked/, /94 of 97 orders released, 3 short\./],
    after: () =>
      expect(screen.getByTestId('shortage-state-line')).toHaveTextContent(
        /still short for [\d,]+ later orders/,
      ),
    then: (user) => user.click(screen.getByTestId('back-to-board')),
    thenAfter: () =>
      expect(dueNow()).toHaveTextContent(
        'Due now: 94 of 97 orders released, 3 ready to release, none short.',
      ),
  },
  {
    name: '"Send again" on a packing task not sent',
    options: { startReleased: true, packingFailures: 1, handoffMs: 200 },
    hash: '#/',
    ready: async (user) => {
      await user.click(
        await within(await screen.findByRole('region', { name: 'Orders' }, { timeout: WAIT })).findByRole(
          'tab',
          { name: /Released/ },
          { timeout: WAIT },
        ),
      );
      const banner = await screen.findByTestId('released-banner', {}, { timeout: WAIT });
      await waitFor(() => expect(banner).toHaveTextContent(NOT_SENT), { timeout: WAIT });
      const send = within(banner).getByRole('button', { name: 'Send again' });
      return () => user.click(send);
    },
    before: [NOT_SENT],
    offeredBefore: ['Send again'],
    after: () =>
      expect(screen.getByTestId('released-banner')).toHaveTextContent(
        /Packing task \d+ is open in Supply Chain/,
      ),
  },
  {
    name: '"Mark packing started" on the packing list',
    options: { startReleased: true, handoffMs: 200, packingStartMs: 300 },
    hash: '#/',
    ready: async (user) => {
      await user.click(
        await within(await screen.findByRole('region', { name: 'Release' }, { timeout: WAIT })).findByRole(
          'link',
          { name: 'Packing list' },
          { timeout: WAIT },
        ),
      );
      const start = await screen.findByRole('button', { name: 'Mark packing started' }, { timeout: WAIT });
      // The scan bar's read of the picks has answered and its buttons are drawn, so nothing of the bar changes between
      // the press's two clicks.
      await screen.findByTestId('scan-try-next', {}, { timeout: WAIT });
      // The lot codes are drawn too, folded, for the printed sheet.
      await waitFor(() => expect(screen.getAllByTestId('lot-qr').length).toBeGreaterThan(0), {
        timeout: WAIT,
      });
      // The press asks once before it acts: the start is sent by its "Yes".
      return async () => {
        await user.click(start);
        await user.click(screen.getByRole('button', { name: 'Yes, mark packing started' }));
      };
    },
    // The task's own line follows its reads (open, then started): what the press must never offer again is its button.
    before: [],
    offeredBefore: ['Mark packing started', 'Cancel release'],
    after: () => expect(screen.getByTestId('packing-state')).toHaveTextContent(/Packing started/),
  },
  {
    name: '"Inspect" on the humidity alert',
    hash: '#/humidity',
    ready: async (user) => {
      const decide = await screen.findByRole('group', { name: 'Decide' }, { timeout: WAIT });
      // Choosing the card decides nothing: the button under the cards does.
      await user.click(screen.getByRole('radio', { name: 'Inspect' }));
      const inspect = within(decide).getByRole('button', { name: 'Decide: inspect' });
      return () => user.click(inspect);
    },
    before: ['Awaiting a decision.'],
    offeredBefore: ['Decide: inspect', /^Decide$/],
    after: () => expect(screen.getByTestId('humidity-panel')).toHaveTextContent(/Asked \d\d:\d\d/),
  },
  {
    name: 'resetting the workspace',
    options: { startReleased: true },
    hash: '#/',
    ready: async (user) => {
      await waitFor(() => expect(dueNow()).toHaveTextContent('Due now: 94 of 97 orders released, 3 short.'), {
        timeout: WAIT,
      });
      await user.click(screen.getByTestId('header-reset'));
      const dialog = await screen.findByRole('dialog', { name: /Reset/ }, { timeout: WAIT });
      const confirm = within(dialog).getByTestId('header-reset-confirm');
      return () => user.click(confirm);
    },
    before: [/94 of 97 orders released/],
    after: () => expect(dueNow()).toHaveTextContent('Due now: 94 of 97 orders ready to pack, 3 short.'),
  },
];

const shows = (s: Sample, m: string | RegExp) =>
  typeof m === 'string' ? s.text.includes(m) : m.test(s.text);
const offers = (s: Sample, m: string | RegExp) =>
  s.offered.some((o) => (typeof m === 'string' ? o === m : m.test(o)));

function checkWindow(c: Case, samples: Sample[], step: string) {
  for (const s of samples) {
    for (const m of c.before)
      expect([c.name, step, s.at, shows(s, m) ? String(m) : null]).toEqual([c.name, step, s.at, null]);
    for (const m of c.offeredBefore ?? [])
      expect([c.name, step, s.at, offers(s, m) ? String(m) : null]).toEqual([c.name, step, s.at, null]);
  }
  if (c.answered) {
    const from = samples.findIndex(c.answered.shown);
    expect([c.name, step, from >= 0]).toEqual([c.name, step, true]);
    for (const s of samples.slice(from))
      for (const m of c.answered.before)
        expect([c.name, step, s.at, shows(s, m) ? String(m) : null]).toEqual([c.name, step, s.at, null]);
  }
  if (!c.order) return;
  let reached = -1;
  for (const s of samples) {
    const stage = c.order.reduce((best, re, i) => (re.test(s.text) ? i : best), -1);
    // A sample showing an earlier state than one already shown is a step backwards.
    for (let i = 0; i < reached; i += 1)
      if (c.order[i].test(s.text) && !c.order[reached].test(s.text))
        expect([c.name, step, s.at, `back to ${c.order[i]}`]).toEqual([c.name, step, s.at, null]);
    reached = Math.max(reached, stage);
  }
}

describe("the reader's own actions, against every part of the page", () => {
  for (const c of CASES)
    it(`shows no part of the state before, and never goes back, after ${c.name}`, async () => {
      const user = userEvent.setup();
      const slow = slowAfterPress();
      renderPage(c.hash, { ...c.options, answerDelayMs: slow.answerDelayMs });
      await screen.findByTestId('board-summary', {}, { timeout: WAIT }).catch(() => null);
      const press = await c.ready(user);
      const seen = c;
      const s = sample();
      slow.arm();
      await press();
      s.take();
      await waitFor(c.after, { timeout: WAIT });
      // Every read asked after the press has answered by now; the page is watched a moment longer at rest.
      await new Promise((done) => setTimeout(done, 2_500));
      s.take();
      s.stop();
      expect(s.samples.length).toBeGreaterThan(2);
      checkWindow(seen, s.samples.slice(1), 'press');
      if (c.then) {
        const t = sample();
        await c.then(user);
        t.take();
        await waitFor(c.thenAfter!, { timeout: WAIT });
        await new Promise((done) => setTimeout(done, 2_500));
        t.take();
        t.stop();
        checkWindow(
          {
            ...seen,
            before: [...seen.before, ...(c.thenBefore ?? [])],
            order: undefined,
            answered: undefined,
          },
          t.samples,
          'then',
        );
      }
    }, 90_000);
});

describe('the release review as it closes', () => {
  it("keeps the preview's own minutes for as long as it is drawn, and leaves at once on the approval's answer", async () => {
    const user = userEvent.setup();
    renderPage('#/');
    await waitFor(
      () => expect(dueNow()).toHaveTextContent('Due now: 94 of 97 orders ready to pack, 3 short.'),
      {
        timeout: WAIT,
      },
    );
    const own = 'The preview holds for 15 minutes';
    const review = () => document.querySelector('[data-testid="release-preview"]');
    const open = async () => {
      await user.click(within(region('Release')).getByRole('button', { name: /^Review today's release/ }));
      const dialog = await screen.findByRole('dialog', { name: 'Release review' }, { timeout: WAIT });
      expect(dialog).toHaveTextContent(own);
      return dialog;
    };
    // Closed by the reader: it may fade, and while it is drawn its minutes are the preview's own.
    await open();
    const fading: string[] = [];
    const watchFade = new MutationObserver(() => {
      const r = review();
      if (r) fading.push(r.textContent ?? '');
    });
    watchFade.observe(document.body, {
      subtree: true,
      childList: true,
      characterData: true,
      attributes: true,
    });
    await user.keyboard('{Escape}');
    await waitFor(() => expect(review()).toBeNull(), { timeout: WAIT });
    watchFade.disconnect();
    for (const t of fading.filter((x) => /The preview holds for/.test(x))) expect(t).toContain(own);
    // Closed by the approval's answer: from the moment the page shows the release it made, the review is not drawn.
    const dialog = await open();
    const after: { answered: boolean; review: string | null }[] = [];
    const watchAnswer = new MutationObserver(() =>
      after.push({
        answered: within(region('Release')).queryAllByRole('link', { name: 'Packing list' }).length > 0,
        review: review()?.textContent ?? null,
      }),
    );
    watchAnswer.observe(document.body, {
      subtree: true,
      childList: true,
      characterData: true,
      attributes: true,
    });
    await user.click(within(dialog).getByRole('button', { name: /^Release these [\d,]+ orders$/ }));
    await within(region('Release')).findByRole('link', { name: 'Packing list' }, { timeout: WAIT });
    await new Promise((done) => setTimeout(done, 400));
    watchAnswer.disconnect();
    const from = after.findIndex((x) => x.answered);
    expect(from).toBeGreaterThanOrEqual(0);
    for (const x of after.slice(from)) {
      if (x.review !== null && /The preview holds for/.test(x.review)) expect(x.review).toContain(own);
      expect(x.review).toBeNull();
    }
  }, 60_000);
});

/** A wait the test opens itself: the request or its answer is held until then. */
function gate() {
  let open: () => void = () => {};
  const wait = new Promise<void>((done) => (open = done));
  return { wait, open };
}

/** Puts a stand-in in front of the development data's fetch: `pick` may answer a request itself. */
function inFront(pick: (url: URL, method: string) => Promise<Response> | null) {
  const inner = globalThis.fetch;
  vi.stubGlobal('fetch', (input: RequestInfo | URL, init?: RequestInit) => {
    // The page asks by a path alone, as the development data's own stand-in reads it.
    const url =
      typeof input === 'string' || input instanceof URL
        ? new URL(String(input), 'http://localhost')
        : new URL(input.url);
    const method = (init?.method ?? (input instanceof Request ? input.method : 'GET')).toUpperCase();
    return pick(url, method) ?? inner(input, init);
  });
}

const apiPath = (url: URL) => url.pathname.replace(/^\/contrast\/api\/v1/, '');

describe('slow, lost and late answers', () => {
  it('never takes a read asked before a cancel as the read after it: the release it held is never written back', async () => {
    const user = userEvent.setup();
    const held = gate();
    let holdOne = false;
    const { client } = renderPage('#/', {
      startReleased: true,
      // The release's own read asked before the press answers only when the test lets it, after the reads after it.
      answerDelayMs: (path, method) => {
        if (method === 'GET' && path === '/releases/rel-1-1' && holdOne) {
          holdOne = false;
          return held.wait;
        }
        return 0;
      },
    });
    await screen.findByTestId('release-rel-1-1', {}, { timeout: WAIT });
    window.location.hash = '#/releases/rel-1-1/packing';
    await screen.findByTestId('packing-totals', {}, { timeout: WAIT });
    const list = screen.getByTestId('packing-list');
    holdOne = true;
    void client.refetchQueries({ queryKey: ['release', 'rel-1-1'] });
    await user.click(within(list).getByRole('button', { name: 'Cancel release' }));
    const dialog = await screen.findByRole('dialog', { name: /Cancel/ }, { timeout: WAIT });
    await user.click(within(dialog).getByRole('button', { name: 'Cancel release' }));
    await waitFor(
      () =>
        expect(
          client.getQueryData<{ items: { releaseId: string; state: string }[] }>(['releases'])?.items[0]
            ?.state,
        ).toBe('cancelled'),
      { timeout: WAIT },
    );
    // The read asked before the press now answers "released".
    held.open();
    await new Promise((done) => setTimeout(done, 600));
    const listed = client
      .getQueryData<{ items: { releaseId: string; state: string }[] }>(['releases'])
      ?.items.find((r) => r.releaseId === 'rel-1-1');
    expect(listed?.state).toBe('cancelled');
    expect(screen.getByTestId('packing-list')).toHaveTextContent(/Cancelled \d\d:\d\d/);
    expect(screen.queryByTestId('packing-totals')).toBeNull();
  }, 60_000);

  it('holds a decision whose answer was lost, then says it was recorded, never asking for it again meanwhile', async () => {
    const user = userEvent.setup();
    let lose = false;
    renderPage(`#/shortages/${EPISODE}`, {
      lostAnswer: (path, method) => method === 'POST' && path.endsWith('/decide') && lose,
      answerDelayMs: (path, method) => (lose && method === 'GET' ? delayOf(path, method) : 0),
    });
    const area = await screen.findByTestId('decision-area', {}, { timeout: WAIT });
    // Choosing the card decides nothing: the button under the cards does.
    await user.click(await within(area).findByRole('radio', { name: /Ask the dock/ }, { timeout: WAIT }));
    const ask = within(area).getByRole('button', { name: 'Decide: ask the dock' });
    lose = true;
    const s = sample();
    await user.click(ask);
    await screen.findByText('No answer came, but your decision is recorded.', {}, { timeout: WAIT });
    await waitFor(() => expect(screen.getByTestId('decided-line')).toHaveTextContent(/^Decided/), {
      timeout: WAIT,
    });
    s.take();
    s.stop();
    for (const x of s.samples) {
      expect([x.at, /Decision needed/.test(x.text)]).toEqual([x.at, false]);
      expect([x.at, x.offered.includes('Decide: ask the dock')]).toEqual([x.at, false]);
    }
  }, 60_000);

  it('says when a decision whose answer was lost was not recorded, and offers the choice again', async () => {
    const user = userEvent.setup();
    renderPage(`#/shortages/${EPISODE}`);
    const area = await screen.findByTestId('decision-area', {}, { timeout: WAIT });
    // Choosing the card decides nothing: the button under the cards does.
    await user.click(await within(area).findByRole('radio', { name: /Ask the dock/ }, { timeout: WAIT }));
    const ask = within(area).getByRole('button', { name: 'Decide: ask the dock' });
    // The request is lost before it reaches the application: nothing is decided.
    let once = true;
    inFront((url, method) => {
      if (method !== 'POST' || !apiPath(url).endsWith('/decide') || !once) return null;
      once = false;
      return Promise.reject(new TypeError('The connection dropped.'));
    });
    await user.click(ask);
    await screen.findByText(
      'No answer came and your decision was not recorded: decide again here.',
      {},
      { timeout: WAIT },
    );
    expect(
      within(screen.getByTestId('decision-area')).getByRole('button', { name: 'Decide: ask the dock' }),
    ).toBeEnabled();
  }, 60_000);

  it('keeps an approval whose answer was lost held, then says the orders are released', async () => {
    const user = userEvent.setup();
    let lose = false;
    renderPage('#/', {
      lostAnswer: (path, method) => method === 'POST' && path === '/releases' && lose,
      answerDelayMs: (path, method) => (lose && method === 'GET' ? delayOf(path, method) : 0),
    });
    await waitFor(
      () => expect(dueNow()).toHaveTextContent('Due now: 94 of 97 orders ready to pack, 3 short.'),
      { timeout: WAIT },
    );
    await user.click(within(region('Release')).getByRole('button', { name: /^Review today's release/ }));
    const review = await screen.findByRole('dialog', { name: 'Release review' }, { timeout: WAIT });
    lose = true;
    const s = sample();
    await user.click(within(review).getByRole('button', { name: /^Release these [\d,]+ orders$/ }));
    await screen.findByText('No answer came, but the orders are released.', {}, { timeout: WAIT });
    await waitFor(() => expect(dueNow()).toHaveTextContent(/94 of 97 orders released/), { timeout: WAIT });
    s.take();
    s.stop();
    for (const x of s.samples.slice(1))
      expect([x.at, /94 of 97 orders ready to pack/.test(x.text)]).toEqual([x.at, false]);
  }, 60_000);

  it('says a held part could not be read again, with Read again, when its read never answers', async () => {
    vi.useFakeTimers({ shouldAdvanceTime: true });
    try {
      const user = userEvent.setup({ advanceTimers: vi.advanceTimersByTime });
      let hang = false;
      renderPage('#/');
      // The release box's own read of the orders due now, after the approval, is never answered.
      inFront((url, method) =>
        hang && method === 'GET' && apiPath(url) === '/board' && url.searchParams.get('tab') === 'due_now'
          ? new Promise<Response>(() => {})
          : null,
      );
      await waitFor(
        () => expect(dueNow()).toHaveTextContent('Due now: 94 of 97 orders ready to pack, 3 short.'),
        { timeout: WAIT },
      );
      await user.click(within(region('Release')).getByRole('button', { name: /^Review today's release/ }));
      const review = await screen.findByRole('dialog', { name: 'Release review' }, { timeout: WAIT });
      hang = true;
      await user.click(within(review).getByRole('button', { name: /^Release these [\d,]+ orders$/ }));
      const box = () => screen.getByTestId('todays-release-planning');
      await waitFor(() => expect(box()).toHaveTextContent('Planning again.'), { timeout: WAIT });
      await vi.advanceTimersByTimeAsync(21_000);
      await waitFor(
        () => expect(box()).toHaveTextContent('This could not be read again; Read again asks once more.'),
        { timeout: WAIT },
      );
      expect(screen.queryByRole('button', { name: /^Review today's release/ })).toBeNull();
      hang = false;
      await user.click(screen.getByTestId('todays-release-read-again'));
      await waitFor(() => expect(screen.queryByTestId('todays-release-planning')).toBeNull(), {
        timeout: WAIT,
      });
    } finally {
      vi.useRealTimers();
    }
  }, 90_000);

  it("holds the drawer's plan line from the press of Refresh until the board is read again", async () => {
    const user = userEvent.setup();
    const answer = gate();
    let holding = false;
    renderPage('#/', {
      answerDelayMs: (path, method) =>
        holding && method === 'POST' && path === '/plan/refresh' ? answer.wait : 0,
    });
    await screen.findByTestId('board-summary', {}, { timeout: WAIT });
    await user.click(
      await screen.findByRole('button', { name: 'How this was calculated' }, { timeout: WAIT }),
    );
    const line = await screen.findByTestId('drawer-plan-line', {}, { timeout: WAIT });
    const before = line.textContent ?? '';
    expect(before).not.toBe('Planning again.');
    holding = true;
    await user.click(screen.getByTestId('drawer-refresh'));
    await waitFor(() => expect(screen.getByTestId('drawer-plan-line')).toHaveTextContent('Planning again.'), {
      timeout: WAIT,
    });
    expect(screen.getByTestId('drawer-plan-line')).not.toHaveTextContent(before);
    answer.open();
    // An unchanged plan publishes nothing: the line it held is the plan again.
    await waitFor(() => expect(screen.getByTestId('drawer-plan-line')).toHaveTextContent(before), {
      timeout: WAIT,
    });
  }, 60_000);

  it('holds the humidity decision from the press of a reset', async () => {
    const user = userEvent.setup();
    const answer = gate();
    let holding = false;
    renderPage('#/', {
      answerDelayMs: (path, method) =>
        holding && method === 'POST' && path === '/workspace/reset' ? answer.wait : 0,
    });
    await screen.findByTestId('board-summary', {}, { timeout: WAIT });
    window.location.hash = '#/humidity';
    await screen.findByRole('group', { name: 'Decide' }, { timeout: WAIT });
    window.location.hash = '#/';
    await waitFor(() => expect(screen.queryByRole('group', { name: 'Decide' })).toBeNull(), {
      timeout: WAIT,
    });
    holding = true;
    await user.click(screen.getByTestId('header-reset'));
    await user.click(await screen.findByTestId('header-reset-confirm', {}, { timeout: WAIT }));
    window.location.hash = '#/humidity';
    await screen.findByTestId('humidity-planning', {}, { timeout: WAIT });
    expect(screen.queryByRole('group', { name: 'Decide' })).toBeNull();
    answer.open();
  }, 60_000);

  it('keeps the shortage on the page when a read of it in the background fails, and says so', async () => {
    let fail = false;
    const { client } = renderPage(`#/shortages/${EPISODE}`);
    await screen.findByTestId('decision-area', {}, { timeout: WAIT });
    inFront((url, method) =>
      fail && method === 'GET' && apiPath(url) === `/shortages/${EPISODE}`
        ? Promise.resolve(
            new Response(
              JSON.stringify({ code: 'server_error', message: 'The server could not read this.' }),
              {
                status: 500,
                headers: { 'Content-Type': 'application/json' },
              },
            ),
          )
        : null,
    );
    fail = true;
    void client.refetchQueries({ queryKey: ['shortage', EPISODE] });
    await screen.findByTestId('shortage-not-read-again', {}, { timeout: WAIT });
    expect(screen.getByTestId('shortage-not-read-again')).toHaveTextContent(
      'This shortage could not be read again, so this is what it said last; Try again reads it once more.',
    );
    expect(screen.getByTestId('decision-area')).toBeInTheDocument();
    expect(screen.getByTestId('shortage-state-line')).toBeInTheDocument();
  }, 60_000);

  it('shows a release cancelled from its packing list at once, before its own read answers again', async () => {
    const user = userEvent.setup();
    const read = gate();
    let holding = false;
    renderPage('#/', {
      startReleased: true,
      answerDelayMs: (path, method) =>
        holding && method === 'GET' && path === '/releases/rel-1-1' ? read.wait : 0,
    });
    await screen.findByTestId('release-rel-1-1', {}, { timeout: WAIT });
    window.location.hash = '#/releases/rel-1-1/packing';
    await screen.findByTestId('packing-totals', {}, { timeout: WAIT });
    const list = screen.getByTestId('packing-list');
    await user.click(within(list).getByRole('button', { name: 'Cancel release' }));
    const dialog = await screen.findByRole('dialog', { name: /Cancel/ }, { timeout: WAIT });
    holding = true;
    await user.click(within(dialog).getByRole('button', { name: 'Cancel release' }));
    await waitFor(() => expect(screen.getByTestId('packing-list')).toHaveTextContent(/Cancelled \d\d:\d\d/), {
      timeout: WAIT,
    });
    expect(screen.queryByTestId('packing-totals')).toBeNull();
    read.open();
  }, 60_000);

  it("follows the orders line's own read for the seventh card: another read of the board that stalls holds nothing", async () => {
    let hang = false;
    const user = userEvent.setup();
    renderPage('#/');
    await screen.findByTestId('board-summary', {}, { timeout: WAIT });
    await userEvent.click(await screen.findByRole('link', { name: 'Lakeview Supermarket' }));
    await waitFor(() => expect(screen.getByTestId('evidence-heading')).not.toHaveTextContent('Loading'), {
      timeout: WAIT,
    });
    await user.click(screen.getByRole('button', { name: 'Take the tour' }));
    const card = () => document.querySelector<HTMLElement>('[data-kit-tour-card]');
    for (let i = 1; i < 7; i += 1) {
      await waitFor(() => expect(card()).toHaveTextContent(`The tour: step ${i} of 7`), { timeout: WAIT });
      await user.click(within(card()!).getByTestId('kit-tour-forward'));
    }
    await waitFor(() => expect(card()).toHaveTextContent(/A shipment of candy canes is expected today/), {
      timeout: WAIT,
    });
    // After the approval the board draws its Released tab; the release box's own read of the orders due now stalls.
    inFront((url, method) =>
      hang && method === 'GET' && apiPath(url) === '/board' && url.searchParams.get('tab') === 'due_now'
        ? new Promise<Response>(() => {})
        : null,
    );
    await user.click(within(region('Release')).getByRole('button', { name: /^Review today's release/ }));
    const review = await screen.findByRole('dialog', { name: 'Release review' }, { timeout: WAIT });
    hang = true;
    await user.click(within(review).getByRole('button', { name: /^Release these [\d,]+ orders$/ }));
    await waitFor(() => expect(dueNow()).toHaveTextContent(/94 of 97 orders released/), { timeout: WAIT });
    await waitFor(() => expect(card()).toHaveTextContent(/A shipment of candy canes is expected today/), {
      timeout: WAIT,
    });
  }, 90_000);
});
