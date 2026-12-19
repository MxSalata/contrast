import { QueryClientProvider } from '@tanstack/react-query';
import { act, renderHook, screen, waitFor, within } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { afterEach, describe, expect, it, vi } from 'vitest';
import { createQueryClient, keys } from '@/api/hooks';
import type { Ready } from '@/api/types';
import type { MockOptions } from '@/devmock/api';
import { receiptReference } from '@/devmock/receipts';
import { mockApi } from '@/devmock/testing';
import { setRecordedReceipt } from '@/panels/shortage/receiptStore';
import * as R from '@/panels/shortage/receiptWords';
import { ShortagePanel } from '@/panels/shortage/ShortagePanel';
import { renderPage } from '@/test/app';
import { renderUi } from '@/test/render';
import { closeProductHeld, openProductHeld, productHeldOpened, useProductHeldOpen } from './opener';
import * as P from './words';

afterEach(() => {
  act(() => closeProductHeld());
  vi.unstubAllGlobals();
  window.localStorage.clear();
  window.location.hash = '';
});

const heldGroups = (calls: Request[]) =>
  calls.filter((r) => new URL(r.url).pathname.includes('/product-held/')).map((r) => new URL(r.url).pathname);

describe('the opener of "In Supply Chain Orchestrator now"', () => {
  it('opens the window for the one control that asked, at its group, and closes it', () => {
    const a = renderHook(() => useProductHeldOpen('a'));
    const b = renderHook(() => useProductHeldOpen('b'));
    expect(a.result.current).toEqual({ opened: false, group: null });
    act(() => openProductHeld('lots', 'a'));
    expect(a.result.current).toEqual({ opened: true, group: 'lots' });
    expect(b.result.current).toEqual({ opened: false, group: null });
    // Another control's press moves the one open window to it.
    act(() => openProductHeld(null, 'b'));
    expect(a.result.current.opened).toBe(false);
    expect(b.result.current).toEqual({ opened: true, group: null });
    act(() => closeProductHeld());
    expect(productHeldOpened()).toBeNull();
    expect(b.result.current.opened).toBe(false);
  });
});

describe('the link after a decision', () => {
  it("opens the window at the issues with the focus on their heading, where the product holds the decision's issue", async () => {
    const user = userEvent.setup();
    const { calls } = renderPage('#/shortages/se-1-PART001-1', { startState: 'decided' });
    const row = await screen.findByTestId('after-row', {}, { timeout: 20_000 });
    const link = within(row).getByTestId('decided-see-issue');
    expect(link).toHaveTextContent(P.SEE_ISSUE);
    expect(row.lastElementChild).toBe(link);
    expect(link.tagName).toBe('BUTTON');
    expect(heldGroups(calls)).toEqual([]);
    await user.click(link);
    const window = await screen.findByTestId('product-held');
    const heading = within(window).getByRole('heading', { name: P.ISSUES });
    await waitFor(() => expect(heading).toHaveFocus());
    await within(window).findByTestId('product-held-issues-source');
    await user.keyboard('{Escape}');
    await waitFor(() => expect(screen.queryByTestId('product-held')).toBeNull());
    await waitFor(() => expect(link).toHaveFocus());
  });

  it("is not drawn where the decision's issue is simulated in Contrast, not raised in the product", async () => {
    renderPage('#/shortages/se-1-PART001-1', {
      startState: 'decided',
      workspace: 'visitor',
      visitorIssues: 'simulated',
    });
    await screen.findByTestId('after-row', {}, { timeout: 20_000 });
    expect(screen.queryByTestId('decided-see-issue')).toBeNull();
  });
});

describe('the link in the release banner', () => {
  /** The page on the Released tab with today's release approved by the mock, and the readiness answer's mirror. */
  async function releasedTab(mirror: boolean, workspace: 'base' | 'visitor' = 'base') {
    const user = userEvent.setup();
    const page = renderPage('#/', { workspace });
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
    await within(region).findByTestId('todays-release-approved', {}, { timeout: 20_000 });
    // The readiness answer as an installation with the mirror on or off gives it.
    const ready = page.client.getQueryData<Ready>(keys.ready);
    const answer = (await (
      await page.api.handle(new Request('http://localhost/contrast/api/v1/health/ready'))
    ).json()) as Ready;
    const base = ready ?? answer;
    page.client.setQueryData<Ready>(keys.ready, {
      ...base,
      checks: base.checks.map((c) =>
        c.id === 'mode' ? { ...c, mode: { ...c.mode, reservationMirror: mirror } } : c,
      ),
    });
    await user.click(
      await within(screen.getByRole('region', { name: 'Orders' })).findByRole('tab', { name: /^Released/ }),
    );
    const banner = await screen.findByTestId('released-banner');
    await within(banner).findAllByTestId(/^released-packing-list-/, {}, { timeout: 20_000 });
    return { ...page, user, banner };
  }

  it('opens the window at the reserved lots, with the focus on their heading described by their line', async () => {
    const { user, banner } = await releasedTab(true);
    const link = await within(banner).findByTestId('released-see-lots');
    expect(link).toHaveTextContent(P.SEE_RESERVED_LOTS);
    // Where it wraps on a phone, its second line starts at the left edge, as the banner's words do.
    expect(link).toHaveStyle({ textAlign: 'left' });
    await user.click(link);
    const window = await screen.findByTestId('product-held');
    const heading = within(window).getByRole('heading', { name: P.LOTS });
    await waitFor(() => expect(heading).toHaveFocus());
    const line = await within(window).findByTestId('product-held-lots-line');
    await waitFor(() => expect(heading).toHaveAccessibleDescription(line.textContent!));
    await user.click(within(window).getByRole('button', { name: P.CLOSE }));
    await waitFor(() => expect(link).toHaveFocus());
  }, 60_000);

  it('is not drawn where the installation does not write reserved quantities', async () => {
    const { banner } = await releasedTab(false);
    await new Promise((r) => setTimeout(r, 200));
    expect(within(banner).queryByTestId('released-see-lots')).toBeNull();
  }, 60_000);

  it("is not drawn in a visitor's workspace, whose releases reserve nothing in the product", async () => {
    const { banner } = await releasedTab(true, 'visitor');
    await new Promise((r) => setTimeout(r, 200));
    expect(within(banner).queryByTestId('released-see-lots')).toBeNull();
  }, 60_000);
});

describe("the receipt's lot in the product's inventory", () => {
  const A91 = receiptReference().shipments.a91f55ee.id;

  /** The candy canes' view after today's release, with the 117 packs recorded as the judges' route records them. */
  async function recordA91(options: MockOptions) {
    setRecordedReceipt(null);
    mockApi({ startReleased: true, ...options });
    const user = userEvent.setup();
    renderUi(
      <QueryClientProvider client={createQueryClient()}>
        <ShortagePanel episodeId="se-1-PART001-1" />
      </QueryClientProvider>,
    );
    await user.click(await screen.findByTestId(`record-receipt-${A91}`, {}, { timeout: 20_000 }));
    const dialog = await screen.findByRole('dialog');
    await within(dialog).findByTestId('receipt-see');
    await user.selectOptions(within(dialog).getByLabelText('Expiry date: day'), '31');
    await user.selectOptions(within(dialog).getByLabelText('Expiry date: month'), 'Dec');
    await user.selectOptions(within(dialog).getByLabelText('Expiry date: year'), '2028');
    await user.click(within(dialog).getByTestId('receipt-see'));
    const preview = await within(dialog).findByTestId('receipt-preview');
    const adds = within(preview).queryByTestId('receipt-adds-to-product')?.textContent ?? null;
    await user.click(within(dialog).getByTestId('receipt-record'));
    const recorded = await screen.findByTestId('receipt-recorded', {}, { timeout: 20_000 });
    return { user, adds, recorded };
  }

  it('says so in the preview and the confirmation, and one link opens the window at the received lots', async () => {
    const { user, adds, recorded } = await recordA91({ receiptsInProduct: true });
    expect(adds).toBe(R.addsToProduct(1));
    expect(within(recorded).getByTestId('receipt-recorded-line').textContent!.endsWith(R.addingLine(1))).toBe(
      true,
    );
    const link = within(recorded).getByTestId('receipt-see-in-product');
    expect(link).toHaveTextContent(P.SEE_IT);
    await user.click(link);
    const window = await screen.findByTestId('product-held');
    const heading = within(window).getByRole('heading', { name: P.RECEIPTS });
    await waitFor(() => expect(heading).toHaveFocus());
    const line = await within(window).findByTestId('product-held-receipts-line');
    expect(line).toHaveTextContent('1 received lot holds 117 units.');
    await waitFor(() => expect(heading).toHaveAccessibleDescription(line.textContent!));
    expect(within(window).getByTestId('product-held-receipt-state')).toHaveTextContent(P.IN_ITS_INVENTORY);
    await user.keyboard('{Escape}');
    await waitFor(() => expect(screen.queryByTestId('product-held')).toBeNull());
    await waitFor(() => expect(link).toHaveFocus());
  }, 60_000);

  it("keeps today's words, and draws no link, where the installation writes nothing to the product", async () => {
    const { adds, recorded } = await recordA91({});
    expect(adds).toBeNull();
    expect(
      within(recorded).getByTestId('receipt-recorded-line').textContent!.endsWith(R.RECORDED_HERE_ONLY),
    ).toBe(true);
    expect(within(recorded).queryByTestId('receipt-see-in-product')).toBeNull();
  }, 60_000);
});
