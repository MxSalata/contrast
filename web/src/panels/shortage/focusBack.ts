/**
 * The element a closed dialog gives the focus back to: the one that opened it while it is still on the page, or, where
 * the view drew that control again while the dialog was open (a decision's record arriving redraws the step under it),
 * the control on the page now that carries the same test id. Null when neither is there.
 */
export function focusBackTarget(kept: HTMLElement | null, doc: Document = document): HTMLElement | null {
  if (!kept) return null;
  if (kept.isConnected) return kept;
  const id = kept.getAttribute('data-testid');
  if (!id) return null;
  const now = doc.querySelector<HTMLElement>(`[data-testid="${CSS.escape(id)}"]`);
  return now && now.isConnected ? now : null;
}
