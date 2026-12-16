import { useEffect, useRef } from 'react';
import type { Description, Operation } from './describe';
import { breakable } from './present';
import * as W from './words';

/** The list of every call, grouped by tag: a GET in the accent (it can be sent), any other method muted. */
export function CallList({
  description,
  current,
  choose,
}: {
  description: Description;
  current?: Operation;
  choose: (op: Operation) => void;
}) {
  const sendable = description.operations.filter((o) => o.unsent === null).length;
  // The list scrolls in a box of its own (beside the call from 960 px, above it in one column below that): the call
  // that is open is brought into view inside that box, so a page opened at a call far down the list shows it there.
  // Only the box scrolls, never the page, and not at all when the call already shows in it.
  const box = useRef<HTMLElement>(null);
  useEffect(() => {
    const nav = box.current;
    const link = nav?.querySelector<HTMLElement>('[aria-current="true"]');
    if (!nav || !link) return;
    const top = link.getBoundingClientRect().top - nav.getBoundingClientRect().top + nav.scrollTop;
    const bottom = top + link.getBoundingClientRect().height;
    if (top < nav.scrollTop) nav.scrollTop = top;
    else if (bottom > nav.scrollTop + nav.clientHeight) nav.scrollTop = bottom - nav.clientHeight;
  }, [current]);
  return (
    <nav className="calls" aria-label={W.CALLS} ref={box}>
      <p className="counts">{W.COUNTS(description.operations.length, sendable)}</p>
      {description.groups.map((group) => (
        <section key={group.name ?? ''} className="group">
          {/* With no tag anywhere there is one list and nothing to tell it from: it takes no heading. */}
          {(group.name !== undefined || description.groups.length > 1) && (
            <h2 className="group-name">{group.name ?? W.NO_TAG}</h2>
          )}
          <ul>
            {group.operations.map((op) => (
              <li key={op.id}>
                <a
                  href={`#${encodeURIComponent(op.id)}`}
                  className={op.unsent === null ? 'call sendable' : 'call'}
                  aria-current={op === current ? 'true' : undefined}
                  aria-label={`${op.method.toUpperCase()} ${op.path}${op.unsent === null ? '' : ` (${W.NOT_SENT_SR})`}`}
                  data-testid="call-link"
                  onClick={(e) => {
                    if (e.metaKey || e.ctrlKey || e.shiftKey || e.altKey || e.button !== 0) return;
                    e.preventDefault();
                    choose(op);
                  }}
                >
                  <span className="method">{op.method.toUpperCase()}</span>{' '}
                  <span className="path">{breakable(op.path)}</span>
                </a>
              </li>
            ))}
          </ul>
        </section>
      ))}
    </nav>
  );
}
