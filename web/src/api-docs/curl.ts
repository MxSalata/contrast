// A call as one curl command to copy: its whole address on this server, the headers it must carry, and the body the
// description gives as its example. One line, written for a POSIX shell: the address and the headers in double
// quotes, the body in single quotes.
import { exampleBody, fieldKey, type Operation } from './describe';
import { addressOf } from './send';

/** The header that carries a change's own key: a new UUID for each change, so the page writes a new one each time. */
export const IDEMPOTENCY_KEY = 'idempotency-key';

/** A new UUID, version 4, lower case, from the browser's own random source. */
export function newUuid(
  random: (bytes: Uint8Array) => Uint8Array = (b) => crypto.getRandomValues(b),
): string {
  const b = random(new Uint8Array(16));
  b[6] = (b[6] & 0x0f) | 0x40;
  b[8] = (b[8] & 0x3f) | 0x80;
  const hex = [...b].map((x) => x.toString(16).padStart(2, '0')).join('');
  return `${hex.slice(0, 8)}-${hex.slice(8, 12)}-${hex.slice(12, 16)}-${hex.slice(16, 20)}-${hex.slice(20)}`;
}

/** Inside double quotes a POSIX shell still reads these four: each gets a backslash. */
const inDouble = (s: string) => s.replace(/[\\"$`]/g, '\\$&');
/** Inside single quotes nothing is read; a single quote itself closes, is written escaped, and opens again. */
const inSingle = (s: string) => s.replace(/'/g, "'\\''");

export interface Curl {
  /** The command, one line. */
  line: string;
  /** The path parameters still empty: the address holds each as {name} until its field is filled in. */
  missing: string[];
  /** The required headers the description gives no value for, written as <name>. */
  placeholders: string[];
  /** True when the command carries a body. */
  body: boolean;
}

/**
 * The curl command for a call with these field values, on a server at `origin`: the method unless it is GET, the
 * address with path and query values in place, every header the description requires (its one allowed value, else
 * its example, a new key for Idempotency-Key, else its name as a placeholder), and the body's first example as JSON.
 */
export function curlOf(op: Operation, values: Record<string, string>, key: string): Curl {
  const missing: string[] = [];
  const filled: Record<string, string> = { ...values };
  for (const p of op.params)
    if (p.in === 'path' && p.form && (values[fieldKey(p)] ?? '').trim() === '') {
      missing.push(p.name);
      // A stand-in that addressOf takes as a value; the braces are put back below.
      filled[fieldKey(p)] = `\u0000${p.name}\u0000`;
    }
  const built = addressOf(op, filled);
  let address = built.ok
    ? built.url.href
    : new URL(op.server.pathname.replace(/\/+$/, '') + op.path, op.server).href;
  for (const name of missing) address = address.split(`%00${name}%00`).join(`{${name}}`);
  // "!" starts a history expansion in an interactive shell, even inside double quotes.
  address = address.replace(/!/g, '%21');
  const parts = ['curl'];
  if (op.method !== 'get') parts.push(`-X ${op.method.toUpperCase()}`);
  parts.push(`"${inDouble(address)}"`);
  const placeholders: string[] = [];
  for (const p of op.params) {
    if (p.in !== 'header' || !p.required) continue;
    let value = p.only ?? p.prefill;
    if (value === undefined && p.name.toLowerCase() === IDEMPOTENCY_KEY) value = key;
    if (value === undefined) {
      value = `<${p.name}>`;
      placeholders.push(p.name);
    }
    parts.push(`-H "${inDouble(`${p.name}: ${value}`)}"`);
  }
  const body = exampleBody(op);
  if (body) {
    parts.push(`-H "Content-Type: ${inDouble(body.type)}"`);
    parts.push(`-d '${inSingle(typeof body.value === 'string' ? body.value : JSON.stringify(body.value))}'`);
  }
  return { line: parts.join(' '), missing, placeholders, body: body !== undefined };
}
