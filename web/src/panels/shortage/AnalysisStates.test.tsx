import { QueryClientProvider } from '@tanstack/react-query';
import { screen } from '@testing-library/react';
import { describe, expect, it } from 'vitest';
import { getShortage } from '@/api/client';
import { createQueryClient } from '@/api/hooks';
import type { ShortageDetail } from '@/api/types';
import { mockApi } from '@/devmock/testing';
import { renderUi } from '@/test/render';
import { FixBlock } from './FixBlock';

const EPISODE = 'se-1-PART001-1';

function show(detail: ShortageDetail) {
  return renderUi(
    <QueryClientProvider client={createQueryClient()}>
      <FixBlock detail={detail} worklistUrl={null} timeZone="Europe/London" held={false} />
    </QueryClientProvider>,
  );
}

// An installation answers the rules' proposal with its ranking from the moment the issue is raised: while the product
// analyses it, and after an analysis that did not finish (as on a workspace just reset). The
// development data answers the same.
describe('the proposal before the analysis, as an installation answers it', () => {
  it('reads "Not analysed" after a failed analysis, though the answer holds the ranking', async () => {
    mockApi({ startState: 'failed' });
    const d = await getShortage(EPISODE);
    expect(d.evidence.proposal?.ranking).toEqual(['ask_dock', 'chase_supplier', 'hold_review']);
    expect(d.shortage.decisionIssue!.productSteps.analyse.state).toBe('failed');
    show(d);
    expect(screen.getByTestId('proposal-analysing').textContent).toBe('Not analysed');
    expect(screen.queryByTestId('proposal-rank')).toBeNull();
    expect(screen.queryByText('Ranked by rules', { exact: false })).toBeNull();
  });

  it('reads "Analysing" while the product analyses, though the answer holds the ranking', async () => {
    mockApi({ startState: 'analysing', analysisMs: 86_400_000 });
    const d = await getShortage(EPISODE);
    expect(d.evidence.proposal).not.toBeNull();
    show(d);
    expect(screen.getByTestId('proposal-analysing').textContent).toBe('Analysing');
    expect(screen.queryByTestId('proposal-rank')).toBeNull();
  });

  it('has no proposal while the issue is raised, and shows the ranking once analysed', async () => {
    mockApi({ startState: 'raising', analysisMs: 86_400_000 });
    expect((await getShortage(EPISODE)).evidence.proposal).toBeNull();
    mockApi();
    show(await getShortage(EPISODE));
    expect(screen.getByTestId('proposal-rank')).toBeInTheDocument();
    expect(screen.queryByTestId('proposal-analysing')).toBeNull();
  });

  it('keeps the ranking of a failed issue that was analysed before its choice failed', async () => {
    mockApi({ startState: 'failed', failedWithChoice: true });
    const d = await getShortage(EPISODE);
    expect(d.shortage.decisionIssue!.productSteps.analyse.state).toBe('done');
    show(d);
    expect(screen.getByTestId('proposal-rank')).toBeInTheDocument();
  });
});
