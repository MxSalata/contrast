// Send: one GET to the page's own origin, under the server's path the description gives, with the browser's own
// session. A redirect is refused, the request stops after LIMIT_MS or at the reader's press of Stop, and at most
// LIMIT_BYTES of the answer is read. Nothing is stored and nothing is sent again by itself.
import { fieldKey, isJsonType, type Operation } from './describe';
import { laidOut } from './layout';

export const LIMIT_MS = 15_000;
export const LIMIT_BYTES = 1024 * 1024;

/**
 * Whether a call opened with fields from the address's query is sent as soon as the page opens at it: only the call
 * the description's key names as the first to try, and only when it is a GET the page sends. A link from the
 * application to that call with its own request so shows the reader the server's own answer to it first, and the
 * description's example after it; every other call waits for Send.
 */
export const sentOnArrival = (op: Operation, firstCall: string | undefined, fromAddress: boolean) =>
  fromAddress && firstCall !== undefined && op.id === firstCall && op.method === 'get' && op.unsent === null;

export type Built = { ok: true; url: URL } | { ok: false; missing: string; why: 'empty' | 'dots' };

/** The address a call is sent to with these field values: path values in place, query values after it. */
export function addressOf(op: Operation, values: Record<string, string>): Built {
  let path = op.path;
  const query = new URLSearchParams();
  for (const p of op.params) {
    if (!p.form) continue;
    const value = (values[fieldKey(p)] ?? '').trim();
    if (p.in === 'path') {
      if (value === '') return { ok: false, missing: p.name, why: 'empty' };
      // A segment of only dots is read by every URL parser as a step up, encoded or not, so it is never sent.
      if (/^\.+$/.test(value)) return { ok: false, missing: p.name, why: 'dots' };
      path = path.split(`{${p.name}}`).join(encodeURIComponent(value));
    } else if (p.in === 'query' && value !== '') {
      if (p.form === 'list') {
        const items = value
          .split(',')
          .map((v) => v.trim())
          .filter(Boolean);
        if (p.explode) items.forEach((v) => query.append(p.name, v));
        else query.append(p.name, items.join(','));
      } else query.append(p.name, value);
    }
  }
  const base = op.server.pathname.replace(/\/+$/, '');
  const url = new URL(base + (path.startsWith('/') ? path : `/${path}`), op.server);
  url.search = query.toString();
  url.hash = '';
  return { ok: true, url };
}

/** Whether the page may send to this address: a GET call, the page's own origin, and inside the server's path. */
export function allowed(op: Operation, url: URL, origin: string): boolean {
  if (op.unsent !== null || op.method !== 'get') return false;
  if (url.origin !== origin || op.server.origin !== origin) return false;
  const base = op.server.pathname.replace(/\/+$/, '');
  return base === '' || url.pathname === base || url.pathname.startsWith(`${base}/`);
}

export type Outcome =
  | {
      kind: 'answer';
      status: number;
      statusText: string;
      ms: number;
      /** The bytes read: the whole body, or LIMIT_BYTES of a longer one. */
      bytes: number;
      truncated: boolean;
      contentType: string;
      /** The body as the page shows it: JSON laid out for the answer box, anything else as it came. */
      text: string;
      /** Every header of the answer the browser lets a page read, in the order it gives them. */
      headers: [name: string, value: string][];
    }
  | { kind: 'stopped' | 'timeout' | 'failed'; ms: number }
  | { kind: 'refused' };

/** At most `limit` bytes of a body, read from its stream so a longer answer is never held whole. */
async function readCapped(
  response: Response,
  limit: number,
): Promise<{ bytes: Uint8Array; truncated: boolean }> {
  const reader = response.body?.getReader();
  if (!reader) {
    const all = new Uint8Array(await response.arrayBuffer());
    return { bytes: all.slice(0, limit), truncated: all.length > limit };
  }
  const chunks: Uint8Array[] = [];
  let total = 0;
  let truncated = false;
  for (;;) {
    const { done, value } = await reader.read();
    if (done) break;
    if (total + value.length > limit) {
      chunks.push(value.slice(0, limit - total));
      total = limit;
      truncated = true;
      await reader.cancel().catch(() => {});
      break;
    }
    chunks.push(value);
    total += value.length;
  }
  const bytes = new Uint8Array(total);
  let at = 0;
  for (const c of chunks) {
    bytes.set(c, at);
    at += c.length;
  }
  return { bytes, truncated };
}

/** The body as text, with JSON laid out for the answer box when it parses as JSON. */
export function shown(raw: string, contentType: string, truncated: boolean): string {
  const looksJson = isJsonType(contentType) || /^\s*[[{]/.test(raw);
  if (!looksJson || truncated) return raw;
  try {
    return laidOut(JSON.parse(raw));
  } catch {
    return raw;
  }
}

export interface SendOptions {
  origin: string;
  /** Aborted when the reader presses Stop. */
  stop?: AbortSignal;
  fetchImpl?: typeof fetch;
  now?: () => number;
  limitMs?: number;
  limitBytes?: number;
}

/** Sends one GET for a call and reads its answer within the limits. */
export async function send(op: Operation, url: URL, options: SendOptions): Promise<Outcome> {
  if (!allowed(op, url, options.origin)) return { kind: 'refused' };
  const now = options.now ?? (() => performance.now());
  const doFetch = options.fetchImpl ?? fetch;
  const limitMs = options.limitMs ?? LIMIT_MS;
  const control = new AbortController();
  let why: 'stopped' | 'timeout' | null = null;
  const onStop = () => {
    why ??= 'stopped';
    control.abort();
  };
  if (options.stop?.aborted) return { kind: 'stopped', ms: 0 };
  options.stop?.addEventListener('abort', onStop);
  const timer = setTimeout(() => {
    why ??= 'timeout';
    control.abort();
  }, limitMs);
  const started = now();
  try {
    const response = await doFetch(url.href, {
      method: 'GET',
      credentials: 'same-origin',
      cache: 'no-store',
      redirect: 'error',
      headers: { Accept: op.accept },
      signal: control.signal,
    });
    // A redirect is refused by the request itself; an answer that still came from elsewhere is not shown.
    if (response.redirected || response.type === 'opaqueredirect')
      return { kind: 'failed', ms: now() - started };
    const { bytes, truncated } = await readCapped(response, options.limitBytes ?? LIMIT_BYTES);
    const contentType = response.headers.get('Content-Type') ?? '';
    const raw = new TextDecoder('utf-8').decode(bytes);
    return {
      kind: 'answer',
      status: response.status,
      statusText: response.statusText,
      ms: now() - started,
      bytes: bytes.length,
      truncated,
      contentType,
      text: shown(raw, contentType, truncated),
      headers: [...response.headers.entries()],
    };
  } catch {
    return { kind: why ?? 'failed', ms: now() - started };
  } finally {
    clearTimeout(timer);
    options.stop?.removeEventListener('abort', onStop);
  }
}

/** A size in bytes as the status line says it. */
export function sizeText(bytes: number): string {
  if (bytes < 1024) return `${bytes} B`;
  if (bytes < 1024 * 1024)
    return `${(bytes / 1024).toLocaleString('en-GB', { maximumFractionDigits: 1 })} KB`;
  return `${(bytes / 1024 / 1024).toLocaleString('en-GB', { maximumFractionDigits: 1 })} MB`;
}
