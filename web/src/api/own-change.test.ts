// The one way the page holds what the reader's own action may change, read on the store of answers alone: an answer
// asked for before the action never ends a hold, a lost answer is no refusal, and a read that fails says so.
import { describe, expect, it } from 'vitest';
import { stamp, tick } from './asked';
import { createQueryClient, keys, lostStartSettle } from './hooks';
import {
  answerOwnAction,
  heldUnread,
  holderOf,
  lostOwnAction,
  pressOwnAction,
  readSince,
  type OwnPress,
} from './ownChange';

const KEY = ['releases'] as const;
const press = (more: Partial<OwnPress> = {}): OwnPress => ({
  kind: 'plan',
  line: 'Planning again.',
  reads: [KEY],
  ...more,
});
/** A read of the list, asked for at `at` (now by default), answering `state`. */
const read =
  (state: string, at = tick()) =>
  () =>
    Promise.resolve(stamp({ items: [{ state }] }, at));

describe("the hold of a read after the reader's own action", () => {
  it('is not ended by an answer asked for before the action, however late it arrives, nor by a copy', async () => {
    const client = createQueryClient();
    await client.fetchQuery({ queryKey: KEY, queryFn: read('released') });
    const before = tick();
    const id = pressOwnAction(client, press());
    answerOwnAction(client, id);
    // A read asked before the press answers after the action's answer: the state before, still held.
    await client.fetchQuery({ queryKey: KEY, queryFn: read('released', before), staleTime: 0 });
    expect(holderOf(client, KEY)?.id).toBe(id);
    // A copy written by hand with an old moment does not end it either.
    client.setQueryData(KEY, stamp({ items: [{ state: 'cancelled' }] }, before));
    expect(holderOf(client, KEY)?.id).toBe(id);
    // A read asked for after the answer ends it.
    await client.fetchQuery({ queryKey: KEY, queryFn: read('cancelled'), staleTime: 0 });
    expect(holderOf(client, KEY)).toBeNull();
  });

  it('holds a read whose first answer was still out at the press, once that answer lands', async () => {
    const client = createQueryClient();
    const asked = tick();
    const id = pressOwnAction(client, press());
    answerOwnAction(client, id);
    client.setQueryData(KEY, stamp({ items: [{ state: 'released' }] }, asked));
    expect(holderOf(client, KEY)?.id).toBe(id);
  });

  it('keeps the hold after a lost answer, then ends it as not done when the read again says nothing changed', async () => {
    const client = createQueryClient();
    await client.fetchQuery({ queryKey: KEY, queryFn: read('released') });
    const id = pressOwnAction(
      client,
      press({
        tells: [],
        settle: (c, since) => {
          const list = readSince<{ items: { state: string }[] }>(c, KEY, since);
          return list ? list.items[0].state === 'cancelled' : undefined;
        },
      }),
    );
    lostOwnAction(client, id);
    expect(holderOf(client, KEY)?.id).toBe(id);
    await client.fetchQuery({ queryKey: KEY, queryFn: read('released'), staleTime: 0 });
    // Not done: the action is taken back, and the read shows the state as it is.
    expect(holderOf(client, KEY)).toBeNull();
  });

  it('says a held read could not be read again once it fails after the answer', async () => {
    const client = createQueryClient();
    await client.fetchQuery({ queryKey: KEY, queryFn: read('released') });
    const id = pressOwnAction(client, press());
    answerOwnAction(client, id);
    expect(heldUnread(client, KEY, holderOf(client, KEY))).toBe(false);
    await client
      .fetchQuery({
        queryKey: KEY,
        queryFn: () => Promise.reject(new Error('no answer')),
        staleTime: 0,
        retry: false,
      })
      .catch(() => null);
    expect(holderOf(client, KEY)?.id).toBe(id);
    expect(heldUnread(client, KEY, holderOf(client, KEY))).toBe(true);
  });
});

describe('the outcome of a "Mark packing started" whose answer was lost', () => {
  const release = (startedAt: string | null) => ({
    releaseId: 'rel-1-1',
    state: 'released',
    packingStartedAt: startedAt,
    packingTask: { state: startedAt ? 'started' : 'open' },
  });

  it('says started only once every read since shows the mark, never while the release itself still reads open', () => {
    const client = createQueryClient();
    const settle = lostStartSettle('rel-1-1');
    const since = tick();
    // The list, read after the release itself, shows the mark first: a part drawn from the release would show the
    // open task again if the hold ended now.
    client.setQueryData(keys.release('rel-1-1'), stamp({ release: release(null) }, tick()));
    client.setQueryData(keys.releases, stamp({ items: [release('2026-12-11T09:00:00Z')] }, tick()));
    expect(settle(client, since)).toBeUndefined();
    client.setQueryData(keys.release('rel-1-1'), stamp({ release: release('2026-12-11T09:00:00Z') }, tick()));
    expect(settle(client, since)).toBe(true);
  });
});
