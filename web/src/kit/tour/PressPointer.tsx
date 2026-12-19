import { IconPointer } from '@tabler/icons-react';
import { useLayoutEffect, useRef } from 'react';
import { createPortal } from 'react-dom';
import { PRESS_TRAVEL_MS, type PressPhase } from './press';

/** A point on the screen. */
export interface ScreenPoint {
  x: number;
  y: number;
}

/**
 * The press Next makes, shown before it is made: a pointer that travels from Next (`from`) to the control (`to`) in
 * PRESS_TRAVEL_MS, easing out, then a ripple of the accent ring on the control. Drawn above the page, hidden from a
 * screen reader (the card's words say what is pressed), never under reduced motion (StepHost draws none then).
 */
export function PressPointer({ from, to, phase }: { from: ScreenPoint; to: ScreenPoint; phase: PressPhase }) {
  const ref = useRef<HTMLDivElement | null>(null);
  useLayoutEffect(() => {
    const el = ref.current;
    if (!el) return;
    // Drawn at Next first, then moved in the next frame, so the move is a transition the eye can follow.
    const frame = window.requestAnimationFrame(() => {
      el.style.transform = `translate(${to.x - from.x}px, ${to.y - from.y}px)`;
    });
    return () => window.cancelAnimationFrame(frame);
  }, [from.x, from.y, to.x, to.y]);
  return createPortal(
    <>
      <div
        ref={ref}
        className="kit-tour-press-pointer"
        data-testid="kit-tour-press-pointer"
        style={{ left: from.x, top: from.y, transitionDuration: `${PRESS_TRAVEL_MS}ms` }}
        aria-hidden
      >
        <IconPointer size={24} />
      </div>
      {phase === 'ripple' ? (
        <div className="kit-tour-press-ripple" style={{ left: to.x, top: to.y }} aria-hidden />
      ) : null}
    </>,
    document.body,
  );
}
