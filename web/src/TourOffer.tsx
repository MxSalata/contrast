// The header's tour button. On a first visit a visible "Hide" stands beside it until the tour is used or the suggestion
// is hidden; it never starts the tour by itself and adds no row to the page. A tour left part way through is taken up
// again at the step where it stopped, and the button then names that step; once the tour has been taken to its end
// (finished, or left at its last card with the route's end reached) it offers the tour again. "Hide" says in full what it hides, on hover,
// focus and a tap, and the button carries no unexplained mark of its own. The button's place keeps the widest it has
// been on this page, so when "Hide" goes (the tour started, or the suggestion hidden) nothing beside it in the header
// moves.
import { Button } from '@mantine/core';
import { IconRoute } from '@tabler/icons-react';
import { useLayoutEffect, useRef } from 'react';
import * as W from '@/api/words';
import { Hint } from '@/kit/components/Hint';
import { positionOf, useTour, useTourContext, welcomeDue } from '@/kit/tour';
import { HIDE_TOUR, HIDE_TOUR_HINT } from '@/panels/header/words';
import { useOpenTour, useTourTaken } from '@/openTour';
import { resumeLabel, TOUR_AGAIN } from '@/tour';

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
  const taken = useTourTaken();
  const button = useRef<HTMLButtonElement>(null);
  const place = useWidestWidth();
  const open = useOpenTour();
  return (
    <div className="header-tour tour-offer" ref={place} data-testid="header-tour-place">
      <Button
        variant={marked ? 'outline' : 'default'}
        color={marked ? 'brand' : undefined}
        size="sm"
        leftSection={<IconRoute size={16} aria-hidden />}
        onClick={open}
        ref={button}
        data-testid="header-tour"
        data-marked={marked ? 'true' : undefined}
      >
        {taken && phase === 'closed' ? TOUR_AGAIN : left ? resumeLabel(left.n) : W.TAKE_THE_TOUR}
      </Button>
      {marked ? (
        <Hint label={HIDE_TOUR_HINT} describes={false} testId="header-tour-dismiss-tooltip">
          <Button
            variant="subtle"
            color="gray"
            size="sm"
            px={8}
            className="tour-offer-hide"
            aria-label={HIDE_TOUR_HINT}
            onClick={() => {
              store.getState().dontShowAgain();
              // "Hide" goes with the suggestion: the reader stays on the tour button beside it.
              button.current?.focus();
            }}
            data-testid="header-tour-dismiss"
          >
            {HIDE_TOUR}
          </Button>
        </Hint>
      ) : null}
    </div>
  );
}
