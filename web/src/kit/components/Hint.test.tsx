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
});
