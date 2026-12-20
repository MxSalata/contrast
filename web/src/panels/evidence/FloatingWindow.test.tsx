import { readFileSync } from 'node:fs';
import { resolve } from 'node:path';
import { QueryClientProvider } from '@tanstack/react-query';
import { act, fireEvent, screen, waitFor, within } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { useEffect } from 'react';
import { afterEach, describe, expect, it, vi } from 'vitest';
import { renderPage } from '@/test/app';
import { renderUi } from '@/test/render';
import { axeViolations } from '@/test/a11y';
import { createQueryClient } from '@/api/hooks';
import type { BoardRow } from '@/api/types';
import { mockApi } from '@/devmock/testing';
import {
  FloatingWindow,
  forgetWindowPlace,
  keepInside,
  openingBox,
  REPLACED_MS,
  resized,
} from './FloatingWindow';
import { reference } from '@/devmock/reference';
import { TourProvider, useTour } from '@/kit/tour';
import { TOUR, TOUR_ROUTE } from '@/tour';

/** The window's name: the store, its queue position and its state, as its row shows them. */
const TITLE = /^Lakeview Supermarket · queue \d+ · Short$/;
/** The minimised window's tab: what it does, then the order it holds. */
const RESTORE = /^Restore Why not\? Lakeview Supermarket · queue \d+$/;

afterEach(() => {
  vi.unstubAllGlobals();
  window.location.hash = '';
  localStorage.clear();
  sessionStorage.clear();
  forgetWindowPlace();
});

/** The window's frame, whose style holds its place and size. */
const frame = () => screen.getByRole('dialog', { name: TITLE }).parentElement!;
const boxOf = (el: HTMLElement) => ({
  x: parseFloat(el.style.left),
  y: parseFloat(el.style.top),
  w: parseFloat(el.style.width),
  h: parseFloat(el.style.height),
});
/** The element the page is drawn in: inert while the window is the modal dialog. */
const root = () => screen.getByTestId('board-heading').closest('body > *')!;

/** The page with "Why not?" pressed on Lakeview Supermarket's row: the window open for it. */
async function openWhyNot() {
  const user = userEvent.setup();
  const view = renderPage();
  await screen.findByRole('link', { name: 'Lakeview Supermarket' });
  const order = view.api.reference.orders.find((o) => o.id === view.api.reference.demonstration.orderId)!;
  const button = screen.getByTestId(`why-not-${order.position}`);
  await user.click(button);
  const dialog = await screen.findByRole('dialog', { name: TITLE });
  return { user, button, dialog, view };
}

describe('where the window lies', () => {
  it('opens centred over most of the screen, never nearer than 40 px to a side', () => {
    // A large screen: 80% of its width and 85% of its height.
    expect(openingBox({ x: 2560, y: 1440 })).toEqual({ x: 256, y: 108, w: 2048, h: 1224 });
    expect(openingBox({ x: 1920, y: 1080 })).toEqual({ x: 192, y: 81, w: 1536, h: 918 });
    // A smaller one: at least 1120 by 820, within the screen less 40 px a side.
    expect(openingBox({ x: 1440, y: 900 })).toEqual({ x: 144, y: 40, w: 1152, h: 820 });
    expect(openingBox({ x: 1280, y: 800 })).toEqual({ x: 80, y: 40, w: 1120, h: 720 });
    for (const view of [
      { x: 1920, y: 1080 },
      { x: 2560, y: 1440 },
      { x: 3440, y: 1440 },
    ]) {
      const box = openingBox(view);
      expect((box.w * box.h) / (view.x * view.y), `${view.x} by ${view.y}`).toBeGreaterThan(0.6);
    }
  });

  it('keeps one boundary for opening, moving and resizing: the browser window less 16 px a side', () => {
    const view = { x: 1280, y: 800 };
    // Moved past every side, it stops 16 px from it.
    expect(keepInside({ x: -500, y: -500, w: 600, h: 400 }, view)).toEqual({ x: 16, y: 16, w: 600, h: 400 });
    expect(keepInside({ x: 5000, y: 5000, w: 600, h: 400 }, view)).toEqual({
      x: 664,
      y: 384,
      w: 600,
      h: 400,
    });
    // Never smaller than 480 by 320, never larger than the boundary.
    expect(keepInside({ x: 100, y: 100, w: 10, h: 10 }, view)).toEqual({ x: 100, y: 100, w: 480, h: 320 });
    expect(keepInside({ x: 0, y: 0, w: 9000, h: 9000 }, view)).toEqual({ x: 16, y: 16, w: 1248, h: 768 });
    // In a browser window smaller than that, the least size is the boundary itself.
    expect(keepInside({ x: 0, y: 0, w: 10, h: 10 }, { x: 400, y: 300 })).toEqual({
      x: 16,
      y: 16,
      w: 368,
      h: 268,
    });
    expect(openingBox({ x: 400, y: 300 })).toEqual({ x: 16, y: 16, w: 368, h: 268 });
  });

  it('resizes from its bottom right corner, keeping its top left corner while there is room', () => {
    const view = { x: 1280, y: 800 };
    const box = { x: 80, y: 40, w: 1120, h: 720 };
    expect(resized(box, 600, 400, view)).toEqual({ x: 80, y: 40, w: 600, h: 400 });
    expect(resized(box, 5000, 5000, view)).toEqual({ x: 80, y: 40, w: 1184, h: 744 });
    expect(resized(box, 0, 0, view)).toEqual({ x: 80, y: 40, w: 480, h: 320 });
  });
});

describe('the window as a modal dialog', () => {
  it('opens over a faded page, as a modal dialog with a clear frame, with the focus inside', async () => {
    const { dialog } = await openWhyNot();
    expect(dialog).toHaveAttribute('aria-modal', 'true');
    expect(screen.getByTestId('evidence-scrim')).toBeInTheDocument();
    expect(frame()).toHaveClass('evidence-modal');
    // jsdom's window is 1024 by 768: the window opens 40 px from each side.
    expect(boxOf(frame())).toEqual({ x: 40, y: 40, w: 944, h: 688 });
    expect(dialog).toContainElement(document.activeElement as HTMLElement);
    expect(document.activeElement).toBe(screen.getByTestId('evidence-heading'));
    // Everything else on the page is inert while it is open.
    expect(root()).toHaveAttribute('inert');
    expect(document.querySelector('.evidence-pointer')).toBeNull();
  });

  it('does nothing when the faded page is pressed: it neither closes nor minimises, and the focus stays', async () => {
    const { user, dialog } = await openWhyNot();
    const focused = document.activeElement;
    await user.click(screen.getByTestId('evidence-scrim'));
    expect(screen.getByRole('dialog', { name: TITLE })).toBe(dialog);
    expect(screen.queryByTestId('evidence-tab')).toBeNull();
    expect(document.activeElement).toBe(focused);
  });

  it('keeps the focus inside: Tab from its last control goes to its first, Shift+Tab the other way', async () => {
    const { dialog } = await openWhyNot();
    const grip = within(dialog).getByRole('button', { name: 'Resize the window' });
    const move = within(dialog).getByRole('button', { name: 'Move' });
    grip.focus();
    fireEvent.keyDown(grip, { key: 'Tab' });
    expect(move).toHaveFocus();
    fireEvent.keyDown(move, { key: 'Tab', shiftKey: true });
    expect(grip).toHaveFocus();
  });

  it("closes with Escape and with Close, gives the focus back to the row's button, and the page is usable again", async () => {
    const { user, button } = await openWhyNot();
    fireEvent.keyDown(screen.getByTestId('evidence-heading'), { key: 'Escape' });
    expect(screen.queryByRole('dialog')).toBeNull();
    expect(button).toHaveFocus();
    expect(root()).not.toHaveAttribute('inert');
    expect(screen.queryByTestId('evidence-scrim')).toBeNull();
    await user.click(button);
    await screen.findByRole('dialog', { name: TITLE });
    await user.click(screen.getByRole('button', { name: 'Close' }));
    expect(screen.queryByRole('dialog')).toBeNull();
    expect(button).toHaveFocus();
    expect(root()).not.toHaveAttribute('inert');
  });

  it("gives the focus back to the row's button when the page follows the close a frame later", async () => {
    const { button } = await openWhyNot();
    // As a browser does, an element inside an inert page refuses the focus.
    const focus = HTMLElement.prototype.focus;
    const refuse = vi.spyOn(HTMLElement.prototype, 'focus').mockImplementation(function (
      this: HTMLElement,
      options?: FocusOptions,
    ) {
      if (!this.closest('[inert]')) focus.call(this, options);
    });
    // The next frame comes before the page has followed the close to the board's address.
    vi.stubGlobal('requestAnimationFrame', (run: FrameRequestCallback) => {
      run(0);
      return 0;
    });
    try {
      fireEvent.keyDown(screen.getByTestId('evidence-heading'), { key: 'Escape' });
      await waitFor(() => expect(screen.queryByRole('dialog')).toBeNull());
      expect(root()).not.toHaveAttribute('inert');
      expect(button).toHaveFocus();
    } finally {
      refuse.mockRestore();
    }
  });

  it('tells Minimise from Close in their tooltips', async () => {
    await openWhyNot();
    expect(screen.getByRole('button', { name: 'Minimise' })).toHaveAccessibleDescription(
      'Minimise: keep this order at the bottom of the page',
    );
    expect(screen.getByRole('button', { name: 'Close' })).toBeInTheDocument();
  });

  it('moves within the boundary by its handle, with Alt and the arrow keys or the pointer', async () => {
    await openWhyNot();
    const handle = screen.getByRole('button', { name: 'Move' });
    fireEvent.keyDown(handle, { key: 'ArrowLeft', altKey: true });
    expect(boxOf(frame()).x).toBe(24);
    for (let i = 0; i < 30; i += 1)
      fireEvent.keyDown(handle, { key: 'ArrowUp', altKey: true, shiftKey: true });
    expect(boxOf(frame())).toEqual({ x: 24, y: 16, w: 944, h: 688 });
    vi.stubGlobal('PointerEvent', MouseEvent);
    const capture = vi.fn();
    Object.defineProperty(handle, 'setPointerCapture', { value: capture });
    fireEvent.pointerDown(handle, { button: 0, clientX: 100, clientY: 100 });
    expect(capture).toHaveBeenCalled();
    fireEvent.pointerMove(handle, { clientX: 140, clientY: 130 });
    expect(boxOf(frame())).toEqual({ x: 64, y: 46, w: 944, h: 688 });
    fireEvent.pointerMove(handle, { clientX: 4000, clientY: 4000 });
    expect(boxOf(frame())).toEqual({ x: 64, y: 64, w: 944, h: 688 });
    fireEvent.pointerUp(handle);
    fireEvent.pointerMove(handle, { clientX: 100, clientY: 100 });
    expect(boxOf(frame())).toEqual({ x: 64, y: 64, w: 944, h: 688 });
  });
});

describe('its size', () => {
  it('changes by keyboard on the grip, a named button, and the new size is said once the keys stop', async () => {
    await openWhyNot();
    const grip = screen.getByRole('button', { name: 'Resize the window' });
    expect(grip).toHaveAccessibleDescription(
      'Drag, or use the arrow keys: left and right change the width, up and down the height. Hold Shift for larger steps.',
    );
    const said = () => document.querySelector('.evidence-said')!;
    expect(said()).toHaveAttribute('role', 'status');
    grip.focus();
    fireEvent.keyDown(grip, { key: 'ArrowLeft' });
    expect(boxOf(frame())).toEqual({ x: 40, y: 40, w: 928, h: 688 });
    fireEvent.keyDown(grip, { key: 'ArrowUp', shiftKey: true });
    expect(boxOf(frame())).toEqual({ x: 40, y: 40, w: 928, h: 624 });
    // Not at every step: nothing is said while the keys go on.
    expect(said()).toHaveTextContent(/^$/);
    fireEvent.keyDown(grip, { key: 'ArrowRight', shiftKey: true });
    fireEvent.keyDown(grip, { key: 'ArrowDown' });
    expect(boxOf(frame())).toEqual({ x: 40, y: 40, w: 968, h: 640 });
    expect(said()).toHaveTextContent(/^$/);
    await waitFor(() => expect(said()).toHaveTextContent(/^The window is 968 by 640 pixels\.$/));
    // Up to the boundary and down to the least size, never past them.
    for (let i = 0; i < 40; i += 1) fireEvent.keyDown(grip, { key: 'ArrowRight', shiftKey: true });
    for (let i = 0; i < 40; i += 1) fireEvent.keyDown(grip, { key: 'ArrowDown', shiftKey: true });
    expect(boxOf(frame())).toEqual({ x: 40, y: 40, w: 968, h: 712 });
    for (let i = 0; i < 40; i += 1) fireEvent.keyDown(grip, { key: 'ArrowLeft', shiftKey: true });
    for (let i = 0; i < 40; i += 1) fireEvent.keyDown(grip, { key: 'ArrowUp', shiftKey: true });
    expect(boxOf(frame())).toEqual({ x: 40, y: 40, w: 480, h: 320 });
    expect(grip).toHaveFocus();
  });

  it('changes by pointer with the pointer captured, selects no text meanwhile, and ends on release, cancel or lost capture', async () => {
    await openWhyNot();
    vi.stubGlobal('PointerEvent', MouseEvent);
    const grip = screen.getByRole('button', { name: 'Resize the window' });
    const capture = vi.fn();
    Object.defineProperty(grip, 'setPointerCapture', { value: capture });
    for (const end of ['pointerUp', 'pointerCancel', 'lostPointerCapture'] as const) {
      const start = boxOf(frame());
      fireEvent.pointerDown(grip, { button: 0, clientX: 500, clientY: 500 });
      expect(capture).toHaveBeenCalled();
      expect(document.documentElement).toHaveClass('evidence-dragging');
      // The pointer has left the grip; the drag goes on.
      fireEvent.pointerMove(grip, { clientX: 400, clientY: 450 });
      expect(boxOf(frame())).toEqual({ ...start, w: start.w - 100, h: start.h - 50 });
      fireEvent[end](grip);
      expect(document.documentElement).not.toHaveClass('evidence-dragging');
      fireEvent.pointerMove(grip, { clientX: 100, clientY: 100 });
      expect(boxOf(frame())).toEqual({ ...start, w: start.w - 100, h: start.h - 50 });
    }
    await waitFor(() =>
      expect(document.querySelector('.evidence-said')).toHaveTextContent(
        /^The window is 644 by 538 pixels\.$/,
      ),
    );
  });

  it('keeps its size and place while the page is open, for the next order too, and comes back inside a smaller browser window', async () => {
    const { user, button, view } = await openWhyNot();
    const grip = screen.getByRole('button', { name: 'Resize the window' });
    fireEvent.keyDown(grip, { key: 'ArrowLeft', shiftKey: true });
    fireEvent.keyDown(screen.getByRole('button', { name: 'Move' }), { key: 'ArrowRight', altKey: true });
    const given = { x: 56, y: 40, w: 880, h: 688 };
    expect(boxOf(frame())).toEqual(given);
    await user.click(screen.getByRole('button', { name: 'Close' }));
    expect(button).toHaveFocus();
    const other = view.api.rows().find((r) => r.state === 'short' && r.position !== 93)!;
    await user.click(screen.getByTestId(`why-not-${other.position}`));
    const again = await screen.findByRole('dialog');
    expect(boxOf(again.parentElement!)).toEqual(given);
    // The browser's window narrows: the window is brought back inside it.
    vi.stubGlobal('innerWidth', 920);
    vi.stubGlobal('innerHeight', 600);
    act(() => void window.dispatchEvent(new Event('resize')));
    expect(boxOf(screen.getByRole('dialog').parentElement!)).toEqual({ x: 24, y: 16, w: 880, h: 568 });
  });
});

describe('ending a move or a resize', () => {
  it('leaves nothing behind when the window closes during a resize: no class on the page, no pointer held', async () => {
    await openWhyNot();
    vi.stubGlobal('PointerEvent', MouseEvent);
    const grip = screen.getByRole('button', { name: 'Resize the window' });
    const release = vi.fn();
    Object.defineProperty(grip, 'setPointerCapture', { value: vi.fn() });
    Object.defineProperty(grip, 'hasPointerCapture', { value: () => true });
    Object.defineProperty(grip, 'releasePointerCapture', { value: release });
    fireEvent.pointerDown(grip, { button: 0, clientX: 500, clientY: 500, pointerId: 7 });
    expect(document.documentElement).toHaveClass('evidence-dragging');
    // Escape before the pointer is released: the grip leaves the page with the window, and no event of its own ends it.
    fireEvent.keyDown(screen.getByTestId('evidence-heading'), { key: 'Escape' });
    expect(screen.queryByRole('dialog')).toBeNull();
    expect(document.documentElement).not.toHaveClass('evidence-dragging');
    expect(release).toHaveBeenCalled();
  });

  it('leaves nothing behind when the window is minimised during a resize or a move', async () => {
    const { user } = await openWhyNot();
    vi.stubGlobal('PointerEvent', MouseEvent);
    const grip = screen.getByRole('button', { name: 'Resize the window' });
    Object.defineProperty(grip, 'setPointerCapture', { value: vi.fn() });
    fireEvent.pointerDown(grip, { button: 0, clientX: 500, clientY: 500 });
    expect(document.documentElement).toHaveClass('evidence-dragging');
    fireEvent.keyDown(screen.getByTestId('evidence-heading'), { key: 'm', altKey: true });
    expect(screen.getByTestId('evidence-tab')).toBeInTheDocument();
    expect(document.documentElement).not.toHaveClass('evidence-dragging');
    // Restored, the window keeps the size it had: the resize did not go on while it was a tab.
    await user.click(screen.getByRole('button', { name: RESTORE }));
    const handle = screen.getByRole('button', { name: 'Move' });
    Object.defineProperty(handle, 'setPointerCapture', { value: vi.fn() });
    fireEvent.pointerDown(handle, { button: 0, clientX: 100, clientY: 100 });
    expect(document.documentElement).toHaveClass('evidence-dragging');
    fireEvent.keyDown(screen.getByTestId('evidence-heading'), { key: 'm', altKey: true });
    expect(document.documentElement).not.toHaveClass('evidence-dragging');
  });
});

describe('its title bar', () => {
  it('moves the window as its move control does, wherever it is not a button, and selects no text', async () => {
    await openWhyNot();
    vi.stubGlobal('PointerEvent', MouseEvent);
    const bar = screen.getByTestId('evidence-title-bar');
    expect(bar).toHaveClass('evidence-window-head-movable');
    const capture = vi.fn();
    Object.defineProperty(bar, 'setPointerCapture', { value: capture });
    const start = boxOf(frame());
    // On the window's name.
    fireEvent.pointerDown(within(bar).getByText('Lakeview Supermarket'), {
      button: 0,
      clientX: 300,
      clientY: 60,
    });
    expect(capture).toHaveBeenCalled();
    expect(document.documentElement).toHaveClass('evidence-dragging');
    fireEvent.pointerMove(bar, { clientX: 280, clientY: 50 });
    expect(boxOf(frame())).toEqual({ ...start, x: start.x - 20, y: start.y - 10 });
    fireEvent.pointerUp(bar);
    expect(document.documentElement).not.toHaveClass('evidence-dragging');
    const moved = boxOf(frame());
    fireEvent.pointerMove(bar, { clientX: 600, clientY: 400 });
    expect(boxOf(frame())).toEqual(moved);
    // A press on one of its buttons moves nothing.
    fireEvent.pointerDown(within(bar).getByRole('button', { name: 'Minimise' }), {
      button: 0,
      clientX: 900,
      clientY: 60,
    });
    expect(document.documentElement).not.toHaveClass('evidence-dragging');
    // Its tooltip names the title bar.
    expect(screen.getByRole('button', { name: 'Move' })).toHaveAccessibleDescription(
      'Drag the title bar to move the window, or use Alt and the arrow keys. Hold Shift for larger steps.',
    );
    const css = readFileSync(resolve(process.cwd(), 'src/panels/evidence/window.css'), 'utf8');
    expect(css).toMatch(/\.evidence-window-head-movable \{[^}]*cursor: move;[^}]*user-select: none;/);
    // The bar takes the slate surface and grey rule of the page's other windows, not a tint of the brand's orange.
    const head = css.slice(css.indexOf('.evidence-modal .evidence-window-head {'));
    expect(head.slice(0, head.indexOf('}'))).toMatch(
      /background: var\(--mantine-color-body\);\s+border-bottom: 1px solid var\(--mantine-color-default-border\);/,
    );
  });

  it('says for a few seconds which order it showed before, once another order takes its place', async () => {
    const { user, view } = await openWhyNot();
    await user.click(screen.getByRole('button', { name: 'Minimise' }));
    expect(screen.getByTestId('evidence-tab')).toBeInTheDocument();
    const other = view.api.rows().find((r) => r.state === 'short' && r.position !== 93)!;
    await user.click(screen.getByTestId(`why-not-${other.position}`));
    const dialog = await screen.findByRole('dialog', { name: new RegExp(` · queue ${other.position} · `) });
    const note = within(dialog).getByTestId('evidence-replaced');
    expect(note).toHaveAttribute('role', 'status');
    expect(note).toHaveTextContent(/^Replaced Lakeview Supermarket · queue 93$/);
    await waitFor(() => expect(note).toHaveTextContent(/^$/), { timeout: REPLACED_MS + 2000 });
  }, 20_000);

  it("says nothing on a visit's first window, opened by a press on a store the address does not select", async () => {
    const user = userEvent.setup();
    const { api } = renderPage();
    await screen.findByRole('link', { name: 'Lakeview Supermarket' });
    const ready = api
      .rows()
      .find((r) => r.state === 'ready' && r.position > api.reference.caneRunOut.runOutPosition)!;
    await user.click(
      within(screen.getByTestId(`order-row-${ready.position}`)).getByRole('link', {
        name: ready.customerName,
      }),
    );
    const first = await screen.findByRole('dialog', {
      name: new RegExp(` · queue ${ready.position} · Ready$`),
    });
    expect(within(first).getByTestId('evidence-replaced')).toHaveTextContent(/^$/);
    // Closed, no window shows an order: the next press opens a new window, which replaces nothing either.
    await user.click(screen.getByRole('button', { name: 'Close' }));
    const other = api.rows().find((r) => r.state === 'short' && r.position !== 93)!;
    await user.click(screen.getByTestId(`why-not-${other.position}`));
    const next = await screen.findByRole('dialog', { name: new RegExp(` · queue ${other.position} · `) });
    expect(within(next).getByTestId('evidence-replaced')).toHaveTextContent(/^$/);
  });

  it('names the order the window showed when another order takes its place while it is open', async () => {
    vi.stubGlobal('innerWidth', 899);
    const { user, view } = await openWhyNot();
    // On a phone the window is a sheet and the board stays usable beside it.
    expect(screen.queryByTestId('evidence-tab')).toBeNull();
    const other = view.api.rows().find((r) => r.state === 'short' && r.position !== 93)!;
    await user.click(screen.getByTestId(`why-not-${other.position}`));
    const dialog = await screen.findByRole('dialog', { name: new RegExp(` · queue ${other.position} · `) });
    expect(within(dialog).getByTestId('evidence-replaced').textContent).toBe(
      'Replaced Lakeview Supermarket · queue 93',
    );
  });

  it('names the order a first window really showed once a later press replaces it while minimised', async () => {
    const user = userEvent.setup();
    const { api } = renderPage();
    await screen.findByRole('link', { name: 'Lakeview Supermarket' });
    const ready = api
      .rows()
      .find((r) => r.state === 'ready' && r.position > api.reference.caneRunOut.runOutPosition)!;
    await user.click(
      within(screen.getByTestId(`order-row-${ready.position}`)).getByRole('link', {
        name: ready.customerName,
      }),
    );
    await screen.findByRole('dialog', { name: new RegExp(` · queue ${ready.position} · Ready$`) });
    await user.click(screen.getByRole('button', { name: 'Minimise' }));
    const tab = screen.getByTestId('evidence-tab');
    expect(within(tab).getByRole('button', { name: /^Restore the order's window/ })).toHaveAccessibleName(
      `Restore the order's window ${ready.customerName} · queue ${ready.position}`,
    );
    const other = api.rows().find((r) => r.state === 'short' && r.position !== 93)!;
    await user.click(screen.getByTestId(`why-not-${other.position}`));
    const dialog = await screen.findByRole('dialog', { name: new RegExp(` · queue ${other.position} · `) });
    expect(within(dialog).getByTestId('evidence-replaced').textContent).toBe(
      `Replaced ${ready.customerName} · queue ${ready.position}`,
    );
  });

  it('says nothing when the order it shows is pressed again, by its store name or its Why not?', async () => {
    const { user, button } = await openWhyNot();
    await user.click(screen.getByRole('button', { name: 'Minimise' }));
    await user.click(button);
    const dialog = await screen.findByRole('dialog', { name: TITLE });
    expect(within(dialog).getByTestId('evidence-replaced')).toHaveTextContent(/^$/);
    await user.click(screen.getByRole('button', { name: 'Minimise' }));
    await user.click(screen.getByRole('link', { name: 'Lakeview Supermarket' }));
    expect(
      within(await screen.findByRole('dialog', { name: TITLE })).getByTestId('evidence-replaced'),
    ).toHaveTextContent(/^$/);
  });

  it("says nothing on a window opened from an order's address, and names that order once another replaces it", async () => {
    const user = userEvent.setup();
    const { api } = renderPage(`#/orders/${reference().demonstration.orderId}`);
    const dialog = await screen.findByRole('dialog', { name: TITLE });
    expect(within(dialog).getByTestId('evidence-replaced')).toHaveTextContent(/^$/);
    await user.click(screen.getByRole('button', { name: 'Minimise' }));
    const other = api.rows().find((r) => r.state === 'short' && r.position !== 93)!;
    await user.click(await screen.findByTestId(`why-not-${other.position}`));
    const next = await screen.findByRole('dialog', { name: new RegExp(` · queue ${other.position} · `) });
    expect(within(next).getByTestId('evidence-replaced').textContent).toBe(
      'Replaced Lakeview Supermarket · queue 93',
    );
  });

  describe('as the page draws it, one step at a time', () => {
    // A browser draws a press in two steps: first the window opens, still on the order selected before, then the
    // address moves to the pressed order.
    const draw = (row: BoardRow, request: number, client = createQueryClient()) => (
      <QueryClientProvider client={client}>
        <TourProvider tour={TOUR} welcomeTitle="Tour" autoWelcome={false} location="/">
          <FloatingWindow
            orderId={row.orderId}
            row={row}
            request={request}
            revealRow={() => {}}
            onClose={() => {}}
          >
            <p>{row.customerName}</p>
          </FloatingWindow>
        </TourProvider>
      </QueryClientProvider>
    );
    const orders = () => {
      const { api } = mockApi();
      const rows = api.rows();
      return {
        before: rows.find((r) => r.position === 93)!,
        pressed: rows.find((r) => r.state === 'ready')!,
        client: createQueryClient(),
      };
    };

    it('says nothing when a press opens it on the order selected before and the pressed order then lands', () => {
      const { before, pressed, client } = orders();
      const view = renderUi(draw(before, 1, client));
      view.rerender(draw(pressed, 1, client));
      expect(screen.getByTestId('evidence-replaced')).toHaveTextContent(/^$/);
    });

    it('names the order it showed when a later press lands another order', () => {
      const { before, pressed, client } = orders();
      const view = renderUi(draw(before, 1, client));
      view.rerender(draw(before, 2, client));
      view.rerender(draw(pressed, 2, client));
      expect(screen.getByTestId('evidence-replaced').textContent).toBe(
        'Replaced Lakeview Supermarket · queue 93',
      );
    });

    it('names the order an address opened it on when the address moves to another order', () => {
      const { before, pressed, client } = orders();
      const view = renderUi(draw(before, 0, client));
      view.rerender(draw(pressed, 0, client));
      expect(screen.getByTestId('evidence-replaced').textContent).toBe(
        'Replaced Lakeview Supermarket · queue 93',
      );
    });
  });

  it("draws the header's controls as unavailable while the window is the modal dialog", () => {
    const css = readFileSync(resolve(process.cwd(), 'src/panels/evidence/window.css'), 'utf8');
    expect(css).toMatch(
      /html:has\(\.evidence-modal\) \.app-header :is\(button, a, input, select\) \{\s*opacity: 0\.4;/,
    );
  });
});

describe('minimised', () => {
  it('leaves a tab at the bottom right that restores the window as it was, and the page is usable meanwhile', async () => {
    const { user } = await openWhyNot();
    fireEvent.keyDown(screen.getByRole('button', { name: 'Move' }), { key: 'ArrowDown', altKey: true });
    const before = boxOf(frame());
    await user.click(screen.getByRole('button', { name: 'Minimise' }));
    expect(screen.queryByRole('dialog')).toBeNull();
    expect(screen.queryByTestId('evidence-scrim')).toBeNull();
    expect(root()).not.toHaveAttribute('inert');
    expect(document.documentElement).toHaveClass('evidence-tab-shown');
    const tab = screen.getByTestId('evidence-tab');
    const restore = within(tab).getByRole('button', { name: RESTORE });
    await waitFor(() => expect(restore).toHaveFocus());
    // Its Close stands beside the main button, not inside it.
    const close = within(tab).getByRole('button', { name: 'Close' });
    expect(restore).not.toContainElement(close);
    // Escape leaves it minimised.
    fireEvent.keyDown(restore, { key: 'Escape' });
    expect(screen.getByRole('button', { name: RESTORE })).toBeInTheDocument();
    await user.click(restore);
    const dialog = screen.getByRole('dialog', { name: TITLE });
    expect(dialog).toHaveAttribute('aria-modal', 'true');
    expect(boxOf(frame())).toEqual(before);
    expect(screen.getByTestId('evidence-scrim')).toBeInTheDocument();
    expect(root()).toHaveAttribute('inert');
    await waitFor(() => expect(dialog).toContainElement(document.activeElement as HTMLElement));
    expect(document.documentElement).not.toHaveClass('evidence-tab-shown');
  });

  it("is closed by the tab's Close, which gives the focus back to the row's button", async () => {
    const { user, button } = await openWhyNot();
    await user.click(screen.getByRole('button', { name: 'Minimise' }));
    await user.click(within(screen.getByTestId('evidence-tab')).getByRole('button', { name: 'Close' }));
    expect(screen.queryByTestId('evidence-tab')).toBeNull();
    expect(screen.queryByRole('dialog')).toBeNull();
    expect(button).toHaveFocus();
    expect(document.documentElement).not.toHaveClass('evidence-tab-shown');
  });

  it('minimises from the content with Alt+M, F6 goes from the board to the tab, and Enter restores', async () => {
    const user = userEvent.setup();
    renderPage();
    await user.click(await screen.findByRole('link', { name: 'Lakeview Supermarket' }));
    const heading = await screen.findByTestId('evidence-heading');
    heading.focus();
    const position = frame().style.cssText;
    fireEvent.keyDown(heading, { key: 'm', altKey: true });
    const restore = await screen.findByRole('button', { name: RESTORE });
    await waitFor(() => expect(restore).toHaveFocus());
    const link = screen.getByRole('link', { name: 'Lakeview Supermarket' });
    link.focus();
    fireEvent.keyDown(link, { key: 'F6' });
    expect(restore).toHaveFocus();
    await user.keyboard('{Enter}');
    expect(frame().style.cssText).toBe(position);
  });

  it('keeps the tab inside the screen on a phone, where the window is a sheet without a move control', async () => {
    vi.stubGlobal('innerWidth', 899);
    const user = userEvent.setup();
    renderPage();
    await user.click(await screen.findByRole('link', { name: 'Lakeview Supermarket' }));
    const dialog = await screen.findByRole('dialog', { name: TITLE });
    expect(dialog.parentElement).toHaveClass('evidence-sheet');
    expect(dialog).toHaveAttribute('aria-modal', 'false');
    expect(screen.queryByTestId('evidence-scrim')).toBeNull();
    expect(screen.queryByRole('button', { name: 'Move' })).toBeNull();
    await user.click(screen.getByRole('button', { name: 'Minimise' }));
    expect(screen.getByRole('button', { name: RESTORE })).toBeInTheDocument();
    const css = readFileSync(resolve(process.cwd(), 'src/panels/evidence/window.css'), 'utf8');
    expect(css).toMatch(
      /@media \(max-width: 899px\) \{[^@]*\.evidence-window\.evidence-minimised \{\s*inset: auto 8px 8px 8px;\s*\}/,
    );
  });
});

it('keeps the tour target inside the accessible window', async () => {
  renderPage();
  await userEvent.click(await screen.findByRole('link', { name: 'Lakeview Supermarket' }));
  await waitFor(() => expect(screen.getByRole('dialog')).toHaveAccessibleName(TITLE));
  expect(screen.getByRole('dialog').querySelector('[data-kit-tour="evidence"]')).not.toBeNull();
  expect(await axeViolations()).toEqual([]);
});

it("draws the minimised tab's focus ring inside each of its buttons, where the tab's clipping cannot hide it", () => {
  // Read as a file: the tests' build hands a style sheet's import nothing.
  const css = readFileSync(resolve(process.cwd(), 'src/panels/evidence/window.css'), 'utf8');
  expect(css).toMatch(/\.evidence-tab \{[^}]*overflow: hidden;/);
  expect(css).toMatch(
    /\.evidence-restore:focus-visible,\s*\.evidence-tab-close:focus-visible \{\s*outline-offset: -3px;\s*\}/,
  );
});

it("keeps the content clear of the size grip: it stops above the grip's corner, so no line lies under the grip", () => {
  // Read as a file: the tests' build hands a style sheet's import nothing.
  const css = readFileSync(resolve(process.cwd(), 'src/panels/evidence/window.css'), 'utf8');
  const content = /\.evidence-modal \.evidence-window-content \{([^}]*)\}/.exec(css)![1];
  const grip = /\n\.evidence-grip \{([^}]*)\}/.exec(css)![1];
  const px = (rule: string, name: string) => parseFloat(new RegExp(`${name}: (\\d+)px`).exec(rule)![1]);
  // The grip's top edge is its bottom offset plus its height; the content ends at least that far above the foot.
  expect(px(content, 'margin-bottom')).toBeGreaterThanOrEqual(px(grip, 'bottom') + px(grip, 'height'));
  expect(px(content, 'margin-bottom')).toBeGreaterThanOrEqual(20);
});

it("draws the tour's card in its place left of the window, not in the dock's own place at the top right", () => {
  // Read as a file: the tests' build hands a style sheet's import nothing.
  const css = readFileSync(resolve(process.cwd(), 'src/panels/evidence/window.css'), 'utf8');
  expect(css).toMatch(/\.evidence-tour \{[^}]*left: 8px;[^}]*width: 380px;/);
  expect(css).toMatch(
    /\.evidence-tour \.kit-tour-dock \{\s*position: static;\s*width: auto;\s*max-height: none;\s*\}/,
  );
});

it("opens a ready order's window only as tall as its answer, with no empty frame under it", async () => {
  const user = userEvent.setup();
  const { api } = renderPage();
  await screen.findByRole('link', { name: 'Lakeview Supermarket' });
  const ready = api
    .rows()
    .find((r) => r.state === 'ready' && r.position > api.reference.caneRunOut.runOutPosition)!;
  await user.click(
    within(screen.getByTestId(`order-row-${ready.position}`)).getByRole('link', { name: ready.customerName }),
  );
  const dialog = await screen.findByRole('dialog', {
    name: new RegExp(` · queue ${ready.position} · Ready$`),
  });
  const box = dialog.parentElement!;
  expect(box.style.height).toBe('');
  expect(box.style.maxHeight).toBe('688px');
  const css = readFileSync(resolve(process.cwd(), 'src/panels/evidence/window.css'), 'utf8');
  expect(css).toMatch(/\.evidence-dialog \{[^}]*max-height: inherit;/);
  // Once the reader gives it a size, it keeps that size.
  fireEvent.keyDown(screen.getByRole('button', { name: 'Resize the window' }), { key: 'ArrowUp' });
  expect(box.style.height).toBe('672px');
});

it("makes a ready order's window shorter, not taller, from the height it is drawn at when first resized or moved", async () => {
  const user = userEvent.setup();
  const { api } = renderPage();
  await screen.findByRole('link', { name: 'Lakeview Supermarket' });
  const ready = api
    .rows()
    .find((r) => r.state === 'ready' && r.position > api.reference.caneRunOut.runOutPosition)!;
  const open = async () => {
    await user.click(
      within(screen.getByTestId(`order-row-${ready.position}`)).getByRole('link', {
        name: ready.customerName,
      }),
    );
    const dialog = await screen.findByRole('dialog', {
      name: new RegExp(` · queue ${ready.position} · Ready$`),
    });
    const box = dialog.parentElement!;
    // The answer is drawn 400 px tall, under the 688 px it may take.
    box.getBoundingClientRect = () =>
      ({
        x: 0,
        y: 0,
        left: 0,
        top: 0,
        width: 800,
        height: 400,
        right: 800,
        bottom: 400,
        toJSON: () => ({}),
      }) as DOMRect;
    return box;
  };
  let box = await open();
  expect(box.style.maxHeight).toBe('688px');
  fireEvent.keyDown(screen.getByRole('button', { name: 'Resize the window' }), { key: 'ArrowUp' });
  expect(box.style.height).toBe('384px');

  // A move of the fitted window keeps the height drawn too.
  await user.keyboard('{Escape}');
  forgetWindowPlace();
  box = await open();
  expect(box.style.maxHeight).toBe('688px');
  fireEvent.keyDown(screen.getByRole('button', { name: 'Move' }), { key: 'ArrowRight', altKey: true });
  expect(box.style.height).toBe('400px');
});

it("returns focus to a ready order's store name, which opened the window, on closing", async () => {
  const user = userEvent.setup();
  const { api } = renderPage();
  await screen.findByRole('link', { name: 'Lakeview Supermarket' });
  const ready = api
    .rows()
    .find((r) => r.state === 'ready' && r.position > api.reference.caneRunOut.runOutPosition)!;
  const link = within(screen.getByTestId(`order-row-${ready.position}`)).getByRole('link', {
    name: ready.customerName,
  });
  await user.click(link);
  await screen.findByRole('dialog', { name: new RegExp(` · queue ${ready.position} · Ready$`) });
  await user.click(screen.getByRole('button', { name: 'Close' }));
  expect(link).toHaveFocus();
});

it('keeps the minimised tab under a confirmation that takes focus, and the window as it was', async () => {
  const user = userEvent.setup();
  renderPage();
  await user.click(await screen.findByRole('link', { name: 'Lakeview Supermarket' }));
  const window = await screen.findByRole('dialog', { name: TITLE });
  const position = window.parentElement!.style.cssText;
  // Minimised, the page is the reader's again: its header's reset asks first.
  await user.click(screen.getByRole('button', { name: 'Minimise' }));
  const tab = screen.getByTestId('evidence-tab');
  await user.click(screen.getByRole('button', { name: 'Reset this workspace' }));
  const confirmation = await screen.findByRole('dialog', { name: 'Reset this workspace?' });
  await waitFor(() => expect(confirmation).toContainElement(document.activeElement as HTMLElement));
  const layer = confirmation.closest('[style*="--modal-z-index"]');
  expect(
    Number((layer as HTMLElement | null)?.style.getPropertyValue('--modal-z-index') || 200),
  ).toBeGreaterThan(Number(getComputedStyle(tab.parentElement!).zIndex));
  await user.keyboard('{Escape}');
  await waitFor(() => expect(screen.queryByRole('dialog', { name: 'Reset this workspace?' })).toBeNull());
  await user.click(screen.getByRole('button', { name: RESTORE }));
  expect(screen.getByRole('dialog', { name: TITLE }).parentElement!.style.cssText).toBe(position);
});

it('opens an order address without scrolling, as the modal dialog with the focus inside', async () => {
  renderPage(`#/orders/${reference().demonstration.orderId}`);
  const scroll = vi.spyOn(window, 'scrollTo');
  const dialog = await screen.findByRole('dialog', { name: TITLE });
  expect(scroll).not.toHaveBeenCalled();
  expect(dialog).toHaveAttribute('aria-modal', 'true');
  await waitFor(() => expect(dialog).toContainElement(document.activeElement as HTMLElement));
  scroll.mockRestore();
});

it('opens the selected store without the answer notice or mark', async () => {
  const user = userEvent.setup();
  const { api } = renderPage();
  const order = api.reference.orders.find((o) => o.id === api.reference.demonstration.orderId)!;
  await user.click(await screen.findByTestId(`why-not-${order.position}`));
  await user.click(screen.getByRole('link', { name: 'Lakeview Supermarket' }));
  expect(screen.getByRole('dialog', { name: TITLE })).toBeVisible();
  expect(screen.getByTestId('evidence-answer-note')).toHaveTextContent(/^$/);
  expect(screen.getByTestId('evidence-cell')).not.toHaveClass('app-evidence-answer');
});

it("puts the focus on the board's heading on closing once the row that opened the window has gone", async () => {
  const user = userEvent.setup();
  renderPage();
  await user.click(await screen.findByRole('link', { name: 'Lakeview Supermarket' }));
  await screen.findByRole('dialog', { name: TITLE });
  // Minimised, the board is the reader's again: another tab takes the row off it.
  await user.click(screen.getByRole('button', { name: 'Minimise' }));
  await user.click(
    within(screen.getByRole('region', { name: 'Orders' })).getByRole('tab', { name: /^Released\b/ }),
  );
  await waitFor(() => expect(screen.queryByRole('link', { name: 'Lakeview Supermarket' })).toBeNull());
  await user.click(screen.getByRole('button', { name: RESTORE }));
  fireEvent.keyDown(screen.getByRole('button', { name: 'Close' }), { key: 'Escape' });
  expect(screen.queryByRole('dialog')).toBeNull();
  expect(document.activeElement).toBe(screen.getByTestId('board-heading'));
  expect(document.activeElement).not.toBe(document.body);
});

it('closes, open or minimised, when the reader goes to another view, and is not drawn again on coming back', async () => {
  const user = userEvent.setup();
  renderPage();
  await user.click(await screen.findByRole('link', { name: 'Lakeview Supermarket' }));
  await screen.findByRole('dialog', { name: TITLE });
  await user.click(screen.getByRole('button', { name: 'Minimise' }));
  await user.click(
    await within(screen.getByRole('region', { name: 'Shortages' })).findByRole('link', {
      name: 'See the shortage',
    }),
  );
  await screen.findByRole('link', { name: /Back to the board/ }, { timeout: 20_000 });
  expect(screen.queryByTestId('evidence-tab')).toBeNull();
  await user.click(screen.getByRole('link', { name: /Back to the board/ }));
  // The board comes back with no window, so its address is the board's own.
  await waitFor(() => expect(window.location.hash).toBe('#/'));
  await within(await screen.findByRole('region', { name: 'Orders' })).findByRole('table', { name: 'Orders' });
  expect(screen.queryByRole('dialog')).toBeNull();
  expect(screen.queryByTestId('evidence-tab')).toBeNull();
  expect(root()).not.toHaveAttribute('inert');
});

describe('during the guided tour', () => {
  /** The page at the tour's second card, which opens the window docked beside it. */
  async function atSecondCard() {
    const user = userEvent.setup();
    renderPage();
    await screen.findByRole('link', { name: 'Lakeview Supermarket' });
    await user.click(screen.getByRole('button', { name: 'Take the tour' }));
    const card = await screen.findByRole('region', { name: 'Tour' });
    await user.click(within(card).getByRole('button', { name: /Next/ }));
    const dialog = await screen.findByRole('dialog', { name: TITLE }, { timeout: 20_000 });
    await waitFor(() => expect(dialog.querySelector('[data-kit-tour-card]')).not.toBeNull());
    return { user, dialog };
  }

  it('stays docked beside the card and not modal; Minimise leaves the tab, Restore docks it again', async () => {
    const { user, dialog } = await atSecondCard();
    expect(dialog).toHaveAttribute('aria-modal', 'false');
    expect(screen.queryByTestId('evidence-scrim')).toBeNull();
    expect(root()).not.toHaveAttribute('inert');
    expect(screen.queryByRole('button', { name: 'Resize the window' })).toBeNull();
    await user.click(screen.getByRole('button', { name: 'Minimise' }));
    expect(screen.getByRole('button', { name: RESTORE })).toBeInTheDocument();
    // The card stays, and says where the order went.
    expect(within(screen.getByRole('region', { name: 'Tour' })).queryByText(/step 2 of 7/)).not.toBeNull();
    expect(screen.getByText('The order is minimised below.')).toBeInTheDocument();
    // Escape on the tab leaves it minimised there too.
    fireEvent.keyDown(screen.getByRole('button', { name: RESTORE }), { key: 'Escape' });
    await user.click(screen.getByRole('button', { name: RESTORE }));
    const back = screen.getByRole('dialog', { name: TITLE });
    expect(back).toHaveAttribute('aria-modal', 'false');
    expect(back.querySelector('[data-kit-tour-card]')).not.toBeNull();
    expect(root()).not.toHaveAttribute('inert');
  });

  it('ends the tour on Escape in the card, and the window it leaves open becomes the modal dialog', async () => {
    await atSecondCard();
    const card = screen.getByRole('region', { name: 'Tour' });
    fireEvent.keyDown(within(card).getByRole('button', { name: 'Exit tour' }), { key: 'Escape' });
    await waitFor(() => expect(screen.queryByRole('region', { name: 'Tour' })).toBeNull());
    const dialog = screen.getByRole('dialog', { name: TITLE });
    expect(dialog).toHaveAttribute('aria-modal', 'true');
    expect(screen.getByTestId('evidence-scrim')).toBeInTheDocument();
    await waitFor(() => expect(dialog).toContainElement(document.activeElement as HTMLElement));
  });

  it('minimises on Escape inside it, so the card keeps its place, and Close closes it', async () => {
    const { user } = await atSecondCard();
    fireEvent.keyDown(screen.getByTestId('evidence-heading'), { key: 'Escape' });
    expect(screen.queryByRole('dialog', { name: TITLE })).toBeNull();
    expect(screen.getByRole('button', { name: RESTORE })).toBeInTheDocument();
    expect(screen.getByRole('region', { name: 'Tour' })).toBeInTheDocument();
    expect(screen.getByText('The order is minimised below.')).toBeInTheDocument();
    await user.click(within(screen.getByTestId('evidence-tab')).getByRole('button', { name: 'Close' }));
    expect(screen.queryByTestId('evidence-tab')).toBeNull();
  });
});

describe('the focus when what the window shows changes', () => {
  /** The element the focus is on, which is never the page's body while the window is open. */
  const focused = () => document.activeElement as HTMLElement;

  it('keeps the focus inside the window through Lots passed over, an ingredient, and Back to the order', async () => {
    const { user, dialog } = await openWhyNot();
    // Each press takes away the control that was pressed: the focus goes to the window's heading, not to the page.
    await user.click(await within(dialog).findByTestId('open-lots'));
    await within(dialog).findByTestId('lots-passed-over');
    await waitFor(() => expect(focused()).toBe(screen.getByTestId('evidence-heading')));
    const other = within(dialog).getAllByTestId(/^other-part-/)[0];
    await user.click(within(other).getByRole('button'));
    await waitFor(() => expect(dialog).toContainElement(focused()));
    expect(focused()).not.toBe(document.body);
    await user.click(within(dialog).getByRole('button', { name: /Back to the order/ }));
    await within(dialog).findByTestId('open-lots');
    await waitFor(() => expect(focused()).toBe(screen.getByTestId('evidence-heading')));
    // Escape still closes it, where the focus now is.
    fireEvent.keyDown(focused(), { key: 'Escape' });
    expect(screen.queryByRole('dialog')).toBeNull();
  });

  it('closes with Escape while the focus is on the page behind, which cannot take it', async () => {
    const { button } = await openWhyNot();
    (document.activeElement as HTMLElement).blur();
    expect(document.activeElement).toBe(document.body);
    fireEvent.keyDown(document.body, { key: 'Escape' });
    expect(screen.queryByRole('dialog')).toBeNull();
    expect(button).toHaveFocus();
  });

  it("closes at the first Escape on the title bar's buttons, whose tooltips would otherwise take it", async () => {
    const { user, button } = await openWhyNot();
    for (const name of ['Move', 'Minimise', 'Close']) {
      const control = screen.getByRole('button', { name });
      control.focus();
      // The tooltip is open on the focused button.
      await screen.findByRole('tooltip');
      fireEvent.keyDown(control, { key: 'Escape' });
      expect(screen.queryByRole('dialog'), name).toBeNull();
      await user.click(button);
      await screen.findByRole('dialog', { name: TITLE });
    }
  });

  it('makes the page usable before the next view takes the focus, when a link in the window opens it', async () => {
    const { user, dialog } = await openWhyNot();
    // What was inert at the moment the shortage view's heading took the focus.
    let inertThen = -1;
    const seen = (event: FocusEvent) => {
      if ((event.target as Element).matches?.('[data-testid="shortage-heading"]'))
        inertThen = document.querySelectorAll('[inert]').length;
    };
    document.addEventListener('focusin', seen);
    try {
      await user.click(await within(dialog).findByRole('link', { name: 'See the shortage' }));
      await screen.findByRole('link', { name: /Back to the board/ }, { timeout: 20_000 });
      await waitFor(() => expect(inertThen).toBe(0));
      expect(document.activeElement).toBe(screen.getByTestId('shortage-heading'));
    } finally {
      document.removeEventListener('focusin', seen);
    }
  });
});

describe('restored after it was minimised', () => {
  const content = () => document.querySelector<HTMLElement>('.evidence-window-content')!;

  it('gives the content back its scroll, which a browser may drop while it is not drawn', async () => {
    const { user } = await openWhyNot();
    content().scrollTop = 420;
    await user.click(screen.getByRole('button', { name: 'Minimise' }));
    // As WebKit does for a box that is not drawn.
    content().scrollTop = 0;
    await user.click(screen.getByRole('button', { name: RESTORE }));
    expect(content().scrollTop).toBe(420);
  });

  it('puts the focus on the heading where it is in sight, and on Minimise where it is scrolled out of sight', async () => {
    const { user } = await openWhyNot();
    await user.click(screen.getByRole('button', { name: 'Minimise' }));
    await user.click(screen.getByRole('button', { name: RESTORE }));
    await waitFor(() => expect(screen.getByTestId('evidence-heading')).toHaveFocus());

    await user.click(screen.getByRole('button', { name: 'Minimise' }));
    // The content scrolled down: its heading lies above the part of the content in sight.
    const rect = (top: number, bottom: number) =>
      ({
        top,
        bottom,
        left: 0,
        right: 0,
        width: 0,
        height: bottom - top,
        x: 0,
        y: top,
        toJSON: () => ({}),
      }) as DOMRect;
    vi.spyOn(HTMLElement.prototype, 'getBoundingClientRect').mockImplementation(function (this: HTMLElement) {
      if (this.dataset.testid === 'evidence-heading') return rect(-396, -370);
      if (this.classList.contains('evidence-window-content')) return rect(100, 700);
      return rect(0, 0);
    });
    // Every element that takes the focus on the way: the heading out of sight is never one of them.
    const took: Element[] = [];
    const record = (event: FocusEvent) => took.push(event.target as Element);
    document.addEventListener('focusin', record);
    try {
      await user.click(screen.getByRole('button', { name: RESTORE }));
      await waitFor(() => expect(screen.getByRole('button', { name: 'Minimise' })).toHaveFocus());
      expect(took).not.toContain(screen.getByTestId('evidence-heading'));
    } finally {
      document.removeEventListener('focusin', record);
      vi.restoreAllMocks();
    }
  });
});

it("draws the phone's sheet down to the screen's foot and across it, so nothing of the page shows below", () => {
  // Read as a file: the tests' build hands a style sheet's import nothing.
  const css = readFileSync(resolve(process.cwd(), 'src/panels/evidence/window.css'), 'utf8');
  const sheet = /\n\.evidence-sheet \{([^}]*)\}/.exec(css)![1];
  expect(sheet).toMatch(/\bbottom: 0;/);
  expect(sheet).toMatch(/\bleft: 0;/);
  expect(sheet).toMatch(/\bright: 0;/);
  expect(sheet).toMatch(/max-width: none;/);
});

describe("beside the tour's second card", () => {
  /** Opens the tour on its second step, the order's Why not?, when asked to. */
  function OnSecondStep({ touring }: { touring: boolean }) {
    const begin = useTour((s) => s.begin);
    const next = useTour((s) => s.next);
    useEffect(() => {
      if (!touring) return;
      begin(TOUR_ROUTE);
      next();
    }, [touring, begin, next]);
    return null;
  }
  const draw = (touring: boolean) => {
    const row = mockApi()
      .api.rows()
      .find((r) => r.position === 93)!;
    return (
      <QueryClientProvider client={createQueryClient()}>
        <TourProvider tour={TOUR} welcomeTitle="Tour" autoWelcome={false} location="/">
          <OnSecondStep touring={touring} />
          <FloatingWindow orderId={row.orderId} row={row} request={1} revealRow={() => {}} onClose={() => {}}>
            <p>{row.customerName}</p>
          </FloatingWindow>
        </TourProvider>
      </QueryClientProvider>
    );
  };
  const windowBox = () => boxOf(document.querySelector<HTMLElement>('.evidence-window')!);

  it('opens with its left edge at 392 px at 1280 by 800, and the card stands 12 px left of it, 340 px wide', async () => {
    vi.stubGlobal('innerWidth', 1280);
    vi.stubGlobal('innerHeight', 800);
    renderUi(draw(true));
    await waitFor(() => expect(windowBox().x).toBe(392));
    expect(windowBox().w).toBe(1280 - 392 - 8);
    const dock = document.querySelector<HTMLElement>('.evidence-tour')!;
    expect(parseFloat(dock.style.left) + parseFloat(dock.style.width)).toBe(392 - 12);
    expect(dock.style.width).toBe('340px');
  });

  it('opens as it does without the tour: centred over most of the screen', () => {
    vi.stubGlobal('innerWidth', 1280);
    vi.stubGlobal('innerHeight', 800);
    renderUi(draw(false));
    expect(windowBox()).toEqual(openingBox({ x: 1280, y: 800 }));
    expect(document.querySelector('.evidence-tour')).toBeNull();
  });
});
