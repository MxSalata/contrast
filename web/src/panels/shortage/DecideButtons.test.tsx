import { QueryClientProvider } from '@tanstack/react-query';
import { act, screen, waitFor, within } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { afterEach, describe, expect, it, vi } from 'vitest';
import { getShortage } from '@/api/client';
import { createQueryClient } from '@/api/hooks';
import * as W from '@/api/words';
import * as P from './words';
import { mockApi } from '@/devmock/testing';
import { renderUi } from '@/test/render';
import { DecisionArea } from './DecisionArea';
import { SAVING_MINUTE_MS } from './savingLine';

describe('the Decide button after a press', () => {
  it('never come back before the saving line, though the issue still reads awaiting a decision', async () => {
    const api = mockApi();
    const d = await getShortage('se-1-PART001-1');
    expect(d.shortage.decisionIssue!.state).toBe('awaiting_decision');
    // The view's answer is not read again here: the issue stays awaiting a decision after the choice is accepted.
    const client = createQueryClient();
    const view = renderUi(
      <QueryClientProvider client={client}>
        <DecisionArea detail={d} timeZone="Europe/London" onRefresh={() => {}} />
      </QueryClientProvider>,
    );
    const area = screen.getByTestId('decision-area');
    await userEvent.click(within(area).getByRole('radio', { name: /Ask the dock/ }));
    await userEvent.click(within(area).getByRole('button', { name: 'Decide: ask the dock' }));
    expect(within(area).getByText(W.RECORDING_CHOICE)).toBeInTheDocument();
    for (const b of within(area).getAllByRole('button')) expect(b).toBeDisabled();
    // The choice is accepted; the buttons stay off with the saving line.
    await waitFor(() =>
      expect(api.calls.some((r) => r.method === 'POST' && r.url.endsWith('/decide'))).toBe(true),
    );
    await new Promise((r) => setTimeout(r, 100));
    expect(within(area).getByText(W.RECORDING_CHOICE)).toBeInTheDocument();
    for (const b of within(area).getAllByRole('button')) expect(b).toBeDisabled();
    // Once the issue has moved on and asks for a decision again, the buttons are there again.
    const issue = d.shortage.decisionIssue!;
    const at = (state: typeof issue.state) => ({
      ...d,
      shortage: { ...d.shortage, decisionIssue: { ...issue, state } },
    });
    const ui = (detail: typeof d) => (
      <QueryClientProvider client={client}>
        <DecisionArea detail={detail} timeZone="Europe/London" onRefresh={() => {}} />
      </QueryClientProvider>
    );
    view.rerender(ui(at('deciding')));
    view.rerender(ui(at('awaiting_decision')));
    expect(
      within(screen.getByTestId('decision-area')).getByRole('button', { name: 'Decide: ask the dock' }),
    ).toBeEnabled();
    expect(
      within(screen.getByTestId('decision-area')).getByRole('radio', { name: /Ask the dock/ }),
    ).toBeEnabled();
  });

  it("says in the decided line's title that its time is the real time in the warehouse's zone, then what asks for a new decision", async () => {
    mockApi({ startState: 'decided' });
    const d = await getShortage('se-1-PART001-1');
    renderUi(
      <QueryClientProvider client={createQueryClient()}>
        <DecisionArea detail={d} timeZone="Europe/London" onRefresh={() => {}} />
      </QueryClientProvider>,
    );
    expect(screen.getByTestId('decided-line')).toHaveAccessibleDescription(
      "The real time in the warehouse's time zone; the plan is for the snapshot's day. A new decision is asked for after a receipt, the next day's review or a change in the evidence.",
    );
  });
});

describe('the option cards, which are the choice', () => {
  const awaiting = async () => {
    const api = mockApi();
    const d = await getShortage('se-1-PART001-1');
    expect(d.shortage.decisionIssue!.state).toBe('awaiting_decision');
    renderUi(
      <QueryClientProvider client={createQueryClient()}>
        <DecisionArea detail={d} timeZone="Europe/London" onRefresh={() => {}} />
      </QueryClientProvider>,
    );
    return { api, area: screen.getByTestId('decision-area') };
  };
  const posted = (api: ReturnType<typeof mockApi>) =>
    api.calls.some((r) => r.method === 'POST' && r.url.endsWith('/decide'));

  it('are a labelled group with nothing chosen beforehand, and one disabled Decide button under them with its hint', async () => {
    const { area } = await awaiting();
    const group = within(area).getByRole('radiogroup', {
      name: "Options the rules produce, kept in Supply Chain Orchestrator's issue analysis",
    });
    const cards = within(group).getAllByRole('radio');
    expect(cards).toHaveLength(3);
    for (const c of cards) expect(c).not.toBeChecked();
    // The rules' pick stays a badge on its card, read with it.
    expect(cards[0]).toHaveAccessibleName(/^A Ask the dock: /);
    expect(cards[0]).toHaveAccessibleDescription(/^Recommended by the rules /);
    const decide = within(area).getByRole('group', { name: 'Decide' });
    const button = within(decide).getByRole('button', { name: 'Decide' });
    expect(button).toBeDisabled();
    expect(within(decide).getByText(P.CHOOSE_AN_OPTION)).toBeInTheDocument();
    expect(
      within(decide).getByText(`${P.decisionRecords(null)} ${P.DECISION_FINAL} ${P.PRACTICE_RESET}`),
    ).toBeInTheDocument();
    expect(P.CHOOSE_AN_OPTION).toBe('Choose an option above.');
    expect(P.DECISION_FINAL).toBe('A decision cannot be taken back.');
    // The button stands directly under the cards.
    expect(group.compareDocumentPosition(button) & Node.DOCUMENT_POSITION_FOLLOWING).toBeTruthy();
  });

  it('chooses a card pressed anywhere, marks it, names it on the button, and sends nothing until the button is pressed', async () => {
    const user = userEvent.setup();
    const { api, area } = await awaiting();
    // A press on the card's dates line, not on its title or mark.
    await user.click(screen.getByTestId('option-dates-chase_supplier'));
    const chase = within(area).getByRole('radio', { name: /Chase the supplier/ });
    expect(chase).toBeChecked();
    expect(chase.closest('.sh-option')).toHaveClass('sh-option-chosen');
    expect(within(area).getByRole('button', { name: 'Decide: chase the supplier' })).toBeEnabled();
    expect(within(area).queryByText(P.CHOOSE_AN_OPTION)).toBeNull();
    // The choice can be changed, by a press or by the arrow keys, and still nothing is sent.
    await user.click(within(area).getByRole('radio', { name: /Hold and review/ }));
    expect(within(area).getByRole('button', { name: 'Decide: hold and review tomorrow' })).toBeEnabled();
    expect(chase).not.toBeChecked();
    expect(chase.closest('.sh-option')).not.toHaveClass('sh-option-chosen');
    await user.keyboard('{ArrowUp}');
    expect(chase).toBeChecked();
    expect(within(area).getByRole('button', { name: 'Decide: chase the supplier' })).toBeEnabled();
    await new Promise((r) => setTimeout(r, 100));
    expect(posted(api)).toBe(false);
    await user.click(within(area).getByRole('button', { name: 'Decide: chase the supplier' }));
    await waitFor(() => expect(posted(api)).toBe(true));
    const post = api.calls.find((r) => r.method === 'POST' && r.url.endsWith('/decide'))!;
    expect(((await post.json()) as { optionId: string }).optionId).toBe('chase_supplier');
    // While it is sent, no card can be chosen and the button says what is being decided.
    for (const c of within(area).getAllByRole('radio')) expect(c).toBeDisabled();
    expect(chase).toBeChecked();
    expect(within(area).getByRole('button', { name: 'Decide: chase the supplier' })).toBeDisabled();
  });

  it('marks the option decided, and none can be chosen once decided', async () => {
    mockApi({ startState: 'decided' });
    const d = await getShortage('se-1-PART001-1');
    renderUi(
      <QueryClientProvider client={createQueryClient()}>
        <DecisionArea detail={d} timeZone="Europe/London" onRefresh={() => {}} />
      </QueryClientProvider>,
    );
    const area = screen.getByTestId('decision-area');
    const cards = within(area).getAllByRole('radio');
    for (const c of cards) expect(c).toBeDisabled();
    const chosen = d.shortage.decisionIssue!.chosen!.optionId;
    expect(within(screen.getByTestId(`option-${chosen}`)).getByRole('radio')).toBeChecked();
    expect(within(area).queryByRole('group', { name: 'Decide' })).toBeNull();
  });
});

describe('the saving line', () => {
  afterEach(() => {
    vi.useRealTimers();
  });

  it('changes at its minute to a sentence that stays true, and counts a new minute when it is shown again', async () => {
    mockApi();
    const d = await getShortage('se-1-PART001-1');
    const issue = d.shortage.decisionIssue!;
    const chosen = { optionId: 'ask_dock' as const, comment: '', decidedAt: '2026-12-11T09:12:00Z' };
    const at = (state: typeof issue.state) => ({
      ...d,
      shortage: { ...d.shortage, decisionIssue: { ...issue, state, chosen } },
    });
    const client = createQueryClient();
    const ui = (detail: typeof d) => (
      <QueryClientProvider client={client}>
        <DecisionArea detail={detail} timeZone="Europe/London" onRefresh={() => {}} />
      </QueryClientProvider>
    );
    const FIRST = 'Saving your decision in Supply Chain Orchestrator. This can take up to a minute.';
    const AFTER =
      'Still saving your decision in Supply Chain Orchestrator. Your choice stays marked and nothing is lost: you can wait here or press Back to the board.';
    vi.useFakeTimers();
    const view = renderUi(ui(at('deciding')));
    const status = () => within(screen.getByTestId('decision-area')).getByRole('status');
    expect(status().textContent).toBe(FIRST);
    // One millisecond short of the minute the line names: it still reads as it began.
    act(() => vi.advanceTimersByTime(59_999));
    expect(status().textContent).toBe(FIRST);
    // At the minute the promise is no longer made: the line says what is still true and what the reader may do.
    act(() => vi.advanceTimersByTime(1));
    expect(status().textContent).toBe(AFTER);
    expect(screen.getByTestId('decision-area')).not.toHaveTextContent('This can take up to a minute.');
    // The choice stays marked, and nothing in the area can be pressed a second time.
    expect(
      within(screen.getByTestId('decision-area')).getByRole('button', { name: 'Decide: ask the dock' }),
    ).toBeDisabled();
    // However long it lasts, the line stays.
    act(() => vi.advanceTimersByTime(10 * SAVING_MINUTE_MS));
    expect(status().textContent).toBe(AFTER);
    // A saving line shown again later starts with its first sentence and a minute of its own.
    view.rerender(ui(at('decided')));
    expect(screen.getByTestId('decision-area')).not.toHaveTextContent('saving your decision');
    view.rerender(ui(at('deciding')));
    expect(status().textContent).toBe(FIRST);
    act(() => vi.advanceTimersByTime(SAVING_MINUTE_MS));
    expect(status().textContent).toBe(AFTER);
  });
});
