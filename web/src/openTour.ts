// What the tour's button does when pressed, shared by the header's button and the menu's entry: carries on from the
// card the reader left, or starts the judges' route from its first card. A tour taken to its end (finished, or left at
// its last card once the route's end is reached) starts again from its first card: there is no step left to take up.
import { positionOf, useTour, useTourContext } from '@/kit/tour';
import { routeEndedFor, TOUR_CHAPTER, TOUR_ROUTE } from '@/tour';

/** Whether the tour has been taken to its end: finished, or left at its last card with the route's end reached. */
export function useTourTaken(): boolean {
  const { tour, role } = useTourContext();
  const progress = useTour((s) => s.progress);
  if (!progress.at) return progress.completed.includes(TOUR_CHAPTER);
  return !!positionOf(tour, progress)?.last && routeEndedFor(role);
}

export function useOpenTour(): () => void {
  const { store } = useTourContext();
  const taken = useTourTaken();
  return () => {
    const s = store.getState();
    if (s.progress.at && !taken) s.resume();
    else s.begin(TOUR_ROUTE);
  };
}
