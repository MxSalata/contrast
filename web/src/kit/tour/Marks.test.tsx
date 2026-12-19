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

  it("draws no mark where it would meet the tour's bar at the foot of a phone's screen", () => {
    // A phone's screen, 412 by 915: the figures near the top, the options' top under the bar that holds the card.
    const boxes: Record<string, [number, number, number, number]> = {
      figures: [16, 120, 380, 200],
      options: [16, 760, 380, 300],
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
          <Page names={['figures', 'options']} />
          <div className="kit-tour-phone-bar" />
          <Marks names={['figures', 'options']} />
        </>,
      );
      expect(drawn().map((m) => m.dataset.kitTourMark)).toEqual(['1']);
      expect(drawn()[0]).toHaveStyle({ left: '8px', top: '112px' });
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
