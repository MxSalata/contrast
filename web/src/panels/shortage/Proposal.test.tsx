import { QueryClientProvider } from '@tanstack/react-query';
import { createQueryClient } from '@/api/hooks';
import { screen, within } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest';
import { getShortage } from '@/api/client';
import type { Proposal, ShortageDetail } from '@/api/types';
import { mockApi } from '@/devmock/testing';
import { axeViolations } from '@/test/a11y';
import { renderUi } from '@/test/render';
import { Options, ProposalBlock } from './OptionsAndProposal';
import { factTags, reasonText, type ProposalNow } from './proposal';
import { analysisRanLine, factTagLabel, factTagWords } from './words';

const EPISODE = 'se-1-PART001-1';

/** The Friday shortage of candy canes as the mock answers it, the shipment its rules' pick names, and its two sentences. */
async function friday() {
  mockApi();
  const detail = await getShortage(EPISODE);
  const pick = detail.shortage.decisionIssue!.options.find((o) => o.optionId === detail.evidence.rulesPick)!;
  const shipmentId = pick.shipmentId!;
  // The development mock now gives its proposal the newer fields; the block is checked against an answer without
  // them, and each test adds what it needs.
  const {
    lines: _lines,
    provider: _provider,
    model: _model,
    ...rules
  } = detail.evidence.proposal! as ProposalNow;
  return { detail, shipmentId, rules: rules as Proposal };
}

/** The same answer with another proposal in it, in the shape the API gives (with or without its newer fields). */
const withProposal = (detail: ShortageDetail, proposal: ProposalNow | null): ShortageDetail => ({
  ...detail,
  evidence: { ...detail.evidence, proposal: proposal as Proposal | null },
});

/** The rules' proposal with its two reasons, each citing the fact it rests on. */
function rulesWithLines(rules: Proposal, shipmentId: string, over: Partial<ProposalNow> = {}): ProposalNow {
  return {
    ...rules,
    lines: [
      { text: rules.rendered[0], factIds: [`shipment:${shipmentId}`] },
      { text: rules.rendered[1], factIds: [`effect:${shipmentId}`] },
    ],
    provider: null,
    model: null,
    ...over,
  };
}

/** The proposal block with what its tags point at: the options, a row for the shipment, and the effect line. */
function show(detail: ShortageDetail, shipmentId: string) {
  return renderUi(
    <QueryClientProvider client={createQueryClient()}>
      <table>
        <tbody>
          <tr data-testid={`inbound-${shipmentId}`}>
            <td>{shipmentId}</td>
          </tr>
        </tbody>
      </table>
      <Options detail={detail} />
      <ProposalBlock detail={detail} />
    </QueryClientProvider>,
  );
}

const scrolled: Element[] = [];
beforeEach(() => {
  scrolled.length = 0;
  Element.prototype.scrollIntoView = vi.fn(function (this: Element) {
    scrolled.push(this);
  });
});
afterEach(() => vi.unstubAllGlobals());

describe('the proposal block', () => {
  it("shows the rules' proposal with each reason and the evidence it rests on, as drawn", async () => {
    const { detail, shipmentId, rules } = await friday();
    show(withProposal(detail, rulesWithLines(rules, shipmentId)), shipmentId);
    const block = screen.getByTestId('proposal-block');
    // How the options were ranked stands beside their heading, once; the block under its own closed heading holds the
    // ranking and the reasons.
    expect(within(block).queryByRole('heading', { name: 'Proposal' })).toBeNull();
    const chip = screen.getByTestId('proposal-source');
    expect(chip.closest('[data-kit-tour="shortage-options"]')).not.toBeNull();
    expect(chip.textContent).toBe('Ranked by rules');
    expect(chip).toHaveAccessibleDescription(
      'A language model may re-rank the options the rules allow when a provider, a priced model and its key are set; they are not all set here.',
    );
    expect(within(block).getByText('Rank: A, then B, then C.')).toHaveAttribute(
      'data-testid',
      'proposal-rank',
    );
    expect(within(block).getByTestId('proposal-lead')).toHaveTextContent(
      'Reasons, each with the evidence it rests on:',
    );
    expect(within(block).getByTestId('proposal-rank').parentElement).toHaveTextContent(
      'Rank: A, then B, then C. Reasons, each with the evidence it rests on:',
    );
    const reasons = within(block).getByRole('list', { name: 'Reasons' });
    const items = within(reasons).getAllByRole('listitem');
    expect(items).toHaveLength(2);
    expect(items[0]).toHaveAttribute('data-testid', 'proposal-line-1');
    // The first reason names the shipment by its supplier, as the table of undelivered shipments does: the start of
    // its id, which the answer's sentence carries, is left out.
    const short = shipmentId.slice(0, 8);
    expect(rules.rendered[0]).toContain(`Shipment ${short} from Prairie Crunch Snacks`);
    expect(items[0]).toHaveTextContent(
      rules.rendered[0].replace(`Shipment ${short} from`, 'The shipment from'),
    );
    expect(items[0]).not.toHaveTextContent(short);
    expect(items[1]).toHaveTextContent(rules.rendered[1]);

    // Each tag says what pressing it does: it shows the evidence the reason rests on.
    const ship = within(items[0]).getByRole('button', { name: 'See the shipment' });
    expect(ship).toHaveAttribute('data-testid', 'proposal-tag-1-shipment');
    expect(ship).toHaveAttribute('data-fact-ids', `shipment:${shipmentId}`);
    expect(ship).toHaveAttribute('data-fact-ids', `shipment:${shipmentId}`);
    const effect = within(items[1]).getByRole('button', { name: 'See the effect' });
    expect(effect).toHaveAttribute('data-testid', 'proposal-tag-2-effect');
    expect(effect).toHaveAttribute('data-fact-ids', `effect:${shipmentId}`);
    expect(await axeViolations(block)).toEqual([]);
  });

  it("scrolls to the shipment row, the option and the shipment's row for an effect a tag names", async () => {
    const { detail, shipmentId, rules } = await friday();
    const p = rulesWithLines(rules, shipmentId, {
      lines: [
        { text: rules.rendered[0], factIds: [`shipment:${shipmentId}`, 'option:ask_dock'] },
        { text: rules.rendered[1], factIds: [`effect:${shipmentId}`] },
      ],
    });
    show(withProposal(detail, p), shipmentId);
    const user = userEvent.setup();
    await user.click(screen.getByTestId('proposal-tag-1-shipment'));
    expect(scrolled.at(-1)).toBe(screen.getByTestId(`inbound-${shipmentId}`));
    const option = screen.getByTestId('proposal-tag-1-option');
    expect(option).toHaveTextContent(/^See option A$/);
    await user.click(option);
    expect(scrolled.at(-1)).toBe(screen.getByTestId('option-ask_dock'));
    await user.click(screen.getByTestId('proposal-tag-2-effect'));
    // The effect's own box is gone: its figures are in the shipment's row, under "If received alone".
    expect(scrolled.at(-1)).toBe(screen.getByTestId(`inbound-${shipmentId}`));
    expect(Element.prototype.scrollIntoView).toHaveBeenLastCalledWith({
      block: 'center',
      behavior: 'smooth',
    });
  });

  it('counts several facts of one type in one tag, and names a fact the view does not show without a link', async () => {
    const { detail, shipmentId, rules } = await friday();
    const four = detail.evidence.inbound.slice(0, 4).map((s) => `shipment:${s.shipmentId}`);
    expect(four).toHaveLength(4);
    const supplier = `supplier:${detail.evidence.inbound[0].supplierId}/committed`;
    const p = rulesWithLines(rules, shipmentId, {
      lines: [{ text: rules.rendered[0], factIds: [...four, supplier, four[0]] }],
    });
    show(withProposal(detail, p), shipmentId);
    const tag = screen.getByTestId('proposal-tag-1-shipment');
    expect(tag).toHaveTextContent(/^See 4 shipments$/);
    expect(tag).toHaveAttribute('data-fact-ids', four.join(' '));
    const record = screen.getByTestId('proposal-tag-1-supplier');
    expect(record).toHaveTextContent(/^Evidence: supplier record$/);
    expect(record.tagName).not.toBe('BUTTON');
    expect(record).toHaveAttribute('data-fact-ids', supplier);
  });

  it("shows a model's proposal by the model it names, with the same tags", async () => {
    const { detail, shipmentId, rules } = await friday();
    const p = rulesWithLines(rules, shipmentId, {
      source: 'model',
      aiMode: 'live',
      fallbackReason: null,
      provider: 'openai',
      model: 'gpt-4.1-mini',
      ranking: ['ask_dock', 'hold_review', 'chase_supplier'],
    });
    show(withProposal(detail, p), shipmentId);
    expect(screen.getByTestId('proposal-source')).toHaveTextContent(
      /^Ranked by gpt-4\.1-mini, within the rules$/,
    );
    expect(screen.getByTestId('proposal-source')).toHaveAccessibleDescription(
      'A language model may re-rank the options the rules allow when a provider, a priced model and its key are set; they are set here.',
    );
    expect(screen.getByTestId('proposal-rank')).toHaveTextContent(/^Rank: A, then C, then B\.$/);
    expect(screen.getByTestId('proposal-tag-1-shipment')).toHaveTextContent(/^See the shipment$/);
    expect(screen.getByTestId('proposal-tag-2-effect')).toHaveTextContent(/^See the effect$/);
    expect(analysisRanLine(p)).toBe('Analysis ran with the model openai gpt-4.1-mini.');
  });

  it.each([
    ['no_key', 'rules', null, 'Ranked by rules'],
    ['switched_off', 'rules', null, 'Ranked by rules: no language model is asked here'],
    ['budget_spent', 'rules', null, "Ranked by rules: the day's AI budget is spent"],
    ['timeout', 'live', 'openai', 'Ranked by rules: the model did not answer in time'],
    ['provider_error', 'live', 'openai', "Ranked by rules: the model's provider answered with an error"],
    ['output_refused', 'live', 'openai', "Ranked by rules: the model's answer was refused"],
    [
      'model_not_priced',
      'rules',
      null,
      "Ranked by rules: the model's price is not listed, so it was not asked",
    ],
  ] as const)(
    'says the rules made the proposal, and why, when the reason is %s',
    async (reason, aiMode, provider, words) => {
      const { detail, shipmentId, rules } = await friday();
      const p = rulesWithLines(rules, shipmentId, {
        aiMode,
        fallbackReason: reason,
        provider,
        model: provider ? 'gpt-4.1-mini' : null,
      });
      show(withProposal(detail, p), shipmentId);
      expect(screen.getByTestId('proposal-source').textContent).toBe(words);
      expect(screen.getByTestId('proposal-tag-1-shipment')).toBeInTheDocument();
      expect(analysisRanLine(p)).toBe('Analysis ran in Rules mode.');
    },
  );

  it('says how a stored proposal was made when it is read later, from what was recorded with it', async () => {
    const { detail, shipmentId, rules } = await friday();
    // A model's proposal written before reasons carried their evidence: its lines are filled from its sentences,
    // each with no fact, and its provider and model from the record.
    const stored = rulesWithLines(rules, shipmentId, {
      source: 'model',
      aiMode: 'live',
      fallbackReason: null,
      provider: 'openai',
      model: 'gpt-4.1-mini',
      lines: rules.rendered.map((text) => ({ text, factIds: [] })),
    });
    show(withProposal(detail, stored), shipmentId);
    expect(screen.getByTestId('proposal-source')).toHaveTextContent(
      'Ranked by gpt-4.1-mini, within the rules',
    );
    const items = within(screen.getByRole('list', { name: 'Reasons' })).getAllByRole('listitem');
    expect(items.map((i) => i.textContent)).toEqual(rules.rendered);
    expect(screen.queryByRole('button', { name: /shipment|effect/ })).toBeNull();
  });

  it('draws a proposal without lines as before: its sentences, no tags and no lead-in', async () => {
    const { detail, shipmentId, rules } = await friday();
    expect('lines' in rules).toBe(false);
    show(withProposal(detail, rules), shipmentId);
    expect(screen.getByTestId('proposal-source')).toHaveTextContent('Ranked by rules');
    expect(screen.getByText('Rank: A, then B, then C.')).toBeInTheDocument();
    expect(screen.queryByTestId('proposal-lead')).toBeNull();
    const items = within(screen.getByRole('list', { name: 'Reasons' })).getAllByRole('listitem');
    expect(items.map((i) => i.textContent)).toEqual(rules.rendered);
    expect(screen.queryByTestId(/^proposal-tag-/)).toBeNull();
    expect(analysisRanLine(rules)).toBe('Analysis ran in Rules mode.');
  });

  it('says it is analysing while there is no proposal yet', async () => {
    const { detail, shipmentId } = await friday();
    show(withProposal(detail, null), shipmentId);
    expect(screen.getByTestId('proposal-analysing')).toHaveTextContent('Analysing');
    expect(screen.queryByTestId('proposal-source')).toBeNull();
    expect(analysisRanLine(null)).toBe('');
  });
});

describe('the tags of a reason', () => {
  it('gives one tag per fact type in order of first appearance, and types an id without one as a fact', async () => {
    const { detail } = await friday();
    const options = detail.shortage.decisionIssue!.options;
    const tags = factTags(
      {
        text: 'x',
        factIds: ['shortage:se-1', 'option:hold_review', 'odd', 'option:ask_dock', 'part:PART001', 'odd'],
      },
      options,
    );
    expect(tags.map((t) => [t.type, t.words, t.target])).toEqual([
      ['shortage', 'shortage', null],
      ['option', '2 options', 'option-hold_review'],
      ['fact', 'fact', null],
      ['part', 'ingredient', null],
    ]);
    expect(tags[1].factIds).toEqual(['option:hold_review', 'option:ask_dock']);
  });

  it("links an effect to the effect line where it shows the same shipment, else to that shipment's row", () => {
    const line = { text: 'x', factIds: ['effect:abc'] };
    expect(factTags(line, [], 'abc')[0].target).toBe('effect-line');
    // Another shipment's effect is in its own row of the undelivered shipments, under "If received alone".
    expect(factTags(line, [], 'def')[0]).toMatchObject({ target: 'inbound-abc', label: 'See the effect' });
    expect(factTags(line, [], null)[0]).toMatchObject({ target: 'inbound-abc', label: 'See the effect' });
    // With the shipment's own tag in the same reason, an effect that leads to that same row is not a second tag.
    const pair = { text: 'x', factIds: ['shipment:abc', 'effect:abc'] };
    const both = (shown: string) => factTags(pair, [], shown).map((t) => [t.type, t.target]);
    expect(both('def')).toEqual([['shipment', 'inbound-abc']]);
    expect(both('abc')).toEqual([
      ['shipment', 'inbound-abc'],
      ['effect', 'effect-line'],
    ]);
    // Several effects in one tag have no one place to lead to.
    expect(factTags({ text: 'x', factIds: ['effect:abc', 'effect:def'] }, [], null)[0]).toMatchObject({
      target: null,
      label: 'Evidence: 2 effects',
    });
  });

  it('has words for every fact type, one and several', () => {
    // A tag that leads to its evidence says so; one that has no place on the view names the evidence.
    expect(factTagLabel('shipment', 1, undefined, true)).toBe('See the shipment');
    expect(factTagLabel('shipment', 3, undefined, true)).toBe('See 3 shipments');
    expect(factTagLabel('option', 1, 'B', true)).toBe('See option B');
    expect(factTagLabel('supplier', 1, undefined, false)).toBe('Evidence: supplier record');
    expect(factTagLabel('order', 2, undefined, false)).toBe('Evidence: 2 orders');
    // A reason keeps its words where it names no shipment by id, and loses only the id of a shipment it cites.
    const id = 'd9882c88-e199-4d8b-a7c6-42243814230c';
    expect(
      reasonText({ text: 'Shipment d9882c88 from Cocoa Ridge is late.', factIds: [`shipment:${id}`] }),
    ).toBe('The shipment from Cocoa Ridge is late.');
    expect(reasonText({ text: 'Shipment d9882c88 from Cocoa Ridge is late.', factIds: ['effect:x'] })).toBe(
      'Shipment d9882c88 from Cocoa Ridge is late.',
    );
    expect(reasonText({ text: 'Asking costs nothing.', factIds: [`shipment:${id}`] })).toBe(
      'Asking costs nothing.',
    );
    expect(factTagWords('order', 3)).toBe('3 orders');
    expect(factTagWords('skip', 1)).toBe('lot passed over');
    expect(factTagWords('line', 2)).toBe('2 order lines');
    expect(factTagWords('option', 1, 'B')).toBe('option B');
    expect(factTagWords('something', 5)).toBe('5 facts');
    expect(factTagWords('constructor', 1)).toBe('fact');
  });
});
