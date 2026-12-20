// The states' marks on the board explain themselves: an order's pill to a pointer or a tap, the same note on its
// Why not? by keyboard and to a screen reader, and the due boxes' warning marks to a mouse, with no new tab stop and
// no request.
import { act, fireEvent, screen, waitFor, within } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { afterEach, describe, expect, it, vi } from 'vitest';
import * as W from '@/api/words';
import { renderPage } from '@/test/app';
import { rowMarkText, STATE_MEANING } from './markWords';

afterEach(() => {
  vi.unstubAllGlobals();
  window.location.hash = '';
  localStorage.clear();
});

const WAIT = 20_000;
if (!Element.prototype.scrollIntoView) Element.prototype.scrollIntoView = () => {};

const orders = () => screen.getByRole('region', { name: W.ORDERS });
const pillOf = (row: HTMLElement) => row.querySelector<HTMLElement>('.state-badge')!;
/** The elements of a row the Tab key stops at, in the document's order. */
const stops = (row: HTMLElement) =>
  [...row.querySelectorAll<HTMLElement>('a[href], button, input, select, [tabindex]')].filter(
    (el) => el.tabIndex >= 0 && !el.hasAttribute('disabled') && el.getAttribute('aria-hidden') !== 'true',
  );
/** A press that says it came from a finger (jsdom has no PointerEvent), as a phone's tap begins. */
function tap(el: HTMLElement) {
  const down = new MouseEvent('pointerdown', { bubbles: true });
  Object.defineProperty(down, 'pointerType', { value: 'touch' });
  fireEvent(el, down);
  fireEvent.mouseEnter(el);
  fireEvent.click(el);
}

describe("the states' marks on the board", () => {
  it("opens Lakeview's note from its row on hover, with no request, and closes it on Escape", async () => {
    const user = userEvent.setup();
    const { api, calls } = renderPage();
    const row = await screen.findByTestId('order-row-93', {}, { timeout: WAIT });
    const answer = api.rows().find((r) => r.position === 93)!;
    expect(answer.customerName).toBe('Lakeview Supermarket');
    const pill = pillOf(row);
    // The note is the same under both readings of the last day for a short order.
    const text = rowMarkText(answer, 'too_soon');
    expect(rowMarkText(answer, 'counts')).toBe(text);

    expect(pill).not.toHaveAttribute('tabindex');
    expect(pill).not.toHaveAttribute('aria-describedby');
    await waitFor(() => expect(screen.queryAllByRole('tooltip')).toHaveLength(0));
    const before = calls.length;
    fireEvent.mouseEnter(pill);
    const note = await screen.findByTestId('state-note-93');
    expect(note).toHaveTextContent(text);
    expect(note.textContent).toContain(`It needs ${answer.primaryBlocker!.needed} packs of candy canes`);
    expect(calls.length).toBe(before);
    await user.keyboard('{Escape}');
    await waitFor(() => expect(screen.queryByTestId('state-note-93')).toBeNull());
  }, 60_000);

  it("gives the same note on the row's Why not? by keyboard, as its description, names the store in it, and adds no tab stop", async () => {
    const user = userEvent.setup();
    const { api } = renderPage();
    const row = await screen.findByTestId('order-row-93', {}, { timeout: WAIT });
    const answer = api.rows().find((r) => r.position === 93)!;
    const text = rowMarkText(answer, 'too_soon');
    const whyNot = within(row).getByTestId('why-not-93');
    await waitFor(() => expect(whyNot).toHaveAccessibleDescription(text));
    // The store is in its name, after the visible words, so it is not said a second time in the description.
    expect(whyNot).toHaveAccessibleName(
      new RegExp(`^Why not\\? ${answer.customerName}, queue ${answer.position}`),
    );
    // The row's stops are today's: the store, its Start here, Why not? and See the shortage; the pill is none.
    expect(stops(row).map((el) => el.textContent?.trim())).toEqual([
      answer.customerName,
      W.START_HERE,
      W.WHY_NOT,
      W.SEE_THE_SHORTAGE,
    ]);
    expect(stops(row)).not.toContain(pillOf(row));
    act(() => within(row).getByTestId('start-here').focus());
    await user.tab();
    expect(whyNot).toHaveFocus();
    expect(await screen.findByTestId('why-not-note-93')).toHaveTextContent(text);
    await user.keyboard('{Escape}');
    await waitFor(() => expect(screen.queryByTestId('why-not-note-93')).toBeNull());
    expect(whyNot).toHaveFocus();
  }, 60_000);

  it("opens a ready order's note with the page's own definition of Ready, and its pill on a tap", async () => {
    const user = userEvent.setup();
    renderPage();
    await screen.findByTestId('order-row-93', {}, { timeout: WAIT });
    await user.click(within(orders()).getByRole('button', { name: W.SHOW_THEM }));
    const ready = await waitFor(() => {
      const found = orders().querySelector<HTMLElement>('tr[data-state="ready"]');
      expect(found).not.toBeNull();
      return found!;
    });
    const position = ready.dataset.testid!.slice('order-row-'.length);
    tap(pillOf(ready));
    expect(await screen.findByTestId(`state-note-${position}`)).toHaveTextContent(
      `Ready: ${W.READY_DEFINITION}`,
    );
  }, 60_000);

  it("explains a due box's warning marks to a mouse only, and describes the box with their sentences", async () => {
    renderPage();
    await screen.findByTestId('order-row-93', {}, { timeout: WAIT });
    const box = screen.getByTestId('due-card-due_now');
    const short = box.querySelector<HTMLElement>('.board-card-state[data-state="short"]')!;
    expect(short.textContent).toMatch(/\d+ short/);
    expect(short).not.toHaveAttribute('tabindex');
    expect(box).toHaveAccessibleDescription(expect.stringContaining(STATE_MEANING.short));
    expect(box).not.toHaveAccessibleDescription(expect.stringContaining(STATE_MEANING.ready));

    fireEvent.mouseEnter(short);
    expect(await screen.findByTestId('due-card-due_now-note-short')).toHaveTextContent(STATE_MEANING.short);
    fireEvent.mouseLeave(short);
    await waitFor(() => expect(screen.queryByTestId('due-card-due_now-note-short')).toBeNull());

    // A tap on the Later box's mark presses the box: its tab is shown, and no note opens.
    const later = screen.getByTestId('due-card-later');
    const lasting = later.querySelector<HTMLElement>('.board-card-state[data-state="no_lasting_stock"]')!;
    tap(lasting);
    await waitFor(
      () => expect(screen.getByTestId('due-card-later')).toHaveAttribute('aria-pressed', 'true'),
      { timeout: WAIT },
    );
    await new Promise((done) => setTimeout(done, 450));
    expect(screen.queryByTestId('due-card-later-note-no_lasting_stock')).toBeNull();
  }, 60_000);
});
