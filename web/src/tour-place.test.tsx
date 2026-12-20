// The tour is told where the reader is as the page works it out: a shortage's own address is the shortage view, an
// order's address (its "Why not?" open) is the board, every release's Packing list is one page, and any other address
// is itself. Left at a step, the card the header's button takes up is the one of that place: it stands there, with the
// words for that page, and the address stays; only from a page the step is not on does the tour go to the step's own.
// The board opens on its starting order, so the board's address may name that order.
import { screen, waitFor, within } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { afterEach, describe, expect, it } from 'vitest';
import { tourKey } from '@/kit/tour';
import { renderPage } from '@/test/app';
import {
  APPROVE_STEP,
  PACKING_CARD,
  RECEIPT_BOARD_CARD,
  RECEIPT_STEP,
  RECEIPT_TITLE_UNRELEASED,
  RECEIPT_VIEW_CARD,
  TOUR,
  TOUR_ROUTE,
  TOUR_TITLES,
} from '@/tour';

afterEach(() => {
  window.location.hash = '';
  localStorage.clear();
});

const WAIT = 20_000;
const EPISODE = 'se-1-PART001-1';
/** Lakeview Supermarket's order on the development mock, the order the tour follows. */
const LAKEVIEW = 'ee05a91c-f442-4a86-847b-0d0cd7c277d9';
const FIRST_STEP = `${TOUR.chapters[0].id}/${TOUR.chapters[0].steps[0].id}`;
/** The board's addresses: the board itself, or the board with an order selected, as it opens on its starting order. */
const BOARD = /^#\/(orders\/[^/]+)?$/;

/** The tour left at `step`: the header's button takes it up there, as on a visit after one that stopped there. */
function leftAt(step: string) {
  localStorage.setItem(
    tourKey(),
    JSON.stringify({ version: 1, route: TOUR_ROUTE, at: step, completed: [], dismissed: false }),
  );
}

/** The page opened at `hash`, the header's "Resume at step n" pressed, and the card it shows. */
async function resumeAt(hash: string, n: number, options: Parameters<typeof renderPage>[1] = {}) {
  const user = userEvent.setup();
  renderPage(hash, options);
  await user.click(await screen.findByRole('button', { name: `Resume at step ${n}` }, { timeout: WAIT }));
  return () => screen.findByRole('region', { name: 'Tour' }, { timeout: WAIT });
}

describe("the tour's place", () => {
  it("on the board, the seventh card is the board's, and the board stays", async () => {
    leftAt(RECEIPT_STEP);
    const card = await resumeAt('#/', 7);
    await waitFor(async () => expect(await card()).toHaveTextContent(RECEIPT_BOARD_CARD), { timeout: WAIT });
    expect(within(await card()).getByRole('heading', { name: RECEIPT_TITLE_UNRELEASED })).toBeInTheDocument();
    expect(window.location.hash).toMatch(BOARD);
  }, 60_000);

  it("on a shortage's own address, the seventh card is the shortage view's, and the view stays", async () => {
    leftAt(RECEIPT_STEP);
    const card = await resumeAt(`#/shortages/${EPISODE}`, 7);
    await waitFor(async () => expect(await card()).toHaveTextContent(RECEIPT_VIEW_CARD), { timeout: WAIT });
    expect(await card()).not.toHaveTextContent(RECEIPT_BOARD_CARD);
    expect(window.location.hash).toBe(`#/shortages/${EPISODE}`);
  }, 60_000);

  it("on an order's address, the first card stands there: it is the board, so the order stays selected", async () => {
    leftAt(FIRST_STEP);
    const card = await resumeAt(`#/orders/${LAKEVIEW}`, 1);
    expect(await within(await card()).findByRole('heading', { name: TOUR_TITLES[0] })).toBeInTheDocument();
    expect(window.location.hash).toBe(`#/orders/${LAKEVIEW}`);
  }, 60_000);

  it("on a release's Packing list, the sixth card is the Packing list's, and the list stays", async () => {
    leftAt(APPROVE_STEP);
    const card = await resumeAt('#/releases/rel-1-1/packing', 6, { startReleased: true });
    await waitFor(async () => expect(await card()).toHaveTextContent(PACKING_CARD), { timeout: WAIT });
    expect(window.location.hash).toBe('#/releases/rel-1-1/packing');
  }, 60_000);

  it("on another address, the tour goes to the step's own page: the first card on the board", async () => {
    leftAt(FIRST_STEP);
    const card = await resumeAt('#/tasks', 1);
    expect(await within(await card()).findByRole('heading', { name: TOUR_TITLES[0] })).toBeInTheDocument();
    await waitFor(() => expect(window.location.hash).toMatch(BOARD), { timeout: WAIT });
  }, 60_000);
});
