import { Badge, Box, Group, List, Paper, Text, Title } from '@mantine/core';
import { IconBolt, IconCircleCheck, IconRobot } from '@tabler/icons-react';
import { useId } from 'react';
import { count, daysBetween, quantityWithUnit, sentenceDate, unitsName } from '@/api/format';
import { useAnalysisAsked } from '@/api/hooks';
import {
  lostByPartOf,
  type ConditionalEffect,
  type InboundView,
  type Option,
  type OptionId,
  type ShortageDetail,
} from '@/api/types';
import * as W from '@/api/words';
import { Hint } from '@/kit/components/Hint';
import { sameShipmentDock, sameShipmentSupplier } from './afterWords';
import { gainedDueNowOf, inboundStatusInSentence, suggestedShipment } from './inbound';
import {
  effectLines,
  holdLines,
  unknownLines,
  COSTS,
  GAINS,
  type CardEffect,
  type CardLines,
} from './optionWords';
import {
  analysed,
  factTags,
  reasonText,
  showFact,
  shownProposal,
  type FactTag,
  type ProposalNow,
} from './proposal';
import * as V from './viewWords';
import * as P from './words';

const quantityOf = (s: InboundView, partId: string) =>
  s.lines.filter((l) => l.partId === partId).reduce((n, l) => n + l.quantity, 0);

const shipmentOf = (detail: ShortageDetail, option: Option) =>
  option.shipmentId
    ? (detail.evidence.inbound.find((s) => s.shipmentId === option.shipmentId) ?? null)
    : null;

/**
 * What receiving the shipment an option names would change, as the answer gives it on the option itself (`effect`, the
 * same figures as that shipment's own effect); null where the answer does not carry it or it was not calculated.
 */
type OptionNow = Option & { effect?: ConditionalEffect | null };
export function optionEffect(option: Option): CardEffect | null {
  const e = (option as OptionNow).effect;
  return e ? cardEffectOf(e) : null;
}

function cardEffectOf(e: ConditionalEffect): CardEffect | null {
  if (!e.computed || e.ordersGained === null || e.ordersLost === null || e.netOrders === null) return null;
  return {
    ordersGained: e.ordersGained,
    ordersLost: e.ordersLost,
    netOrders: e.netOrders,
    gainedDueNow: e.gainedDueNow ?? null,
    lostByPart: lostByPartOf(e),
  };
}

/**
 * A card's two fixed lines, what choosing the option gains and what it costs, from the answer alone: for an option
 * about a shipment, that shipment's effect as the option carries it (or, where the option leaves it out, the same
 * shipment's effect in the evidence), with no figure while it is not worked out; for holding the orders, the shortage's
 * blocked orders, which stay blocked. Null for an option not open for this decision, and for one about a shipment the
 * answer does not name yet.
 */
export function optionLines(detail: ShortageDetail, option: Option): CardLines | null {
  if (!option.legal) return null;
  const { overdue, today, total } = detail.shortage.figures.blockedOrders;
  if (option.optionId === 'hold_review') return holdLines({ dueNow: overdue + today, total });
  const ship = shipmentOf(detail, option);
  const given = (option as OptionNow).effect ?? ship?.whatItFrees ?? null;
  if (!given) return null;
  const effect = cardEffectOf(given);
  if (effect) return effectLines(effect, overdue + today);
  return unknownLines(!!(given.calculating ?? ship?.whatItFrees.calculating));
}

/** The option's title: its label, and for an option about a shipment, which shipment: "Ask the dock: Prairie Crunch
 * Snacks, 117 packs". Its dates stand on the quiet line under it (`optionDatesLine`). */
export function optionTitle(detail: ShortageDetail, option: Option): string {
  const label = W.OPTION_LABELS[option.optionId];
  const ship = shipmentOf(detail, option);
  if (!ship) return label;
  const qty = quantityOf(ship, detail.shortage.partId);
  const unit = unitsName(detail.shortage.partName);
  return `${label}: ${ship.supplierName}, ${count(qty)} ${qty === 1 && unit === 'packs' ? 'pack' : unit}`;
}

/**
 * The quiet line under an option's title: its shipment's dates, "Expected today · promised Sun 13 Dec"; for a shipment
 * past its promised date, how late it is, and on the chase card the supplier's on-time share, "2 days late · 67% on
 * time". Null for an option that names no shipment. Where the dock and the chase cards both name this one shipment (after
 * a receipt the late one may be the only one left) and it may already be in (past its promised date, or expected by the
 * planning date), the two lines say what each act is instead: "2 days late: may already be at the dock" and "If not at
 * the dock: ask for a date · 67% on time".
 */
export function optionDatesLine(detail: ShortageDetail, option: Option): string | null {
  const ship = shipmentOf(detail, option);
  if (!ship) return null;
  const planningDate = detail.context.planningDate;
  const late = ship.pastCommitted ? Math.max(0, daysBetween(ship.committed, planningDate)) : 0;
  const record = option.optionId === 'chase_supplier' ? ship.supplierRecord : null;
  const share = record?.onTimeCommitted;
  const onTime = share && share.tenths !== null ? Math.round(share.tenths / 10) : null;
  const promised = sentenceDate(ship.committed, planningDate);
  const expected = !ship.eta
    ? null
    : daysBetween(ship.eta, planningDate) === 0
      ? 'today'
      : sentenceDate(ship.eta, planningDate);
  const dates = V.optionDates({ expected, promised, late, onTime });
  const options = detail.shortage.decisionIssue?.options ?? [];
  const dock = options.find((o) => o.optionId === 'ask_dock');
  const chase = options.find((o) => o.optionId === 'chase_supplier');
  const mayBeIn = late > 0 || (!!ship.eta && daysBetween(ship.eta, planningDate) >= 0);
  if (dock?.legal && chase?.legal && dock.shipmentId === chase.shipmentId && mayBeIn) {
    if (option.optionId === 'ask_dock') return sameShipmentDock(dates);
    if (option.optionId === 'chase_supplier') return sameShipmentSupplier(onTime);
  }
  return dates;
}

/**
 * Under the options' heading, where the rules pick a shipment and the table's marked row names another: one line that
 * joins the two. Asking reserves nothing and receiving is a separate step; the marked row's shipment, with its own
 * figures, would free orders by itself. Nothing is said where the pick is the marked shipment, or no row is marked.
 */
function OptionsJoin({ detail, options }: { detail: ShortageDetail; options: Option[] }) {
  const marked = suggestedShipment(detail.evidence.inbound);
  const pick = options.find((o) => o.optionId === detail.evidence.rulesPick);
  const asking = options.some((o) => o.optionId === 'ask_dock' || o.optionId === 'chase_supplier');
  if (!marked || !asking || !pick?.shipmentId || pick.shipmentId === marked.shipmentId) return null;
  const { overdue, today } = detail.shortage.figures.blockedOrders;
  return (
    <Text size="sm" mt={4} className="sh-options-join" data-testid="options-join">
      {P.ASKING_RESERVES_NOTHING}{' '}
      {P.markedFreesAlone({
        supplierName: marked.supplierName,
        quantity: quantityWithUnit(quantityOf(marked, detail.shortage.partId), detail.shortage.partName),
        status: inboundStatusInSentence(marked, detail.context.planningDate),
        ordersGained: marked.whatItFrees.ordersGained ?? 0,
        gainedDueNow: gainedDueNowOf(marked),
        dueNow: overdue + today,
      })}
    </Text>
  );
}

/**
 * The options' heading: where the product's issue analysis keeps them, once it has analysed the issue; the plain words
 * before that, and for a simulated issue, which the product never holds.
 */
export function optionsHeading(detail: ShortageDetail): string {
  const issue = detail.shortage.decisionIssue;
  return issue && !issue.simulated && analysed(issue) ? P.OPTIONS_IN_PRODUCT : W.OPTIONS_HEADING;
}

/**
 * The options the rules produce, in letter order, with the rules' pick marked: a labelled group of which one is chosen.
 * A press anywhere on a card chooses it and the arrow keys move the choice; choosing decides nothing, the button under
 * the cards does. With no `onChoose` nothing can be chosen (the options greyed, decided or being saved): `choice` then
 * marks the option the decision named, if any. Once `settled` (the decision saved or being saved), every other card is
 * greyed and the chosen one says it is the reader's decision; its time is the decided line's, under the cards. While
 * the proposal is older than the evidence (`stale`, after a receipt or a change), every card is greyed and keeps its
 * title and dates but no gains or costs: none of them is still known to be true, and the line under the cards says so.
 */
export function Options({
  detail,
  choice = null,
  onChoose,
  settled = false,
  stale = false,
}: {
  detail: ShortageDetail;
  choice?: OptionId | null;
  onChoose?: (optionId: OptionId) => void;
  settled?: boolean;
  stale?: boolean;
}) {
  const headingId = useId();
  const group = useId();
  const issue = detail.shortage.decisionIssue;
  const options = [...(issue?.options ?? [])].sort((a, b) => a.letter.localeCompare(b.letter));
  const coming = issue?.state === 'raising' || issue?.state === 'analysing';
  const asked = useAnalysisAsked(detail);
  return (
    <Box className="sh-block sh-options-block" data-kit-tour="shortage-options">
      {/* The heading, and at its right how the options were ranked, or what the ranking waits for. */}
      <Group justify="space-between" align="center" gap="xs" wrap="wrap" className="sh-options-heading">
        <Title order={3} className="sh-h3" id={headingId}>
          {optionsHeading(detail)}
        </Title>
        <ProposalState detail={detail} asked={asked} />
      </Group>
      <OptionsJoin detail={detail} options={options} />
      <div role="radiogroup" aria-labelledby={headingId} className="sh-options" data-testid="option-cards">
        {options.map((o) => {
          const pick = o.optionId === detail.evidence.rulesPick;
          const chosen = choice === o.optionId;
          const greyed = !o.legal || coming || stale || (settled && !chosen);
          const lines = stale ? null : optionLines(detail, o);
          const dates = stale ? null : optionDatesLine(detail, o);
          const hold = o.optionId === 'hold_review';
          const id = `${group}-${o.optionId}`;
          return (
            <div key={o.optionId} data-testid={`option-${o.optionId}`} className="sh-option-item">
              <Paper
                component="label"
                withBorder
                radius="md"
                p="xs"
                className={`sh-option${pick ? ' sh-option-pick' : ''}${greyed ? ' sh-option-greyed' : ''}${chosen ? ' sh-option-chosen' : ''}${onChoose && o.legal ? ' sh-option-open' : ''}`}
              >
                <input
                  type="radio"
                  className="sh-option-radio"
                  name={group}
                  value={o.optionId}
                  checked={chosen}
                  disabled={!onChoose || !o.legal}
                  onChange={() => onChoose?.(o.optionId)}
                  aria-labelledby={`${id}-letter ${id}-title`}
                  aria-describedby={[
                    pick ? `${id}-pick` : '',
                    hold ? `${id}-eyebrow` : '',
                    dates ? `${id}-dates` : '',
                    lines ? `${id}-gains ${id}-costs` : '',
                  ]
                    .filter(Boolean)
                    .join(' ')}
                />
                <span className="sh-option-mark" aria-hidden />
                <span className="sh-letter" id={`${id}-letter`}>
                  {o.letter}
                </span>
                {/* The card's eyebrow, in its letter's row, so every title starts at one height: the rules' pick, the
                    reader's decision, and what holding does. */}
                <Group
                  gap={6}
                  wrap="wrap"
                  className="sh-option-eyebrow"
                  data-testid={`option-eyebrow-${o.optionId}`}
                >
                  {settled && chosen ? (
                    <Badge
                      variant="light"
                      color="green"
                      radius="xl"
                      tt="none"
                      data-testid="your-decision"
                      leftSection={<IconCircleCheck size={13} aria-hidden />}
                    >
                      {P.YOUR_DECISION}
                    </Badge>
                  ) : null}
                  {pick ? (
                    <Badge
                      id={`${id}-pick`}
                      data-kit-tour="shortage-pick"
                      variant="outline"
                      color="gray"
                      radius="xl"
                      tt="none"
                      leftSection={<IconCircleCheck size={13} aria-hidden />}
                    >
                      {coming ? W.RULES_PICK_COMING : W.RULES_PICK}
                    </Badge>
                  ) : hold && !(settled && chosen) ? (
                    <Text size="xs" c="dimmed" id={`${id}-eyebrow`} className="sh-option-eyebrow-words">
                      {V.EYEBROW_HOLD}
                    </Text>
                  ) : null}
                </Group>
                <Text fw={700} id={`${id}-title`} className="sh-option-head">
                  {optionTitle(detail, o)}
                </Text>
                <Text
                  size="xs"
                  c="dimmed"
                  id={dates ? `${id}-dates` : undefined}
                  className="sh-option-dates"
                  data-testid={`option-dates-${o.optionId}`}
                >
                  {dates}
                </Text>
                {lines ? (
                  <div className="sh-option-effect" data-testid={`option-effect-${o.optionId}`}>
                    <Text
                      className="sh-option-line"
                      id={`${id}-gains`}
                      data-testid={`option-gains-${o.optionId}`}
                    >
                      <span className="sh-option-label">{GAINS}</span> {lines.gains}
                    </Text>
                    <Text
                      className="sh-option-line"
                      id={`${id}-costs`}
                      data-testid={`option-costs-${o.optionId}`}
                    >
                      <span className="sh-option-label">{COSTS}</span> {lines.costs}
                    </Text>
                  </div>
                ) : null}
                <Box className="sh-option-rest">{!o.legal ? <Text size="sm">{W.NOT_OPEN}</Text> : null}</Box>
              </Paper>
            </div>
          );
        })}
      </div>
    </Box>
  );
}

/**
 * Beside the options' heading: how they were ranked ("Ranked by rules", its note on hover and for a reader of words),
 * or, while the product has not analysed the issue, the word for what the ranking waits for.
 */
function ProposalState({ detail, asked }: { detail: ShortageDetail; asked: boolean }) {
  const proposal: ProposalNow | null = shownProposal(detail);
  return (
    <Group gap={6} wrap="nowrap" data-testid="fix-pick" className="sh-options-state">
      {proposal ? (
        <Hint label={P.proposalRankingNote(proposal)}>
          <Badge
            data-testid="proposal-source"
            variant="light"
            color="gray"
            radius="xl"
            tt="none"
            leftSection={
              proposal.source === 'rules' ? (
                <IconBolt size={13} aria-hidden />
              ) : (
                <IconRobot size={13} aria-hidden />
              )
            }
          >
            {P.proposalSourceLine(proposal)}
          </Badge>
        </Hint>
      ) : (
        <Text size="sm" c="dimmed" data-testid="fix-pick-wait">
          {P.proposalWaitWord(detail.shortage.decisionIssue?.state ?? null, asked)}
        </Text>
      )}
    </Group>
  );
}

/** The tags beside one reason: a button for a fact the view shows elsewhere, plain text for the rest. */
function Tags({ n, tags }: { n: number; tags: FactTag[] }) {
  return tags.map((t) => {
    const common = {
      'data-testid': `proposal-tag-${n}-${t.type}`,
      'data-fact-ids': t.factIds.join(' '),
      variant: 'default' as const,
      radius: 'sm' as const,
      tt: 'none' as const,
      fw: 500,
      fz: 'xs',
      ml: 6,
    };
    const target = t.target;
    return target ? (
      <Badge
        {...common}
        key={t.type}
        component="button"
        type="button"
        className="mantine-focus-auto"
        style={{ cursor: 'pointer' }}
        onClick={() => showFact(target)}
      >
        {t.label}
      </Badge>
    ) : (
      <Badge {...common} key={t.type}>
        {t.label}
      </Badge>
    );
  });
}

/**
 * The proposal's ranking and each reason with the evidence it rests on, under "How the options were ranked" (how it was
 * made stands beside the options' heading). A reason's tags lead to the shipment's row or the option's card. Where the
 * rules' pick's shipment has no worked-out effect, why, after the basis the workspace judges lateness by.
 */
export function ProposalBlock({
  detail,
  asked = true,
  overdueBasis = 'past_committed',
}: {
  detail: ShortageDetail;
  /** Whether its analysis was asked for, or comes by itself: until then it does not say "Analysing". */
  asked?: boolean;
  overdueBasis?: 'past_committed' | 'past_eta';
}) {
  const proposal: ProposalNow | null = shownProposal(detail);
  const options = detail.shortage.decisionIssue?.options ?? [];
  const letter = (id: string) => options.find((o) => o.optionId === id)?.letter ?? id;
  const lines = proposal?.lines?.length ? proposal.lines : null;
  return (
    <Box className="sh-proposal" data-kit-tour="shortage-proposal" data-testid="proposal-block">
      {proposal ? (
        <>
          <Text size="sm">
            <span data-testid="proposal-rank">{W.rankLine(proposal.ranking.map(letter))}</span>
            {lines ? (
              <>
                {' '}
                <span data-testid="proposal-lead">{P.REASONS_LEAD}</span>
              </>
            ) : null}
          </Text>
          <List size="sm" mt={4} spacing={4} aria-label={P.REASONS_LIST} data-testid="proposal-lines">
            {lines
              ? lines.map((line, i) => (
                  <List.Item key={`${i}-${line.text}`} data-testid={`proposal-line-${i + 1}`}>
                    {reasonText(line)}
                    <Tags n={i + 1} tags={factTags(line, options)} />
                  </List.Item>
                ))
              : proposal.rendered.map((text, i) => (
                  <List.Item key={`${i}-${text}`} data-testid={`proposal-line-${i + 1}`}>
                    {text}
                  </List.Item>
                ))}
          </List>
        </>
      ) : (
        <Text size="sm" data-testid="proposal-analysing">
          {P.proposalWaitWord(detail.shortage.decisionIssue?.state ?? null, asked)}
        </Text>
      )}
      <EffectsLimit detail={detail} overdueBasis={overdueBasis} />
    </Box>
  );
}

/**
 * Where the rules' pick names a shipment whose effect was not worked out: that it was not, and why, after the basis the
 * workspace judges lateness by. Nothing while it is being worked out or once it is.
 */
function EffectsLimit({
  detail,
  overdueBasis,
}: {
  detail: ShortageDetail;
  overdueBasis: 'past_committed' | 'past_eta';
}) {
  const pick = detail.shortage.decisionIssue?.options.find((o) => o.optionId === detail.evidence.rulesPick);
  const ship = pick ? shipmentOf(detail, pick) : null;
  if (!ship || ship.whatItFrees.computed || ship.whatItFrees.calculating) return null;
  const left = detail.evidence.inbound.filter((s) => !s.whatItFrees.computed).length;
  return (
    <Text size="sm" c="dimmed" mt={6} data-testid="effects-limit-note">
      {P.NOT_CALCULATED}{' '}
      {left > 0
        ? P.effectsLimitNote({
            notCalculated: left,
            shipments: detail.evidence.inbound.length,
            calculated: detail.evidence.inbound.length - left,
            overdueBasis,
          })
        : null}
    </Text>
  );
}
