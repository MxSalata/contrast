// A dialog that closes because the reader's own action was answered leaves the page at once: no exit fade, and no
// frame in which it still shows its form from before the answer (the buttons, "will be reserved", a loading line). A
// dialog the reader closes himself (Discard, Cancel, Escape, the cross) keeps its short fade and its last content.
//
// The dialog's library applies a new transition length only after a render with the old one, which would draw the
// dialog once more; so a dialog closed by an answer is drawn afresh under a new key, closed from its first render, and
// the dialog that was open leaves the page in that commit. The commit is made at once, before the answer's own changes
// are drawn, so no frame shows the dialog beside them; the next opening fades in as before.
import { useState } from 'react';
import { flushSync } from 'react-dom';

export interface AnswerClose {
  /** The dialog's key: a new one each time a dialog is closed by an answer. */
  key: number;
  /**
   * Called as the action's answer arrives, before anything else of the answer is drawn: the dialog leaves the page in
   * the same commit as `close`, which closes it.
   */
  answered(close?: () => void): void;
}

export function useAnswerClose(): AnswerClose {
  const [key, setKey] = useState(0);
  return {
    key,
    answered: (close) =>
      flushSync(() => {
        setKey((k) => k + 1);
        close?.();
      }),
  };
}
