import { useLayoutEffect, useRef } from 'react';

/** The room the veil's frame leaves round the card and the section's ring. */
const FRAME_PAD_PX = 12;

/**
 * The reveal overlay: a veil over the page outside the step's card and its section, so the eye goes to them. It is a
 * frame drawn round the two, whose shadow is the veil (tour.css, `.kit-tour-overlay`): the content keeps its own
 * colours, the veil's strength keeps text under it at 4.5:1 (veil.ts), and it takes no pointer events, so the page
 * still answers. It follows the two as the page scrolls or resizes, writing its own style with no render. High contrast
 * and forced colours draw none.
 */
export function TourOverlay({ host, target }: { host: HTMLElement; target: HTMLElement }) {
  const ref = useRef<HTMLDivElement | null>(null);
  useLayoutEffect(() => {
    const frame = ref.current;
    if (!frame) return;
    let raf = 0;
    const place = () => {
      raf = 0;
      const a = host.getBoundingClientRect();
      const b = target.getBoundingClientRect();
      const top = Math.min(a.top, b.top) - FRAME_PAD_PX;
      const left = Math.min(a.left, b.left) - FRAME_PAD_PX;
      const bottom = Math.max(a.bottom, b.bottom) + FRAME_PAD_PX;
      const right = Math.max(a.right, b.right) + FRAME_PAD_PX;
      Object.assign(frame.style, {
        top: `${top}px`,
        left: `${left}px`,
        width: `${Math.max(0, right - left)}px`,
        height: `${Math.max(0, bottom - top)}px`,
      });
    };
    const soon = () => {
      if (!raf) raf = window.requestAnimationFrame(place);
    };
    place();
    window.addEventListener('scroll', soon, { passive: true, capture: true });
    window.addEventListener('resize', soon);
    const ro = new ResizeObserver(soon);
    ro.observe(host);
    ro.observe(target);
    return () => {
      if (raf) window.cancelAnimationFrame(raf);
      window.removeEventListener('scroll', soon, true);
      window.removeEventListener('resize', soon);
      ro.disconnect();
    };
  }, [host, target]);
  return <div ref={ref} className="kit-tour-overlay" data-testid="kit-tour-overlay" aria-hidden />;
}
