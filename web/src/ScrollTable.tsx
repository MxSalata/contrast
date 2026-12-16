// A table that may be wider than the screen. On a narrow screen it scrolls sideways inside its own box, and a line
// above it says so, shown only while the table is wider than the box (a phone, a narrow window).
import { Table, Text } from '@mantine/core';
import { IconArrowsHorizontal } from '@tabler/icons-react';
import { useEffect, useRef, useState, type ReactNode } from 'react';
import * as W from '@/api/words';
import { hidesSideways } from '@/sideways';

/** The width of the edge the box draws on its far side while the table is wider (none while it fits). */
function edgeOf(el: HTMLElement): number {
  if (!el.hasAttribute('data-wider')) return 0;
  return parseFloat(getComputedStyle(el).borderInlineEndWidth) || 0;
}

export function ScrollTable({ minWidth, children }: { minWidth: number; children: ReactNode }) {
  const box = useRef<HTMLDivElement>(null);
  const [wider, setWider] = useState(false);
  const [slack, setSlack] = useState(false);
  useEffect(() => {
    const el = box.current;
    if (!el || typeof ResizeObserver === 'undefined') return;
    const check = () => {
      const edge = edgeOf(el);
      setWider(hidesSideways(el.scrollWidth, el.clientWidth, edge));
      setSlack(el.scrollWidth > el.clientWidth + edge);
    };
    const watch = new ResizeObserver(check);
    watch.observe(el);
    // The table itself too: its rows arrive after the box is drawn, and may make it wider while the box keeps its size.
    if (el.firstElementChild) watch.observe(el.firstElementChild);
    check();
    return () => watch.disconnect();
  }, []);
  return (
    <>
      {wider ? (
        <Text size="xs" c="dimmed" className="app-scroll-cue" data-testid="scroll-cue">
          <IconArrowsHorizontal size={14} aria-hidden />
          {W.SCROLL_SIDEWAYS}
        </Text>
      ) : null}
      <Table.ScrollContainer
        ref={box}
        minWidth={minWidth}
        type="native"
        className="app-scroll"
        data-wider={wider ? '' : undefined}
        // A table that runs past its box only by the engine's few pixels of padding does not scroll by them. Clipped,
        // not hidden: the box stays no scrolling box of its own, so the board's heading row still sticks to the page.
        style={!wider && slack ? { overflowX: 'clip' } : undefined}
      >
        {children}
      </Table.ScrollContainer>
    </>
  );
}
