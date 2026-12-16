// The header's entry to the workflow view, on every view: "Workflow" with the count of open tasks this page answers,
// from the same read as the list (GET /tasks, asked again every 30 seconds off the view and every 5 on it); its tooltip
// says whose they are (decisions for the warehouse manager, packing for the packer, inspections for the warehouse
// manager) and leaves out a read-only copy. No count is drawn at none. On
// the view itself the entry is marked as the current place. Where the header's row has no room for the word beside the
// rules (between a narrow screen, where the rules take a line of their own, and a wide one), the word is kept for
// assistive technology and the tooltip, and the icon and count are drawn, so the header keeps its height.
import { VisuallyHidden } from '@mantine/core';
import { IconListCheck } from '@tabler/icons-react';
import { useEffect, useRef } from 'react';
import { useLocation } from 'react-router';
import { TASKS_COUNT_MS, useTasks } from '@/api/hooks';
import { useOwnVersion } from '@/api/ownChange';
import { Hint } from '@/kit/components/Hint';
import { TASKS_HREF, TASKS_PATH } from '@/routes';
import * as T from './words';
import './tasks.css';

/** After the read that follows the reader's own action, one more read this long after it. */
export const AGAIN_MS = 4000;

export function WorkflowEntry() {
  const tasks = useTasks(TASKS_COUNT_MS);
  const { pathname } = useLocation();
  const here = pathname === TASKS_PATH || pathname.startsWith(`${TASKS_PATH}/`);
  // The count is of the open tasks the reader answers on this page: a read-only copy is not one.
  const items = tasks.data?.items ?? [];
  const open = items.filter(T.answerable).length;
  // Read again when one of the reader's own actions (a release, a decision, a receipt) is pressed or answered, and once
  // more a little later, for the task the product opens on its own minute after the answer.
  const own = useOwnVersion();
  const seen = useRef(own);
  const { refetch } = tasks;
  useEffect(() => {
    if (seen.current === own) return;
    seen.current = own;
    void refetch();
    const t = setTimeout(() => void refetch(), AGAIN_MS);
    return () => clearTimeout(t);
  }, [own, refetch]);
  return (
    <Hint label={T.workflowHint(items)} testId="workflow-entry-tooltip">
      <a
        href={TASKS_HREF}
        className="tasks-entry"
        aria-current={here ? 'page' : undefined}
        data-testid="workflow-entry"
      >
        <IconListCheck size={15} aria-hidden className="tasks-entry-icon" />
        <span className="tasks-entry-word">{T.WORKFLOW}</span>
        {open > 0 ? (
          <span className="tasks-entry-count" data-testid="workflow-count">
            {open}
            <VisuallyHidden>{T.TO_ANSWER}</VisuallyHidden>
          </span>
        ) : null}
      </a>
    </Hint>
  );
}
