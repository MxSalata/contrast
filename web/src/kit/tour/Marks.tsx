import { useEffect, useState } from 'react';
import { createPortal } from 'react-dom';
import { markedElements, spotOf } from './markSpots';

/** Where a mark stands: over the top left corner of its section, on the screen. */
interface Spot {
  n: number;
  x: number;
  y: number;
  away?: 'down';
}

/**
 * The step's numbered marks: a small circle with its number beside each section the card's words number (spotOf),
 * drawn above the page and following its section as the page or its box scrolls and as the window's size changes. A section not on the page has no mark. The marks are hidden from a screen reader: the card's words say
 * what each number is.
 */
export function Marks({ names }: { names: readonly string[] }) {
  const [spots, setSpots] = useState<Spot[]>([]);
  const key = names.join('\n');
  useEffect(() => {
    const list = key ? key.split('\n') : [];
    let frame = 0;
    const measure = () => {
      frame = 0;
      const next: Spot[] = [];
      markedElements(list).forEach((el, i) => {
        if (!el || !el.isConnected) return;
        const spot = spotOf(el);
        if (spot) next.push({ n: i + 1, ...spot });
      });
      setSpots((was) =>
        was.length === next.length &&
        was.every(
          (s, i) => s.n === next[i].n && s.x === next[i].x && s.y === next[i].y && s.away === next[i].away,
        )
          ? was
          : next,
      );
    };
    const soon = () => {
      if (!frame) frame = window.requestAnimationFrame(measure);
    };
    measure();
    // Late sections (a window's answer arriving) and moves the page makes by itself are caught by a slow look.
    const timer = window.setInterval(soon, 250);
    window.addEventListener('scroll', soon, { capture: true, passive: true });
    window.addEventListener('resize', soon);
    return () => {
      window.cancelAnimationFrame(frame);
      window.clearInterval(timer);
      window.removeEventListener('scroll', soon, { capture: true });
      window.removeEventListener('resize', soon);
    };
  }, [key]);
  if (!spots.length) return null;
  return createPortal(
    <div className="kit-tour-marks" aria-hidden>
      {spots.map((s) => (
        <span
          key={s.n}
          className="kit-tour-mark"
          data-kit-tour-mark={s.n}
          data-away={s.away}
          style={{ left: s.x, top: s.y }}
        >
          {s.n}
        </span>
      ))}
    </div>,
    document.body,
  );
}
