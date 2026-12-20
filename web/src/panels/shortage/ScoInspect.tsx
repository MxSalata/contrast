import { Anchor, Box, Button, Group, Text } from '@mantine/core';
import { IconChevronDown } from '@tabler/icons-react';
import { useId, useRef, useState } from 'react';
import { count, quantityWithUnit } from '@/api/format';
import type { InboundView, ScoReceivedLot, ScoRun, ScoRunRow } from '@/api/types';
import { rowName, scoTime } from './scoView';
import * as W from './scoWords';

/** A received lot as the run noted it: its units (with the ingredient's name where it is the short one) and expiry. */
function lotLine(lot: ScoReceivedLot, partId: string, partName: string): string {
  const qty =
    lot.partId === partId ? quantityWithUnit(lot.quantity, partName) : `${count(lot.quantity)} ${lot.partId}`;
  return W.receivedLot(qty, lot.expiry);
}

/** A figure as the product stored it, or that it stored none. */
const stored = (n: number | null | undefined) => (n === null || n === undefined ? W.NOT_STORED : count(n));

/** One snapshot of the run: its id, what it received, its two stored figures and the order ids it noted. */
function Snapshot({
  row,
  name,
  partId,
  partName,
  idsCompared,
}: {
  row: ScoRunRow;
  name: string;
  partId: string;
  partName: string;
  idsCompared: boolean;
}) {
  // The order ids the run noted, made ready and made short apart, each list named and reachable by the keyboard when it
  // scrolls.
  const lists: [string, string[]][] = [
    [W.F_READY_IDS, row.run?.madeReadyOrderIds ?? []],
    [W.F_SHORT_IDS, row.run?.madeShortOrderIds ?? []],
  ];
  return (
    <Box
      className="sco-snap"
      data-testid={`sco-inspect-${row.role === 'neither' ? 'neither' : row.shipmentId}`}
    >
      <Text fw={600} size="sm">
        {name}
        {row.run?.recommended ? <span className="sco-tag">{W.F_RECOMMENDED}</span> : null}
      </Text>
      <dl className="sco-fields">
        <div>
          <dt>{W.F_SNAPSHOT}</dt>
          <dd>
            <code>{row.snapshotId ?? W.NOT_STORED}</code>
          </dd>
        </div>
        <div>
          <dt>{W.F_RECEIVED}</dt>
          <dd>
            {row.received.length ? (
              <ul className="sco-lots">
                {row.received.map((lot) => (
                  <li key={lot.lotUid}>{lotLine(lot, partId, partName)}</li>
                ))}
              </ul>
            ) : (
              W.NOTHING_RECEIVED
            )}
          </dd>
        </div>
        <div>
          <dt>{W.F_MADE_READY}</dt>
          <dd>{stored(row.run?.ordersMadeReady)}</dd>
        </div>
        <div>
          <dt>{W.F_MADE_SHORT}</dt>
          <dd>{stored(row.run?.readyOrdersMadeShort)}</dd>
        </div>
        {idsCompared
          ? lists.map(([label, ids]) =>
              ids.length ? (
                <div key={label}>
                  <dt>{label}</dt>
                  <dd>
                    <code className="sco-ids" tabIndex={0} role="region" aria-label={`${name}: ${label}`}>
                      {ids.join(' ')}
                    </code>
                  </dd>
                </div>
              ) : null,
            )
          : null}
      </dl>
    </Box>
  );
}

/**
 * "Inspect the run", folded until asked for: the run as Supply Chain Orchestrator holds it, read through Contrast: its
 * template, its id in the product, its status in the product's own word, its times, and per snapshot what was received
 * there, the two stored figures and the order ids the run noted; then how to read the same run from the product itself
 * on a local start.
 */
export function ScoInspect({
  run,
  ships,
  names,
  partId,
  partName,
  timeZone,
}: {
  run: ScoRun;
  ships: InboundView[];
  names: string[];
  /** The short ingredient: its lots received are named by its name, the other ingredients' by their ids. */
  partId: string;
  partName: string;
  timeZone: string;
}) {
  const [open, setOpen] = useState(false);
  const id = useId();
  // Close takes the reader back to the toggle that opened the panel, rather than to the page.
  const toggleRef = useRef<HTMLButtonElement>(null);
  const times = [run.requestedAt, run.startedAt, run.endedAt]
    .map((t) => (t ? scoTime(t, timeZone) : W.NOT_STORED))
    .join(', ');
  return (
    <Box className="sco-inspect-box">
      <Anchor
        component="button"
        type="button"
        size="sm"
        className="sh-inline-button"
        ref={toggleRef}
        aria-expanded={open}
        aria-controls={open ? id : undefined}
        onClick={() => setOpen(!open)}
        data-testid="sco-inspect-open"
      >
        {W.INSPECT}{' '}
        <IconChevronDown size={14} aria-hidden style={{ transform: open ? 'rotate(180deg)' : undefined }} />
      </Anchor>
      {open ? (
        <Box
          id={id}
          className="sco-inspect"
          data-testid="sco-inspect"
          role="region"
          aria-labelledby={`${id}-h`}
        >
          <Group justify="space-between" align="center" gap="xs" wrap="wrap">
            <Text fw={600} size="sm" id={`${id}-h`}>
              {W.inspectHeading(scoTime(run.readAt ?? run.endedAt ?? run.requestedAt, timeZone))}
            </Text>
            <Button
              size="compact-xs"
              variant="subtle"
              onClick={() => {
                setOpen(false);
                toggleRef.current?.focus();
              }}
            >
              {W.INSPECT_CLOSE}
            </Button>
          </Group>
          <dl className="sco-fields">
            <div>
              <dt>{W.F_TEMPLATE}</dt>
              <dd>{run.templateName}</dd>
            </div>
            <div>
              <dt>{W.F_RUN}</dt>
              <dd>
                <code data-testid="sco-run-id">{run.productRunUid}</code>
              </dd>
            </div>
            <div>
              <dt>{W.F_STATUS}</dt>
              <dd>{run.productStatus ?? run.state}</dd>
            </div>
            <div>
              <dt>{W.F_TIMES}</dt>
              <dd>{times}</dd>
            </div>
          </dl>
          {run.rows.map((row) => (
            <Snapshot
              key={row.role === 'neither' ? 'neither' : row.shipmentId}
              row={row}
              name={rowName(row, ships, names)}
              partId={partId}
              partName={partName}
              idsCompared={run.orderIdsCompared}
            />
          ))}
          {run.orderIdsCompared ? null : (
            <Text size="sm" className="sco-line">
              {W.NO_ORDER_IDS}
            </Text>
          )}
          <Text size="sm" className="sco-line">
            {W.WORKSPACE_ROWS}
          </Text>
          <Text size="sm" className="sco-line">
            {W.CALL_LOCAL} <code data-testid="sco-call">{W.callLine(run.productRunUid)}</code>
          </Text>
        </Box>
      ) : null}
    </Box>
  );
}
