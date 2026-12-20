// The way down from the two-delivery table to "Would Supply Chain Orchestrator agree?", the run in Supply Chain
// Orchestrator further down the view: the panel's heading carries this id, and the link under the table brings the
// panel into view and puts the focus on its button, or on its heading where the button is not there to press.

/** The id of the heading of "Would Supply Chain Orchestrator agree?". */
export const SCO_HEAD_ID = 'sco-run-head';

/**
 * Brings the panel whose heading carries SCO_HEAD_ID into view and moves the focus into it: to its start button when
 * that is there and can be pressed, otherwise to the heading itself (which takes the focus from a script alone).
 * Returns whether the panel was found.
 */
export function jumpToScoRun(): boolean {
  const head = document.getElementById(SCO_HEAD_ID);
  if (!head) return false;
  const panel = head.closest<HTMLElement>('[data-testid="sco-run"]') ?? head;
  const button = panel.querySelector<HTMLButtonElement>('[data-testid="sco-start"]');
  const target = button && !button.disabled ? button : head;
  const still = window.matchMedia?.('(prefers-reduced-motion: reduce)').matches ?? false;
  if (typeof panel.scrollIntoView === 'function')
    panel.scrollIntoView({ block: 'center', behavior: still ? 'auto' : 'smooth' });
  // The scroll above does the moving; the focus must not jump the page a second time.
  target.focus({ preventScroll: true });
  return true;
}
