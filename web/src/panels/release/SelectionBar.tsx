// The bar of the ticked orders: while any order is ticked it stands at the foot of the Orders card and stays in view as
// the board scrolls (on a phone, at the foot of the screen), with how many are ticked and their baskets, "Clear", and
// the Release region's own button for the ticked orders under the same words. It is drawn by the Release region, so
// the two buttons always say the same and open the same review; it covers nothing (release.css).
import { Button, Text } from '@mantine/core';
import { useLayoutEffect, useRef } from 'react';
import * as R from './words';

/** The custom property the page's foot reads on a phone, so the last row and what follows can scroll clear of the bar. */
const ROOM = '--selection-bar-room';

export interface SelectionBarProps {
  /** The bar's line, from the same ticks the Release region's button counts. */
  line: string;
  /** The words of the Release region's button for the ticked orders. */
  reviewWords: string;
  /** Off whenever the Release region's button is off. */
  reviewDisabled: boolean;
  onReview(): void;
  onClear(): void;
}

export function SelectionBar({ line, reviewWords, reviewDisabled, onReview, onClear }: SelectionBarProps) {
  const bar = useRef<HTMLDivElement>(null);
  // Its height, kept on the page's root while it stands, for the room at the page's foot (release.css uses it on a
  // phone, where the bar is pinned to the screen's foot rather than standing in the card).
  useLayoutEffect(() => {
    const el = bar.current;
    if (!el) return;
    const root = document.documentElement;
    const keep = () => root.style.setProperty(ROOM, `${Math.ceil(el.getBoundingClientRect().height)}px`);
    keep();
    const watch = typeof ResizeObserver === 'undefined' ? null : new ResizeObserver(keep);
    watch?.observe(el);
    return () => {
      watch?.disconnect();
      root.style.removeProperty(ROOM);
    };
  }, []);
  return (
    <div
      ref={bar}
      role="group"
      aria-label={R.TICKED_ORDERS}
      className="selection-bar"
      data-testid="selection-bar"
    >
      <Text size="sm" fw={600} className="selection-bar-line" data-testid="selection-bar-line">
        {line}
      </Text>
      <div className="selection-bar-actions">
        <Button variant="default" onClick={onClear} data-testid="selection-bar-clear">
          {R.CLEAR}
        </Button>
        <Button
          variant="filled"
          disabled={reviewDisabled}
          onClick={onReview}
          data-testid="selection-bar-review"
        >
          {reviewWords}
        </Button>
      </div>
    </div>
  );
}
