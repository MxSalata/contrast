// The guided tour: import from '@/kit/tour'. README.md says how to write a tour for an app.
export * from './types';
export * from './controller';
export { createTourStorage, tourKey, WELCOME_SNOOZE_MS, type TourStorage } from './storage';
export { createTourStore, type TourPhase, type TourState, type TourStore } from './store';
export { useTour, useTourContext } from './context';
export {
  TOUR_ATTR,
  TOUR_ACTION_ATTR,
  STICKY_ATTR,
  TARGET_WAIT_MS,
  tourSelector,
  actionSelector,
  waitForTarget,
  useMenuHandOver,
} from './reveal';
export {
  tourCard,
  tourDock,
  tourDockWords,
  tourTarget,
  useTourCardShown,
  useTourDockElement,
  useTourDockWords,
  useTourTarget,
  type DockWords,
} from './dock';
export { VEIL } from './veil';
export { TourProvider, type TourProviderProps } from './TourProvider';
export { TourMenu } from './TourMenu';
export { TourDock } from './TourDock';
export { TourCard, type TourCardProps } from './TourCard';
export { TourButton } from './TourButton';
export { choosePlace, meets, type Box, type Place, type Side } from './place';
