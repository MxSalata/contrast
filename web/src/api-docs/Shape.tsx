import { useId, useState, type ReactNode } from 'react';
import { pointer, refsIn } from './describe';
import { jsonText } from './present';
import * as W from './words';

interface Open {
  ref: string;
  anchor: string;
}

/**
 * A shape (or an example) folded: its written JSON, and under it each reference it holds, folded in its turn. A
 * reference to a shape already open above is a link to it and is not followed; one to another file is named only.
 */
export function Shape({
  doc,
  value,
  label,
  open = [],
  anchor,
}: {
  doc: unknown;
  value: unknown;
  label: ReactNode;
  open?: Open[];
  anchor?: string;
}) {
  const [shown, setShown] = useState(false);
  return (
    <details className="fold" id={anchor} onToggle={(e) => setShown(e.currentTarget.open)}>
      <summary>{label}</summary>
      {shown && <ShapeBody doc={doc} value={value} open={open} />}
    </details>
  );
}

function ShapeBody({ doc, value, open }: { doc: unknown; value: unknown; open: Open[] }) {
  const refs = refsIn(value);
  return (
    <>
      <pre className="code">{jsonText(value)}</pre>
      {refs.length > 0 && (
        <div className="refs">
          <p className="muted">{W.REFERENCES}</p>
          <ul>
            {refs.map((ref) => (
              <li key={ref}>
                <Reference doc={doc} reference={ref} open={open} />
              </li>
            ))}
          </ul>
        </div>
      )}
    </>
  );
}

function Reference({ doc, reference, open }: { doc: unknown; reference: string; open: Open[] }) {
  const anchor = `shape-${useId().replace(/[^\w-]/g, '')}`;
  const above = open.find((o) => o.ref === reference);
  if (above)
    return (
      <span>
        <code>{reference}</code>: {W.CYCLE}. <a href={`#${above.anchor}`}>{W.SHOWN_ABOVE}</a>
      </span>
    );
  const found = pointer(doc, reference);
  if (!found.found)
    return (
      <span>
        <code>{reference}</code>: {found.why === 'outside' ? W.OUTSIDE_REFERENCE : W.MISSING_REFERENCE}.
      </span>
    );
  return (
    <Shape
      doc={doc}
      value={found.value}
      label={<code>{reference}</code>}
      anchor={anchor}
      open={[...open, { ref: reference, anchor }]}
    />
  );
}
