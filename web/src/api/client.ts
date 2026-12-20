// The client for Contrast's own routes, under /contrast/api/v1 on the page's origin. One function per route the page
// calls, named as the route's operationId. Every answer that is not 2xx is thrown as an ApiError carrying the answer's
// message, which the page shows as it was sent. When nothing answers, or the answer is not the application's own (no
// message, or a body that is not JSON), the error carries the one fixed sentence for that instead.
import type {
  AuditList,
  AuditType,
  BoardResponse,
  BoardTab,
  Context,
  DayAheadResponse,
  DecideRequest,
  ErrorBody,
  HumidityDecideRequest,
  HumidityRetryRequest,
  ImportReportEnvelope,
  NextLotResponse,
  LastDayReadingsResponse,
  OperationEnvelope,
  OrderEvidence,
  OrderState,
  PackingStartAnswer,
  PartEvidence,
  PreviewResponse,
  Ready,
  ReceiptEnvelope,
  ProductHeld,
  ProductHeldGroup,
  ProductRecord,
  ReceiptPreview,
  ReceiptRequest,
  RefreshResponse,
  ReleaseCreated,
  ReleaseEnvelope,
  ReleaseList,
  ResetResponse,
  RetryRequest,
  ScoRunAnswer,
  ShipmentDetail,
  ShortageDetail,
  ShortageList,
  ShortagePacks,
  SupplierDeliveries,
  TaskEnvelope,
  TaskList,
  WeatherStatusEnvelope,
  WorkspaceCreated,
  WorkspaceInfo,
} from './types';
import { NO_ANSWER } from './words';
import { stamp, tick } from './asked';
import type { CalendarResponse } from '@/panels/calendar/types';
import type { OrderFirstLook } from '@/panels/evidence/firstTypes';

export const API_BASE = '/contrast/api/v1';

function randomHex(bytes: number): string {
  const b = new Uint8Array(bytes);
  crypto.getRandomValues(b);
  return Array.from(b, (x) => x.toString(16).padStart(2, '0')).join('');
}

/** A lower-case UUID version 4. Made with getRandomValues, which works on a plain http address too. */
export function uuid4(): string {
  const h = randomHex(16).split('');
  h[12] = '4';
  h[16] = '89ab'[parseInt(h[16], 16) & 3];
  const s = h.join('');
  return `${s.slice(0, 8)}-${s.slice(8, 12)}-${s.slice(12, 16)}-${s.slice(16, 20)}-${s.slice(20)}`;
}

/** A correlation id: "c-" and 24 lower-case hex characters. */
export const correlationId = (): string => `c-${randomHex(12)}`;

/** One person's action: its key and its correlation id, kept and sent again unchanged on that action's retry. */
export interface Action {
  idempotencyKey: string;
  correlationId: string;
}
export const newAction = (): Action => ({ idempotencyKey: uuid4(), correlationId: correlationId() });

/** The reads of one page load share one correlation id. */
const PAGE_LOAD = correlationId();

export class ApiError extends Error {
  readonly status: number;
  readonly code: string;
  readonly correlationId: string | null;
  readonly details: Record<string, unknown> | null;
  readonly retryAfter: number | null;
  /**
   * The request went out and waited its whole time with no answer, so it may have been done (a refused connection, which
   * never reached the server, is not one).
   */
  readonly unanswered: boolean;
  constructor(init: {
    status: number;
    code: string;
    message: string;
    correlationId: string | null;
    details: Record<string, unknown> | null;
    retryAfter: number | null;
    unanswered?: boolean;
  }) {
    super(init.message);
    this.name = 'ApiError';
    this.status = init.status;
    this.code = init.code;
    this.correlationId = init.correlationId;
    this.details = init.details;
    this.retryAfter = init.retryAfter;
    this.unanswered = init.unanswered ?? false;
  }
}

let generation: number | null = null;
/**
 * The workspace the page reads, beside its generation. A visit that ends is replaced by a new one with a workspace of its
 * own, also at generation 1: the id tells the two apart.
 */
let workspaceId: string | null = null;
/** The page's starts sent so far, and those still on their way. */
let startsSent = 0;
let startsUnderWay = 0;
/** The latest start made a new visit, and no answer since has named its workspace. */
let freshVisit = false;
/** The page ended because the browser did not keep the cookie of the visit it had just made. */
let cookieRefused = false;

/** How long a change waits for its answer before the page says nothing answered. */
export const CHANGE_ANSWER_MS = 45_000;
/**
 * How long a read waits for its answer after the reader's own action. A read that never answers is given up then, so a
 * part held for it says it could not be read and offers to read it again, instead of waiting with nothing to press.
 */
export const READ_ANSWER_MS = 20_000;
/**
 * How long a page's first read waits for its answer. One that never answers is then asked again (`isFirstReadUnanswered`),
 * so the page keeps asking however long the application takes to start, and a request lost on the way does not leave a
 * loading form for good.
 */
export const FIRST_READ_ANSWER_MS = 60_000;
/**
 * How long a read of the packs of one shipment waits for its answer after the reader's own action. Under a new plan (a
 * receipt, a release or a reset makes one) the instance works out every quantity of the open shortages' shipments by
 * itself, one shipment after another. A first read of a shipment waits for that work when it is on that shipment (50
 * seconds at most on the instance), and otherwise works the quantities out itself, which took 8 to 19 seconds for the
 * 440 packs where it was measured and longer on a busy machine; while another read works a shipment out for the same
 * workspace, it waits for that read first (30 seconds at most, its other wait counted in). The wait covers the
 * instance's own waits and one working out on a slow machine; later answers of the same plan come at once.
 */
export const PACKS_ANSWER_MS = 120_000;
/**
 * Whether reads are given up after their wait: from the reader's first own action, or "Read again", until the workspace
 * starts a new generation that the reader's own reset did not start. A page's first reads wait longer, and are asked again.
 */
let readsBounded = false;

/** From now on reads are given up after their wait (true), or wait for their answer (false). */
export function boundReads(on = true): void {
  readsBounded = on;
}
let onGenerationEnded: () => void = () => {};

/** Called when any answer says the workspace's generation ended: the page then reads everything again. */
export function setGenerationEndedHandler(handler: () => void): void {
  onGenerationEnded = handler;
}

/** The generation the page last saw, sent with every change. */
export const currentGeneration = (): number | null => generation;

/** Resets and starts of the page's own under way: each announces its own change of generation. */
let ownChanges = 0;

/**
 * Takes the generation an answer carries. A newer one that no reset or start of the page's own brought means the
 * workspace was reset elsewhere (another tab): that is announced once, so the page drops what it held of the old one
 * instead of sending its changes under the new generation. A late answer of an older generation never gets here (each
 * change of generation turns those into stale answers), so an older one is taken as it is, as on a first read. An
 * answer from another workspace than the one the page's start named means the visit itself was replaced.
 */
function remember(body: unknown, start: boolean, sentAfterStart: number): void {
  const ctx = (body as { context?: { generation?: unknown; workspaceId?: unknown } } | null)?.context;
  if (!ctx || typeof ctx.generation !== 'number') return;
  const before = generation;
  const id = typeof ctx.workspaceId === 'string' ? ctx.workspaceId : null;
  // The page's start (POST /workspace, the first call of a page load, asked again once its generation ended elsewhere)
  // names the workspace it reads from then on. An answer to a request sent before the latest start (an earlier start's
  // included), or while a start is on its way, says nothing about the workspace the page reads now.
  if (start && id !== null && sentAfterStart === startsSent) workspaceId = id;
  const sinceStart = !start && startsUnderWay === 0 && sentAfterStart === startsSent;
  // An answer that names the workspace came with the cookie: the browser keeps it.
  if (sinceStart) freshVisit = false;
  if (ownChanges > 0 || before === null) {
    generation = ctx.generation;
    if (id !== null && workspaceId === null) workspaceId = id;
    return;
  }
  // An answer from another workspace, with no start or reset of the page's own under way: the visit this page showed was
  // replaced (a new tab opened the demo after it ended, and the cookie now names the new visit). Nothing more is read or
  // sent for the old one, and the page says its visit ended, as an expired one does, so it never shows yesterday's state
  // or writes into the new visit.
  if (sinceStart && id !== null && workspaceId !== null && id !== workspaceId) {
    markExpired(
      new ApiError({
        status: 410,
        code: 'workspace_replaced',
        message: NO_ANSWER,
        correlationId: null,
        details: null,
        retryAfter: null,
      }),
    );
    throw staleAnswer();
  }
  if (id !== null && workspaceId === null) workspaceId = id;
  generation = ctx.generation;
  if (ctx.generation <= before || endedGeneration === before) return;
  endedGeneration = before;
  onGenerationEnded();
  emit({ reason: 'ended', previous: before, next: ctx.generation, context: ctx as Context });
}

/**
 * Why the workspace the page shows is no longer the one it read: it expired (an answer 410 workspace_expired), the
 * person reset it, the person started again after it expired, or another tab reset it (409 generation_ended).
 */
export type GenerationChangeReason = 'expired' | 'reset' | 'started' | 'ended';

export interface GenerationChange {
  reason: GenerationChangeReason;
  /** The generation the page held. */
  previous: number | null;
  /** The new generation, or null while it is not known yet (after an expiry, or a reset made elsewhere). */
  next: number | null;
  /** The new generation's context, when the answer that made the change carries it (a reset, a start). */
  context: Context | null;
  /** True where the page's own reset was refused because the workspace had been reset elsewhere first. */
  ownReset?: boolean;
}

type GenerationListener = (change: GenerationChange) => void;

const listeners = new Set<GenerationListener>();
/** Raised by every change, so an answer to a call sent before it is known to belong to the old generation. */
let epoch = 0;
let expired: ApiError | null = null;
/** The generation already announced as ended, so a second refusal for it announces nothing again. */
let endedGeneration: number | null | undefined;

/** Registers a listener for every change of generation; returns the function that removes it. In registration order. */
export function onGenerationChange(listener: GenerationListener): () => void {
  const own: GenerationListener = (change) => listener(change);
  listeners.add(own);
  return () => void listeners.delete(own);
}

function emit(change: GenerationChange): void {
  epoch += 1;
  for (const listener of [...listeners]) listener(change);
}

/** True from an answer 410 workspace_expired until "Start again" has made a new workspace. */
export const workspaceExpired = (): boolean => expired !== null;

/**
 * Whether the page ended because the browser did not keep the demo's cookie: refused for a visitor right after its own
 * new visit. Start again would only make another visit, so it is not offered.
 */
export const cookieNotKept = (): boolean => expired !== null && cookieRefused;

/** An answer that arrived after the generation it was asked for had changed: every caller ignores it. */
export const isStaleAnswer = (error: unknown): boolean =>
  error instanceof ApiError && error.code === 'stale_generation';

const staleAnswer = () =>
  new ApiError({
    status: 0,
    code: 'stale_generation',
    message: NO_ANSWER,
    correlationId: null,
    details: null,
    retryAfter: null,
  });

function markExpired(error: ApiError): void {
  if (expired) return;
  expired = error;
  emit({ reason: 'expired', previous: generation, next: null, context: null });
}

/** Whether the path names an id of a generation before this one (`rel-2-1` while the page holds generation 3). */
function namesOlderGeneration(path: string, current: number | null): boolean {
  if (current === null) return false;
  return path.split('/').some((segment) => {
    const m = /^[a-z]{2,3}-(\d+)-/.exec(decodeURIComponent(segment));
    return m !== null && Number(m[1]) < current;
  });
}

/**
 * A refusal generation_ended of a call sent with the page's own generation means the workspace was reset elsewhere.
 * A refusal for an id of an older generation, or for a generation already announced, says nothing new, so asking
 * again cannot go round in a loop.
 */
const RESET_PATH = '/workspace/reset';

/** A refusal because the workspace's generation ended: it was reset since the call's generation was read. */
const isGenerationEnded = (error: unknown): boolean =>
  error instanceof ApiError && error.status === 409 && error.code === 'generation_ended';

/** The page's own reset met a reset made elsewhere first: the generation it held ended, announced once. */
function endedBeforeOwnReset(held: number): void {
  if (held === endedGeneration) return;
  endedGeneration = held;
  onGenerationEnded();
  emit({ reason: 'ended', previous: held, next: null, context: null, ownReset: true });
}

function announceEnded(sentGeneration: number | null, path: string): void {
  if (sentGeneration !== generation || sentGeneration === endedGeneration) return;
  if (namesOlderGeneration(path, sentGeneration)) return;
  endedGeneration = sentGeneration;
  onGenerationEnded();
  const change: GenerationChange = { reason: 'ended', previous: sentGeneration, next: null, context: null };
  emit(path === RESET_PATH ? { ...change, ownReset: true } : change);
}

interface Call {
  method: 'GET' | 'POST';
  path: string;
  query?: Record<string, string | number | undefined>;
  body?: unknown;
  action?: Action;
  keyed?: boolean;
  /** The one call allowed while the workspace is expired: "Start again". It names no generation. */
  whileExpired?: boolean;
  /** Statuses besides 2xx whose body is the answer itself (GET /health/ready answers 503 in the same shape). */
  answers?: number[];
  /**
   * A look for the browser's visit before a start is sent again: no visitor for the cookie, or an expired one, is its
   * answer, never the end of the page's visit.
   */
  probe?: boolean;
  /**
   * A change the page sends again by itself when the answer is that the workspace is busy: that answer says nothing
   * was done, so the same action goes again with the same key, after the wait the answer names.
   */
  againWhenBusy?: boolean;
  /** How long this read waits for its answer after the reader's own action, where it is not `READ_ANSWER_MS`. */
  readWait?: number;
}

/**
 * How long the page waits before it sends a change again that was answered "the workspace is busy", try by try, where
 * the answer names no wait of its own; after the last, the answer is shown with "Try again". No wait is longer than
 * the longest of these.
 */
export const BUSY_WAITS_MS = [1_000, 2_000, 4_000];

/** The instance's own answer that the workspace's lock was not granted in time: nothing was read or changed. */
export const isBusy = (e: unknown): e is ApiError =>
  e instanceof ApiError && e.status === 503 && e.code === 'workspace_busy';

/**
 * A call, and for a change marked so, the same call again by itself while the answer is that the workspace is busy:
 * up to three more times, each after the wait the answer names (or 1, 2 and 4 seconds). A reset or an expiry in the
 * meantime ends it: the change belonged to the workspace before.
 */
async function call<T>(c: Call): Promise<Answer<T>> {
  for (let n = 0; ; n += 1) {
    try {
      return await callOnce<T>(c);
    } catch (e) {
      if (!c.againWhenBusy || n >= BUSY_WAITS_MS.length || !isBusy(e)) throw e;
      const sentEpoch = epoch;
      const longest = BUSY_WAITS_MS[BUSY_WAITS_MS.length - 1];
      const wait = Math.min(e.retryAfter !== null ? e.retryAfter * 1000 : BUSY_WAITS_MS[n], longest);
      await new Promise((resolve) => setTimeout(resolve, wait));
      if (epoch !== sentEpoch || expired) throw e;
    }
  }
}

export interface Answer<T> {
  status: number;
  data: T;
  correlationId: string | null;
}

async function callOnce<T>({
  method,
  path,
  query,
  body,
  action,
  keyed,
  whileExpired,
  answers,
  probe,
  readWait = READ_ANSWER_MS,
}: Call): Promise<Answer<T>> {
  // Once the workspace has expired nothing is asked of it, so no poll goes out, until the person starts again.
  if (expired && !whileExpired) throw expired;
  // A read of an id of a generation before the page's own (a shortage still on screen as a reset lands) cannot be
  // answered by this workspace: it is not sent, and every caller ignores it as an answer of the old generation.
  if (method === 'GET' && namesOlderGeneration(path, generation)) throw staleAnswer();
  const sentEpoch = epoch;
  const sentGeneration = generation;
  const start = method === 'POST' && path === '/workspace';
  if (start) {
    startsSent += 1;
    startsUnderWay += 1;
  }
  const sentAfterStart = startsSent;
  const qs = new URLSearchParams();
  for (const [k, v] of Object.entries(query ?? {})) if (v !== undefined && v !== '') qs.set(k, String(v));
  const url = `${API_BASE}${path}${qs.size ? `?${qs}` : ''}`;
  const headers: Record<string, string> = {
    Accept: 'application/json',
    'X-Correlation-Id': action?.correlationId ?? PAGE_LOAD,
  };
  if (method !== 'GET') {
    headers['X-Contrast-Request'] = '1';
    if (generation !== null && !whileExpired) headers['X-Contrast-Generation'] = String(generation);
  }
  if (keyed && action) headers['Idempotency-Key'] = action.idempotencyKey;
  if (body !== undefined) headers['Content-Type'] = 'application/json';
  let response: Response;
  let text: string;
  // A change with no answer at all is given up after a while, so the person is told and can press again (with the
  // same key, which the server answers once) instead of waiting on a button that never comes back. A read is given up
  // sooner: the part waiting for it then offers to read it again.
  const giveUp = new AbortController();
  const firstRead = method === 'GET' && !readsBounded;
  const wait = method !== 'GET' ? CHANGE_ANSWER_MS : firstRead ? FIRST_READ_ANSWER_MS : readWait;
  const timer = setTimeout(() => giveUp.abort(), wait);
  // When this read was asked for, on the same count as the reader's own actions.
  const askedAt = method === 'GET' ? tick() : 0;
  // Given up whether or not the fetch itself heeds the signal (a stand-in fetch in front of the page may not).
  const gaveUp = new Promise<never>((_, reject) =>
    giveUp.signal.addEventListener('abort', () => reject(new Error('No answer came in time.'))),
  );
  gaveUp.catch(() => {});
  try {
    response = await Promise.race([
      fetch(url, {
        method,
        headers,
        body: body === undefined ? undefined : JSON.stringify(body),
        credentials: 'same-origin',
        // Never from the browser's own store: a new visit's answers carry the same entity tags as the visit before it
        // (a fresh workspace holds the same data), so a stored answer would come back naming the old workspace, and the
        // page would take its new visit for one replaced.
        cache: 'no-store',
        signal: giveUp.signal,
      }),
      gaveUp,
    ]);
    text = await Promise.race([response.text(), gaveUp]);
  } catch {
    if (epoch !== sentEpoch) throw staleAnswer();
    if (firstRead && giveUp.signal.aborted) throw firstReadUnanswered();
    throw noAnswer(0, null, NO_ANSWER, null, giveUp.signal.aborted);
  } finally {
    clearTimeout(timer);
    if (start) startsUnderWay -= 1;
  }
  // An answer for a generation the page has left is not remembered and shows nothing. One is kept: the page's own reset
  // refused because the generation had ended, which a read answered first may already have announced. That refusal is
  // what tells a reset made elsewhere from this reset's own, and it carries nothing to remember.
  const late = epoch !== sentEpoch;
  if (late && !(path === RESET_PATH && response.status === 409)) throw staleAnswer();
  let parsed: unknown = null;
  let json = true;
  try {
    parsed = text ? JSON.parse(text) : null;
  } catch {
    json = false;
  }
  const cid = response.headers.get('X-Correlation-Id');
  const ok = response.ok || (answers?.includes(response.status) ?? false);
  if (ok && !json) throw noAnswer(response.status, cid);
  if (!ok) {
    const e = (parsed ?? {}) as Partial<ErrorBody>;
    const retry = Number(response.headers.get('Retry-After'));
    // A refusal that is not the application's own may still say what happened in a short sentence of plain text (the
    // edge's: too many requests, or the demo not answering): that sentence is shown, not the installer's.
    const plain = json ? null : plainSentence(response, text);
    // A 5xx that is not the application's own (a gateway's or the tunnel's page, the edge's sentence, a gateway's JSON
    // without the application's code and message) says nothing of whether a change was made: it is taken as no answer,
    // so the reader's own action is settled by reading again.
    const own = json && typeof e.code === 'string' && typeof e.message === 'string';
    if (!own && response.status >= 500)
      throw noAnswer(
        response.status,
        cid,
        plain ?? NO_ANSWER,
        Number.isFinite(retry) && retry > 0 ? retry : null,
      );
    const error = new ApiError({
      status: response.status,
      code: typeof e.code === 'string' ? e.code : response.status === 429 ? 'rate_limited' : 'server_error',
      message: typeof e.message === 'string' && e.message ? e.message : (plain ?? NO_ANSWER),
      correlationId: typeof e.correlationId === 'string' ? e.correlationId : cid,
      details: (e.details as Record<string, unknown> | undefined) ?? null,
      retryAfter: Number.isFinite(retry) && retry > 0 ? retry : null,
    });
    if (late && error.code !== 'generation_ended') throw staleAnswer();
    if (probe && (response.status === 401 || response.status === 410)) throw error;
    if (response.status === 410 && error.code === 'workspace_expired') markExpired(error);
    // No visitor for the cookie sent (or none sent): the visit is gone, and Start again makes a new one. Right after this
    // page's own new visit it means the browser did not keep the cookie: starting again would only make another visit.
    if (response.status === 401 && error.code === 'visitor_required') {
      cookieRefused = freshVisit;
      markExpired(error);
    }
    if (response.status === 409 && error.code === 'generation_ended') announceEnded(sentGeneration, path);
    throw error;
  }
  remember(parsed, start, sentAfterStart);
  if (start && sentAfterStart === startsSent)
    freshVisit = (parsed as { created?: unknown } | null)?.created === true;
  if (method === 'GET') stamp(parsed, askedAt);
  return { status: response.status, data: parsed as T, correlationId: cid };
}

/** Nothing answered, or what answered is not the application. */
const noAnswer = (
  status: number,
  correlationId: string | null,
  message = NO_ANSWER,
  retryAfter: number | null = null,
  unanswered = false,
) =>
  new ApiError({
    status,
    code: 'no_answer',
    message,
    correlationId,
    details: null,
    retryAfter,
    unanswered,
  });

/** The longest plain-text answer taken as a sentence to show. */
const PLAIN_SENTENCE_MAX = 200;

/** A short plain-text answer's own sentence, or null for a page (markup), an empty answer or anything long. */
function plainSentence(response: Response, text: string): string | null {
  const type = response.headers.get('Content-Type') ?? '';
  const sentence = text.trim();
  if (!/^text\/plain\b/i.test(type) || !sentence || sentence.length > PLAIN_SENTENCE_MAX) return null;
  return /[<>]/.test(sentence) ? null : sentence;
}

/** A page's first read that had no answer in its long wait: it is asked again, never shown as an error. */
const firstReadUnanswered = () =>
  new ApiError({
    status: 0,
    code: 'first_read_unanswered',
    message: NO_ANSWER,
    correlationId: null,
    details: null,
    retryAfter: null,
  });

/** Whether a read was a page's first and had no answer in its long wait, so it is to be asked again. */
export const isFirstReadUnanswered = (error: unknown): boolean =>
  error instanceof ApiError && error.code === 'first_read_unanswered';

const data = <T>(p: Promise<Answer<T>>): Promise<T> => p.then((a) => a.data);

/** POST /workspace: the first call of every page load; makes or finds the workspace. */
export const createWorkspace = () =>
  data(call<WorkspaceCreated>({ method: 'POST', path: '/workspace', body: {} }));

/** GET /workspace: the workspace's rules (its time zone among them). */
export const getWorkspace = () => data(call<WorkspaceInfo>({ method: 'GET', path: '/workspace' }));

/**
 * GET /workspace asked while the page cannot reach Contrast, to learn when it answers again: a read, under a correlation
 * id of its own each time, so each try can be told apart from the page's reads in the logs.
 */
export const askWorkspace = () =>
  data(
    call<WorkspaceInfo>({
      method: 'GET',
      path: '/workspace',
      action: { idempotencyKey: '', correlationId: correlationId() },
    }),
  );

/**
 * GET /workspace asked before a start is sent again, to find a visit this browser already has: one made by a start whose
 * cookie arrived and whose answer was lost. It makes no visit. Null when there is none for this browser (no visitor for
 * the cookie, or an expired one): the start is then sent again. On an installation, with no visitors, it is the
 * workspace.
 */
export async function findWorkspace(): Promise<WorkspaceInfo | null> {
  try {
    return await data(call<WorkspaceInfo>({ method: 'GET', path: '/workspace', probe: true }));
  } catch (e) {
    if (
      e instanceof ApiError &&
      ((e.status === 401 && e.code === 'visitor_required') ||
        (e.status === 410 && e.code === 'workspace_expired'))
    )
      return null;
    throw e;
  }
}

/**
 * "Start again", pressed by the person after the workspace expired: a new workspace from POST /workspace, the one call made
 * while expired. The page then reads everything again.
 */
export async function startAgain(): Promise<WorkspaceCreated> {
  const previous = generation;
  ownChanges += 1;
  let answer: WorkspaceCreated;
  try {
    answer = await data(
      call<WorkspaceCreated>({ method: 'POST', path: '/workspace', body: {}, whileExpired: true }),
    );
  } finally {
    ownChanges -= 1;
  }
  expired = null;
  cookieRefused = false;
  endedGeneration = undefined;
  emit({ reason: 'started', previous, next: answer.context.generation, context: answer.context });
  return answer;
}

/**
 * Starts the workspace again from its scenario, as a new generation. A repeat with the same key replays the first
 * answer, even when it still carries the old generation. The page then drops what it held of the old one.
 */
export async function resetWorkspace(action: Action): Promise<ResetResponse> {
  const previous = generation;
  ownChanges += 1;
  let answer: ResetResponse;
  try {
    answer = await data(
      call<ResetResponse>({ method: 'POST', path: RESET_PATH, body: {}, action, keyed: true }),
    );
  } catch (error) {
    // Refused because the workspace was reset elsewhere first (another tab or browser). A read answered meanwhile may
    // already have brought the newer generation, taken quietly while this reset was on its way, so the refusal alone
    // would announce nothing: the generation the page held is announced as ended here, once, and the page reads the
    // workspace again from its start.
    if (isGenerationEnded(error) && previous !== null) endedBeforeOwnReset(previous);
    throw error;
  } finally {
    ownChanges -= 1;
  }
  if (answer.context.generation !== previous)
    emit({ reason: 'reset', previous, next: answer.context.generation, context: answer.context });
  return answer;
}

/**
 * Calculates the plan again and publishes it when it differs from the current one. It takes no key: sent twice, it
 * only calculates twice.
 */
export const refreshPlan = () =>
  data(
    call<RefreshResponse>({
      method: 'POST',
      path: '/plan/refresh',
      body: {},
      action: { idempotencyKey: '', correlationId: correlationId() },
    }),
  );

/** GET /health/ready: whether the installation is ready, stage by stage, with its checks; the same answer on 200 and 503. */
export const getReady = () => data(call<Ready>({ method: 'GET', path: '/health/ready', answers: [503] }));

/** GET /calendar: the plan's open orders by committed ship date, the grid by store and the undelivered shipments. */
export const getCalendar = (planId: string, part?: string) =>
  data(call<CalendarResponse>({ method: 'GET', path: '/calendar', query: { planId, part } }));

/**
 * GET /board: one page of the board's rows, with the summary and the tab counts. `around` asks for the page that holds
 * that order, starting two rows before it; it is never sent with a cursor.
 */
export const getBoard = ({
  tab = 'due_now',
  limit,
  cursor,
  around,
  state,
  blockedBy,
}: {
  tab?: BoardTab;
  limit?: number;
  cursor?: string;
  around?: string;
  state?: OrderState;
  blockedBy?: string;
} = {}) =>
  data(
    call<BoardResponse>({
      method: 'GET',
      path: '/board',
      query: { tab, state, blockedBy, around: cursor ? undefined : around, limit, cursor },
    }),
  );

/**
 * GET /orders/{orderId}/evidence: one order's evidence: its lines, parts and lots, blockers, inbound shipments and the
 * rules in force.
 */
export const getOrderEvidence = (orderId: string) =>
  data(call<OrderEvidence>({ method: 'GET', path: `/orders/${encodeURIComponent(orderId)}/evidence` }));

/** GET /parts/{partId}: one part's stock, lots, demand, blocked orders, inbound shipments and shortage. */
export const getPart = (partId: string) =>
  data(call<PartEvidence>({ method: 'GET', path: `/parts/${encodeURIComponent(partId)}` }));

/** The request of GET /lots/next: an ingredient, how many units and the ship date (the planning date when left out). */
export interface NextLotRequest {
  part: string;
  quantity: number;
  shipDate?: string;
}

/**
 * The instance's own API page, served beside the API's description: every call listed, its GET requests sent from the
 * browser with this page's session.
 */
export const API_PAGE = `${API_BASE}/docs/`;

/**
 * The API page opened at one call, named as the description names it ("getNextLot"), with its fields filled from
 * `query` when one is given ("getNextLot?part=PART002&quantity=1").
 */
export function apiPageCall(operationId: string, query?: URLSearchParams): string {
  const fields = query ? String(query) : '';
  return `${API_PAGE}#${encodeURIComponent(operationId)}${fields ? `?${fields}` : ''}`;
}

/** The query of GET /lots/next for a request. */
export function nextLotQuery({ part, quantity, shipDate }: NextLotRequest): URLSearchParams {
  const qs = new URLSearchParams({ part, quantity: String(quantity) });
  if (shipDate) qs.set('shipDate', shipDate);
  return qs;
}

/** The address of GET /lots/next for a request, as the page asks it and as anyone can open it. */
export const nextLotAddress = (request: NextLotRequest): string =>
  `${API_BASE}/lots/next?${nextLotQuery(request)}`;

/** GET /lots/next (getNextLot): the lot to use next for a quantity of one ingredient, and the lots passed over. */
export const getNextLot = ({ part, quantity, shipDate }: NextLotRequest) =>
  data(call<NextLotResponse>({ method: 'GET', path: '/lots/next', query: { part, quantity, shipDate } }));

/** POST /releases/preview: a release preview of the ticked orders, or of every order due now. Reserves nothing. */
export const previewRelease = (selection: { orderIds: string[] } | { selection: 'due_now' }) =>
  data(
    call<PreviewResponse>({
      method: 'POST',
      path: '/releases/preview',
      body: selection,
      againWhenBusy: true,
    }),
  );

/** POST /releases: approves a preview, which reserves its lots. */
export const approveRelease = (previewToken: string, action: Action) =>
  data(
    call<ReleaseCreated>({
      method: 'POST',
      path: '/releases',
      body: { previewToken },
      action,
      keyed: true,
      againWhenBusy: true,
    }),
  );

/** GET /releases: the workspace's releases. */
export const listReleases = () => data(call<ReleaseList>({ method: 'GET', path: '/releases' }));

/** GET /releases/{releaseId}: one release. */
export const getRelease = (releaseId: string) =>
  data(call<ReleaseEnvelope>({ method: 'GET', path: `/releases/${encodeURIComponent(releaseId)}` }));

/** GET /tasks: the workflow tasks Supply Chain Orchestrator holds for this workspace, open ones and those answered lately. */
export const listTasks = () => data(call<TaskList>({ method: 'GET', path: '/tasks' }));

/** GET /tasks/{taskId}: one workflow task of this workspace, open or answered. */
export const getTask = (taskId: string) =>
  data(call<TaskEnvelope>({ method: 'GET', path: `/tasks/${encodeURIComponent(taskId)}` }));

/** Cancels a release before packing starts, which gives its lots back. */
export const cancelRelease = (releaseId: string, action: Action, reason?: string) =>
  data(
    call<ReleaseEnvelope>({
      method: 'POST',
      path: `/releases/${encodeURIComponent(releaseId)}/cancel`,
      body: reason === undefined ? {} : { reason },
      action,
      keyed: true,
      againWhenBusy: true,
    }),
  );

/**
 * Marks packing started. The answer is an operation to follow until it succeeds or fails, or, when the installation
 * records packing in its own table, the release itself.
 */
export const startPacking = (releaseId: string, action: Action) =>
  data(
    call<PackingStartAnswer>({
      method: 'POST',
      path: `/releases/${encodeURIComponent(releaseId)}/packing/start`,
      body: {},
      action,
      keyed: true,
      againWhenBusy: true,
    }),
  );

/** Sends a packing task that was not sent again, under the release's own guard and the action's key. */
export const sendPacking = (releaseId: string, action: Action) =>
  data(
    call<OperationEnvelope>({
      method: 'POST',
      path: `/releases/${encodeURIComponent(releaseId)}/packing/send`,
      body: {},
      action,
      keyed: true,
      againWhenBusy: true,
    }),
  );

/** Whether a packing start answered with an operation to follow rather than with the release. */
export const isOperationAnswer = (answer: PackingStartAnswer): answer is OperationEnvelope =>
  'operation' in answer;

/** The state of slow work the page follows, read every pollAfterSeconds until it succeeds or fails. */
export const getOperation = (operationId: string) =>
  data(call<OperationEnvelope>({ method: 'GET', path: `/operations/${encodeURIComponent(operationId)}` }));

/** The workspace's audit record, newest first, of one type or about one subject when given. */
export const listAudit = ({
  type,
  subject,
  limit,
  cursor,
}: { type?: AuditType; subject?: string; limit?: number; cursor?: string } = {}) =>
  data(call<AuditList>({ method: 'GET', path: '/audit', query: { type, subject, limit, cursor } }));

/** The import check report of the snapshot the installation loaded. */
export const getImportReport = () =>
  data(call<ImportReportEnvelope>({ method: 'GET', path: '/import/report' }));

/** GET /shortages: the shortage episodes, in part id order. */
export const listShortages = ({
  state,
  limit,
  cursor,
}: { state?: string; limit?: number; cursor?: string } = {}) =>
  data(call<ShortageList>({ method: 'GET', path: '/shortages', query: { state, limit, cursor } }));

/** GET /shortages/{episodeId}: one shortage with its evidence, options, proposal and decision. */
export const getShortage = (episodeId: string) =>
  data(call<ShortageDetail>({ method: 'GET', path: `/shortages/${encodeURIComponent(episodeId)}` }));

/**
 * GET /shortages/{episodeId}/packs: what receiving each whole quantity of a shipment of the shortage's ingredient would
 * free and cost, the fewest packs that free a named order, and the orders at one quantity. Nothing is recorded.
 */
export const getShortagePacks = (
  episodeId: string,
  ask: { shipmentId: string; orderId?: string | null; quantity?: number | null },
) =>
  data(
    call<ShortagePacks>({
      method: 'GET',
      path: `/shortages/${encodeURIComponent(episodeId)}/packs`,
      query: {
        shipmentId: ask.shipmentId,
        orderId: ask.orderId ?? undefined,
        quantity: ask.quantity ?? undefined,
      },
      readWait: PACKS_ANSWER_MS,
    }),
  );

/**
 * GET /shortages/{episodeId}/product-record: the decision issue as Supply Chain Orchestrator holds it, read only, through
 * Contrast's one route for it. A product that does not answer in time still gives 200, with the last good read.
 */
export const getProductRecord = (episodeId: string, decisionIssueId: string) =>
  data(
    call<ProductRecord>({
      method: 'GET',
      path: `/shortages/${encodeURIComponent(episodeId)}/product-record`,
      query: { decisionIssueId },
    }),
  );

/** POST /shortages/{episodeId}/analyse: asks for the shortage's analysis (outside the base workspace). */
export const analyseShortage = (episodeId: string, action: Action) =>
  data(
    call<OperationEnvelope>({
      method: 'POST',
      path: `/shortages/${encodeURIComponent(episodeId)}/analyse`,
      body: {},
      action,
      keyed: true,
      againWhenBusy: true,
    }),
  );

/** POST /shortages/{episodeId}/decide: records the choice of one option. */
export const decideShortage = (episodeId: string, request: DecideRequest, action: Action) =>
  data(
    call<OperationEnvelope>({
      method: 'POST',
      path: `/shortages/${encodeURIComponent(episodeId)}/decide`,
      body: request,
      action,
      keyed: true,
      againWhenBusy: true,
    }),
  );

/**
 * POST /shortages/{episodeId}/retry: tries a decision that failed again (its analysis, or the sending of a choice it
 * holds), answered with an operation to follow.
 */
export const retryShortage = (episodeId: string, request: RetryRequest, action: Action) =>
  data(
    call<OperationEnvelope>({
      method: 'POST',
      path: `/shortages/${encodeURIComponent(episodeId)}/retry`,
      body: request,
      action,
      keyed: true,
      againWhenBusy: true,
    }),
  );

/**
 * GET /weather/status: the humidity readings, the newest damp spell of the source in use and its inspection
 * decision.
 */
export const getWeatherStatus = () =>
  data(call<WeatherStatusEnvelope>({ method: 'GET', path: '/weather/status' }));

/** POST /weather/decisions/{decisionIssueId}/decide: answers the inspection decision, Inspect or Dismiss. */
export const decideHumidity = (decisionIssueId: string, request: HumidityDecideRequest, action: Action) =>
  data(
    call<OperationEnvelope>({
      method: 'POST',
      path: `/weather/decisions/${encodeURIComponent(decisionIssueId)}/decide`,
      body: request,
      action,
      keyed: true,
      againWhenBusy: true,
    }),
  );

/**
 * POST /weather/decisions/{decisionIssueId}/retry: tries a humidity decision that failed again (its analysis, or the
 * sending of a choice it holds), answered with an operation to follow, as the shortage's retry is.
 */
export const retryHumidity = (decisionIssueId: string, request: HumidityRetryRequest, action: Action) =>
  data(
    call<OperationEnvelope>({
      method: 'POST',
      path: `/weather/decisions/${encodeURIComponent(decisionIssueId)}/retry`,
      body: request,
      action,
      keyed: true,
      againWhenBusy: true,
    }),
  );

/** GET /shipments/{shipmentId}: one supply shipment with the receipt form's lines, the guide under each, and whether it can be recorded. */
export const getShipment = (shipmentId: string) =>
  data(call<ShipmentDetail>({ method: 'GET', path: `/shipments/${encodeURIComponent(shipmentId)}` }));

/**
 * POST /receipts/preview: what recording these lines would change, worked out on the current plan, with the plan it
 * ran on. It takes no key and stores nothing, so it is asked again freely.
 */
export const previewReceipt = (request: ReceiptRequest) =>
  data(
    call<ReceiptPreview>({
      method: 'POST',
      path: '/receipts/preview',
      body: request,
      action: { idempotencyKey: '', correlationId: correlationId() },
    }),
  );

/**
 * POST /receipts: records the receipt the page previewed, with the plan the preview ran on (`basedOnPlanId`), under
 * one key per press of "Record receipt". An answer that did not arrive is asked again with the same key and the same
 * body, which the server answers once.
 */
export const recordReceipt = (request: ReceiptRequest, action: Action) =>
  call<ReceiptEnvelope>({ method: 'POST', path: '/receipts', body: request, action, keyed: true });

/**
 * GET /rules/last-day (getLastDayReadings): the shelf life's last day read both ways on the workspace's data, worked
 * out when asked and kept nowhere on the server.
 */
export const getLastDayReadings = () =>
  data(call<LastDayReadingsResponse>({ method: 'GET', path: '/rules/last-day' }));

/**
 * GET /days/next (getDayAhead): the planning date and the next working day side by side, with nothing received in
 * between, worked out when asked and kept nowhere on the server.
 */
export const getDayAhead = () => data(call<DayAheadResponse>({ method: 'GET', path: '/days/next' }));

/**
 * GET /orders/{orderId}/first: what putting this order ahead of every other order in the queue would change against
 * the current plan, the orders made ready and those that pay. Nothing is recorded, so it is asked again freely.
 */
export const getOrderFirst = (orderId: string) =>
  data(call<OrderFirstLook>({ method: 'GET', path: `/orders/${encodeURIComponent(orderId)}/first` }));

/**
 * GET /product-held/{group}: one group of what Supply Chain Orchestrator holds now of the workspace's work (its KPIs,
 * issues, worklist tasks or reserved lots), read live from the product and only when asked. A product that does not
 * answer still gives 200, with the group's failure.
 */
export const getProductHeld = (group: ProductHeldGroup) =>
  data(call<ProductHeld>({ method: 'GET', path: `/product-held/${encodeURIComponent(group)}` }));

/**
 * GET /suppliers/{supplierId}/deliveries: one supplier's record behind its row of "Late deliveries by supplier", its
 * delivered shipments newest first and its overdue ones still on the way, read from the product's supply shipment
 * records. It reads only.
 */
export const getSupplierDeliveries = (supplierId: string) =>
  data(
    call<SupplierDeliveries>({
      method: 'GET',
      path: `/suppliers/${encodeURIComponent(supplierId)}/deliveries`,
    }),
  );

/**
 * POST /tasks/{taskId}/inspected: marks an inspection task done in Supply Chain Orchestrator, as its own Workflow inbox
 * would, under one key per press of "Mark inspected". The answer is the task as the product now holds it: completed with
 * Done as the workflow user contrast_sam.
 */
export const markInspected = (taskId: string, action: Action) =>
  data(
    call<TaskEnvelope>({
      method: 'POST',
      path: `/tasks/${encodeURIComponent(taskId)}/inspected`,
      body: {},
      action,
      keyed: true,
      againWhenBusy: true,
    }),
  );

/**
 * POST /shortages/{episodeId}/sco-runs: asks Supply Chain Orchestrator to try the deliveries the table shows (one or
 * two, in the table's order) in its Scenario Analysis, under one key per press. The answer (202) is the run as Contrast
 * holds it at once, in the form GET .../sco-runs/latest gives.
 */
export const startScoRun = (episodeId: string, shipmentIds: string[], action: Action) =>
  data(
    call<ScoRunAnswer>({
      method: 'POST',
      path: `/shortages/${encodeURIComponent(episodeId)}/sco-runs`,
      body: { shipmentIds },
      action,
      keyed: true,
      againWhenBusy: true,
    }),
  );

/**
 * GET /shortages/{episodeId}/sco-runs/latest: the newest run of this shortage's deliveries, read back from the product
 * at most every 2 seconds, beside Contrast's own figures for the same deliveries; state off or idle when there is none.
 */
export const getLatestScoRun = (episodeId: string) =>
  data(
    call<ScoRunAnswer>({
      method: 'GET',
      path: `/shortages/${encodeURIComponent(episodeId)}/sco-runs/latest`,
    }),
  );
