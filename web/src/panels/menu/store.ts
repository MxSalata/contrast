// What the menu shares with the controls it stands for. The menu opens nothing of its own: it asks the control that
// opens a view today to open it, and reads which view is shown, so it can mark it.
import { create } from 'zustand';

/** The two ways the board shows its orders. */
export type BoardView = 'table' | 'calendar';

interface MenuState {
  /** Whether the menu's drawer is open. */
  opened: boolean;
  /** The board's view as the board draws it; null while no board is on the page. */
  boardView: BoardView | null;
  /** A view the menu asked the board for, taken by the board as it is drawn (at once when it is on the page). */
  boardAsked: BoardView | null;
  /** "How this was calculated" asked for from the menu, taken by the header's own button. */
  howAsked: boolean;
}

const useMenuStore = create<MenuState>(() => ({
  opened: false,
  boardView: null,
  boardAsked: null,
  howAsked: false,
}));

export const useMenuOpened = () => useMenuStore((s) => s.opened);
export const setMenuOpened = (opened: boolean) => useMenuStore.setState({ opened });

/** The board's view, for the menu to mark. */
export const useBoardView = () => useMenuStore((s) => s.boardView);
/** The board says which view it draws (null as it leaves the page). */
export const setBoardView = (boardView: BoardView | null) => useMenuStore.setState({ boardView });

/** The view the menu asked the board for, until the board takes it. */
export const peekBoardAsked = () => useMenuStore.getState().boardAsked;
export const askBoard = (view: BoardView) => useMenuStore.setState({ boardAsked: view });
/** Calls `fn` with each view the menu asks for while the board is on the page; returns the unsubscribe. */
export const onBoardAsked = (fn: (view: BoardView) => void) =>
  useMenuStore.subscribe((s, prev) => {
    if (s.boardAsked && s.boardAsked !== prev.boardAsked) fn(s.boardAsked);
  });
/** The board takes what was asked: the request is cleared and returned. */
export function takeBoardAsked(): BoardView | null {
  const asked = useMenuStore.getState().boardAsked;
  if (asked) useMenuStore.setState({ boardAsked: null });
  return asked;
}

/** "How this was calculated", asked for from the menu, until the header's button takes it. */
export const askHow = () => useMenuStore.setState({ howAsked: true });
export const takeHowAsked = () => useMenuStore.setState({ howAsked: false });
/** Calls `fn` each time the menu asks for "How this was calculated"; returns the unsubscribe. */
export const onHowAsked = (fn: () => void) =>
  useMenuStore.subscribe((s, prev) => {
    if (s.howAsked && !prev.howAsked) fn();
  });

/** Back to the first state, between tests. */
export const resetMenu = () =>
  useMenuStore.setState({ opened: false, boardView: null, boardAsked: null, howAsked: false });
