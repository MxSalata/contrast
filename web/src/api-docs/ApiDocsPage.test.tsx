import { act, render, screen, waitFor, within } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import axe from 'axe-core';
import { afterEach, beforeEach, describe as group, expect, it, vi } from 'vitest';
import { ApiDocsPage } from './ApiDocsPage';
import { describe, type Obj } from './describe';
import { sentOnArrival } from './send';
import hostile from './hostile.json';
import { apiDescription } from './test-description';
import * as W from './words';

const ORIGIN = window.location.origin;
const doc = apiDescription();
const model = describe(doc, new URL('/contrast/api/v1/openapi.json', ORIGIN), ORIGIN);
const nextLotExample = (
  (doc.paths as Obj)['/lots/next'] as {
    get: {
      responses: {
        '200': { content: { 'application/json': { examples: { boundaryDay: { value: unknown } } } } };
      };
    };
  }
).get.responses['200'].content['application/json'].examples.boundaryDay.value;

const json = (body: unknown, status = 200, statusText = 'OK') =>
  new Response(JSON.stringify(body), { status, statusText, headers: { 'Content-Type': 'application/json' } });

/** A stand-in for the instance: the description, the session read, and the next lot, by address. */
function instance({ description = doc as unknown, session = 401 } = {}) {
  return vi.fn(async (input: RequestInfo | URL) => {
    const url = new URL(String(input));
    if (url.origin !== ORIGIN) throw new TypeError('another origin');
    switch (url.pathname) {
      case '/contrast/api/v1/openapi.json':
        return json(description);
      case '/contrast/api/v1/workspace':
        return session === 401
          ? json(
              { code: 'visitor_required', message: 'Open the demo page first to get a workspace.' },
              401,
              'Unauthorized',
            )
          : json({ mode: 'local' });
      case '/contrast/api/v1/lots/next':
        return new Response(JSON.stringify(nextLotExample), {
          status: 200,
          statusText: 'OK',
          headers: {
            'Content-Type': 'application/json',
            ETag: '"pl-1-1.0.8a61bbe91be12b29"',
            'X-Correlation-Id': 'c-0748e11ee9f306fb8f709e2a',
            'Cache-Control': 'private, no-cache',
          },
        });
      case '/things/t-1':
        return new Response('plain words from the instance', {
          status: 200,
          statusText: 'OK',
          headers: { 'Content-Type': 'text/plain' },
        });
      default:
        return json({ code: 'not_found', message: 'No such route.' }, 404, 'Not Found');
    }
  });
}

beforeEach(() => {
  window.history.replaceState(null, '', '/contrast/api/v1/docs/');
});
afterEach(() => {
  window.history.replaceState(null, '', '/');
  document.title = '';
  localStorage.clear();
  vi.restoreAllMocks();
  document.documentElement.removeAttribute('data-mantine-color-scheme');
});

/** The system's colour scheme as the page sees it, switched by the test. */
function systemScheme(dark: boolean) {
  const listeners = new Set<() => void>();
  const media = {
    get matches() {
      return dark;
    },
    addEventListener: (_: string, listener: () => void) => listeners.add(listener),
    removeEventListener: (_: string, listener: () => void) => listeners.delete(listener),
  };
  vi.spyOn(window, 'matchMedia').mockImplementation(() => media as unknown as MediaQueryList);
  return (next: boolean) => {
    dark = next;
    for (const listener of listeners) listener();
  };
}
const schemeShown = () => document.documentElement.getAttribute('data-mantine-color-scheme');

/** The paths of every request the page has sent through this stand-in so far. */
const pathsAsked = (fetchImpl: ReturnType<typeof instance>) =>
  fetchImpl.mock.calls.map((c) => new URL(String(c[0])).pathname);

const ready = async () => screen.findByRole('heading', { level: 1, name: 'Contrast API' }, { timeout: 5000 });
const main = () => screen.getByRole('main');
const calls = () => screen.getByRole('navigation', { name: W.CALLS });

group('the API page on the API description', () => {
  it('lists every call once, with Send on every GET and on nothing else', async () => {
    render(<ApiDocsPage descriptionUrl="../openapi.json" fetchImpl={instance()} />);
    await ready();
    // The title is set once the description is shown, in an effect that may run after the heading is drawn.
    await waitFor(() => expect(document.title).toBe('Contrast API'));
    const links = within(calls()).getAllByRole('link');
    expect(links.map((l) => l.getAttribute('aria-label'))).toEqual(
      model.operations.map(
        (o) => `${o.method.toUpperCase()} ${o.path}${o.method === 'get' ? '' : ` (${W.NOT_SENT_SR})`}`,
      ),
    );
    const gets = model.operations.filter((o) => o.method === 'get').length;
    expect(within(calls()).getByText(W.COUNTS(model.operations.length, gets))).toBeInTheDocument();
    const user = userEvent.setup();
    for (const [i, op] of model.operations.entries()) {
      await user.click(within(calls()).getAllByRole('link')[i]);
      await waitFor(() => expect(links[i]).toHaveAttribute('aria-current', 'true'));
      expect(window.location.hash).toBe(`#${op.operationId}`);
      await waitFor(() => expect(screen.getByRole('heading', { level: 2, name: op.summary })).toHaveFocus());
      if (op.method === 'get') {
        expect(within(main()).getAllByRole('button', { name: W.SEND })).toHaveLength(1);
        expect(within(main()).queryByTestId('unsent')).toBeNull();
      } else {
        expect(within(main()).queryByRole('button', { name: W.SEND })).toBeNull();
        expect(within(main()).getByTestId('unsent')).toHaveTextContent(W.UNSENT_METHOD);
      }
    }
  }, 60_000);

  it("opens the call the address names with the fields its query gives, and the description's for the rest", async () => {
    window.history.replaceState(null, '', '/contrast/api/v1/docs/#getNextLot?part=PART002&quantity=3');
    render(<ApiDocsPage descriptionUrl="../openapi.json" fetchImpl={instance({ session: 200 })} />);
    await ready();
    expect(screen.getByLabelText('part (required)')).toHaveValue('PART002');
    expect(screen.getByLabelText('quantity')).toHaveValue('3');
    expect(screen.getByLabelText('shipDate')).toHaveValue('2026-12-11');
    expect(screen.getByTestId('address')).toHaveTextContent(
      '/contrast/api/v1/lots/next?part=PART002&quantity=3&shipDate=2026-12-11',
    );
    // Another call chosen from the list, then this one again: the description's values, as on any other opening.
    const user = userEvent.setup();
    const links = within(calls()).getAllByRole('link');
    const next = model.operations.findIndex((o) => o.operationId === 'getNextLot');
    await user.click(links[next === 0 ? 1 : 0]);
    await user.click(links[next]);
    await waitFor(() => expect(screen.getByLabelText('part (required)')).toHaveValue('PART004'));
    expect(window.location.hash).toBe('#getNextLot');
  });

  it('opens on the first call, filled in from the description, and one press shows the answer', async () => {
    const fetchImpl = instance({ session: 200 });
    render(<ApiDocsPage descriptionUrl="../openapi.json" fetchImpl={fetchImpl} />);
    await ready();
    expect(within(main()).getByText('Try this first')).toBeInTheDocument();
    expect(
      screen.getByRole('heading', { level: 2, name: 'Task 2: the in-stock lot that expires next.' }),
    ).toBeVisible();
    expect(screen.getByLabelText('part (required)')).toHaveValue('PART004');
    expect(screen.getByLabelText('quantity')).toHaveValue('1');
    expect(screen.getByLabelText('shipDate')).toHaveValue('2026-12-11');
    expect(screen.getByLabelText('scenario')).toHaveValue('');
    expect(screen.getByTestId('address')).toHaveTextContent(
      '/contrast/api/v1/lots/next?part=PART004&quantity=1&shipDate=2026-12-11',
    );
    // Before a press: the example, open under "Example answer", with no status, time or size, and no answer yet.
    const example = screen.getByTestId('example');
    expect(within(example).getByText(W.EXAMPLE_ANSWER)).toBeInTheDocument();
    expect(example).toHaveAttribute('open');
    expect(screen.getByTestId('status')).toHaveTextContent(/^$/);
    expect(screen.getByTestId('example-body')).toHaveTextContent('"partName": "Gingerbread Cookies (10 ct)"');
    expect(screen.queryByTestId('answer-body')).toBeNull();
    expect(screen.queryByText(W.ANSWER)).toBeNull();
    expect(document.body.textContent).not.toMatch(/otherwise none/);
    // The session's read answers mode local: the sign-in line says that this install asks for none, in the
    // description's own words, and the cookie and its note are not described.
    await waitFor(() =>
      expect(main().querySelector('.sign-in')).toHaveTextContent(/^No sign-in on this install\.$/),
    );
    expect(within(main()).queryByText(W.CURL_COOKIE('contrast_visitor'))).toBeNull();

    // The page reads the session on load by itself; the press is counted once that read has gone out, and the
    // request it sends is found by its address, never by its place among the requests.
    await waitFor(() => expect(pathsAsked(fetchImpl)).toContain('/contrast/api/v1/workspace'));
    const asked = fetchImpl.mock.calls.length;
    expect(pathsAsked(fetchImpl)).not.toContain('/contrast/api/v1/lots/next');
    await userEvent.setup().click(screen.getByRole('button', { name: W.SEND }));
    await waitFor(() =>
      expect(screen.getByTestId('status')).toHaveTextContent(
        /^200 OK · \d+ ms · [\d.]+ KB · application\/json$/,
      ),
    );
    expect(fetchImpl.mock.calls.length).toBe(asked + 1);
    expect(
      fetchImpl.mock.calls
        .map((c) => String(c[0]))
        .filter((address) => new URL(address).pathname === '/contrast/api/v1/lots/next'),
    ).toEqual([`${ORIGIN}/contrast/api/v1/lots/next?part=PART004&quantity=1&shipDate=2026-12-11`]);
    // The answer in a box of its own under its heading; the example folded under its own, never taken for it.
    expect(within(screen.getByTestId('answer')).getByTestId('answer-head')).toHaveTextContent(W.ANSWER);
    expect(screen.getByTestId('answer-body')).toHaveTextContent(
      '"lotId": "d205327a-20e4-4eb7-a7a7-1fb601614e7a"',
    );
    expect(screen.getByTestId('answer-body')).not.toBe(screen.getByTestId('example-body'));
    expect(screen.getByTestId('example')).not.toHaveAttribute('open');
    expect(within(screen.getByTestId('example')).getByText(W.EXAMPLE_ANSWER)).toBeInTheDocument();
    // Under the status line: the headers the description names for this answer, with their values, then all of them.
    const headers = screen.getByTestId('answer-headers');
    expect(within(headers).getByText('ETag: "pl-1-1.0.8a61bbe91be12b29"')).toBeInTheDocument();
    expect(within(headers).getByText('X-Correlation-Id: c-0748e11ee9f306fb8f709e2a')).toBeInTheDocument();
    expect(within(headers).getByText(W.ALL_HEADERS(4))).toBeInTheDocument();
  });

  it('sends on Enter in a field, with the value as typed', async () => {
    const fetchImpl = instance({ session: 200 });
    render(<ApiDocsPage descriptionUrl="../openapi.json" fetchImpl={fetchImpl} />);
    await ready();
    const user = userEvent.setup();
    await user.clear(screen.getByLabelText('quantity'));
    await user.type(screen.getByLabelText('quantity'), '100{Enter}');
    await waitFor(() =>
      expect(fetchImpl.mock.calls.map((c) => String(c[0]))).toContain(
        `${ORIGIN}/contrast/api/v1/lots/next?part=PART004&quantity=100&shipDate=2026-12-11`,
      ),
    );
  });

  it('says before any press that this browser has no session yet, with the link, when the session read answers 401', async () => {
    render(<ApiDocsPage descriptionUrl="../openapi.json" fetchImpl={instance({ session: 401 })} />);
    await ready();
    const note = await screen.findByTestId('session-note');
    expect(note).toHaveTextContent(
      `${W.SESSION_NONE} ${W.SESSION_OPEN('Contrast')} ${W.SESSION_OPEN_LINK('Contrast')}`,
    );
    // Where a sign-in is asked, the line names the cookie and says what it is, and the command says how to add it.
    expect(
      within(main()).getByText(
        /^Sign-in: the cookie contrast_visitor, which this browser sends when it holds it\.$/,
      ),
    ).toBeInTheDocument();
    expect(
      within(main()).getByText(/^Only on the public demo: the cookie names the visitor's own workspace/),
    ).toBeInTheDocument();
    expect(within(main()).getByText(W.CURL_COOKIE('contrast_visitor'))).toBeInTheDocument();
    expect(within(note).getByRole('link', { name: 'Open Contrast' })).toHaveAttribute(
      'href',
      `${ORIGIN}/contrast/`,
    );
    // A call that needs no session says nothing of it.
    await userEvent.setup().click(within(calls()).getByRole('link', { name: 'GET /health/live' }));
    expect(screen.queryByTestId('session-note')).toBeNull();
    expect(within(main()).getByText(W.SIGN_IN_NONE)).toBeInTheDocument();
  });

  it('says nothing of the session when the session read answers', async () => {
    const fetchImpl = instance({ session: 200 });
    render(<ApiDocsPage descriptionUrl="../openapi.json" fetchImpl={fetchImpl} />);
    await ready();
    await waitFor(() => expect(pathsAsked(fetchImpl)).toContain('/contrast/api/v1/workspace'));
    await act(() => new Promise((done) => setTimeout(done, 20)));
    expect(screen.queryByTestId('session-note')).toBeNull();
  });

  it('opens the call the address names, and offers the way back to the application', async () => {
    window.history.replaceState(null, '', '/contrast/api/v1/docs/#getLive');
    render(<ApiDocsPage descriptionUrl="../openapi.json" fetchImpl={instance()} />);
    await ready();
    expect(screen.getByRole('heading', { level: 2, name: 'Whether the API answers.' })).toBeInTheDocument();
    expect(screen.getByRole('link', { name: 'Back to Contrast' })).toHaveAttribute(
      'href',
      `${ORIGIN}/contrast/`,
    );
    expect(screen.getByRole('link', { name: 'openapi.json' })).toHaveAttribute(
      'href',
      `${ORIGIN}/contrast/api/v1/openapi.json`,
    );
  });

  it("makes the mark and the API's name one link to the application, named in words with no dash", async () => {
    render(<ApiDocsPage descriptionUrl="../openapi.json" fetchImpl={instance()} />);
    const title = await ready();
    const banner = screen.getByRole('banner');
    const home = title.closest('a')!;
    expect(home).toHaveAttribute('href', `${ORIGIN}/contrast/`);
    // One link holds both, so the keyboard stops there once.
    expect(home.querySelector('img')).toHaveAttribute('src', `${ORIGIN}/contrast/favicon.svg`);
    expect(banner.querySelectorAll('a.home')).toHaveLength(1);
    expect(banner.querySelector('img')!.closest('a')).toBe(home);
    expect(home).toHaveAccessibleName(/^Contrast API\s*, back to Contrast$/);
    expect(home.getAttribute('aria-label')).toBeNull();
    expect(screen.getByRole('link', { name: /^Contrast API\s*, back to Contrast$/ })).toBe(home);
    // Its name begins with the words it shows and holds no dash of any kind.
    expect(home.textContent).toMatch(/^Contrast API/);
    expect(home.textContent).not.toMatch(/[-\u2010-\u2015\u2212]/);
    // "Back to Contrast" is still there, to the same address, and the version is outside the link.
    expect(screen.getByRole('link', { name: 'Back to Contrast' })).toHaveAttribute(
      'href',
      `${ORIGIN}/contrast/`,
    );
    expect(home).not.toHaveTextContent(/version/);
    expect(banner).toHaveTextContent(/version \d/);
  });

  it('brings the call the address names into view inside the list of calls, which scrolls on its own', async () => {
    // A list box 300 px high with each call 40 px high, the twentieth call at 760 px from the box's top: the box is
    // scrolled to show it, and the page is not.
    const rect = (top: number, height: number) => ({
      top,
      bottom: top + height,
      height,
      left: 0,
      right: 300,
      width: 300,
      x: 0,
      y: top,
      toJSON: () => ({}),
    });
    vi.spyOn(HTMLElement.prototype, 'getBoundingClientRect').mockImplementation(function (this: HTMLElement) {
      if (this.tagName === 'NAV') return rect(100, 300) as DOMRect;
      const links = [...document.querySelectorAll('[data-testid="call-link"]')];
      const i = links.indexOf(this);
      return rect(i < 0 ? 0 : 100 + i * 40 - (this.closest('nav')?.scrollTop ?? 0), 40) as DOMRect;
    });
    vi.spyOn(HTMLElement.prototype, 'clientHeight', 'get').mockImplementation(function (this: HTMLElement) {
      return this.tagName === 'NAV' ? 300 : 0;
    });
    const scrolled = vi.spyOn(window, 'scrollTo').mockImplementation(() => {});
    const links = () => within(calls()).getAllByTestId('call-link');
    window.history.replaceState(null, '', '/contrast/api/v1/docs/#getPartNextLot');
    render(<ApiDocsPage descriptionUrl="../openapi.json" fetchImpl={instance()} />);
    await ready();
    const at = links().findIndex((l) => l.getAttribute('aria-current') === 'true');
    // Far enough down the list that the box would not show it without a scroll.
    expect(at).toBeGreaterThan(8);
    const top = at * 40;
    // The call's link lies inside the box's view once it has scrolled: the box scrolls after the list is drawn, so the
    // test waits for it.
    await waitFor(() => {
      expect(calls().scrollTop).toBeGreaterThan(0);
      expect(calls().scrollTop).toBeLessThanOrEqual(top);
      expect(calls().scrollTop + 300).toBeGreaterThanOrEqual(top + 40);
    });
    expect(scrolled).not.toHaveBeenCalled();
  });

  it('links in one line to the other page of the same API that its description names', async () => {
    render(<ApiDocsPage descriptionUrl="../openapi.json" fetchImpl={instance()} />);
    await ready();
    const also = model.key.also!;
    const link = screen.getByRole('link', { name: also.text });
    expect(link).toHaveAttribute('href', `${ORIGIN}/contrast/api/v1/discovered/docs/`);
    expect(link.closest('p')).toHaveClass('also');
  });

  it('says when the description cannot be read, and reads it again on Try again', async () => {
    let fail = true;
    const fetchImpl = vi.fn(async (input: RequestInfo | URL) =>
      fail ? json({ code: 'not_found' }, 404, 'Not Found') : instance()(input),
    );
    render(<ApiDocsPage descriptionUrl="../openapi.json" fetchImpl={fetchImpl} />);
    expect(await screen.findByRole('alert')).toHaveTextContent(
      'The description could not be read from /contrast/api/v1/openapi.json: the answer was 404 Not Found.',
    );
    fail = false;
    await userEvent.setup().click(screen.getByRole('button', { name: W.TRY_AGAIN }));
    await ready();
  });

  it('prints the subset of OpenAPI it reads at its foot', async () => {
    render(<ApiDocsPage descriptionUrl="../openapi.json" fetchImpl={instance()} />);
    await ready();
    const foot = screen.getByRole('contentinfo');
    expect(within(foot).getByRole('heading', { name: W.SUBSET_TITLE })).toBeInTheDocument();
    expect(
      within(foot)
        .getAllByRole('listitem')
        .map((li) => li.textContent),
    ).toEqual(W.SUBSET);
  });

  it('takes the colour scheme stored under the key its description names, and shows the mark it gives', async () => {
    const switchSystem = systemScheme(true);
    localStorage.setItem('mantine-color-scheme-value', 'light');
    render(<ApiDocsPage descriptionUrl="../openapi.json" fetchImpl={instance({ session: 200 })} />);
    await ready();
    await waitFor(() => expect(schemeShown()).toBe('light'));
    // A stored choice holds when the system's scheme changes; once it is gone, the system's is followed.
    switchSystem(false);
    switchSystem(true);
    expect(schemeShown()).toBe('light');
    localStorage.setItem('mantine-color-scheme-value', 'auto');
    switchSystem(true);
    expect(schemeShown()).toBe('dark');
    switchSystem(false);
    expect(schemeShown()).toBe('light');
    expect(screen.getByRole('banner').querySelector('img')).toHaveAttribute(
      'src',
      `${ORIGIN}/contrast/favicon.svg`,
    );
    await waitFor(() =>
      expect(document.head.querySelector('link[rel="icon"]')).toHaveAttribute(
        'href',
        `${ORIGIN}/contrast/favicon.svg`,
      ),
    );
  });

  it('gives every call as a curl command that follows its fields, with Copy', async () => {
    render(<ApiDocsPage descriptionUrl="../openapi.json" fetchImpl={instance({ session: 200 })} />);
    await ready();
    const user = userEvent.setup();
    const curl = () => screen.getByTestId('curl').textContent ?? '';
    expect(curl()).toBe(
      `curl "${ORIGIN}/contrast/api/v1/lots/next?part=PART004&quantity=1&shipDate=2026-12-11"`,
    );
    await user.clear(screen.getByLabelText('quantity'));
    await user.type(screen.getByLabelText('quantity'), '100');
    expect(curl()).toBe(
      `curl "${ORIGIN}/contrast/api/v1/lots/next?part=PART004&quantity=100&shipDate=2026-12-11"`,
    );
    await user.click(screen.getByTestId('copy'));
    await waitFor(() => expect(screen.getByTestId('copy')).toHaveTextContent(W.COPIED));
    expect(await navigator.clipboard.readText()).toBe(curl());
    // A changed command reads Copy again.
    await user.type(screen.getByLabelText('quantity'), '0');
    expect(screen.getByTestId('copy')).toHaveTextContent(W.COPY);

    // A call that changes something: its id filled in from the description, the two headers it needs, a new key
    // and the body the description gives as its example; what it changes and how to undo it stand before its fields.
    await user.click(
      within(calls()).getByRole('link', { name: /^POST \/shortages\/\{episodeId\}\/decide / }),
    );
    expect(screen.getByLabelText('episodeId (required)')).toHaveValue('se-1-PART001-1');
    expect(curl()).toMatch(
      new RegExp(
        `^curl -X POST "${ORIGIN}/contrast/api/v1/shortages/se-1-PART001-1/decide" -H "X-Contrast-Request: 1" ` +
          '-H "Idempotency-Key: [0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}" ' +
          '-H "Content-Type: application/json" ' +
          `-d '\\{"decisionIssueId":"di-1-PART001-1-r1","evidenceRevision":1,"optionId":"ask_dock","comment":"Asked the dock about a91f55ee\\."\\}'$`,
      ),
    );
    expect(within(main()).getByTestId('unsent')).toHaveTextContent(W.UNSENT_METHOD);
    expect(within(main()).getByTestId('curl-body-note')).toHaveTextContent(
      /^The values come from GET \/shortages\/\{episodeId\}/,
    );
    expect(within(main()).getByText(W.CURL_KEY('Idempotency-Key'))).toBeInTheDocument();
    const changes = within(main()).getByText('Changes:');
    const undo = within(main()).getByText('Undo:');
    expect(changes.closest('p')).toHaveTextContent(/^Changes: the choice is recorded on the decision/);
    expect(undo.closest('p')).toHaveTextContent(
      /^Undo: only POST \/workspace\/reset \(returns the workspace to the first start/,
    );
    const fields = screen.getByLabelText('episodeId (required)');
    expect(changes.compareDocumentPosition(fields) & Node.DOCUMENT_POSITION_FOLLOWING).toBeTruthy();
    // An id typed into the field is the id in the command; an empty one leaves its name in braces and says so.
    await user.clear(fields);
    expect(curl()).toContain(`"${ORIGIN}/contrast/api/v1/shortages/{episodeId}/decide"`);
    expect(within(main()).getByText(W.CURL_MISSING(['episodeId']))).toBeInTheDocument();
    await user.type(fields, 'se-2-PART001-1');
    expect(curl()).toContain(`"${ORIGIN}/contrast/api/v1/shortages/se-2-PART001-1/decide"`);
  });

  it('fills in the id of a read from the description and says where ids come from', async () => {
    window.history.replaceState(null, '', '/contrast/api/v1/docs/#getShortage');
    render(<ApiDocsPage descriptionUrl="../openapi.json" fetchImpl={instance({ session: 200 })} />);
    await ready();
    const field = screen.getByLabelText('episodeId (required)');
    expect(field).toHaveValue('se-1-PART001-1');
    expect(screen.getByRole('button', { name: W.SEND })).toBeEnabled();
    expect(document.getElementById(field.getAttribute('aria-describedby')!)).toHaveTextContent(
      "A shortage's id, from GET /shortages.",
    );
  });

  it('shows the fields of an answer as a table, each explained, with an object opened in place', async () => {
    render(<ApiDocsPage descriptionUrl="../openapi.json" fetchImpl={instance({ session: 200 })} />);
    await ready();
    const user = userEvent.setup();
    // The first call's 200 answer: its fields are open, in the order the description writes them.
    const table = within(main()).getAllByRole('table')[0];
    const rows = within(table).getAllByRole('row').slice(1);
    expect(rows.map((r) => r.querySelector('th code')?.textContent)).toEqual([
      'context',
      'partId',
      'partName',
      'quantity',
      'shipDate',
      'shipDateForPlanning',
      'shipDateRaised',
      'boundary',
      'shelfLifeDays',
      'shelfLifeLastDay',
      'result',
      'lot',
      'picks',
      'freeEligibleUnits',
      'shortfall',
      'candidates',
      'skipped',
      'otherReading',
    ]);
    for (const row of rows)
      expect(within(row).getAllByRole('cell')[1].textContent).toMatch(/[A-Za-z]{3}.*\./);
    const result = rows[10];
    expect(within(result).getAllByRole('cell')[0]).toHaveTextContent('text');
    expect(within(result).getByText(W.VALUES(['covered', 'not_enough', 'none_free']))).toBeInTheDocument();
    const lot = rows[11];
    expect(within(lot).getAllByRole('cell')[0]).toHaveTextContent('object (LotView) or null');
    expect(lot).toHaveTextContent('It is named even when result is not_enough');
    // The lot's own fields open under its row, with no further press on a reference.
    await user.click(within(lot).getByText(W.INSIDE(9)));
    const inner = within(lot).getByRole('table');
    expect(within(inner).getByText('freeQuantity')).toBeInTheDocument();
    expect(inner).toHaveTextContent('The units of the lot not reserved by a release');
    // The written schema stays, folded, under its own name.
    expect(within(main()).getAllByText(W.SHAPE).length).toBeGreaterThan(0);
  });

  it('gives one list of calls no heading when the description tags none of them', async () => {
    const untagged = JSON.parse(JSON.stringify(doc)) as Obj;
    delete untagged.tags;
    for (const item of Object.values(untagged.paths as Record<string, Record<string, unknown>>))
      for (const op of Object.values(item))
        if (typeof op === 'object' && op !== null) delete (op as Obj).tags;
    render(<ApiDocsPage descriptionUrl="../openapi.json" fetchImpl={instance({ description: untagged })} />);
    await ready();
    expect(within(calls()).getAllByRole('link')).toHaveLength(model.operations.length);
    expect(within(calls()).queryByText(W.NO_TAG)).toBeNull();
    expect(within(calls()).queryAllByRole('heading')).toHaveLength(0);
  });

  /** The stand-in for the instance, with the next lot's answer held until the test lets it go. */
  function heldInstance() {
    const inner = instance({ session: 200 });
    let release = () => {};
    const held = new Promise<void>((done) => (release = done));
    // As a browser does, the request ends at once when its signal is aborted.
    const fetchImpl = vi.fn(async (input: RequestInfo | URL, init?: RequestInit) => {
      if (new URL(String(input)).pathname === '/contrast/api/v1/lots/next')
        await Promise.race([
          held,
          new Promise((_, refuse) =>
            init?.signal?.addEventListener('abort', () => refuse(new DOMException('aborted', 'AbortError'))),
          ),
        ]);
      return inner(input);
    });
    return { fetchImpl, release };
  }

  it("sends the description's first call on arrival, when the address names it with its query, and shows this instance's answer above the example", async () => {
    window.history.replaceState(null, '', '/contrast/api/v1/docs/#getNextLot?part=PART002&quantity=3');
    const { fetchImpl, release } = heldInstance();
    render(<ApiDocsPage descriptionUrl="../openapi.json" fetchImpl={fetchImpl} />);
    await ready();
    // Until the answer comes, its place says it is being read, and the description's example is not shown at all.
    expect(await screen.findByText(W.READING_ANSWER)).toBeInTheDocument();
    expect(screen.queryByTestId('example')).toBeNull();
    const asked = fetchImpl.mock.calls
      .map((c) => new URL(String(c[0])))
      .filter((u) => u.pathname.endsWith('/lots/next'));
    expect(asked.map((u) => u.search)).toEqual(['?part=PART002&quantity=3&shipDate=2026-12-11']);
    expect(fetchImpl.mock.calls.every((c) => (c[1]?.method ?? 'GET') === 'GET')).toBe(true);
    act(() => release());
    // The answer, under "Answer from this instance", then the example folded under its own heading after it.
    const body = await screen.findByTestId('answer-body');
    expect(screen.getByTestId('answer-head')).toHaveTextContent(W.ANSWER);
    expect(screen.getByTestId('status')).toHaveTextContent(/^200 OK/);
    expect(screen.queryByText(W.READING_ANSWER)).toBeNull();
    const example = screen.getByTestId('example');
    expect(example).not.toHaveAttribute('open');
    expect(body.compareDocumentPosition(example) & Node.DOCUMENT_POSITION_FOLLOWING).toBeTruthy();
    expect(screen.getByRole('button', { name: W.SEND })).toBeEnabled();
  });

  it("sends nothing by itself for the description's first call opened without a query, nor for another read with one", async () => {
    for (const at of [
      '#getNextLot',
      '#getPartNextLot?partId=PART004&quantity=1',
      '#getPart?partId=PART002',
    ]) {
      window.history.replaceState(null, '', `/contrast/api/v1/docs/${at}`);
      const fetchImpl = instance({ session: 200 });
      const { unmount } = render(<ApiDocsPage descriptionUrl="../openapi.json" fetchImpl={fetchImpl} />);
      await ready();
      await waitFor(() => expect(pathsAsked(fetchImpl)).toContain('/contrast/api/v1/workspace'));
      // Before any press: the example, open, and no request but the description's and the session's.
      expect(screen.getByTestId('example'), at).toHaveAttribute('open');
      expect(screen.queryByText(W.READING_ANSWER), at).toBeNull();
      expect(pathsAsked(fetchImpl), at).toEqual([
        '/contrast/api/v1/openapi.json',
        '/contrast/api/v1/workspace',
      ]);
      unmount();
    }
  });

  it('stops the call sent on arrival on Stop, as it stops a press', async () => {
    window.history.replaceState(null, '', '/contrast/api/v1/docs/#getNextLot?part=PART004&quantity=1');
    const { fetchImpl } = heldInstance();
    const user = userEvent.setup();
    render(<ApiDocsPage descriptionUrl="../openapi.json" fetchImpl={fetchImpl} />);
    await ready();
    await user.click(await screen.findByRole('button', { name: W.STOP }));
    await waitFor(() => expect(screen.getByTestId('status')).toHaveTextContent(W.STOPPED));
    expect(screen.queryByText(W.READING_ANSWER)).toBeNull();
    expect(screen.getByTestId('example')).toBeInTheDocument();
  });

  it('has no axe violation on its first screen', async () => {
    render(<ApiDocsPage descriptionUrl="../openapi.json" fetchImpl={instance()} />);
    await ready();
    await screen.findByTestId('session-note');
    HTMLCanvasElement.prototype.getContext = (() => null) as typeof HTMLCanvasElement.prototype.getContext;
    const result = await axe.run(document.body, {
      rules: { 'color-contrast': { enabled: false } },
      resultTypes: ['violations'],
    });
    expect(
      result.violations.map((v) => `${v.id}: ${v.nodes.map((n) => n.target.join(' ')).join(' | ')}`),
    ).toEqual([]);
  });
});

group('the API page on a hostile description', () => {
  const at = '/x/docs/';
  beforeEach(() => window.history.replaceState(null, '', at));
  const page = () =>
    render(
      <ApiDocsPage
        descriptionUrl="../openapi.json"
        fetchImpl={vi.fn(async (input: RequestInfo | URL) => {
          const url = new URL(String(input));
          if (url.pathname === '/x/openapi.json') return json(hostile);
          if (url.pathname === '/nodes') return json([], 200);
          return instance()(input);
        })}
      />,
    );

  it('shows its words as text and follows no address of another kind', async () => {
    page();
    expect(await screen.findByRole('heading', { level: 1 })).toHaveTextContent(
      '<img src=x onerror=alert(1)>Hostile',
    );
    expect(document.querySelectorAll('img')).toHaveLength(0);
    expect(document.head.querySelector('link[rel="icon"]')).toBeNull();
    expect(screen.queryByRole('link', { name: /Back to/ })).toBeNull();
    expect(screen.queryByTestId('session-note')).toBeNull();
  });

  it('follows only the system colour scheme when the description names no key', async () => {
    const switchSystem = systemScheme(true);
    localStorage.setItem('mantine-color-scheme-value', 'light');
    page();
    await screen.findByRole('heading', { level: 1 });
    await waitFor(() => expect(schemeShown()).toBe('dark'));
    switchSystem(false);
    expect(schemeShown()).toBe('light');
  });

  it('says why each call it cannot send is not sent, and sends the others', async () => {
    page();
    await screen.findByRole('heading', { level: 1 });
    const user = userEvent.setup();
    const lines: Record<string, string> = {
      'DELETE /things/{thingId}': W.UNSENT_METHOD,
      'POST /nodes': W.UNSENT_METHOD,
      'GET /files': W.UNSENT_CONTENT('application/octet-stream'),
      'GET /search': W.UNSENT_PARAMETER('query', 'filter'),
      'GET /private': W.UNSENT_CREDENTIAL,
      'GET /remote': W.UNSENT_ORIGIN,
    };
    for (const link of within(calls()).getAllByRole('link')) {
      const name = (link.getAttribute('aria-label') ?? '').replace(` (${W.NOT_SENT_SR})`, '');
      await user.click(link);
      if (name in lines) {
        expect(within(main()).getByTestId('unsent')).toHaveTextContent(lines[name]);
        expect(within(main()).queryByRole('button', { name: W.SEND })).toBeNull();
      } else expect(within(main()).getAllByRole('button', { name: W.SEND })).toHaveLength(1);
    }
    expect(within(calls()).getAllByRole('link')).toHaveLength(8);
    expect(within(calls()).getByText(W.COUNTS(8, 2))).toBeInTheDocument();
  });

  it('merges the path parameter, sends to the root with no server, and shows an answer that is not JSON', async () => {
    page();
    await screen.findByRole('heading', { level: 1 });
    const user = userEvent.setup();
    await user.click(within(calls()).getByRole('link', { name: 'GET /things/{thingId}' }));
    expect(screen.getByLabelText('thingId (required)')).toHaveValue('t-1');
    expect(screen.getAllByLabelText('lang')).toHaveLength(1);
    expect(screen.getByTestId('example-body')).toHaveTextContent('plain words, not JSON');
    expect(
      within(main()).getByText(
        'Sign-in: HTTP bearer, or the cookie sid, which this browser sends when it holds it and the header X-Key, or the cookie sid, which this browser sends when it holds it.',
      ),
    ).toBeInTheDocument();
    await user.clear(screen.getByLabelText('thingId (required)'));
    expect(screen.getByRole('button', { name: W.SEND })).toBeDisabled();
    expect(screen.getByTestId('address')).toHaveTextContent(W.FILL_IN('thingId'));
    await user.type(screen.getByLabelText('thingId (required)'), 't-1');
    await user.click(screen.getByRole('button', { name: W.SEND }));
    await waitFor(() =>
      expect(screen.getByTestId('status')).toHaveTextContent(/^200 OK · \d+ ms · 29 B · text\/plain$/),
    );
    expect(screen.getByTestId('answer-body')).toHaveTextContent(/^plain words from the instance$/);
  });

  it("names the server's origin in a call's address only when it is not the page's own", async () => {
    page();
    await screen.findByRole('heading', { level: 1 });
    const user = userEvent.setup();
    await user.click(within(calls()).getByRole('link', { name: /^GET \/remote / }));
    expect(
      within(main()).getByText('https://elsewhere.example/api/remote', { selector: 'code' }),
    ).toBeVisible();
    await user.click(within(calls()).getByRole('link', { name: 'GET /things/{thingId}' }));
    expect(within(main()).getByText('/things/{thingId}', { selector: 'code' })).toBeVisible();
  });

  it('shows shapes as written, folded, with a cycle as a link that is not followed', async () => {
    page();
    await screen.findByRole('heading', { level: 1 });
    const user = userEvent.setup();
    await user.click(within(calls()).getByRole('link', { name: 'GET /nodes' }));
    await user.click(within(main()).getByText(W.SHAPE));
    const shape = within(main()).getByText(W.SHAPE).closest('details')!;
    expect(within(shape).getByText(/"\$ref": "#\/components\/schemas\/Node"/)).toBeInTheDocument();
    const nodeLabel = within(shape).getByText('#/components/schemas/Node');
    await user.click(nodeLabel);
    const node = nodeLabel.closest('details')!;
    expect(within(node).getByText(/"allOf": \[/)).toBeInTheDocument();
    expect(within(node).getByText(/"oneOf": \[/)).toBeInTheDocument();
    expect(within(node).getByText(/"anyOf": \[/)).toBeInTheDocument();
    // Inside Node, Node again is a link to the shape open above.
    const back = within(node).getByRole('link', { name: W.SHOWN_ABOVE });
    expect(back).toHaveAttribute('href', `#${node.id}`);
    expect(within(node).getByText(`: ${W.OUTSIDE_REFERENCE}.`, { exact: false })).toBeInTheDocument();
    await user.click(within(node).getByText('#/components/schemas/a~1b~0c'));
    expect(within(node).getByText(/"enum": \[/)).toBeInTheDocument();
  });
});

group('the API page sending on arrival', () => {
  it("sends on arrival only the call its description's key names first, a GET the page sends", () => {
    const op = (id: string) => model.operations.find((o) => o.id === id)!;
    const first = model.key.firstCall;
    expect(first).toBe('getNextLot');
    expect(sentOnArrival(op('getNextLot'), first, true)).toBe(true);
    expect(sentOnArrival(op('getNextLot'), first, false)).toBe(false);
    expect(sentOnArrival(op('getNextLot'), undefined, true)).toBe(false);
    expect(sentOnArrival(op('getPartNextLot'), first, true)).toBe(false);
    const post = model.operations.find((o) => o.method !== 'get')!;
    expect(sentOnArrival(post, post.id, true)).toBe(false);
  });
});
