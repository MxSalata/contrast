import { readFileSync } from 'node:fs';
import { join } from 'node:path';
import { QueryClientProvider } from '@tanstack/react-query';
import { act, fireEvent, screen, waitFor, within } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { afterEach, describe, expect, it, vi } from 'vitest';
import { afterReleaseChange, createQueryClient, planPress } from '@/api/hooks';
import { answerOwnAction, pressOwnAction } from '@/api/ownChange';
import type { MockOptions } from '@/devmock/api';
import { receiptReference } from '@/devmock/receipts';
import { gate, mockApi } from '@/devmock/testing';
import { renderUi } from '@/test/render';
import { SLOW_SECONDS, tourWordsOf } from './ReceiptDialog';
import * as H from './receiptWords';
import { HELD_CHECK_SECONDS, ShortagePanel } from './ShortagePanel';
import { setRecordedReceipt } from './receiptStore';

const EPISODE = 'se-1-PART001-1';
const ref = receiptReference();
const A91 = ref.shipments.a91f55ee.id;
const D988 = ref.shipments.d9882c88.id;
/** The orders not ready now that the receipt of the 117 after today's release leaves short of dark chocolate Santas. */
const SANTAS_OPENED = ref.scenarios.after_release_a91.shortAfter.find(
  (x) => x.partId === 'PART008',
)?.ordersBlocked;
/** The orders still short of candy canes after that receipt: all of them due later. */
const CANES_LATER = ref.scenarios.after_release_a91.shortAfter.find(
  (x) => x.partId === 'PART001',
)!.ordersBlocked;

function show(options: MockOptions = {}) {
  setRecordedReceipt(null);
  const { api, calls } = mockApi(options);
  const user = userEvent.setup();
  const client = createQueryClient();
  renderUi(
    <QueryClientProvider client={client}>
      <ShortagePanel episodeId={EPISODE} />
    </QueryClientProvider>,
  );
  return { api, calls, user, client };
}

async function openDialog(user: ReturnType<typeof userEvent.setup>, shipmentId = A91) {
  await user.click(await screen.findByTestId(`record-receipt-${shipmentId}`));
  const dialog = await screen.findByRole('dialog');
  await within(dialog).findByTestId('receipt-see');
  return dialog;
}

/** Opens the dialog of a shipment and shows, in the form's place, the ways to fill it from a delivery note. */
async function openNotes(user: ReturnType<typeof userEvent.setup>, shipmentId = A91) {
  const dialog = await openDialog(user, shipmentId);
  await user.click(within(dialog).getByRole('button', { name: 'Read a delivery note' }));
  await within(dialog).findByRole('heading', { name: 'The shipment' });
  return dialog;
}

async function choose(
  user: ReturnType<typeof userEvent.setup>,
  scope: HTMLElement,
  day: string,
  month: string,
  year: string,
) {
  await user.selectOptions(within(scope).getByLabelText('Expiry date: day'), day);
  await user.selectOptions(within(scope).getByLabelText('Expiry date: month'), month);
  await user.selectOptions(within(scope).getByLabelText('Expiry date: year'), year);
}

const receiptPosts = (calls: Request[]) =>
  calls.filter((r) => r.method === 'POST' && new URL(r.url).pathname.endsWith('/receipts'));

describe('the dock receipt', () => {
  afterEach(() => {
    vi.useRealTimers();
  });

  it('fills the sample note, marks edits as typed and requires a matching preview', async () => {
    const { user, calls } = show();
    const dialog = await openNotes(user);
    await user.click(await within(dialog).findByRole('button', { name: 'Try the sample note' }));
    const scope = within(dialog);
    expect(scope.getByTestId('receipt-quantity-PART001')).toHaveValue('117');
    expect(scope.getByTestId('receipt-reads')).toHaveTextContent('31 Dec 2028');
    expect(scope.getAllByText(/read from the note/)).toHaveLength(2);
    expect(receiptPosts(calls)).toHaveLength(0);
    expect(scope.queryByTestId('receipt-record')).toBeNull();
    await user.click(scope.getByTestId('receipt-see'));
    await within(dialog).findByTestId('receipt-preview');
    expect(scope.getByTestId('receipt-record')).toBeInTheDocument();
    await user.click(scope.getByRole('button', { name: 'Back to quantities and expiry' }));
    await user.clear(scope.getByTestId('receipt-quantity-PART001'));
    // An emptied field carries no mark until it holds a value again.
    expect(scope.queryAllByText(/typed/)).toHaveLength(0);
    await user.type(scope.getByTestId('receipt-quantity-PART001'), '116');
    await user.selectOptions(scope.getByLabelText('Expiry date: day'), '30');
    expect(scope.queryAllByText(/read from the note/)).toHaveLength(0);
    expect(scope.getAllByText(/typed/)).toHaveLength(2);
    expect(scope.queryByTestId('receipt-record')).toBeNull();
    expect(scope.getByRole('complementary')).toHaveTextContent('117 packs of candy canes');
  });

  it('brings the expiry date the note filled into view, to be checked', async () => {
    const seen: Element[] = [];
    const before = Element.prototype.scrollIntoView;
    Element.prototype.scrollIntoView = function (this: Element) {
      seen.push(this);
    };
    try {
      const { user } = show();
      const dialog = await openNotes(user);
      expect(seen.filter((e) => e.matches('.rc-date'))).toHaveLength(0);
      await user.click(await within(dialog).findByRole('button', { name: 'Try the sample note' }));
      await waitFor(() => expect(seen.filter((e) => e.matches('.rc-date'))).toHaveLength(1));
      expect(
        within(seen.find((e) => e.matches('.rc-date')) as HTMLElement).getByLabelText('Expiry date: day'),
      ).toHaveValue('31');
    } finally {
      Element.prototype.scrollIntoView = before;
    }
  });

  it('fills every line from the sample note of a shipment with three ingredients, so it can be previewed at once', async () => {
    const { user } = show();
    const dialog = await openNotes(user, D988);
    await user.click(within(dialog).getByRole('button', { name: 'Try the sample note' }));
    expect(within(dialog).getByTestId('receipt-quantity-PART001')).toHaveValue('440');
    expect(within(dialog).getByTestId('receipt-line-PART001')).toHaveTextContent('Reads: Tue 29 Feb 2028');
    for (const part of ['PART002', 'PART015']) {
      expect(within(dialog).queryByTestId(`receipt-rest-${part}`)).toBeNull();
      // Each line the note carries is filled from it, its quantity and its date marked as read from the note.
      const line = within(dialog).getByTestId(`receipt-line-${part}`);
      expect(line).toHaveTextContent('Reads: Tue 29 Feb 2028');
      expect(within(line).getAllByText('read from the note')).toHaveLength(2);
    }
    // Nothing is left to type: "See what this changes" can be pressed, and nothing names a missing value.
    expect(within(dialog).getByTestId('receipt-see')).toBeEnabled();
    expect(within(dialog).queryByTestId('receipt-needed')).toBeNull();
    // Once the reader changes a quantity, it is marked as typed.
    await user.click(within(dialog).getByRole('button', { name: 'Peppermint bark' }));
    const bark = within(dialog).getByTestId('receipt-quantity-PART002');
    await user.clear(bark);
    await user.type(bark, '300');
    expect(within(within(dialog).getByTestId('receipt-line-PART002')).getAllByText('typed')).toHaveLength(1);
    // Each ingredient's name is shown once, as the heading of its own section, and every section is named by it.
    expect(within(dialog).getAllByText('Candy canes (12 ct packs)')).toHaveLength(1);
    expect(within(dialog).getByRole('region', { name: 'Candy canes (12 ct packs)' })).toBeInTheDocument();
    // A folded section has no name while it is hidden; each is labelled by its own control, which shows the name.
    const sections = within(dialog).getAllByRole('region', { hidden: true });
    expect(sections).toHaveLength(3);
    for (const section of sections)
      expect(document.getElementById(section.getAttribute('aria-labelledby') ?? '')).toHaveTextContent(/\S/);
  });

  it.each([
    ['', 'The note has no delivery lines.'],
    ['shipment_id,part_id,expiry_date\nwrong,PART001,2028-12-31', 'The note needs one quantity column.'],
    [
      `shipment_id,part_id,quantity,expiry_date\nwrong,PART001,117,2028-12-31`,
      'The note belongs to another shipment.',
    ],
    [
      `shipment_id,part_id,quantity,expiry_date\n${A91},PART999,117,2028-12-31`,
      'The note includes a part that is not on this shipment.',
    ],
    [
      `shipment_id,part_id,quantity,expiry_date\n${A91},PART001,118,2028-12-31`,
      'The note quantity must be a whole number from one to the shipped amount.',
    ],
    [
      `shipment_id,part_id,quantity,expiry_date\n${A91},PART001,117,2028-02-30`,
      'The note needs a valid expiry date in YYYY-MM-DD form.',
    ],
  ])('leaves the form unchanged after an invalid file', async (text, sentence) => {
    const { user } = show();
    const dialog = await openNotes(user);
    const input = await within(dialog).findByLabelText('Delivery note file');
    const file = new File([text], 'note.csv', { type: 'text/csv' });
    Object.defineProperty(file, 'text', { value: async () => text });
    await user.upload(input, file);
    expect(await within(dialog).findByRole('alert')).toHaveTextContent(sentence);
    await user.click(within(dialog).getByRole('button', { name: 'Type it in' }));
    expect(within(dialog).getByLabelText('Expiry date: day')).toHaveValue('');
    expect(within(dialog).getByTestId('receipt-quantity-PART001')).toHaveValue('117');
    expect(within(dialog).queryByRole('complementary')).toBeNull();
  });

  it('shows the prepared photo result without needing the picture', async () => {
    const { user, calls } = show();
    const dialog = await openNotes(user);
    await user.click(await within(dialog).findByRole('button', { name: 'Try the sample photo' }));
    expect(
      within(dialog).getByText('Sample photo: read from a prepared result; no model was called.'),
    ).toBeInTheDocument();
    expect(within(dialog).getByTestId('receipt-quantity-PART001')).toHaveValue('117');
    expect(receiptPosts(calls)).toHaveLength(0);
    expect(within(dialog).queryByTestId('receipt-record')).toBeNull();
  });

  it('refuses another photo without filling the form', async () => {
    const { user } = show();
    const dialog = await openNotes(user);
    const input = await within(dialog).findByLabelText('Delivery note file');
    await user.upload(input, new File(['picture'], 'note.jpg', { type: 'image/jpeg' }));
    expect(within(dialog).getByRole('alert')).toHaveTextContent(
      'Reading other photos needs a model, which is not configured.',
    );
    await user.click(within(dialog).getByRole('button', { name: 'Type it in' }));
    expect(within(dialog).getByLabelText('Expiry date: day')).toHaveValue('');
  });

  it('moves through all three steps by keyboard alone and clears the preview on return', async () => {
    const { user, calls } = show();
    const shipment = await screen.findByTestId(`record-receipt-${A91}`);
    const tabTo = async (target: HTMLElement) => {
      for (let i = 0; i < 100 && document.activeElement !== target; i += 1) await user.tab();
      expect(target).toHaveFocus();
    };
    const press = async (name: string) => {
      const control = within(dialog).getByRole('button', { name });
      await tabTo(control);
      await user.keyboard('{Enter}');
    };
    await tabTo(shipment);
    await user.keyboard('{Enter}');
    const dialog = await screen.findByRole('dialog');
    // It opens on its first step, the quantities and expiry, as the judges' guide reads; the shipment is one press away.
    await within(dialog).findByRole('heading', { name: 'Quantities and expiry' });
    await press('Read a delivery note');
    await within(dialog).findByRole('heading', { name: 'The shipment' });
    expect(within(dialog).getByText('Expected, not stock')).toBeInTheDocument();
    expect(within(dialog).queryByTestId('receipt-record')).toBeNull();
    await press('Type it in');
    await within(dialog).findByRole('heading', { name: 'Quantities and expiry' });
    // Native select changes are supplied because the DOM does not implement keyboard selection.
    for (const [part, value] of [
      ['day', '31'],
      ['month', '12'],
      ['year', '2028'],
    ]) {
      const select = within(dialog).getByLabelText(`Expiry date: ${part}`);
      await tabTo(select);
      fireEvent.change(select, { target: { value } });
    }
    expect(within(dialog).queryByTestId('receipt-record')).toBeNull();
    await press('See what this changes');
    await within(dialog).findByTestId('receipt-preview');
    expect(within(dialog).getByRole('heading', { name: 'What this changes' })).toBeInTheDocument();
    await press('Back to quantities and expiry');
    expect(within(dialog).queryByTestId('receipt-preview')).toBeNull();
    expect(within(dialog).queryByTestId('receipt-record')).toBeNull();
    expect(within(dialog).getByLabelText('Expiry date: year')).toHaveValue('2028');
    await press('See what this changes');
    await within(dialog).findByTestId('receipt-preview');
    await press('Record receipt');
    await screen.findByTestId('receipt-recorded');
    expect(screen.queryByRole('dialog')).toBeNull();
    expect(receiptPosts(calls)).toHaveLength(1);
  });

  it("draws its title bar as a plain box, so the window adds no second banner to the page's own", async () => {
    const { user } = show();
    const dialog = await openDialog(user);
    expect(dialog.querySelector('header')).toBeNull();
    expect(screen.getByTestId('receipt-dialog').querySelector('header')).toBeNull();
    // The title bar keeps its title, named as the window's, and its Close.
    const title = within(dialog).getByRole('heading', { level: 2 });
    expect(title).toHaveClass('rc-title');
    expect(dialog).toHaveAccessibleName(title.textContent!);
    const bar = title.closest<HTMLElement>('.mantine-Modal-header')!;
    await user.click(within(bar).getByRole('button', { name: 'Close' }));
    await waitFor(() => expect(screen.queryByRole('dialog')).toBeNull());
  });

  it('opens on the first of its three steps, ticks each one done, names the current one, and says in the foot what records', async () => {
    const { user } = show();
    const dialog = await openDialog(user);
    const steps = () =>
      within(within(dialog).getByRole('list', { name: 'Receipt progress' })).getAllByRole('listitem');
    const at = (n: number, done: string[], foot: string) => {
      expect(steps().map((li) => li.textContent)).toEqual(
        ['Quantities and expiry', 'What this changes', 'Record'].map((label, i) =>
          done.includes(label) ? `${label}, done` : `${i + 1}${label}`,
        ),
      );
      const current = steps().filter((li) => li.getAttribute('aria-current') === 'step');
      expect(current).toHaveLength(1);
      expect(steps().indexOf(current[0])).toBe(n - 1);
      expect(within(dialog).getByTestId('receipt-step-count')).toHaveTextContent(foot);
    };
    // No step is ticked as it opens.
    at(1, [], 'Step 1 of 3 · nothing is recorded yet');
    await user.click(within(dialog).getByRole('button', { name: 'Read a delivery note' }));
    await within(dialog).findByRole('heading', { name: 'The shipment' });
    // The shipment's facts and the ways to read a note take the form's place, and are no step of their own.
    at(1, [], 'Step 1 of 3 · nothing is recorded yet');
    // The shipment's three facts: the third headed "Received on", its sentence not saying "Received" again, and the
    // promised date beside the expected one, as the shipment's read gives it.
    expect(within(dialog).getByText('Received on')).toBeInTheDocument();
    expect(within(dialog).getByText('Fri 11 Dec 2026, the planning date.')).toBeInTheDocument();
    expect(within(dialog).queryByText('Received Fri 11 Dec 2026, the planning date.')).toBeNull();
    expect(within(dialog).getByTestId('receipt-promised')).toHaveTextContent('promised Sun 13 Dec 2026');
    await user.click(within(dialog).getByRole('button', { name: 'Type it in' }));
    await choose(user, dialog, '31', 'Dec', '2028');
    await user.click(within(dialog).getByTestId('receipt-see'));
    await within(dialog).findByTestId('receipt-preview');
    // On the step where Record receipt is shown, the foot says that pressing it records it.
    at(2, ['Quantities and expiry'], 'Step 2 of 3 · pressing Record receipt records it');
    expect(within(dialog).getByTestId('receipt-record')).toHaveTextContent('Record receipt');
    expect(within(dialog).getByTestId('receipt-step-count')).not.toHaveTextContent(/until step/);
  });

  it('names under "See what this changes", while it cannot be pressed, what each line still needs', async () => {
    const { user } = show();
    const one = await openDialog(user);
    const see = within(one).getByTestId('receipt-see');
    expect(see).toBeDisabled();
    expect(within(one).getByTestId('receipt-needed')).toHaveTextContent(
      /^1 line still needs an expiry date: Candy canes\.$/,
    );
    expect(see).toHaveAccessibleDescription('1 line still needs an expiry date: Candy canes.');
    // In the dialog's foot, which stays in view as the form scrolls, under the button it explains.
    expect(within(one).getByTestId('receipt-needed').closest('.rc-actions')).toContainElement(see);
    await choose(user, one, '31', 'Dec', '2028');
    expect(see).toBeEnabled();
    expect(within(one).queryByTestId('receipt-needed')).toBeNull();
    await user.clear(within(one).getByTestId('receipt-quantity-PART001'));
    await user.type(within(one).getByTestId('receipt-quantity-PART001'), '500');
    expect(within(one).getByTestId('receipt-needed')).toHaveTextContent(
      /^1 line still needs a quantity from 1 to the amount shipped: Candy canes\.$/,
    );
    await user.keyboard('{Escape}');
    await waitFor(() => expect(screen.queryByRole('dialog')).toBeNull());
    // A shipment of three lines with one date chosen: the two others are named.
    const three = await openDialog(user, D988);
    await choose(user, within(three).getByTestId('receipt-line-PART001'), '29', 'Feb', '2028');
    expect(within(three).getByTestId('receipt-needed')).toHaveTextContent(
      /^2 lines still need an expiry date: Peppermint bark, Chocolate covered pretzels\.$/,
    );
    expect(H.stillNeeded({ noDate: [], badQuantity: [], noneTicked: true })).toBe(
      'Tick at least one line as received.',
    );
  });

  it('says something went wrong on the server once a preview has waited 30 seconds, and shows the answer if it comes', async () => {
    let release = () => {};
    const held = new Promise<void>((done) => (release = done));
    const { user } = show({
      delayMs: (path, method) => (method === 'POST' && path === '/receipts/preview' ? held : 0),
    });
    const dialog = await openDialog(user);
    await choose(user, dialog, '31', 'Dec', '2028');
    vi.useFakeTimers({ shouldAdvanceTime: true });
    await user.click(within(dialog).getByTestId('receipt-see'));
    const waiting = await within(dialog).findByTestId('receipt-waiting');
    expect(waiting).toHaveTextContent('Working out what this changes');
    expect(SLOW_SECONDS).toBe(30);
    await vi.advanceTimersByTimeAsync(SLOW_SECONDS * 1000 - 1000);
    expect(waiting).toHaveTextContent('Working out what this changes');
    await vi.advanceTimersByTimeAsync(1000);
    await waitFor(() =>
      expect(within(dialog).getByTestId('receipt-waiting')).toHaveTextContent(
        'Something went wrong on the server.',
      ),
    );
    release();
    expect(await within(dialog).findByTestId('receipt-preview')).toBeInTheDocument();
    expect(within(dialog).queryByTestId('receipt-waiting')).toBeNull();
  });
  it('offers "Record receipt" on every row alike, and none on the demo\'s shared view', async () => {
    show();
    const buttons = await screen.findAllByRole('button', { name: /^Record receipt: / });
    expect(buttons).toHaveLength(10);
    expect(new Set(buttons.map((b) => b.textContent))).toEqual(new Set(['Record receipt']));
    expect(buttons.map((b) => b.getAttribute('aria-label'))).toContain(
      'Record receipt: Prairie Crunch Snacks, 117 packs of candy canes',
    );
    // Each row's name says which shipment it records: no two of the ten are named alike, and each starts with the
    // words the button shows.
    const names = buttons.map((b) => b.getAttribute('aria-label') ?? '');
    expect(new Set(names).size).toBe(buttons.length);
    for (const name of names) expect(name).toMatch(/^Record receipt: .+, \d[\d,]* /);
  });

  it('opens the receipt of the shipment the decision names straight from the step under it', async () => {
    const { user } = show({ startState: 'decided' });
    const next = await screen.findByTestId('next-step', {}, { timeout: 20_000 });
    expect(next).toHaveTextContent(/^Record receipt of today's 117 packs$/);
    expect(next).toHaveAttribute('aria-haspopup', 'dialog');
    // With the shipments folded away, the step opens their fold too, so the marked row is in sight after the dialog.
    const fold = screen.getByTestId('fold-shipments') as HTMLDetailsElement;
    if (fold.open) await user.click(screen.getByTestId('fold-shipments-summary'));
    await waitFor(() => expect(fold.open).toBe(false));
    await user.click(next);
    await waitFor(() => expect(fold.open).toBe(true));
    // The same dialog the row's own button opens, on the same shipment, with nothing more to press first.
    const dialog = await screen.findByRole('dialog');
    expect(
      await within(dialog).findByText(
        'Record a receipt: Prairie Crunch Snacks, 117 packs of candy canes, expected Fri 11 Dec',
      ),
    ).toBeInTheDocument();
    expect(within(dialog).getByText('shipment a91f55ee')).toBeInTheDocument();
    expect(screen.getByTestId(`inbound-${A91}`)).toHaveAttribute('data-pointed', 'true');
    // Closed without a receipt (the cross in its title bar), the focus is back on the step that opened it.
    await user.click(within(dialog).getAllByRole('button', { name: H.CLOSE })[0]!);
    await waitFor(() => expect(screen.queryByRole('dialog')).toBeNull());
    await waitFor(() => expect(screen.getByTestId('next-step')).toHaveFocus());
  });

  it('says on the shared view that receipts are recorded in your own workspace, with no button', async () => {
    show({ workspace: 'shared' });
    expect(await screen.findByText('Receipts are recorded in your own demo workspace.')).toBeInTheDocument();
    expect(screen.queryAllByRole('button', { name: /^Record receipt/ })).toHaveLength(0);
  });

  it('opens on the 117 packs with the quantity filled, the date empty, the guide and no suggested date', async () => {
    const { user } = show();
    const dialog = await openDialog(user);
    expect(
      within(dialog).getByText(
        'Record a receipt: Prairie Crunch Snacks, 117 packs of candy canes, expected Fri 11 Dec',
      ),
    ).toBeInTheDocument();
    expect(within(dialog).getByText('shipment a91f55ee')).toBeInTheDocument();
    expect(within(dialog).getByText('Received Fri 11 Dec 2026, the planning date.')).toBeInTheDocument();
    expect(within(dialog).getByText('Candy canes (12 ct packs)')).toBeInTheDocument();
    expect(within(dialog).getByLabelText('Quantity')).toHaveValue('117');
    for (const part of ['day', 'month', 'year'])
      expect(within(dialog).getByLabelText(`Expiry date: ${part}`)).toHaveValue('');
    await waitFor(() => expect(within(dialog).getByLabelText('Expiry date: day')).toHaveFocus());
    // The way to read a delivery note is an outlined button seen at once, never in the way of typing the values.
    expect(within(dialog).getByRole('button', { name: 'Read a delivery note' })).toHaveAttribute(
      'data-variant',
      'outline',
    );
    const guide = within(dialog).getByTestId('receipt-guide-PART001');
    expect(guide).toHaveTextContent(
      'Candy canes in stock expire from Fri 14 Jan 2028 to Tue 5 Dec 2028 (7 lots).',
    );
    expect(guide).toHaveTextContent(
      'The 3 orders due now need packs that keep until at least Fri 1 Jan 2027; all 249 orders waiting for candy canes, until Mon 15 Feb 2027.',
    );
    expect(guide).toHaveTextContent('If the packs carry different dates, enter the earliest.');
    expect(
      within(guide).getByRole('button', { name: 'How long stock must keep' }),
    ).toHaveAccessibleDescription(
      "A lot can go in an order only if it keeps until at least 21 days after the order's ship date.",
    );
    expect(within(dialog).getByTestId('receipt-see')).toBeDisabled();
    expect(within(dialog).queryByTestId('receipt-record')).toBeNull();
    // One line: nothing to untick, no date to copy to other lines, and no folding section around it.
    expect(within(dialog).queryByRole('checkbox')).toBeNull();
    expect(within(dialog).queryByRole('region', { hidden: true })).toBeNull();
    expect(within(dialog).queryByRole('button', { expanded: true })).toBeNull();
    expect(within(dialog).queryByText('Use this date for every line')).toBeNull();
  });

  it('previews, records exactly what it previewed with the plan it ran on, and shows the plan after it', async () => {
    const { user, calls } = show({ startState: 'decided', startReleased: true });
    const dialog = await openDialog(user);
    await choose(user, dialog, '31', 'Dec', '2028');
    expect(within(dialog).getByTestId('receipt-reads')).toHaveTextContent('Reads: Sun 31 Dec 2028');
    await user.click(within(dialog).getByTestId('receipt-see'));
    const preview = await within(dialog).findByTestId('receipt-preview');
    expect(preview).toHaveTextContent(
      'Packs expiring Sun 31 Dec 2028 keep long enough for all 249 orders waiting for candy canes.' +
        'Received with this date, the 117 packs of candy canes make 56 more orders ready: the 3 due now first, Main Street Market, Lakeview Supermarket and Riverbend Pharmacy, then 53 due later.' +
        'Every order that is ready now stays ready.' +
        (SANTAS_OPENED
          ? `Separately, ${SANTAS_OPENED} orders already waiting would also lack dark chocolate Santas: a new shortage opens, none due now.`
          : ''),
    );
    // The table's figure equals this one: nothing compares them.
    expect(within(dialog).queryByTestId('receipt-comparison')).toBeNull();
    await user.click(within(dialog).getByTestId('receipt-record'));
    const done = await screen.findByTestId('receipt-recorded');
    // It leads with what the receipt did for the orders due now, before the receipt's own line.
    const first = within(done).getByTestId('receipt-recorded-due-now');
    expect(first).toHaveTextContent(
      /^The 3 orders due now that were short can be packed now; none due now is short\.$/,
    );
    expect(done.textContent!.indexOf(first.textContent!)).toBe(0);
    expect(within(done).getByTestId('receipt-back-to-board')).toHaveTextContent(/^Back to the board/);
    expect(within(done).getByTestId('receipt-recorded-line').textContent).toMatch(
      /^Recorded at \d\d:\d\d EST: 117 packs of candy canes, expiring Sun 31 Dec 2028\. The plan was made again: 56 more orders ready, and no order that was ready became short\. Recorded for planning in this workspace only: nothing is released, and no lot or shipment record in Supply Chain Orchestrator changes\.$/,
    );
    await waitFor(() => expect(done).toHaveFocus());
    // The confirmation appears under the pointer that pressed "Record receipt": the explanation of its time stays shut
    // until the reader leaves the confirmation, then it is there as for every time of the reader's own action.
    const recordedLine = within(done).getByTestId('receipt-recorded-line');
    expect(recordedLine).not.toHaveAccessibleDescription();
    fireEvent.pointerLeave(done);
    await waitFor(() =>
      expect(within(done).getByTestId('receipt-recorded-line')).toHaveAccessibleDescription(
        "The real time in the warehouse's time zone; the plan is for the snapshot's day.",
      ),
    );
    const posts = receiptPosts(calls);
    expect(posts).toHaveLength(1);
    expect(await posts[0].json()).toEqual({
      shipmentId: A91,
      basedOnPlanId: 'pl-1-2',
      lines: [{ partId: 'PART001', quantity: 117, expiryDate: '2028-12-31' }],
    });
    expect(posts[0].headers.get('Idempotency-Key')).toMatch(/^[0-9a-f-]{36}$/);
    await waitFor(() =>
      expect(screen.getByTestId('shortage-state-line').textContent).toBe(
        `Candy canes: still short for ${CANES_LATER} later orders.`,
      ),
    );
    expect(screen.getByTestId('previous-action').textContent).toMatch(
      /^Decided \d\d:\d\d EST, before the receipt: ask the dock\.$/,
    );
    expect(screen.queryByTestId(`record-receipt-${A91}`)).toBeNull();
    expect(screen.getByTestId('received-here').querySelector('li')!.textContent).toBe(
      'Prairie Crunch Snacks, 117 packs of candy canes, expiring Sun 31 Dec 2028, received Fri 11 Dec 2026',
    );
  });

  it('takes Record away when a value changes after the preview, until he looks again', async () => {
    const { user } = show();
    const dialog = await openDialog(user);
    await choose(user, dialog, '31', 'Dec', '2028');
    await user.click(within(dialog).getByTestId('receipt-see'));
    await within(dialog).findByTestId('receipt-preview');
    expect(within(dialog).getByTestId('receipt-record')).toBeEnabled();
    await user.click(within(dialog).getByRole('button', { name: 'Back to quantities and expiry' }));
    await user.selectOptions(within(dialog).getByLabelText('Expiry date: day'), '30');
    expect(within(dialog).queryByTestId('receipt-record')).toBeNull();
    expect(within(dialog).getByTestId('receipt-changed')).toHaveTextContent(
      'Changed since the preview: see what this changes again.',
    );
    expect(within(dialog).queryByTestId('receipt-preview')).toBeNull();
    // Not beside the shipment's facts, where no value can change; back on the quantities it shows again.
    await user.click(within(dialog).getByRole('button', { name: 'Read a delivery note' }));
    await within(dialog).findByRole('heading', { name: 'The shipment' });
    expect(within(dialog).queryByTestId('receipt-changed')).toBeNull();
    await user.click(within(dialog).getByRole('button', { name: 'Type it in' }));
    expect(within(dialog).getByTestId('receipt-changed')).toBeInTheDocument();
    // The same values again still need a new look: going back to the quantities cleared the preview.
    await user.selectOptions(within(dialog).getByLabelText('Expiry date: day'), '31');
    expect(within(dialog).queryByTestId('receipt-record')).toBeNull();
    expect(within(dialog).queryByTestId('receipt-preview')).toBeNull();
  });

  it('says beside a lowered quantity, as a notice, that the rest is no longer expected, and stops one above the shipment', async () => {
    const { user } = show();
    const dialog = await openDialog(user);
    const qty = within(dialog).getByLabelText('Quantity');
    // A fault's colour on an element or any element inside it: Mantine writes a colour given by name as a style.
    const faultColour = (el: HTMLElement) =>
      [el, ...el.querySelectorAll<HTMLElement>('*')].some((e) =>
        /red|orange/.test(e.getAttribute('style') ?? ''),
      );
    await user.clear(qty);
    await user.type(qty, '100');
    const notice = within(dialog).getByTestId('receipt-rest-PART001');
    expect(notice).toHaveTextContent(
      'This shipment is recorded once: the other 17 packs of candy canes will no longer be expected here.',
    );
    expect(notice).toHaveClass('rc-notice');
    expect(faultColour(notice)).toBe(false);
    expect(qty).not.toHaveAttribute('aria-invalid', 'true');
    expect(qty.closest('[data-error]')).toBeNull();
    await user.clear(qty);
    await user.type(qty, '116');
    expect(within(dialog).getByTestId('receipt-rest-PART001')).toHaveTextContent(
      /^This shipment is recorded once: the other pack of candy canes will no longer be expected here\.$/,
    );
    await user.clear(qty);
    await user.type(qty, '118');
    expect(within(dialog).queryByTestId('receipt-rest-PART001')).toBeNull();
    const over = within(dialog).getByTestId('receipt-over');
    expect(over).toHaveTextContent(
      'More than this shipment lists (117 packs of candy canes): record 117; the extra packs are not on this shipment.',
    );
    // A quantity that is wrong keeps the fault's colour.
    expect(faultColour(over)).toBe(true);
    for (const wrong of ['2.5', '0']) {
      await user.clear(qty);
      await user.type(qty, wrong);
      expect(within(dialog).getByText('Enter a whole number of 1 or more.')).toBeInTheDocument();
      expect(faultColour(within(dialog).getByText('Enter a whole number of 1 or more.'))).toBe(true);
      expect(within(dialog).queryByTestId('receipt-rest-PART001')).toBeNull();
    }
    await user.clear(qty);
    await user.type(qty, '118');
    await choose(user, dialog, '31', 'Dec', '2028');
    expect(within(dialog).getByTestId('receipt-see')).toBeDisabled();
  });

  it('says what a date too short does after the release, and offers "Record anyway"', async () => {
    const { user } = show({ startState: 'decided', startReleased: true });
    const dialog = await openDialog(user);
    await choose(user, dialog, '31', 'Dec', '2026');
    await user.click(within(dialog).getByTestId('receipt-see'));
    const preview = await within(dialog).findByTestId('receipt-preview');
    expect(preview).toHaveTextContent(
      'Packs expiring Thu 31 Dec 2026 keep long enough for none of the 249 orders waiting for candy canes: the earliest needs packs that keep until Fri 1 Jan 2027.' +
        '139 orders that are short now would read "Stock expires too soon" instead: the only candy canes not yet reserved would be these packs, which do not keep long enough for them.' +
        'The candy-cane shortage would close, but none of these orders could be packed.',
    );
    expect(within(dialog).getByTestId('receipt-comparison')).toHaveTextContent(
      "The table's figure assumed packs that keep long enough for every order. This one uses the date you entered.",
    );
    expect(within(dialog).getByTestId('receipt-record')).toHaveTextContent('Record anyway');
  });

  it("previews the late shipment's three lines with what it gains and what it costs", async () => {
    const { user } = show();
    const dialog = await openDialog(user, D988);
    const sections = within(dialog).getAllByRole('button', { expanded: false });
    expect(sections).toHaveLength(2);
    expect(within(dialog).getAllByRole('button', { expanded: true })).toHaveLength(1);
    for (const section of sections) await user.click(section);
    // A section opens with a short animation: its controls are named once it has begun.
    await waitFor(() => expect(within(dialog).getAllByRole('checkbox')).toHaveLength(3));
    const line = (part: string) => within(dialog).getByTestId(`receipt-line-${part}`);
    await choose(user, line('PART001'), '31', 'Dec', '2028');
    await user.click(within(dialog).getByText('Use this date for every line'));
    expect(within(line('PART015')).getByLabelText('Expiry date: year')).toHaveValue('2028');
    await choose(user, line('PART002'), '31', 'Mar', '2027');
    await choose(user, line('PART015'), '31', 'Mar', '2027');
    await user.click(within(dialog).getByTestId('receipt-see'));
    const preview = await within(dialog).findByTestId('receipt-preview');
    expect(preview).toHaveTextContent(
      "Received with these dates, the shipment's 3 lines make 104 more orders ready: the 3 due now first, Main Street Market, Lakeview Supermarket and Riverbend Pharmacy, then 101 due later.",
    );
    expect(preview).toHaveTextContent(
      '9 that are ready now become short of gingerbread cookies, all due later, because the gingerbread that keeps long enough for them is now used up by orders ahead of them in the queue. Net: 95 more orders ready, 210 baskets.',
    );
    expect(within(dialog).getByTestId('receipt-lost-list')).toHaveTextContent('9 orders made short');
    // Unticking a line says the shipment's rest is no longer expected.
    await user.click(within(dialog).getByRole('button', { name: 'Back to quantities and expiry' }));
    for (const section of within(dialog).getAllByRole('button', { expanded: false }))
      await user.click(section);
    await user.click(await within(line('PART015')).findByRole('checkbox'));
    expect(within(dialog).getByTestId('receipt-rest-PART015')).toHaveTextContent(
      'This shipment is recorded once: the 60 units of chocolate covered pretzels will no longer be expected here.',
    );
    expect(within(dialog).queryByTestId('receipt-record')).toBeNull();
  });

  it('lists every line of the late shipment that recording records, with its quantity and date, folded ones too', async () => {
    const { user } = show();
    const dialog = await openDialog(user, D988);
    const line = (part: string) => within(dialog).getByTestId(`receipt-line-${part}`);
    for (const section of within(dialog).getAllByRole('button', { expanded: false }))
      await user.click(section);
    await waitFor(() => expect(within(dialog).getAllByRole('checkbox')).toHaveLength(3));
    await choose(user, line('PART001'), '31', 'Dec', '2028');
    await choose(user, line('PART002'), '31', 'Mar', '2027');
    await choose(user, line('PART015'), '31', 'Mar', '2027');
    // Folded again, as a reader may leave them: the preview still lists every line it records.
    for (const section of within(dialog).getAllByRole('button', { expanded: true }).slice(1))
      await user.click(section);
    await user.click(within(dialog).getByTestId('receipt-see'));
    const preview = await within(dialog).findByTestId('receipt-preview');
    const lines = within(preview).getByTestId('receipt-preview-lines');
    expect(lines).toHaveTextContent(/^This receipt records these lines:/);
    const items = within(lines)
      .getAllByRole('listitem')
      .map((li) => li.textContent);
    // The shipment's quantities as it gives them, folded lines too, each with the date it will be recorded with.
    expect(items).toEqual([
      '440 packs of candy canes, expiring Sun 31 Dec 2028',
      '370 peppermint bark, expiring Wed 31 Mar 2027',
      '60 chocolate covered pretzels, expiring Wed 31 Mar 2027',
    ]);
  });

  it('lists no lines on a shipment of one line, whose quantity and date the preview already says', async () => {
    const { user } = show();
    const dialog = await openDialog(user);
    await choose(user, dialog, '31', 'Dec', '2028');
    await user.click(within(dialog).getByTestId('receipt-see'));
    const preview = await within(dialog).findByTestId('receipt-preview');
    expect(within(preview).queryByTestId('receipt-preview-lines')).toBeNull();
  });

  it('says the plan moved since the preview, records nothing and takes Record away', async () => {
    const { user } = show({ receipt: 'plan-changed' });
    const dialog = await openDialog(user);
    await choose(user, dialog, '31', 'Dec', '2028');
    await user.click(within(dialog).getByTestId('receipt-see'));
    await within(dialog).findByTestId('receipt-preview');
    await user.click(within(dialog).getByTestId('receipt-record'));
    expect(await within(dialog).findByTestId('receipt-refusal')).toHaveTextContent(
      'The board changed since this preview (plan pl-1-1 is now pl-1-2). Nothing was recorded. See what this changes again before recording.',
    );
    expect(within(dialog).queryByTestId('receipt-record')).toBeNull();
    // The refusal takes the focus from the preview, so a keyboard user reads it.
    await waitFor(() => expect(within(dialog).getByTestId('receipt-refusal')).toHaveFocus());
    // Looking again gives a preview of the current plan, which records.
    await user.click(within(dialog).getByTestId('receipt-see'));
    await waitFor(() => expect(within(dialog).getByTestId('receipt-record')).toBeEnabled());
    await user.click(within(dialog).getByTestId('receipt-record'));
    expect(await screen.findByTestId('receipt-recorded')).toHaveTextContent('Plan: pl-1-3');
  });

  it('brings the confirmation into view below the sticky header, which would otherwise cover it', async () => {
    const header = document.createElement('div');
    header.className = 'app-header';
    document.body.prepend(header);
    const boxes = vi.spyOn(HTMLElement.prototype, 'getBoundingClientRect').mockImplementation(function box(
      this: HTMLElement,
    ) {
      // The header ends at 96.8; the confirmation, focused after the record, starts just above the window's top.
      const at = this === header ? { top: 0, bottom: 96.8 } : { top: -0.3, bottom: 98.8 };
      return { ...at, left: 0, right: 0, width: 0, height: at.bottom - at.top, x: 0, y: at.top } as DOMRect;
    });
    const scrollTo = vi.spyOn(window, 'scrollTo').mockImplementation(() => {});
    Object.defineProperty(window, 'scrollY', { value: 181, configurable: true });
    try {
      const { user } = show({ startState: 'decided', startReleased: true });
      const dialog = await openDialog(user);
      await choose(user, dialog, '31', 'Dec', '2028');
      await user.click(within(dialog).getByTestId('receipt-see'));
      await within(dialog).findByTestId('receipt-preview');
      scrollTo.mockClear();
      await user.click(within(dialog).getByTestId('receipt-record'));
      await waitFor(() => expect(screen.getByTestId('receipt-recorded')).toHaveFocus());
      // 181 - 0.3 - 96.8 - 8: its top 8 px under the header.
      const tops = scrollTo.mock.calls.map((c) => (c[0] as ScrollToOptions).top);
      expect(tops.some((t) => t !== undefined && Math.abs(t - 75.9) < 0.01)).toBe(true);
    } finally {
      boxes.mockRestore();
      scrollTo.mockRestore();
      Object.defineProperty(window, 'scrollY', { value: 0, configurable: true });
      header.remove();
    }
  });

  it('says a shipment received elsewhere was received, with only Close', async () => {
    const { user } = show({ receipt: 'received' });
    const dialog = await openDialog(user);
    await choose(user, dialog, '31', 'Dec', '2028');
    await user.click(within(dialog).getByTestId('receipt-see'));
    await within(dialog).findByTestId('receipt-preview');
    await user.click(within(dialog).getByTestId('receipt-record'));
    expect((await within(dialog).findByTestId('receipt-refusal')).textContent).toMatch(
      /^This shipment was received at \d\d:\d\d EST\. A shipment is received once in a workspace; the board already counts it\.$/,
    );
    // The receipt the refusal names is behind Details, whole; the sentence above holds no id.
    expect(
      [...within(dialog).getByTestId('receipt-refusal-ids').querySelectorAll('li')].map(
        (li) => li.textContent,
      ),
    ).toEqual(['Receipt: rc-1-1']);
    expect(within(dialog).queryByTestId('receipt-record')).toBeNull();
    expect(
      within(dialog)
        .getAllByRole('button', { name: 'Close' })
        .every((b) => !b.hasAttribute('disabled')),
    ).toBe(true);
  });

  it('says a shipment received before its dialog opened was received, with its receipt behind Details', async () => {
    const { user } = show();
    const button = await screen.findByTestId(`record-receipt-${A91}`, {}, { timeout: 10_000 });
    // Another tab records the shipment while this one still offers it.
    const headers = { 'X-Contrast-Request': '1', 'Content-Type': 'application/json' };
    const body = { shipmentId: A91, lines: [{ partId: 'PART001', quantity: 117, expiryDate: '2028-12-31' }] };
    const preview = await fetch('/contrast/api/v1/receipts/preview', {
      method: 'POST',
      headers,
      body: JSON.stringify(body),
    });
    const { basis } = (await preview.json()) as { basis: { planId: string } };
    const recorded = await fetch('/contrast/api/v1/receipts', {
      method: 'POST',
      headers: { ...headers, 'Idempotency-Key': '6b0c9e1a-1f2d-4c3b-9a8e-000000000001' },
      body: JSON.stringify({ ...body, basedOnPlanId: basis.planId }),
    });
    expect(recorded.status).toBe(201);
    await user.click(button);
    const dialog = await screen.findByRole('dialog');
    const why = await within(dialog).findByTestId('receipt-why-not');
    expect(why.textContent).toMatch(
      /^This shipment was received at \d\d:\d\d EST\. A shipment is received once in a workspace; the board already counts it\.$/,
    );
    expect(
      [...within(dialog).getByTestId('receipt-why-not-ids').querySelectorAll('li')].map(
        (li) => li.textContent,
      ),
    ).toEqual(['Receipt: rc-1-1']);
  });

  it('asks again with the same key and body when the answer was lost, and shows the one receipt', async () => {
    const { user, calls } = show({ receipt: 'lost' });
    const dialog = await openDialog(user);
    await choose(user, dialog, '31', 'Dec', '2028');
    await user.click(within(dialog).getByTestId('receipt-see'));
    await within(dialog).findByTestId('receipt-preview');
    await user.click(within(dialog).getByTestId('receipt-record'));
    expect(await screen.findByTestId('receipt-recorded', {}, { timeout: 4000 })).toHaveTextContent('rc-1-1');
    const posts = receiptPosts(calls);
    expect(posts).toHaveLength(2);
    expect(posts[1].headers.get('Idempotency-Key')).toBe(posts[0].headers.get('Idempotency-Key'));
    expect(await posts[1].text()).toBe(await posts[0].text());
  });

  it('tries a busy workspace once more with the same key after a second, then says it is busy', async () => {
    const { user, calls } = show({ receipt: 'busy' });
    const dialog = await openDialog(user);
    await choose(user, dialog, '31', 'Dec', '2028');
    await user.click(within(dialog).getByTestId('receipt-see'));
    await within(dialog).findByTestId('receipt-preview');
    await user.click(within(dialog).getByTestId('receipt-record'));
    expect(await within(dialog).findByTestId('receipt-refusal', {}, { timeout: 4000 })).toHaveTextContent(
      'The workspace is busy with another change; try again.',
    );
    const posts = receiptPosts(calls);
    expect(posts).toHaveLength(2);
    expect(posts[1].headers.get('Idempotency-Key')).toBe(posts[0].headers.get('Idempotency-Key'));
    // The next press is a new action with its own key, and records.
    await user.click(within(dialog).getByTestId('receipt-record'));
    await screen.findByTestId('receipt-recorded');
    const all = receiptPosts(calls);
    expect(all[2].headers.get('Idempotency-Key')).not.toBe(posts[0].headers.get('Idempotency-Key'));
  });

  it("says a visitor's changes are used up", async () => {
    const { user } = show({ receipt: 'quota' });
    const dialog = await openDialog(user);
    await choose(user, dialog, '31', 'Dec', '2028');
    await user.click(within(dialog).getByTestId('receipt-see'));
    await within(dialog).findByTestId('receipt-preview');
    await user.click(within(dialog).getByTestId('receipt-record'));
    expect(await within(dialog).findByTestId('receipt-refusal')).toHaveTextContent(
      'This demo workspace has reached its 100 changes. Reset it to start again.',
    );
  });
});

/** Watches the page for an element with this test id being added; `seen()` says whether one ever was. */
function watchFor(testId: string) {
  let found = document.querySelector(`[data-testid="${testId}"]`) !== null;
  const observer = new MutationObserver((records) => {
    for (const r of records)
      for (const n of r.addedNodes)
        if (
          n instanceof Element &&
          (n.getAttribute('data-testid') === testId || n.querySelector(`[data-testid="${testId}"]`))
        )
          found = true;
  });
  observer.observe(document.body, { childList: true, subtree: true });
  return {
    seen: () => found || document.querySelector(`[data-testid="${testId}"]`) !== null,
    stop: () => observer.disconnect(),
  };
}

/** Records the 117 packs of candy canes expiring on 31 Dec 2028 from the shortage view, as the judges' route does. */
async function recordA91(user: ReturnType<typeof userEvent.setup>) {
  const dialog = await openDialog(user);
  await choose(user, dialog, '31', 'Dec', '2028');
  await user.click(within(dialog).getByTestId('receipt-see'));
  await within(dialog).findByTestId('receipt-preview');
  await user.click(within(dialog).getByTestId('receipt-record'));
  return screen.findByTestId('receipt-recorded');
}

const NONE_DUE_NOW = new RegExp(`^Candy canes: still short for ${CANES_LATER} later orders\\.$`);

describe("the reader's own change is shown, never offered", () => {
  it('shows the state after a receipt recorded with no decision made, after the release, as the instance had it', async () => {
    // After the release of the orders due now, with the shortage's decision awaited and none made.
    const { user } = show({ startReleased: true });
    await screen.findByRole('group', { name: 'Decide' });
    // The state line is joined to the title while the decision is awaited; the Decide row asks for the decision.
    expect(screen.getByTestId('shortage-state-line').textContent).toBe('3 orders due now blocked.');
    expect(screen.getByTestId('shortage-title').textContent).toBe(
      'Candy canes: short. 3 orders due now blocked.',
    );
    const offered = watchFor('evidence-changed');
    await recordA91(user);
    await waitFor(() => expect(screen.getByTestId('shortage-state-line').textContent).toMatch(NONE_DUE_NOW));
    expect(screen.queryByTestId(`inbound-${A91}`)).toBeNull();
    expect(screen.getByTestId('received-here')).toHaveTextContent(
      'Prairie Crunch Snacks, 117 packs of candy canes',
    );
    // The new issue the receipt raised goes on to its own decision, offered here.
    await screen.findByRole('group', { name: 'Decide' }, { timeout: 5000 });
    expect(offered.seen()).toBe(false);
    expect(screen.queryByRole('button', { name: 'Refresh' })).toBeNull();
    offered.stop();
  });

  it('shows the state after a receipt recorded once the decision was made here', async () => {
    const { user } = show({ startReleased: true });
    const area = await screen.findByTestId('decision-area');
    await user.click(within(area).getByRole('radio', { name: /Ask the dock/ }));
    await user.click(within(area).getByRole('button', { name: 'Decide: ask the dock' }));
    await waitFor(() => expect(screen.getByTestId('decided-line')).toBeInTheDocument(), { timeout: 5000 });
    const offered = watchFor('evidence-changed');
    await recordA91(user);
    await waitFor(() => expect(screen.getByTestId('shortage-state-line').textContent).toMatch(NONE_DUE_NOW));
    expect(screen.getByTestId('previous-action').textContent).toMatch(
      /^Decided \d\d:\d\d [A-Z]+, before the receipt: ask the dock\.$/,
    );
    expect(screen.queryByTestId(`inbound-${A91}`)).toBeNull();
    await screen.findByRole('group', { name: 'Decide' }, { timeout: 5000 });
    expect(offered.seen()).toBe(false);
    offered.stop();
  });

  it('shows his own decision at once, saved, with nothing offered again', async () => {
    const { user } = show({ startReleased: true });
    const area = await screen.findByTestId('decision-area');
    const offered = watchFor('evidence-changed');
    await user.click(within(area).getByRole('radio', { name: /Ask the dock/ }));
    await user.click(within(area).getByRole('button', { name: 'Decide: ask the dock' }));
    await waitFor(() => expect(screen.getByTestId('decided-line')).toBeInTheDocument(), { timeout: 5000 });
    expect(screen.getByTestId('shortage-state-line').textContent).not.toMatch(/Decision needed/);
    expect(offered.seen()).toBe(false);
    offered.stop();
  });

  it('shows the state after his own release moved the evidence under the awaited decision', async () => {
    const { api, client, calls } = show();
    await screen.findByRole('group', { name: 'Decide' });
    const offered = watchFor('evidence-changed');
    const reads = () =>
      calls.filter((r) => r.method === 'GET' && r.url.endsWith(`/shortages/${EPISODE}`)).length;
    const before = reads();
    // The release he approved made a new plan: the awaited issue is replaced and the next one raised.
    act(() => {
      api.supersede();
      answerOwnAction(client, pressOwnAction(client, planPress()));
      afterReleaseChange(client);
    });
    // The shortage is read again at once; the next issue is raised and analysed, then offered for its own decision.
    await waitFor(() => expect(reads()).toBeGreaterThan(before));
    await waitFor(() => expect(screen.getByTestId('product-step-task')).not.toHaveTextContent('Replaced'));
    await screen.findByRole('group', { name: 'Decide' }, { timeout: 5000 });
    expect(offered.seen()).toBe(false);
    offered.stop();
  });

  it('still offers a change that came from elsewhere with "Refresh", after his own receipt as before it', async () => {
    const { user, api } = show({ startReleased: true });
    await screen.findByRole('group', { name: 'Decide' });
    await recordA91(user);
    await waitFor(() => expect(screen.getByTestId('shortage-state-line').textContent).toMatch(NONE_DUE_NOW));
    await screen.findByRole('group', { name: 'Decide' }, { timeout: 5000 });
    // The evidence moves under the new proposal from elsewhere: it is kept, read only, with "Refresh".
    api.supersede();
    expect(
      await screen.findByTestId('evidence-changed', {}, { timeout: (HELD_CHECK_SECONDS + 3) * 1000 }),
    ).toHaveTextContent('Evidence changed since this proposal');
    expect(screen.getByRole('button', { name: 'Refresh' })).toBeInTheDocument();
    expect(screen.queryByRole('group', { name: 'Decide' })).toBeNull();
  }, 20_000);
});

/**
 * The shortage's read held after the reader's own change, as a slow instance answers it: the change itself is answered
 * at once, and every read of the shortage asked after it waits until the test lets it through.
 */
function slowReadAfter() {
  let armed = false;
  const held = gate();
  return {
    arm: () => (armed = true),
    open: held.open,
    options: {
      answerDelayMs: (path: string, method: string) =>
        armed && method === 'GET' && path === `/shortages/${EPISODE}` ? held.closed : 0,
    } satisfies MockOptions,
  };
}

/** Every text the view shows from now on, one sample at each change of the page. */
function sampleView() {
  const samples: string[] = [];
  const take = () => samples.push(document.querySelector('.sh-panel')?.textContent ?? '');
  const observer = new MutationObserver(take);
  observer.observe(document.body, { childList: true, subtree: true, characterData: true });
  return { samples, stop: () => observer.disconnect() };
}

/** Sentences of the state before the receipt: the 3 due now blocked, the 117 still expected, the old effect. */
const OLD_STATE = [
  /3 (orders )?due now blocked/,
  /Still short/,
  /If it is received: 104 more/,
  /Today or overdue3/,
];

describe('the state before his own change is never shown as current', () => {
  for (const decidedFirst of [false, true])
    it(`shows his receipt and "Planning again." until the state after it is read${decidedFirst ? ', after his decision' : ''}`, async () => {
      const slow = slowReadAfter();
      const { user } = show({ startReleased: true, ...slow.options });
      const area = await screen.findByTestId('decision-area');
      if (decidedFirst) {
        await user.click(within(area).getByRole('radio', { name: /Ask the dock/ }));
        await user.click(within(area).getByRole('button', { name: 'Decide: ask the dock' }));
        await waitFor(() => expect(screen.getByTestId('decided-line')).toBeInTheDocument(), {
          timeout: 5000,
        });
        expect(screen.getByTestId('shortage-state-line').textContent).toBe('3 orders due now blocked.');
      } else await screen.findByRole('group', { name: 'Decide' });
      slow.arm();
      const view = sampleView();
      await recordA91(user);
      // The read after the receipt is held: the view shows the confirmation and "Planning again.", and nothing else of
      // the state before, for as long as the read takes.
      const planning = await screen.findByTestId('shortage-planning');
      expect(planning).toHaveTextContent(/^Planning again\.$/);
      await new Promise((done) => setTimeout(done, 300));
      const section = document.querySelector('.sh-panel')!;
      expect(section.textContent).toContain('Receipt: rc-');
      for (const old of OLD_STATE) expect(section.textContent).not.toMatch(old);
      expect(screen.queryByTestId('shortage-state-line')).toBeNull();
      expect(screen.queryByTestId(`inbound-${A91}`)).toBeNull();
      expect(screen.queryByTestId('decision-area')).toBeNull();
      // The read answers: the state after the receipt, and "Planning again." is gone.
      slow.open();
      await waitFor(() =>
        expect(screen.getByTestId('shortage-state-line').textContent).toMatch(NONE_DUE_NOW),
      );
      expect(screen.queryByTestId('shortage-planning')).toBeNull();
      view.stop();
      // From the confirmation on, no sample showed a sentence of the state before.
      const fromConfirmation = view.samples.slice(view.samples.findIndex((t) => t.includes('Receipt: rc-')));
      expect(fromConfirmation.length).toBeGreaterThan(0);
      for (const text of fromConfirmation) for (const old of OLD_STATE) expect(text).not.toMatch(old);
    }, 20_000);

  it('shows his decision saving, and not "Decision needed.", until the shortage is read after it', async () => {
    const slow = slowReadAfter();
    const { user } = show({ startReleased: true, ...slow.options });
    const area = await screen.findByTestId('decision-area');
    // While the decision is awaited the state line is joined to the title, with no "Decision needed.".
    expect(screen.getByTestId('shortage-state-line').textContent).toBe('3 orders due now blocked.');
    slow.arm();
    const view = sampleView();
    await user.click(within(area).getByRole('radio', { name: /Ask the dock/ }));
    await user.click(within(area).getByRole('button', { name: 'Decide: ask the dock' }));
    await waitFor(() =>
      expect(screen.getByTestId('decision-area')).toHaveTextContent('Saving your decision'),
    );
    await new Promise((done) => setTimeout(done, 300));
    // The page holds his choice from its answer: the state line says it is being saved, before any read after it.
    expect(screen.getByTestId('shortage-state-line').textContent).toBe(
      'Candy canes short: 3 due now blocked. Saving the decision in Supply Chain Orchestrator.',
    );
    expect(screen.queryByTestId('fix-decide')).toBeNull();
    slow.open();
    await waitFor(() => expect(screen.getByTestId('decided-line')).toBeInTheDocument(), { timeout: 5000 });
    view.stop();
    // From the decision's answer (the state line says it is being saved) to the read after it and beyond, "Decision
    // needed." is never shown, nor the product's step that waits for the decision.
    const answered = view.samples.findIndex((t) =>
      t.includes('Saving the decision in Supply Chain Orchestrator.'),
    );
    expect(answered).toBeGreaterThan(-1);
    for (const text of view.samples.slice(answered))
      expect(text).not.toMatch(/Decision needed\.|waiting for the decision/);
  }, 20_000);
});

describe('a receipt that closes the shortage it was recorded from', () => {
  afterEach(() => {
    vi.unstubAllGlobals();
  });

  it('says the shortage is closed, offers the way back to the board, and asks for it no more', async () => {
    const { user } = show({ startReleased: true });
    // The plan made with this receipt has no such shortage: its read answers 404, as the application's does.
    let recordedHere = false;
    let goneAsked = 0;
    const mocked = globalThis.fetch;
    vi.stubGlobal('fetch', async (input: RequestInfo | URL, init?: RequestInit) => {
      const address = typeof input === 'string' || input instanceof URL ? String(input) : input.url;
      const path = new URL(address, 'http://localhost').pathname;
      const method = init?.method ?? (input instanceof Request ? input.method : 'GET');
      if (recordedHere && method === 'GET' && path.endsWith(`/shortages/${EPISODE}`)) {
        goneAsked += 1;
        return new Response(
          JSON.stringify({
            code: 'not_found',
            message: 'No shortage has this id in this workspace.',
            correlationId: 'c-closed',
          }),
          { status: 404, headers: { 'Content-Type': 'application/json' } },
        );
      }
      const answer = await mocked(input, init);
      if (method === 'POST' && path.endsWith('/receipts') && answer.status === 201) recordedHere = true;
      return answer;
    });
    const dialog = await openDialog(user);
    await choose(user, dialog, '31', 'Dec', '2026');
    await user.click(within(dialog).getByTestId('receipt-see'));
    const preview = await within(dialog).findByTestId('receipt-preview');
    expect(preview).toHaveTextContent('The candy-cane shortage would close');
    await user.click(within(dialog).getByTestId('receipt-record'));
    await screen.findByTestId('receipt-recorded');
    const closed = await screen.findByTestId('shortage-closed', {}, { timeout: 10_000 });
    expect(closed).toHaveTextContent(
      'This receipt closed the candy-cane shortage: no order is short of candy canes now.',
    );
    expect(screen.getByRole('heading', { level: 3 })).toHaveTextContent('Candy canes: no longer short');
    expect(screen.queryByText('Candy canes: short')).toBeNull();
    expect(screen.queryByTestId('shortage-planning')).toBeNull();
    expect(screen.queryByTestId('shortage-not-read-again')).toBeNull();
    // One way back to the board: the green box's, named by what can be released there now.
    expect(screen.queryByTestId('shortage-closed-back')).toBeNull();
    expect(screen.getByTestId('receipt-back-to-board')).toHaveAttribute('href', '#/');
    expect(screen.getByTestId('receipt-back-to-board')).toHaveTextContent(/^Back to the board/);
    // The good news is not drawn in the warning's colour.
    expect(screen.getByRole('heading', { level: 3 })).toHaveClass('sh-title-closed');
    // Nothing asks for the shortage again, from the receipt's answer on: the view is drawn from that answer, and two of
    // the view's periods pass with no read of it.
    expect(goneAsked).toBe(0);
    await act(() => new Promise((done) => setTimeout(done, (HELD_CHECK_SECONDS * 2 + 1) * 1000)));
    expect(goneAsked).toBe(0);
  }, 40_000);
});

describe("the confirmation's first line", () => {
  const change = (gainedDueNow: number, short: number) =>
    ({
      gainedDueNow,
      after: { dueNow: { orders: 3, ready: 3 - short, released: 0, short, noLastingStock: 0 } },
    }) as never;
  it('says what the receipt did for the orders due now, in each case', () => {
    expect(H.dueNowLead(change(3, 0))).toBe(
      'The 3 orders due now that were short can be packed now; none due now is short.',
    );
    expect(H.dueNowLead(change(1, 2))).toBe(
      'The order due now that was short can be packed now; 2 orders due now are still short.',
    );
    expect(H.dueNowLead(change(0, 1))).toBe(
      'No further order due now became ready: 1 order due now is still short.',
    );
    expect(H.dueNowLead(change(0, 0))).toBe(
      'No order due now was short: the orders due now are as they were.',
    );
  });
});

describe("the tour's card in the form", () => {
  it("names the next press here in the buttons' own words, step by step", () => {
    const base = { recording: false, record: null, filled: false, sample: true };
    expect(tourWordsOf(base)).toEqual({
      say: 'Press Read a delivery note, then Try the sample note: it fills in the quantity and the expiry date.',
      press: ['[data-testid="receipt-read-note"]', '[data-testid="receipt-sample-note"]'],
    });
    expect(tourWordsOf({ ...base, sample: false }).say).toBe(
      'Enter the expiry date printed on the packs, then press See what this changes.',
    );
    expect(tourWordsOf({ ...base, filled: true })).toEqual({
      say: 'Check the expiry date, then press See what this changes. Nothing is recorded yet.',
      press: ['[data-testid="receipt-see"]'],
    });
    expect(tourWordsOf({ ...base, record: 'Record receipt' })).toEqual({
      say: 'This is what the receipt changes. Press Record receipt to record it.',
      press: ['[data-testid="receipt-record"]'],
    });
    expect(tourWordsOf({ ...base, recording: true, record: 'Record receipt' }).say).toBe(
      'The receipt is being recorded.',
    );
    // Each within a card's word budget.
    for (const w of [
      H.TOUR_FROM_NOTE,
      H.TOUR_TYPE_DATE,
      H.TOUR_SEE,
      H.tourRecord('Record anyway'),
      H.TOUR_RECORDING,
    ])
      expect(w.split(/\s+/).length).toBeLessThanOrEqual(25);
  });
});

describe('after the receipt settles', () => {
  it("draws the title in the page's ink once the receipt leaves only later orders short", async () => {
    const { user } = show({ startState: 'decided', startReleased: true });
    const title = await screen.findByTestId('shortage-title');
    // Before the receipt the title keeps the short state's colour.
    expect(title).not.toHaveClass('sh-title-ink');
    const dialog = await openDialog(user);
    await choose(user, dialog, '31', 'Dec', '2028');
    await user.click(within(dialog).getByTestId('receipt-see'));
    await within(dialog).findByTestId('receipt-preview');
    await user.click(within(dialog).getByTestId('receipt-record'));
    await screen.findByTestId('receipt-recorded');
    await waitFor(() =>
      expect(screen.getByTestId('shortage-state-line').textContent).toBe(
        `Candy canes: still short for ${CANES_LATER} later orders.`,
      ),
    );
    expect(screen.getByTestId('shortage-title')).toHaveClass('sh-title', 'sh-title-ink');
    expect(screen.getByTestId('shortage-title')).not.toHaveClass('sh-title-closed');
    // The title follows the receipt: no order due now is short.
    expect(screen.getByTestId('shortage-title')).toHaveTextContent(/^Candy canes: none short due now$/);
    expect(screen.queryByText('Candy canes: short')).toBeNull();
    // The way back to the board, to release the orders the receipt made ready, is the filled button.
    expect(screen.getByTestId('receipt-back-to-board')).toHaveTextContent(
      /^Back to the board to release [\d,]+ orders? due now$/,
    );
    expect(screen.getByTestId('receipt-back-to-board')).toHaveAttribute('data-variant', 'filled');
    // The class draws the title in the body's colour, never the short state's.
    const shortageCss = readFileSync(join(process.cwd(), 'src/panels/shortage/shortage.css'), 'utf8');
    expect(shortageCss).toMatch(/\.sh-title\.sh-title-ink\s*\{\s*color:\s*var\(--mantine-color-text\);/);
  });

  it('keeps the ids behind Details and says the shortage is left for later orders, with no decision asked for', async () => {
    const { user } = show({ startState: 'decided', startReleased: true });
    const dialog = await openDialog(user);
    await choose(user, dialog, '31', 'Dec', '2028');
    await user.click(within(dialog).getByTestId('receipt-see'));
    await within(dialog).findByTestId('receipt-preview');
    await user.click(within(dialog).getByTestId('receipt-record'));
    const done = await screen.findByTestId('receipt-recorded');
    const line = within(done).getByTestId('receipt-recorded-line').textContent!;
    for (const id of ['rc-1-1', 'pl-1-3']) expect(line).not.toContain(id);
    expect(line).toMatch(/^Recorded at \d\d:\d\d EST: /);
    const ids = within(done).getByTestId('receipt-recorded-ids');
    expect(ids.tagName).toBe('DETAILS');
    expect([...ids.querySelectorAll('li')].map((li) => li.textContent)).toEqual([
      'Receipt: rc-1-1',
      'Plan: pl-1-3',
    ]);
    await waitFor(() =>
      expect(screen.getByTestId('shortage-state-line').textContent).toBe(
        `Candy canes: still short for ${CANES_LATER} later orders.`,
      ),
    );
    expect(screen.getByTestId('shortage-state-line').textContent).not.toMatch(/Decision needed/);
    const received = screen.getByTestId('received-here');
    for (const li of received.querySelectorAll('ul.sh-received li'))
      expect(li.textContent).not.toContain('rc-1-1');
    expect(
      [...within(received).getByTestId('received-here-ids').querySelectorAll('li')].map(
        (li) => li.textContent,
      ),
    ).toEqual(['Receipt: rc-1-1']);
  });
});
