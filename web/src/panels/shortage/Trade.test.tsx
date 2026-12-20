import { screen, waitFor, within } from '@testing-library/react';
import { afterEach, describe, expect, it, vi } from 'vitest';
import { getShortage } from '@/api/client';
import * as W from '@/api/words';
import { gate } from '@/devmock/testing';
import { endReturn } from '@/routes';
import { renderPage } from '@/test/app';
import { boardAction, clearsDueNowOf, lineText, plainForms } from '@/panels/board/firstLine';

const EPISODE = 'se-1-PART001-1';

afterEach(() => {
  endReturn();
  vi.unstubAllGlobals();
  window.location.hash = '';
  localStorage.clear();
});

describe("the trade under a shortage's line on the board", () => {
  it('waits in its kept room while the advice is worked out, and shows once the act is named', async () => {
    // The analysis is held on the mock's own clock, so a slow run never sees it end before the waiting is checked.
    let clock = Date.now();
    renderPage('#/', { startState: 'analysing', analysisMs: 4000, now: () => clock });
    const line = await screen.findByTestId(`shortage-line-${EPISODE}`);
    await waitFor(() => expect(line).toHaveTextContent(/Analysing\.$/));
    // The shortage's answer is in (the board's table and the line are drawn from it), yet what a delivery costs waits
    // for the act it weighs: the line under it stays empty, the same element, its room kept.
    await screen.findByTestId('order-row-93');
    const trade = screen.getByTestId(`shortage-trade-${EPISODE}`);
    await new Promise((r) => setTimeout(r, 600));
    expect(line).toHaveTextContent(/Analysing\.$/);
    expect(trade).toHaveAttribute('data-state', 'waiting');
    expect(trade).toBeEmptyDOMElement();
    clock += 4000;
    await waitFor(() => expect(line).toHaveAttribute('data-action', 'shown'), { timeout: 20_000 });
    await waitFor(() => expect(trade).toHaveAttribute('data-state', 'shown'));
    expect(screen.getByTestId(`shortage-trade-${EPISODE}`)).toBe(trade);
    expect(trade).toHaveTextContent(/^Today's \d+ packs free \d+ orders, none lost\. The late \d+ free/);
  }, 30_000);

  it("keeps the line's room from the first paint and fills it when the shortage's answer arrives", async () => {
    const held = gate();
    renderPage('#/', {
      answerDelayMs: (path, method) =>
        method === 'GET' && path === `/shortages/${EPISODE}` ? held.closed : 0,
    });
    const line = await screen.findByTestId(`shortage-line-${EPISODE}`);
    // While the shortage's answer is on its way the line names the wait, with what it waits for as its tooltip:
    // "Decision needed." is never shown to be written over by the action.
    expect(line).toHaveTextContent(
      /^Candy canes short: 3 orders due now blocked\. Reading the recommended action\.\.\.$/,
    );
    expect(line).not.toHaveTextContent('Checking.');
    expect(line).toHaveAttribute('data-action', 'waiting');
    const wait = screen.getByTestId(`board-line-wait-${EPISODE}`);
    expect(wait).toHaveTextContent(/^Reading the recommended action\.\.\.$/);
    expect(wait).toHaveAccessibleDescription('The recommended action is being read. It appears here next.');
    expect(screen.queryByTestId(`board-line-action-${EPISODE}`)).toBeNull();
    // The board does not wait for the shortage's answer: its table is drawn while the line is still empty.
    await screen.findByTestId('order-row-93');
    const trade = screen.getByTestId(`shortage-trade-${EPISODE}`);
    expect(trade).toHaveClass('app-shortage-trade');
    expect(trade).toHaveAttribute('data-state', 'waiting');
    expect(trade).toBeEmptyDOMElement();
    expect(line).not.toHaveTextContent(W.DECISION_NEEDED);
    held.open();
    const d = await getShortage(EPISODE);
    // Each delivery in words, the one the rules pick first, with no label and no net.
    const both = lineText(plainForms(d).forms[0]);
    expect(both).toMatch(
      /^Today's \d+ packs free \d+ orders, none lost\. The late \d+ free \d+, but lose \d+ ready orders\.$/,
    );
    await waitFor(() => expect(trade).toHaveTextContent(both));
    // The cost, from its verb on, is its own element, in the short state's colour and weight 700.
    const lost = within(trade).getByTestId('shortage-trade-lost');
    expect(lost).toHaveAttribute('data-state', 'short');
    expect(lost.textContent).toMatch(/^lose \d+ ready orders$/);
    expect(lost.style.color).toBe('var(--kit-state-short-text)');
    expect(lost.style.fontWeight).toBe('700');
    expect(lost).toHaveClass('app-act');
    // The same element, so the room it held is the room it fills.
    expect(screen.getByTestId(`shortage-trade-${EPISODE}`)).toBe(trade);
    expect(trade).toHaveAttribute('data-state', 'shown');
    expect(trade).toHaveAttribute('data-lines', 'both');
    expect(trade).toHaveAttribute('data-form', 'words');
    // The line opens on the action the rules put first, with its ingredient, then what it clears; the link it
    // describes says the same.
    const action = `${boardAction(d, true)} ${clearsDueNowOf(d)}`;
    expect(action).toBe(
      "Ask the dock about today's 117 packs of candy canes. They clear all 3 orders due now.",
    );
    expect(line).toHaveTextContent(action);
    expect(line).toHaveAttribute('data-action', 'shown');
    expect(line).toHaveAttribute('data-act', 'first');
    // The action alone in weight 700, in the face that has a bold cut; the sentence after it in the regular weight.
    const strong = screen.getByTestId(`board-line-action-${EPISODE}`);
    expect(strong.textContent).toBe(boardAction(d, true));
    expect(line.firstElementChild).toBe(strong);
    expect(getComputedStyle(strong).fontWeight).toBe('700');
    expect(strong).toHaveClass('app-act');
    expect(getComputedStyle(line.closest('p')!).fontWeight).toBe('400');
    expect(screen.queryByTestId(`board-line-wait-${EPISODE}`)).toBeNull();
    const shortages = screen.getByRole('region', { name: 'Shortages' });
    expect(within(shortages).getByRole('link', { name: 'See the shortage' })).toHaveAccessibleDescription(
      action,
    );
  }, 60_000);

  it('keeps "Decision needed." where the shortage\'s answer cannot be read', async () => {
    renderPage('#/', { lostAnswer: (path, method) => method === 'GET' && path === `/shortages/${EPISODE}` });
    const line = await screen.findByTestId(`shortage-line-${EPISODE}`);
    await waitFor(
      () =>
        expect(line).toHaveTextContent(`Candy canes short: 3 orders due now blocked. ${W.DECISION_NEEDED}`),
      {
        timeout: 30_000,
      },
    );
    expect(line).toHaveAttribute('data-action', 'none');
    expect(screen.getByTestId(`shortage-trade-${EPISODE}`)).toBeEmptyDOMElement();
  }, 60_000);
});
