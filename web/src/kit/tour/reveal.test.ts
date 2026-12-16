import { VisuallyHidden } from '@mantine/core';
import { afterEach, describe, expect, it, vi } from 'vitest';
import {
  bringIntoFreePart,
  clearNotch,
  freeBottom,
  freeTop,
  HEADER_ATTR,
  headingOf,
  keepAboveFoot,
  landOn,
  NOTCH_GAP_PX,
  NOTCH_NUDGE_PX,
  PIN_AT_PX,
  pinSide,
  RING_REACH_PX,
  showsWhole,
  showWithin,
  STICKY_ATTR,
  stillInView,
  waitForTarget,
} from './reveal';

afterEach(() => document.body.replaceChildren());

describe('headingOf', () => {
  it('passes over a heading kept for screen readers only, to the first one a reader sees', () => {
    const section = document.createElement('div');
    section.innerHTML = `<h2 class="${VisuallyHidden.classes.root}">Every item</h2><div><h3>First</h3></div>`;
    document.body.append(section);
    expect(headingOf(section).textContent).toBe('First');
  });

  it('falls back to the section itself when it has no visible heading', () => {
    const section = document.createElement('div');
    section.innerHTML = `<h2 class="${VisuallyHidden.classes.root}">Every item</h2>`;
    document.body.append(section);
    expect(headingOf(section)).toBe(section);
  });
});

/** An element whose measured box starts at `top` and is `height` tall. */
function box(parent: HTMLElement, className: string, top: number, height: number) {
  const el = document.createElement('div');
  el.className = className;
  el.getBoundingClientRect = () => ({ top, bottom: top + height, height }) as DOMRect;
  parent.append(el);
  return el;
}

describe('freeTop', () => {
  it("counts the header, and a sticky bar only for what stands in the bar's own container", () => {
    box(document.body, 'mantine-AppShell-header', 0, 110);
    const tabs = document.createElement('div');
    document.body.append(tabs);
    box(tabs, 'bar', 900, 40).setAttribute(STICKY_ATTR, '');
    const inside = box(tabs, 'panel', 950, 10);
    const above = box(document.body, 'band', 300, 10);
    expect(freeTop(inside)).toBe(150);
    expect(freeTop(above)).toBe(110);
  });

  it("counts a page's own sticky header that carries the header mark", () => {
    box(document.body, 'app-header', 0, 93).setAttribute(HEADER_ATTR, '');
    expect(freeTop(box(document.body, 'section', 400, 10))).toBe(93);
  });
});

describe('landOn and bringIntoFreePart', () => {
  it('stops when the reader moves, and aims again when the page moves until then', () => {
    vi.useFakeTimers();
    const scrollTo = vi.spyOn(window, 'scrollTo').mockImplementation(() => {});
    Object.defineProperty(document.documentElement, 'scrollHeight', { configurable: true, value: 5000 });
    let top = 500;
    const el = box(document.body, 'host', 0, 10);
    el.getBoundingClientRect = () => ({ top, bottom: top + 10, height: 10 }) as DOMRect;
    const stop = landOn(el, false);
    expect(scrollTo).toHaveBeenLastCalledWith({ top: 484, behavior: 'smooth' });
    top = 700;
    vi.advanceTimersByTime(60);
    expect(scrollTo).toHaveBeenLastCalledWith({ top: 684, behavior: 'smooth' });
    window.dispatchEvent(new Event('wheel'));
    const calls = scrollTo.mock.calls.length;
    top = 1500;
    vi.advanceTimersByTime(200);
    expect(scrollTo.mock.calls.length).toBe(calls);
    stop();
    vi.useRealTimers();
    scrollTo.mockRestore();
    Reflect.deleteProperty(document.documentElement, 'scrollHeight');
  });

  it('jumps a distance of more than a screen, rather than glide over a page still settling', () => {
    const scrollTo = vi.spyOn(window, 'scrollTo').mockImplementation(() => {});
    Object.defineProperty(document.documentElement, 'scrollHeight', { configurable: true, value: 5000 });
    const stop = landOn(box(document.body, 'host', 2000, 10), false);
    expect(scrollTo).toHaveBeenLastCalledWith({ top: 1984, behavior: 'auto' });
    stop();
    scrollTo.mockRestore();
    Reflect.deleteProperty(document.documentElement, 'scrollHeight');
  });

  it("aims again when the page's own loading moves it back just after an instant landing, not once it has settled", () => {
    vi.useFakeTimers();
    let y = 0;
    const top = 1000;
    Object.defineProperty(window, 'scrollY', { configurable: true, get: () => y });
    const scrollTo = vi.spyOn(window, 'scrollTo').mockImplementation((o) => {
      y = (o as ScrollToOptions).top ?? 0;
    });
    Object.defineProperty(document.documentElement, 'scrollHeight', { configurable: true, value: 5000 });
    const el = box(document.body, 'host', 0, 10);
    el.getBoundingClientRect = () => ({ top: top - y, bottom: top - y + 10, height: 10 }) as DOMRect;
    const stop = landOn(el, true);
    expect(y).toBe(984);
    vi.advanceTimersByTime(60);
    y = 0;
    vi.advanceTimersByTime(60);
    expect(y).toBe(984);
    // Past that time a move away is someone else's, and stays
    vi.advanceTimersByTime(1100);
    y = 300;
    vi.advanceTimersByTime(200);
    expect(y).toBe(300);
    stop();
    vi.useRealTimers();
    scrollTo.mockRestore();
    Reflect.deleteProperty(window, 'scrollY');
    Reflect.deleteProperty(document.documentElement, 'scrollHeight');
  });

  it("goes on past the section until the control the card asks for shows above the phone's bar, and no further", () => {
    // The page at its top (a test before this one takes the window's own scrollY away)
    Object.defineProperty(window, 'scrollY', { configurable: true, get: () => 0 });
    const scrollTo = vi.spyOn(window, 'scrollTo').mockImplementation(() => {});
    Object.defineProperty(document.documentElement, 'scrollHeight', { configurable: true, value: 5000 });
    box(document.body, 'kit-tour-phone-bar', 640, 200);
    expect(freeBottom()).toBe(640);
    const host = box(document.body, 'host', 400, 0);
    // Landed on the section alone, the control would still be under the bar: its foot goes 16 px above the bar.
    const control = box(document.body, 'control', 1300, 22);
    let stop = landOn(host, true, () => control);
    expect(scrollTo).toHaveBeenLastCalledWith({ top: 1300 + 22 + 16 - 640, behavior: 'auto' });
    stop();
    // A control that shows above the bar once the section is landed on moves the page no further.
    stop = landOn(host, true, () => box(document.body, 'control', 600, 22));
    expect(scrollTo).toHaveBeenLastCalledWith({ top: 384, behavior: 'auto' });
    stop();
    // A control taller than the room keeps its own top in view.
    stop = landOn(host, true, () => box(document.body, 'control', 1300, 900));
    expect(scrollTo).toHaveBeenLastCalledWith({ top: 1284, behavior: 'auto' });
    stop();
    // With no control asked for, the landing is the section's.
    stop = landOn(host, true, () => null);
    expect(scrollTo).toHaveBeenLastCalledWith({ top: 384, behavior: 'auto' });
    stop();
    scrollTo.mockRestore();
    Reflect.deleteProperty(window, 'scrollY');
    Reflect.deleteProperty(document.documentElement, 'scrollHeight');
  });

  it("ends the free part at the screen's foot when the phone's bar holds nothing", () => {
    box(document.body, 'kit-tour-phone-bar', 768, 0);
    expect(freeBottom()).toBe(window.innerHeight);
  });

  it('leaves a control that is already in the free part where it is', () => {
    const scrollTo = vi.spyOn(window, 'scrollTo').mockImplementation(() => {});
    box(document.body, 'mantine-AppShell-header', 0, 88);
    bringIntoFreePart(box(document.body, 'control', 200, 36), false);
    expect(scrollTo).not.toHaveBeenCalled();
    bringIntoFreePart(box(document.body, 'control', 40, 36), false);
    expect(scrollTo).toHaveBeenCalledTimes(1);
    scrollTo.mockRestore();
  });
});

describe('waitForTarget', () => {
  afterEach(() => vi.useRealTimers());

  it('finds a target that appears while it waits', async () => {
    vi.useFakeTimers();
    const found = waitForTarget('late', 1000);
    await vi.advanceTimersByTimeAsync(300);
    const el = document.createElement('section');
    el.setAttribute('data-kit-tour', 'late');
    document.body.append(el);
    await vi.advanceTimersByTimeAsync(100);
    await expect(found).resolves.toBe(el);
  });

  it('gives up after the wait it is given, not before', async () => {
    vi.useFakeTimers();
    let result: HTMLElement | null | undefined;
    void waitForTarget('never', 750).then((r) => (result = r));
    await vi.advanceTimersByTimeAsync(700);
    expect(result).toBeUndefined();
    await vi.advanceTimersByTimeAsync(100);
    expect(result).toBeNull();
  });
});

describe('clearNotch', () => {
  it("pads the host so the notch, at the furthest of its nudge, stays clear of the section's ring", () => {
    const host = box(document.body, 'host', 0, 100);
    const card = box(host, 'card', 0, 100);
    const notch = box(host, 'kit-tour-notch', 98, 20);
    box(document.body, 'section', 104, 50);
    expect(card).toBeTruthy();
    expect(notch).toBeTruthy();
    clearNotch(host);
    // The arrow reaches 18 px below the card; the page leaves 4 px: 18 + 6 + 7 + 4 - 4 = 31
    expect(host.style.paddingBottom).toBe(`${18 + NOTCH_NUDGE_PX + RING_REACH_PX + NOTCH_GAP_PX - 4}px`);
  });

  it('adds nothing where the page already leaves the room', () => {
    const host = box(document.body, 'host', 0, 100);
    box(host, 'card', 0, 100);
    box(host, 'kit-tour-notch', 98, 20);
    box(document.body, 'section', 200, 50);
    clearNotch(host);
    expect(host.style.paddingBottom).toBe('');
  });
});

describe('a card and its section already in view', () => {
  it('moves the page not at all when the card and the whole section show between the header and the foot', () => {
    Object.defineProperty(window, 'scrollY', { configurable: true, get: () => 0 });
    const scrollTo = vi.spyOn(window, 'scrollTo').mockImplementation(() => {});
    Object.defineProperty(document.documentElement, 'scrollHeight', { configurable: true, value: 5000 });
    box(document.body, 'mantine-AppShell-header', 0, 100);
    const host = box(document.body, 'host', 120, 300);
    const section = box(document.body, 'section', 436, 300);
    expect(showsWhole(host)).toBe(true);
    let stop = landOn(host, true);
    expect(scrollTo).not.toHaveBeenCalled();
    stop();
    // A section that runs past the foot is landed on as before.
    section.getBoundingClientRect = () => ({ top: 436, bottom: 900, height: 464 }) as DOMRect;
    expect(showsWhole(host)).toBe(false);
    stop = landOn(host, true);
    expect(scrollTo).toHaveBeenLastCalledWith({ top: 4, behavior: 'auto' });
    stop();
    // So is a card whose top is under the header.
    section.getBoundingClientRect = () => ({ top: 436, bottom: 736, height: 300 }) as DOMRect;
    host.getBoundingClientRect = () => ({ top: 60, bottom: 360, height: 300 }) as DOMRect;
    expect(showsWhole(host)).toBe(false);
    // A section not laid out yet never counts as shown.
    host.getBoundingClientRect = () => ({ top: 120, bottom: 420, height: 300 }) as DOMRect;
    section.getBoundingClientRect = () => ({ top: 0, bottom: 0, height: 0 }) as DOMRect;
    expect(showsWhole(host)).toBe(false);
    scrollTo.mockRestore();
    Reflect.deleteProperty(window, 'scrollY');
    Reflect.deleteProperty(document.documentElement, 'scrollHeight');
  });

  it("keeps a section above the phone's bar, not above the screen's foot, as shown", () => {
    box(document.body, 'kit-tour-phone-bar', 640, 200);
    const host = box(document.body, 'host', 300, 0);
    const section = box(document.body, 'section', 300, 300);
    expect(showsWhole(host)).toBe(true);
    section.getBoundingClientRect = () => ({ top: 300, bottom: 660, height: 360 }) as DOMRect;
    expect(showsWhole(host)).toBe(false);
  });
});

describe('the card pinned while its place is off the screen', () => {
  it('stands at its place while enough of it shows, above and below', () => {
    const h = window.innerHeight;
    expect(stillInView({ top: -200, bottom: 100 + PIN_AT_PX }, 100)).toBe(true);
    expect(stillInView({ top: -200, bottom: 100 + PIN_AT_PX - 1 }, 100)).toBe(false);
    expect(stillInView({ top: h - PIN_AT_PX, bottom: h + 200 }, 100)).toBe(true);
    expect(stillInView({ top: h - PIN_AT_PX + 1, bottom: h + 200 }, 100)).toBe(false);
  });

  it('takes the right corner, or the left one when the control it asks for is under it on the right', () => {
    const w = window.innerWidth;
    const h = window.innerHeight;
    const card = box(document.body, 'card', 0, 200);
    card.getBoundingClientRect = () => ({ top: 0, bottom: 200, height: 200, width: 400 }) as DOMRect;
    const control = document.createElement('button');
    document.body.append(control);
    const at = (left: number, top: number) =>
      (control.getBoundingClientRect = () =>
        ({ left, right: left + 100, top, bottom: top + 40, width: 100, height: 40 }) as DOMRect);
    expect(pinSide(card, null)).toBe('right');
    at(w - 200, h - 100);
    expect(pinSide(card, control)).toBe('left');
    // Clear of the right corner (above it): the right stays.
    at(w - 200, 100);
    expect(pinSide(card, control)).toBe('right');
    // A control as wide as the screen is under both: the right stays.
    control.getBoundingClientRect = () =>
      ({ left: 0, right: w, top: h - 100, bottom: h - 60, width: w, height: 40 }) as DOMRect;
    expect(pinSide(card, control)).toBe('right');
  });
});

describe('a control the card asks for, kept in view', () => {
  it("is brought above the phone's bar by the least move, and never so far that its top goes under the header", () => {
    Object.defineProperty(window, 'scrollY', { configurable: true, get: () => 1000 });
    const scrollTo = vi.spyOn(window, 'scrollTo').mockImplementation(() => {});
    box(document.body, 'mantine-AppShell-header', 0, 100);
    box(document.body, 'kit-tour-phone-bar', 640, 200);
    keepAboveFoot(box(document.body, 'control', 683, 44), true);
    expect(scrollTo).toHaveBeenLastCalledWith({ top: 1000 + 683 + 44 + 16 - 640, behavior: 'auto' });
    scrollTo.mockClear();
    keepAboveFoot(box(document.body, 'control', 500, 44), true);
    expect(scrollTo).not.toHaveBeenCalled();
    keepAboveFoot(box(document.body, 'control', 130, 600), true);
    expect(scrollTo).toHaveBeenLastCalledWith({ top: 1000 + 130 - 100 - 16, behavior: 'auto' });
    scrollTo.mockRestore();
    Reflect.deleteProperty(window, 'scrollY');
  });

  it('is brought into view inside a form that scrolls alone, and the form alone moves', () => {
    const scrollTo = vi.spyOn(window, 'scrollTo').mockImplementation(() => {});
    const form = box(document.body, 'form', 100, 300);
    form.style.overflowY = 'auto';
    Object.defineProperty(form, 'scrollHeight', { configurable: true, value: 900 });
    Object.defineProperty(form, 'clientHeight', { configurable: true, value: 300 });
    let kept = 0;
    Object.defineProperty(form, 'scrollTop', {
      configurable: true,
      get: () => kept,
      set: (v: number) => (kept = v),
    });
    const control = box(form, 'control', 520, 40);
    showWithin(control);
    expect(form.scrollTop).toBe(520 + 40 - 400 + 8);
    expect(scrollTo).not.toHaveBeenCalled();
    scrollTo.mockRestore();
  });
});
