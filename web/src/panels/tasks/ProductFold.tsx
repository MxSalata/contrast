// Folded under a task's form: the task as Supply Chain Orchestrator holds it, its subject, its message word for word
// and its own actions, with the administrator's list in the product on an installation that gives its address.
import { Anchor, VisuallyHidden } from '@mantine/core';
import { IconChevronDown, IconChevronRight, IconExternalLink } from '@tabler/icons-react';
import { useId, useState } from 'react';
import { useWorkspaceInfo } from '@/api/hooks';
import type { Task } from '@/api/types';
import * as W from '@/api/words';
import { SignInLine } from '@/SignInLine';
import * as T from './words';

export function ProductFold({ task }: { task: Task }) {
  const [open, setOpen] = useState(false);
  const bodyId = useId();
  const signInId = useId();
  const info = useWorkspaceInfo();
  const links = info.data?.mode === 'local' ? (info.data.links as { worklist?: string | null }) : undefined;
  const worklist = links?.worklist ?? null;
  return (
    <div className="task-fold" data-testid="task-fold">
      <button
        type="button"
        className="tasks-fold"
        aria-expanded={open}
        aria-controls={bodyId}
        onClick={() => setOpen((o) => !o)}
        data-testid="task-fold-button"
      >
        {open ? <IconChevronDown size={16} aria-hidden /> : <IconChevronRight size={16} aria-hidden />}
        <span>{T.AS_PRODUCT_HOLDS}</span>
      </button>
      <div id={bodyId} hidden={!open}>
        {open ? (
          <>
            <dl className="task-facts task-fold-facts">
              <dt>{T.HOLDS_SUBJECT}</dt>
              <dd data-testid="task-subject">{task.subject}</dd>
              <dt>{T.HOLDS_MESSAGE}</dt>
              <dd>
                <pre className="task-message" data-testid="task-message">
                  {task.message}
                </pre>
              </dd>
              <dt>{T.HOLDS_ACTIONS}</dt>
              <dd data-testid="task-actions">
                {task.actions.length > 0 ? task.actions.join(', ') : T.NO_OWN_ACTIONS}
              </dd>
            </dl>
            {worklist ? (
              <div className="task-fold-admin" data-testid="task-admin-list">
                {T.ADMIN_LIST_FOLD}
                <Anchor
                  href={worklist}
                  target="_blank"
                  rel="noopener"
                  inherit
                  aria-describedby={signInId}
                  data-testid="task-admin-link"
                >
                  {T.ADMIN_LIST_LINK}
                  <IconExternalLink size={13} aria-hidden className="tasks-external" />
                  <VisuallyHidden>{W.OPENS_NEW_TAB}</VisuallyHidden>
                </Anchor>
                .
                <SignInLine id={signInId} account="administrator" testId="task-admin-sign-in" />
              </div>
            ) : null}
          </>
        ) : null}
      </div>
    </div>
  );
}
