// Under the Decide button, once "Ask the dock" or "Chase the supplier" is chosen (and again while that decision's call
// is outstanding): one button that copies a short message for that call. The decision records the choice and contacts
// nobody, so the call is the reader's; the message saves them writing it. What was copied is shown under the button,
// and where the browser refuses the clipboard the same text is shown selected, to be copied by hand.
import { Button, Group, Text, Textarea } from '@mantine/core';
import { IconCopy } from '@tabler/icons-react';
import { useEffect, useId, useRef, useState } from 'react';
import { copyText } from '@/api-docs/copy';
import { useWorkspaceInfo } from '@/api/hooks';
import type { InboundLineWithOrder, OptionId, ShortageDetail, WorkspaceInfo } from '@/api/types';
import * as D from './dockWords';
import './dock.css';

const isBriefOption = (o: OptionId | null | undefined): o is D.BriefOption =>
  o === 'ask_dock' || o === 'chase_supplier';

/**
 * The message's facts for one option, from the answer: the shipment the option names, the purchase orders its lines
 * belong to (each once, in the lines' order) and what it carries of the short ingredient. The shelf-life rule is said where it matters: orders due now are stopped, and the workspace's
 * rules are read. Null where the option names no shipment in the evidence.
 */
export function briefFacts(
  detail: ShortageDetail,
  optionId: OptionId | null | undefined,
  rules: WorkspaceInfo['rules'] | undefined,
): D.BriefFacts | null {
  if (!isBriefOption(optionId)) return null;
  const option = detail.shortage.decisionIssue?.options.find((o) => o.optionId === optionId);
  const ship = option?.shipmentId
    ? detail.evidence.inbound.find((s) => s.shipmentId === option.shipmentId)
    : null;
  if (!ship) return null;
  const quantity = ship.lines
    .filter((l) => l.partId === detail.shortage.partId)
    .reduce((n, l) => n + l.quantity, 0);
  const purchaseOrders: string[] = [];
  for (const l of ship.lines as InboundLineWithOrder[]) {
    if (l.purchaseOrderId && !purchaseOrders.includes(l.purchaseOrderId)) {
      purchaseOrders.push(l.purchaseOrderId);
    }
  }
  const { overdue, today } = detail.shortage.figures.blockedOrders;
  return {
    optionId,
    shipmentId: ship.shipmentId,
    purchaseOrders,
    supplierName: ship.supplierName,
    quantity,
    partName: detail.shortage.partName,
    committed: ship.committed,
    eta: ship.eta,
    pastCommitted: ship.pastCommitted,
    shelfLife:
      rules && overdue + today > 0
        ? {
            days: rules.shelfLifeDays,
            lastDay: rules.shelfLifeLastDay,
            keepTo: rules.boundaryForPlanningDate,
          }
        : null,
  };
}

export function DockBrief({
  detail,
  optionId,
}: {
  detail: ShortageDetail;
  optionId: OptionId | null | undefined;
}) {
  const rules = useWorkspaceInfo().data?.rules;
  const facts = briefFacts(detail, optionId, rules);
  const text = facts ? D.briefText(facts) : '';
  // What the last press did, for the text it copied: a new option or new figures start again.
  const [copied, setCopied] = useState<{ text: string; taken: boolean } | null>(null);
  const shown = copied && copied.text === text ? copied : null;
  const areaRef = useRef<HTMLTextAreaElement>(null);
  const labelId = useId();
  useEffect(() => {
    if (!shown || shown.taken) return;
    areaRef.current?.focus();
    areaRef.current?.select();
  }, [shown]);
  if (!facts) return null;
  return (
    <div className="sh-brief" data-testid="dock-brief">
      <Group gap="sm" wrap="wrap" align="center">
        <Button
          size="xs"
          variant="default"
          leftSection={<IconCopy size={14} aria-hidden />}
          onClick={() => void copyText(text).then((taken) => setCopied({ text, taken }))}
          data-testid="dock-brief-copy"
        >
          {D.copyFor(facts.optionId)}
        </Button>
        <Text size="sm" role="status" data-testid="dock-brief-status">
          {shown ? (shown.taken ? D.COPIED : D.COPY_REFUSED) : ''}
        </Text>
      </Group>
      {shown ? (
        <>
          <Text size="xs" c="dimmed" mt={6} id={labelId}>
            {D.MESSAGE_LABEL}
          </Text>
          <Textarea
            ref={areaRef}
            readOnly
            value={text}
            autosize
            minRows={2}
            maxRows={6}
            aria-labelledby={labelId}
            className="sh-brief-text"
            data-testid="dock-brief-text"
          />
        </>
      ) : null}
    </div>
  );
}
