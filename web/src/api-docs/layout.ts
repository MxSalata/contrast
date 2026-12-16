/** The width within which an object or a list that holds other objects or lists is written on one line. */
export const LINE_COLUMNS = 80;

/**
 * The longest row: an object or a list that holds only plain values (strings, numbers, true, false, null) is written
 * on one line up to this many characters, as one row the answer box scrolls sideways, however wide the box is.
 */
export const ROW_LIMIT = 1000;

type Member = [head: string, value: unknown];

const isContainer = (value: unknown): value is object => typeof value === 'object' && value !== null;

const membersOf = (value: object): Member[] =>
  Array.isArray(value)
    ? value.map((item): Member => ['', item])
    : Object.entries(value).map(([key, item]): Member => [`${JSON.stringify(key)}: `, item]);

/** A value as JSON on one line, with a space after each comma and colon. */
function inline(value: unknown): string {
  if (!isContainer(value)) return JSON.stringify(value) ?? String(value);
  const inner = membersOf(value)
    .map(([head, item]) => head + inline(item))
    .join(', ');
  return Array.isArray(value) ? `[${inner}]` : `{${inner}}`;
}

function lay(value: unknown, indent: string, head: string, tail: string, out: string[]) {
  const line = indent + head + inline(value) + tail;
  if (!isContainer(value)) {
    out.push(line);
    return;
  }
  const members = membersOf(value);
  const row = members.every(([, item]) => !isContainer(item));
  if (members.length === 0 || line.length <= LINE_COLUMNS || (row && line.length <= ROW_LIMIT)) {
    out.push(line);
    return;
  }
  out.push(indent + head + (Array.isArray(value) ? '[' : '{'));
  members.forEach(([memberHead, item], i) =>
    lay(item, `${indent}  `, memberHead, i < members.length - 1 ? ',' : '', out),
  );
  out.push(indent + (Array.isArray(value) ? ']' : '}') + tail);
}

/**
 * A JSON value laid out for the answer box: an object or a list goes on one line when that line fits, and otherwise
 * one member to a line, two spaces in. A line fits when it is at most LINE_COLUMNS characters, or, for an object or a
 * list of plain values only, at most ROW_LIMIT. So an answer reads one member to a line and each record in it as one
 * row. The text is JSON that parses to the value.
 */
export function laidOut(value: unknown): string {
  const out: string[] = [];
  lay(value, '', '', '', out);
  return out.join('\n');
}
