import { afterEach, describe, expect, it } from 'vitest';
import { focusBackTarget } from './focusBack';

function button(testId?: string): HTMLButtonElement {
  const b = document.createElement('button');
  if (testId) b.setAttribute('data-testid', testId);
  return b;
}

afterEach(() => {
  document.body.innerHTML = '';
});

describe('the control a closed dialog gives the focus back to', () => {
  it('is the control that opened it while that control is still on the page', () => {
    const step = button('next-step');
    document.body.append(step);
    expect(focusBackTarget(step)).toBe(step);
  });

  it('is the control drawn again in its place, with the same test id, when the one that opened it is gone', () => {
    const step = button('next-step');
    document.body.append(step);
    const again = button('next-step');
    step.replaceWith(again);
    expect(step.isConnected).toBe(false);
    expect(focusBackTarget(step)).toBe(again);
    again.focus();
    expect(document.activeElement).toBe(again);
  });

  it('is none when the control is gone and nothing with its test id is on the page', () => {
    const step = button('next-step');
    document.body.append(step);
    step.remove();
    expect(focusBackTarget(step)).toBeNull();
  });

  it('is none for a control without a test id that is gone, and for no control at all', () => {
    const plain = button();
    expect(focusBackTarget(plain)).toBeNull();
    expect(focusBackTarget(null)).toBeNull();
  });
});
