import { act, render, screen, waitFor, within } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { afterEach, describe, expect, it, vi } from 'vitest';
import { listReleases } from '@/api/client';
import { App } from '@/App';
import { createQueryClient, keys } from '@/api/hooks';
import type { MockOptions } from '@/devmock/api';
import { gate, mockApi } from '@/devmock/testing';
import { axeViolations } from '@/test/a11y';

afterEach(() => {
  vi.unstubAllGlobals();
  window.location.hash = '';
  localStorage.clear();
});

/** The whole page on the development mock, with the query client the test can ask to read again. */
function renderPage(options: MockOptions = {}) {
  const mock = mockApi(options);
  const client = createQueryClient();
  document.documentElement.lang = 'en-GB';
  document.title = 'Contrast';
  window.scrollTo = () => {};
  window.location.hash = '#/';
  render(<App client={client} />);
  return { ...mock, client };
}

/** Approves today's release on the page, as a person does: the review, then its Release button. */
async function approveToday(user: ReturnType<typeof userEvent.setup>) {
  const region = await screen.findByRole('region', { name: 'Release' }, { timeout: 20_000 });
  await user.click(
    await within(region).findByRole(
      'button',
      { name: /^Review today's release \(\d+ orders\)$/ },
      { timeout: 20_000 },
    ),
  );
  const review = await screen.findByTestId('release-preview');
  await user.click(within(review).getByRole('button', { name: /^Release these [\d,]+ orders$/ }));
  await within(region).findByTestId('todays-release-approved');
  const [release] = (await listReleases()).items;
  return release;
}

/** The whole page with the release of every ready order due now approved, on the Released tab. */
async function releasedTab(options: MockOptions = {}) {
  const page = renderPage(options);
  const user = userEvent.setup();
  const release = await approveToday(user);
  await user.click(
    await within(screen.getByRole('region', { name: 'Orders' })).findByRole('tab', { name: /^Released/ }),
  );
  const banner = await screen.findByTestId('released-banner');
  await within(banner).findByTestId(`released-line-${release.releaseId}`, {}, { timeout: 20_000 });
  return { ...page, user, banner, release };
}

describe("the Released banner's controls", () => {
  it("opens the release's packing list at its own address", async () => {
    const { banner, release, user } = await releasedTab();
    const link = within(banner).getByRole('link', { name: 'Packing list' });
    expect(link).toHaveAttribute('href', `#/releases/${release.releaseId}/packing`);
    expect(link).toHaveAttribute('data-testid', `released-packing-list-${release.releaseId}`);
    // The banner is checked while it is on the page: the press below draws the packing list in place of the board,
    // and the banner leaves the document as soon as the router has followed the new address.
    expect(await axeViolations(banner)).toEqual([]);
    await user.click(link);
    await waitFor(() => expect(window.location.hash).toBe(`#/releases/${release.releaseId}/packing`));
    // The packing list draws its frame while the release is read, then the full list in its place: each look finds
    // it afresh, so neither drawing is kept past the moment it is replaced.
    await waitFor(() => expect(screen.getByTestId('packing-list')).toBeInTheDocument(), { timeout: 20_000 });
    expect(banner).not.toBeInTheDocument();
  }, 60_000);

  it('cancels the release from the banner, after the dialog, and the board counts it no more', async () => {
    const { banner, release, user, calls } = await releasedTab();
    const opener = within(banner).getByRole('button', { name: 'Cancel release' });
    expect(opener).toHaveAttribute('data-testid', `released-cancel-${release.releaseId}`);
    // Packing list keeps the line's one bordered button; the step back is a quiet text button, as on the packing list.
    expect(within(banner).getByRole('link', { name: 'Packing list' })).toHaveAttribute(
      'data-variant',
      'default',
    );
    expect(opener).toHaveAttribute('data-variant', 'subtle');
    await user.click(opener);
    const dialog = await screen.findByRole('dialog', { name: 'Cancel this release' });
    await user.click(within(dialog).getByRole('button', { name: 'Cancel release' }));
    await waitFor(() => expect(screen.queryByRole('dialog', { name: 'Cancel this release' })).toBeNull(), {
      timeout: 20_000,
    });
    expect(
      await within(screen.getByTestId('released-banner')).findByText(
        'No release yet. To release only some orders, tick them first.',
        {},
        { timeout: 20_000 },
      ),
    ).toBeInTheDocument();
    expect(calls.filter((r) => r.method === 'POST' && r.url.endsWith('/cancel'))).toHaveLength(1);
  }, 60_000);

  it('offers no cancel once packing has started, and keeps the packing list', async () => {
    const { api, banner, client, release } = await releasedTab();
    api.setPacking(release.releaseId, 'started', '82');
    await act(() => client.invalidateQueries());
    await waitFor(() =>
      expect(within(banner).getByTestId(`released-line-${release.releaseId}`)).toHaveTextContent(
        /Packing started \d\d:\d\d [A-Z]{3,4}\./,
      ),
    );
    expect(within(banner).getByRole('link', { name: 'Packing list' })).toBeInTheDocument();
    expect(within(banner).queryByRole('button', { name: 'Cancel release' })).toBeNull();
  }, 60_000);
});

/** Long enough for a busy machine; a quiet one answers well before. */
const WAIT = 20_000;

describe('the Released tab after an approval', () => {
  it('opens by itself, with the banner and its "Packing list", and the selected order kept', async () => {
    const page = renderPage();
    const user = userEvent.setup();
    const orders = await screen.findByRole('region', { name: 'Orders' }, { timeout: WAIT });
    const start = page.api.reference.demonstration.orderId;
    // The first visit marks the start order on the board, at the board's own address.
    await waitFor(() => expect(localStorage.getItem('contrast.board.selectedOrder')).toBe(start), {
      timeout: WAIT,
    });
    expect(window.location.hash).toBe('#/');
    await user.click(await screen.findByRole('link', { name: 'Lakeview Supermarket' }));
    await screen.findByTestId('evidence-panel', {}, { timeout: WAIT });
    const release = await approveToday(user);
    await waitFor(() =>
      expect(within(orders).getByRole('tab', { name: /^Released/ })).toHaveAttribute('aria-selected', 'true'),
    );
    const banner = await within(orders).findByTestId('released-banner');
    expect(
      await within(banner).findByTestId(`released-packing-list-${release.releaseId}`, {}, { timeout: WAIT }),
    ).toBeVisible();
    expect(window.location.hash).toBe(`#/orders/${start}`);
    expect(screen.getByTestId('evidence-panel')).toBeInTheDocument();
    expect(screen.queryByTestId('evidence-none')).toBeNull();
  }, 90_000);
});

describe('one packing state on every view of a release', () => {
  it('reads the banner and the rows again when the packing list finds the task open', async () => {
    const { api, banner, release, user } = await releasedTab();
    const line = () =>
      within(screen.getByTestId('released-banner')).getByTestId(`released-line-${release.releaseId}`);
    expect(within(banner).getByTestId(`released-line-${release.releaseId}`)).toHaveTextContent(
      'Creating the packing task in Supply Chain Orchestrator.',
    );
    // The product makes the task; the packing list is the first view to read it.
    api.setPacking(release.releaseId, 'open', '82');
    await user.click(within(banner).getByRole('link', { name: 'Packing list' }));
    expect(await screen.findByTestId('packing-state', {}, { timeout: WAIT })).toHaveTextContent(
      'Released; packing task open (task 82)',
    );
    await user.click(screen.getByRole('link', { name: 'Back to the board' }));
    const orders = await screen.findByRole('region', { name: 'Orders' }, { timeout: WAIT });
    await user.click(await within(orders).findByRole('tab', { name: /^Released/ }, { timeout: WAIT }));
    await waitFor(
      () =>
        expect(line()).toHaveTextContent(
          "Packing task 82 is open in Supply Chain Orchestrator's worklist, for ContrastPacking.",
        ),
      { timeout: WAIT },
    );
    const row = await within(orders).findByTestId('order-row-1', {}, { timeout: WAIT });
    await waitFor(() => expect(row).toHaveTextContent('Released; packing task open (task 82)'), {
      timeout: WAIT,
    });
    expect(screen.getByTestId('released-banner')).not.toHaveTextContent('Creating');
  }, 90_000);

  it('holds the banner, a Released row and the packing list to one state after the task opens, with no wait on the way back', async () => {
    const { api, banner, client, release, user } = await releasedTab();
    const orders = screen.getByRole('region', { name: 'Orders' });
    expect(within(banner).getByTestId(`released-line-${release.releaseId}`)).toHaveTextContent(
      'Creating the packing task in Supply Chain Orchestrator.',
    );
    // The row says no packing state of its own: its next step is the release's packing list.
    await waitFor(
      () =>
        expect(
          within(within(orders).getByTestId('order-row-1')).getByRole('link', { name: 'Packing list' }),
        ).toHaveAttribute('href', `#/releases/${release.releaseId}/packing`),
      { timeout: WAIT },
    );
    expect(within(orders).getByTestId('order-row-1')).not.toHaveTextContent('packing task pending');
    await user.click(within(banner).getByRole('link', { name: 'Packing list' }));
    const state = await screen.findByTestId('packing-state', {}, { timeout: WAIT });
    expect(state).toHaveTextContent('Released; packing task pending');
    // The product makes the task. The list's own five-second beat reads it, and the list of releases with it.
    api.setPacking(release.releaseId, 'open', '82');
    await waitFor(() => expect(state).toHaveTextContent('Released; packing task open (task 82)'), {
      timeout: WAIT,
    });
    const listed = client.getQueryData<{ items: { releaseId: string; packingTask: { state: string } }[] }>(
      keys.releases,
    );
    expect(listed?.items.find((r) => r.releaseId === release.releaseId)?.packingTask.state).toBe('open');
    await user.click(screen.getByRole('link', { name: 'Back to the board' }));
    const back = await screen.findByRole('region', { name: 'Orders' }, { timeout: WAIT });
    await user.click(await within(back).findByRole('tab', { name: /^Released/ }, { timeout: WAIT }));
    // The first drawing already agrees with the packing list: nothing is read again first.
    const line = await within(screen.getByTestId('released-banner')).findByTestId(
      `released-line-${release.releaseId}`,
      {},
      { timeout: WAIT },
    );
    expect(line).toHaveTextContent(
      "Packing task 82 is open in Supply Chain Orchestrator's worklist, for ContrastPacking.",
    );
    const row = await within(back).findByTestId('order-row-1', {}, { timeout: WAIT });
    expect(row).toHaveTextContent('Released; packing task open (task 82)');
  }, 90_000);

  it('says a packing task the product did not accept was not sent, on the packing list, the banner and the rows', async () => {
    const { api, banner, release, user } = await releasedTab();
    const notSent = 'Packing task not sent: Supply Chain Orchestrator did not accept it.';
    api.setPacking(release.releaseId, 'failed', null);
    await user.click(within(banner).getByRole('link', { name: 'Packing list' }));
    const state = await screen.findByTestId('packing-state', {}, { timeout: WAIT });
    await waitFor(() => expect(state).toHaveTextContent(notSent), { timeout: WAIT });
    expect(state).not.toHaveTextContent('pending');
    // The release can still be cancelled: nothing was sent to the product.
    expect(screen.getByTestId('packing-cancel')).toBeInTheDocument();
    await user.click(screen.getByRole('link', { name: 'Back to the board' }));
    const orders = await screen.findByRole('region', { name: 'Orders' }, { timeout: WAIT });
    await user.click(await within(orders).findByRole('tab', { name: /^Released/ }, { timeout: WAIT }));
    const line = await within(screen.getByTestId('released-banner')).findByTestId(
      `released-line-${release.releaseId}`,
      {},
      { timeout: WAIT },
    );
    await waitFor(() => expect(line).toHaveTextContent(notSent), { timeout: WAIT });
    expect(line).not.toHaveTextContent('Creating');
    const row = await within(orders).findByTestId('order-row-1', {}, { timeout: WAIT });
    await waitFor(() => expect(row).toHaveTextContent(notSent), { timeout: WAIT });
    expect(row).not.toHaveTextContent('pending');
  }, 90_000);

  it('says the task is open on the banner and the rows once it is made, with nothing pressed', async () => {
    const { banner, release } = await releasedTab({ handoffMs: 200 });
    const line = within(banner).getByTestId(`released-line-${release.releaseId}`);
    await waitFor(
      () =>
        expect(line).toHaveTextContent(
          /Packing task \d+ is open in Supply Chain Orchestrator's worklist, for ContrastPacking\./,
        ),
      { timeout: WAIT },
    );
    // No address of the worklist is given here, so the worklist's words are not a link; the task's own words open it
    // in Contrast's workflow view.
    expect(within(line).queryByRole('link', { name: /worklist/ })).toBeNull();
    expect(
      within(line)
        .getAllByRole('link')
        .map((a) => a.getAttribute('href')),
    ).toEqual([expect.stringMatching(/^#\/tasks\/\d+$/)]);
    const row = within(screen.getByRole('region', { name: 'Orders' })).getByTestId('order-row-1');
    await waitFor(() => expect(row).toHaveTextContent(/Released; packing task open \(task \d+\)/), {
      timeout: WAIT,
    });
  }, 90_000);

  it('names the role that holds the task where the answer gives it, and keeps the sentence without it otherwise', async () => {
    const { banner, release } = await releasedTab({ handoffMs: 200, packingTaskRole: null });
    const line = within(banner).getByTestId(`released-line-${release.releaseId}`);
    await waitFor(
      () =>
        expect(line).toHaveTextContent(/Packing task \d+ is open in Supply Chain Orchestrator's worklist\.$/),
      { timeout: WAIT },
    );
    expect(line).not.toHaveTextContent(/, for /);
  }, 90_000);

  it('says once, on the banner, that the task is being created while the product has not given its id, and the rows offer the packing list', async () => {
    const { banner, release } = await releasedTab({ handoffMs: 200, packingTaskIdMs: 600_000 });
    const line = within(banner).getByTestId(`released-line-${release.releaseId}`);
    const row = within(screen.getByRole('region', { name: 'Orders' })).getByTestId('order-row-1');
    // The task opens without its id: the board reads the row again; the banner still says it is being created, and
    // the row, without a number to give, offers the packing list alone.
    const taskState = async () =>
      (await listReleases()).items.find((r) => r.releaseId === release.releaseId)?.packingTask.state;
    await waitFor(async () => expect(await taskState()).toBe('open'), { timeout: WAIT });
    await waitFor(() => expect(within(row).getByRole('link', { name: 'Packing list' })).toBeVisible(), {
      timeout: WAIT,
    });
    expect(row).not.toHaveTextContent(/Creating the packing task|packing task pending|Task \d/);
    expect(line).toHaveTextContent('Creating the packing task in Supply Chain Orchestrator.');
    expect(screen.getByTestId('released-banner')).not.toHaveTextContent(/kept by Contrast|Packing task open/);
  }, 90_000);

  it("links Supply Chain Orchestrator's worklist from the banner where the workspace gives its address", async () => {
    const worklist = 'https://product.example/csp/sc/worklist';
    const { banner, release } = await releasedTab({ handoffMs: 200, worklist });
    const line = within(banner).getByTestId(`released-line-${release.releaseId}`);
    const link = await within(line).findByRole(
      'link',
      { name: "Supply Chain Orchestrator's worklist (opens a new tab)" },
      { timeout: WAIT },
    );
    expect(link).toHaveAttribute('href', worklist);
    expect(link).toHaveAttribute('target', '_blank');
    expect(link).toHaveAccessibleName("Supply Chain Orchestrator's worklist (opens a new tab)");
    expect(line).toHaveTextContent(/Packing task \d+ is open in Supply Chain Orchestrator's worklist/);
    // Before the press, the line under it names the account the product's sign-in page asks for.
    const signIn = within(line).getByTestId('released-worklist-sign-in');
    expect(signIn).toHaveTextContent(
      "Opens the product's sign-in page: sign in as SuperUser with your installation's administrator password (the install guide says where it is).",
    );
    expect(link).toHaveAccessibleDescription(signIn.textContent!);
  }, 90_000);
});

describe('"Send again" beside a packing task that was not sent', () => {
  const notSent = 'Packing task not sent: Supply Chain Orchestrator did not accept it.';
  const sends = (calls: Request[]) =>
    calls.filter((r) => r.method === 'POST' && new URL(r.url).pathname.endsWith('/packing/send'));

  /** Holds each answer of the send route until the test opens the gate. */
  function holdSends() {
    const held = gate();
    const inner = globalThis.fetch;
    vi.stubGlobal('fetch', async (input: RequestInfo | URL, init?: RequestInit) => {
      const answer = inner(input, init);
      const url = typeof input === 'string' || input instanceof URL ? String(input) : input.url;
      if (url.endsWith('/packing/send')) await held.closed;
      return answer;
    });
    return held;
  }

  it('sends once on the banner however often it is pressed, waits on the answer, then reads the task again', async () => {
    const { banner, release, user, calls } = await releasedTab({ packingFailures: 1, handoffMs: 200 });
    const line = within(banner).getByTestId(`released-line-${release.releaseId}`);
    await waitFor(() => expect(line).toHaveTextContent(notSent), { timeout: WAIT });
    const held = holdSends();
    const button = within(line).getByRole('button', { name: 'Send again' });
    await user.dblClick(button);
    await user.click(button);
    expect(sends(calls)).toHaveLength(1);
    expect(sends(calls)[0].headers.get('Idempotency-Key')).toBeTruthy();
    await waitFor(() => expect(button).toBeDisabled());
    held.open();
    await waitFor(
      () =>
        expect(line).toHaveTextContent(
          /Packing task \d+ is open in Supply Chain Orchestrator's worklist, for ContrastPacking\./,
        ),
      { timeout: WAIT },
    );
    expect(within(line).queryByRole('button', { name: 'Send again' })).toBeNull();
    expect(sends(calls)).toHaveLength(1);
    expect(await axeViolations(banner)).toEqual([]);
  }, 90_000);

  it("shows the refusal in the product's words beside the button, and the sentence stays", async () => {
    const { api, banner, release, user } = await releasedTab({ packingFailures: 1, handoffMs: 200 });
    const line = within(banner).getByTestId(`released-line-${release.releaseId}`);
    await waitFor(() => expect(line).toHaveTextContent(notSent), { timeout: WAIT });
    api.stopProduction(true);
    await user.click(within(line).getByRole('button', { name: 'Send again' }));
    const refusal = await within(line).findByRole('alert', {}, { timeout: WAIT });
    expect(refusal).toHaveTextContent('The production is stopped; try again once it runs.');
    expect(line).toHaveTextContent(notSent);
    expect(within(line).getByRole('button', { name: 'Send again' })).toBeEnabled();
  }, 90_000);

  it('says on a Released row that the task was not sent, with no button there: it is sent from the banner', async () => {
    const { banner, user, calls } = await releasedTab({ packingFailures: 1, handoffMs: 200 });
    const row = within(screen.getByRole('region', { name: 'Orders' })).getByTestId('order-row-1');
    await waitFor(() => expect(row).toHaveTextContent(notSent), { timeout: WAIT });
    expect(within(row).queryByRole('button', { name: 'Send again' })).toBeNull();
    expect(
      within(screen.getByRole('region', { name: 'Orders' })).getAllByRole('button', { name: 'Send again' }),
    ).toHaveLength(1);
    await user.click(within(banner).getByRole('button', { name: 'Send again' }));
    await waitFor(() => expect(row).toHaveTextContent(/Released; packing task open \(task \d+\)/), {
      timeout: WAIT,
    });
    expect(sends(calls)).toHaveLength(1);
  }, 90_000);

  it('sends again from the packing list, which then offers the start', async () => {
    const { banner, user, calls } = await releasedTab({ packingFailures: 1, handoffMs: 200 });
    await user.click(within(banner).getByRole('link', { name: 'Packing list' }));
    const state = await screen.findByTestId('packing-state', {}, { timeout: WAIT });
    await waitFor(() => expect(state).toHaveTextContent(notSent), { timeout: WAIT });
    await user.click(screen.getByRole('button', { name: 'Send again' }));
    expect(
      await screen.findByRole('button', { name: 'Mark packing started' }, { timeout: WAIT }),
    ).toBeEnabled();
    expect(state).not.toHaveTextContent(notSent);
    expect(sends(calls)).toHaveLength(1);
  }, 90_000);
});
