// The picks of a release's packing list: one scan sent (POST /releases/{releaseId}/picks), one pick undone
// (POST /releases/{releaseId}/picks/{pickId}/undo) and the release's picks read (GET /releases/{releaseId}/picks), with
// the page's read of them kept under a key of its own. Each change carries the headers every change of the page carries:
// the change marker, the page's generation, the action's key and correlation id.
import { useQuery } from '@tanstack/react-query';
import type { QueryClient } from '@tanstack/react-query';
import {
  API_BASE,
  ApiError,
  CHANGE_ANSWER_MS,
  READ_ANSWER_MS,
  correlationId,
  currentGeneration,
  type Action,
} from './client';
import type { components } from './schema';
import * as W from './words';

export type PickAnswer = components['schemas']['PickAnswer'];
export type Picks = components['schemas']['Picks'];
export type PickRecord = components['schemas']['PickRecord'];
export type PickTrace = components['schemas']['PickTrace'];
export type PickTry = components['schemas']['PickTry'];

/** The page's read of one release's picks. */
export const picksKey = (releaseId: string) => ['picks', releaseId] as const;

async function ask<T>(method: 'GET' | 'POST', path: string, body?: unknown, action?: Action): Promise<T> {
  const headers: Record<string, string> = {
    Accept: 'application/json',
    'X-Correlation-Id': action?.correlationId ?? correlationId(),
  };
  if (method === 'POST') {
    headers['X-Contrast-Request'] = '1';
    const generation = currentGeneration();
    if (generation !== null) headers['X-Contrast-Generation'] = String(generation);
    headers['Content-Type'] = 'application/json';
  }
  if (action) headers['Idempotency-Key'] = action.idempotencyKey;
  // A request with no answer is given up after the page's usual wait, so the bar can say nothing was picked.
  const giveUp = new AbortController();
  const timer = setTimeout(() => giveUp.abort(), method === 'POST' ? CHANGE_ANSWER_MS : READ_ANSWER_MS);
  let response: Response;
  let text: string;
  try {
    response = await fetch(`${API_BASE}${path}`, {
      method,
      headers,
      body: method === 'POST' ? JSON.stringify(body ?? {}) : undefined,
      credentials: 'same-origin',
      // Never from the browser's own store, as the client's other calls (an earlier visit's answer would come back).
      cache: 'no-store',
      signal: giveUp.signal,
    });
    text = await response.text();
  } catch {
    throw new ApiError({
      status: 0,
      code: 'no_answer',
      message: W.NO_ANSWER,
      correlationId: null,
      details: null,
      retryAfter: null,
      unanswered: giveUp.signal.aborted,
    });
  } finally {
    clearTimeout(timer);
  }
  let parsed: unknown = null;
  try {
    parsed = text ? JSON.parse(text) : null;
  } catch {
    parsed = null;
  }
  if (!response.ok || parsed === null) {
    const e = (parsed ?? {}) as {
      code?: unknown;
      message?: unknown;
      correlationId?: unknown;
      details?: unknown;
    };
    const own = typeof e.code === 'string' && typeof e.message === 'string';
    throw new ApiError({
      status: response.status,
      code: own ? (e.code as string) : 'no_answer',
      message: own ? (e.message as string) : W.NO_ANSWER,
      correlationId: typeof e.correlationId === 'string' ? e.correlationId : null,
      details:
        own && e.details && typeof e.details === 'object' ? (e.details as Record<string, unknown>) : null,
      retryAfter: null,
    });
  }
  return parsed as T;
}

const at = (releaseId: string) => `/releases/${encodeURIComponent(releaseId)}/picks`;

/** GET /releases/{releaseId}/picks. */
export const getPicks = (releaseId: string) => ask<Picks>('GET', at(releaseId));

/** POST /releases/{releaseId}/picks: one scan from this page. */
export const sendScan = (releaseId: string, code: string, action: Action) =>
  ask<PickAnswer>('POST', at(releaseId), { code, source: 'page' }, action);

/** POST /releases/{releaseId}/picks/{pickId}/undo. */
export const sendUndo = (releaseId: string, pickId: string, action: Action) =>
  ask<PickAnswer>('POST', `${at(releaseId)}/${encodeURIComponent(pickId)}/undo`, {}, action);

/** The picks of a release, read once when the list opens and set from every answer after it. */
export function usePicks(releaseId: string, enabled = true) {
  return useQuery({ queryKey: picksKey(releaseId), queryFn: () => getPicks(releaseId), enabled });
}

/** The picks as they stand after one answer: its pick put in or replaced, its order's count and the release's. */
export function withAnswer(old: Picks, answer: PickAnswer): Picks {
  const pick = answer.pick;
  const order = answer.order;
  const picks = !pick
    ? old.picks
    : old.picks.some((p) => p.pickId === pick.pickId)
      ? old.picks.map((p) => (p.pickId === pick.pickId ? pick : p))
      : [...old.picks, pick];
  const orders = order
    ? old.orders.map((o) => (o.orderId === order.orderId ? { ...o, picked: order.picked } : o))
    : old.orders;
  return { ...old, lines: answer.release.lines, picked: answer.release.picked, orders, picks };
}

/**
 * Keeps an answer with the page's read: set into the picks already read, so nothing is read again; read afresh when
 * none had come yet.
 */
export function keepAnswer(client: QueryClient, releaseId: string, answer: PickAnswer) {
  const key = picksKey(releaseId);
  const old = client.getQueryData<Picks>(key);
  if (old) client.setQueryData<Picks>(key, withAnswer(old, answer));
  else void client.invalidateQueries({ queryKey: key });
}

/** Each line's pick that stands, by order and lot. */
export function standingPicks(picks: Picks | undefined): Map<string, PickRecord> {
  const out = new Map<string, PickRecord>();
  for (const p of picks?.picks ?? []) if (p.state === 'picked') out.set(`${p.orderId} ${p.lotId}`, p);
  return out;
}
