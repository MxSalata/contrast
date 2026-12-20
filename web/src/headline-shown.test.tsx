import { screen, waitFor, within } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest';
import { renderPage } from '@/test/app';

/** Long enough for a busy machine; a quiet one answers well before. */
const WAIT = 20_000;
/** Where the page's sticky header ends, and where the board's headline stands with the page at its top. */
const HEADER = 90;
const HEADLINE_AT = 150;
const HEADLINE_H = 40;

/**
 * jsdom neither scrolls nor lays out: the page's scroll is kept here, moved by scrollTo and read by scrollY, and the
 * header and the headline, however often they are drawn, have the boxes a browser would give them at that scroll.
 */
function laidOutPage() {
  const page = { y: 0 };
  vi.spyOn(window, 'scrollY', 'get').mockImplementation(() => page.y);
  const scrollTo = vi.fn((x: number | ScrollToOptions, y?: number) => {
    page.y = typeof x === 'number' ? (y ?? 0) : (x.top ?? page.y);
    window.dispatchEvent(new Event('scroll'));
  });
  window.scrollTo = scrollTo as unknown as typeof window.scrollTo;
  const scrollBy = (y: number) => {
    page.y = y;
    window.dispatchEvent(new Event('scroll'));
  };
  const drawn = Element.prototype.getBoundingClientRect;
  vi.spyOn(Element.prototype, 'getBoundingClientRect').mockImplementation(function (this: Element) {
    if (this.matches('.app-header')) return { top: 0, bottom: HEADER, height: HEADER } as DOMRect;
    if (this.matches('[data-testid="headline"]'))
      return {
        top: HEADLINE_AT - page.y,
        bottom: HEADLINE_AT - page.y + HEADLINE_H,
        height: HEADLINE_H,
      } as DOMRect;
    return drawn.call(this);
  });
  return { page, scrollTo, scrollBy };
}

/** The browser's animations: each call kept, so a test can say that none draws a ring round the headline. */
const animate = vi.fn(() => ({ onfinish: null, oncancel: null }) as unknown as Animation);

beforeEach(() => {
  HTMLElement.prototype.animate = animate as unknown as HTMLElement['animate'];
});
afterEach(() => {
  vi.restoreAllMocks();
  animate.mockClear();
  Reflect.deleteProperty(HTMLElement.prototype, 'animate');
  window.location.hash = '';
  localStorage.clear();
});

describe("the board's headline after a release and on the way back", () => {
  it('is brought whole under the header after a release, from wherever the page stood, with no ring', async () => {
    renderPage('#/');
    const { page, scrollBy } = laidOutPage();
    const release = await screen.findByRole('region', { name: 'Release' }, { timeout: WAIT });
    const review = await within(release).findByRole(
      'button',
      { name: /Review today's release/ },
      { timeout: WAIT },
    );
    scrollBy(600);
    const user = userEvent.setup();
    await user.click(review);
    await user.click(await screen.findByTestId('release-approve', {}, { timeout: WAIT }));
    const headline = screen.getByTestId('headline');
    await waitFor(() => expect(page.y).toBe(HEADLINE_AT - HEADER - 8), { timeout: WAIT });
    // The headline is not a control: nothing rings it and it takes no focus, which stays on the new Packing list.
    expect(animate.mock.contexts).not.toContain(headline);
    expect(headline).not.toHaveAttribute('data-headline-marked');
    expect(headline).not.toHaveAttribute('tabindex');
    expect(headline.contains(document.activeElement)).toBe(false);
  }, 60_000);

  it('is brought whole under the header on the way back when the header cut it, and left alone far down the board', async () => {
    renderPage('#/');
    const { page, scrollBy } = laidOutPage();
    const shortages = await screen.findByRole('region', { name: 'Shortages' }, { timeout: WAIT });
    await screen.findByRole('region', { name: 'Orders' }, { timeout: WAIT });
    const user = userEvent.setup();
    // The page a little down: the header cuts the headline.
    scrollBy(100);
    await user.click(within(shortages).getByRole('link', { name: 'See the shortage' }));
    await screen.findByTestId('shortage-heading', {}, { timeout: WAIT });
    await user.click(screen.getByRole('link', { name: 'Back to the board' }));
    await screen.findByRole('region', { name: 'Orders' }, { timeout: WAIT });
    await waitFor(() => expect(page.y).toBe(HEADLINE_AT - HEADER - 8), { timeout: WAIT });
    expect(animate.mock.contexts).not.toContain(screen.getByTestId('headline'));

    // Far down the board: the way back returns the reader there.
    scrollBy(900);
    await user.click(screen.getAllByRole('link', { name: 'See the shortage' })[0]!);
    await screen.findByTestId('shortage-heading', {}, { timeout: WAIT });
    await user.click(screen.getByRole('link', { name: 'Back to the board' }));
    await screen.findByRole('region', { name: 'Orders' }, { timeout: WAIT });
    await waitFor(() => expect(page.y).toBe(900));
    await new Promise((r) => setTimeout(r, 1_000));
    expect(page.y).toBe(900);
    expect(animate.mock.contexts).not.toContain(screen.getByTestId('headline'));
  }, 60_000);
});
