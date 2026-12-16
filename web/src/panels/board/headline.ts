// The place of the page's headline: the first line of the first card, above the shortage's own line. The board owns
// the sentence (today's orders, ready and short, from its own answer) and draws it there when the place exists; a board
// shown by itself keeps the sentence beside its heading.
import { create } from 'zustand';

const useSlot = create<{ slot: HTMLElement | null }>(() => ({ slot: null }));

/** The element the headline is drawn into, or null where the page has none. */
export const useHeadlineSlot = () => useSlot((s) => s.slot);
/** The first card gives its place for the headline, and takes it back when it leaves the page. */
export const setHeadlineSlot = (slot: HTMLElement | null) => useSlot.setState({ slot });
