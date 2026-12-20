// A mock of Contrast's routes, for development and the page's tests only (README.md beside this file). Each answer has
// the shape of docs/api/openapi.yaml and takes its figures from the reference outputs by key.
import type {
  AuditEvent,
  AuditType,
  Blocker,
  BoardRow,
  BoardSummary,
  Context,
  DecisionIssueNow,
  DecisionIssueState,
  DueGroup,
  EffectNow,
  EpisodeState,
  EvidencePart,
  FailureCause,
  GroupCounts,
  ImportReport,
  InboundView,
  LostPart,
  LotView,
  ManifestOrder,
  NextLotResponse,
  Operation,
  Option,
  OptionId,
  OrderEvidence,
  OrderState,
  PartEvidence,
  PartTotal,
  Pick,
  PreviewResponse,
  ProductRecord,
  ProductStepState,
  ProductSteps,
  ProposalNow,
  ProposalReason,
  Ready,
  ReceiptChange,
  ReceiptPreview,
  ReceiptView,
  Release,
  RunOut,
  ShipmentDetail,
  Shortage,
  ShortageDetail,
  Task,
  WorkspaceInfo,
  OrderList,
} from '@/api/types';
import type { LastDayCounts, LastDayLot, LastDayReadingsResponse } from '@/api/types';
import lastDayExtrasText from '../../../tests/reference/extras.json?raw';
import weatherText from '../../../data/weather/fixture.json?raw';
import locationsText from '../../../data/dataset/locations.csv?raw';
import { addDays, quantityWithUnit } from '@/api/format';
import { weatherFixture } from '@/panels/humidity/replay';
import type { WeatherStatus, WeatherStatusEnvelope } from '@/panels/humidity';
import { basketLinesOf } from './basketLines';
import { dayAheadReference } from './dayAhead';
import { calendarAnswer } from './calendar';
import { packsReply } from './packs';
import { createScoRuns, type ScoMockOptions } from './scoRuns';
import { orderFirstReply } from './orderFirst';
import { workNextLot } from './nextLot';
import {
  reference,
  type RefBlocker,
  type RefEffect,
  type RefInbound,
  type RefOrder,
  type Reference,
} from './reference';
import {
  productWriteOf,
  receiptCase,
  receiptReference,
  receiptsHeldOf,
  type ReceiptCase,
  type RefChangeOrder,
} from './receipts';
import { humidityDecisionTask, inspectionTask, packingTask, shortageDecisionTask, taskList } from './tasks';
import { asAnswered, inspectionAnswers } from './inspection';

/** A wait of the mock: milliseconds, or a promise to wait for. */
export type MockWait = number | PromiseLike<unknown>;

async function waitOut(wait: MockWait | undefined): Promise<void> {
  if (typeof wait === 'number') {
    if (wait > 0) await new Promise((done) => setTimeout(done, wait));
  } else if (wait) await wait;
}

export interface MockOptions {
  /**
   * The decision issue's state when the page first reads it. Default `awaiting_decision`. `decided` starts with "Ask
   * the dock" chosen at the shortage's opening; `failed` stays failed.
   */
  startState?: DecisionIssueState;
  /** With `startState` `failed`: the failed issue holds a choice ("Ask the dock") that the product did not take. */
  failedWithChoice?: boolean;
  /** How long the analysis stays in `raising` and then in `analysing`, in milliseconds. Default 1500. */
  analysisMs?: number;
  /** How long a decision stays in `deciding`, in milliseconds. Default 1500. */
  decisionMs?: number;
  /**
   * Whether the shortage's answer says the evidence changed since its proposal was made, asked at each read, so a test
   * can change it under an awaited decision without the reader pressing anything. Default never.
   */
  evidenceChanged?: () => boolean;
  /** POST /workspace answers `503 not_ready` this many times first. Default 0. */
  notReadyTimes?: number;
  /**
   * GET /board answers `503 not_ready` this many times first, and meanwhile GET /shortages lists none, as an
   * installation does before its first plan is published. Default 0.
   */
  boardNotReadyTimes?: number;
  /**
   * Outside the base workspace a shortage has no decision issue until POST /shortages/{episodeId}/analyse asks for one,
   * as on the public demo; the issue is then raised and analysed. Default off (every shortage has its issue).
   */
  issueOnAnalyse?: boolean;
  /**
   * POST /workspace first gets this many answers that are not the application's: the gateway's page with nothing
   * behind it.
   */
  noAnswerTimes?: number;
  /** Paths whose GET answers 500 with a message, to show a region's error. */
  failing?: string[];
  /** The clock, so tests can fix it. */
  now?: () => number;
  /**
   * How long a request waits before it is answered, by its path: milliseconds, or a promise it waits for, so that a
   * test holds what the page shows meanwhile until it has looked, however slow the machine. None by default.
   */
  delayMs?: (path: string, method: string) => MockWait;
  /**
   * How long an answer waits after the request was handled, by its path, in the same two forms: the change is made at
   * once and its answer arrives late. None by default.
   */
  answerDelayMs?: (path: string, method: string) => MockWait;
  /**
   * Whether a request's answer is lost after the request was taken: the change is made, and the page gets no answer
   * (as when a tunnel drops the connection on the way back). Asked for each request. None by default.
   */
  lostAnswer?: (path: string, method: string) => boolean;
  /** Whether a request is never answered at all (nor handled): asked for each request. None by default. */
  unanswered?: (path: string, method: string) => boolean;
  /** The short parts that have a shortage open; every short part of the reference by default. */
  shortageParts?: string[];
  /**
   * How the installation records a packing start: `workflow` (the default) answers 202 with an operation that ends
   * once the product's task is started; `table` answers 200 with the release at once.
   */
  packingRoute?: 'workflow' | 'table';
  /** How long a packing start's operation runs before it ends, in milliseconds. Default 1500. */
  packingStartMs?: number;
  /**
   * How a packing start's operation ends: `succeeded` (the default), `failed`, or `unanswered`, when it stays
   * running, as when the product never answers.
   */
  packingStartOutcome?: 'succeeded' | 'failed' | 'unanswered';
  /**
   * The switches the readiness answer's mode check reports away from their defaults, by the server's names
   * (`CONTRAST_PACKING_ROUTE`). Default none.
   */
  changedSwitches?: string[];
  /**
   * Which workspace the page is in: `base` (the default, an installation's own), `visitor` (a visitor's own workspace
   * on the public demo, which expires) or `shared` (the demo's read-only shared view).
   */
  workspace?: 'base' | 'visitor' | 'shared';
  /** After this many approvals, a new approval answers 429 quota_exceeded with the limit. Default none. */
  releaseLimit?: number;
  /**
   * How long after an approval the product creates the packing task, in milliseconds: the task is then `open` with a
   * workflow task id (on the table route, `open` at once with none). By default it stays `pending`.
   */
  handoffMs?: number;
  /**
   * How many hand-offs of a packing task fail for good before one is accepted: such a task reads `failed` when its
   * hand-off is due, and POST /releases/{releaseId}/packing/send hands it off again. Default 0.
   */
  packingFailures?: number;
  /**
   * Supply Chain Orchestrator's own figures on the suppliers' figure: `read` (the default, rounded up to a whole
   * number and read now), or the reason both could not be read.
   */
  productFigure?: 'read' | 'not_posted' | 'no_answer' | 'product_error' | 'no_deliveries';
  /** The IRIS BI dashboard's address on an installation; null (the default) when there is none to open. */
  biDashboard?: string | null;
  /**
   * The password GET /workspace gives in `dashboardSignIn` beside a linked dashboard on a local install; none (the
   * default) leaves the field out, as an installation does when it cannot read the password.
   */
  viewerPassword?: string;
  /**
   * The password GET /workspace gives in `worklistSignIn` beside a linked worklist on a local install; none (the
   * default) leaves the field out, as an installation does when it cannot read the password.
   */
  worklistPassword?: string;
  /**
   * The address of Supply Chain Orchestrator's worklist that GET /workspace gives in `links.worklist`; null (the
   * default) when it gives none, as on the demo.
   */
  worklist?: string | null;
  /**
   * The addresses of the decision issue's records in Supply Chain Orchestrator and the analysing process's name, sent
   * on each decision issue the product holds only when a test asks for them; none by default. A real instance gives
   * no address yet, and names the process once it has called Contrast.
   */
  productRecords?: { issueUrl: string; analysisUrl: string; analysisProcess: string } | null;
  /**
   * Where a visitor's decision issues are: `product` (the default, raised in Supply Chain Orchestrator) or `simulated`
   * (kept in Contrast only, each marked simulated), outside the base workspace.
   */
  visitorIssues?: 'product' | 'simulated';
  /**
   * The humidity state GET /workspace and GET /weather/status answer. Unset, GET /workspace answers `null` (the weather
   * service has not reported) and GET /weather/status the replay; set, both answer that state. `replay_api` is the
   * replay with its issue raised through the API.
   */
  humidity?:
    'replay' | 'replay_api' | 'replay_dry' | 'live_dry' | 'live_damp' | 'live_stale' | 'no_readings' | 'off';
  /**
   * How the shortage's proposal was made: `model` (the model's own), or the reason it came from the rules (default
   * `no_key`). The Rules mode GET /workspace reports follows it.
   */
  proposal?: 'model' | ProposalReason;
  /**
   * Who raised the decision issue in the product: `kpi` (its Business KPI, the default in the base workspace, as an
   * installation) or `api` (Contrast through the issue API, the only route outside the base workspace).
   */
  issueRoute?: 'kpi' | 'api';
  /**
   * The shortage as it stands after a decision was asked for again: after a receipt, the next day's review or a change
   * in the evidence (each with the earlier decision), or `resolved` by a later plan. Default none.
   */
  episodeAfter?: ReReview | 'resolved';
  /**
   * How POST /shortages/{episodeId}/retry answers a failed decision issue: `succeeds` (the default: the issue is
   * raised and analysed again, and the operation ends once it awaits a decision), `fails` (the new attempt fails
   * again, and its operation with it), `refused` (502: the product's issue could not be read, so nothing was tried)
   * or `missing` (404, as an installation older than the route answers).
   */
  retry?: 'succeeds' | 'fails' | 'refused' | 'missing';
  /**
   * A humidity decision that failed: `failed` (its analysis did not finish, no choice) or `failed_choice` (Inspect was
   * chosen and the product did not take it). "Try again" on it answers as `retry` says. Default none: it awaits a
   * decision.
   */
  humidityDecision?: 'failed' | 'failed_choice';
  /**
   * Why a decision that starts failed failed: `worklist` for a task answered in the product's worklist. Unset, each
   * failed state gives the cause its own failure names: a shortage or humidity decision that failed with no choice
   * `deadline` (the analysis did not finish in time), one that holds a choice `decision` (the choice could not be sent
   * to its task); a "Try again" that fails gives `analysis_unanswered`, or `decision` when it sent a choice again.
   */
  failureCause?: 'worklist';
  /**
   * How long after a packing task opens on the product's route its workflow task id arrives, in milliseconds: until
   * then the task is open with no id, as while the product is still making it. None by default (the id comes with it).
   */
  packingTaskIdMs?: number;
  /**
   * The role that holds a packing task in the product's worklist, given with the product's own task once it has its id
   * (`workflowTask`). Default `ContrastPacking`; null for a product answer that gives no task of its own.
   */
  packingTaskRole?: string | null;
  /**
   * What recording a receipt meets, once, at the first press of "Record receipt": `received` (another tab recorded
   * the same shipment just before), `plan-changed` (another change published a plan since the preview), `busy` (the
   * workspace lock is held by another change for the first two attempts), `quota` (a visitor's 100 changes are used),
   * `reset` (the workspace was reset elsewhere), `plan-failed` (the plan could not be made with the receipt) or `lost`
   * (the receipt is recorded and its answer never arrives). Default none: it is recorded.
   */
  receipt?: 'received' | 'plan-changed' | 'busy' | 'quota' | 'reset' | 'plan-failed' | 'lost';
  /** The release of every ready order due now is approved before the page opens, as after the guide's sixth step. */
  startReleased?: boolean;
  /**
   * How Supply Chain Orchestrator answers a read of the decision issue's own record (GET .../product-record):
   * `pending` (an issue that ended here, replaced or no longer needed, that the product has not closed yet), `stale`
   * (the product does not answer in time; the last good read, made as the page opened, is given) or `no-answer` (it
   * does not answer, and was never read). Default: it answers, and has closed what ended.
   */
  productRecord?: 'pending' | 'stale' | 'no-answer';
  /**
   * Runs of a shortage's deliveries in Supply Chain Orchestrator's Scenario Analysis (`scoRuns.ts`): how they go and end.
   * Default: the feature is off on this installation (GET .../sco-runs/latest answers state off).
   */
  scoRuns?: ScoMockOptions;
  /**
   * How each group of "In Supply Chain Orchestrator now" (GET /product-held/{group}) fails: `no_answer` (the product
   * does not answer in time), `refused` (it answers 503), `not_read` (Contrast cannot read it) or `error` (Contrast's
   * own route answers 500). Default: every group is read.
   */
  productHeld?: Partial<
    Record<'kpis' | 'issues' | 'tasks' | 'lots' | 'receipts', 'no_answer' | 'refused' | 'not_read' | 'error'>
  >;
  /**
   * Whether a receipt's lots are added to Supply Chain Orchestrator's inventory, as the warehouse's own installation
   * with the switch on does: true (each lot written), or the state every lot shows (`adding`, `removing`, `failed`).
   * Default: an installation that writes none.
   */
  receiptsInProduct?: boolean | 'adding' | 'removing' | 'failed';
  /**
   * The workspace's example ingredient for the next lot (a part id such as `PART004`): links.lotApiExample names its
   * call, and GET /board gives its next lot as an instance stores it with the plan. Default: none, as before the
   * board gave one (links.lotApiExample '' and nextLot null).
   */
  lotExample?: string;
}

/** Why a decision was asked for again, as GET /shortages/{episodeId} says it. */
export type ReReview = 'receipt' | 'next_day_review' | 'evidence_changed';

// The answers as the page reads them: a proposal and the workspace's AI mode may give the reason of a model whose price
// is not listed.
type ShortageDetailNow = Omit<ShortageDetail, 'evidence'> & {
  evidence: Omit<ShortageDetail['evidence'], 'proposal'> & { proposal: ProposalNow | null };
};
type WorkspaceInfoNow = Omit<WorkspaceInfo, 'ai'> & {
  ai: Omit<WorkspaceInfo['ai'], 'fallbackReason'> & { fallbackReason: ProposalReason | null };
};

/**
 * The end of the proposal's first reason when no shipment's receipt would make orders due now ready with none becoming
 * short: the rule then asks about a shipment past its promised date, and says why.
 */
const HOW_THE_RULES_CHOOSE = 'so it may already be at the dock, and asking costs nothing.';
/** The model the mock names on a proposal the live branch was asked for. */
const MOCK_PROVIDER = 'openai';
/** The two options' sentences as the product gives them, whichever shipment the option names. */
const ASK_DOCK_SENTENCE =
  'Ask the dock whether a shipment of the part has arrived. Asking commits to nothing; receiving it is a separate step.';
const CHASE_SENTENCE = 'Ask the supplier for a firm date for a shipment of the part.';
const MOCK_MODEL = 'gpt-4.1-mini';
/** Why a decision issue that has not failed is not tried again, by its state, in the retry route's words. */
const RETRY_REFUSED: Partial<Record<DecisionIssueState, string>> = {
  raising: 'This decision is being raised and analysed already, so it is not tried again.',
  analysing: 'This decision is being raised and analysed already, so it is not tried again.',
  awaiting_decision: "Supply Chain Orchestrator's decision task is ready, so there is nothing to try again.",
  deciding: 'This decision has been made, so there is nothing to try again.',
  decided: 'This decision has been made, so there is nothing to try again.',
};

/** The plan the mock names on a shortage a later plan resolved. */
const RESOLVING_PLAN = 'pl-1-7';

/** One change of a release preview's orders since it was made, as the approval route reports it. */
export interface PreviewChange {
  orderId: string | null;
  change: 'state_changed' | 'picks_changed' | 'no_longer_open' | 'rules_changed';
  before: string;
  after: string;
}

/**
 * The 17 supplied files in the installation's fixed order, each with its data rows (the lines of the file less the
 * header) and its checksum. A test reads the files and SHA256SUMS and holds these figures to them.
 */
export const SUPPLIED_FILES: { file: string; rows: number; sha256: string }[] = [
  {
    file: 'locations.csv',
    rows: 17,
    sha256: 'd11d1ab784af399a3680ebda2fd6a6583256a9888f6579a7f300c7bbad6e6b45',
  },
  {
    file: 'carriers.csv',
    rows: 3,
    sha256: 'd695064972435872dfd46cdd3e29888eba22b99d1dc3c247952b970f65859d34',
  },
  {
    file: 'products.csv',
    rows: 24,
    sha256: 'f94d761d56e7a3d0efee4edc5bdb36565413592c5e1f941d370077978b98de52',
  },
  {
    file: 'customers.csv',
    rows: 10,
    sha256: 'b81852662e326fd924b3231fe566041f185a6e4264d051e755691530128526f3',
  },
  {
    file: 'suppliers.csv',
    rows: 6,
    sha256: 'dcda6dc4e0ec31760853ec4651e1a1b28d5cb7ed8fd6bd1bbfe87755a12d7db9',
  },
  {
    file: 'inventoryThresholds.csv',
    rows: 24,
    sha256: '43ce0abefbb8a17e045eb98ae79722fa1f2767dc8fde9300d0399d1c90497047',
  },
  {
    file: 'productInventory.csv',
    rows: 120,
    sha256: '18791bc28acfb60d9817953a66834a31b1417be0d794702c0a09ca5274315104',
  },
  {
    file: 'salesOrders.csv',
    rows: 3620,
    sha256: 'c69f348703a51cf5eddb7a8397734d513f77bf786a12e9806473c65badaad0f1',
  },
  {
    file: 'salesOrderLines.csv',
    rows: 7161,
    sha256: '3f3366b587f2eb19a53517fe208662f3e0b62023d812f618ec6ce438ece23496',
  },
  {
    file: 'salesShipments.csv',
    rows: 4204,
    sha256: '36029ccddf1173d4a2b91f51c79fbbd0cdad23180e7912ed8c4f27e4f24dc705',
  },
  {
    file: 'salesShipmentLines.csv',
    rows: 6625,
    sha256: '77244e2237fb9b971f25c6221fa4e8ae69796a2efd84e772ec76907fd8731c53',
  },
  {
    file: 'purchaseOrders.csv',
    rows: 1510,
    sha256: '86835e24850b17af4c3d89dbeb044234d479276cff82198ef716b465b89788a3',
  },
  {
    file: 'purchaseOrderLines.csv',
    rows: 2974,
    sha256: '7a3a2ff748127ff2f2e4744740a2c31e927806a5fd913aa55aa6a8753246de08',
  },
  {
    file: 'supplyShipments.csv',
    rows: 1777,
    sha256: 'e36b47be75ba9384c4f289753d9b31daa949ffcf823e5a4809be90283b7cdf88',
  },
  {
    file: 'supplyShipmentLines.csv',
    rows: 2786,
    sha256: '74df38c647adc75e397775025e56079981e613de021ce441bb2d8fe25ae28967',
  },
  {
    file: 'demandPlan.csv',
    rows: 38,
    sha256: 'a2dba63922291d3984ebfdd737bc74f3830248ce4d3fb9bd367d3c8c4fcd95d3',
  },
  { file: 'BOM.csv', rows: 39, sha256: '840d398e22e3787031881cc6ba788cf7108c64499f54f41ca6bff1e911a77c16' },
];

/** An error answer the board's route gives in place of the board while it is set (`failBoard`). */
export interface BoardFailure {
  status: number;
  code: string;
  message: string;
  details?: Record<string, unknown>;
}

const TIME_ZONE = 'America/New_York';
const PREVIEW_SECONDS = 900;
/** The engine version the installation records (the engine package's own constant). */
const ENGINE_VERSION = '1.0.0';
const RULES_HASH = '9f2c4a7e0b1d3c5f6a8e9d0c1b2a3f4e5d6c7b8a9f0e1d2c3b4a5f6e7d8c9b0a';
const BUNDLE_HASH = '7e3a1f0c2b4d6e8f9a0b1c2d3e4f5a6b7c8d9e0f1a2b3c4d5e6f7a8b9c0d1e2f';
const ISSUE_UID = 'CONTRAST-D-A033EBA5B9020AC0DA1AA9A5';
/** The analysis's scenarios as the product stored them for a shortage, by option: their names and descriptions. */
const PRODUCT_SCENARIOS: Record<OptionId, { name: string; description: string }> = {
  ask_dock: {
    name: 'Ask the dock',
    description: ASK_DOCK_SENTENCE,
  },
  chase_supplier: {
    name: 'Chase the supplier',
    description: CHASE_SENTENCE,
  },
  hold_review: {
    name: 'Hold and review tomorrow',
    description: "Hold the blocked orders until the next day's review.",
  },
};
const ORDER: OptionId[] = ['ask_dock', 'chase_supplier', 'hold_review'];
const WEEKDAYS = ['Sun', 'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat'];
const MONTHS = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];

const BOARD_LIMIT = 100;
/** At most this many effects of one answer's shipments are computed; the rest are listed, not computed. */
export const EFFECT_LIMIT = 12;
const BOARD_MAX = 504;
const GROUPS: DueGroup[] = ['overdue', 'today', 'next_7_days', 'later'];

const day = (d: string) => Date.UTC(+d.slice(0, 4), +d.slice(5, 7) - 1, +d.slice(8, 10)) / 86_400_000;
const shortId = (id: string) => id.slice(0, 8);
const bareName = (name: string) => name.replace(/\s*\([^)]*\)\s*$/, '').toLowerCase();
function weekDate(d: string): string {
  const t = new Date(Date.UTC(+d.slice(0, 4), +d.slice(5, 7) - 1, +d.slice(8, 10)));
  return `${WEEKDAYS[t.getUTCDay()]} ${t.getUTCDate()} ${MONTHS[t.getUTCMonth()]}`;
}
/** A date in a sentence: its weekday, day and month, with its year when it falls outside the planning date's week. */
function sentenceDate(d: string, planningDate: string): string {
  const monday = (x: number) => x - ((x + 3) % 7);
  const sameWeek = monday(day(d)) === monday(day(planningDate));
  return sameWeek ? weekDate(d) : `${weekDate(d)} ${d.slice(0, 4)}`;
}
function clock(ms: number): string {
  return new Intl.DateTimeFormat('en-GB', {
    hour: '2-digit',
    minute: '2-digit',
    hourCycle: 'h23',
    timeZone: TIME_ZONE,
  }).format(new Date(ms));
}
const iso = (ms: number) => new Date(ms).toISOString().replace(/\.\d{3}Z$/, 'Z');
const json = (status: number, body: unknown, correlationId: string, headers: Record<string, string> = {}) =>
  new Response(JSON.stringify(body), {
    status,
    headers: { 'Content-Type': 'application/json', 'X-Correlation-Id': correlationId, ...headers },
  });

/** What a keyed change answered, kept for its key so a repeat replays it. */
interface Stored {
  fingerprint: string;
  status: number;
  body: unknown;
  headers: Record<string, string>;
}

/** A packing start the product has not finished yet. */
interface PackingStart {
  operationId: string;
  releaseId: string;
  startedAt: number;
}

function dueGroupOf(committed: string, planningDate: string): DueGroup {
  const d = day(committed) - day(planningDate);
  if (d < 0) return 'overdue';
  if (d === 0) return 'today';
  return d <= 7 ? 'next_7_days' : 'later';
}

const at = (t: string) => t.replace(' ', 'T');

function blockerOf(b: RefBlocker, names: Map<string, string>): Blocker {
  return {
    partId: b.part,
    partName: names.get(b.part) ?? b.part,
    needed: b.needed,
    availableAtTurn: b.availableAtTurn,
    shortfall: b.shortfall,
    cause: b.cause === 'shelfLife' ? 'shelf_life' : 'taken_by_earlier_orders',
  };
}

function stateOf(o: RefOrder): Exclude<OrderState, 'released'> {
  if (o.state === 'ready') return 'ready';
  return o.blockers.some((b) => b.cause === 'shelfLife') ? 'no_lasting_stock' : 'short';
}

interface Episode {
  episodeId: string;
  partId: string;
  partName: string;
  openedAt: number;
  issueState: DecisionIssueState;
  stateSince: number;
  chosen: { optionId: OptionId; comment: string; decidedAt: number } | null;
  decisionOperation: Operation | null;
  /** The operation of the latest "Try again" on this shortage's decision issue, while it is followed. */
  retryOperation: Operation | null;
  /** The decision issue's revision: 1, then 2 once the evidence changed under the first. */
  revision: number;
  /** Who raised the current decision issue in the product. */
  route: 'kpi' | 'api';
  /** When the product raised the current decision issue, and when its analysis finished; null until then. */
  raisedAt: number | null;
  analysedAt: number | null;
  /** Set when a receipt made the shortage ask for a decision again after a choice: the choice in force before it. */
  trigger: 'receipt' | null;
  previous: { optionId: OptionId; decidedAt: number; sentence: string } | null;
  /** When a receipt's plan found the part no longer short, and that plan's id; null until then. */
  resolvedAt: number | null;
  resolvedPlanId: string | null;
  /** Why the decision issue failed, as the failure's audit line names it; null while it has not failed. */
  failureCause: FailureCause | null;
}

/** A receipt recorded in the development data: its answer's view, the reference's case, and what it changed. */
interface MockReceipt {
  view: ReceiptView;
  found: ReceiptCase;
}

/**
 * The order in which the engine works out effects: the shipments past their committed date first, then by committed
 * date (a missing date after every date), then by shipment id. Compared by code unit, as the engine compares.
 */
function effectOrder(list: RefInbound[]): RefInbound[] {
  const cmp = (a: string, b: string) => (a < b ? -1 : a > b ? 1 : 0);
  const day = (s: RefInbound) => (s.committed ? s.committed.slice(0, 10) : null);
  return [...list].sort((a, b) => {
    const da = day(a);
    const db = day(b);
    return (
      Number(b.pastCommitted) - Number(a.pastCommitted) ||
      (da === db ? 0 : da === null ? 1 : db === null ? -1 : cmp(da, db)) ||
      cmp(a.shipment, b.shipment)
    );
  });
}

/** The mock's state: one base workspace on the Friday snapshot. */
/** The reference's orders whose state the other reading of the shelf life's last day changes, with both states. */
interface LastDayExtras {
  otherReadingChanges: { orders: { orderId: string; from: BoardRow['state']; to: BoardRow['state'] }[] };
}

export function createMockApi(options: MockOptions = {}) {
  const ref: Reference = reference();
  const now = options.now ?? (() => Date.now());
  const analysisMs = options.analysisMs ?? 1500;
  const evidenceChangedNow = () => options.evidenceChanged?.() ?? false;
  // The switches the readiness answer names and the routes the lists follow are one setting: a switch named as changed
  // moves its route, and a route away from its default is named as a changed switch. So the drawer never says packing
  // tasks are kept in Contrast while the lists show the product's numbered tasks.
  const named = new Set(options.changedSwitches ?? []);
  const visitorIssues =
    options.visitorIssues ?? (named.has('CONTRAST_VISITOR_ISSUES') ? 'simulated' : 'product');
  const issueRoute = options.issueRoute ?? (named.has('CONTRAST_ISSUE_ROUTE') ? 'api' : undefined);
  const decisionMs = options.decisionMs ?? 1500;
  const retryAnswer = options.retry ?? 'succeeds';
  const productRecordAnswer = options.productRecord;
  const scoRuns = options.scoRuns ? createScoRuns(options.scoRuns, now) : null;
  const packingTaskIdMs = options.packingTaskIdMs;
  const packingTaskRole = options.packingTaskRole === undefined ? 'ContrastPacking' : options.packingTaskRole;
  /** The product's own task for a packing task with its workflow task id, as the product confirms it. */
  const productTaskOf = (releaseId: string, taskId: string | null, state: 'open' | 'started' | 'failed') =>
    taskId && packingTaskRole && state !== 'failed'
      ? { taskId, state: state === 'started' ? 'Assigned' : 'Unassigned', role: packingTaskRole, releaseId }
      : null;
  /** Packing tasks open on the product's route whose workflow task id has still to arrive, each with the time it does. */
  const taskIds: { releaseId: string; at: number }[] = [];
  let notReady = options.notReadyTimes ?? 0;
  let boardNotReady = options.boardNotReadyTimes ?? 0;
  /** The episodes that have no decision issue yet (outside the base workspace, until an analysis is asked). */
  const noIssue = new Set<string>();
  /** How many times an analysis was asked, per episode. */
  const analyses = new Map<string, number>();
  let noAnswer = options.noAnswerTimes ?? 0;
  const failing = new Set(options.failing ?? []);
  const started = now();

  const packingRoute = options.packingRoute ?? (named.has('CONTRAST_PACKING_ROUTE') ? 'table' : 'workflow');
  const changedSwitches = [...named];
  for (const [moved, name] of [
    [packingRoute === 'table', 'CONTRAST_PACKING_ROUTE'],
    [visitorIssues === 'simulated', 'CONTRAST_VISITOR_ISSUES'],
    [issueRoute === 'api', 'CONTRAST_ISSUE_ROUTE'],
    [options.humidity === 'replay_api', 'CONTRAST_HUMIDITY_ROUTE'],
  ] as const)
    if (moved && !named.has(name)) changedSwitches.push(name);
  const packingStartMs = options.packingStartMs ?? 1500;
  const workspace = options.workspace ?? 'base';
  const episodeAfter = options.episodeAfter ?? null;
  const handoffMs = options.handoffMs;
  const weather = weatherFixture(weatherText, locationsText);
  /** The humidity decision's state and choice, kept across reads. */
  let humidityDecision = weather.awaitingDecision({
    route: options.humidity === 'replay_api' ? 'api' : 'kpi',
    readOnly: workspace !== 'base',
    ...(options.humidityDecision
      ? {
          state: 'failed' as const,
          // A failed analysis opened no decision task; a failed decision that holds a choice had one.
          workflowTaskId: options.humidityDecision === 'failed_choice' ? '83' : null,
          failureCause:
            options.failureCause ?? (options.humidityDecision === 'failed_choice' ? 'decision' : 'deadline'),
          chosen:
            options.humidityDecision === 'failed_choice'
              ? {
                  optionId: 'inspect' as const,
                  comment: null,
                  decidedAt: iso(now()),
                  choiceSource: 'panel' as const,
                }
              : null,
        }
      : {}),
  });
  /**
   * "Try again" on the humidity decision, as POST /weather/decisions/{id}/retry answers it: the same cases as the
   * shortage's retry. The issue is raised and analysed again (a choice it holds is sent again) under a fresh operation
   * that ends when the decision awaits a choice or is made, or fails with the sentence of what failed.
   */
  function retryHumidity(id: string, body: unknown, cid: string) {
    const b = (body ?? {}) as { decisionIssueId?: string; evidenceRevision?: number };
    if (id !== humidityDecision.decisionIssueId)
      return error(404, 'not_found', 'No humidity decision has this id in this workspace.', cid);
    if (b.decisionIssueId !== id)
      return error(400, 'bad_request', 'The decision named in the body is not the one in the address.', cid);
    if (b.evidenceRevision !== 1)
      return error(
        409,
        'stale_evidence',
        'The evidence changed since this decision was raised, so it is not tried again.',
        cid,
        { currentEvidenceRevision: 1 },
      );
    if (humidityDecision.state !== 'failed')
      return error(409, 'invalid_state', 'Only a decision that failed can be tried again.', cid, {
        state: humidityDecision.state,
      });
    if (retryAnswer === 'refused')
      return error(
        502,
        'product_call_failed',
        'Supply Chain Orchestrator did not answer when its issue was read, so nothing was tried again. Try again in a moment.',
        cid,
      );
    const subject = { type: 'decision_issue' as const, id };
    const failure = {
      code: 'product_call_failed' as const,
      message: "Supply Chain Orchestrator's analysis did not finish in time; try again.",
    };
    let op: Operation;
    const end = (state: ReturnType<typeof weather.awaitingDecision>['state']) => {
      const cause = humidityDecision.chosen ? 'decision' : 'analysis_unanswered';
      humidityDecision = { ...humidityDecision, state, failureCause: state === 'failed' ? cause : null };
      endRetry(op, now(), state === 'failed' ? failure : null);
    };
    if (humidityDecision.chosen) {
      humidityDecision = { ...humidityDecision, state: 'deciding' };
      op = operation('decision', subject, cid);
      setTimeout(() => end(retryAnswer === 'fails' ? 'failed' : 'decided'), decisionMs);
    } else {
      // The issue is raised again, so its decision task is the one its new analysis opens.
      humidityDecision = { ...humidityDecision, state: 'raising', workflowTaskId: null };
      op = { ...operation('analysis', subject, cid), step: 'raising' };
      ops.set(op.operationId, op);
      setTimeout(() => {
        humidityDecision = { ...humidityDecision, state: 'analysing' };
      }, analysisMs);
      setTimeout(() => {
        if (retryAnswer !== 'fails') humidityDecision = { ...humidityDecision, workflowTaskId: '84' };
        end(retryAnswer === 'fails' ? 'failed' : 'awaiting_decision');
      }, 2 * analysisMs);
    }
    return json(202, { operation: op, context: context() }, cid, {
      Location: `/contrast/api/v1/operations/${op.operationId}`,
    });
  }
  function weatherStatus(): WeatherStatus {
    const state = options.humidity ?? 'replay';
    const base = { humidityDecision: { ...humidityDecision } };
    const ended = {
      ...weather.replay().episode!,
      state: 'ended' as const,
      endedAt: weather.replay().latestReading!.observedAt,
    };
    const chosen: Record<typeof state, () => WeatherStatusEnvelope> = {
      replay: () => weather.replay(base),
      replay_api: () => weather.replay(base),
      replay_dry: () => weather.replay({ episode: null, humidityDecision: null, episodesInWindow: 0 }),
      live_damp: () => weather.live(base),
      live_dry: () => weather.live({ episode: ended, humidityDecision: null }),
      live_stale: () => weather.live({ ...base, freshness: 'stale' }),
      no_readings: () => weather.noReadings('live'),
      off: () => weather.noReadings('off'),
    };
    // The workspace's own context goes on the answer of GET /weather/status; GET /workspace carries the status
    // without one.
    const { context: _context, ...status } = chosen[state]();
    return status;
  }
  const packingStartOutcome = options.packingStartOutcome ?? 'succeeded';

  const names = new Map(ref.parts.map((p) => [p.part, p.name]));
  const released = new Map<string, string>();
  const releases: Release[] = [];
  const picks = createMockPicks();
  const previews = new Map<string, { orderIds: string[]; expiresAt: number; used: boolean }>();
  let revision = 0;
  let operations = 0;
  /** The workspace's generation: a reset starts the next one, and every id carries it. */
  let generation = 1;
  let planRevision = 1;
  /** Every operation the mock made, by id, so the operation route can answer it. */
  const ops = new Map<string, Operation>();
  const packingStarts: PackingStart[] = [];
  /** Packing tasks the product has still to create, each with the time it does. */
  const handoffs: { releaseId: string; at: number }[] = [];
  let packingFailuresLeft = options.packingFailures ?? 0;
  const audit: AuditEvent[] = [];
  let audits = 0;
  const stored = new Map<string, Stored>();
  let productionStopped = false;
  let expired = false;
  let staleChanges: PreviewChange[] | null = null;

  let boardFailure: BoardFailure | null = null;
  /** When the current plan was calculated: at the start, and again at each approved release. */
  let planAt = started;
  const openShortages = new Set(options.shortageParts ?? ref.shortParts.map((p) => p.part));

  const newEpisodes = (since: number): Episode[] =>
    ref.shortParts
      .filter((p) => openShortages.has(p.part))
      .map((p) => ({
        episodeId: `se-${generation}-${p.part}-1`,
        partId: p.part,
        partName: p.name,
        openedAt: since,
        // A shortage a later plan resolved has no decision left to ask for: its issue was closed as not needed.
        issueState: episodeAfter === 'resolved' ? 'cancelled' : (options.startState ?? 'awaiting_decision'),
        stateSince: since,
        chosen:
          options.startState === 'decided' || (options.startState === 'failed' && options.failedWithChoice)
            ? { optionId: 'ask_dock', comment: '', decidedAt: since }
            : null,
        decisionOperation: null,
        retryOperation: null,
        revision: 1,
        route: issueRoute ?? (workspace === 'base' ? 'kpi' : 'api'),
        raisedAt: (options.startState ?? 'awaiting_decision') === 'raising' ? null : since,
        analysedAt: ['raising', 'analysing', 'failed'].includes(options.startState ?? 'awaiting_decision')
          ? null
          : since,
        trigger: null,
        previous: null,
        resolvedAt: null,
        resolvedPlanId: null,
        failureCause:
          options.startState === 'failed'
            ? (options.failureCause ?? (options.failedWithChoice ? 'decision' : 'deadline'))
            : null,
      }));
  let episodes: Episode[] = newEpisodes(started);
  /** Outside the base workspace, with issues on analysis, every new episode waits for its analysis to be asked. */
  const awaitAnalysis = () => {
    noIssue.clear();
    if (options.issueOnAnalyse && workspace !== 'base') for (const e of episodes) noIssue.add(e.episodeId);
  };
  awaitAnalysis();

  /** The receipts recorded in this generation, in the order they were recorded. */
  const receipts: MockReceipt[] = [];
  /** What the next press of "Record receipt" meets, once; see MockOptions.receipt. */
  let receiptSwitch = options.receipt ?? null;
  let busyLeft = options.receipt === 'busy' ? 2 : 0;
  /** Set by a record whose answer is to be lost: the request then gets no answer at all. */
  let dropAnswer = false;

  /**
   * The orders as a recorded receipt leaves them, from the reference's case for it: the orders it makes ready take
   * their units of the receipt's lot (where every order it makes ready takes that lot) and lose their blockers; the
   * orders it moves to "stock expires too soon" keep their blockers of its parts as a shelf-life cause.
   */
  function applyReceipt(list: RefOrder[], view: ReceiptView, found: ReceiptCase): RefOrder[] {
    const c = found.scenario.change;
    const gained = new Set(c.gained.map((o) => o.orderId));
    const moved = new Map(c.other.map((o) => [o.orderId, o.to]));
    const lots = new Map(view.lines.map((l) => [l.partId, l]));
    const allTakeIt = found.scenario.lines.every((l) => l.gainedUsingLot === c.ordersGained);
    return list.map((o) => {
      if (gained.has(o.id)) {
        const picks = allTakeIt
          ? o.blockers
              .filter((b) => lots.has(b.part))
              .map((b) => ({
                part: b.part,
                lot: lots.get(b.part)!.lotId,
                qty: b.needed,
                expiry: `${lots.get(b.part)!.expiryDate} 00:00:00`,
                hypothetical: false,
              }))
          : [];
        return { ...o, state: 'ready', blockers: [], primaryBlocker: null, picks: [...o.picks, ...picks] };
      }
      if (moved.get(o.id) === 'no_lasting_stock')
        return {
          ...o,
          blockers: o.blockers.map((b) => (lots.has(b.part) ? { ...b, cause: 'shelfLife' as const } : b)),
        };
      return o;
    });
  }

  let applied: { key: string; list: RefOrder[] } | null = null;
  /** The orders of the current plan: the reference's Friday orders with every receipt recorded since applied. */
  function currentOrders(): RefOrder[] {
    const key = `${generation}:${receipts.length}`;
    if (applied?.key === key) return applied.list;
    let list = ref.orders;
    for (const r of receipts) list = applyReceipt(list, r.view, r.found);
    applied = { key, list };
    return list;
  }

  /** Moves each decision issue on by the clock, as the product's analysis and hand-off would. */
  function tick() {
    const t = now();
    for (const e of episodes) {
      if (noIssue.has(e.episodeId)) continue;
      if (
        e.issueState === 'raising' &&
        e.retryOperation &&
        retryAnswer === 'fails' &&
        t - e.stateSince >= analysisMs
      ) {
        e.issueState = 'failed';
        e.failureCause = 'analysis_unanswered';
        e.stateSince = e.stateSince + analysisMs;
        revision += 1;
        e.retryOperation = endRetry(e.retryOperation, t, {
          code: 'product_call_failed',
          message: "Supply Chain Orchestrator's analysis did not finish in time; try again.",
        });
      }
      if (e.issueState === 'raising' && t - e.stateSince >= analysisMs) {
        e.issueState = 'analysing';
        e.stateSince = e.stateSince + analysisMs;
        e.raisedAt = e.stateSince;
      }
      if (e.issueState === 'analysing' && t - e.stateSince >= analysisMs) {
        e.issueState = 'awaiting_decision';
        e.stateSince = e.stateSince + analysisMs;
        e.analysedAt = e.stateSince;
        if (e.retryOperation) e.retryOperation = endRetry(e.retryOperation, t, null);
      }
      if (e.issueState === 'deciding' && t - e.stateSince >= decisionMs) {
        e.issueState = 'decided';
        e.stateSince = e.stateSince + decisionMs;
        revision += 1;
        if (e.retryOperation) e.retryOperation = endRetry(e.retryOperation, t, null);
        if (e.decisionOperation) {
          e.decisionOperation = { ...e.decisionOperation, state: 'succeeded', step: null, updatedAt: iso(t) };
          ops.set(e.decisionOperation.operationId, e.decisionOperation);
        }
      }
    }
    for (const h of [...handoffs]) {
      if (t < h.at) continue;
      handoffs.splice(handoffs.indexOf(h), 1);
      const r = releases.find((x) => x.releaseId === h.releaseId);
      if (!r || r.state !== 'released' || r.packingTask.state !== 'pending') continue;
      if (packingFailuresLeft > 0) {
        packingFailuresLeft -= 1;
        r.packingTask = { ...r.packingTask, state: 'failed' };
        revision += 1;
        continue;
      }
      const later = packingRoute !== 'table' && packingTaskIdMs !== undefined;
      const workflowTaskId = packingRoute === 'table' || later ? null : workflowIdOf(r);
      r.packingTask = {
        ...r.packingTask,
        state: 'open',
        workflowTaskId,
        workflowTask: productTaskOf(r.releaseId, workflowTaskId, 'open'),
      };
      if (later) taskIds.push({ releaseId: r.releaseId, at: h.at + packingTaskIdMs });
      revision += 1;
    }
    for (const w of [...taskIds]) {
      if (t < w.at) continue;
      taskIds.splice(taskIds.indexOf(w), 1);
      const r = releases.find((x) => x.releaseId === w.releaseId);
      if (!r || r.state !== 'released' || r.packingTask.state !== 'open' || r.packingTask.workflowTaskId)
        continue;
      r.packingTask = {
        ...r.packingTask,
        workflowTaskId: workflowIdOf(r),
        workflowTask: productTaskOf(r.releaseId, workflowIdOf(r), 'open'),
      };
      revision += 1;
    }
    for (const s of [...packingStarts]) {
      if (packingStartOutcome === 'unanswered' || t - s.startedAt < packingStartMs) continue;
      packingStarts.splice(packingStarts.indexOf(s), 1);
      const op = ops.get(s.operationId)!;
      const r = releases.find((x) => x.releaseId === s.releaseId)!;
      if (packingStartOutcome === 'failed' || r.state !== 'released') {
        ops.set(op.operationId, {
          ...op,
          state: 'failed',
          step: null,
          updatedAt: iso(t),
          error: {
            code: 'product_call_failed',
            message: 'The product did not mark the packing task started.',
          },
        });
        continue;
      }
      // Packing marked started once: a second hand-off that ends afterwards stamps nothing again.
      if (r.packingTask.state !== 'started')
        markStarted(r, s.startedAt + packingStartMs, 'workflow', op.correlationId);
      ops.set(op.operationId, {
        ...op,
        state: 'succeeded',
        step: null,
        updatedAt: iso(t),
      });
    }
  }

  function context(): Context {
    return {
      workspaceId: workspace === 'visitor' ? 'v-0123456789abcdef-friday' : 'base',
      kind: workspace === 'visitor' ? 'visitor' : 'base',
      scenario: 'friday',
      state: 'active',
      generation,
      revision,
      planId: `pl-${generation}-${planRevision}`,
      planRevision,
      planningDate: ref.planningDate,
      rulesHash: RULES_HASH,
      snapshotId: 'crunchco-2026-12-11',
      readOnly: workspace === 'shared',
      expiresAt: workspace === 'visitor' ? iso(now() + 86_400_000) : null,
    } as Context;
  }

  const episodeOfPart = (partId: string) => episodes.find((e) => e.partId === partId) ?? null;
  const outstanding = (e: Episode | null) =>
    !!e && (e.issueState === 'decided' || e.issueState === 'deciding');

  function row(o: RefOrder): BoardRow {
    const group = dueGroupOf(o.committed, ref.planningDate);
    const releaseId = released.get(o.id) ?? null;
    const state: OrderState = releaseId ? 'released' : stateOf(o);
    const primary = o.blockers.find((b) => b.part === o.primaryBlocker) ?? null;
    const packing = releaseId ? releases.find((x) => x.releaseId === releaseId)!.packingTask.state : null;
    let nextAction: BoardRow['nextAction'];
    if (state === 'released')
      nextAction =
        packing === 'started' ? 'packing_started' : packing === 'open' ? 'packing_open' : 'packing_pending';
    else if (state === 'ready')
      nextAction = group === 'overdue' || group === 'today' ? 'release_today' : 'ready_not_due';
    else if (state === 'no_lasting_stock') nextAction = 'wait_for_lasting_stock';
    else
      nextAction = outstanding(episodeOfPart(o.primaryBlocker ?? ''))
        ? 'action_outstanding'
        : 'decide_shortage';
    return {
      position: o.position,
      orderId: o.id,
      customerId: o.customerId,
      customerName: o.customerName,
      remainingBaskets: o.remainingBaskets,
      placedDate: o.placed,
      committedShipDate: o.committed,
      dueGroup: group,
      state,
      primaryBlocker: state === 'released' || !primary ? null : blockerNow(primary),
      blockerCount: state === 'released' ? 0 : o.blockers.length,
      nextAction,
      releaseId,
      packingState: packing,
      expiryBoundary: o.expiryBoundary,
    };
  }

  const rows = () =>
    currentOrders()
      .map(row)
      .sort((a, b) => a.position - b.position);

  function counts(list: BoardRow[]) {
    const c = {
      ready: { orders: 0, baskets: 0 },
      short: { orders: 0, baskets: 0 },
      no_lasting_stock: { orders: 0, baskets: 0 },
      released: { orders: 0, baskets: 0 },
    };
    for (const r of list) {
      c[r.state].orders += 1;
      c[r.state].baskets += r.remainingBaskets;
    }
    return c;
  }

  function summary(all: BoardRow[]): BoardSummary {
    const total = (l: BoardRow[]) => l.reduce((n, r) => n + r.remainingBaskets, 0);
    const groups = GROUPS;
    const dueNow = all.filter((r) => r.dueGroup === 'overdue' || r.dueGroup === 'today');
    const todays = dueNow.filter((r) => r.state === 'ready');
    return {
      openOrders: all.length,
      openBaskets: total(all),
      byState: counts(all),
      dueGroups: groups.map((g) => {
        const l = all.filter((r) => r.dueGroup === g);
        return { ...counts(l), group: g, orders: l.length, baskets: total(l) };
      }),
      dueNow: { ...counts(dueNow), orders: dueNow.length, baskets: total(dueNow) },
      todaysRelease: { orders: todays.length, baskets: total(todays) },
      partsShort: episodes.filter((e) => e.resolvedAt === null).map((e) => e.partId),
    };
  }

  function inTab(r: BoardRow, tab: string): boolean {
    if (tab === 'released') return r.state === 'released';
    if (r.state === 'released') return false;
    if (tab === 'next_7_days') return r.dueGroup === 'next_7_days';
    if (tab === 'later') return r.dueGroup === 'later';
    return r.dueGroup === 'overdue' || r.dueGroup === 'today';
  }

  /**
   * The stored run-out of each short part while the Friday plan stands. After a release the plan is calculated again
   * and the reference holds no run-out for it, so the field is null, as the server answers while nothing is stored.
   */
  function runOut(): RunOut[] | null {
    if (releases.some((x) => x.state === 'released') || receipts.length > 0) return null;
    const r = ref.caneRunOut;
    if (!ref.shortParts.some((p) => p.part === r.partId)) return [];
    return [
      {
        partId: r.partId,
        partName: names.get(r.partId) ?? r.partId,
        position: r.runOutPosition,
        usableUnits: r.usableUnits,
      },
    ];
  }

  /**
   * The strip's four figures as GET /board sends them, from the reference's Friday strip. The two computed from the
   * plan carry its id and the time it was calculated; the reference computes no humidity, so that figure has no value.
   */
  function figures() {
    const strip = ref.strip;
    const humidity = options.humidity ? weatherStatus() : null;
    const spell = humidity?.episode ?? null;
    const humidityRead = (humidity?.readings?.length ?? 0) > 0;
    const humiditySource = humidity?.source === 'fixture' ? 'fixture replay' : 'live readings';
    const planId = context().planId;
    const at = iso(planAt);
    const tenths = (n: number, d: number) => Math.floor((2000 * n + d) / (2 * d));
    const blank = {
      numerator: null,
      denominator: null,
      tenths: null,
      value: null,
      secondary: null,
      bySupplier: null,
      product: null,
      lots: null,
      lotsExpireBy: null,
    };
    const s = strip.supplier_on_time;
    // Supply Chain Orchestrator's own figure rounds a percentage up to a whole number.
    const product = (numerator: number, denominator: number) => {
      const how = options.productFigure ?? 'read';
      return how === 'read'
        ? { value: Math.ceil((100 * numerator) / denominator), readAt: iso(now()), reason: null }
        : { value: null, readAt: null, reason: how };
    };
    // The list of late deliveries by supplier: late is delivered less on time, ranked by the share late against
    // the promised date as an exact fraction, most often late first, ties by supplier id; then all suppliers.
    const pct = (n: number, d: number) => ({ numerator: n, denominator: d, tenths: tenths(n, d) });
    // The shipments still on the way, as the engine counts them: the reference's undelivered shipments less those
    // received in this generation; each carries its flag of being past its promised date on the planning date.
    const received = new Set(receipts.map((r) => r.view.shipmentId));
    const onTheWay = ref.inbound.filter((x) => !received.has(x.shipment));
    const lateRow = (r: (typeof ref.suppliers)[number], rank: number | null) => {
      const mine = onTheWay.filter((x) => rank === null || x.supplierId === r.supplierId);
      return {
        rank,
        supplierId: rank === null ? null : r.supplierId,
        supplierName: r.supplier,
        delivered: r.delivered,
        lateCommitted: pct(r.delivered - r.onTimeVsCommitted, r.delivered),
        lateRequested: pct(r.delivered - r.onTimeVsRequested, r.delivered),
        inTransit: mine.length,
        overdueShipments: mine.filter((x) => x.pastCommitted).length,
      };
    };
    const late = (r: (typeof ref.suppliers)[number]) => r.delivered - r.onTimeVsCommitted;
    const all = ref.suppliers.find((r) => r.supplierId === 'ALL')!;
    const bySupplier = {
      ranking: 'late_committed_share',
      dateRange: ref.supplierDates,
      rule: 'same_day_on_time',
      rows: ref.suppliers
        .filter((r) => r.supplierId !== 'ALL' && r.delivered > 0)
        .sort(
          (a, b) => late(b) * a.delivered - late(a) * b.delivered || (a.supplierId < b.supplierId ? -1 : 1),
        )
        .map((r, i) => lateRow(r, i + 1)),
      all: lateRow(all, null),
      allLateInTen: Math.floor((20 * late(all) + all.delivered) / (2 * all.delivered)),
      inTransit: onTheWay.length,
    };
    const onHand = ref.parts.reduce((sum, p) => sum + p.onHand, 0);
    return [
      {
        ...blank,
        id: 'supplier_on_time',
        label: 'Suppliers on time',
        numerator: s.numerator,
        denominator: s.denominator,
        tenths: tenths(s.numerator, s.denominator),
        unit: 'percent',
        formulaId: s.formulaId,
        formula: 'Delivered shipments delivered on or before the requested date over delivered shipments',
        calculatedAt: at,
        planId: null,
        source: 'ours',
        secondary: {
          label: 'Supplier on time (promised date)',
          numerator: s.secondNumerator,
          denominator: s.denominator,
          tenths: tenths(s.secondNumerator, s.denominator),
          product: product(s.secondNumerator, s.denominator),
        },
        bySupplier,
        product: product(s.numerator, s.denominator),
      },
      {
        ...blank,
        id: 'stock_inside_window',
        label: 'Stock too close to expiry to ship',
        value: strip.stock_inside_window.value,
        // The same units over every unit in stock, the units of every ingredient's lots.
        numerator: strip.stock_inside_window.value,
        denominator: onHand,
        tenths: tenths(strip.stock_inside_window.value, onHand),
        lots: strip.stock_inside_window.lots,
        lotsExpireBy: strip.stock_inside_window.to,
        unit: 'units',
        formulaId: strip.stock_inside_window.formulaId,
        formula: `Units expiring from the planning date to the day before the planning date plus ${ref.shelfLifeDays} days`,
        calculatedAt: at,
        planId,
        source: 'ours',
      },
      {
        ...blank,
        id: 'orders_past_committed',
        label: 'Orders past their ship date',
        value: strip.orders_past_committed.value,
        unit: 'orders',
        formulaId: strip.orders_past_committed.formulaId,
        formula: 'Open orders committed before the planning date',
        calculatedAt: at,
        planId,
        source: 'ours',
      },
      {
        ...blank,
        id: 'humidity',
        label: 'Humidity',
        // The hours of the newest damp spell the weather status carries, so the figure agrees with the header's chip:
        // 0 when there are readings but no spell, and null only when there are no readings at all.
        value: spell ? spell.hours : humidityRead ? 0 : null,
        unit: 'hours',
        formulaId: 'humidity_v1',
        formula: spell
          ? `Hours of the newest exposure episode (${humiditySource}, ${spell.exposureEpisodeId})`
          : humidityRead
            ? `Hours of the newest exposure episode (${humiditySource}, none in the window)`
            : 'no readings',
        calculatedAt: at,
        planId: null,
        source: 'ours',
      },
    ];
  }

  function board(url: URL, cid: string): Response {
    if (boardFailure)
      return error(boardFailure.status, boardFailure.code, boardFailure.message, cid, boardFailure.details);
    const all = rows();
    const q = url.searchParams;
    const tab = q.get('tab') ?? 'due_now';
    const limit = Math.min(BOARD_MAX, Math.max(1, Number(q.get('limit') ?? BOARD_LIMIT) || BOARD_LIMIT));
    const around = q.get('around');
    const state = q.get('state');
    const blockedBy = q.get('blockedBy');
    if (around && q.get('cursor'))
      return error(400, 'bad_request', 'Ask for a page around an order or by cursor, not both.', cid, {
        field: 'around',
      });
    const items = all.filter(
      (r) =>
        inTab(r, tab) &&
        (!state || r.state === state) &&
        (!blockedBy ||
          currentOrders()
            .find((o) => o.id === r.orderId)!
            .blockers.some((b) => b.part === blockedBy)),
    );
    let offset = Number(q.get('cursor') ?? 0) || 0;
    if (around) {
      const i = items.findIndex((r) => r.orderId === around);
      if (i < 0)
        return error(400, 'bad_request', 'That order is not on this tab of the board.', cid, {
          field: 'around',
        });
      offset = Math.max(0, i - 2);
    }
    const page = items.slice(offset, offset + limit);
    const answer = {
      context: context(),
      summary: summary(all),
      tabs: {
        due_now: all.filter((r) => inTab(r, 'due_now')).length,
        next_7_days: all.filter((r) => inTab(r, 'next_7_days')).length,
        later: all.filter((r) => inTab(r, 'later')).length,
        released: all.filter((r) => inTab(r, 'released')).length,
      },
      items: page,
      page: {
        limit,
        nextCursor: offset + limit < items.length ? String(offset + limit) : null,
        total: items.length,
      },
      figures: figures(),
      runOut: runOut(),
      nextLot: boardNextLot(options.lotExample ? nextLot(options.lotExample, 1, null) : null),
    };
    return json(200, answer, cid);
  }

  /**
   * What an effect's lost orders become short of, as the engine lists it: one entry per part blocking at least one lost
   * order, with those orders and their baskets (an order blocked by two parts counts under each), most orders first,
   * then by part id; each with the part's name.
   */
  function lostByPart(e: RefEffect): LostPart[] {
    const byPart = new Map<string, { orders: number; baskets: number }>();
    for (const o of e.lost)
      for (const partId of o.blockingParts) {
        const n = byPart.get(partId) ?? { orders: 0, baskets: 0 };
        byPart.set(partId, { orders: n.orders + 1, baskets: n.baskets + o.remainingBaskets });
      }
    return [...byPart]
      .map(([partId, n]) => ({ partId, partName: names.get(partId) ?? null, ...n }))
      .sort((a, b) => b.orders - a.orders || a.partId.localeCompare(b.partId));
  }

  /**
   * The undelivered shipments with a line of any of the parts, past their committed date first, then by ETA. With
   * `pastEtaTier` (the order's and the part's evidence) those past only their ETA come next, before the rest by ETA.
   */
  function inbound(partIds: string[] | string, pastEtaTier = false): InboundView[] {
    const parts = new Set(typeof partIds === 'string' ? [partIds] : partIds);
    const received = new Set(receipts.map((r) => r.view.shipmentId));
    const list = ref.inbound.filter(
      (s) => !received.has(s.shipment) && s.lines.some((l) => parts.has(l.part)),
    );
    list.sort(
      (a, b) =>
        Number(b.pastCommitted) - Number(a.pastCommitted) ||
        (pastEtaTier ? Number(b.pastEta) - Number(a.pastEta) : 0) ||
        a.eta.localeCompare(b.eta) ||
        a.shipment.localeCompare(b.shipment),
    );
    const tenths = (n: number, d: number) => (d === 0 ? null : Math.round((n * 1000) / d));
    const computedIds = new Set(
      effectOrder(list)
        .slice(0, EFFECT_LIMIT)
        .map((s) => s.shipment),
    );
    return list.map((s) => {
      const e = effectNow(s.shipment);
      const on = computedIds.has(s.shipment) && !!e;
      const sup = ref.suppliers.find((x) => x.supplierId === s.supplierId);
      return {
        shipmentId: s.shipment,
        supplierId: s.supplierId,
        supplierName: s.supplier,
        status: 'Shipped',
        shipDate: s.shipDate,
        eta: s.eta,
        requested: s.requested,
        committed: s.committed,
        lines: s.lines.map((l) => ({ partId: l.part, quantity: l.qty, purchaseOrderId: l.purchaseOrder })),
        pastCommitted: s.pastCommitted,
        pastEta: s.pastEta,
        overdue: s.pastCommitted,
        label: 'expected_not_stock',
        whatItFrees: {
          computed: on,
          ordersGained: on ? e!.ordersGained : null,
          basketsGained: on ? e!.basketsGained : null,
          ordersLost: on ? e!.ordersLost : null,
          basketsLost: on ? e!.basketsLost : null,
          netOrders: on ? e!.netOrders : null,
          netBaskets: on ? e!.netBaskets : null,
          gainedDueNow:
            on && e!.gainedByDueGroup ? e!.gainedByDueGroup.overdue + e!.gainedByDueGroup.today : null,
          basis: 'verified_receipt_with_expiry',
          lostByPart: on ? lostByPart(e!) : null,
        },
        supplierRecord: {
          supplierId: s.supplierId,
          supplierName: s.supplier,
          delivered: sup?.delivered ?? 0,
          onTimeRequested: {
            numerator: sup?.onTimeVsRequested ?? 0,
            denominator: sup?.delivered ?? 0,
            tenths: tenths(sup?.onTimeVsRequested ?? 0, sup?.delivered ?? 0),
          },
          onTimeCommitted: {
            numerator: sup?.onTimeVsCommitted ?? 0,
            denominator: sup?.delivered ?? 0,
            tenths: tenths(sup?.onTimeVsCommitted ?? 0, sup?.delivered ?? 0),
          },
          dateRange: ref.supplierDates,
          rule: 'same_day_on_time',
        },
        factId: `shipment:${s.shipment}`,
      };
    });
  }

  const shortagesOf = (partIds: string[]) =>
    episodes
      .filter((e) => partIds.includes(e.partId))
      .map((e) => ({
        episodeId: e.episodeId,
        partId: e.partId,
        state: (e.issueState === 'decided' ? 'action_outstanding' : 'decision_required') as EpisodeState,
      }));

  /**
   * GET /orders/{orderId}/evidence. Lakeview Supermarket's order has its lines and every part with its lots at its
   * turn, as the reference lists them. Every other order has what the reference holds for it: its blockers as its short
   * parts, or its picks as its picked parts; the reference lists no basket lines and no lots at the turn for those
   * orders, so those lists are empty, and a picked part's units available at its turn are given as the units it picked.
   */
  const eligibleUnits = new Map(ref.parts.map((p) => [p.part, p.eligibleUnitsV1]));
  /** The units the released orders hold, by lot and by part, from their picks; worked out again after each change. */
  let held: { key: string; byLot: Map<string, number>; byPart: Map<string, number> } | null = null;
  function reservations() {
    const key = `${generation}:${revision}:${released.size}:${receipts.length}`;
    if (held?.key === key) return held;
    const byLot = new Map<string, number>();
    const byPart = new Map<string, number>();
    for (const o of currentOrders()) {
      if (!released.has(o.id)) continue;
      for (const k of o.picks) {
        byLot.set(k.lot, (byLot.get(k.lot) ?? 0) + k.qty);
        byPart.set(k.part, (byPart.get(k.part) ?? 0) + k.qty);
      }
    }
    held = { key, byLot, byPart };
    return held;
  }

  /**
   * A blocker as it stands now: once released orders hold every usable unit of its part, an order short of it has no
   * free stock left, rather than stock taken by orders before it in the queue.
   */
  function blockerNow(b: RefBlocker): Blocker {
    const blocker = blockerOf(b, names);
    // Nothing released holds anything: the Friday plan's cause stands, without working the reservations out.
    if (blocker.cause !== 'taken_by_earlier_orders' || released.size === 0) return blocker;
    const units = reservations().byPart.get(blocker.partId) ?? 0;
    const eligible = eligibleUnits.get(blocker.partId) ?? Infinity;
    return units > 0 && units >= eligible ? { ...blocker, cause: 'no_free_stock' } : blocker;
  }

  function orderEvidence(orderId: string): OrderEvidence | null {
    const o = currentOrders().find((x) => x.id === orderId);
    if (!o) return null;
    const r = row(o);
    const demo = orderId === ref.demonstrationOrderId ? ref.demonstration : null;
    const holding = reservations();
    const blockers = r.state === 'released' ? [] : o.blockers.map(blockerNow);
    blockers.sort((a, b) => Number(b.partId === o.primaryBlocker) - Number(a.partId === o.primaryBlocker));
    const blocked = new Map(blockers.map((b) => [b.partId, b]));
    let parts: EvidencePart[];
    if (demo)
      parts = demo.parts.map((p): EvidencePart => ({
        partId: p.part,
        partName: names.get(p.part) ?? p.part,
        needed: p.needed,
        availableAtTurn: p.availableAtTurn,
        result: blocked.has(p.part) ? 'short' : 'not_attempted',
        blocker: blocked.get(p.part) ?? null,
        lots: p.lots.map((l): LotView => {
          // What released orders hold of a lot is no longer free; a lot they hold whole reads as fully reserved.
          const reserved = Math.min(l.freeAtStart, holding.byLot.get(l.lotId) ?? 0);
          const free = l.freeAtStart - reserved;
          return {
            lotId: l.lotId,
            partId: p.part,
            expiry: l.expiry === null ? null : at(l.expiry),
            quantity: l.quantity,
            freeQuantity: free,
            lotKind: 'supplied',
            simulated: false,
            status: reserved > 0 && free === 0 ? 'fully_reserved' : (l.status as LotView['status']),
            pickedQuantity: null,
          };
        }),
        factId: `part:${p.part}`,
      }));
    else if (blockers.length)
      parts = blockers.map((b): EvidencePart => ({
        partId: b.partId,
        partName: b.partName,
        needed: b.needed,
        availableAtTurn: b.availableAtTurn,
        result: 'short',
        blocker: b,
        lots: [],
        factId: `part:${b.partId}`,
      }));
    else {
      const units = new Map<string, number>();
      for (const k of o.picks) units.set(k.part, (units.get(k.part) ?? 0) + k.qty);
      parts = [...units].map(([partId, n]): EvidencePart => ({
        partId,
        partName: names.get(partId) ?? partId,
        needed: n,
        availableAtTurn: n,
        result: 'picked',
        blocker: null,
        lots: [],
        factId: `part:${partId}`,
      }));
    }
    parts.sort((a, b) => a.partId.localeCompare(b.partId));
    const picks: Pick[] =
      r.state === 'ready' || r.state === 'released'
        ? o.picks.map((k): Pick => ({
            partId: k.part,
            lotId: k.lot,
            quantity: k.qty,
            expiry: at(k.expiry),
            lotKind: 'supplied',
          }))
        : [];
    const blockerParts = blockers.map((b) => b.partId);
    return {
      context: context(),
      order: {
        ...r,
        status: o.status,
        requestedShipDate: o.requested,
        shipDateForPlanning: o.proposedShipDate,
        boundary: o.expiryBoundary,
        value: demo ? demo.value : null,
        factId: `order:${o.id}`,
      },
      lines: (demo?.lines ?? []).map((l) => ({
        lineId: `${o.id}-${l.lineNumber}`,
        lineNumber: l.lineNumber,
        basketId: l.product,
        basketName: l.productName,
        ordered: l.ordered,
        shipped: l.shipped,
        remaining: l.remaining,
        factId: `line:${o.id}-${l.lineNumber}`,
      })),
      parts,
      picks,
      blockers,
      inbound: blockerParts.length ? inbound(blockerParts, true) : [],
      shortages: shortagesOf(blockerParts),
      rulesInForce: {
        priorityRule: 'committed_placed_id',
        shelfLifeDays: ref.shelfLifeDays,
        overdueBasis: 'past_committed',
        planningDate: ref.planningDate,
        shelfLifeLastDay: 'too_soon',
        factIds: [
          'rule:priorityRule',
          'rule:shelfLifeDays',
          'rule:overdueBasis',
          'rule:planningDate',
          'rule:shelfLifeLastDay',
        ],
      },
      allOrNothing: true,
    };
  }

  /**
   * GET /parts/{partId}, for a part whose every lot the reference lists. The six parts it lists no lots for answer 404
   * with a message that says so, rather than figures the reference does not hold.
   */
  function partEvidence(partId: string): PartEvidence | null {
    const p = ref.parts.find((x) => x.part === partId);
    const lots = ref.partLots.get(partId);
    if (!p || !lots) return null;
    const sum = (status: string) =>
      lots.filter((l) => l.status === status).reduce((n, l) => n + l.quantity, 0);
    const blockedBy = (cause: RefBlocker['cause']): GroupCounts => {
      const c: GroupCounts = { overdue: 0, today: 0, next_7_days: 0, later: 0, total: 0 };
      for (const r of rows()) {
        if (r.state === 'released') continue;
        const o = currentOrders().find((x) => x.id === r.orderId)!;
        if (!o.blockers.some((b) => b.part === partId && b.cause === cause)) continue;
        c[r.dueGroup] += 1;
        c.total += 1;
      }
      return c;
    };
    const e = episodeOfPart(partId);
    return {
      context: context(),
      part: { partId, name: p.name },
      stock: {
        onHand: p.onHand,
        expired: sum('expired'),
        insideWindow: sum('shelf_life_too_short'),
        eligible: p.eligibleUnitsV1,
        lots: lots.length,
      },
      lots: lots.map((l) => ({ ...l, status: l.status as LotView['status'] })),
      demand: { allOpen: p.demandAllOpen, committedOnOrBeforePlanningDate: p.demandCommittedOnOrBeforeP },
      blockedOrders: { shortageCause: blockedBy('takenByEarlierOrders'), shelfLife: blockedBy('shelfLife') },
      inbound: inbound(partId, true),
      episode: e
        ? {
            episodeId: e.episodeId,
            state: e.issueState === 'decided' ? 'action_outstanding' : 'decision_required',
          }
        : null,
    };
  }

  /**
   * GET /lots/next. With nothing released, a request the reference has worked (by ingredient, quantity and the ship
   * date it plans for) is answered with the reference's own answer. Any other request, and every request once orders
   * are released, is worked out from the ingredient's lots as the lot function does it: a lot is expired, too close to
   * expiry, empty or fully reserved, in that order, or else it may still ship; the first to expire are taken first.
   * Null for an ingredient whose lots the development data does not list.
   */
  function nextLot(partId: string, quantity: number, shipDate: string | null): NextLotResponse | null {
    const lots = ref.partLots.get(partId);
    if (!lots) return null;
    const planning = ref.planningDate;
    const forPlanning = shipDate !== null && shipDate > planning ? shipDate : planning;
    const head = {
      context: context(),
      partId,
      partName: names.get(partId) ?? partId,
      quantity,
      shipDate: shipDate ?? planning,
      shipDateForPlanning: forPlanning,
      shipDateRaised: shipDate !== null && shipDate < planning,
      shelfLifeDays: ref.shelfLifeDays,
    };
    // The development workspace finds the last day too soon, as a start does by default; the other reading's lots
    // (the last day counts) are worked out beside the answer.
    const other = workNextLot(
      lots,
      planning,
      ref.shelfLifeDays,
      reservations().byLot,
      partId,
      quantity,
      forPlanning,
      false,
    );
    const tail = (answer: Omit<NextLotResponse, 'otherReading' | 'shelfLifeLastDay'>) => {
      const same =
        answer.result === other.result &&
        answer.freeEligibleUnits === other.freeEligibleUnits &&
        answer.shortfall === other.shortfall &&
        (answer.lot?.lotId ?? null) === (other.lot?.lotId ?? null) &&
        JSON.stringify(answer.picks) === JSON.stringify(other.picks);
      return {
        shelfLifeLastDay: 'too_soon' as const,
        otherReading: same
          ? null
          : {
              shelfLifeLastDay: 'counts' as const,
              result: other.result,
              lot: other.lot,
              picks: other.picks,
              freeEligibleUnits: other.freeEligibleUnits,
              shortfall: other.shortfall,
            },
      };
    };
    if (released.size === 0) {
      const worked = ref.lotExamples.find(
        (x) => x.partId === partId && x.quantity === quantity && x.shipDateForPlanning === forPlanning,
      );
      if (worked) {
        const answer = {
          ...head,
          boundary: worked.boundary,
          result: worked.result,
          lot: worked.lot as LotView | null,
          picks: worked.picks as Pick[],
          freeEligibleUnits: worked.freeEligibleUnits,
          shortfall: worked.shortfall,
          candidates: worked.candidates as LotView[],
          skipped: worked.skipped as LotView[],
        };
        return { ...answer, ...tail(answer) };
      }
    }
    const answer = {
      ...head,
      ...workNextLot(
        lots,
        planning,
        ref.shelfLifeDays,
        reservations().byLot,
        partId,
        quantity,
        forPlanning,
        true,
      ),
    };
    return { ...answer, ...tail(answer) };
  }

  /**
   * GET /rules/last-day: both readings of the shelf life's last day. The development workspace finds the last day too
   * soon, as a start does by default, so its own plan is the reading in force; the other reading is that plan with the reference's changes under it applied
   * to the orders it names (those changes hold while nothing is released or received, as on the first screen). The lots
   * that expire on the last day each have the next lot of their ingredient under each reading.
   */
  function lastDayReadings(): LastDayReadingsResponse {
    const all = rows();
    const changes = new Map(
      (JSON.parse(lastDayExtrasText) as LastDayExtras).otherReadingChanges.orders.map((c) => [c.orderId, c]),
    );
    const other = all.map((r) => {
      const change = changes.get(r.orderId);
      return change && change.from === r.state ? { ...r, state: change.to } : r;
    });
    const reading = (list: BoardRow[], lastDay: 'counts' | 'too_soon'): LastDayCounts => {
      const c = counts(list);
      return {
        shelfLifeLastDay: lastDay,
        inForce: lastDay === 'too_soon',
        openOrders: list.length,
        ready: c.ready,
        short: c.short,
        noLastingStock: c.no_lasting_stock,
        released: c.released,
      };
    };
    const lotsOnTheDay: LastDayLot[] = [];
    for (const [partId, lots] of [...ref.partLots.entries()].sort(([a], [b]) => a.localeCompare(b))) {
      const next = (tooSoon: boolean) =>
        workNextLot(
          lots,
          ref.planningDate,
          ref.shelfLifeDays,
          reservations().byLot,
          partId,
          1,
          ref.planningDate,
          tooSoon,
        ).lot?.lotId ?? null;
      for (const l of lots)
        if (l.expiry !== null && l.expiry.slice(0, 10) === ref.boundaryDate)
          lotsOnTheDay.push({
            partId,
            partName: names.get(partId) ?? partId,
            lotId: l.lotId,
            quantity: l.quantity,
            expiry: l.expiry,
            nextLot: { counts: next(false), too_soon: next(true) },
          });
    }
    return {
      context: context(),
      shelfLifeDays: ref.shelfLifeDays,
      boundary: ref.boundaryDate,
      shelfLifeLastDay: 'too_soon',
      readings: [reading(other, 'counts'), reading(all, 'too_soon')],
      lotsOnTheLastDay: lotsOnTheDay,
    };
  }

  const quantityOf = (s: InboundView, partId: string) =>
    s.lines.filter((l) => l.partId === partId).reduce((n, l) => n + l.quantity, 0);

  /** The shipment the supplier is chased about: the overdue one with the most of the part, else the earliest promised. */
  function chasedShipment(list: InboundView[], partId: string): InboundView | null {
    const overdue = list.filter((s) => s.overdue);
    if (overdue.length)
      return [...overdue].sort(
        (a, b) => quantityOf(b, partId) - quantityOf(a, partId) || a.shipmentId.localeCompare(b.shipmentId),
      )[0];
    return [...list].sort((a, b) => a.committed.localeCompare(b.committed))[0] ?? null;
  }

  /** Whether a shipment's receipt, by its worked-out effect, makes orders due now ready and no ready order short. */
  const freesDueNow = (s: InboundView) =>
    s.whatItFrees.computed && s.whatItFrees.ordersLost === 0 && (s.whatItFrees.gainedDueNow ?? 0) > 0;

  /**
   * The shipment the dock is asked about, as the product's rule names it: one whose receipt makes orders due now ready
   * and no ready order short, the one that frees the most orders due now, then the one expected first, then the lowest
   * id. Only when there is none, the overdue shipment the supplier is chased about; with none overdue, none.
   */
  function askedShipment(list: InboundView[], partId: string): InboundView | null {
    const harmless = list
      .filter(freesDueNow)
      .sort(
        (a, b) =>
          (b.whatItFrees.gainedDueNow ?? 0) - (a.whatItFrees.gainedDueNow ?? 0) ||
          (a.eta || '9999').localeCompare(b.eta || '9999') ||
          a.shipmentId.localeCompare(b.shipmentId),
      );
    if (harmless.length) return harmless[0];
    return list.some((s) => s.overdue) ? chasedShipment(list, partId) : null;
  }

  function optionsFor(e: Episode, list: InboundView[]): Option[] {
    const asked = askedShipment(list, e.partId);
    const ship = chasedShipment(list, e.partId);
    return ORDER.map((id): Option => {
      if (id === 'ask_dock')
        return {
          optionId: id,
          letter: 'A',
          legal: asked !== null,
          sentence: ASK_DOCK_SENTENCE,
          shipmentId: asked?.shipmentId ?? null,
          factIds: asked ? [`shipment:${asked.shipmentId}`, 'option:ask_dock'] : ['option:ask_dock'],
          effect: null,
        };
      if (id === 'chase_supplier')
        return {
          optionId: id,
          letter: 'B',
          legal: list.length > 0,
          sentence: CHASE_SENTENCE,
          shipmentId: ship?.shipmentId ?? null,
          factIds: ship
            ? [`supplier:${ship.supplierId}/committed`, 'option:chase_supplier']
            : ['option:chase_supplier'],
          effect: null,
        };
      return {
        optionId: id,
        letter: 'C',
        legal: true,
        sentence: "Hold the blocked orders until the next day's review.",
        shipmentId: null,
        factIds: ['option:hold_review'],
        effect: null,
      };
    });
  }

  /**
   * The options as the shortage's own answer gives them: each that names a shipment with that shipment's effect, its
   * whatItFrees without the list of the orders it costs; null for one that names none.
   */
  function withEffects(options: Option[], list: InboundView[]): Option[] {
    return options.map((o) => {
      const frees = o.shipmentId ? list.find((x) => x.shipmentId === o.shipmentId)?.whatItFrees : undefined;
      if (!frees) return { ...o, effect: null };
      const { lostOrders: _lostOrders, ...effect } = frees as EffectNow & { lostOrders?: unknown };
      return { ...o, effect };
    });
  }

  // The product's record addresses and the analysing process's name, only where a test asks for them.
  const productRecords = options.productRecords ?? null;

  /** The orders due now that were ready on Friday: the release the guide's sixth step approves. */
  const dueNowReady = new Set(
    ref.orders
      .filter(
        (o) =>
          o.state === 'ready' && ['overdue', 'today'].includes(dueGroupOf(o.committed, ref.planningDate)),
      )
      .map((o) => o.id),
  );
  /**
   * The state a receipt is previewed in, as the reference's cases know it: nothing released, or the due-now release
   * alone, with the shipments received before. Null for any other release, which the reference does not work out.
   */
  function receiptBase(): { released: boolean; recorded: string[] } | null {
    const recorded = receipts.map((r) => r.view.shipmentId);
    if (released.size === 0) return { released: false, recorded };
    if (released.size === dueNowReady.size && [...dueNowReady].every((id) => released.has(id)))
      return { released: true, recorded };
    return null;
  }

  /**
   * A shipment's own effect on the current plan: the reference's Friday effect while nothing is received, then the
   * reference's case of that shipment on the plan the receipts left, where it holds one; none otherwise, so its effect
   * reads as not calculated.
   */
  function effectNow(shipmentId: string): RefEffect | undefined {
    if (receipts.length === 0) return ref.effects.find((x) => x.shipmentId === shipmentId);
    const base = receiptBase();
    if (!base) return undefined;
    const r = receiptReference();
    const id = (short: string) => r.shipments[short]?.id;
    const sc = Object.values(r.scenarios).find(
      (x) =>
        id(x.shipment) === shipmentId &&
        x.released === base.released &&
        JSON.stringify(x.recorded.map((y) => id(y.shipment))) === JSON.stringify(base.recorded),
    );
    if (!sc) return undefined;
    const c = sc.change;
    return {
      shipmentId,
      ordersGained: c.ordersGained,
      basketsGained: c.basketsGained,
      ordersLost: c.ordersLost,
      basketsLost: c.basketsLost,
      netOrders: c.netOrders,
      netBaskets: c.netBaskets,
      gainedByDueGroup: { overdue: 0, today: c.gainedDueNow, next7Days: 0, later: 0 },
      lost: c.lost.map((o) => ({
        orderId: o.orderId,
        remainingBaskets: o.remainingBaskets,
        blockingParts: o.blockingParts ?? [],
      })),
    };
  }

  /** The facts under a line's expiry date: the part's lots, the orders waiting for it and the dates they need. */
  function guideOf(partId: string): ShipmentDetail['lines'][number]['guide'] {
    const lots = [
      ...(ref.partLots.get(partId) ?? []).map((l) => ({
        expiry: l.expiry?.slice(0, 10) ?? null,
        quantity: l.quantity,
      })),
      ...receipts.flatMap((r) =>
        r.view.lines
          .filter((l) => l.partId === partId)
          .map((l) => ({ expiry: l.expiryDate, quantity: l.quantity })),
      ),
    ].filter((l): l is { expiry: string; quantity: number } => l.expiry !== null && l.quantity > 0);
    const inDate = lots
      .filter((l) => l.expiry >= ref.planningDate)
      .map((l) => l.expiry)
      .sort();
    const waiting = currentOrders().filter(
      (o) => !released.has(o.id) && o.blockers.some((b) => b.part === partId),
    );
    const boundaries = waiting.map((o) => o.expiryBoundary).sort();
    return {
      stockLots: inDate.length,
      stockExpiredLots: lots.length - inDate.length,
      stockEarliestExpiry: inDate[0] ?? null,
      stockLatestExpiry: inDate[inDate.length - 1] ?? null,
      dueNowFrom: addDays(ref.planningDate, ref.shelfLifeDays),
      everyOrderFrom: boundaries[boundaries.length - 1] ?? null,
      waitingOrders: waiting.length,
      waitingDueNow: waiting.filter((o) =>
        ['overdue', 'today'].includes(dueGroupOf(o.committed, ref.planningDate)),
      ).length,
    };
  }

  /** GET /shipments/{shipmentId}: an undelivered shipment of the reference, with its lines and their guide. */
  function shipmentDetail(shipmentId: string): ShipmentDetail | null {
    const s = ref.inbound.find((x) => x.shipment === shipmentId);
    if (!s) return null;
    const got = receipts.find((r) => r.view.shipmentId === shipmentId) ?? null;
    const byPart = new Map<string, number>();
    for (const l of s.lines) byPart.set(l.part, (byPart.get(l.part) ?? 0) + l.qty);
    const readOnly = workspace === 'shared';
    return {
      context: context(),
      shipment: {
        shipmentId,
        supplierId: s.supplierId,
        supplierName: s.supplier,
        status: s.status,
        committed: s.committed,
        eta: s.eta,
        received: got?.view ?? null,
      },
      lines: [...byPart]
        .sort(([a], [b]) => a.localeCompare(b))
        .map(([partId, quantity]) => ({
          partId,
          partName: names.get(partId) ?? partId,
          quantity,
          guide: guideOf(partId),
        })),
      canRecord: !readOnly && !got,
      whyNot: readOnly ? 'read_only' : got ? 'received' : null,
    };
  }

  const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/;
  const isCalendarDate = (d: string) => {
    const t = new Date(`${d}T00:00:00Z`);
    return !Number.isNaN(t.getTime()) && t.toISOString().slice(0, 10) === d;
  };
  type ReceiptBody = {
    shipmentId: string;
    basedOnPlanId?: string;
    lines: { partId: string; quantity: number; expiryDate: string }[];
  };

  /** The body's form, as ReceiptBody checks it before the lock: the first fault, or null. */
  function receiptBodyFault(body: unknown): { field: string; reason: string } | null {
    if (typeof body !== 'object' || body === null || Array.isArray(body))
      return { field: 'body', reason: 'not an object' };
    const b = body as Record<string, unknown>;
    for (const k of Object.keys(b))
      if (!['shipmentId', 'basedOnPlanId', 'lines'].includes(k)) return { field: k, reason: 'unknown field' };
    if (typeof b.shipmentId !== 'string' || !UUID.test(b.shipmentId))
      return { field: 'shipmentId', reason: 'not a uuid' };
    if (
      b.basedOnPlanId !== undefined &&
      (typeof b.basedOnPlanId !== 'string' || !/^pl-[0-9]+-[0-9]+$/.test(b.basedOnPlanId))
    )
      return { field: 'basedOnPlanId', reason: 'pattern' };
    if (!Array.isArray(b.lines) || b.lines.length < 1 || b.lines.length > 20)
      return { field: 'lines', reason: 'from 1 to 20 lines' };
    for (const [i, raw] of b.lines.entries()) {
      const l = (raw ?? {}) as Record<string, unknown>;
      for (const k of Object.keys(l))
        if (!['partId', 'quantity', 'expiryDate'].includes(k))
          return { field: `lines.${i}.${k}`, reason: 'unknown field' };
      if (typeof l.partId !== 'string' || !l.partId)
        return { field: `lines.${i}.partId`, reason: 'required' };
      if (typeof l.quantity !== 'number' || !Number.isInteger(l.quantity) || l.quantity < 1)
        return { field: `lines.${i}.quantity`, reason: 'a whole number of 1 or more' };
      if (typeof l.expiryDate !== 'string' || !/^\d{4}-\d{2}-\d{2}$/.test(l.expiryDate))
        return { field: `lines.${i}.expiryDate`, reason: 'a date' };
    }
    return null;
  }

  /**
   * The checks the preview and the record share, in the routes' order after the body's form: the demo's read-only
   * view, the shipment, a receipt of it in this generation, the lines against the shipment, then the reference's
   * case for them. Either a refusal or what the receipt is.
   */
  function receiptChecks(
    b: ReceiptBody,
    cid: string,
  ): { refusal: Response } | { ship: RefInbound; found: ReceiptCase } {
    if (workspace === 'shared')
      return {
        refusal: error(
          403,
          'read_only',
          'Read only on the demo: receipts are recorded in your own demo workspace.',
          cid,
        ),
      };
    const ship = ref.inbound.find((x) => x.shipment === b.shipmentId);
    if (!ship)
      return { refusal: error(404, 'not_found', 'No supply shipment has this id in the data.', cid) };
    const got = receipts.find((r) => r.view.shipmentId === b.shipmentId);
    if (got)
      return {
        refusal: error(409, 'invalid_state', 'This shipment was already received in this workspace.', cid, {
          state: 'received',
          receiptId: got.view.receiptId,
          receivedAt: got.view.recordedAt,
        }),
      };
    const shipped = new Map<string, number>();
    for (const l of ship.lines) shipped.set(l.part, (shipped.get(l.part) ?? 0) + l.qty);
    const seen = new Set<string>();
    const faults: { code: string; table: string; id: string; field: string; value: string | null }[] = [];
    for (const l of b.lines) {
      const id = `${b.shipmentId}/${l.partId}`;
      if (!shipped.has(l.partId))
        faults.push({
          code: 'unknown_reference',
          table: 'receiptLines',
          id,
          field: 'partId',
          value: l.partId,
        });
      else if (seen.has(l.partId))
        faults.push({ code: 'duplicate_id', table: 'receiptLines', id, field: 'partId', value: l.partId });
      else if (l.quantity > shipped.get(l.partId)!)
        faults.push({
          code: 'bad_receipt_quantity',
          table: 'receiptLines',
          id,
          field: 'quantity',
          value: String(l.quantity),
        });
      if (!isCalendarDate(l.expiryDate))
        faults.push({
          code: 'invalid_date',
          table: 'receiptLines',
          id,
          field: 'expiryDate',
          value: l.expiryDate,
        });
      seen.add(l.partId);
    }
    if (faults.length)
      return {
        refusal: error(422, 'data_error', "The receipt's lines do not match the shipment.", cid, {
          errors: faults,
        }),
      };
    const base = receiptBase();
    const found = base && receiptCase(b.shipmentId, b.lines, base, ref.planningDate);
    if (!found)
      return {
        refusal: error(
          422,
          'data_error',
          'The development data holds no figures for these lines in this state of the workspace.',
          cid,
          { errors: [] },
        ),
      };
    return { ship, found };
  }

  /** What a case changes, in the answer's shape, with the orders named from the reference's Friday orders. */
  function changeOf(found: ReceiptCase): ReceiptChange {
    const c = found.scenario.change;
    const byId = new Map(ref.orders.map((o) => [o.id, o]));
    const due = (g: string) => g === 'overdue' || g === 'today';
    const orderRef = (x: RefChangeOrder) => {
      const o = byId.get(x.orderId)!;
      return {
        orderId: x.orderId,
        position: x.position,
        customerName: o.customerName,
        committedShipDate: o.committed,
        dueGroup: x.dueGroup,
        remainingBaskets: x.remainingBaskets,
        shortOf: (x.blockingParts ?? []).map((partId) => ({ partId, partName: names.get(partId) ?? partId })),
      };
    };
    const listOf = (xs: RefChangeOrder[]) => ({
      total: xs.length,
      more: Math.max(0, xs.length - 50),
      orders: xs.slice(0, 50).map(orderRef),
    });
    const gained = [...c.gained].sort(
      (a, b) => Number(due(b.dueGroup)) - Number(due(a.dueGroup)) || a.position - b.position,
    );
    const lost = [...c.lost].sort((a, b) => a.position - b.position);
    const groups = (xs: RefChangeOrder[]): GroupCounts => {
      const g: GroupCounts = { overdue: 0, today: 0, next_7_days: 0, later: 0, total: xs.length };
      for (const x of xs) g[x.dueGroup] += 1;
      return g;
    };
    // The plan with the receipt, as the orders it leaves.
    const view = receiptViewOf(found, `rc-${generation}-${receipts.length + 1}`, receiptBase()!, 'preview');
    const after = applyReceipt(currentOrders(), view, found).map(row);
    const dueNow = after.filter((r) => due(r.dueGroup));
    const n = (state: OrderState) => dueNow.filter((r) => r.state === state).length;
    const counts = found.scenario.after;
    const before = new Set(found.scenario.shortBefore.map((x) => x.partId));
    const afterParts = new Set(found.scenario.shortAfter.map((x) => x.partId));
    const shortPart = (x: { partId: string; ordersBlocked: number; dueNowBlocked: number }) => ({
      partId: x.partId,
      partName: names.get(x.partId) ?? x.partId,
      ordersBlocked: x.ordersBlocked,
      dueNowBlocked: x.dueNowBlocked,
    });
    return {
      ordersGained: c.ordersGained,
      basketsGained: c.basketsGained,
      ordersLost: c.ordersLost,
      basketsLost: c.basketsLost,
      netOrders: c.netOrders,
      netBaskets: c.netBaskets,
      gainedDueNow: c.gainedDueNow,
      gainedByDueGroup: groups(c.gained),
      lostByDueGroup: groups(c.lost),
      lostByPart: Object.entries(c.lostByPart)
        .map(([partId, orders]) => ({
          partId,
          partName: names.get(partId) ?? null,
          orders,
          baskets: c.lost
            .filter((o) => (o.blockingParts ?? []).includes(partId))
            .reduce((k, o) => k + o.remainingBaskets, 0),
        }))
        .sort((a, b) => b.orders - a.orders || a.partId.localeCompare(b.partId)),
      otherChanges: {
        shortToNoLastingStock: c.other.filter((o) => o.from === 'short' && o.to === 'no_lasting_stock')
          .length,
        noLastingStockToShort: c.other.filter((o) => o.from === 'no_lasting_stock' && o.to === 'short')
          .length,
      },
      gained: listOf(gained),
      lost: listOf(lost),
      after: {
        ready: counts.ready,
        short: counts.short,
        noLastingStock: counts.noLastingStock,
        released: counts.released,
        dueNow: {
          orders: counts.dueNow.orders,
          ready: counts.dueNow.ready,
          released: counts.dueNow.released,
          short: n('short'),
          noLastingStock: n('no_lasting_stock'),
        },
      },
      shortages: {
        continuing: found.scenario.shortAfter.filter((x) => before.has(x.partId)).map(shortPart),
        opened: found.scenario.shortAfter.filter((x) => !before.has(x.partId)).map(shortPart),
        closed: found.scenario.shortBefore
          .filter((x) => !afterParts.has(x.partId))
          .map((x) => ({ partId: x.partId, partName: names.get(x.partId) ?? x.partId })),
      },
    };
  }

  /** The receipt as the record would hold it: its id, its lots named <receiptId>.<partId>, received on the planning date. */
  function receiptViewOf(
    found: ReceiptCase,
    receiptId: string,
    _base: { released: boolean; recorded: string[] },
    _for: 'preview' | 'record',
    body?: ReceiptBody,
  ): ReceiptView {
    const r = receiptReference();
    const ship = ref.inbound.find((x) => x.shipment === r.shipments[found.scenario.shipment].id)!;
    const lines = body?.lines ?? found.scenario.preview.lines;
    return {
      receiptId,
      kind: 'dock',
      shipmentId: ship.shipment,
      supplierName: ship.supplier,
      receivedDate: ref.planningDate,
      recordedAt: iso(now()),
      label: null,
      lines: [...lines]
        .sort((a, b) => a.partId.localeCompare(b.partId))
        .map((l) => ({
          lotId: `${receiptId}.${l.partId}`,
          partId: l.partId,
          partName: names.get(l.partId) ?? l.partId,
          quantity: l.quantity,
          expiryDate: found.expiry[l.partId] ?? l.expiryDate,
        })),
    };
  }

  /** POST /receipts/preview: what recording these lines would change, from the reference's case; stores nothing. */
  function previewReceiptRoute(body: unknown, cid: string): Response {
    const fault = receiptBodyFault(body);
    if (fault) return error(400, 'bad_request', `The receipt could not be read: ${fault.field}.`, cid, fault);
    const b = body as ReceiptBody;
    const checked = receiptChecks(b, cid);
    if ('refusal' in checked) return checked.refusal;
    const { ship, found } = checked;
    const shipped = new Map<string, number>();
    for (const l of ship.lines) shipped.set(l.part, (shipped.get(l.part) ?? 0) + l.qty);
    const own = new Map(found.scenario.lines.map((l) => [l.partId, l]));
    const picked = (partId: string) =>
      Object.entries(found.scenario.unitsPicked).find(([lot]) => lot.endsWith(`.${partId}`))?.[1] ?? 0;
    const table = inbound(b.lines[0].partId).find((x) => x.shipmentId === ship.shipment)?.whatItFrees ?? null;
    const answer: ReceiptPreview = {
      context: context(),
      basis: { planId: context().planId, planRevision, workspaceRevision: revision },
      shipment: {
        shipmentId: ship.shipment,
        supplierName: ship.supplier,
        committed: ship.committed,
        eta: ship.eta,
      },
      lines: [...b.lines]
        .sort((x, y) => x.partId.localeCompare(y.partId))
        .map((l) => {
          const r = own.get(l.partId)!;
          return {
            partId: l.partId,
            partName: names.get(l.partId) ?? l.partId,
            quantity: l.quantity,
            shipped: shipped.get(l.partId) ?? 0,
            expiryDate: l.expiryDate,
            unitsPicked: picked(l.partId),
            waitingOrders: r.waitingOrders,
            waitingDueNow: r.waitingDueNow,
            suitedOrders: r.suitedOrders,
            suitedDueNow: r.suitedDueNow,
            gainedUsingLot: r.gainedUsingLot,
            earliestBoundary: r.earliestBoundary,
            everyOrderFrom: r.everyOrderFrom,
            expiredOnArrival: l.expiryDate < ref.planningDate,
          };
        }),
      change: changeOf(found),
      conditionalEffect: table && table.computed ? table : null,
      productWrite: productWriteOf(!!options.receiptsInProduct, workspace),
    };
    return json(200, answer, cid);
  }

  /**
   * POST /receipts: records the receipt, makes the plan again from the reference's case, and asks each shortage it
   * leaves for a decision again (the decision in force kept as the one before the receipt) or resolves it.
   */
  function recordReceiptRoute(body: unknown, cid: string): Response {
    if (busyLeft > 0) {
      busyLeft -= 1;
      return error(
        503,
        'workspace_busy',
        'The workspace is busy with another change; try again.',
        cid,
        {},
        {
          'Retry-After': '1',
        },
      );
    }
    const fault = receiptBodyFault(body);
    if (fault) return error(400, 'bad_request', `The receipt could not be read: ${fault.field}.`, cid, fault);
    const b = body as ReceiptBody;
    const once = receiptSwitch;
    receiptSwitch = null;
    if (once === 'quota')
      return error(429, 'quota_exceeded', 'This demo workspace has reached its 100 changes.', cid, {
        limit: 'events',
        value: 100,
      });
    if (once === 'received') {
      // Another tab recorded the same shipment a moment before.
      const first = receiptChecks(b, cid);
      if (!('refusal' in first)) commitReceipt(b, first.found, cid);
    }
    if (once === 'plan-changed') {
      // Another change published a plan since the preview.
      revision += 1;
      planRevision += 1;
      planAt = now();
    }
    const checked = receiptChecks(b, cid);
    if ('refusal' in checked) return checked.refusal;
    const current = context().planId;
    if (b.basedOnPlanId !== undefined && b.basedOnPlanId !== current)
      return error(409, 'plan_changed', 'The board changed since this preview.', cid, {
        currentPlanId: current,
      });
    if (once === 'plan-failed')
      return error(422, 'data_error', 'The engine could not make a plan with the lot of this receipt.', cid, {
        errors: [],
      });
    const s = checked.found.scenario;
    if (
      s.shipment !== 'a91f55ee' ||
      s.change.ordersLost > 0 ||
      s.change.other.some((o) => o.to !== 'no_lasting_stock')
    )
      return error(
        422,
        'data_error',
        'The development data records only the 117 packs of candy canes; it previews the other cases.',
        cid,
        { errors: [] },
      );
    const answer = commitReceipt(b, checked.found, cid);
    if (once === 'lost') dropAnswer = true;
    return json(201, answer, cid);
  }

  function commitReceipt(b: ReceiptBody, found: ReceiptCase, cid: string) {
    const previousPlanId = context().planId;
    const change = changeOf(found);
    const receiptId = `rc-${generation}-${receipts.length + 1}`;
    const view = receiptViewOf(found, receiptId, receiptBase()!, 'record', b);
    // The decision in force on each shortage, as it was worded before the receipt.
    const sentences = new Map(
      episodes.map((e) => {
        const list = inbound(e.partId);
        return [e.episodeId, e.chosen ? actionSentence(e, list, optionsFor(e, list)) : ''];
      }),
    );
    receipts.push({ view, found });
    revision += 1;
    planRevision += 1;
    planAt = now();
    const planId = context().planId;
    const short = new Set(found.scenario.shortAfter.map((x) => x.partId));
    for (const e of episodes) {
      if (e.resolvedAt !== null) continue;
      if (!short.has(e.partId)) {
        e.resolvedAt = now();
        e.resolvedPlanId = planId;
        continue;
      }
      const decided = (e.issueState === 'decided' || e.issueState === 'deciding') && e.chosen;
      e.previous = decided
        ? {
            optionId: e.chosen!.optionId,
            decidedAt: e.chosen!.decidedAt,
            sentence: sentences.get(e.episodeId)!,
          }
        : null;
      e.trigger = decided ? 'receipt' : null;
      e.revision += 1;
      e.route = 'api';
      e.issueState = 'raising';
      e.stateSince = now();
      e.raisedAt = null;
      e.analysedAt = null;
      e.chosen = null;
      e.decisionOperation = null;
      e.retryOperation = null;
    }
    record(
      'receipt_recorded',
      { type: 'receipt', id: receiptId },
      { shipmentId: b.shipmentId, lines: b.lines.length },
      cid,
    );
    record('plan_published', { type: 'plan', id: planId }, { cause: 'receipt', previousPlanId }, cid);
    return {
      context: context(),
      receipt: view,
      planId,
      previousPlanId,
      change,
      productWrite: productWriteOf(!!options.receiptsInProduct, workspace),
    };
  }

  /**
   * The decision issue as Supply Chain Orchestrator holds it, in the names and values a real read gave: an issue raised
   * by the Business KPI `ContrastDecisionRequired` (or through the issue API), severity and urgency 4, its analysis's
   * three scenarios with the rules' pick recommended, and the decision task in the role `ContrastDecisions`. The texts
   * Contrast stored in the analysis are made from the shortage's own figures. An earlier issue of the same episode is
   * the one the evidence replaced. Null when the episode has no such issue.
   */
  function productRecordOf(e: Episode, requested: string | null): ProductRecord | null {
    const d = detail(e);
    const di = d.shortage.decisionIssue;
    if (!di) return null;
    const older = requested !== null && requested !== di.decisionIssueId;
    const r = older ? /^di-(\d+)-(PART\d{3})-1-r(\d+)$/.exec(requested) : null;
    if (older && (!r || +r[1] !== generation || r[2] !== e.partId || +r[3] >= e.revision)) return null;
    const decisionIssueId = older ? requested : di.decisionIssueId;
    const state: DecisionIssueState = older ? 'superseded' : di.state;
    const uid = older ? ISSUE_UID : di.productIssueUid;
    const answered = productRecordAnswer === undefined || productRecordAnswer === 'pending';
    const empty = { issue: null, analysis: null, task: null };
    const base = {
      context: context(),
      decisionIssueId,
      state,
      simulated: di.simulated === true,
      productIssueUid: uid,
    };
    // A simulated issue, or one the product does not hold yet, is never read.
    if (di.simulated || uid === null)
      return { ...base, answered: false, readAt: null, lastAnsweredAt: null, ...empty };
    if (productRecordAnswer === 'no-answer')
      return { ...base, answered: false, readAt: null, lastAnsweredAt: null, ...empty };
    const readAt = iso(answered ? now() : started);
    const letterOf = (id: OptionId | undefined) => di.options.find((o) => o.optionId === id)?.letter ?? null;
    const pick = d.evidence.rulesPick;
    const chosen = older ? null : letterOf(e.chosen?.optionId);
    const figures = d.shortage.figures;
    const name = bareName(e.partName);
    const shortName = name.charAt(0).toUpperCase() + name.slice(1);
    const analysis: NonNullable<ProductRecord['analysis']> = {
      status: 'workflow',
      severity: 4,
      urgency: 4,
      rootCause: `${shortName} short: ${figures.blockedOrders.overdue + figures.blockedOrders.today} due now blocked.`,
      impact: `${figures.blockedOrders.total} orders blocked; ${figures.unitsShort} units short.`,
      recommendation: pick ? PRODUCT_SCENARIOS[pick].name : null,
      options: di.options.map((o) => ({
        letter: o.letter,
        name: PRODUCT_SCENARIOS[o.optionId].name,
        description: PRODUCT_SCENARIOS[o.optionId].description,
        recommended: o.optionId === pick,
      })),
      actionTaken: null,
      resolution: null,
      workflowTaskId: older ? '82' : di.workflowTaskId,
    };
    const taskId = older ? '82' : di.workflowTaskId;
    const task = (status: string, action: string | null) =>
      taskId ? { workflowTaskId: taskId, status, role: 'ContrastDecisions', action, readAt } : null;
    const closedHere = productRecordAnswer !== 'pending';
    // An issue the evidence replaced was the episode's first, raised as the workspace raises its first issue.
    const route = older ? (issueRoute ?? (workspace === 'base' ? 'kpi' : 'api')) : e.route;
    const issue = (
      status: string,
      resolutionType: string | null = null,
      resolutionNote: string | null = null,
    ): NonNullable<ProductRecord['issue']> => ({
      uid,
      status,
      resolutionType,
      resolutionNote,
      triggerType: route === 'kpi' ? 'KPI' : 'API',
      triggerObjectId: route === 'kpi' ? 'ContrastDecisionRequired' : null,
      impactedObjectType: 'Product',
      impactedObjectId: e.partId,
      processName: 'Contrast.BP.ShortageAnalysis',
      severity: 4,
      urgency: 4,
    });
    const held = (() => {
      switch (state) {
        case 'raising':
        case 'analysing':
          return { issue: issue('open'), analysis: null, task: null };
        case 'awaiting_decision':
          return { issue: issue('workflow'), analysis, task: task('Unassigned', null) };
        case 'deciding':
          return {
            issue: issue('workflow action triggered'),
            analysis: { ...analysis, actionTaken: chosen },
            task: task('Completed', chosen),
          };
        case 'decided':
          return {
            issue: issue(
              'closed',
              'bpl',
              `Contrast: ${e.chosen?.optionId ?? ''} (cid ${e.decisionOperation?.correlationId ?? 'c-a08671c0c33414a4137de486'})`,
            ),
            analysis: { ...analysis, status: 'completed', actionTaken: chosen, resolution: 'workflowAction' },
            task: task('Completed', chosen),
          };
        case 'superseded':
          return closedHere
            ? {
                issue: issue('closed', 'manual', `Contrast: superseded by r${e.revision}`),
                analysis,
                task: task('Cancelled', null),
              }
            : { issue: issue('workflow'), analysis, task: task('Unassigned', null) };
        case 'cancelled':
          return closedHere
            ? {
                issue: issue('closed', 'manual', 'Contrast: resolved'),
                analysis,
                task: task('Cancelled', null),
              }
            : { issue: issue('workflow'), analysis, task: task('Unassigned', null) };
        case 'failed':
          return e.chosen
            ? { issue: issue('workflow action error'), analysis, task: task('Unassigned', null) }
            : { issue: issue('open'), analysis: null, task: null };
      }
    })();
    return { ...base, answered, readAt, lastAnsweredAt: readAt, ...held };
  }

  function decisionIssue(e: Episode, options: Option[]): DecisionIssueNow {
    const simulated = workspace !== 'base' && visitorIssues === 'simulated';
    const uid = simulated || e.issueState === 'raising' ? null : ISSUE_UID;
    // A failed analysis opened no decision task; a failed issue that holds a choice had one.
    const taskId =
      simulated || ['raising', 'analysing'].includes(e.issueState) || (e.issueState === 'failed' && !e.chosen)
        ? null
        : '82';
    return {
      decisionIssueId: `di-${generation}-${e.partId}-1-r${e.revision}`,
      evidenceRevision: e.revision,
      state: e.issueState,
      route: e.route,
      productIssueUid: uid,
      workflowTaskId: taskId,
      ...(productRecords && e.issueState !== 'raising'
        ? {
            issueUrl: productRecords.issueUrl,
            analysisUrl: e.analysedAt === null ? null : productRecords.analysisUrl,
          }
        : {}),
      simulated,
      options,
      chosen: e.chosen
        ? { optionId: e.chosen.optionId, comment: e.chosen.comment, decidedAt: iso(e.chosen.decidedAt) }
        : null,
      productSteps: stepsOf(e, simulated, uid, taskId),
      failureCause: e.issueState === 'failed' ? e.failureCause : null,
    };
  }

  /**
   * The issue's three steps in the product, as the shortage routes give them from their stored rows: a step is done
   * once its fact is known or the issue is past it, the first step not done is in progress while the issue moves (or
   * failed, or not reached, once it has ended), and every later one waits or is not reached. The task is done only once
   * the choice stands. A simulated issue names nothing of the product's.
   */
  function stepsOf(e: Episode, simulated: boolean, uid: string | null, taskId: string | null): ProductSteps {
    const state = e.issueState;
    const live = ['raising', 'analysing', 'awaiting_decision', 'deciding', 'decided'].includes(state);
    const chosen = e.chosen !== null;
    const done3 = state === 'deciding' || state === 'decided';
    const done2 =
      done3 ||
      chosen ||
      e.analysedAt !== null ||
      ['awaiting_decision', 'deciding', 'decided'].includes(state);
    const done1 = done2 || (!simulated && e.raisedAt !== null) || state === 'analysing';
    let reached = false;
    const [raise, analyse, task] = [done1, done2, done3].map((done): ProductStepState => {
      if (done) return 'done';
      if (reached) return live ? 'waiting' : 'not_reached';
      reached = true;
      return live ? 'in_progress' : state === 'failed' ? 'failed' : 'not_reached';
    });
    const at = (ms: number | null) => (ms === null ? null : iso(ms));
    return {
      raise: {
        state: raise,
        at: done1 ? at(e.raisedAt) : null,
        issueUid: done1 ? uid : null,
        kpiName: !simulated && e.route === 'kpi' ? 'ContrastDecisionRequired' : null,
      },
      analyse: {
        state: analyse,
        at: done2 ? at(e.analysedAt) : null,
        processName:
          !simulated && productRecords && state !== 'raising' ? productRecords.analysisProcess : null,
      },
      task: {
        state: task,
        at: e.chosen ? iso(e.chosen.decidedAt) : null,
        workflowTaskId: taskId,
      },
    };
  }

  /** The decision recorded before a decision was asked for again: the dock was asked, when the shortage opened. */
  function earlierAskTheDock(e: Episode, list: InboundView[], options: Option[]) {
    const decidedAt = e.openedAt;
    const earlier: Episode = { ...e, chosen: { optionId: 'ask_dock', comment: '', decidedAt } };
    return {
      optionId: 'ask_dock' as const,
      decidedAt: iso(decidedAt),
      sentence: actionSentence(earlier, list, options),
    };
  }

  /**
   * The decision as the product's side words it: what was decided, never that it was done. "Decided 20:25: ask the
   * dock about Prairie Crunch Snacks' 117 packs of candy canes, promised Sun 13 Dec, expected Fri 11 Dec." The dock's
   * shipment not past its promised date says when it is expected too, the reason the dock is asked about it.
   */
  function actionSentence(e: Episode, list: InboundView[], options: Option[]): string {
    const c = e.chosen!;
    const decided = `Decided ${clock(c.decidedAt)}:`;
    if (c.optionId === 'hold_review') return `${decided} hold the blocked orders and review tomorrow.`;
    const option = options.find((o) => o.optionId === c.optionId);
    const ship = list.find((s) => s.shipmentId === option?.shipmentId);
    if (!ship)
      return c.optionId === 'ask_dock'
        ? `${decided} ask the dock.`
        : `${decided} chase the supplier for a firm date.`;
    const what = `${quantityWithUnit(quantityOf(ship, e.partId), e.partName)}, promised ${sentenceDate(ship.committed, ref.planningDate)}`;
    const supplier = ship.supplierName;
    const owner = supplier.endsWith('s') ? `${supplier}'` : `${supplier}'s`;
    const expected =
      !ship.overdue && ship.eta ? `, expected ${sentenceDate(ship.eta, ref.planningDate)}` : '';
    return c.optionId === 'ask_dock'
      ? `${decided} ask the dock about ${owner} ${what}${expected}.`
      : `${decided} chase ${supplier} for a firm date for ${what}.`;
  }

  /**
   * A part's blocked orders by due group, its units short and the orders it blocks: the reference's Friday figures,
   * or, once a receipt is recorded, the same counts made from the orders as the receipt leaves them (the orders short
   * of the part by stock taken before their turn, and the units each lacks).
   */
  function shortOfPart(partId: string): { blocked: GroupCounts; unitsShort: number; orderIds: string[] } {
    const p = ref.shortParts.find((x) => x.part === partId)!;
    if (receipts.length === 0)
      return {
        blocked: {
          overdue: p.ordersByDueGroup.overdue,
          today: p.ordersByDueGroup.today,
          next_7_days: p.ordersByDueGroup.next7Days,
          later: p.ordersByDueGroup.later,
          total: p.ordersBlocked,
        },
        unitsShort: p.unitsShort,
        orderIds: p.orderIds,
      };
    const blocked: GroupCounts = { overdue: 0, today: 0, next_7_days: 0, later: 0, total: 0 };
    let unitsShort = 0;
    const orderIds: string[] = [];
    for (const o of currentOrders()) {
      if (released.has(o.id)) continue;
      const b = o.blockers.find((x) => x.part === partId && x.cause === 'takenByEarlierOrders');
      if (!b) continue;
      blocked[dueGroupOf(o.committed, ref.planningDate)] += 1;
      blocked.total += 1;
      unitsShort += b.shortfall;
      orderIds.push(o.id);
    }
    return { blocked, unitsShort, orderIds };
  }

  function shortage(e: Episode): Shortage {
    const list = inbound(e.partId);
    const options = optionsFor(e, list);
    const decided = e.issueState === 'decided';
    const after = episodeAfter;
    const resolved = after === 'resolved' || e.resolvedAt !== null;
    const again = after !== null && !resolved && e.revision === 1 ? after : null;
    const figures = shortOfPart(e.partId);
    return {
      episodeId: e.episodeId,
      partId: e.partId,
      partName: e.partName,
      state: resolved ? 'resolved' : decided ? 'action_outstanding' : 'decision_required',
      decisionRequired: !decided && !resolved,
      openedAt: iso(e.openedAt),
      resolvedAt: e.resolvedAt !== null ? iso(e.resolvedAt) : resolved ? iso(planAt) : null,
      evidenceRevision: e.revision,
      lastTrigger: e.trigger ?? again,
      resolvedPlanId: e.resolvedPlanId ?? (resolved ? RESOLVING_PLAN : null),
      previousAction: e.previous
        ? {
            optionId: e.previous.optionId,
            decidedAt: iso(e.previous.decidedAt),
            sentence: e.previous.sentence,
          }
        : again
          ? earlierAskTheDock(e, list, options)
          : null,
      figures: { blockedOrders: figures.blocked, unitsShort: figures.unitsShort },
      decisionIssue: noIssue.has(e.episodeId) ? null : decisionIssue(e, options),
      actionOutstanding:
        decided && e.chosen
          ? {
              optionId: e.chosen.optionId,
              decidedAt: iso(e.chosen.decidedAt),
              sentence: actionSentence(e, list, options),
            }
          : null,
    };
  }

  /**
   * The workspace's own preference, as an installation stores it for every new workspace: live, on the demo as on a
   * local installation, so the host's settings alone decide whether the model is asked.
   */
  const aiPreference: 'live' | 'rules' = 'live';
  /**
   * The proposal state in force, as the installation works out its mode: no key first, then the mode switched off,
   * then a spent budget, then a model with no price, then the model asked. The mock's state stands for all of them,
   * on the demo as on a local installation.
   */
  function aiState(): 'model' | ProposalReason {
    return options.proposal ?? 'no_key';
  }

  /** How the proposal was made, by the mock's proposal state: the source, the mode, the reason and the model. */
  function proposalMade(): {
    source: 'model' | 'rules';
    aiMode: 'live' | 'rules';
    fallbackReason: ProposalReason | null;
    provider: string | null;
    model: string | null;
  } {
    const state = aiState();
    if (state === 'model')
      return {
        source: 'model',
        aiMode: 'live',
        fallbackReason: null,
        provider: MOCK_PROVIDER,
        model: MOCK_MODEL,
      };
    // A model whose price is not listed is found before asking, as a missing key is: Rules mode, no provider named.
    const asked = !['no_key', 'switched_off', 'budget_spent', 'model_not_priced'].includes(state);
    return {
      source: 'rules',
      aiMode: asked ? 'live' : 'rules',
      fallbackReason: state,
      provider: asked ? MOCK_PROVIDER : null,
      model: asked ? MOCK_MODEL : null,
    };
  }

  /**
   * The mode GET /workspace reports, as the installation answers it: Rules with the reason in force, or live; and the
   * workspace's own preference whatever the mode (live on a local installation, so a start with no key reads Rules
   * mode, no key, preference live).
   */
  function aiOfWorkspace(): WorkspaceInfoNow['ai'] {
    const state = aiState();
    if (
      state === 'no_key' ||
      state === 'switched_off' ||
      state === 'budget_spent' ||
      state === 'model_not_priced'
    )
      return { effectiveMode: 'rules', fallbackReason: state, preference: aiPreference };
    return { effectiveMode: 'live', fallbackReason: null, preference: aiPreference };
  }

  /**
   * The orders a shipment's effect costs, as the shortage's answer lists them: the reference's lost orders as the
   * current plan places them, by queue position, at most 50, each with the parts that block it once received.
   */
  function lostOrdersOf(shipmentId: string): OrderList | null {
    const effect = effectNow(shipmentId);
    if (!effect) return null;
    const placed = new Map(rows().map((r) => [r.orderId, r]));
    const orders = effect.lost
      .map((o) => ({ o, r: placed.get(o.orderId) }))
      .filter((x): x is { o: (typeof effect.lost)[number]; r: BoardRow } => !!x.r)
      .sort((a, b) => a.r.position - b.r.position)
      .map(({ o, r }) => ({
        orderId: o.orderId,
        position: r.position,
        customerName: r.customerName,
        committedShipDate: r.committedShipDate,
        dueGroup: r.dueGroup,
        remainingBaskets: o.remainingBaskets,
        shortOf: o.blockingParts.map((partId) => ({ partId, partName: names.get(partId) ?? partId })),
      }));
    return { total: orders.length, more: Math.max(0, orders.length - 50), orders: orders.slice(0, 50) };
  }

  function detail(e: Episode): ShortageDetailNow {
    const s = shortage(e);
    const list = inbound(e.partId);
    // A shortage with no decision issue yet still has its options and their effects; only the issue is to come. On
    // this answer each option that names a shipment carries that shipment's effect.
    if (s.decisionIssue) s.decisionIssue.options = withEffects(s.decisionIssue.options, list);
    const options = s.decisionIssue?.options ?? optionsFor(e, list);
    const legal = options.filter((o) => o.legal).map((o) => o.optionId);
    const pick = legal[0];
    const ids = new Set(shortOfPart(e.partId).orderIds);
    const blocked = rows().filter((r) => ids.has(r.orderId));
    const byGroup: Record<string, BoardRow[]> = {};
    for (const g of ['overdue', 'today', 'next_7_days', 'later'] as const)
      byGroup[g] = blocked.filter((r) => r.dueGroup === g).slice(0, 20);
    const ship = list.find((x) => x.shipmentId === options.find((o) => o.optionId === pick)?.shipmentId);
    // As an installation answers: the rules' proposal stands once the issue is raised, while the product analyses it
    // and after an analysis that failed; an issue not raised yet has none.
    const analysed = e.issueState !== 'raising' && e.raisedAt !== null;
    const rendered: string[] = [];
    let harmless = false;
    if (ship) {
      const what = `Shipment ${shortId(ship.shipmentId)} from ${ship.supplierName} (${quantityWithUnit(quantityOf(ship, e.partId), e.partName)})`;
      const w = ship.whatItFrees;
      harmless = pick === 'ask_dock' && freesDueNow(ship);
      if (harmless) {
        // The rule said as its reason: this shipment's receipt makes orders due now ready and no ready order short. A
        // shipment of the part alone is said of the orders due now short of the part, all of them or some.
        const freed = w.gainedDueNow ?? 0;
        const alone = ship.lines.every((l) => l.partId === e.partId);
        const figures = shortOfPart(e.partId).blocked;
        const dueNow = Math.max(figures.overdue + figures.today, freed);
        const orders = !alone
          ? `${freed} ${freed === 1 ? 'order' : 'orders'} due now`
          : freed < dueNow
            ? `${freed} of the ${dueNow} orders due now`
            : dueNow === 1
              ? 'the order due now'
              : `the ${dueNow} orders due now`;
        rendered.push(
          `${what}${ship.eta ? `, expected ${sentenceDate(ship.eta, ref.planningDate)},` : ''} would make ${orders} ready with none becoming short, so the dock is asked about it first.`,
        );
      } else {
        // The rule said as its reason: a shipment past its promised date may already be at the dock.
        const days = day(ref.planningDate) - day(ship.committed);
        rendered.push(
          `${what} is ${days > 0 ? `${days} ${days === 1 ? 'day' : 'days'} ` : ''}past its promised date of ${sentenceDate(ship.committed, ref.planningDate)}, ${HOW_THE_RULES_CHOOSE}`,
        );
      }
      // The cost names what the orders it leaves short become short of, as the page's own sentence does.
      const lostTo = ((w as EffectNow).lostByPart ?? []).map((x) => bareName(x.partName ?? x.partId));
      const of =
        lostTo.length === 0
          ? ''
          : lostTo.length <= 2
            ? ` of ${lostTo.join(' and ')}`
            : ` of ${lostTo[0]} and ${lostTo.length - 1} other ingredients`;
      const lost =
        w.ordersLost === 0
          ? 'none become short'
          : w.ordersLost === 1
            ? `1 ready order becomes short${of}`
            : `${w.ordersLost} ready orders become short${of}`;
      if (w.computed)
        rendered.push(
          `If the ${ship.supplierName} shipment is received with an expiry date: ${w.ordersGained} more orders ready, ${lost}; net ${w.netOrders} orders and ${w.netBaskets} baskets.`,
        );
    }
    // Each reason the proposal gives cites the facts it rests on: the shipment (and, for a receipt that harms no order,
    // its effect), then its effect when it was worked out.
    const lines =
      ship && rendered.length
        ? [
            {
              text: rendered[0],
              factIds: harmless
                ? [`shipment:${ship.shipmentId}`, `effect:${ship.shipmentId}`]
                : [`shipment:${ship.shipmentId}`],
            },
            ...(rendered[1] ? [{ text: rendered[1], factIds: [`effect:${ship.shipmentId}`] }] : []),
          ]
        : [];
    const made = proposalMade();
    const proposal: ProposalNow | null = analysed
      ? {
          source: made.source,
          aiMode: made.aiMode,
          fallbackReason: made.fallbackReason,
          provider: made.provider,
          model: made.model,
          ranking: legal,
          factIds: ship ? [`shipment:${ship.shipmentId}`, `effect:${ship.shipmentId}`] : [],
          sentenceIds: [
            harmless ? 'pick_ask_dock_frees_due_now' : 'pick_ask_dock_past_committed',
            'effect_net',
          ].slice(0, lines.length),
          questionIds: [],
          rendered,
          lines,
          aiRecordId: `ai-${generation}-1`,
          evidenceRevision: e.revision,
        }
      : null;
    return {
      context: context(),
      shortage: s,
      evidence: {
        bundleHash: BUNDLE_HASH,
        factCount: 61,
        blockedOrdersByGroup: byGroup,
        lots: [],
        inbound: list.map((x) => ({
          ...x,
          whatItFrees: {
            ...x.whatItFrees,
            lostOrders: x.whatItFrees.computed ? lostOrdersOf(x.shipmentId) : null,
          },
        })),
        receipts: receipts.filter((r) => r.view.lines.some((l) => l.partId === e.partId)).map((r) => r.view),
        options: legal,
        rulesPick: pick,
        proposal,
        evidenceChanged: evidenceChangedNow(),
        changes: [],
      },
    };
  }

  function operation(
    kind: Operation['kind'],
    subject: Operation['subject'],
    correlationId: string,
  ): Operation {
    operations += 1;
    const t = iso(now());
    const op: Operation = {
      operationId: `op-${generation}-${operations}`,
      kind,
      state: 'running',
      subject,
      step: kind === 'decision' ? 'deciding' : null,
      createdAt: t,
      updatedAt: t,
      deadlineAt: null,
      pollAfterSeconds: 1,
      result: null,
      error: null,
      correlationId,
    };
    ops.set(op.operationId, op);
    return op;
  }

  /** The retry's operation, ended: succeeded once the issue awaits a decision (or is decided), else failed with why. */
  function endRetry(op: Operation, t: number, failure: Operation['error']): Operation {
    if (op.state !== 'running' && op.state !== 'pending') return op;
    const ended: Operation = {
      ...op,
      state: failure ? 'failed' : 'succeeded',
      step: null,
      updatedAt: iso(t),
      error: failure,
    };
    ops.set(ended.operationId, ended);
    return ended;
  }

  /** The product's workflow task id of a release's packing task. */
  const workflowIdOf = (r: Release) => String(100 + releases.indexOf(r) + 1);

  /** Adds one item to the workspace's audit record, as the server writes it beside each change. */
  function record(
    type: AuditType,
    subject: { type: string; id: string },
    summary: Record<string, string | number>,
    correlationId: string,
    at = now(),
  ) {
    audits += 1;
    audit.unshift({
      auditId: `au-${generation}-${audits}`,
      type,
      at: iso(at),
      planningDate: ref.planningDate,
      actor: 'local',
      subject,
      summary,
      correlationId,
    });
  }

  /** Packing of a release started: the task's state, the time, the board's next action and the audit record. */
  function markStarted(r: Release, at: number, route: 'workflow' | 'table', correlationId: string) {
    r.packingTask = { ...r.packingTask, state: 'started' };
    r.packingStartedAt = iso(at);
    revision += 1;
    record(
      'packing_started',
      { type: 'packing_task', id: r.packingTask.packingTaskId },
      { releaseId: r.releaseId, route },
      correlationId,
      at,
    );
  }

  /**
   * The manifest of the chosen orders: each order with its own picks from the reference, in queue order, the totals
   * and the units, lots and orders of each part.
   */
  function manifest(orderIds: string[]): {
    totals: { orders: number; baskets: number; units: number; lots: number };
    perPart: PartTotal[];
    orders: ManifestOrder[];
  } {
    const chosen = new Set(orderIds);
    const list = currentOrders()
      .filter((o) => chosen.has(o.id))
      .sort((a, b) => a.position - b.position);
    const orders = list.map((o) => ({
      position: o.position,
      orderId: o.id,
      customerName: o.customerName,
      baskets: o.remainingBaskets,
      // Each order's baskets by kind and name, as every answer that carries a manifest's orders gives them.
      lines: basketLinesOf(o.id),
      units: o.picks.reduce((n, k) => n + k.qty, 0),
      lots: new Set(o.picks.map((k) => k.lot)).size,
      picks: o.picks.map((k): Pick => ({
        partId: k.part,
        lotId: k.lot,
        quantity: k.qty,
        expiry: at(k.expiry),
        lotKind: k.lot.startsWith('rc-') ? 'receipt' : 'supplied',
      })),
    }));
    const parts = new Map<string, { units: number; lots: Set<string>; orders: Set<string> }>();
    for (const o of orders)
      for (const k of o.picks) {
        const p = parts.get(k.partId) ?? { units: 0, lots: new Set(), orders: new Set() };
        p.units += k.quantity;
        p.lots.add(k.lotId);
        p.orders.add(o.orderId);
        parts.set(k.partId, p);
      }
    const perPart = [...parts.entries()]
      .sort(([a], [b]) => a.localeCompare(b))
      .map(([partId, p]) => ({
        partId,
        partName: names.get(partId) ?? partId,
        units: p.units,
        lots: p.lots.size,
        orders: p.orders.size,
      }));
    return {
      totals: {
        orders: orders.length,
        baskets: orders.reduce((n, o) => n + o.baskets, 0),
        units: orders.reduce((n, o) => n + o.units, 0),
        lots: new Set(orders.flatMap((o) => o.picks.map((k) => k.lotId))).size,
      },
      perPart,
      orders,
    };
  }

  function error(
    status: number,
    code: string,
    message: string,
    cid: string,
    details?: object,
    headers: Record<string, string> = {},
  ) {
    return json(
      status,
      { code, message, correlationId: cid, currentRevision: revision, ...(details ? { details } : {}) },
      cid,
      headers,
    );
  }

  function preview(body: { orderIds?: string[]; selection?: string }, cid: string) {
    const all = rows();
    const byId = new Map(all.map((r) => [r.orderId, r]));
    const chosen =
      body.selection === 'due_now'
        ? all.filter((r) => inTab(r, 'due_now'))
        : (body.orderIds ?? []).map((id) => byId.get(id)).filter((r): r is BoardRow => !!r);
    const already = chosen.filter((r) => r.state === 'released').map((r) => r.orderId);
    if (already.length)
      return error(409, 'already_released', 'An order you chose is already released.', cid, {
        orderIds: already,
      });
    const ready = chosen.filter((r) => r.state === 'ready');
    if (!ready.length)
      return error(
        409,
        'invalid_state',
        'None of the chosen orders is ready, so there is nothing to release.',
        cid,
        { state: 'nothing_ready' },
      );
    const token = `pv-${generation}-${previews.size + 1}`;
    const expiresAt = now() + PREVIEW_SECONDS * 1000;
    previews.set(token, { orderIds: ready.map((r) => r.orderId), expiresAt, used: false });
    const answer: PreviewResponse = {
      context: context(),
      previewToken: token,
      expiresAt: iso(expiresAt),
      releaseDigest: BUNDLE_HASH,
      ...manifest(ready.map((r) => r.orderId)),
      excluded: chosen
        .filter((r) => r.state !== 'ready')
        .map((r) => ({
          position: r.position,
          orderId: r.orderId,
          customerName: r.customerName,
          state: r.state,
          primaryBlocker: r.primaryBlocker,
        })),
    };
    return json(200, answer, cid);
  }

  function approve(body: { previewToken?: string }, cid: string) {
    const p = previews.get(body.previewToken ?? '');
    // A token that is unknown in this generation, or past its time, is expired; one already approved is stale.
    if (!p || p.expiresAt < now())
      return error(409, 'preview_expired', 'This preview has expired; review again.', cid);
    if (p.used)
      return error(
        409,
        'stale_preview',
        'The orders of this preview are already released; preview the release again.',
        cid,
        {
          previewState: 'used',
        },
      );
    const already = p.orderIds.filter((id) => released.has(id));
    if (already.length)
      return error(409, 'already_released', 'An order you chose is already released.', cid, {
        orderIds: already,
        releaseIds: [...new Set(already.map((id) => released.get(id)!))],
      });
    if (staleChanges)
      return error(409, 'stale_preview', 'The release differs from its preview.', cid, {
        changes: staleChanges,
      });
    const limit = options.releaseLimit;
    if (limit !== undefined && releases.filter((r) => r.state === 'released').length >= limit)
      return error(
        429,
        'quota_exceeded',
        'This workspace has reached its limit of releases.',
        cid,
        { limit },
        { 'Retry-After': '60' },
      );
    const releaseId = `rel-${generation}-${releases.length + 1}`;
    for (const id of p.orderIds) released.set(id, releaseId);
    p.used = true;
    revision += 1;
    const release: Release = {
      releaseId,
      state: 'released',
      approvedAt: iso(now()),
      approvedBy: workspace === 'visitor' ? 'visitor' : 'local',
      planningDate: ref.planningDate,
      rulesHash: RULES_HASH,
      releaseDigest: BUNDLE_HASH,
      planId: `pl-${generation}-${planRevision + 1}`,
      ...manifest(p.orderIds),
      packingTask: {
        packingTaskId: `pk-${generation}-${releases.length + 1}`,
        state: 'pending',
        workflowTaskId: null,
        subject: `base/${releaseId}`,
        workflowTask: null,
        route: packingRoute,
      },
      packingStartedAt: null,
      cancelledAt: null,
      correlationId: cid,
    };
    releases.push(release);
    if (handoffMs !== undefined)
      handoffs.push({ releaseId, at: now() + (packingRoute === 'table' ? 0 : handoffMs) });
    planRevision += 1;
    planAt = now();
    record('release_approved', { type: 'release', id: releaseId }, { ...release.totals }, cid);
    const handoff = operation('handoff', { type: 'release', id: releaseId }, cid);
    return json(201, { context: context(), release, handoffOperation: handoff }, cid);
  }

  const withoutManifest = (r: Release): Release => {
    const { orders: _orders, ...rest } = r;
    return rest;
  };

  /** Cancels a release whose packing has not started: its orders are ready again and its lots free. */
  function cancel(releaseId: string, body: { reason?: string }, cid: string) {
    const r = releases.find((x) => x.releaseId === releaseId);
    if (!r) return error(404, 'not_found', 'No release has this id.', cid);
    if (r.state === 'cancelled')
      return error(409, 'invalid_state', 'This release is already cancelled.', cid, { state: 'cancelled' });
    if (r.packingTask.state === 'started')
      return error(409, 'cancel_refused', 'Packing has started; record a correction instead.', cid);
    const before = r.packingTask.state;
    const planBefore = `pl-${generation}-${planRevision}`;
    for (const [orderId, id] of [...released]) if (id === releaseId) released.delete(orderId);
    r.state = 'cancelled';
    r.cancelledAt = iso(now());
    r.packingTask = { ...r.packingTask, state: 'cancelled' };
    revision += 1;
    planRevision += 1;
    planAt = now();
    record(
      'release_cancelled',
      { type: 'release', id: releaseId },
      {
        reason: (body.reason ?? '').slice(0, 500),
        packingTaskId: r.packingTask.packingTaskId,
        packingStateBefore: before,
        planIdBefore: planBefore,
        planIdAfter: `pl-${generation}-${planRevision}`,
      },
      cid,
    );
    return json(200, { context: context(), release: r }, cid);
  }

  /** Marks a release's packing started: an operation to follow, or at once on the table route. */
  function startPacking(releaseId: string, cid: string) {
    const r = releases.find((x) => x.releaseId === releaseId);
    if (!r) return error(404, 'not_found', 'No release has this id.', cid);
    if (productionStopped)
      return error(
        503,
        'production_stopped',
        'The production is stopped; try again once it runs.',
        cid,
        undefined,
        {
          'Retry-After': '5',
        },
      );
    const state = r.state === 'cancelled' ? 'cancelled' : r.packingTask.state;
    if (state !== 'open') {
      const message =
        state === 'pending'
          ? 'The packing task is not in the task list yet; try again in a moment.'
          : state === 'started'
            ? 'Packing has already started.'
            : 'This release is cancelled.';
      return error(409, 'invalid_state', message, cid, { state });
    }
    if (packingRoute === 'table') {
      markStarted(r, now(), 'table', cid);
      return json(200, { context: context(), release: r }, cid);
    }
    // A hand-off already under way for this release is the one answer: a second press starts nothing new.
    const running = packingStarts.find((s) => s.releaseId === releaseId);
    if (running)
      return json(202, { operation: ops.get(running.operationId), context: context() }, cid, {
        Location: `/contrast/api/v1/operations/${running.operationId}`,
      });
    const op = operation('handoff', { type: 'packing_task', id: r.packingTask.packingTaskId }, cid);
    packingStarts.push({ operationId: op.operationId, releaseId, startedAt: now() });
    return json(202, { operation: op, context: context() }, cid, {
      Location: `/contrast/api/v1/operations/${op.operationId}`,
    });
  }

  /**
   * Sends a packing task that was not sent again: its hand-off is queued once more (and, with `handoffMs`, made after
   * that long), and the task reads `pending` until then. Only a `failed` task of a standing release can be sent again.
   */
  function sendPacking(releaseId: string, cid: string) {
    const r = releases.find((x) => x.releaseId === releaseId);
    if (!r) return error(404, 'not_found', 'No release has this id.', cid);
    if (productionStopped)
      return error(
        503,
        'production_stopped',
        'The production is stopped; try again once it runs.',
        cid,
        undefined,
        {
          'Retry-After': '5',
        },
      );
    const state = r.state === 'cancelled' ? 'cancelled' : r.packingTask.state;
    if (state !== 'failed')
      return error(409, 'invalid_state', 'Only a packing task that was not sent can be sent again.', cid, {
        state,
        allowed: ['failed'],
      });
    r.packingTask = { ...r.packingTask, state: 'pending' };
    revision += 1;
    if (handoffMs !== undefined) handoffs.push({ releaseId, at: now() + handoffMs });
    const op = operation('handoff', { type: 'packing_task', id: r.packingTask.packingTaskId }, cid);
    return json(202, { operation: op, context: context() }, cid, {
      Location: `/contrast/api/v1/operations/${op.operationId}`,
    });
  }

  /** Empties the workspace into generation `g`: the Friday plan, no release, the shortages open again. */
  function startGeneration(g: number) {
    generation = g;
    revision = 0;
    planRevision = 1;
    operations = 0;
    audits = 0;
    audit.length = 0;
    releases.length = 0;
    released.clear();
    previews.clear();
    ops.clear();
    packingStarts.length = 0;
    handoffs.length = 0;
    taskIds.length = 0;
    staleChanges = null;
    receipts.length = 0;
    applied = null;
    planAt = now();
    episodes = newEpisodes(planAt);
    awaitAnalysis();
  }

  /** Starts the workspace again as the next generation, and keeps the reset in the audit record. */
  function reset(cid: string) {
    const previous = generation;
    startGeneration(previous + 1);
    record(
      'workspace_reset',
      { type: 'workspace', id: 'base' },
      { previousGeneration: previous, generation },
      cid,
    );
    const cleanup = operation('reset', { type: 'workspace', id: 'base' }, cid);
    ops.set(cleanup.operationId, { ...cleanup, state: 'succeeded', step: null });
    return json(200, { context: context(), previousGeneration: previous, cleanupOperation: cleanup }, cid);
  }

  /** The import check report of the supplied files: every file as loaded, matching its checksum. */
  function importReport(): ImportReport {
    const rows = Object.fromEntries(SUPPLIED_FILES.map((f) => [f.file, f.rows]));
    return {
      snapshotId: 'crunchco-2026-12-11',
      mode: 'loaded',
      loadedAt: iso(started),
      files: SUPPLIED_FILES.map((f) => ({
        file: f.file,
        sha256: f.sha256,
        expectedSha256: f.sha256,
        dataRows: f.rows,
        tableRows: f.rows,
      })),
      checks: [
        {
          id: 'IC-01',
          severity: 'error',
          expected: { matched: SUPPLIED_FILES.length, files: SUPPLIED_FILES.length },
          actual: { matched: SUPPLIED_FILES.length, files: SUPPLIED_FILES.length },
          result: 'passed',
          examples: [],
        },
        { id: 'IC-02', severity: 'error', expected: rows, actual: rows, result: 'passed', examples: [] },
      ],
      errors: 0,
      snapshotMatch: true,
    };
  }

  /** A page of the audit record, newest first, of one type or about one subject when asked. */
  function auditPage(url: URL, cid: string) {
    const type = url.searchParams.get('type');
    const subject = url.searchParams.get('subject');
    const limit = Math.min(200, Math.max(1, Number(url.searchParams.get('limit') ?? 50) || 50));
    const from = Number(url.searchParams.get('cursor') ?? 0) || 0;
    const list = audit.filter((a) => (!type || a.type === type) && (!subject || a.subject.id === subject));
    const items = list.slice(from, from + limit);
    const next = from + limit < list.length ? String(from + limit) : null;
    return json(
      200,
      { context: context(), items, page: { limit, nextCursor: next, total: list.length } },
      cid,
    );
  }

  /**
   * A change that carries an Idempotency-Key: a repeat with the same key and body replays the first 2xx answer, the
   * same key with another body is refused, and an answer that is not 2xx is not kept, so a retry runs again.
   */
  async function keyed(
    request: Request,
    path: string,
    body: unknown,
    cid: string,
    run: () => Response,
    required = true,
  ): Promise<Response> {
    const key = request.headers.get('Idempotency-Key');
    if (!key)
      return required
        ? error(400, 'idempotency_key_required', 'This change needs an Idempotency-Key header.', cid)
        : run();
    const fingerprint = `${path} ${JSON.stringify(body ?? {})}`;
    const kept = stored.get(key);
    if (kept) {
      if (kept.fingerprint !== fingerprint)
        return error(409, 'idempotency_conflict', 'This key was used for another request.', cid);
      return json(kept.status, kept.body, cid, { ...kept.headers, 'Idempotency-Replayed': 'true' });
    }
    const answer = run();
    if (answer.ok) {
      const headers: Record<string, string> = {};
      const location = answer.headers.get('Location');
      if (location) headers.Location = location;
      stored.set(key, { fingerprint, status: answer.status, body: await answer.clone().json(), headers });
    }
    return answer;
  }

  function decide(
    e: Episode,
    body: { decisionIssueId?: string; evidenceRevision?: number; optionId?: OptionId },
    cid: string,
  ) {
    const d = detail(e).shortage.decisionIssue;
    if (!d)
      return error(409, 'invalid_state', 'This shortage has no decision issue yet.', cid, { state: null });
    if (e.issueState === 'deciding' || e.issueState === 'decided')
      return error(409, 'already_decided', 'This shortage has already been decided.', cid);
    if (e.issueState !== 'awaiting_decision')
      return error(409, 'invalid_state', 'This shortage cannot be decided yet.', cid, {
        state: e.issueState,
      });
    if (body.decisionIssueId !== d.decisionIssueId || body.evidenceRevision !== d.evidenceRevision)
      return error(
        409,
        'stale_evidence',
        'The evidence changed since you read it; refresh and decide again.',
        cid,
        { currentEvidenceRevision: 1 },
      );
    const option = d.options.find((o) => o.optionId === body.optionId);
    if (!option || !option.legal)
      return error(400, 'bad_request', 'That option is not open for this decision.', cid);
    e.issueState = 'deciding';
    e.stateSince = now();
    e.chosen = { optionId: option.optionId, comment: '', decidedAt: now() };
    revision += 1;
    e.decisionOperation = operation('decision', { type: 'decision_issue', id: d.decisionIssueId }, cid);
    return json(202, { operation: e.decisionOperation, context: context() }, cid);
  }

  /**
   * "Try again" on a decision issue that failed, as POST /shortages/{episodeId}/retry answers it: the issue is raised
   * and analysed again (a choice it holds is sent again), under a fresh operation that ends when the issue awaits a
   * decision, or fails with the sentence of what failed. A refusal changes nothing.
   */
  function retry(e: Episode, body: { decisionIssueId?: string; evidenceRevision?: number }, cid: string) {
    const d = detail(e).shortage.decisionIssue;
    if (typeof body.decisionIssueId !== 'string' || typeof body.evidenceRevision !== 'number')
      return error(400, 'bad_request', 'The decision issue and its evidence revision are needed.', cid);
    if (!d || body.decisionIssueId !== d.decisionIssueId)
      return error(404, 'not_found', 'That decision is not open for this shortage.', cid);
    if (body.evidenceRevision !== d.evidenceRevision)
      return error(
        409,
        'stale_evidence',
        'The evidence changed since this decision was raised, so it is not tried again.',
        cid,
        { currentEvidenceRevision: d.evidenceRevision },
      );
    if (e.issueState !== 'failed')
      return error(
        409,
        'invalid_state',
        RETRY_REFUSED[e.issueState] ?? 'Only a decision that failed can be tried again.',
        cid,
        {
          state: e.issueState,
        },
      );
    if (retryAnswer === 'refused')
      return error(
        502,
        'product_call_failed',
        'Supply Chain Orchestrator did not answer when its issue was read, so nothing was tried again. Try again in a moment.',
        cid,
      );
    revision += 1;
    e.stateSince = now();
    if (e.chosen) {
      e.issueState = 'deciding';
      e.decisionOperation = operation('decision', { type: 'decision_issue', id: d.decisionIssueId }, cid);
      e.retryOperation = e.decisionOperation;
    } else {
      e.issueState = 'raising';
      e.raisedAt = null;
      e.analysedAt = null;
      e.retryOperation = {
        ...operation('analysis', { type: 'decision_issue', id: d.decisionIssueId }, cid),
        step: 'raising',
      };
      ops.set(e.retryOperation.operationId, e.retryOperation);
    }
    return json(202, { operation: e.retryOperation, context: context() }, cid, {
      Location: `/contrast/api/v1/operations/${e.retryOperation.operationId}`,
    });
  }

  /**
   * The product's workflow tasks for this workspace, made from the state the other routes keep: the shortage's decision
   * task while its issue awaits a choice (or failed holding one), completed with the letter once the choice is sent; on
   * the base workspace the humidity decision's task in the same way and, after the choice to inspect, the inspection
   * task; and each release's packing task on the product's route, once the product holds it. On the demo's shared view
   * the shortage's and the packing tasks are read only, as the instance gives them there.
   */
  const inspections = inspectionAnswers();
  function workflowTasks(): Task[] {
    const workspaceId = context().workspaceId;
    const tasks: Task[] = [];
    for (const e of episodes) {
      if (noIssue.has(e.episodeId)) continue;
      const d = detail(e);
      const di = d.shortage.decisionIssue;
      if (!di?.workflowTaskId || di.simulated) continue;
      const answered =
        e.issueState === 'deciding' || e.issueState === 'decided'
          ? e.chosen
            ? {
                letter: di.options.find((o) => o.optionId === e.chosen!.optionId)?.letter ?? 'A',
                at: e.chosen.decidedAt,
              }
            : null
          : null;
      const waiting =
        e.issueState === 'awaiting_decision' || (e.issueState === 'failed' && e.chosen !== null);
      // A task answered in the product's own worklist with its Approve ends the decision as failed. Only a failed issue
      // that had a task gives it (`?mock=failed-choice&cause=worklist`): a failed analysis (`?mock=failed`) opened none.
      const approved = e.issueState === 'failed' && e.failureCause === 'worklist';
      if (!answered && !waiting && !approved) continue;
      const blocked = d.shortage.figures.blockedOrders;
      tasks.push(
        shortageDecisionTask({
          workspaceId,
          taskId: di.workflowTaskId,
          episodeId: e.episodeId,
          partName: e.partName,
          dueNow: blocked.overdue + blocked.today,
          blocked: blocked.total,
          decisionIssueId: di.decisionIssueId,
          evidenceRevision: di.evidenceRevision,
          choices: di.options
            .filter((o) => o.legal)
            .sort((a, b) => a.letter.localeCompare(b.letter))
            .map((o) => ({
              letter: o.letter,
              optionId: o.optionId,
              name: PRODUCT_SCENARIOS[o.optionId].name,
            })),
          createdAt: e.analysedAt ?? e.stateSince,
          proposalFirst: d.evidence.proposal?.rendered[0] ?? null,
          done: answered ?? (approved ? { letter: 'Approve', at: e.stateSince } : null),
          correlationId: e.decisionOperation?.correlationId ?? 'c-46197ce6ef3349def9bd8ff9',
          readOnly: workspace === 'shared',
        }),
      );
    }
    const status = workspace === 'base' ? weatherStatus() : null;
    const decision = status?.humidityDecision ?? null;
    const spellOf = status?.episode;
    if (decision?.workflowTaskId && spellOf) {
      const spell = {
        workspaceId,
        episodeId: spellOf.exposureEpisodeId,
        hours: spellOf.hours,
        peak: spellOf.peak,
        place: status.location?.name ?? 'the warehouse',
        createdAt: started,
        correlationId: 'c-74b6bd91b861bc12d80cabe4',
      };
      const decidedAt = decision.chosen ? Date.parse(decision.chosen.decidedAt) : null;
      const sent = decision.state === 'deciding' || decision.state === 'decided';
      const waiting =
        decision.state === 'awaiting_decision' || (decision.state === 'failed' && !!decision.chosen);
      if (sent || waiting)
        tasks.push(humidityDecisionTask(spell, decision, decision.workflowTaskId, sent ? decidedAt : null));
      if (decision.state === 'decided' && decision.chosen?.optionId === 'inspect' && decidedAt !== null)
        tasks.push(
          asAnswered(
            inspectionTask(spell, decision.decisionIssueId, decidedAt + decisionMs),
            workspace === 'base',
            inspections.at(decision.decisionIssueId),
          ),
        );
    }
    if (packingRoute === 'workflow' && packingTaskRole === 'ContrastPacking')
      for (const r of releases) {
        const t = packingTask(workspaceId, r, workspace === 'shared');
        if (t) tasks.push(t);
      }
    return tasks;
  }

  function workspaceInfo(): WorkspaceInfoNow {
    return {
      context: context(),
      mode: workspace === 'base' ? 'local' : 'demo',
      scenarios: ['friday'],
      rules: {
        priorityRule: 'committed_placed_id',
        shelfLifeDays: ref.shelfLifeDays,
        shelfLifeLastDay: 'too_soon',
        overdueBasis: 'past_committed',
        timeZone: TIME_ZONE,
        boundaryForPlanningDate: ref.boundaryDate,
        engineVersion: ENGINE_VERSION,
      },
      ai: aiOfWorkspace(),
      // The reference computes no humidity figure, so the mock answers as before the weather service has reported,
      // unless a humidity state is named.
      humidity: options.humidity ? weatherStatus() : null,
      simulatedEvents: [],
      startOrderId: ref.demonstrationOrderId,
      // parts waits for the workspace route's description; the next lot's choice of ingredient reads it when present.
      parts: ref.parts.map((p) => ({ partId: p.part, partName: p.name })),
      // links.worklist waits for the workspace route's description; the page reads it when present.
      links: {
        lotApiExample: lotApiExampleOf(options.lotExample),
        biDashboard: options.biDashboard ?? null,
        worklist: options.worklist ?? null,
      },
      limits: null,
      notices: ['friday_snapshot', 'material_ready_not_a_promise', 'expected_not_stock', 'priority_rule'],
      // As an installation answers: the dashboard's read-only sign-in on a local install whose dashboard is linked, and
      // never on the demo.
      ...(workspace === 'base' && options.biDashboard && options.viewerPassword
        ? { dashboardSignIn: { userName: 'contrast_viewer', password: options.viewerPassword } }
        : {}),
      ...worklistSignInOf(workspace, options),
    } as unknown as WorkspaceInfo;
  }

  /** Answers one request to /contrast/api/v1/..., as the server would. */
  /** GET /health/ready: every stage done and every check passed; the mode check names the switches away from their defaults. */
  function readiness(): Ready {
    const stages: Ready['stages'] = (
      ['instance', 'ipm', 'code', 'data', 'workspace', 'product_loop'] as const
    ).map((stage) => ({ stage, state: 'done' }));
    return {
      state: 'ok',
      version: '1.0.0',
      build: { commit: null, tag: null, summary: 'Built from a copy that names no commit or tag.' },
      checkedAt: iso(now()),
      stages,
      checks: [
        {
          id: 'mode',
          state: 'pass',
          detail: 'Demo mode, rules.',
          figures: {},
          mode: {
            demo: true,
            aiMode: 'rules',
            aiFallbackReason: 'no_key',
            issueRoute: issueRoute ?? 'kpi',
            visitorIssues,
            reservationMirror: true,
            packingRoute,
            scenarios: ['friday'],
            testMode: false,
            changedSwitches: [...changedSwitches],
            unknownSettings: [],
          },
        },
      ],
    };
  }

  async function handle(request: Request): Promise<Response> {
    const path = new URL(request.url).pathname.replace(/^\/contrast\/api\/v1/, '');
    const method = request.method.toUpperCase();
    if (options.unanswered?.(path, method)) return new Promise<Response>(() => {});
    const answer = await respond(request);
    await waitOut(options.answerDelayMs?.(path, method));
    if (dropAnswer || options.lostAnswer?.(path, method)) {
      dropAnswer = false;
      throw new TypeError('The answer did not arrive.');
    }
    return answer;
  }

  async function respond(request: Request): Promise<Response> {
    const url = new URL(request.url);
    const path = url.pathname.replace(/^\/contrast\/api\/v1/, '');
    await waitOut(options.delayMs?.(path, request.method.toUpperCase()));
    tick();
    const cid = request.headers.get('X-Correlation-Id') ?? 'c-000000000000000000000000';
    const method = request.method.toUpperCase();
    const body = method === 'POST' ? await request.json().catch(() => ({})) : {};
    if (method === 'POST' && request.headers.get('X-Contrast-Request') !== '1')
      return error(403, 'forbidden', 'This request is missing its X-Contrast-Request header.', cid);
    if (expired && !(path === '/workspace' && method === 'POST'))
      return error(
        410,
        'workspace_expired',
        'This demo workspace has expired; reload to start a new one.',
        cid,
      );
    if (method === 'GET' && failing.has(path))
      return error(500, 'server_error', 'The server could not read this part of the plan.', cid);
    // The workspace reset elsewhere between a receipt's preview and its record.
    if (path === '/receipts' && method === 'POST' && receiptSwitch === 'reset') {
      receiptSwitch = null;
      reset('c-000000000000000000000000');
    }
    // A change sent for an earlier generation is refused, except a repeat of a reset, which replays by its key.
    const sentGeneration = Number(request.headers.get('X-Contrast-Generation') ?? generation);
    if (
      method === 'POST' &&
      sentGeneration < generation &&
      path !== '/workspace/reset' &&
      path !== '/workspace'
    )
      return error(409, 'generation_ended', 'This workspace was reset; the page reads it again.', cid);

    if (path === '/workspace' && method === 'POST') {
      if (noAnswer > 0) {
        noAnswer -= 1;
        return new Response('<html><body>Bad Gateway</body></html>', {
          status: 502,
          headers: { 'Content-Type': 'text/html' },
        });
      }
      if (notReady > 0) {
        notReady -= 1;
        const r = error(503, 'not_ready', 'The application is not ready.', cid);
        r.headers.set('Retry-After', '5');
        return r;
      }
      if (expired) {
        // A new workspace: generation 1 again, and no key of the old one.
        expired = false;
        startGeneration(1);
        stored.clear();
        return json(200, { created: true, visitorId: null, context: context() }, cid);
      }
      return json(200, { created: false, visitorId: null, context: context() }, cid);
    }
    if (path === '/workspace' && method === 'GET') return json(200, workspaceInfo(), cid);
    if (path === '/workspace/reset' && method === 'POST')
      return keyed(request, path, body, cid, () => reset(cid));
    if (path === '/plan/refresh' && method === 'POST')
      return keyed(
        request,
        path,
        body,
        cid,
        () => {
          // The rows have not changed since the plan was published, so the plan stands.
          const op = operation('plan_refresh', { type: 'workspace', id: 'base' }, cid);
          ops.set(op.operationId, { ...op, state: 'succeeded', step: null });
          return json(
            200,
            { published: false, previousPlanId: null, operationId: op.operationId, context: context() },
            cid,
          );
        },
        false,
      );
    const opm = /^\/operations\/([^/]+)$/.exec(path);
    if (opm && method === 'GET') {
      const id = decodeURIComponent(opm[1]);
      const op = ops.get(id);
      if (op) return json(200, { operation: op, context: context() }, cid);
      const gen = /^op-(\d+)-\d+$/.exec(id);
      return gen && Number(gen[1]) < generation
        ? error(409, 'generation_ended', 'This operation belongs to a workspace that was reset.', cid)
        : error(404, 'not_found', 'No operation has this id in this workspace.', cid);
    }
    if (path === '/health/ready' && method === 'GET') return json(200, readiness(), cid);
    if (path === '/audit' && method === 'GET') return auditPage(url, cid);
    if (path === '/import/report' && method === 'GET')
      return json(200, { context: context(), report: importReport() }, cid);
    if (path === '/board' && method === 'GET' && boardNotReady > 0) {
      boardNotReady -= 1;
      return error(503, 'not_ready', 'The application is not ready.', cid);
    }
    if (path === '/board' && method === 'GET') return board(url, cid);
    if (path === '/rules/last-day' && method === 'GET') return json(200, lastDayReadings(), cid);
    if (path === '/days/next' && method === 'GET') return json(200, dayAheadReference(context()), cid);
    if (path === '/calendar' && method === 'GET') {
      if (url.searchParams.get('planId') && url.searchParams.get('planId') !== context().planId)
        return error(409, 'plan_changed', 'The plan changed. Read the board again.', cid);
      return json(
        200,
        calendarAnswer(
          context(),
          rows(),
          currentOrders(),
          ref,
          new Set(receipts.map((r) => r.view.shipmentId)),
          url.searchParams.get('part'),
        ),
        cid,
      );
    }
    const ev = /^\/orders\/([^/]+)\/evidence$/.exec(path);
    if (ev && method === 'GET') {
      const answer = orderEvidence(decodeURIComponent(ev[1]));
      return answer
        ? json(200, answer, cid)
        : error(404, 'not_found', 'No open order has this id in this workspace.', cid);
    }
    const first = /^\/orders\/([^/]+)\/first$/.exec(path);
    if (first && method === 'GET') {
      const id = decodeURIComponent(first[1]);
      const o = currentOrders().find((x) => x.id === id);
      if (!o) return error(404, 'not_found', 'No open order with this id in the current plan.', cid);
      const reply = orderFirstReply(id, context(), row(o).state === 'released');
      return reply.status === 200
        ? json(200, reply.body, cid)
        : error(reply.status, reply.code, reply.message, cid);
    }
    const pt = /^\/parts\/([^/]+)$/.exec(path);
    if (pt && method === 'GET') {
      const id = decodeURIComponent(pt[1]);
      const answer = partEvidence(id);
      if (answer) return json(200, answer, cid);
      return ref.parts.some((x) => x.part === id)
        ? error(404, 'not_found', 'The development data lists no lots for this part.', cid)
        : error(404, 'not_found', 'No part has this id.', cid);
    }
    if (path === '/lots/next' && method === 'GET') {
      const partId = url.searchParams.get('part') ?? '';
      const quantity = Number(url.searchParams.get('quantity') ?? '1');
      const shipDate = url.searchParams.get('shipDate');
      if (
        !Number.isInteger(quantity) ||
        quantity < 1 ||
        (shipDate !== null && !/^\d{4}-\d{2}-\d{2}$/.test(shipDate))
      )
        return error(
          400,
          'bad_request',
          'The quantity must be a whole number from 1, and the ship date a date.',
          cid,
        );
      if (!ref.parts.some((x) => x.part === partId))
        return error(404, 'not_found', 'No part has this id.', cid);
      const answer = nextLot(partId, quantity, shipDate);
      return answer
        ? json(200, answer, cid)
        : error(404, 'not_found', 'The development data lists no lots for this part.', cid);
    }
    if (path === '/releases/preview' && method === 'POST') return preview(body, cid);
    if (path === '/releases' && method === 'POST')
      return keyed(request, path, body, cid, () => approve(body, cid));
    if (path === '/releases' && method === 'GET') {
      const newest = [...releases].reverse().map(withoutManifest);
      return json(
        200,
        { context: context(), items: newest, page: { limit: 50, nextCursor: null, total: releases.length } },
        cid,
      );
    }
    const pk = /^\/releases\/([^/]+)\/picks(?:\/([^/]+)\/undo)?$/.exec(path);
    if (pk) {
      const r = releases.find((x) => x.releaseId === decodeURIComponent(pk[1]));
      const lots = [...ref.partLots.values()].flat();
      const run = () => {
        const out = picks.route(r, pk[2] ? decodeURIComponent(pk[2]) : null, method, body, {
          at: iso(now()),
          productionStopped,
          lots,
          partName: (id) => names.get(id) ?? id,
          nextLot: (id) => nextLot(id, 1, null),
        });
        return 'error' in out
          ? error(out.error[0], out.error[1], out.error[2], cid, out.error[3])
          : json(200, { context: context(), ...out.body }, cid);
      };
      return method === 'POST' ? keyed(request, path, body, cid, run) : run();
    }
    const rel = /^\/releases\/([^/]+)(\/cancel|\/packing\/start|\/packing\/send)?$/.exec(path);
    if (rel) {
      const id = decodeURIComponent(rel[1]);
      const gen = /^rel-(\d+)-\d+$/.exec(id);
      if (gen && Number(gen[1]) < generation)
        return error(409, 'generation_ended', 'This release belongs to a workspace that was reset.', cid);
      if (!rel[2] && method === 'GET') {
        const r = releases.find((x) => x.releaseId === id);
        return r
          ? json(200, { context: context(), release: r }, cid)
          : error(404, 'not_found', 'No release has this id.', cid);
      }
      if (rel[2] === '/cancel' && method === 'POST')
        return keyed(request, path, body, cid, () => cancel(id, body, cid));
      if (rel[2] === '/packing/start' && method === 'POST')
        return keyed(request, path, body, cid, () => startPacking(id, cid));
      if (rel[2] === '/packing/send' && method === 'POST')
        return keyed(request, path, body, cid, () => sendPacking(id, cid));
    }
    const sp = /^\/shipments\/([^/]+)$/.exec(path);
    if (sp && method === 'GET') {
      const detail = shipmentDetail(decodeURIComponent(sp[1]));
      return detail
        ? json(200, detail, cid)
        : error(404, 'not_found', 'No supply shipment has this id in the data.', cid);
    }
    if (path === '/receipts/preview' && method === 'POST') return previewReceiptRoute(body, cid);
    if (path === '/receipts' && method === 'POST')
      return keyed(request, path, body, cid, () => recordReceiptRoute(body, cid));
    if (path === '/shortages' && method === 'GET')
      return json(
        200,
        {
          context: context(),
          items: boardNotReady > 0 ? [] : episodes.map(shortage),
          page: { limit: 50, nextCursor: null, total: boardNotReady > 0 ? 0 : episodes.length },
        },
        cid,
      );
    if (path === '/weather/status' && method === 'GET')
      return json(200, { ...weatherStatus(), context: context() }, cid);
    const wr = /^\/weather\/decisions\/([^/]+)\/retry$/.exec(path);
    if (wr && method === 'POST') {
      // An installation older than the retry route answers its address as it answers any unknown one.
      if (retryAnswer === 'missing')
        return error(404, 'not_found', 'Nothing by that name in this workspace.', cid);
      if (workspace !== 'base')
        return error(
          403,
          'read_only',
          'Read only on the demo: this decision belongs to the installation, not to your demo session.',
          cid,
        );
      const id = decodeURIComponent(wr[1]);
      return keyed(request, path, body, cid, () => retryHumidity(id, body, cid));
    }
    const wd = /^\/weather\/decisions\/([^/]+)\/decide$/.exec(path);
    if (wd && method === 'POST') {
      const id = decodeURIComponent(wd[1]);
      if (workspace !== 'base')
        return error(
          403,
          'read_only',
          'Read only on the demo: this decision belongs to the installation, not to your demo session.',
          cid,
        );
      if (id.startsWith('di-'))
        return error(400, 'bad_request', 'This address takes a humidity decision id.', cid);
      return keyed(request, path, body, cid, () => {
        if (id !== humidityDecision.decisionIssueId)
          return error(404, 'not_found', 'No humidity decision has this id in this workspace.', cid);
        if (humidityDecision.state === 'deciding' || humidityDecision.state === 'decided')
          return error(409, 'already_decided', 'This decision was already made.', cid);
        const optionId = (body as { optionId?: 'inspect' | 'dismiss' }).optionId ?? 'inspect';
        const comment = (body as { comment?: string }).comment ?? null;
        humidityDecision = {
          ...humidityDecision,
          state: 'deciding',
          chosen: { optionId, comment, decidedAt: iso(now()), choiceSource: 'panel' },
        };
        setTimeout(() => {
          humidityDecision = { ...humidityDecision, state: 'decided' };
        }, options.decisionMs ?? 1500);
        const op = operation('decision', { type: 'decision_issue', id }, cid);
        return json(202, { operation: op, context: context() }, cid);
      });
    }
    const held = /^\/product-held\/([^/]+)$/.exec(path);
    if (held && method === 'GET') {
      const group = decodeURIComponent(held[1]) as 'kpis' | 'issues' | 'tasks' | 'lots' | 'receipts';
      if (!['kpis', 'issues', 'tasks', 'lots', 'receipts'].includes(group))
        return error(
          404,
          'not_found',
          'There is no group by that name: the groups are kpis, issues, tasks, lots and receipts.',
          cid,
        );
      const fails = options.productHeld?.[group];
      if (fails === 'error') return error(500, 'server_error', 'Something went wrong on the server.', cid);
      const readFrom = {
        kpis: ['GET scbi/v1/kpi/definitions', 'GET scbi/v1/kpi/values/{name}'],
        issues: ['GET scdata/v1/issues/{uid}'],
        tasks: ['EnsLib_Workflow.TaskResponse'],
        lots: ['SC_Data.ProductInventory'],
        receipts: ['SC_Data.ProductInventory'],
      }[group];
      const answer: Record<string, unknown> = { group, readFrom, readAt: iso(now()), failure: null };
      // Refused issue reads still list each issue, with the record kept from an earlier read and no HTTP status, as
      // the route gives them.
      const keptIssues = group === 'issues' && fails === 'refused';
      if (fails) {
        answer.failure = { reason: fails, httpStatus: fails === 'refused' && !keptIssues ? 503 : null };
        if (!keptIssues) {
          answer[group] = null;
          return json(200, { ...answer, context: context() }, cid);
        }
      }
      const kpi = (name: string, issueKpi: boolean, value: number, base: number | null = null) => ({
        name,
        issueKpi,
        valueType: base === null ? 'raw' : 'percentage',
        read: true,
        value: base === null ? value : Math.ceil((value * 100) / base),
        rawValue: value,
        baseValue: base,
      });
      const waiting = episodes.filter(
        (e) => e.issueState !== 'decided' && e.issueState !== 'cancelled',
      ).length;
      if (group === 'receipts')
        answer.receipts = receiptsHeldOf(options.receiptsInProduct, workspace, receipts);
      if (group === 'kpis')
        answer.kpis = {
          items: [
            kpi('ContrastSupplierOnTimeRequested', false, 1381, 1667),
            kpi('ContrastSupplierOnTimeCommitted', false, 994, 1667),
            kpi('ContrastPartsShort', false, episodes.length),
            kpi('ContrastStockInsideWindow', false, 1200),
            kpi('ContrastDampHours', false, 11),
            kpi('ContrastDecisionRequired', true, waiting),
            kpi('ContrastDampSpell', true, 1),
          ],
        };
      if (group === 'issues') {
        const items = episodes.flatMap((e) => {
          const r = productRecordOf(e, null);
          if (!r || r.simulated) return [];
          return [
            {
              decisionIssueId: r.decisionIssueId,
              about: 'shortage',
              state: r.state,
              uid: r.productIssueUid,
              status: r.issue?.status ?? null,
              resolutionType: r.issue?.resolutionType ?? null,
              triggerType: r.issue ? 'KPI' : null,
              triggerObjectId: r.issue ? 'ContrastDecisionRequired' : null,
              impactedObjectType: r.issue?.impactedObjectType ?? null,
              impactedObjectId: r.issue?.impactedObjectId ?? null,
              processName: r.issue?.processName ?? null,
              analysisStatus: r.analysis?.status ?? null,
              workflowTaskId: r.task?.workflowTaskId ?? null,
              readAt: keptIssues ? iso(started) : r.readAt,
              answered: keptIssues ? false : r.answered,
            },
          ];
        });
        const simulated = episodes.filter((e) => productRecordOf(e, null)?.simulated).length;
        answer.issues = { items, more: 0, simulated };
      }
      if (group === 'tasks') {
        const list = taskList(workflowTasks(), now());
        answer.tasks = {
          items: [...list.items, ...list.recent].map((t) => ({
            taskId: t.taskId,
            kind: t.kind,
            // The product's own subject, without the key in brackets at its end, as the route gives it.
            title: t.subject.replace(/ \[[^\]]*\]$/, ''),
            state: t.state,
            open: t.open,
            role: t.role,
            answer: t.answer,
            userName: t.userName,
            createdAt: t.createdAt,
            completedAt: t.completedAt,
          })),
        };
      }
      if (group === 'lots') {
        const byLot = new Map<string, { productId: string; units: number }>();
        for (const r of releases.filter((x) => x.state === 'released'))
          for (const o of r.orders ?? [])
            for (const k of o.picks) {
              const l = byLot.get(k.lotId) ?? { productId: k.partId, units: 0 };
              l.units += k.quantity;
              byLot.set(k.lotId, l);
            }
        const items = [...byLot.entries()]
          .sort(([a], [b]) => a.localeCompare(b))
          .map(([uid, l]) => ({ uid, productId: l.productId, quantity: l.units, quantityReserved: l.units }));
        const units = items.reduce((n, l) => n + l.quantityReserved, 0);
        answer.lots =
          workspace === 'base'
            ? {
                mirrored: true,
                why: null,
                lots: items.length,
                units,
                items,
                more: 0,
                contrast: { lots: items.length, units },
              }
            : {
                mirrored: false,
                why: 'practice',
                lots: 0,
                units: 0,
                items: [],
                more: 0,
                contrast: { lots: items.length, units },
              };
      }
      return json(200, { ...answer, context: context() }, cid);
    }
    if (path === '/tasks' && method === 'GET')
      return json(200, { ...taskList(workflowTasks(), now()), context: context() }, cid);
    const tk = /^\/tasks\/([^/]+)$/.exec(path);
    if (tk && method === 'GET') {
      const task = workflowTasks().find((t) => t.taskId === decodeURIComponent(tk[1]));
      return task
        ? json(200, { task, context: context() }, cid)
        : error(404, 'not_found', 'There is no workflow task by that number in this workspace.', cid);
    }
    // The deliveries tried in Scenario Analysis: off unless the options turn them on.
    const sco = /^\/shortages\/([^/]+)\/sco-runs(\/latest)?$/.exec(path);
    if (sco && (method === 'GET') === !!sco[2]) {
      const e = episodes.find((x) => x.episodeId === decodeURIComponent(sco[1]));
      if (!e) return error(404, 'not_found', 'No shortage has this id in this workspace.', cid);
      if (method === 'GET')
        return json(
          200,
          scoRuns
            ? scoRuns.answer(detail(e))
            : {
                context: context(),
                state: 'off',
                stale: false,
                staleReason: null,
                untouched: true,
                canStart: false,
                cannotStart: 'off',
                productAnswered: true,
                run: null,
                baseRun: null,
              },
          cid,
        );
      return keyed(request, path, body, cid, () => {
        if (!scoRuns)
          return error(503, 'not_ready', 'Contrast is not ready yet.', cid, {
            failedChecks: ['scenario_template'],
          });
        const r = scoRuns.start(detail(e), body as { shipmentIds?: unknown });
        return r.status === 202
          ? json(202, r.body, cid)
          : error(
              r.status,
              r.code!,
              r.message!,
              cid,
              undefined,
              r.retryAfter ? { 'Retry-After': String(r.retryAfter) } : {},
            );
      });
    }
    const sh = /^\/shortages\/([^/]+)(\/analyse|\/decide|\/retry|\/product-record|\/packs)?$/.exec(path);
    if (sh) {
      // An installation older than the retry route answers its address as it answers any unknown one.
      if (sh[2] === '/retry' && retryAnswer === 'missing')
        return error(404, 'not_found', 'Nothing by that name in this workspace.', cid);
      const e = episodes.find((x) => x.episodeId === decodeURIComponent(sh[1]));
      if (!e) return error(404, 'not_found', 'No shortage has this id in this workspace.', cid);
      if (sh[2] === '/retry' && method === 'POST')
        return keyed(request, path, body, cid, () => retry(e, body, cid));
      if (!sh[2] && method === 'GET') return json(200, detail(e), cid);
      if (sh[2] === '/packs' && method === 'GET') {
        const reply = packsReply(
          url.searchParams,
          context(),
          new Set(receipts.map((r) => r.view.shipmentId)),
        );
        return reply.status === 200
          ? json(200, reply.body, cid)
          : error(reply.status, reply.code, reply.message, cid, reply.details);
      }
      if (sh[2] === '/product-record' && method === 'GET') {
        const asked = url.searchParams.get('decisionIssueId');
        if (asked !== null && !/^di-[0-9]+-PART[0-9]{3}-[0-9]+-r[0-9]+$/.test(asked))
          return error(400, 'bad_request', 'decisionIssueId is not a decision issue id.', cid);
        const record = productRecordOf(e, asked);
        return record
          ? json(200, record, cid)
          : error(404, 'not_found', 'No decision issue of this shortage has this id in this workspace.', cid);
      }
      if (method === 'POST' && !request.headers.get('Idempotency-Key'))
        return error(400, 'idempotency_key_required', 'This change needs an Idempotency-Key header.', cid);
      if (sh[2] === '/decide' && method === 'POST') return decide(e, body, cid);
      if (sh[2] === '/analyse' && method === 'POST') {
        analyses.set(e.episodeId, (analyses.get(e.episodeId) ?? 0) + 1);
        // The first analysis asked writes the issue in raising; the clock then moves it on.
        if (noIssue.delete(e.episodeId)) {
          e.issueState = 'raising';
          e.stateSince = now();
          e.raisedAt = null;
          e.analysedAt = null;
          revision += 1;
        }
      }
      if (sh[2] === '/analyse' && method === 'POST')
        return json(
          202,
          {
            operation: operation('analysis', { type: 'shortage', id: e.episodeId }, cid),
            context: context(),
          },
          cid,
        );
    }
    // POST /tasks/{taskId}/inspected: "Mark inspected" on an inspection task's page, in the base workspace only.
    const inspected = /^\/tasks\/([^/]+)\/inspected$/.exec(path);
    if (inspected && method === 'POST') {
      if (workspace !== 'base')
        return error(
          403,
          'read_only',
          'Read only on the demo: this task belongs to the installation, not to your demo session.',
          cid,
        );
      return keyed(request, path, body, cid, () => {
        const task = workflowTasks().find((t) => t.taskId === decodeURIComponent(inspected[1]));
        if (!task || task.kind !== 'inspection' || task.belongsTo.type !== 'humidity_decision')
          return error(
            404,
            'not_found',
            'There is no inspection task by that number in this workspace.',
            cid,
          );
        if (!task.open)
          return error(
            409,
            'invalid_state',
            `Task ${task.taskId} is already answered${task.answer ? ` ${task.answer}` : ''} in Supply Chain Orchestrator.`,
            cid,
          );
        inspections.mark(task.belongsTo.decisionIssueId, now());
        const after = workflowTasks().find((t) => t.taskId === task.taskId) ?? task;
        return json(200, { task: after, context: context() }, cid);
      });
    }
    return error(404, 'not_found', 'No route has this address.', cid);
  }

  // The guide's sixth step already taken: every ready order due now released, as one release.
  if (options.startReleased) {
    preview({ selection: 'due_now' }, 'c-000000000000000000000000');
    approve({ previewToken: `pv-${generation}-1` }, 'c-000000000000000000000000');
  }

  return {
    handle,
    rows,
    summary: () => summary(rows()),
    orderEvidence,
    partEvidence,
    reference: ref,
    /** How many times an analysis of this shortage was asked for. */
    analysesOf: (episodeId: string) => analyses.get(episodeId) ?? 0,
    /** Makes GET /board answer this error until it is called again with null. */
    failBoard(failure: BoardFailure | null) {
      boardFailure = failure;
    },
    /**
     * Moves a release's packing task on, as the product's task list would: `open` once the task exists, `started` once
     * someone takes it, which also stamps the time packing started.
     */
    setPacking(releaseId: string, state: 'open' | 'started' | 'failed', workflowTaskId: string | null) {
      const r = releases.find((x) => x.releaseId === releaseId);
      if (!r) throw new Error(`No release ${releaseId}`);
      r.packingTask = {
        ...r.packingTask,
        state,
        workflowTaskId,
        workflowTask: productTaskOf(releaseId, workflowTaskId, state),
      };
      r.packingStartedAt = state === 'started' ? iso(now()) : null;
      revision += 1;
    },
    /** Stops or runs the production: while it is stopped, a packing start answers 503 production_stopped. */
    stopProduction(stopped: boolean) {
      productionStopped = stopped;
    },
    /** Lets the workspace expire: every route then answers 410 until the page asks for a workspace again. */
    expire() {
      expired = true;
    },
    /** Makes every approval answer 409 stale_preview with these changes, until it is called again with null. */
    staleApproval(changes: PreviewChange[] | null) {
      staleChanges = changes;
    },
    /**
     * A packing start that reaches a release after it was cancelled: the release stays cancelled, and the refusal is
     * in the audit record with the time the start was made.
     */
    latePackingStart(releaseId: string, at = now()) {
      const r = releases.find((x) => x.releaseId === releaseId);
      if (!r || r.state !== 'cancelled') throw new Error(`No cancelled release ${releaseId}`);
      record(
        'late_work_refused',
        { type: 'packing_task', id: r.packingTask.packingTaskId },
        { kind: 'packing_started', releaseId, generation, reason: 'cancelled' },
        'c-000000000000000000000000',
        at,
      );
    },
    /** The workspace's audit record, newest first. */
    audit: () => [...audit],
    /**
     * The evidence changes under the shortage's decision issue, as a move of the planning date would: the first issue
     * is replaced, and a second one is raised by Contrast through the issue API. With no id, the first shortage's.
     */
    supersede(episodeId?: string) {
      const e = episodeId === undefined ? episodes[0] : episodes.find((x) => x.episodeId === episodeId);
      if (!e) throw new Error(`No shortage ${episodeId ?? ''}`);
      e.revision += 1;
      e.route = 'api';
      e.issueState = 'raising';
      e.stateSince = now();
      e.raisedAt = null;
      e.analysedAt = null;
      e.chosen = null;
      e.decisionOperation = null;
      e.retryOperation = null;
      revision += 1;
    },
    /** The operation with this id, as the operation route would answer it, after the clock has moved it on. */
    operation(operationId: string) {
      tick();
      return ops.get(operationId) ?? null;
    },
  };
}

export type MockApi = ReturnType<typeof createMockApi>;

/**
 * As an installation answers GET /workspace: the worklist's own sign-in on a local install whose worklist is linked,
 * and never on the demo.
 */
function worklistSignInOf(workspace: string, options: MockOptions) {
  return workspace === 'base' && options.worklist && options.worklistPassword
    ? { worklistSignIn: { userName: 'contrast_worklist', password: options.worklistPassword } }
    : {};
}

/**
 * The picks of the mock's releases, as POST /releases/{releaseId}/picks, GET /releases/{releaseId}/picks and
 * POST /releases/{releaseId}/picks/{pickId}/undo answer them: the instance's rule on the release's own lines, the
 * lots of the development data and the mock's next-lot answer. A pick changes nothing else.
 */
export function createMockPicks() {
  type Row = {
    pickId: string;
    releaseId: string;
    orderId: string;
    lotId: string;
    partId: string;
    quantity: number;
    state: 'picked' | 'undone';
    source: 'page' | 'api';
    pickedAt: string;
    undoneAt: string | null;
  };
  type Line = {
    position: number;
    orderId: string;
    customerName: string;
    partId: string;
    lotId: string;
    quantity: number;
    expiry: string;
  };
  type Lot = { lotId: string; partId: string; expiry: string | null; status: string };
  type Use = {
    at: string;
    productionStopped: boolean;
    lots: { lotId: string; partId: string }[];
    partName: (partId: string) => string;
    nextLot: (partId: string) => {
      candidates: Lot[];
      skipped: Lot[];
      boundary: string;
      shipDate: string;
      shelfLifeDays: number;
    } | null;
  };
  type Out = { body: object } | { error: [number, string, string, object?] };
  const rows: Row[] = [];
  let n = 0;
  /** The sessions of the message trace, one per scan or undo. */
  let session = 1186;
  const trace = () => {
    session += 1;
    return {
      sessionId: session,
      href: `/csp/sc/EnsPortal.VisualTrace.zen?SESSIONID=${session}&$NAMESPACE=SC`,
    };
  };
  /** Lots outside the release whose scan is refused, chosen as the instance chooses them. */
  const tryRefused = (r: Release, use: Use) => {
    const lines = linesOf(r);
    const inRelease = new Set(lines.map((l) => l.lotId));
    const first = new Map<string, Line>();
    const left = new Map<string, number>();
    for (const l of lines) {
      if (standing(r, l)) continue;
      const f = first.get(l.partId);
      if (!f || f.expiry > l.expiry) first.set(l.partId, l);
      left.set(`${l.partId} ${l.lotId}`, (left.get(`${l.partId} ${l.lotId}`) ?? 0) + 1);
    }
    const parts = [...first.keys()]
      .map((p) => ({ p, k: left.get(`${p} ${first.get(p)!.lotId}`) ?? 0 }))
      .sort((a, b) => b.k - a.k || a.p.localeCompare(b.p))
      .slice(0, 4);
    const out: { later?: object; noship?: object } = {};
    for (const { p } of parts) {
      const next = use.nextLot(p);
      for (const [list, lots] of [
        ['candidates', next?.candidates ?? []],
        ['skipped', next?.skipped ?? []],
      ] as const) {
        for (const lot of lots) {
          if (inRelease.has(lot.lotId)) continue;
          const expiry = lot.expiry ? lot.expiry.slice(0, 10) : null;
          const view = (reason: string) => ({
            code: `${r.releaseId} ${p} ${lot.lotId}`,
            lotId: lot.lotId,
            partId: p,
            partName: use.partName(p),
            expiry,
            reason,
          });
          if (lot.status === 'expired' || lot.status === 'shelf_life_too_short')
            out.noship ??= view('may_not_ship');
          else if (list === 'candidates' && expiry !== null && expiry > first.get(p)!.expiry)
            out.later ??= view('earlier_lot_first');
        }
      }
      if (out.later && out.noship) break;
    }
    return [out.later, out.noship].filter(Boolean);
  };

  const linesOf = (r: Release): Line[] =>
    [...(r.orders ?? [])]
      .sort((a, b) => a.position - b.position)
      .flatMap((o) =>
        o.picks.map((k) => ({
          position: o.position,
          orderId: o.orderId,
          customerName: o.customerName,
          partId: k.partId,
          lotId: k.lotId,
          quantity: k.quantity,
          expiry: k.expiry.slice(0, 10),
        })),
      );
  const standing = (r: Release, l: Line) =>
    rows.find(
      (x) =>
        x.releaseId === r.releaseId && x.orderId === l.orderId && x.lotId === l.lotId && x.state === 'picked',
    );
  const view = (row: Row, lines: Line[], use: Use) => {
    const l = lines.find((x) => x.orderId === row.orderId && x.lotId === row.lotId);
    return {
      ...row,
      position: l?.position ?? null,
      customerName: l?.customerName ?? null,
      partName: use.partName(row.partId),
    };
  };
  const answer = (
    r: Release,
    result: string,
    reason: string | null,
    message: string,
    row: Row | null,
    use: Use,
    extra: object = {},
  ) => {
    const lines = linesOf(r);
    const of = (orderId?: string) => lines.filter((l) => orderId === undefined || l.orderId === orderId);
    const done = (ls: Line[]) => ls.filter((l) => standing(r, l)).length;
    return {
      result,
      reason,
      message,
      pick: row ? view(row, lines, use) : null,
      order: row
        ? {
            orderId: row.orderId,
            position: lines.find((l) => l.orderId === row.orderId)?.position ?? 0,
            lines: of(row.orderId).length,
            picked: done(of(row.orderId)),
          }
        : null,
      release: { lines: lines.length, picked: done(lines) },
      lot: null,
      useLot: null,
      rule: null,
      trace: trace(),
      ...extra,
    };
  };
  const lotView = (
    lotId: string,
    partId: string,
    use: Use,
    expiry: string | null,
    status: string | null = null,
  ) => ({
    lotId,
    partId,
    partName: use.partName(partId),
    expiry,
    status,
  });

  function scan(r: Release, code: string, source: 'page' | 'api', use: Use): object {
    const lines = linesOf(r);
    const words = code.trim().split(/\s+/);
    let typed = code.trim();
    if (words.length === 3) {
      if (words[0] !== r.releaseId)
        return answer(
          r,
          'refused',
          'another_release',
          `Not picked. This code is from release ${words[0]}'s list.`,
          null,
          use,
        );
      typed = words[2];
    }
    typed = typed.toLowerCase();
    const found = new Map<string, string>();
    for (const l of lines) if (l.lotId.toLowerCase().startsWith(typed)) found.set(l.lotId, l.partId);
    for (const l of use.lots) if (l.lotId.toLowerCase().startsWith(typed)) found.set(l.lotId, l.partId);
    if (found.size === 0)
      return answer(
        r,
        'refused',
        'unknown_code',
        `Not picked. No lot ${typed} is known. Type the lot as the Lot column shows it.`,
        null,
        use,
      );
    if (found.size > 1)
      return answer(
        r,
        'refused',
        'ambiguous_code',
        `Not picked. More than one lot starts with ${typed}. Type the whole lot.`,
        null,
        use,
      );
    const [lotId, partId] = [...found][0];
    const ofLot = lines.filter((l) => l.lotId === lotId);
    const first = ofLot.find((l) => !standing(r, l));
    if (first) {
      let row = rows.find(
        (x) => x.releaseId === r.releaseId && x.orderId === first.orderId && x.lotId === lotId,
      );
      if (!row) {
        n += 1;
        row = {
          pickId: `pi-${n}`,
          releaseId: r.releaseId,
          orderId: first.orderId,
          lotId,
          partId,
          quantity: first.quantity,
          state: 'picked',
          source,
          pickedAt: use.at,
          undoneAt: null,
        };
        rows.push(row);
      }
      Object.assign(row, { state: 'picked', source, pickedAt: use.at, undoneAt: null });
      return answer(r, 'picked', null, `Picked ${first.quantity} from lot ${lotId.slice(0, 8)}.`, row, use);
    }
    if (ofLot.length > 0)
      return answer(
        r,
        'refused',
        'already_picked',
        `Not picked. Every line that takes from lot ${lotId.slice(0, 8)} is picked.`,
        null,
        use,
        {
          lot: lotView(lotId, partId, use, ofLot[0].expiry),
        },
      );
    if (!lines.some((l) => l.partId === partId))
      return answer(
        r,
        'refused',
        'part_not_in_release',
        `Not picked. No line of this release takes ${use.partName(partId)}.`,
        null,
        use,
        {
          lot: lotView(lotId, partId, use, null),
        },
      );
    const next = use.nextLot(partId);
    const lot = [...(next?.candidates ?? []), ...(next?.skipped ?? [])].find((x) => x.lotId === lotId);
    const expiry = lot?.expiry ? lot.expiry.slice(0, 10) : null;
    const rule = next
      ? {
          shipDate: next.shipDate.slice(0, 10),
          boundary: next.boundary.slice(0, 10),
          shelfLifeDays: next.shelfLifeDays,
          shelfLifeLastDay: 'too_soon',
        }
      : null;
    if (lot && (lot.status === 'expired' || lot.status === 'shelf_life_too_short'))
      return answer(
        r,
        'refused',
        'may_not_ship',
        `Not picked. Lot ${lotId.slice(0, 8)} may not ship.`,
        null,
        use,
        {
          lot: lotView(lotId, partId, use, expiry, lot.status),
          rule,
        },
      );
    const left = lines
      .filter((l) => l.partId === partId && !standing(r, l))
      .sort((a, b) => a.expiry.localeCompare(b.expiry));
    if (left.length > 0 && expiry !== null && expiry > left[0].expiry)
      return answer(
        r,
        'refused',
        'earlier_lot_first',
        `Not picked. Use lot ${left[0].lotId.slice(0, 8)} first.`,
        null,
        use,
        {
          lot: lotView(lotId, partId, use, expiry, lot?.status ?? null),
          useLot: lotView(left[0].lotId, partId, use, left[0].expiry),
          rule,
        },
      );
    return answer(
      r,
      'refused',
      'not_in_release',
      `Not picked. Lot ${lotId.slice(0, 8)} is not in this release.`,
      null,
      use,
      {
        lot: lotView(lotId, partId, use, expiry, lot?.status ?? null),
      },
    );
  }

  return {
    route(r: Release | undefined, pickId: string | null, method: string, body: unknown, use: Use): Out {
      if (!r) return { error: [404, 'not_found', 'There is no release by that name in this workspace.'] };
      if (method === 'GET' && pickId === null) {
        const lines = linesOf(r);
        const orders = [...new Set(lines.map((l) => l.orderId))].map((orderId) => {
          const ls = lines.filter((l) => l.orderId === orderId);
          return {
            orderId,
            position: ls[0].position,
            lines: ls.length,
            picked: ls.filter((l) => standing(r, l)).length,
          };
        });
        return {
          body: {
            releaseId: r.releaseId,
            lines: lines.length,
            picked: lines.filter((l) => standing(r, l)).length,
            orders,
            picks: rows.filter((x) => x.releaseId === r.releaseId).map((x) => view(x, lines, use)),
            tryRefused: tryRefused(r, use),
          },
        };
      }
      if (method !== 'POST') return { error: [405, 'method_not_allowed', 'This call takes POST.'] };
      if (use.productionStopped)
        return { error: [503, 'production_stopped', 'The production is stopped; try again once it runs.'] };
      if (r.state === 'cancelled')
        return {
          error: [
            409,
            'invalid_state',
            'This release was cancelled, so nothing on its list can be picked.',
            { state: 'cancelled', allowed: ['released'] },
          ],
        };
      if (pickId !== null) {
        const row = rows.find((x) => x.releaseId === r.releaseId && x.pickId === pickId);
        if (!row) return { error: [404, 'not_found', "There is no pick by that id on this release's list."] };
        if (row.state === 'undone')
          return {
            body: answer(r, 'refused', 'not_picked', 'Not undone: this pick was undone already.', row, use),
          };
        Object.assign(row, { state: 'undone', undoneAt: use.at });
        return { body: answer(r, 'undone', null, `Pick undone: lot ${row.lotId.slice(0, 8)}.`, row, use) };
      }
      const b = (body ?? {}) as { code?: unknown; source?: unknown };
      if (typeof b.code !== 'string' || b.code.trim() === '')
        return { error: [400, 'bad_request', 'The code is missing.', { field: 'code', reason: 'missing' }] };
      return { body: scan(r, b.code, b.source === 'page' ? 'page' : 'api', use) };
    },
  };
}

/** The board's nextLot, as the plan stores it: the ingredient, and the lot its next-lot answer takes first. */
export interface BoardNextLot {
  partId: string;
  partName: string;
  lotId: string | null;
  expiry: string | null;
}

/**
 * The board's nextLot from the mock's own answer to GET /lots/next for one unit of the example ingredient on the
 * planning date: its first lot, or null lot and expiry where no lot may ship; null where there is no answer.
 */
export function boardNextLot(answer: NextLotResponse | null): BoardNextLot | null {
  if (!answer) return null;
  return {
    partId: answer.partId,
    partName: answer.partName,
    lotId: answer.lot?.lotId ?? null,
    expiry: answer.lot?.expiry ?? null,
  };
}

/** links.lotApiExample for the option lotExample: the call for one unit of that ingredient, '' when none is named. */
export const lotApiExampleOf = (partId = ''): string =>
  partId ? `/contrast/api/v1/lots/next?part=${partId}&quantity=1` : '';
