import { useState } from 'react';
import { fieldsOf, variantsOf, type Inside } from './fields';
import { Paragraphs } from './Text';
import * as W from './words';

/**
 * The fields of a body as a table, folded under "Fields": each field with its type in plain words and what the
 * description says of it. A field that holds an object, or a list of objects, opens to that shape's own table, drawn
 * only once it is opened. A body of several alternatives gets one table for each.
 */
export function Fields({ doc, schema, open = false }: { doc: unknown; schema: unknown; open?: boolean }) {
  const variants = variantsOf(doc, schema);
  return (
    <>
      {variants.map((variant, i) => (
        <Fold
          key={i}
          doc={doc}
          inside={variant}
          label={variant.name && variants.length > 1 ? W.FIELDS_OF(variant.name) : W.FIELDS}
          open={open}
        />
      ))}
    </>
  );
}

function Fold({ doc, inside, label, open }: { doc: unknown; inside: Inside; label: string; open: boolean }) {
  const [shown, setShown] = useState(open);
  return (
    <details
      className="fold"
      open={open}
      onToggle={(e) => setShown(e.currentTarget.open)}
      data-testid="fields"
    >
      <summary>{label}</summary>
      {shown && <Table doc={doc} inside={inside} />}
    </details>
  );
}

function Table({ doc, inside }: { doc: unknown; inside: Inside }) {
  if (inside.again) return <p className="muted">{W.INSIDE_AGAIN(inside.name)}</p>;
  const rows = fieldsOf(doc, inside.schema, inside.passed);
  if (rows.length === 0) return <p className="muted">{W.NO_FIELDS}</p>;
  return (
    <div className="field-scroll">
      <table className="field-table">
        <thead>
          <tr>
            <th scope="col">{W.FIELD}</th>
            <th scope="col">{W.TYPE}</th>
            <th scope="col">{W.MEANING}</th>
          </tr>
        </thead>
        <tbody>
          {rows.map((row) => (
            <tr key={row.name}>
              <th scope="row">
                <code>{row.name}</code>
                {!row.required && <span className="muted optional"> {W.FIELD_OPTIONAL}</span>}
              </th>
              <td>{row.type}</td>
              <td>
                <Paragraphs text={row.description} />
                {row.values && row.values.length > 0 && (
                  <p className="muted values">{W.VALUES(row.values)}</p>
                )}
                {row.inside.map((inner, i) => (
                  <Nested key={i} doc={doc} inside={inner} named={row.inside.length > 1} />
                ))}
              </td>
            </tr>
          ))}
        </tbody>
      </table>
    </div>
  );
}

/** The fields of an object a field holds, folded under the field's own row. */
function Nested({ doc, inside, named }: { doc: unknown; inside: Inside; named: boolean }) {
  const [shown, setShown] = useState(false);
  if (inside.again) return <p className="muted">{W.INSIDE_AGAIN(inside.name)}</p>;
  const count = fieldsOf(doc, inside.schema, inside.passed).length;
  if (count === 0) return null;
  return (
    <details className="fold" onToggle={(e) => setShown(e.currentTarget.open)}>
      <summary>{W.INSIDE(count, named ? inside.name : undefined)}</summary>
      {shown && <Table doc={doc} inside={inside} />}
    </details>
  );
}
