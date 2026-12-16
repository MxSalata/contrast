// The place at the foot of the Orders card where the bar of the ticked orders stands, and how many ticked orders the
// board does not show at the moment. The board owns the place and the counts; the Release region draws the bar into the
// place, so the bar's button and the region's own button for the ticked orders are one control's two faces.
import { create } from 'zustand';
import type { BoardRow, BoardTab } from '@/api/types';

/** The ticked orders the board does not show now: those due in another tab, and those of this tab not drawn. */
export interface TicksAway {
  /** Ticked orders that belong to another tab than the one shown. */
  otherTab: number;
  /** How many other tabs those orders belong to. */
  otherTabs: number;
  /** Ticked orders of the tab shown that the table does not draw (a search, a filter, a day, the calendar). */
  notShown: number;
}

export const NONE_AWAY: TicksAway = { otherTab: 0, otherTabs: 0, notShown: 0 };

const usePlace = create<{ slot: HTMLElement | null; away: TicksAway }>(() => ({
  slot: null,
  away: NONE_AWAY,
}));

/** The element the bar is drawn into, or null where the page shows no board. */
export const useSelectionSlot = () => usePlace((s) => s.slot);
/** The ticked orders the board does not show now. */
export const useTicksAway = () => usePlace((s) => s.away);
/** The board gives its place for the bar, and takes it back when it leaves the page. */
export const setSelectionSlot = (slot: HTMLElement | null) => usePlace.setState({ slot });
/** The board says how many ticked orders it does not show; the same counts again change nothing. */
export function setTicksAway(away: TicksAway): void {
  const now = usePlace.getState().away;
  if (now.otherTab === away.otherTab && now.otherTabs === away.otherTabs && now.notShown === away.notShown)
    return;
  usePlace.setState({ away });
}

/** The tab an order is listed in, from its due group: overdue and today's orders are both due now. */
export function tabOf(row: BoardRow): BoardTab {
  if (row.releaseId !== null || row.state === 'released') return 'released';
  return row.dueGroup === 'next_7_days' ? 'next_7_days' : row.dueGroup === 'later' ? 'later' : 'due_now';
}

/** Which ticked orders the board does not show, given the tab shown and the orders its table draws. */
export function ticksAway(ticked: Iterable<BoardRow>, tab: BoardTab, drawn: ReadonlySet<string>): TicksAway {
  let otherTab = 0;
  let notShown = 0;
  const tabs = new Set<BoardTab>();
  for (const row of ticked) {
    if (drawn.has(row.orderId)) continue;
    const its = tabOf(row);
    if (its !== tab) {
      otherTab += 1;
      tabs.add(its);
    } else notShown += 1;
  }
  return { otherTab, otherTabs: tabs.size, notShown };
}
