// The header's tour button. On a first visit it is marked, in the brand's orange with a dot, until the tour is used or
// the mark is hidden; it never starts the tour by itself and adds no row to the page. A tour left part way through is
// taken up again at the step where it stopped, and the button then names that step. The cross that hides the mark says
// what it does, on hover, focus and a tap. The button's place keeps the widest it has been on this page, so when the
// mark goes (the tour started, or the mark hidden) nothing beside it in the header moves.
import { ActionIcon, Button } from '@mantine/core';
import { IconRoute, IconX } from '@tabler/icons-react';
import { useLayoutEffect, useRef } from 'react';
import * as W from '@/api/words';
import { Hint } from '@/kit/components/Hint';
import { positionOf, useTour, useTourContext, welcomeDue } from '@/kit/tour';
import { HIDE_TOUR_HINT } from '@/panels/header/words';
import { resumeLabel, TOUR_ROUTE } from '@/tour';

/**
 * Keeps an element at least as wide as it has been since it was drawn: its width is measured after each change of its
 * contents and of the window, and its minimum width follows the widest seen.
 */
function useWidestWidth() {
  const ref = useRef<HTMLDivElement>(null);
  const widest = useRef(0);
  useLayoutEffect(() => {
    const el = ref.current;
    if (!el) return;
    const measure = () => {
      const width = Math.ceil(el.getBoundingClientRect().width);
      if (width <= widest.current) return;
      widest.current = width;
      el.style.minWidth = `${width}px`;
    };
    measure();
    if (typeof ResizeObserver === 'undefined') return;
    const watch = new ResizeObserver(measure);
    watch.observe(el);
    return () => watch.disconnect();
  });
  return ref;
}

export function TourOffer() {
  const { tour, store } = useTourContext();
  const progress = useTour((s) => s.progress);
  const phase = useTour((s) => s.phase);
  const marked = welcomeDue(progress);
  // A tour left part way through: the button says so, with the step it takes up again at.
  const left = phase === 'closed' ? positionOf(tour, progress) : undefined;
  const button = useRef<HTMLButtonElement>(null);
  const place = useWidestWidth();
  const open = () => {
    const s = store.getState();
    if (s.progress.at) s.resume();
    else s.begin(TOUR_ROUTE);
  };
  return (
    <div className="header-tour tour-offer" ref={place} data-testid="header-tour-place">
      <Button
        variant={marked ? 'outline' : 'default'}
        color={marked ? 'brand' : undefined}
        size="sm"
        leftSection={<IconRoute size={16} aria-hidden />}
        rightSection={marked ? <span className="tour-offer-dot" aria-hidden /> : undefined}
        onClick={open}
        ref={button}
        data-testid="header-tour"
        data-marked={marked ? 'true' : undefined}
      >
        {left ? resumeLabel(left.n) : W.TAKE_THE_TOUR}
      </Button>
      {marked ? (
        <Hint label={HIDE_TOUR_HINT} describes={false} testId="header-tour-dismiss-tooltip">
          <ActionIcon
            variant="subtle"
            color="gray"
            size="lg"
            aria-label={HIDE_TOUR_HINT}
            onClick={() => {
              store.getState().dontShowAgain();
              // The hide control goes with the mark: the reader stays on the tour button beside it.
              button.current?.focus();
            }}
            data-testid="header-tour-dismiss"
          >
            <IconX size={16} aria-hidden />
          </ActionIcon>
        </Hint>
      ) : null}
    </div>
  );
}
