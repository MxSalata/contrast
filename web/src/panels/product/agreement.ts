// Whether what the product holds agrees with what the page shows of the same thing, as each was read: a Business KPI's
// figure beside the page's own count of the shortages, an issue's state beside the page's state of its decision, a
// workflow task's state and answer beside the page's workflow task. Each answer is worked out from both values; where
// either value is missing, or the two cannot be set against each other, there is no answer and so no mark.
import type { ProductHeldIssue, ProductHeldKpi, ProductHeldTask, ShortageList, TaskList } from '@/api/types';

/** One value as it was read: what it says, and when it was read (an instant). */
export type Reading = { value: string; at: string };

/**
 * `agrees`: the two values are equal as read. `differs`: they are not, and both are given with the time each was read.
 * `notCompared`: the product's figure is the installation's while the page's is this workspace's, so the two are not
 * set against each other.
 */
export type Agreement =
  { kind: 'agrees' } | { kind: 'differs'; page: Reading; product: Reading } | { kind: 'notCompared' };

/** The two values set against each other; none where either is missing. */
export function agreement(page: Reading | null, product: Reading | null): Agreement | null {
  if (!page || !product) return null;
  return page.value === product.value ? { kind: 'agrees' } : { kind: 'differs', page, product };
}

/** The KPIs the page also counts: each by what the page counts of the shortages it shows. */
export const COUNTED_KPIS: Record<string, (list: ShortageList) => number> = {
  // The open shortages: the KPI counts the episodes that are not resolved.
  ContrastPartsShort: (list) => list.items.filter((s) => s.state !== 'resolved').length,
  // The shortages that wait for a choice.
  ContrastDecisionRequired: (list) => list.items.filter((s) => s.decisionRequired).length,
};

/** The product's figure of a KPI, where it gave one. */
function kpiValue(k: ProductHeldKpi): number | null {
  if (!k.read) return null;
  return k.rawValue ?? k.value;
}

/**
 * A KPI's figure beside the page's count. Outside the warehouse's own workspace (`practice`) the KPI is the
 * installation's and the page's count is this workspace's, so the two are not compared. The page's count is taken
 * only from a whole list: a list read in pages could leave shortages out.
 */
export function kpiAgreement(
  k: ProductHeldKpi,
  productAt: string,
  list: ShortageList | undefined,
  pageAt: string | null,
  practice: boolean,
): Agreement | null {
  const count = COUNTED_KPIS[k.name];
  if (!count) return null;
  if (practice) return { kind: 'notCompared' };
  const product = kpiValue(k);
  if (product === null || !list || pageAt === null || list.page.nextCursor !== null) return null;
  return agreement({ value: String(count(list)), at: pageAt }, { value: String(product), at: productAt });
}

/** Whether an issue stands open or closed, where that can be said. */
type OpenOrClosed = 'open' | 'closed';

/**
 * The page's decision states that say plainly whether the product's issue should stand open or closed. A decision being
 * saved, being raised or failed is on its way between the two, and is not compared.
 */
const PAGE_ISSUE: Partial<Record<string, OpenOrClosed>> = {
  analysing: 'open',
  awaiting_decision: 'open',
  decided: 'closed',
  superseded: 'closed',
  cancelled: 'closed',
};

/** The product's status of an issue as open or closed: closed only when the product says so. */
function productIssue(i: ProductHeldIssue): OpenOrClosed | null {
  if (i.uid === null || i.status === null || !i.answered) return null;
  return i.status === 'closed' ? 'closed' : 'open';
}

/**
 * An issue's state beside the page's state of the same decision, from the page's list of shortages: open or closed on
 * each side. A record kept from an earlier read, a decision the page does not list, and a decision on its way are not
 * compared.
 */
export function issueAgreement(
  i: ProductHeldIssue,
  list: ShortageList | undefined,
  pageAt: string | null,
): Agreement | null {
  const product = productIssue(i);
  const shown = list?.items.find(
    (s) => s.decisionIssue?.decisionIssueId === i.decisionIssueId,
  )?.decisionIssue;
  const page = shown ? PAGE_ISSUE[shown.state] : undefined;
  if (!product || !page || pageAt === null || !i.readAt) return null;
  return agreement({ value: page, at: pageAt }, { value: product, at: i.readAt });
}

/** A task's state and answer in one value, so that both must be equal to agree. */
const taskValue = (state: string, answer: string | null) => (answer ? `${state}, answered ${answer}` : state);

/** A task beside the same task in the page's workflow list, by its number: its state and its answer. */
export function taskAgreement(
  t: ProductHeldTask,
  productAt: string,
  list: TaskList | undefined,
  pageAt: string | null,
): Agreement | null {
  const shown = list && [...list.items, ...list.recent].find((p) => p.taskId === t.taskId);
  if (!shown || pageAt === null) return null;
  return agreement(
    { value: taskValue(shown.state, shown.answer), at: pageAt },
    { value: taskValue(t.state, t.answer), at: productAt },
  );
}
