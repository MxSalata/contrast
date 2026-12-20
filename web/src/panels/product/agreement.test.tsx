import { screen } from '@testing-library/react';
import { describe, expect, it } from 'vitest';
import type { ProductHeldIssue, ProductHeldKpi, ProductHeldTask, ShortageList, TaskList } from '@/api/types';
import { renderUi } from '@/test/render';
import { agreement, issueAgreement, kpiAgreement, taskAgreement } from './agreement';
import { AgreementLine } from './ProductHeldWindow';
import * as P from './words';

const PRODUCT_AT = '2026-12-11T15:41:07Z';
const PAGE_AT = '2026-12-11T15:41:05Z';

const kpi = (name: string, value: number | null, read = true): ProductHeldKpi => ({
  name,
  issueKpi: name === 'ContrastDecisionRequired',
  valueType: 'raw',
  read,
  value,
  rawValue: value,
  baseValue: null,
});

type Shortage = ShortageList['items'][number];
/** A shortage as the page's list holds it: only the fields the comparisons read are set. */
const shortage = (
  state: Shortage['state'],
  decisionRequired: boolean,
  decision: { id: string; state: string } | null = null,
): Shortage =>
  ({
    state,
    decisionRequired,
    decisionIssue: decision ? { decisionIssueId: decision.id, state: decision.state } : null,
  }) as unknown as Shortage;
const list = (items: Shortage[], nextCursor: string | null = null): ShortageList =>
  ({ items, page: { limit: 50, nextCursor, total: items.length } }) as unknown as ShortageList;

const issue = (over: Partial<ProductHeldIssue> = {}): ProductHeldIssue => ({
  decisionIssueId: 'di-1-PART001-1-r1',
  about: 'shortage',
  state: 'awaiting_decision',
  uid: 'U-1',
  status: 'workflow',
  resolutionType: null,
  triggerType: 'KPI',
  triggerObjectId: 'ContrastDecisionRequired',
  impactedObjectType: 'Product',
  impactedObjectId: 'PART001',
  processName: 'Contrast.BP.ShortageAnalysis',
  analysisStatus: 'workflow',
  workflowTaskId: '8',
  readAt: PRODUCT_AT,
  answered: true,
  ...over,
});

const task = (over: Partial<ProductHeldTask> = {}): ProductHeldTask => ({
  taskId: '8',
  kind: 'shortage_decision',
  title: 'Candy canes short: decide what to do',
  state: 'Unassigned',
  open: true,
  role: 'ContrastDecisions',
  answer: null,
  userName: null,
  createdAt: '2026-12-11T15:40:00Z',
  completedAt: null,
  ...over,
});
type PageTask = TaskList['items'][number];
const tasks = (items: Partial<PageTask>[], recent: Partial<PageTask>[] = []): TaskList =>
  ({ items, recent }) as unknown as TaskList;

describe('whether two values agree', () => {
  it('agrees only where both values are given and equal, and gives both with their times where they differ', () => {
    expect(agreement({ value: '3', at: PAGE_AT }, { value: '3', at: PRODUCT_AT })).toEqual({
      kind: 'agrees',
    });
    expect(agreement({ value: '3', at: PAGE_AT }, { value: '2', at: PRODUCT_AT })).toEqual({
      kind: 'differs',
      page: { value: '3', at: PAGE_AT },
      product: { value: '2', at: PRODUCT_AT },
    });
    expect(agreement(null, { value: '2', at: PRODUCT_AT })).toBeNull();
    expect(agreement({ value: '3', at: PAGE_AT }, null)).toBeNull();
  });
});

describe("a KPI beside the page's count of the shortages", () => {
  const shown = list([
    shortage('decision_required', true),
    shortage('action_outstanding', false),
    shortage('resolved', false),
  ]);
  it('counts the open shortages for the parts short, and those waiting for a choice for the decisions', () => {
    expect(kpiAgreement(kpi('ContrastPartsShort', 2), PRODUCT_AT, shown, PAGE_AT, false)).toEqual({
      kind: 'agrees',
    });
    expect(kpiAgreement(kpi('ContrastDecisionRequired', 1), PRODUCT_AT, shown, PAGE_AT, false)).toEqual({
      kind: 'agrees',
    });
  });
  it('gives both figures with their times where they differ', () => {
    expect(kpiAgreement(kpi('ContrastDecisionRequired', 2), PRODUCT_AT, shown, PAGE_AT, false)).toEqual({
      kind: 'differs',
      page: { value: '1', at: PAGE_AT },
      product: { value: '2', at: PRODUCT_AT },
    });
  });
  it("says in a practice workspace that the installation's figure is not compared with this workspace's count", () => {
    expect(kpiAgreement(kpi('ContrastDecisionRequired', 1), PRODUCT_AT, shown, PAGE_AT, true)).toEqual({
      kind: 'notCompared',
    });
    expect(kpiAgreement(kpi('ContrastPartsShort', 9), PRODUCT_AT, undefined, null, true)).toEqual({
      kind: 'notCompared',
    });
  });
  it('makes no mark for a KPI the page does not count, an unread value, an unread list or a list read in pages', () => {
    expect(kpiAgreement(kpi('ContrastDampHours', 11), PRODUCT_AT, shown, PAGE_AT, false)).toBeNull();
    expect(kpiAgreement(kpi('ContrastDampHours', 11), PRODUCT_AT, shown, PAGE_AT, true)).toBeNull();
    expect(kpiAgreement(kpi('ContrastPartsShort', 2, false), PRODUCT_AT, shown, PAGE_AT, false)).toBeNull();
    expect(kpiAgreement(kpi('ContrastPartsShort', null), PRODUCT_AT, shown, PAGE_AT, false)).toBeNull();
    expect(kpiAgreement(kpi('ContrastPartsShort', 2), PRODUCT_AT, undefined, null, false)).toBeNull();
    expect(kpiAgreement(kpi('ContrastPartsShort', 2), PRODUCT_AT, shown, null, false)).toBeNull();
    const paged = list([shortage('decision_required', true)], 'next');
    expect(kpiAgreement(kpi('ContrastPartsShort', 1), PRODUCT_AT, paged, PAGE_AT, false)).toBeNull();
  });
});

describe("an issue beside the page's state of its decision", () => {
  const withDecision = (state: string) =>
    list([shortage('decision_required', true, { id: 'di-1-PART001-1-r1', state })]);
  it('agrees where both stand open, or both closed', () => {
    expect(issueAgreement(issue(), withDecision('awaiting_decision'), PAGE_AT)).toEqual({ kind: 'agrees' });
    expect(issueAgreement(issue({ status: 'open' }), withDecision('analysing'), PAGE_AT)).toEqual({
      kind: 'agrees',
    });
    for (const state of ['decided', 'superseded', 'cancelled'])
      expect(
        issueAgreement(issue({ status: 'closed', resolutionType: 'bpl' }), withDecision(state), PAGE_AT),
      ).toEqual({ kind: 'agrees' });
  });
  it('gives both with their times where the page says decided and the product still holds the issue open', () => {
    expect(issueAgreement(issue(), withDecision('decided'), PAGE_AT)).toEqual({
      kind: 'differs',
      page: { value: 'closed', at: PAGE_AT },
      product: { value: 'open', at: PRODUCT_AT },
    });
    expect(issueAgreement(issue({ status: 'closed' }), withDecision('awaiting_decision'), PAGE_AT)).toEqual({
      kind: 'differs',
      page: { value: 'open', at: PAGE_AT },
      product: { value: 'closed', at: PRODUCT_AT },
    });
  });
  it('makes no mark for a decision on its way, one the page does not list, or a record not read now', () => {
    for (const state of ['raising', 'deciding', 'failed'])
      expect(issueAgreement(issue(), withDecision(state), PAGE_AT)).toBeNull();
    expect(
      issueAgreement(issue({ decisionIssueId: 'di-1-PART001-1-r0' }), withDecision('decided'), PAGE_AT),
    ).toBeNull();
    expect(issueAgreement(issue({ answered: false }), withDecision('awaiting_decision'), PAGE_AT)).toBeNull();
    expect(issueAgreement(issue({ status: null }), withDecision('awaiting_decision'), PAGE_AT)).toBeNull();
    expect(issueAgreement(issue({ uid: null }), withDecision('awaiting_decision'), PAGE_AT)).toBeNull();
    expect(issueAgreement(issue(), undefined, null)).toBeNull();
    expect(issueAgreement(issue(), withDecision('awaiting_decision'), null)).toBeNull();
  });
});

describe("a task beside the page's workflow task of the same number", () => {
  it('agrees where the state and the answer are equal, open or completed', () => {
    expect(
      taskAgreement(task(), PRODUCT_AT, tasks([{ taskId: '8', state: 'Unassigned', answer: null }]), PAGE_AT),
    ).toEqual({
      kind: 'agrees',
    });
    const done = task({ state: 'Completed', open: false, answer: 'A' });
    expect(
      taskAgreement(done, PRODUCT_AT, tasks([], [{ taskId: '8', state: 'Completed', answer: 'A' }]), PAGE_AT),
    ).toEqual({
      kind: 'agrees',
    });
  });
  it('gives both with their times where the state or the answer differs', () => {
    const done = task({ state: 'Completed', open: false, answer: 'A' });
    expect(
      taskAgreement(done, PRODUCT_AT, tasks([{ taskId: '8', state: 'Unassigned', answer: null }]), PAGE_AT),
    ).toEqual({
      kind: 'differs',
      page: { value: 'Unassigned', at: PAGE_AT },
      product: { value: 'Completed, answered A', at: PRODUCT_AT },
    });
    expect(
      taskAgreement(done, PRODUCT_AT, tasks([], [{ taskId: '8', state: 'Completed', answer: 'B' }]), PAGE_AT),
    ).toEqual({
      kind: 'differs',
      page: { value: 'Completed, answered B', at: PAGE_AT },
      product: { value: 'Completed, answered A', at: PRODUCT_AT },
    });
  });
  it('makes no mark for a task the page does not list, or before the page has read its tasks', () => {
    expect(
      taskAgreement(task(), PRODUCT_AT, tasks([{ taskId: '9', state: 'Unassigned', answer: null }]), PAGE_AT),
    ).toBeNull();
    expect(taskAgreement(task(), PRODUCT_AT, undefined, null)).toBeNull();
    expect(
      taskAgreement(task(), PRODUCT_AT, tasks([{ taskId: '8', state: 'Unassigned', answer: null }]), null),
    ).toBeNull();
  });
});

describe('the line beside a KPI, an issue or a task', () => {
  it('draws the mark where the two agree', () => {
    renderUi(<AgreementLine agreement={{ kind: 'agrees' }} timeZone="Europe/London" />);
    const line = screen.getByTestId('product-held-agreement');
    expect(line).toHaveTextContent(/^Agrees with this page$/);
    expect(line).toHaveAttribute('data-agreement', 'agrees');
  });
  it('draws both values side by side with the time each was read where they differ', () => {
    renderUi(
      <AgreementLine
        agreement={{
          kind: 'differs',
          page: { value: '1', at: PAGE_AT },
          product: { value: '2', at: PRODUCT_AT },
        }}
        timeZone="Europe/London"
      />,
    );
    const line = screen.getByTestId('product-held-agreement');
    expect(line).toHaveTextContent(
      'Not the same as this page: this page 1, read 15:41:05; Supply Chain Orchestrator 2, read 15:41:07.',
    );
    expect(line).toHaveAttribute('data-agreement', 'differs');
    expect(line).not.toHaveTextContent(P.AGREES);
  });
  it('says why the two are not compared in a practice workspace', () => {
    renderUi(<AgreementLine agreement={{ kind: 'notCompared' }} timeZone="Europe/London" />);
    expect(screen.getByTestId('product-held-agreement')).toHaveTextContent(
      "Not compared with this page: this figure is the installation's, and the page counts this workspace's shortages.",
    );
  });
  it('draws nothing where there is no answer worked out from both values', () => {
    renderUi(<AgreementLine agreement={null} timeZone="Europe/London" />);
    expect(screen.queryByTestId('product-held-agreement')).toBeNull();
  });
});
