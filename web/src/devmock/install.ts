// Puts the mock in front of the page's calls to /contrast/api/ in `vite --mode mock`; every other request goes out as
// usual. Loaded by main.tsx in that mode only.
//
// The address's query sets the mock up: `?mock=raising`, `analysing`, `decided` or `failed` for the shortage's decision
// issue in that state, `failed-choice` for a failed issue that holds a choice the product did not take,
// `first-start` for an installation's first minutes (the issue being raised, no weather pass yet and no dashboard
// yet, whatever `?humidity=` and `?bi=` say) (awaiting a decision by default; `raising` moves on as the product's analysis would, after
// `?analysisMs=`, and `analysing` stays until a time is given), `not-ready` or `no-answer` for those states of the
// application, `expired` for a workspace that expires as soon as the page has opened it;
// `?workspace=visitor` or `shared` for a visitor's workspace or the demo's read-only view; `?switches=` with the
// server's names of switches away from their defaults, separated by commas; `?bi=local` for a workspace that gives
// the IRIS BI dashboard's address (none gives it by default); `?picture=1` for a build that holds the dashboard's
// picture, with a stand-in picture (none does by default; the picture is shown on a demo workspace); `?product=` with a reason why Supply Chain Orchestrator's own figures could not be read;
// `?humidity=` with a humidity state of MockOptions (`replay` by default, as an installation after its weather check;
// `none` for a weather service that has not reported); `?proposal=` with `model` or a Rules mode reason;
// `?issueRoute=api` for a decision issue Contrast raised through the issue API; `?analysisMs=` for how long the
// product's analysis takes (with `?mock=raising`, a long one shows the wait); `?episodeAfter=` with `receipt`,
// `next_day_review`, `evidence_changed` or `resolved`; `?supersedeAfterMs=` to change the evidence under the first
// shortage's decision issue that long after the page opened; `?worklist=` with the address of Supply Chain
// Orchestrator's worklist the workspace gives; `?visitorIssues=simulated` for a visitor's decision issues kept in
// Contrast only; `?detailMs=` for how long the answer of a shortage's own route takes (none by default), so the board's
// line under the shortage can be seen before its figures arrive; `?productRecords=1` for decision issues that give the
// addresses of their records in Supply Chain Orchestrator and the analysing process's name (none do by default);
// `?packing=failed` for a first packing task the product does not accept, which "Send again" then sends;
// `?packing=creating` for a packing task the product opens without its workflow task id for a day, as while it is
// still making it; `?retry=fails`, `refused` or `missing` for "Try again" on a failed decision that fails again, is
// refused, or meets an installation older than its route (it succeeds by default); `?after=release` for a workspace
// whose ready orders due now are already released, as after the guide's sixth step; `?receipt=` with what recording a
// receipt meets once (`received`, `plan-changed`, `busy`, `quota`, `reset`, `plan-failed` or `lost`, as MockOptions
// says; recorded by default); `?previewMs=` for how long a receipt's preview and its record take (none by default);
// `?cause=worklist` for a failed decision (`?mock=failed`, `failed-choice`, `?humidityDecision=`) whose task was answered
// in Supply Chain Orchestrator's worklist (each failed state gives its own cause by default); `?record=pending`, `stale`
// or `no-answer` for how the product answers a read of the decision issue's own record (it answers, and has closed
// what ended, by default). Each state of that record comes from the decision issue's own state: `?mock=raising`,
// `analysing`, `decided`, `failed` and `failed-choice`, the default awaiting a decision, a decision being saved for a
// moment after the press, `?supersedeAfterMs=` for an issue replaced while the shortage goes on, `?episodeAfter=resolved`
// for one no longer needed, and `?workspace=visitor&visitorIssues=simulated` for a simulated one. Answers that come
// late, are lost, or never come, as behind a slow tunnel: `?lose=` with the end of a change's path (`/decide`,
// `/releases`, `/cancel`, `/packing/start`, `/receipts`, `/workspace/reset`...) whose first answer is lost after the change
// was made; `?hang=` with the start of a read's path (`/board`, `/releases`, `/shortages`...) whose first read after the
// first change is never answered; `?late=` with the start of a read's path and `?lateMs=` (3000 by default) for every
// read of it answered that much later than it was asked, so a read asked before a press answers after the action.
// `?boardNotReady=` with how many times the board answers that the application is not ready, listing no shortage
// meanwhile, as an installation before its first plan; `?issue=onAnalyse` (with `?workspace=visitor`) for a shortage
// that has no decision issue until its analysis is asked, as on the public demo.
import type { DecisionIssueState } from '@/api/types';
import { standInDashboardPicture } from '@/panels/strip';
import { createMockApi, type MockOptions } from './api';
import { STAND_IN_PICTURE } from './dashboardPicture';
import type { ScoMockOptions } from './scoRuns';

/** The decision issue's states the address can start the shortage in. */
const ISSUE_STATES: readonly DecisionIssueState[] = ['raising', 'analysing', 'decided', 'failed'];
/** A day: long enough for a state to be looked at and filmed. */
const HELD_MS = 86_400_000;

export function installMockApi(): void {
  const search = new URLSearchParams(window.location.search);
  const start = search.get('mock');
  const workspace = search.get('workspace');
  const analysisMs = numberOf(search.get('analysisMs'));
  const api = createMockApi({
    startState: ISSUE_STATES.includes(start as DecisionIssueState)
      ? (start as DecisionIssueState)
      : start === 'failed-choice'
        ? 'failed'
        : start === 'first-start'
          ? 'raising'
          : 'awaiting_decision',
    failedWithChoice: start === 'failed-choice',
    notReadyTimes: start === 'not-ready' ? 2 : 0,
    noAnswerTimes: start === 'no-answer' ? 1000 : 0,
    workspace: workspace === 'visitor' || workspace === 'shared' ? workspace : 'base',
    boardNotReadyTimes: numberOf(search.get('boardNotReady')) ?? 0,
    issueOnAnalyse: search.get('issue') === 'onAnalyse',
    changedSwitches: (search.get('switches') ?? '').split(',').filter((name) => name !== ''),
    // The product creates the packing task a moment after an approval, so the list offers its start.
    handoffMs: 3000,
    // `?packing=failed`: the first packing task is not accepted by the product, so "Send again" can be seen.
    packingFailures: search.get('packing') === 'failed' ? 1 : 0,
    // `?packing=creating`: the product's task id stays to come, so the packing task is seen while it is made.
    packingTaskIdMs: search.get('packing') === 'creating' ? HELD_MS : undefined,
    retry: retryOf(search.get('retry')),
    receipt: receiptOf(search.get('receipt')),
    startReleased: search.get('after') === 'release',
    delayMs: receiptWait(numberOf(search.get('previewMs'))),
    humidityDecision: humidityDecisionOf(search.get('humidityDecision')),
    failureCause: search.get('cause') === 'worklist' ? 'worklist' : undefined,
    productRecord: productRecordOf(search.get('record')),
    // `?sco=same` (or counts, differs, failed, row-failed): the deliveries can be tried in Scenario Analysis, ending so;
    // `&scoBase=1` offers the product's run for the untouched snapshot, `&scoBusy=1` makes every press busy.
    scoRuns: search.get('sco')
      ? {
          outcome: (search.get('sco') === 'on' ? 'same' : search.get('sco')) as ScoMockOptions['outcome'],
          baseRun: search.get('scoBase') === '1',
          busy: search.get('scoBusy') === '1',
        }
      : undefined,
    // The dashboard is linked only where it opens something: the development data gives no dashboard address unless
    // `?bi=local` asks for one.
    biDashboard:
      search.get('bi') === 'local' && start !== 'first-start'
        ? '/contrast/bi/_DeepSee.UserPortal.DashboardViewer.zen?DASHBOARD=Contrast/Warehouse.dashboard'
        : null,
    // The development data's dashboard sign-in: made up at each load, never a real password.
    viewerPassword: search.get('bi') === 'local' ? Math.random().toString(36).slice(2, 14) : undefined,
    productFigure: (search.get('product') ?? 'read') as MockOptions['productFigure'],
    humidity: start === 'first-start' ? undefined : humidityOf(search.get('humidity')),
    proposal: (search.get('proposal') ?? undefined) as MockOptions['proposal'],
    issueRoute: search.get('issueRoute') === 'api' ? 'api' : undefined,
    // An analysis asked to be looked at stays under way until a time is given.
    analysisMs: analysisMs ?? (start === 'analysing' || start === 'first-start' ? HELD_MS : undefined),
    episodeAfter: (search.get('episodeAfter') ?? undefined) as MockOptions['episodeAfter'],
    worklist: search.get('worklist'),
    visitorIssues: search.get('visitorIssues') === 'simulated' ? 'simulated' : undefined,
    answerDelayMs: lateWait(
      detailWait(numberOf(search.get('detailMs'))),
      search.get('late'),
      numberOf(search.get('lateMs')) ?? 3000,
    ),
    ...lostAndHung(search.get('lose'), search.get('hang')),
    productRecords:
      search.get('productRecords') === '1'
        ? {
            issueUrl: '/product/issues/CONTRAST-D-A033EBA5',
            analysisUrl: '/product/trace/analysis',
            analysisProcess: 'Contrast.BP.ShortageAnalysis',
          }
        : null,
  });
  if (search.get('picture') === '1') standInDashboardPicture(STAND_IN_PICTURE);
  const supersedeAfter = numberOf(search.get('supersedeAfterMs'));
  if (supersedeAfter !== undefined) window.setTimeout(() => api.supersede(), supersedeAfter);
  // The first workspace the page opens expires at once, so its next read is refused as expired; "Start again" then
  // opens a new one as usual.
  let expireAfterStart = start === 'expired';
  const real = window.fetch.bind(window);
  window.fetch = async (input: RequestInfo | URL, init?: RequestInit) => {
    const request = new Request(input, init);
    const path = new URL(request.url).pathname;
    if (!path.startsWith('/contrast/api/')) return real(input, init);
    const answer = await api.handle(request);
    if (expireAfterStart && path === '/contrast/api/v1/workspace' && request.method === 'POST') {
      expireAfterStart = false;
      api.expire();
    }
    return answer;
  };
}

/** The humidity state named in the address: the replay unless another state, or `none`, is named. */
function humidityOf(value: string | null): MockOptions['humidity'] {
  if (value === 'none') return undefined;
  return (value ?? 'replay') as MockOptions['humidity'];
}

/** How "Try again" on a failed decision answers, as the address names it; it succeeds by default. */
function retryOf(value: string | null): MockOptions['retry'] {
  return value === 'fails' || value === 'refused' || value === 'missing' ? value : undefined;
}

/** How the product answers a read of the decision issue's record, as the address names it; it answers by default. */
function productRecordOf(value: string | null): MockOptions['productRecord'] {
  return value === 'pending' || value === 'stale' || value === 'no-answer' ? value : undefined;
}

/** What recording a receipt meets once, as the address names it; recorded by default. */
function receiptOf(value: string | null): MockOptions['receipt'] {
  const cases = ['received', 'plan-changed', 'busy', 'quota', 'reset', 'plan-failed', 'lost'] as const;
  return cases.find((c) => c === value);
}
/** The wait of a receipt's preview and of its record, and of nothing else. */
function receiptWait(ms: number | undefined): MockOptions['delayMs'] {
  if (ms === undefined) return undefined;
  return (path, method) => (method === 'POST' && path.startsWith('/receipts') ? ms : 0);
}
/** A failed humidity decision named in the address: `failed`, or `failed_choice` with Inspect kept. None by default. */
function humidityDecisionOf(value: string | null): MockOptions['humidityDecision'] {
  return value === 'failed' || value === 'failed_choice' ? value : undefined;
}

function numberOf(value: string | null): number | undefined {
  const n = value === null ? NaN : Number(value);
  return Number.isFinite(n) && n >= 0 ? n : undefined;
}

/** Every read whose path starts with `late` is answered `ms` later than it was handled, besides the shortage's own wait. */
function lateWait(
  detail: MockOptions['answerDelayMs'],
  late: string | null,
  ms: number,
): MockOptions['answerDelayMs'] {
  if (!late) return detail;
  return (path, method) =>
    method === 'GET' && path.startsWith(late)
      ? Math.max(ms, Number(detail?.(path, method) ?? 0))
      : (detail?.(path, method) ?? 0);
}

/**
 * `?lose=`: the first change whose path ends so has its answer lost after it was made. `?hang=`: the first read whose
 * path starts so, after the first change, is never answered.
 */
function lostAndHung(lose: string | null, hang: string | null): Partial<MockOptions> {
  let lost = false;
  let changed = false;
  let hung = false;
  return {
    lostAnswer: (path, method) => {
      if (!lose || lost || method === 'GET' || !path.endsWith(lose)) return false;
      lost = true;
      return true;
    },
    unanswered: (path, method) => {
      if (method !== 'GET') {
        if (path !== '/workspace' && !path.endsWith('/preview')) changed = true;
        return false;
      }
      if (!hang || hung || !changed || !path.startsWith(hang)) return false;
      hung = true;
      return true;
    },
  };
}

/** The wait for the answer of GET /shortages/{episodeId}, and of nothing else. */
function detailWait(ms: number | undefined): MockOptions['answerDelayMs'] {
  if (ms === undefined) return undefined;
  return (path, method) => (method === 'GET' && /^\/shortages\/[^/]+$/.test(path) ? ms : 0);
}
