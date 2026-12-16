import { QueryClientProvider } from '@tanstack/react-query';
import { screen } from '@testing-library/react';
import { describe, expect, it } from 'vitest';
import { getShortage, getWeatherStatus } from '@/api/client';
import { createQueryClient } from '@/api/hooks';
import type { ShortageDetail } from '@/api/types';
import * as W from '@/api/words';
import { mockApi } from '@/devmock/testing';
import { stateSentence } from '@/panels/humidity/DecideArea';
import { renderUi } from '@/test/render';
import { DecisionArea } from './DecisionArea';
import { boardLineOf, lineOf } from './ShortagePanel';

const EPISODE = 'se-1-PART001-1';
const WORKLIST_SENTENCE =
  "The task was answered in Supply Chain Orchestrator's worklist. Decisions are made here: try again to open a new one.";

function decisionArea(detail: ShortageDetail) {
  return renderUi(
    <QueryClientProvider client={createQueryClient()}>
      <DecisionArea detail={detail} timeZone="Europe/London" onRefresh={() => {}} />
    </QueryClientProvider>,
  );
}

describe('why a decision failed', () => {
  it('gives each failed state of the development data its own cause', async () => {
    mockApi({ startState: 'failed' });
    expect((await getShortage(EPISODE)).shortage.decisionIssue!.failureCause).toBe('deadline');
    mockApi({ startState: 'failed', failedWithChoice: true });
    expect((await getShortage(EPISODE)).shortage.decisionIssue!.failureCause).toBe('decision');
    mockApi({ startState: 'awaiting_decision' });
    expect((await getShortage(EPISODE)).shortage.decisionIssue!.failureCause).toBeNull();
    mockApi({ humidity: 'replay', humidityDecision: 'failed' });
    expect((await getWeatherStatus()).humidityDecision!.failureCause).toBe('deadline');
    mockApi({ humidity: 'replay', humidityDecision: 'failed_choice' });
    expect((await getWeatherStatus()).humidityDecision!.failureCause).toBe('decision');
  });

  it('says the worklist sentence word for word in the decision area, beside Try again', async () => {
    mockApi({ startState: 'failed', failureCause: 'worklist' });
    const d = await getShortage(EPISODE);
    expect(d.shortage.decisionIssue!.failureCause).toBe('worklist');
    decisionArea(d);
    expect(screen.getByTestId('answered-in-worklist')).toHaveTextContent(WORKLIST_SENTENCE);
    expect(screen.getByRole('button', { name: W.TRY_AGAIN })).toBeInTheDocument();
    expect(screen.queryByText(W.ANALYSIS_DID_NOT_FINISH)).toBeNull();
    expect(lineOf(d.shortage, 'Europe/London')).toBe(
      `Candy canes short: 3 due now blocked. ${WORKLIST_SENTENCE}`,
    );
    expect(boardLineOf(d.shortage, 'Europe/London')).toBe(
      'Candy canes short: 3 due now blocked. Answered in the worklist.',
    );
  });

  it("keeps today's sentence for every other cause", async () => {
    mockApi({ startState: 'failed' });
    const d = await getShortage(EPISODE);
    decisionArea(d);
    expect(screen.getByTestId('analysis-failed')).toHaveTextContent(W.ANALYSIS_DID_NOT_FINISH);
    expect(screen.queryByText(WORKLIST_SENTENCE)).toBeNull();
    const issue = d.shortage.decisionIssue!;
    for (const cause of [
      'raise',
      'reported',
      'evidence',
      'analysis_refused',
      'analysis_unanswered',
      null,
    ] as const)
      expect(W.failedSentence(cause, false)).toBe(W.ANALYSIS_DID_NOT_FINISH);
    expect(W.failedSentence('decision', true)).toBe(W.PRODUCT_DID_NOT_ANSWER);
    expect(issue.failureCause).toBe('deadline');
  });

  it('says it in the humidity panel too', async () => {
    mockApi({ humidity: 'replay', humidityDecision: 'failed', failureCause: 'worklist' });
    const decision = (await getWeatherStatus()).humidityDecision!;
    expect(stateSentence(decision, 'Europe/London')).toBe(WORKLIST_SENTENCE);
    mockApi({ humidity: 'replay', humidityDecision: 'failed' });
    expect(stateSentence((await getWeatherStatus()).humidityDecision!, 'Europe/London')).toBe(
      W.ANALYSIS_DID_NOT_FINISH,
    );
  });
});
