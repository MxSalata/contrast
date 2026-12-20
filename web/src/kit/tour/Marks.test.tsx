import { render, screen } from '@testing-library/react';
import { describe, expect, it, vi } from 'vitest';
import { Marks } from './Marks';
import { showMark } from './markSpots';

function Page({ names }: { names: string[] }) {
  return (
    <main>
      {names.map((n) => (
        <section key={n} data-kit-tour={n}>
          {n}
        </section>
      ))}
    </main>
  );
}

const drawn = () => Array.from(document.querySelectorAll<HTMLElement>('[data-kit-tour-mark]'));

describe('Marks', () => {
  it('draws one numbered mark for each section on the page, in order, hidden from a screen reader', () => {
    render(
      <>
        <Page names={['needs', 'left', 'shipments']} />
        <Marks names={['needs', 'left', 'shipments']} />
      </>,
    );
    expect(drawn().map((m) => m.textContent)).toEqual(['1', '2', '3']);
    expect(drawn().map((m) => m.dataset.kitTourMark)).toEqual(['1', '2', '3']);
    expect(drawn()[0].closest('[aria-hidden]')).not.toBeNull();
  });

  it('draws no mark for a name the page does not carry, and keeps the others their numbers', () => {
    render(
      <>
        <Page names={['figures', 'options']} />
        <Marks names={['figures', 'options', 'pick']} />
      </>,
    );
    expect(drawn().map((m) => m.dataset.kitTourMark)).toEqual(['1', '2']);
  });

  it("draws no mark where it would meet the tour's bar at the foot of a phone's screen, or below it", () => {
    // A phone's screen, 412 by 915: the figures near the top, the options' top under the bar that holds the card, the
    // deliveries further down the page, below the screen's foot.
    const boxes: Record<string, [number, number, number, number]> = {
      figures: [16, 120, 380, 200],
      options: [16, 760, 380, 300],
      deliveries: [16, 1100, 380, 200],
      bar: [8, 620, 396, 287],
    };
    const spy = vi.spyOn(Element.prototype, 'getBoundingClientRect');
    spy.mockImplementation(function (this: Element) {
      const name = this.classList.contains('kit-tour-phone-bar') ? 'bar' : this.getAttribute('data-kit-tour');
      const [x, y, w, h] = boxes[name ?? ''] ?? [0, 0, 0, 0];
      return { x, y, left: x, top: y, width: w, height: h, right: x + w, bottom: y + h } as DOMRect;
    });
    try {
      render(
        <>
          <Page names={['figures', 'options', 'deliveries']} />
          <div className="kit-tour-phone-bar" />
          <Marks names={['figures', 'options', 'deliveries']} />
        </>,
      );
      expect(drawn().map((m) => m.dataset.kitTourMark)).toEqual(['1']);
      expect(drawn()[0]).toHaveStyle({ left: '8px', top: '112px' });
    } finally {
      spy.mockRestore();
    }
  });

  it("stands a mark whose section is further down its box just inside the box's foot, pointing down", () => {
    // A window's content at 1280 by 800 (its box from 170 to 780): the needs in view, the shipments far below it.
    const boxes: Record<string, [number, number, number, number]> = {
      needs: [420, 620, 200, 30],
      shipments: [412, 1300, 840, 200],
      above: [412, -400, 840, 100],
      content: [400, 170, 870, 610],
    };
    const spy = vi.spyOn(Element.prototype, 'getBoundingClientRect');
    spy.mockImplementation(function (this: Element) {
      const name = this.classList.contains('content') ? 'content' : this.getAttribute('data-kit-tour');
      const [x, y, w, h] = boxes[name ?? ''] ?? [0, 0, 0, 0];
      return { x, y, left: x, top: y, width: w, height: h, right: x + w, bottom: y + h } as DOMRect;
    });
    // As a browser says of an element it does not draw (jsdom has no layout).
    const had = Object.getOwnPropertyDescriptor(Element.prototype, 'checkVisibility');
    Object.defineProperty(Element.prototype, 'checkVisibility', {
      configurable: true,
      value(this: HTMLElement) {
        return this.style.display !== 'none';
      },
    });
    try {
      render(
        <div className="content" style={{ overflowY: 'auto' }}>
          <Page names={['needs', 'shipments', 'above']} />
          <section data-kit-tour="hidden" style={{ display: 'none' }}>
            hidden
          </section>
          <Marks names={['needs', 'shipments', 'above', 'hidden']} />
        </div>,
      );
      const [needs, shipments] = drawn();
      expect(needs).toHaveStyle({ left: '412px', top: '612px' });
      expect(needs.dataset.away).toBeUndefined();
      // On the screen, inside the box's foot, with room under it for its arrow down, and in the box's left padding,
      // clear of the words that start at the section's left.
      expect(shipments).toHaveStyle({ left: '402px', top: '744px' });
      expect(shipments.dataset.away).toBe('down');
      // Above its box a section has no mark, nor one the page does not draw (display none).
      expect(drawn().map((m) => m.dataset.kitTourMark)).toEqual(['1', '2']);
    } finally {
      if (had) Object.defineProperty(Element.prototype, 'checkVisibility', had);
      else delete (Element.prototype as { checkVisibility?: unknown }).checkVisibility;
      spy.mockRestore();
    }
  });

  it("passes over a wide table's sideways scroll box to the box that scrolls it up and down", () => {
    const boxes: Record<string, [number, number, number, number]> = {
      needs: [420, 1300, 200, 30],
      wide: [412, 1290, 840, 300],
      content: [400, 170, 870, 610],
    };
    const spy = vi.spyOn(Element.prototype, 'getBoundingClientRect');
    spy.mockImplementation(function (this: Element) {
      const name = this.classList.contains('content')
        ? 'content'
        : this.classList.contains('wide')
          ? 'wide'
          : this.getAttribute('data-kit-tour');
      const [x, y, w, h] = boxes[name ?? ''] ?? [0, 0, 0, 0];
      return { x, y, left: x, top: y, width: w, height: h, right: x + w, bottom: y + h } as DOMRect;
    });
    try {
      render(
        <div className="content" style={{ overflowY: 'auto' }}>
          <div className="wide" style={{ overflowX: 'auto', overflowY: 'auto' }}>
            <Page names={['needs']} />
          </div>
          <Marks names={['needs']} />
        </div>,
      );
      // Below the window's content, so at its foot pointing down; not "up" inside the table's own box.
      expect(drawn()[0].dataset.away).toBe('down');
      expect(drawn()[0]).toHaveStyle({ top: '744px' });
    } finally {
      spy.mockRestore();
    }
  });

  it('brings a numbered section into view as little as that takes, and pulses its mark only with motion allowed', () => {
    render(
      <>
        <Page names={['needs', 'left', 'shipments']} />
        <Marks names={['needs', 'left', 'shipments']} />
      </>,
    );
    const into = vi.fn();
    const shipments = screen.getByText('shipments');
    shipments.scrollIntoView = into;
    showMark(['needs', 'left', 'shipments'], 3, true);
    expect(into).toHaveBeenCalledWith({ block: 'nearest', inline: 'nearest', behavior: 'auto' });
    expect(drawn()[2].dataset.pulse).toBeUndefined();
    showMark(['needs', 'left', 'shipments'], 3, false);
    expect(into).toHaveBeenLastCalledWith({ block: 'nearest', inline: 'nearest', behavior: 'smooth' });
    expect(drawn()[2].dataset.pulse).toBe('true');
  });
});
