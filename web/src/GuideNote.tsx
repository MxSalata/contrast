// A note that tells the reader how to use the page, drawn apart from the warehouse's data: a quiet tinted surface with
// no card edge, headed by a small "Guide" label with an information mark. The cards of figures keep their own edged
// look, so a first-time visitor tells the one from the other at a glance. The style sheet that comes with it gives the
// page's other guidance (the "Start here" pointer, the packs control's how-to line, the demo's read-only note) the
// same colour.
import { IconInfoCircle } from '@tabler/icons-react';
import type { ReactNode } from 'react';
import { GUIDE } from '@/guideWords';
import './guide.css';

interface GuideNoteProps {
  children: ReactNode;
  className?: string;
  testId?: string;
}

export function GuideNote({ children, className, testId }: GuideNoteProps) {
  return (
    <div className={`app-guide${className ? ` ${className}` : ''}`} data-testid={testId}>
      <div className="app-guide-label">
        <IconInfoCircle size={14} aria-hidden />
        {GUIDE}
      </div>
      {children}
    </div>
  );
}
