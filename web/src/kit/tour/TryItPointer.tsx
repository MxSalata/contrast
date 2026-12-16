import { autoUpdate, computePosition, flip, offset, shift } from '@floating-ui/react';
import { IconArrowDown } from '@tabler/icons-react';
import { useEffect, useRef } from 'react';
import { createPortal } from 'react-dom';
import type { Motion } from './motion';

/**
 * The pointer beside a control a step invites the reader to try: an arrow and "Try it", placed by Floating UI above
 * the control's start (flipped or shifted to stay on the screen), so it never covers the control or widens the page.
 */
export function TryItPointer({ control, motion }: { control: HTMLElement; motion: Motion }) {
  const ref = useRef<HTMLDivElement | null>(null);
  useEffect(() => {
    const pointer = ref.current;
    // Only where the page is laid out: jsdom has no layout, and no IntersectionObserver
    if (!pointer || typeof IntersectionObserver === 'undefined') return;
    const place = () =>
      void computePosition(control, pointer, {
        placement: 'top-start',
        strategy: 'absolute',
        middleware: [offset(10), flip(), shift({ padding: 8 })],
      }).then(({ x, y }) => {
        pointer.style.left = `${x}px`;
        pointer.style.top = `${y}px`;
      });
    return autoUpdate(control, pointer, place);
  }, [control]);
  return createPortal(
    <div
      ref={ref}
      style={{ position: 'absolute', left: 0, top: 0 }}
      className="kit-tour-pointer kit-tour-try-pointer"
      data-kit-motion={motion}
      data-testid="kit-tour-try-pointer"
      aria-hidden
    >
      <IconArrowDown size={16} />
      <span>Try it</span>
    </div>,
    document.body,
  );
}
