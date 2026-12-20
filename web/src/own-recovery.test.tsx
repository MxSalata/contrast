// The page's own actions and its visit after an answer that is not the application's: an approval answered by a
// gateway's 5xx with no JSON is settled by reading again; an approval whose answer was lost settles on its own
// correlation id, never on a release another tab approved meanwhile; a 401 visitor_required ends the visit and the page
// starts a fresh one by itself, or, right after the page's own new visit, says the browser did not keep the cookie.
import { render, screen, waitFor, within } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { afterEach, describe, expect, it, vi } from 'vitest';
import { App } from '@/App';
import { approveRelease, newAction, previewRelease } from '@/api/client';
import { createQueryClient } from '@/api/hooks';
import { mockApi } from '@/devmock/testing';

afterEach(() => {
  vi.unstubAllGlobals();
  window.location.hash = '';
  localStorage.clear();
});

const WAIT = 20_000;

type Pick = (path: string, method: string, pass: () => Promise<Response>) => Promise<Response> | null;

/**
 * The whole page on the development data, with `pick` asked first for every request: a response it gives is the
 * answer (`pass` sends the request on to the development data), and null passes it on. Returns the requests sent.
 */
function pageWith(pick: Pick) {
  mockApi();
  const inner = globalThis.fetch;
  const sent: { path: string; method: string }[] = [];
  vi.stubGlobal('fetch', (input: RequestInfo | URL, init?: RequestInit) => {
    const url = new URL(
      typeof input === 'string' || input instanceof URL ? String(input) : input.url,
      'http://localhost',
    );
    const path = url.pathname.replace('/contrast/api/v1', '');
    const method = (init?.method ?? 'GET').toUpperCase();
    sent.push({ path, method });
    return pick(path, method, () => inner(input, init)) ?? inner(input, init);
  });
  window.scrollTo = () => {};
  window.location.hash = '#/';
  render(<App client={createQueryClient()} />);
  return sent;
}

const region = (name: string) => screen.getByRole('region', { name });
const dueNow = () => screen.getByTestId('board-due-now');
const approvals = (sent: { path: string; method: string }[]) =>
  sent.filter((r) => r.path === '/releases' && r.method === 'POST');

async function approveToday(user: ReturnType<typeof userEvent.setup>) {
  await waitFor(
    () => expect(dueNow()).toHaveTextContent('Due now: 94 of 97 orders ready to pack, 3 short.'),
    { timeout: WAIT },
  );
  await user.click(within(region('Release')).getByRole('button', { name: /^Review today's release/ }));
  const review = await screen.findByRole('dialog', { name: 'Release review' }, { timeout: WAIT });
  await user.click(within(review).getByRole('button', { name: /^Release these [\d,]+ orders$/ }));
}

describe("the reader's own action answered by a gateway's 5xx with no JSON", () => {
  it('takes the lost-answer path and settles by reading again: the orders are released, with no second press', async () => {
    const user = userEvent.setup();
    let gateway = false;
    const sent = pageWith((path, method, pass) =>
      gateway && path === '/releases' && method === 'POST'
        ? // The application commits the approval; the tunnel's link drops and its own page comes back instead.
          pass().then(
            () =>
              new Response('<html><body>Bad gateway</body></html>', {
                status: 502,
                headers: { 'Content-Type': 'text/html' },
              }),
          )
        : null,
    );
    gateway = true;
    await approveToday(user);
    await screen.findByText('No answer came, but the orders are released.', {}, { timeout: WAIT });
    await waitFor(() => expect(dueNow()).toHaveTextContent(/94 of 97 orders released/), { timeout: WAIT });
    expect(approvals(sent)).toHaveLength(1);
  }, 60_000);
});

describe('an approval whose answer was lost', () => {
  it("settles on its own correlation id: another tab's release made meanwhile does not say this one's orders are released", async () => {
    const user = userEvent.setup();
    let drop = false;
    let otherTab = false;
    const sent = pageWith((path, method) => {
      if (!drop || otherTab || path !== '/releases' || method !== 'POST') return null;
      drop = false;
      // This press never reaches the application; meanwhile another tab of the same visit approves a release.
      return (async () => {
        otherTab = true;
        try {
          const preview = await previewRelease({ selection: 'due_now' });
          await approveRelease(preview.previewToken, newAction());
        } finally {
          otherTab = false;
        }
        throw new TypeError('The connection dropped.');
      })();
    });
    drop = true;
    await approveToday(user);
    await screen.findByText(
      "No answer came and nothing was reserved: Review today's release offers it again.",
      {},
      { timeout: WAIT },
    );
    expect(screen.queryByText('No answer came, but the orders are released.')).toBeNull();
    // The press itself went out once; the other tab's approval is the second request.
    expect(approvals(sent)).toHaveLength(2);
  }, 60_000);
});

describe('a refusal 401 visitor_required', () => {
  const visitorRequired = () =>
    new Response(
      JSON.stringify({ code: 'visitor_required', message: 'Open the demo page first to get a workspace.' }),
      { status: 401, headers: { 'Content-Type': 'application/json' } },
    );

  it('starts a fresh visit by itself once the page has read it, and brings the board back with one quiet line', async () => {
    const user = userEvent.setup();
    let gone = false;
    const sent = pageWith((path, method, pass) => {
      // The fresh start is answered with a new visit, whose cookie names a visitor again.
      if (path === '/workspace' && method === 'POST' && gone) {
        gone = false;
        return pass().then(async (r) => {
          const body = (await r.json()) as Record<string, unknown>;
          return new Response(JSON.stringify({ ...body, created: true }), {
            status: 201,
            headers: r.headers,
          });
        });
      }
      return gone && method === 'GET' ? Promise.resolve(visitorRequired()) : null;
    });
    expect(await screen.findByTestId('board-summary', {}, { timeout: WAIT })).toBeInTheDocument();
    // The demo was restarted: the next read names no visitor.
    gone = true;
    await user.click(within(region('Orders')).getByRole('tab', { name: /^Released\b/ }));
    expect(await screen.findByTestId('fresh-workspace', {}, { timeout: WAIT })).toHaveTextContent(
      'Your earlier demo workspace was no longer here, so this is a fresh one. Nothing from before is kept.',
    );
    expect(await screen.findByTestId('board-summary', {}, { timeout: WAIT })).toBeInTheDocument();
    expect(screen.queryByTestId('workspace-expired')).toBeNull();
    // One start at the load and one fresh start, made by the page itself.
    expect(sent.filter((r) => r.path === '/workspace' && r.method === 'POST')).toHaveLength(2);
  }, 60_000);

  it("right after the page's own new visit, says the browser did not keep the cookie, with no Start again", async () => {
    const sent = pageWith((path, method, pass) => {
      // The start makes a new visit; the browser keeps no cookie, so every read after it names no visitor.
      if (path === '/workspace' && method === 'POST')
        return pass().then(async (r) => {
          const body = (await r.json()) as Record<string, unknown>;
          return new Response(JSON.stringify({ ...body, created: true }), {
            status: r.status,
            headers: r.headers,
          });
        });
      return method === 'GET' ? Promise.resolve(visitorRequired()) : null;
    });
    const notice = await screen.findByTestId('workspace-expired', {}, { timeout: WAIT });
    expect(notice).toHaveTextContent(
      "This browser did not keep the demo's cookie, so your demo workspace cannot be found. Allow cookies for this site, then reload the page.",
    );
    expect(within(notice).queryByRole('button', { name: 'Start again' })).toBeNull();
    expect(screen.queryByRole('button', { name: 'Start again' })).toBeNull();
    // Nothing makes another visit by itself.
    expect(sent.filter((r) => r.path === '/workspace' && r.method === 'POST')).toHaveLength(1);
  }, 60_000);
});
