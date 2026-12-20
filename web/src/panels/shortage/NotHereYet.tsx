// After "Ask the dock" is decided, a second way forward for the answer no: "Not here yet", beside the dock's message,
// opens three things to do now, each from what the page already holds. Today's release, with the board's own count,
// opens the board's review of it; a message for the supplier of the shipment the chase option names, with the packs
// that clear the orders due now and the most that leave every ready order ready, from that shipment's packs answer;
// and a note for customer service naming the orders due now that stay short. Opening it records nothing, and the
// messages are copied with the page's one copy helper: Contrast sends them to nobody.
import { Box, Button, Group, Text, Textarea } from '@mantine/core';
import { IconCopy } from '@tabler/icons-react';
import { useEffect, useId, useRef, useState } from 'react';
import { copyText } from '@/api-docs/copy';
import { unitsName } from '@/api/format';
import { useBoard, usePlanError, useWorkspaceInfo } from '@/api/hooks';
import type { ShortageDetail, WorkspaceInfo } from '@/api/types';
import * as W from '@/api/words';
import { backToBoardPressed, homeAddress, markReturn } from '@/routes';
import * as A from './afterWords';
import { briefFacts } from './DockBrief';
import * as D from './dockWords';
import { dueNowFreed, usePacks } from './packs';
import { controlShipment } from './packsWords';

/** How long, after the press, the board's "Review today's release" is waited for to be drawn and pressed. */
export const REVIEW_WAIT_MS = 10_000;

/** The board's button that opens the review of today's release, as the board draws it. */
const REVIEW_BUTTON = '[data-testid="review-today"]';

/** How long the board is given to put the focus on that button before it is pressed without it. */
export const REVIEW_FOCUS_MS = 2_500;

/**
 * Presses the board's "Review today's release" once the board has drawn it ready to press, so the review the board
 * offers opens: the same button, the same review, nothing reserved before its own Release button. The board puts the
 * focus on that button after every return to it, so the press waits for that (the review gives the focus back to its
 * opener when it closes), or for `REVIEW_FOCUS_MS` where the focus goes elsewhere. It stops waiting after `wait`.
 */
export function pressReviewWhenDrawn(wait = REVIEW_WAIT_MS, focusWait = REVIEW_FOCUS_MS): void {
  const asked = Date.now();
  const ready = () => {
    const b = document.querySelector<HTMLButtonElement>(REVIEW_BUTTON);
    if (!b || b.disabled || b.dataset.loading === 'true') return false;
    if (document.activeElement !== b && Date.now() - asked < focusWait) return false;
    b.click();
    return true;
  };
  const watch = new MutationObserver(() => {
    if (ready()) stop();
  });
  const late = setTimeout(() => {
    if (ready()) stop();
  }, focusWait);
  const timer = setTimeout(() => stop(), wait);
  const stop = () => {
    watch.disconnect();
    clearTimeout(timer);
    clearTimeout(late);
  };
  watch.observe(document.body, {
    childList: true,
    subtree: true,
    attributes: true,
    attributeFilter: ['disabled', 'data-loading', 'data-focus-mark'],
  });
}

/** The orders due now that stay short of the ingredient, as the answer lists them (the first rows of each group). */
export function shortDueNow(detail: ShortageDetail) {
  const by = detail.evidence.blockedOrdersByGroup;
  return [...(by.overdue ?? []), ...(by.today ?? [])];
}

/**
 * The supplier's message: the shipment the chase option names, as "Chase the supplier" words it, then the sentence from
 * that shipment's packs answer, then the shelf-life rule where orders due now are stopped. Null where the chase option
 * names no shipment in the evidence.
 */
export function supplierMessage(
  detail: ShortageDetail,
  rules: WorkspaceInfo['rules'] | undefined,
  steps: Parameters<typeof dueNowFreed>[0] | null,
  firstLoss: number | null,
  full: number | null,
): string | null {
  const facts = briefFacts(detail, 'chase_supplier', rules);
  if (!facts) return null;
  const { overdue, today } = detail.shortage.figures.blockedOrders;
  const due = steps ? dueNowFreed(steps) : null;
  const packs =
    steps && full !== null
      ? A.supplierPacksLine({
          dueQuantity: due?.quantity ?? null,
          freed: due?.freed ?? 0,
          dueNow: overdue + today,
          lastSafe: firstLoss === null ? full : firstLoss - 1,
          full,
        })
      : '';
  const head = D.briefText({ ...facts, shelfLife: null });
  const shelf = facts.shelfLife ? D.expiryLine(facts.shelfLife, unitsName(facts.partName)) : '';
  return [head, packs, shelf].filter(Boolean).join(' ');
}

/** The button beside "Copy a message for the dock": it opens and closes the three things under the row. */
export function NotHereYetButton({
  open,
  onToggle,
  controls,
}: {
  open: boolean;
  onToggle: () => void;
  controls: string;
}) {
  return (
    <Button
      size="xs"
      // Quiet while shut; drawn as pressed while its panel is open under the row.
      variant={open ? 'light' : 'default'}
      aria-expanded={open}
      aria-controls={controls}
      onClick={onToggle}
      className="sh-not-here-toggle"
      data-testid="not-here-yet"
    >
      {A.NOT_HERE_YET}
    </Button>
  );
}

/** One message to copy: its button, what the press did, and the text itself once copied (selected where refused). */
function CopyLine({
  words,
  label,
  text,
  testId,
}: {
  words: string;
  label: string;
  text: string;
  testId: string;
}) {
  const [copied, setCopied] = useState<{ text: string; taken: boolean } | null>(null);
  const shown = copied && copied.text === text ? copied : null;
  const areaRef = useRef<HTMLTextAreaElement>(null);
  const labelId = useId();
  useEffect(() => {
    if (!shown || shown.taken) return;
    areaRef.current?.focus();
    areaRef.current?.select();
  }, [shown]);
  return (
    <Box data-testid={testId}>
      <Group gap="sm" wrap="wrap" align="center">
        <Button
          size="xs"
          variant="default"
          leftSection={<IconCopy size={14} aria-hidden />}
          onClick={() => void copyText(text).then((taken) => setCopied({ text, taken }))}
          data-testid={`${testId}-copy`}
        >
          {words}
        </Button>
        <Text size="sm" role="status" data-testid={`${testId}-status`}>
          {shown ? (shown.taken ? D.COPIED : D.COPY_REFUSED) : ''}
        </Text>
      </Group>
      {shown ? (
        <>
          <Text size="xs" c="dimmed" mt={6} id={labelId}>
            {label}
          </Text>
          <Textarea
            ref={areaRef}
            readOnly
            value={text}
            autosize
            minRows={2}
            aria-labelledby={labelId}
            className="sh-brief-text"
            data-testid={`${testId}-text`}
          />
        </>
      ) : null}
    </Box>
  );
}

/** Today's release, with the board's own count: the press goes back to the board and opens its review there. */
function ReleaseLine() {
  const board = useBoard('due_now');
  const planError = usePlanError();
  const first = board.isError || planError ? undefined : board.data?.pages[0];
  const orders = first?.summary.todaysRelease.orders ?? 0;
  if (orders <= 0) return null;
  return (
    <Box data-testid="not-here-release">
      <Text size="sm" mb={6}>
        {A.NOT_HERE_RELEASE}
      </Text>
      <Button
        size="xs"
        variant="default"
        component="a"
        href={`#${homeAddress()}`}
        onClick={() => {
          backToBoardPressed();
          markReturn();
          pressReviewWhenDrawn();
        }}
        data-testid="not-here-release-review"
      >
        {W.reviewToday(orders)}
      </Button>
    </Box>
  );
}

/** The supplier's message, its figures from the packs answer of the shipment the chase option names. */
function SupplierLine({ detail }: { detail: ShortageDetail }) {
  const info = useWorkspaceInfo();
  const rules = info.data?.rules;
  const { shortage, context, evidence } = detail;
  const option = shortage.decisionIssue?.options.find((o) => o.optionId === 'chase_supplier');
  const ship = option?.shipmentId ? evidence.inbound.find((s) => s.shipmentId === option.shipmentId) : null;
  // Asked as the packs control asks (the order marked on the board), so the control's own answer is the one read.
  const orderId = info.data ? (info.data.startOrderId ?? null) : null;
  const packs = usePacks(
    shortage.episodeId,
    context.planId,
    ship?.shipmentId ?? '',
    orderId,
    !!info.data && !!ship,
  );
  const sweep = packs.data?.packs ?? null;
  const text = supplierMessage(
    detail,
    rules,
    sweep?.steps ?? null,
    sweep?.firstLoss ?? null,
    sweep?.fullQuantity ?? null,
  );
  // Drawn once the packs answer is in (or could not be read), so the message never changes under the reader's eyes.
  if (!ship || !text || packs.isPending) return null;
  const shipment = A.askedShipment(controlShipment(detail, ship), ship.supplierName);
  return (
    <Box data-testid="not-here-supplier">
      <Text size="sm" mb={6}>
        {A.notHereSupplier(ship.supplierName, `${shipment} ${unitsName(shortage.partName) || 'units'}`)}
      </Text>
      <CopyLine
        words={D.copyFor('chase_supplier')}
        label={D.MESSAGE_LABEL}
        text={text}
        testId="not-here-supplier-message"
      />
    </Box>
  );
}

/** The note for customer service, naming the orders due now that stay short. */
function ServiceLine({ detail }: { detail: ShortageDetail }) {
  const { overdue, today } = detail.shortage.figures.blockedOrders;
  const text = A.serviceNote(detail.shortage.partName, overdue + today, shortDueNow(detail));
  if (!text) return null;
  return (
    <Box data-testid="not-here-service">
      <Text size="sm" mb={6}>
        {A.NOT_HERE_SERVICE}
      </Text>
      <CopyLine words={A.COPY_FOR_SERVICE} label={A.NOTE_LABEL} text={text} testId="not-here-service-note" />
    </Box>
  );
}

/** The three things to do now, under the row of the next step, brought into view as they open. */
export function NotHereYetPanel({ detail, id }: { detail: ShortageDetail; id: string }) {
  const ref = useRef<HTMLDivElement>(null);
  useEffect(() => {
    const still = window.matchMedia?.('(prefers-reduced-motion: reduce)').matches ?? false;
    ref.current?.scrollIntoView?.({ block: 'nearest', behavior: still ? 'auto' : 'smooth' });
  }, []);
  const headingId = useId();
  return (
    <Box
      id={id}
      ref={ref}
      role="region"
      aria-labelledby={headingId}
      mt="sm"
      p="sm"
      className="sh-not-here"
      data-testid="not-here-panel"
      style={{
        border: '1px solid var(--mantine-color-default-border)',
        borderRadius: 'var(--mantine-radius-md)',
      }}
    >
      <Text component="h4" fw={700} id={headingId} data-testid="not-here-heading">
        {A.NOT_HERE_HEADING}
      </Text>
      <Text size="sm" mb="sm" data-testid="not-here-intro">
        {A.NOT_HERE_INTRO}
      </Text>
      <Box style={{ display: 'grid', gap: 'var(--mantine-spacing-sm)' }}>
        <ReleaseLine />
        <SupplierLine detail={detail} />
        <ServiceLine detail={detail} />
      </Box>
    </Box>
  );
}
