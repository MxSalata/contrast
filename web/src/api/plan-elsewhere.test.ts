import { InfiniteQueryObserver, type QueryClient } from '@tanstack/react-query';
import { afterEach, describe, expect, it } from 'vitest';
import { createQueryClient, keys, planOrder } from './hooks';

/**
 * A board that is not on the current plan reads again by itself: when another read's answer names a later plan of the
 * same workspace and generation (a release, a receipt or a decision made in another tab), the board, the calendar and
 * the lists of shortages and releases are read again, once for that plan. The workflow tasks, read every 30 seconds,
 * are the read an idle tab gets it from. A later generation is a reset's, which the generation's own change follows.
 */

const ctx = (planId: string, workspaceId = 'base') => ({
  workspaceId,
  generation: planOrder(planId)?.[0] ?? 1,
  planId,
});

let stop: (() => void) | null = null;
afterEach(() => {
  stop?.();
  stop = null;
});

/** A board on screen whose reads answer the plan `plans()` names at that moment; returns how many reads it made. */
async function boardOn(client: QueryClient, plans: () => string): Promise<() => number> {
  let reads = 0;
  const observer = new InfiniteQueryObserver(client, {
    queryKey: keys.board('due_now'),
    queryFn: () => {
      reads += 1;
      return Promise.resolve({ context: ctx(plans()), items: [], page: { nextCursor: null } });
    },
    initialPageParam: undefined as string | undefined,
    getNextPageParam: () => undefined,
  });
  stop = observer.subscribe(() => {});
  await expect.poll(() => reads).toBe(1);
  return () => reads;
}

/** The workflow tasks answered on the plan `planId`, as the 30-second read brings them. */
const tasksOn = (client: QueryClient, planId: string, workspaceId = 'base') =>
  client.fetchQuery({
    queryKey: keys.tasks,
    queryFn: () => Promise.resolve({ items: [], recent: [], context: ctx(planId, workspaceId) }),
    staleTime: 0,
  });

describe('a board that is not on the current plan', () => {
  it('reads again when another answer names a later plan, with the lists drawn beside it', async () => {
    const client = createQueryClient();
    let plan = 'pl-1-1';
    const reads = await boardOn(client, () => plan);
    client.setQueryData(keys.shortages, { items: [], context: ctx('pl-1-1') });
    client.setQueryData(keys.releases, { items: [], context: ctx('pl-1-1') });
    client.setQueryData(['shortage', 'se-1-PART001-1'], { context: ctx('pl-1-1') });
    plan = 'pl-1-2';
    await tasksOn(client, 'pl-1-2');
    await expect.poll(() => reads()).toBe(2);
    expect(client.getQueryState(keys.shortages)?.isInvalidated).toBe(true);
    expect(client.getQueryState(keys.releases)?.isInvalidated).toBe(true);
    // One shortage's own read keeps its own way of reading again: a receipt may have closed it.
    expect(client.getQueryState(['shortage', 'se-1-PART001-1'])?.isInvalidated).toBe(false);
  });

  it('reads again once for a plan, however many answers name it', async () => {
    const client = createQueryClient();
    let plan = 'pl-1-1';
    const reads = await boardOn(client, () => plan);
    await tasksOn(client, 'pl-1-2');
    await tasksOn(client, 'pl-1-2');
    await expect.poll(() => reads()).toBe(2);
    plan = 'pl-1-3';
    await tasksOn(client, 'pl-1-3');
    await expect.poll(() => reads()).toBe(3);
  });

  it('stays as it is for the same plan, an earlier one, a later generation, another workspace, a value the page set or an answer with no plan', async () => {
    const client = createQueryClient();
    const reads = await boardOn(client, () => 'pl-2-3');
    await tasksOn(client, 'pl-2-3');
    await tasksOn(client, 'pl-2-2');
    await tasksOn(client, 'pl-1-9');
    await tasksOn(client, 'pl-3-1');
    await tasksOn(client, 'pl-2-4', 'v-other-friday');
    client.setQueryData(keys.info, { context: ctx('pl-2-5') });
    await client.fetchQuery({
      queryKey: ['health', 'ready'],
      queryFn: () => Promise.resolve({ state: 'ready' }),
    });
    await new Promise((resolve) => setTimeout(resolve, 50));
    expect(reads()).toBe(1);
  });
});

describe('planOrder', () => {
  it('reads the generation and the revision of a plan id, and nothing else', () => {
    expect(planOrder('pl-6-2')).toEqual([6, 2]);
    expect(planOrder('pl-12-140')).toEqual([12, 140]);
    expect(planOrder('pl-6')).toBeNull();
    expect(planOrder('rel-6-2')).toBeNull();
    expect(planOrder(null)).toBeNull();
  });
});
