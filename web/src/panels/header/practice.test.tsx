import { act, screen, waitFor, within } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { afterEach, describe, expect, it, vi } from 'vitest';
import type { WorkspaceInfo } from '@/api/types';
import * as W from '@/api/words';
import { ONE_ROW_NOTICE, PRACTICE_WRAP, practiceText } from './Header';
import { renderHeaderPage } from './test-page';
import { LIMITS, LIMITS_LEAD, PRACTICE_LINE, PRACTICE_LINE_READ_ONLY, RESET_IDLE } from './words';

afterEach(() => {
  vi.unstubAllGlobals();
  window.location.hash = '';
  localStorage.clear();
  Object.defineProperty(window, 'scrollY', { value: 0, configurable: true });
});

describe("the header's second line", () => {
  for (const scheme of ['light', 'dark'] as const) {
    it(`says in one plain line that this is a demonstration on sample data, that nothing pressed reaches a real warehouse and that Reset puts it all back, in the ${scheme} theme`, async () => {
      localStorage.setItem('mantine-color-scheme-value', scheme);
      renderHeaderPage();
      const header = await screen.findByRole('banner');
      const line = await within(header).findByTestId('header-practice');
      await waitFor(() =>
        expect(document.documentElement).toHaveAttribute('data-mantine-color-scheme', scheme),
      );
      await waitFor(() =>
        expect(line).toHaveTextContent(
          /^Demonstration on sample data\. Nothing you press reaches a real warehouse\. Reset puts it all back\.$/,
        ),
      );
      expect(PRACTICE_LINE).toBe(line.textContent);
      // The reset the line names is there, beside it.
      expect(await within(header).findByRole('button', { name: RESET_IDLE })).toBeInTheDocument();
      // The limits are not the second thing a newcomer reads: none of them is on the line.
      for (const limit of W.LIMITS) expect(header).not.toHaveTextContent(limit);
      // The line replaces the one before it: no word of it is left.
      expect(header).not.toHaveTextContent(/Practice data:|treats .* as today|Times of your own actions/);
    });
  }

  it('draws the line sentence by sentence, each with the space before it, and leaves none out until the row is measured too narrow', async () => {
    renderHeaderPage();
    const header = await screen.findByRole('banner');
    const line = await within(header).findByTestId('header-practice');
    await waitFor(() => expect(line.querySelectorAll('[data-sentence]')).toHaveLength(3));
    const sentences = [...line.querySelectorAll('[data-sentence]')];
    expect(sentences.map((sentence) => sentence.textContent)).toEqual([
      'Demonstration on sample data.',
      ' Nothing you press reaches a real warehouse.',
      ' Reset puts it all back.',
    ]);
    for (const sentence of sentences) expect(sentence).not.toHaveAttribute('data-left-out');
  });

  it('names no reset where the workspace is read only, since it has none', async () => {
    renderHeaderPage('#/', { workspace: 'shared' });
    const header = await screen.findByRole('banner');
    const line = await within(header).findByTestId('header-practice');
    await waitFor(() => expect(line).toHaveTextContent(PRACTICE_LINE_READ_ONLY));
    expect(line).not.toHaveTextContent('Reset');
    expect(within(header).queryByRole('button', { name: RESET_IDLE })).toBeNull();
  });

  it("takes the read-only line from the workspace's own answer", () => {
    const info = (readOnly: boolean) => ({ context: { readOnly } }) as unknown as WorkspaceInfo;
    expect(practiceText(info(false))).toBe(PRACTICE_LINE);
    expect(practiceText(info(true))).toBe(PRACTICE_LINE_READ_ONLY);
    // Plain and short: three sentences at most, no figure and no date, so it holds on any start and any day.
    for (const line of [PRACTICE_LINE, PRACTICE_LINE_READ_ONLY]) {
      expect(line).not.toMatch(/\d/);
      expect(line.split('. ').length).toBeLessThanOrEqual(3);
    }
  });

  it('opens the three limits from "Limits", one press away, and closes them with Escape', async () => {
    renderHeaderPage();
    const header = await screen.findByRole('banner');
    await within(header).findByTestId('header-practice');
    const control = within(header).getByRole('button', { name: LIMITS });
    expect(control).toHaveAttribute('aria-expanded', 'false');
    const user = userEvent.setup();
    await user.click(control);
    const list = await screen.findByTestId('header-limits-list');
    expect(control).toHaveAttribute('aria-expanded', 'true');
    expect(list).toHaveTextContent(LIMITS_LEAD);
    expect(
      within(list)
        .getAllByRole('listitem')
        .map((li) => li.textContent),
    ).toEqual([...W.LIMITS]);
    await user.keyboard('{Escape}');
    await waitFor(() => expect(screen.queryByTestId('header-limits-list')).toBeNull());
  });

  it('marks the header while the page is scrolled, so its lower edge fades into the page, and not at the top', async () => {
    renderHeaderPage();
    const header = await screen.findByRole('banner');
    expect(header).not.toHaveAttribute('data-scrolled');
    act(() => {
      Object.defineProperty(window, 'scrollY', { value: 400, configurable: true });
      window.dispatchEvent(new Event('scroll'));
    });
    expect(header).toHaveAttribute('data-scrolled', 'true');
    act(() => {
      Object.defineProperty(window, 'scrollY', { value: 0, configurable: true });
      window.dispatchEvent(new Event('scroll'));
    });
    expect(header).not.toHaveAttribute('data-scrolled');
  });

  describe('where the row cannot be one row', () => {
    /** The drawn width of each sentence, by its words, and the row's room: jsdom lays nothing out. */
    let widths: number[] = [];
    const ROOM = 700;
    let restore: (() => void)[] = [];
    const layOut = () => {
      vi.stubGlobal('matchMedia', (query: string) => ({
        matches: query === ONE_ROW_NOTICE,
        media: query,
        onchange: null,
        addListener: () => {},
        removeListener: () => {},
        addEventListener: () => {},
        removeEventListener: () => {},
        dispatchEvent: () => false,
      }));
      const rects = vi.spyOn(HTMLElement.prototype, 'getBoundingClientRect').mockImplementation(function (
        this: HTMLElement,
      ) {
        const at = [...(this.parentElement?.children ?? [])].indexOf(this);
        const width = this.hasAttribute('data-sentence') ? (widths[at] ?? 0) : 0;
        return { top: 0, bottom: 20, left: 0, right: width, width, height: 20 } as DOMRect;
      });
      Object.defineProperty(HTMLElement.prototype, 'clientWidth', {
        configurable: true,
        get(this: HTMLElement) {
          return this.classList.contains('header-limits') ? ROOM : 0;
        },
      });
      // The row's own padding and gap, which jsdom does not compute: none.
      const real = window.getComputedStyle.bind(window);
      const styles = vi.spyOn(window, 'getComputedStyle').mockImplementation((el, pseudo) => {
        const style = real(el, pseudo);
        if (!el.classList.contains('header-limits')) return style;
        return new Proxy(style, {
          get: (target, key) => {
            if (key === 'paddingLeft' || key === 'paddingRight' || key === 'columnGap') return '0px';
            const value: unknown = Reflect.get(target, key);
            return typeof value === 'function' ? (value as () => unknown).bind(target) : value;
          },
        });
      });
      restore.push(() => rects.mockRestore());
      restore.push(() => styles.mockRestore());
      restore.push(() => delete (HTMLElement.prototype as { clientWidth?: number }).clientWidth);
    };
    afterEach(() => {
      for (const undo of restore) undo();
      restore = [];
    });

    it('wraps, with no sentence left out, in a browser that cannot measure the row', async () => {
      vi.stubGlobal('ResizeObserver', undefined);
      renderHeaderPage();
      const header = await screen.findByRole('banner');
      const line = await within(header).findByTestId('header-practice');
      await waitFor(() => expect(line.querySelectorAll('[data-sentence]')).toHaveLength(3));
      expect(within(header).getByTestId('header-limits')).toHaveAttribute(PRACTICE_WRAP);
      for (const sentence of line.querySelectorAll('[data-sentence]'))
        expect(sentence).not.toHaveAttribute('data-left-out');
    });

    it('wraps, with no sentence left out, where not even the first sentence fits beside the controls', async () => {
      layOut();
      widths = [ROOM, 290, 150];
      renderHeaderPage();
      const header = await screen.findByRole('banner');
      const line = await within(header).findByTestId('header-practice');
      await waitFor(() => expect(within(header).getByTestId('header-limits')).toHaveAttribute(PRACTICE_WRAP));
      for (const sentence of line.querySelectorAll('[data-sentence]'))
        expect(sentence).not.toHaveAttribute('data-left-out');
    });

    it('gives the middle sentence way while the workspace line also holds the time of the last reset, and takes it back when that line narrows again', async () => {
      layOut();
      // The workspace line's drawn width, and each observed element's callback, so its change of size can be told.
      let side = 0;
      const rects = vi.mocked(HTMLElement.prototype.getBoundingClientRect);
      const drawn = rects.getMockImplementation()!;
      rects.mockImplementation(function (this: HTMLElement) {
        if (!this.classList.contains('header-workspace')) return drawn.call(this);
        return { top: 0, bottom: 20, left: 0, right: side, width: side, height: 20 } as DOMRect;
      });
      const observed = new Map<Element, ResizeObserverCallback>();
      vi.stubGlobal(
        'ResizeObserver',
        class {
          heard: ResizeObserverCallback;
          constructor(heard: ResizeObserverCallback) {
            this.heard = heard;
          }
          observe(el: Element) {
            observed.set(el, this.heard);
          }
          unobserve() {}
          disconnect() {}
        },
      );
      const resized = (el: Element) =>
        act(() => observed.get(el)?.([{ target: el } as ResizeObserverEntry], {} as ResizeObserver));
      widths = [200, 290, 150];
      renderHeaderPage();
      const header = await screen.findByRole('banner');
      const line = await within(header).findByTestId('header-practice');
      await waitFor(() => expect(line.querySelectorAll('[data-sentence]')).toHaveLength(3));
      const workspace = within(header).getByTestId('header-workspace');
      await waitFor(() => expect(observed.has(workspace)).toBe(true));
      expect(line.querySelectorAll('[data-left-out]')).toHaveLength(0);
      // The time of the last reset joins the workspace line: the whole line no longer fits beside it.
      side = 106;
      resized(workspace);
      await waitFor(() => expect(line.querySelectorAll('[data-left-out]')).toHaveLength(1));
      expect(line.querySelectorAll('[data-sentence]')[1]).toHaveAttribute('data-left-out');
      side = 0;
      resized(workspace);
      await waitFor(() => expect(line.querySelectorAll('[data-left-out]')).toHaveLength(0));
    });

    it('measures the row again once the web fonts are ready, and keeps the longest form that then fits', async () => {
      layOut();
      let ready = () => {};
      const fonts = {
        ready: new Promise<void>((resolve) => {
          ready = resolve;
        }),
        addEventListener: vi.fn(),
        removeEventListener: vi.fn(),
      };
      Object.defineProperty(document, 'fonts', { configurable: true, value: fonts });
      restore.push(() => delete (document as { fonts?: unknown }).fonts);
      // Drawn first in a wider fallback type: only the first and last sentences fit.
      widths = [250, 360, 190];
      renderHeaderPage();
      const header = await screen.findByRole('banner');
      const line = await within(header).findByTestId('header-practice');
      await waitFor(() => expect(line.querySelectorAll('[data-left-out]')).toHaveLength(1));
      expect(within(header).getByTestId('header-limits')).not.toHaveAttribute(PRACTICE_WRAP);
      // The web fonts arrive, narrower: the whole line fits.
      widths = [200, 290, 150];
      await act(async () => {
        ready();
        await fonts.ready;
      });
      await waitFor(() => expect(line.querySelectorAll('[data-left-out]')).toHaveLength(0));
      expect(fonts.addEventListener).toHaveBeenCalledWith('loadingdone', expect.any(Function));
    });
  });
});
