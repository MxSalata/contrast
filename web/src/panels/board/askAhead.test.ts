// The schedule by which the board's first card asks for its shortage's analysis by itself: when each request goes, that
// two never run at once, and each way it stops.
import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest';
import { ApiError } from '@/api/client';
import {
  ASK_PAUSES_MS,
  AskSchedule,
  OPEN_TO_ANALYSE,
  WORKING_OUT_ADVICE,
  afterRefusal,
  workingOutLine,
} from './askAhead';

const refused = (status: number, code: string, retryAfter: number | null = null, unanswered = false) =>
  new ApiError({ status, code, message: code, correlationId: null, details: null, retryAfter, unanswered });

/** A request whose answer the test gives: each call is kept with its own resolve and reject. */
function requests() {
  const calls: { resolve: () => void; reject: (e: unknown) => void }[] = [];
  const send = vi.fn(
    () =>
      new Promise<void>((resolve, reject) => {
        calls.push({ resolve, reject });
      }),
  );
  return { send, calls };
}

/** Lets the answer's handlers run after a request settles. */
const settle = () => vi.advanceTimersByTimeAsync(0);

beforeEach(() => {
  vi.useFakeTimers();
});
afterEach(() => {
  vi.useRealTimers();
});

describe('the pauses', () => {
  it('are ten, the first a few seconds, each no shorter than the one before, none over half a minute', () => {
    expect(ASK_PAUSES_MS).toHaveLength(10);
    expect(ASK_PAUSES_MS[0]).toBe(3_000);
    expect(ASK_PAUSES_MS.slice(1, 4)).toEqual([5_000, 10_000, 20_000]);
    for (let i = 1; i < ASK_PAUSES_MS.length; i++)
      expect(ASK_PAUSES_MS[i]).toBeGreaterThanOrEqual(ASK_PAUSES_MS[i - 1]!);
    expect(Math.max(...ASK_PAUSES_MS)).toBe(30_000);
  });
});

describe('the schedule', () => {
  it('sends the first request after 3 seconds, and says it asks only from then', async () => {
    const { send } = requests();
    const asking = vi.fn();
    new AskSchedule(send, asking).start();
    await vi.advanceTimersByTimeAsync(2_999);
    expect(send).not.toHaveBeenCalled();
    expect(asking).not.toHaveBeenCalled();
    await vi.advanceTimersByTimeAsync(1);
    expect(send).toHaveBeenCalledTimes(1);
    expect(asking).toHaveBeenLastCalledWith(true);
  });

  it('asks again after 5, 10, 20 and then every 30 seconds from each answer, ten times at most, then stops', async () => {
    const { send, calls } = requests();
    const asking = vi.fn();
    const schedule = new AskSchedule(send, asking);
    schedule.start();
    const sentAt: number[] = [];
    let now = 0;
    for (const pause of ASK_PAUSES_MS) {
      await vi.advanceTimersByTimeAsync(pause - 1);
      expect(send).toHaveBeenCalledTimes(sentAt.length);
      await vi.advanceTimersByTimeAsync(1);
      now += pause;
      sentAt.push(now);
      expect(send).toHaveBeenCalledTimes(sentAt.length);
      // The answer comes 700 ms later; the next pause counts from it.
      await vi.advanceTimersByTimeAsync(700);
      now += 700;
      calls[calls.length - 1]!.resolve();
      await settle();
    }
    expect(sentAt).toEqual([
      3_000, 8_700, 19_400, 40_100, 70_800, 101_500, 132_200, 162_900, 193_600, 224_300,
    ]);
    expect(schedule.made).toBe(10);
    expect(asking).toHaveBeenLastCalledWith(false);
    await vi.advanceTimersByTimeAsync(600_000);
    expect(send).toHaveBeenCalledTimes(10);
  });

  it('never sends a request while the one before has no answer', async () => {
    const { send, calls } = requests();
    new AskSchedule(send, vi.fn()).start();
    await vi.advanceTimersByTimeAsync(3_000);
    expect(send).toHaveBeenCalledTimes(1);
    await vi.advanceTimersByTimeAsync(300_000);
    expect(send).toHaveBeenCalledTimes(1);
    calls[0]!.resolve();
    await settle();
    await vi.advanceTimersByTimeAsync(5_000);
    expect(send).toHaveBeenCalledTimes(2);
  });

  it('sends nothing more once stopped, also when an answer comes after', async () => {
    const { send, calls } = requests();
    const asking = vi.fn();
    const schedule = new AskSchedule(send, asking);
    schedule.start();
    await vi.advanceTimersByTimeAsync(3_000);
    schedule.stop();
    expect(asking).toHaveBeenLastCalledWith(false);
    calls[0]!.resolve();
    await settle();
    await vi.advanceTimersByTimeAsync(600_000);
    expect(send).toHaveBeenCalledTimes(1);
  });

  it('sends nothing when stopped before the first pause ends, and never says it asked', async () => {
    const { send } = requests();
    const asking = vi.fn();
    const schedule = new AskSchedule(send, asking);
    schedule.start();
    await vi.advanceTimersByTimeAsync(2_000);
    schedule.stop();
    await vi.advanceTimersByTimeAsync(600_000);
    expect(send).not.toHaveBeenCalled();
    expect(asking).not.toHaveBeenCalled();
  });

  it('waits as long as a 429 names, where that is longer than the pause', async () => {
    const { send, calls } = requests();
    new AskSchedule(send, vi.fn()).start();
    await vi.advanceTimersByTimeAsync(3_000);
    calls[0]!.reject(refused(429, 'rate_limited', 45));
    await settle();
    await vi.advanceTimersByTimeAsync(44_999);
    expect(send).toHaveBeenCalledTimes(1);
    await vi.advanceTimersByTimeAsync(1);
    expect(send).toHaveBeenCalledTimes(2);
  });

  it("stops at the visitor's own limit (429 quota_exceeded, whatever wait it names), and stops saying it asks", async () => {
    const { send, calls } = requests();
    const asking = vi.fn();
    new AskSchedule(send, asking).start();
    await vi.advanceTimersByTimeAsync(3_000);
    calls[0]!.reject(refused(429, 'quota_exceeded', 300));
    await settle();
    expect(asking).toHaveBeenLastCalledWith(false);
    await vi.advanceTimersByTimeAsync(600_000);
    expect(send).toHaveBeenCalledTimes(1);
  });

  it('asks again after an answer that did not come or a fault of the server, at the usual pause', async () => {
    const { send, calls } = requests();
    new AskSchedule(send, vi.fn()).start();
    await vi.advanceTimersByTimeAsync(3_000);
    calls[0]!.reject(new TypeError('Failed to fetch'));
    await settle();
    await vi.advanceTimersByTimeAsync(5_000);
    expect(send).toHaveBeenCalledTimes(2);
    calls[1]!.reject(refused(502, 'bad_gateway'));
    await settle();
    await vi.advanceTimersByTimeAsync(10_000);
    expect(send).toHaveBeenCalledTimes(3);
  });

  it('counts a skipped request as made without sending it, and goes on to the next pause', async () => {
    const { send } = requests();
    const asking = vi.fn();
    const skip = vi.fn().mockReturnValueOnce(true).mockReturnValue(false);
    const schedule = new AskSchedule(send, asking, skip);
    schedule.start();
    await vi.advanceTimersByTimeAsync(3_000);
    expect(send).not.toHaveBeenCalled();
    expect(asking).not.toHaveBeenCalled();
    expect(schedule.made).toBe(1);
    await vi.advanceTimersByTimeAsync(5_000);
    expect(send).toHaveBeenCalledTimes(1);
  });
});

describe('what a refused request means', () => {
  it.each([
    ['a 429 naming a wait', refused(429, 'rate_limited', 12), { next: 'wait', atLeastMs: 12_000 }],
    ["the visitor's own limit", refused(429, 'quota_exceeded', 300), { next: 'stop', atLeastMs: 0 }],
    ['a 429 of the edge naming no wait', refused(429, 'too_many'), { next: 'wait', atLeastMs: 0 }],
    ['a stopped production', refused(503, 'production_stopped'), { next: 'stop', atLeastMs: 0 }],
    ['a busy workspace', refused(503, 'workspace_busy', 2), { next: 'wait', atLeastMs: 2_000 }],
    ['a fault of the server', refused(500, 'server_error'), { next: 'wait', atLeastMs: 0 }],
    ['no answer in time', refused(0, 'unanswered', null, true), { next: 'wait', atLeastMs: 0 }],
    ['a workspace that is gone', refused(410, 'gone'), { next: 'stop', atLeastMs: 0 }],
    ['a conflict', refused(409, 'conflict'), { next: 'stop', atLeastMs: 0 }],
    ['a shortage not there', refused(404, 'not_found'), { next: 'stop', atLeastMs: 0 }],
    ['a refused connection', new TypeError('Failed to fetch'), { next: 'wait', atLeastMs: 0 }],
  ])('%s', (_name, error, expected) => {
    expect(afterRefusal(error)).toEqual(expected);
  });
});

describe("the card's words", () => {
  it('say "Working out the advice." in place of "Open to analyse." and leave every other line as it is', () => {
    const open = `Candy canes short: 3 due now blocked. Decision needed. ${OPEN_TO_ANALYSE}`;
    expect(workingOutLine(open)).toBe(
      `Candy canes short: 3 due now blocked. Decision needed. ${WORKING_OUT_ADVICE}`,
    );
    expect(WORKING_OUT_ADVICE).toBe('Working out the advice.');
    for (const line of [
      'Candy canes short: 3 due now blocked. Checking.',
      'Candy canes short: 3 due now blocked. Decision needed.',
      'Planning again.',
    ])
      expect(workingOutLine(line)).toBe(line);
  });
});
