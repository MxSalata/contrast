// The board's first card asks for its shortage's analysis by itself. Outside the base workspace a visitor's workspace
// is made or reset with that analysis started ahead only while the instance has room for it; when several visitors
// arrive at once some get none, and until now nothing asked for it again before the shortage view was opened, so the
// first card could stay on "Decision needed. Open to analyse." for as long as the visitor read the board. Here the
// board sends the same request the shortage view sends on opening, a few seconds after the first card shows that it
// has no analysis, and again after a growing pause while the shortage still has none: one request at a time, never
// past the visitor's own limits, and never more than ASK_PAUSES_MS allows.
import { useQueryClient } from '@tanstack/react-query';
import { useEffect, useEffectEvent, useState } from 'react';
import { ApiError, newAction } from '@/api/client';
import { keys, useAnalyse, useContextReady, useResetting } from '@/api/hooks';
import type { Shortage, ShortageDetail } from '@/api/types';

/**
 * The waits before each request, the first counted from the moment the first card shows that it has no analysis and
 * each later one from the answer to the request before: ten requests at most, over about four minutes.
 */
export const ASK_PAUSES_MS = [3_000, 5_000, 10_000, 20_000, 30_000, 30_000, 30_000, 30_000, 30_000, 30_000];

/** The board's words after "Decision needed." while no analysis is there yet, as the board's line ends with them. */
export const OPEN_TO_ANALYSE = 'Open to analyse.';
/** The same place once the board has asked for the analysis itself and waits for it. */
export const WORKING_OUT_ADVICE = 'Working out the advice.';

/** The board's line with "Working out the advice." in place of "Open to analyse.", where it ends with those words. */
export function workingOutLine(line: string): string {
  return line.endsWith(` ${OPEN_TO_ANALYSE}`)
    ? `${line.slice(0, -OPEN_TO_ANALYSE.length)}${WORKING_OUT_ADVICE}`
    : line;
}

/**
 * What a refused request means for the next one: 'wait' to ask again after the pause (or after the wait the answer
 * names, if that is longer), 'stop' to ask no more. A limit of the visitor's own (429 quota_exceeded, whose wait runs
 * to minutes or to midnight), a workspace that is gone or replaced, a shortage that is not there, or a production that
 * is stopped all end the asking, and the card says "Open to analyse." again; the rate limit's 429 waits as long as it
 * names, and an answer that did not come, a busy workspace or a server's fault are asked again.
 */
export function afterRefusal(error: unknown): { next: 'wait' | 'stop'; atLeastMs: number } {
  if (!(error instanceof ApiError)) return { next: 'wait', atLeastMs: 0 };
  const named = error.retryAfter !== null ? error.retryAfter * 1000 : 0;
  if (error.status === 429)
    return error.code === 'quota_exceeded'
      ? { next: 'stop', atLeastMs: 0 }
      : { next: 'wait', atLeastMs: named };
  if (error.status === 503 && error.code === 'production_stopped') return { next: 'stop', atLeastMs: 0 };
  if (error.unanswered || error.status === 0 || error.status >= 500)
    return { next: 'wait', atLeastMs: named };
  return { next: 'stop', atLeastMs: 0 };
}

/**
 * The schedule of one first card's requests. `send` makes one request and settles with its answer; `skip`, read just
 * before each request, says that the request is not needed this time (the shortage view asked already), which counts
 * as a request without sending one; `onAsking` hears whether a request of the schedule has gone out and the schedule
 * is still running. The next request is timed only once the one before has settled, so two never run at once.
 */
export class AskSchedule {
  private timer: ReturnType<typeof setTimeout> | null = null;
  private asked = 0;
  private stopped = false;
  private asking = false;

  constructor(
    private readonly send: () => Promise<unknown>,
    private readonly onAsking: (asking: boolean) => void,
    private readonly skip: () => boolean = () => false,
    private readonly pauses: readonly number[] = ASK_PAUSES_MS,
  ) {}

  /** Times the first request. */
  start(): void {
    this.next(0);
  }

  /** Ends the schedule: no request is sent after this, and an answer still to come is ignored. */
  stop(): void {
    this.stopped = true;
    if (this.timer !== null) clearTimeout(this.timer);
    this.timer = null;
    this.say(false);
  }

  /** How many requests the schedule has made (a skipped one included). */
  get made(): number {
    return this.asked;
  }

  private say(asking: boolean) {
    if (this.asking === asking) return;
    this.asking = asking;
    this.onAsking(asking);
  }

  private next(atLeastMs: number) {
    if (this.stopped) return;
    if (this.asked >= this.pauses.length) {
      this.stop();
      return;
    }
    const wait = Math.max(this.pauses[this.asked] ?? 0, atLeastMs);
    this.timer = setTimeout(() => this.ask(), wait);
  }

  private ask() {
    this.timer = null;
    if (this.stopped) return;
    this.asked += 1;
    if (this.skip()) {
      this.next(0);
      return;
    }
    this.say(true);
    this.send().then(
      () => this.next(0),
      (error: unknown) => {
        const after = afterRefusal(error);
        if (after.next === 'stop') this.stop();
        else this.next(after.atLeastMs);
      },
    );
  }
}

/**
 * For the board's first card: whether the page has asked for the analysis of its shortage by itself and still waits
 * for it, so the card says "Working out the advice." rather than "Open to analyse.". Asks only outside the base
 * workspace (where the plan raises the analysis by itself), for a shortage that wants a decision and has no decision
 * issue, while no reset is under way. The schedule starts again for a new shortage (a reset gives new ids) and ends as
 * soon as the shortage has a decision issue, whatever its state; the shortage's own answer, kept from before, is then
 * read again where it has none.
 */
export function useAskAhead(listed: Shortage, first: boolean): boolean {
  const context = useContextReady();
  const resetting = useResetting();
  const client = useQueryClient();
  const { episodeId } = listed;
  const analyse = useAnalyse(episodeId);
  const wanted =
    first &&
    !!context &&
    context.kind !== 'base' &&
    listed.state === 'decision_required' &&
    !listed.decisionIssue &&
    !resetting;
  const [asking, setAsking] = useState(false);
  const send = useEffectEvent(() => analyse.mutateAsync(newAction()));
  useEffect(() => {
    if (!wanted) return;
    // The shortage view asks on opening: where it has asked already and no request of the board's own is out, the
    // first request waits for the next pause, so the board never sends one beside the view's.
    let own = false;
    let skipped = false;
    const schedule = new AskSchedule(
      () => {
        own = true;
        return send();
      },
      setAsking,
      () => {
        if (own || skipped || client.getQueryData<boolean>(keys.analysisAsked(episodeId)) !== true)
          return false;
        skipped = true;
        return true;
      },
    );
    schedule.start();
    return () => schedule.stop();
  }, [wanted, episodeId, client]);
  // The card names the act from the shortage's own answer, which the board reads apart from the list and does not read
  // again by itself. An answer read before the analysis was there has no decision issue, and such an answer is never
  // taken as older than the list, so the card would keep "Decision needed." with no act: once the list shows the issue
  // (and again at each of its states) while the answer kept has none, the answer is read again.
  const outsideBase = first && !!context && context.kind !== 'base';
  const issue = listed.decisionIssue;
  const issueKey = issue ? `${issue.decisionIssueId}:${issue.state}` : '';
  useEffect(() => {
    if (!outsideBase || !issueKey) return;
    const answer = client.getQueryData<ShortageDetail>(keys.shortage(episodeId));
    if (answer && !answer.shortage.decisionIssue)
      void client.invalidateQueries({ queryKey: keys.shortage(episodeId) });
  }, [outsideBase, issueKey, episodeId, client]);
  return wanted && asking;
}
