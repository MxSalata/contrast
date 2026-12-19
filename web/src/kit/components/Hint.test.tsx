import { act, fireEvent, screen, waitFor } from '@testing-library/react';
import { describe, expect, it } from 'vitest';
import { renderUi } from '@/test/render';
import { Hint } from './Hint';

const LABEL = 'What this element means, in one plain sentence.';

describe('the one explanation on hover', () => {
  it('describes the element at all times, from outside it, and leaves its own text alone', () => {
    renderUi(
      <Hint label={LABEL}>
        <span data-testid="target">Shelf life</span>
      </Hint>,
    );
    const target = screen.getByTestId('target');
    expect(target).toHaveAccessibleDescription(LABEL);
    expect(target).toHaveTextContent(/^Shelf life$/);
    expect(target).not.toHaveAttribute('title');
    expect(screen.queryByRole('tooltip')).toBeNull();
  });

  it('makes the element a tab stop, and keeps a description it already had', () => {
    renderUi(
      <>
        <span id="own">Its own words.</span>
        <Hint label={LABEL}>
          <span data-testid="target" aria-describedby="own">
            Rules mode
          </span>
        </Hint>
        <Hint label={LABEL} focusable={false}>
          <span data-testid="kept">Kept out of the tab order</span>
        </Hint>
        <Hint label={LABEL}>
          <button type="button" tabIndex={-1} data-testid="button">
            Press
          </button>
        </Hint>
      </>,
    );
    const target = screen.getByTestId('target');
    expect(target).toHaveAttribute('tabindex', '0');
    expect(target).toHaveAccessibleDescription(`Its own words. ${LABEL}`);
    expect(screen.getByTestId('kept')).not.toHaveAttribute('tabindex');
    expect(screen.getByTestId('button')).toHaveAttribute('tabindex', '-1');
  });

  it('draws the element as it is where there is nothing to explain in its present state', () => {
    renderUi(
      <>
        <Hint label={null}>
          <span data-testid="none">Fri 11 Dec</span>
        </Hint>
        <Hint label="">
          <span data-testid="empty">13:52</span>
        </Hint>
      </>,
    );
    for (const target of [screen.getByTestId('none'), screen.getByTestId('empty')]) {
      expect(target).not.toHaveAttribute('tabindex');
      expect(target).not.toHaveAttribute('aria-describedby');
      expect(target).not.toHaveAttribute('title');
    }
    fireEvent.mouseEnter(screen.getByTestId('none'));
    expect(screen.queryByRole('tooltip')).toBeNull();
  });

  it('keeps the same element when its state gains an explanation or loses it', () => {
    const view = renderUi(
      <Hint label={null}>
        <span data-testid="line">Candy canes short</span>
      </Hint>,
    );
    const before = screen.getByTestId('line');
    view.rerender(
      <Hint label={LABEL}>
        <span data-testid="line">Candy canes short</span>
      </Hint>,
    );
    expect(screen.getByTestId('line')).toBe(before);
    expect(before).toHaveAccessibleDescription(LABEL);
    view.rerender(
      <Hint label={null}>
        <span data-testid="line">Candy canes short</span>
      </Hint>,
    );
    expect(screen.getByTestId('line')).toBe(before);
    expect(before).not.toHaveAttribute('aria-describedby');
  });

  it('opens on keyboard focus and on hover with the same tooltip, and closes when left', async () => {
    renderUi(
      <Hint label={LABEL} testId="hint">
        <span data-testid="target">Snapshot</span>
      </Hint>,
    );
    const target = screen.getByTestId('target');
    act(() => target.focus());
    const shown = await screen.findByRole('tooltip');
    expect(shown).toHaveTextContent(LABEL);
    expect(shown).toHaveAttribute('data-testid', 'hint');
    act(() => target.blur());
    await waitFor(() => expect(screen.queryByRole('tooltip')).toBeNull());

    fireEvent.mouseEnter(target);
    expect(await screen.findByRole('tooltip')).toHaveTextContent(LABEL);
    fireEvent.mouseLeave(target);
    await waitFor(() => expect(screen.queryByRole('tooltip')).toBeNull());
  });

  it('opens on a mouse and on focus, never on a touch, where it is told a tap only presses the element', async () => {
    renderUi(
      <>
        <Hint label={LABEL} touch={false} testId="mouse-only">
          <button type="button" data-testid="box">
            Due now
          </button>
        </Hint>
        <Hint label={LABEL} testId="tapped">
          <span data-testid="pill">Short</span>
        </Hint>
      </>,
    );
    const touch = (el: HTMLElement) => {
      // jsdom has no PointerEvent: a mouse event that says it came from a finger, as a phone's tap begins.
      const down = new MouseEvent('pointerdown', { bubbles: true });
      Object.defineProperty(down, 'pointerType', { value: 'touch' });
      fireEvent(el, down);
      fireEvent.mouseEnter(el);
    };
    touch(screen.getByTestId('pill'));
    expect(await screen.findByTestId('tapped')).toHaveTextContent(LABEL);
    const box = screen.getByTestId('box');
    touch(box);
    await new Promise((done) => setTimeout(done, 450));
    expect(screen.queryByTestId('mouse-only')).toBeNull();
    fireEvent.mouseLeave(box);
    const down = new MouseEvent('pointerdown', { bubbles: true });
    Object.defineProperty(down, 'pointerType', { value: 'mouse' });
    fireEvent(box, down);
    fireEvent.mouseEnter(box);
    expect(await screen.findByTestId('mouse-only')).toHaveTextContent(LABEL);
  });

  it('stands where it is told against the element, its arrow at that edge', async () => {
    renderUi(
      <>
        <Hint label={LABEL} position="top-end" testId="at-end">
          <span data-testid="end">Short</span>
        </Hint>
        <Hint label={LABEL} testId="centred">
          <span data-testid="centre">Ready</span>
        </Hint>
      </>,
    );
    fireEvent.mouseEnter(screen.getByTestId('end'));
    const atEnd = await screen.findByTestId('at-end');
    // Mantine draws the arrow of an "-end" placement from the right edge, and a centred one from its left.
    const arrowOf = (tip: HTMLElement) => tip.lastElementChild as HTMLElement;
    await waitFor(() => expect(arrowOf(atEnd).style.right).not.toBe(''));
    fireEvent.mouseEnter(screen.getByTestId('centre'));
    const centred = await screen.findByTestId('centred');
    await waitFor(() => expect(arrowOf(centred).style.left).not.toBe(''));
    expect(arrowOf(centred).style.right).toBe('');
  });
});
