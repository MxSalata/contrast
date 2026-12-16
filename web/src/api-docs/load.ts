// Reads the description the page renders.
import { describe, isObj, type Description, type Obj } from './describe';
import * as W from './words';

/** The most of a description the page reads. */
export const DESCRIPTION_LIMIT = 16 * 1024 * 1024;

/** Reads the description: same origin, no redirect, JSON, an OpenAPI object. */
export async function readDescription(
  url: URL,
  origin: string,
  fetchImpl: typeof fetch = fetch,
): Promise<{ doc: Obj; description: Description } | { why: string }> {
  let text: string;
  try {
    const response = await fetchImpl(url.href, {
      method: 'GET',
      credentials: 'same-origin',
      cache: 'no-cache',
      redirect: 'error',
      headers: { Accept: 'application/json' },
    });
    if (!response.ok) return { why: W.WHY_STATUS(response.status, response.statusText) };
    const length = Number(response.headers.get('Content-Length') ?? '0');
    if (length > DESCRIPTION_LIMIT) return { why: W.WHY_TOO_LONG };
    text = await response.text();
    if (text.length > DESCRIPTION_LIMIT) return { why: W.WHY_TOO_LONG };
  } catch {
    return { why: W.WHY_NO_ANSWER };
  }
  let doc: unknown;
  try {
    doc = JSON.parse(text);
  } catch {
    return { why: W.WHY_NOT_JSON };
  }
  if (!isObj(doc) || typeof doc.openapi !== 'string' || !isObj(doc.info) || !isObj(doc.paths))
    return { why: W.WHY_NOT_OPENAPI };
  return { doc, description: describe(doc, url, origin) };
}
