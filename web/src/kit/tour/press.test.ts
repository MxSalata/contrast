import { afterEach, describe, expect, it, vi } from 'vitest';
import {
  PRESS_CAPTION_MS,
  PRESS_RIPPLE_MS,
  PRESS_TRAVEL_MS,
  canPress,
  pressAsTour,
  schedulePress,
  tourIsPressing,
  type PressPhase,
} from './press';

afterEach(() => {
  vi.useRealTimers();
  document.body.innerHTML = '';
});

describe('the press Next makes', () => {
  it('travels, ripples, then presses once, after 600 ms', () => {
    vi.useFakeTimers();
    const phases: PressPhase[] = [];
    const press = vi.fn();
    schedulePress({ reduced: false, onPhase: (p) => phases.push(p), press });
    expect(PRESS_TRAVEL_MS + PRESS_RIPPLE_MS).toBe(600);
    expect(phases).toEqual(['travel']);
    vi.advanceTimersByTime(PRESS_TRAVEL_MS);
    expect(phases).toEqual(['travel', 'ripple']);
    expect(press).not.toHaveBeenCalled();
    vi.advanceTimersByTime(PRESS_RIPPLE_MS - 1);
    expect(press).not.toHaveBeenCalled();
    vi.advanceTimersByTime(1);
    expect(press).toHaveBeenCalledTimes(1);
    vi.advanceTimersByTime(5_000);
    expect(press).toHaveBeenCalledTimes(1);
  });

  it('makes no press once cancelled, as Escape or Back at 300 ms do', () => {
    vi.useFakeTimers();
    const press = vi.fn();
    const phases: PressPhase[] = [];
    const cancel = schedulePress({ reduced: false, onPhase: (p) => phases.push(p), press });
    vi.advanceTimersByTime(300);
    cancel();
    vi.advanceTimersByTime(5_000);
    expect(press).not.toHaveBeenCalled();
    expect(phases).toEqual(['travel']);
  });

  it('under reduced motion shows no travel: the caption, then the press after 300 ms', () => {
    vi.useFakeTimers();
    const phases: PressPhase[] = [];
    const press = vi.fn();
    schedulePress({ reduced: true, onPhase: (p) => phases.push(p), press });
    expect(phases).toEqual(['caption']);
    vi.advanceTimersByTime(PRESS_CAPTION_MS - 1);
    expect(press).not.toHaveBeenCalled();
    vi.advanceTimersByTime(1);
    expect(press).toHaveBeenCalledTimes(1);
    expect(phases).toEqual(['caption']);
  });
});

describe('what the tour may press', () => {
  const button = (html: string) => {
    document.body.innerHTML = html;
    return document.body.firstElementChild as HTMLElement;
  };

  it('never presses a control that writes, nor one that cannot be pressed', () => {
    const writes = ['[data-testid="decide-button"]', '[data-testid="release-approve"]'];
    const decide = button('<button data-testid="decide-button">Decide</button>');
    const onDecide = vi.fn();
    decide.addEventListener('click', onDecide);
    expect(canPress(decide, writes)).toBe(false);
    expect(pressAsTour(decide, writes)).toBe(false);
    expect(onDecide).not.toHaveBeenCalled();
    // Inside a control that writes counts as that control.
    const inner = button('<div data-testid="release-approve"><span>Release</span></div>').querySelector(
      'span',
    );
    expect(canPress(inner, writes)).toBe(false);
    expect(canPress(button('<button disabled>Off</button>'), writes)).toBe(false);
    expect(canPress(button('<a aria-disabled="true" href="#/x">Off</a>'), writes)).toBe(false);
    expect(canPress(null, writes)).toBe(false);
  });

  it("presses a control that only reads, as the tour: its click is not taken for the reader's", () => {
    const why = button('<button>Why not?</button>');
    const seen: boolean[] = [];
    why.addEventListener('click', () => seen.push(tourIsPressing()));
    expect(pressAsTour(why, ['[data-testid="decide-button"]'])).toBe(true);
    why.click();
    expect(seen).toEqual([true, false]);
    expect(tourIsPressing()).toBe(false);
  });
});
