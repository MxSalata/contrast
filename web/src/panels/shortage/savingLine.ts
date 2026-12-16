// The line a decision shows while it is being saved. It promises a minute, so once it has stood for that minute it
// changes to a sentence that stays true however long Supply Chain Orchestrator takes.
import { useEffect, useState } from 'react';
import * as W from '@/api/words';

/** How long the first sentence stands: the minute it names. */
export const SAVING_MINUTE_MS = 60_000;

/**
 * The saving line for now: the first sentence until the line has been shown for a minute without a break, then the
 * one that says the choice is kept and what the reader may do. A line shown again counts its minute from the start.
 */
export function useSavingLine(shown: boolean): string {
  const [over, setOver] = useState(false);
  const [was, setWas] = useState(shown);
  if (was !== shown) {
    setWas(shown);
    setOver(false);
  }
  useEffect(() => {
    if (!shown) return;
    const timer = setTimeout(() => setOver(true), SAVING_MINUTE_MS);
    return () => clearTimeout(timer);
  }, [shown]);
  return shown && over ? W.RECORDING_CHOICE_LONG : W.RECORDING_CHOICE;
}
