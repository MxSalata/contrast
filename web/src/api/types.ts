// The API's types under the names the API description gives them, read from schema.ts, which npm run api:types writes
// from docs/api/openapi.yaml.
import type { components } from './schema';

type S = components['schemas'];

export type Context = S['Context'];
export type WorkspaceCreated = S['WorkspaceCreated'];
export type Ready = S['Ready'];
export type WorkspaceInfo = S['WorkspaceInfo'];
export type BoardResponse = S['BoardResponse'];
export type BoardSummary = S['BoardSummary'];
export type BoardRow = S['BoardRow'];
export type Figure = S['Figure'];
export type SupplierLateList = S['SupplierLateList'];
export type SupplierLate = S['SupplierLate'];
export type RunOut = S['RunOut'];
export type Pick = S['Pick'];
export type OrderEvidence = S['OrderEvidence'];
export type PartEvidence = S['PartEvidence'];
export type Blocker = S['Blocker'];
export type Shortage = S['Shortage'];
export type ShortageList = S['ShortageList'];
export type ShortageDetail = S['ShortageDetail'];
export type DecisionIssue = S['DecisionIssue'];
export type ProductRecord = S['ProductRecord'];
export type ProductSteps = S['ProductSteps'];
export type ProductStepState = S['ProductStepState'];
export type Option = S['Option'];
export type Proposal = S['Proposal'];
export type InboundView = S['InboundView'];
export type ShortagePacks = S['ShortagePacks'];
export type PacksStep = S['PacksStep'];
export type PacksAt = S['PacksAt'];
export type ConditionalEffect = S['ConditionalEffect'];
export type SupplierRecord = S['SupplierRecord'];
export type Percent = S['Percent'];
export type LotView = S['LotView'];
export type LotResult = S['LotResult'];
export type NextLotResponse = S['NextLotResponse'];
export type GroupCounts = S['GroupCounts'];
export type Operation = S['Operation'];
export type OperationEnvelope = S['OperationEnvelope'];
export type PreviewRequest = S['PreviewRequest'];
export type PreviewResponse = S['PreviewResponse'];
export type ReleaseCreated = S['ReleaseCreated'];
export type ReleaseList = S['ReleaseList'];
export type ReleaseEnvelope = S['ReleaseEnvelope'];
export type Release = S['Release'];
export type Totals = S['Totals'];
export type PartTotal = S['PartTotal'];
export type ManifestOrder = S['ManifestOrder'];
export type ManifestLine = S['ManifestLine'];
export type PackingTask = S['PackingTask'];
export type CancelRequest = S['CancelRequest'];
export type ResetResponse = S['ResetResponse'];
export type RefreshResponse = S['RefreshResponse'];
export type AuditEvent = S['AuditEvent'];
export type AuditList = S['AuditList'];
export type ImportReportEnvelope = S['ImportReportEnvelope'];
export type DecideRequest = S['DecideRequest'];
export type ErrorBody = S['Error'];
export type WeatherStatus = S['WeatherStatus'];
export type WeatherStatusEnvelope = S['WeatherStatusEnvelope'];
export type HumidityDecision = S['HumidityDecision'];
export type HumidityDecideRequest = S['HumidityDecideRequest'];
// A dock receipt: the shipment's read for the form, the preview of what recording it would change, and the record.
export type ShipmentDetail = S['ShipmentDetail'];
export type ShipmentLine = ShipmentDetail['lines'][number];
export type ReceiptGuide = S['ReceiptGuide'];
export type ReceiptRequest = S['ReceiptRequest'];
export type ReceiptLineRequest = ReceiptRequest['lines'][number];
export type ReceiptPreview = S['ReceiptPreview'];
export type ReceiptPreviewLine = S['ReceiptPreviewLine'];
export type ReceiptChange = S['ReceiptChange'];
export type ReceiptShortPart = S['ReceiptShortPart'];
export type ReceiptView = S['ReceiptView'];
export type ReceiptEnvelope = S['ReceiptEnvelope'];
export type OrderList = S['OrderList'];
export type FailureCause = S['FailureCause'];
export type OrderRef = S['OrderRef'];
export type PartRef = S['PartRef'];
export type LostByPart = S['LostByPart'];
export type Counts = S['Counts'];
// The product's own workflow tasks for the workspace, as GET /tasks and GET /tasks/{taskId} give them.
export type Task = S['Task'];
export type TaskKind = Task['kind'];
export type TaskList = S['TaskList'];
export type TaskEnvelope = S['TaskEnvelope'];

export type OrderState = S['OrderState'];
export type BlockerCause = S['BlockerCause'];
export type NextAction = S['NextAction'];
export type OptionId = S['OptionId'];
export type DecisionIssueState = S['DecisionIssueState'];
export type EpisodeState = S['EpisodeState'];
export type FallbackReason = S['FallbackReason'];
// A proposal as the page reads it: the reasons the analysis gives (`lines`, each with the facts it rests on), the
// provider and model that made it, and the Rules mode reason of a model whose price is not listed. The three
// fields and the reason wait for the analysis route's description; until then they are optional here, so an answer
// without them still reads.
export type ProposalReason = FallbackReason | 'model_not_priced';
export type ProposalLine = { text: string; factIds: string[] };
export type ProposalNow = Omit<Proposal, 'fallbackReason' | 'lines' | 'provider' | 'model'> & {
  fallbackReason: ProposalReason | null;
  lines?: ProposalLine[];
  provider?: string | null;
  model?: string | null;
};
// What the orders an effect leaves short become short of, one entry per ingredient: `lostByPart` on `whatItFrees`,
// null when the effect was not worked out. The field waits for the API description of the shortage, order and part
// routes; until then it is optional here, so an answer without it still reads, and the page then names no ingredient.
export type LostPart = { partId: string; partName: string | null; orders: number; baskets: number };
export type EffectNow = ConditionalEffect & { lostByPart?: LostPart[] | null };
/** The list of what an effect's losing orders become short of, or null when the answer does not carry it. */
export const lostByPartOf = (e: ConditionalEffect): LostPart[] | null => (e as EffectNow).lostByPart ?? null;
// Where the product's issue and its analysis can be opened: `issueUrl` (the issue in Issue Management) and
// `analysisUrl` (the analysis in the production's trace) on the decision issue wait for the API description of the
// shortage routes; until then they are optional here, and a step without its address is plain text.
export type DecisionIssueNow = DecisionIssue & {
  issueUrl?: string | null;
  analysisUrl?: string | null;
};
/** When the issue was raised in the product and when its analysis finished, each null until that step is done. */
export const issueTimesOf = (i: DecisionIssue): { raisedAt: string | null; analysedAt: string | null } => ({
  raisedAt: i.productSteps.raise.at,
  analysedAt: i.productSteps.analyse.at,
});
/**
 * Where each of the product's records for a decision issue can be opened, and the name of the process that analysed
 * it, from the issue's steps once that process has called Contrast.
 */
export const productRecordsOf = (
  i: DecisionIssue,
): { issueUrl: string | null; analysisUrl: string | null; analysisProcess: string | null } => ({
  issueUrl: (i as DecisionIssueNow).issueUrl ?? null,
  analysisUrl: (i as DecisionIssueNow).analysisUrl ?? null,
  analysisProcess: i.productSteps.analyse.processName,
});
// "Try again" on a decision that failed: POST /shortages/{episodeId}/retry takes the decision issue and its evidence
// revision and answers 202 with an operation, as the decide route does.
export type RetryRequest = S['RetryRequest'];
// "Try again" on a failed humidity decision: POST /weather/decisions/{decisionIssueId}/retry, the same answer.
export type HumidityRetryRequest = S['HumidityRetryRequest'];
export type DueGroup = S['DueGroup'];
export type ReleaseState = S['ReleaseState'];
export type PackingState = S['PackingState'];
export type OperationState = S['OperationState'];
export type AuditType = S['AuditType'];

/** The import check report, as the import report route gives it. */
export type ImportReport = ImportReportEnvelope['report'];

/**
 * What the packing start answers: an operation to follow (202), or the release itself when the installation records
 * packing in its own table (200).
 */
export type PackingStartAnswer = OperationEnvelope | ReleaseEnvelope;

/** One part of an order's remaining demand, as GET /orders/{orderId}/evidence gives it. */
export type EvidencePart = OrderEvidence['parts'][number];
/** One basket line of an order, as GET /orders/{orderId}/evidence gives it. */
export type EvidenceLine = OrderEvidence['lines'][number];

/** The four tabs of the board, as the `tab` parameter of GET /board names them. */
export type BoardTab = keyof BoardResponse['tabs'];

/** One ingredient as the page names it: its id and its name. */
export type Ingredient = { partId: string; partName: string };
// The workspace with every ingredient of the supplied data, for the next lot's choice of ingredient: `parts` waits for
// the workspace route's description; until then it is optional here, and the page then offers the ingredients the
// answers it holds already name.
export type WorkspaceInfoNow = WorkspaceInfo & { parts?: Ingredient[] };

/**
 * What the installation was built from, as both health answers carry it (`build`): the commit and the tag its image's
 * build recorded, each null when it was not recorded, and the sentence that says so.
 */
export type BuildMark = S['Build'];
/** The readiness answer, which carries what the installation was built from (`build`). */
export type ReadyWithBuild = Ready;

/** The other reading's lots in a next-lot answer, and the two readings of the shelf life's last day side by side. */
export type OtherReadingLots = S['OtherReadingLots'];
export type LastDayReadingsResponse = S['LastDayReadingsResponse'];
export type DayAheadResponse = S['DayAheadResponse'];
export type LastDayCounts = S['LastDayCounts'];
export type LastDayLot = S['LastDayLot'];

// One supplier's record behind its row of the list of late deliveries (GET /suppliers/{supplierId}/deliveries), and one
// shipment of it.
export type SupplierDeliveries = S['SupplierDeliveries'];
export type SupplierShipment = S['SupplierShipment'];

// What Supply Chain Orchestrator holds now of the workspace's work, one group at a time (GET /product-held/{group}),
// and the rows of each group.
export type ProductHeld = S['ProductHeld'];
export type ProductHeldGroup = ProductHeld['group'];
export type ProductHeldKpi = NonNullable<ProductHeld['kpis']>['items'][number];
export type ProductHeldIssue = NonNullable<ProductHeld['issues']>['items'][number];
export type ProductHeldTask = NonNullable<ProductHeld['tasks']>['items'][number];
export type ProductHeldLot = NonNullable<ProductHeld['lots']>['items'][number];

// One line of an expected shipment with the purchase order it belongs to (InboundView.lines[].purchaseOrderId), null
// where the data names none. The page reads it through this type until the generated types carry the field.
export type InboundLineWithOrder = InboundView['lines'][number] & { purchaseOrderId?: string | null };

// A run of the shortage's deliveries in Supply Chain Orchestrator's Scenario Analysis (POST /shortages/{episodeId}/sco-runs
// and GET /shortages/{episodeId}/sco-runs/latest give the same answer), with its rows: one per delivery tried, then
// the snapshot that received neither.
export type ScoRunRequest = S['ScoRunRequest'];
export type ScoRunAnswer = S['ScoRunAnswer'];
export type ScoRun = S['ScoRun'];
export type ScoRunRow = S['ScoRunRow'];
export type ScoFigures = S['ScoFigures'];
export type ScoReceivedLot = S['ScoReceivedLot'];
export type ScoDifference = S['ScoDifference'];
export type ScoFailure = S['ScoFailure'];
