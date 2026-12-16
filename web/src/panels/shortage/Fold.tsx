import { IconChevronRight } from '@tabler/icons-react';
import type { ReactNode } from 'react';

/**
 * Opens every closed heading that holds this element, so that it can be brought into view and given the focus. The
 * heading's own state follows from its toggle event; the element is measurable at once.
 */
export function openFoldsOf(el: Element | null): void {
  for (let at = el?.parentElement ?? null; at; at = at.parentElement) {
    if (at instanceof HTMLDetailsElement && !at.open) at.open = true;
  }
}

/**
 * One of the closed headings under the shortage view's choice: a native disclosure whose summary reads as the view's
 * own heading, with a chevron that turns as it opens. Closed on every opening of the view unless `open` says otherwise;
 * `onOpenChange` hears each toggle, the reader's and the page's alike.
 */
export function Fold({
  title,
  testId,
  open,
  onOpenChange,
  className,
  tourTarget,
  children,
}: {
  title: string;
  testId: string;
  open?: boolean;
  onOpenChange?: (open: boolean) => void;
  className?: string;
  tourTarget?: string;
  children: ReactNode;
}) {
  return (
    <details
      className={className ? `sh-fold ${className}` : 'sh-fold'}
      data-testid={testId}
      data-kit-tour={tourTarget}
      open={open}
      onToggle={onOpenChange ? (e) => onOpenChange(e.currentTarget.open) : undefined}
    >
      <summary className="sh-fold-summary" data-testid={`${testId}-summary`}>
        <IconChevronRight size={18} aria-hidden className="sh-fold-chevron" />
        <span className="sh-fold-title">{title}</span>
      </summary>
      <div className="sh-fold-body">{children}</div>
    </details>
  );
}
