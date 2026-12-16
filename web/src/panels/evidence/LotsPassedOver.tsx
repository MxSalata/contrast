import { Anchor, Badge, Box, Stack, Table, Text, Title } from '@mantine/core';
import { IconArrowLeft, IconCircleMinus } from '@tabler/icons-react';
import { useId } from 'react';
import { cellDate, count, shortDate } from '@/api/format';
import type { EvidencePart, LotView, OrderEvidence } from '@/api/types';
import { ScrollTable } from '@/ScrollTable';
import { FirstLines, lotsPartOf, OrderTitle, type BoardFigures } from './shared';
import * as E from './words';

export interface LotsPassedOverProps {
  evidence: OrderEvidence;
  /** The part whose lots are shown; null for the order's primary blocker. */
  partId: string | null;
  board: BoardFigures;
  onBack(): void;
  onPart(partId: string): void;
}

const LOT_COLOR: Partial<Record<LotView['status'], string>> = {
  taken_by_earlier_orders: 'red',
  fully_reserved: 'red',
  expired: 'gray',
  shelf_life_too_short: 'yellow',
  empty: 'gray',
  no_expiry: 'gray',
  candidate: 'green',
  picked: 'green',
};

const PASSED_OVER: readonly LotView['status'][] = [
  'expired',
  'shelf_life_too_short',
  'no_expiry',
  'empty',
  'fully_reserved',
  'taken_by_earlier_orders',
];

/** The fact behind a lot's status: the skip for a lot passed over at the order's turn, else the lot itself. */
const statusFact = (orderId: string, lot: LotView) =>
  PASSED_OVER.includes(lot.status) ? `skip:${orderId}/${lot.lotId}` : `lot:${lot.lotId}`;

const dayMonth = (value: string) => shortDate(value).replace(/^\w+ /, '');

function LotsTable({ evidence, part }: { evidence: OrderEvidence; part: EvidencePart }) {
  const headingId = useId();
  const orderId = evidence.order.orderId;
  const onShelf = part.lots.reduce((n, l) => n + l.quantity, 0);
  const free = part.lots.reduce((n, l) => n + l.freeQuantity, 0);
  return (
    <Box className="ev-block">
      <Title order={3} className="ev-h3" id={headingId}>
        {E.lotsTableHeading(part.partName)}
      </Title>
      {part.lots.length === 0 ? (
        <Text size="sm" mt={6}>
          {E.NO_LOTS_LISTED}
        </Text>
      ) : (
        // Three columns, so every one fits the panel at 1280 wide: each lot's reason is a second line under the lot,
        // and the first column's heading names both lines.
        <ScrollTable minWidth={280}>
          <Table aria-labelledby={headingId} verticalSpacing={5} className="ev-table ev-lots">
            <Table.Thead>
              <Table.Tr>
                <Table.Th scope="col" data-testid="lots-column-lot">
                  <span className="ev-line">{E.LOT_COLUMNS[0]}</span>
                  <span className="ev-line ev-line-reason">{E.LOT_COLUMNS[3]}</span>
                </Table.Th>
                <Table.Th scope="col" ta="right">
                  {E.LOT_COLUMNS[1]}
                </Table.Th>
                <Table.Th scope="col" ta="right">
                  {E.LOT_COLUMNS[2]}
                </Table.Th>
              </Table.Tr>
            </Table.Thead>
            <Table.Tbody>
              {part.lots.map((l) => (
                <Table.Tr key={l.lotId} data-fact-id={`lot:${l.lotId}`} data-testid={`lot-${l.lotId}`}>
                  <Table.Th scope="row" fw={400}>
                    <span className="ev-nowrap">
                      {l.expiry ? E.dayMonthYear(l.expiry) : E.LOT_STATUS_WORDS.no_expiry}
                    </span>
                    <span className="ev-id ev-lot-id">{l.lotId.slice(0, 8)}</span>
                    <span className="ev-line ev-line-reason">
                      <Badge
                        color={LOT_COLOR[l.status] ?? 'gray'}
                        variant="light"
                        radius="xl"
                        tt="none"
                        leftSection={<IconCircleMinus size={12} aria-hidden />}
                        data-fact-id={statusFact(orderId, l)}
                        data-testid={`lot-status-${l.lotId}`}
                      >
                        {E.LOT_STATUS_WORDS[l.status]}
                      </Badge>
                    </span>
                  </Table.Th>
                  <Table.Td ta="right" className="ev-num">
                    {count(l.quantity)}
                  </Table.Td>
                  <Table.Td ta="right" className="ev-num">
                    {count(l.freeQuantity)}
                  </Table.Td>
                </Table.Tr>
              ))}
              <Table.Tr className="ev-total">
                <Table.Th scope="row">
                  <span className="ev-line">{E.allLots(part.lots.length)}</span>
                  <span
                    className="ev-line ev-line-reason"
                    data-fact-id={part.factId}
                    data-testid="lots-needs"
                  >
                    {E.needsLine(part.needed, part.blocker?.shortfall ?? 0)}
                  </span>
                </Table.Th>
                <Table.Td ta="right" className="ev-num">
                  {count(onShelf)}
                </Table.Td>
                <Table.Td ta="right" className="ev-num">
                  {count(free)}
                </Table.Td>
              </Table.Tr>
            </Table.Tbody>
          </Table>
        </ScrollTable>
      )}
    </Box>
  );
}

/** A count of a part's lots by the reasons they were passed over: "Expired: 1 · Too close to expiry to ship: 2". */
function passedOverWords(part: EvidencePart): string {
  const n = new Map<LotView['status'], number>();
  for (const l of part.lots)
    if (PASSED_OVER.includes(l.status) && l.status !== 'taken_by_earlier_orders')
      n.set(l.status, (n.get(l.status) ?? 0) + 1);
  return PASSED_OVER.filter((s) => n.has(s))
    .map((s) => `${E.LOT_STATUS_WORDS[s]}: ${count(n.get(s)!)}`)
    .join(' · ');
}

function OtherParts({
  evidence,
  shown,
  onPart,
}: {
  evidence: OrderEvidence;
  shown: EvidencePart;
  onPart: (partId: string) => void;
}) {
  const headingId = useId();
  const others = evidence.parts.filter((p) => p.partId !== shown.partId);
  if (others.length === 0) return null;
  // The units taken by earlier orders in GET /orders/{orderId}/evidence, a column only when the answer gives them.
  const withTaken = others.some((p) => E.takenAtStart(p) !== null);
  return (
    <Box className="ev-block">
      <Title order={3} className="ev-h3" id={headingId}>
        {E.OTHER_PARTS_HEADING}
      </Title>
      <ScrollTable minWidth={360}>
        <Table aria-labelledby={headingId} verticalSpacing={5} className="ev-table">
          <Table.Thead>
            <Table.Tr>
              {E.OTHER_COLUMNS.filter((_, i) => i !== 3 || withTaken).map((c, i) => (
                <Table.Th key={c} scope="col" ta={i === 1 || (withTaken && i === 3) ? 'right' : undefined}>
                  {c}
                </Table.Th>
              ))}
            </Table.Tr>
          </Table.Thead>
          <Table.Tbody>
            {others.map((p) => {
              const taken = E.takenAtStart(p);
              const next = p.lots.find((l) => l.status === 'candidate' || l.status === 'picked');
              return (
                <Table.Tr key={p.partId} data-fact-id={p.factId} data-testid={`other-part-${p.partId}`}>
                  <Table.Th scope="row" fw={400}>
                    <Anchor
                      component="button"
                      type="button"
                      size="sm"
                      ta="left"
                      onClick={() => onPart(p.partId)}
                    >
                      {p.partName}
                    </Anchor>
                  </Table.Th>
                  <Table.Td ta="right" className="ev-num">
                    {count(p.needed)}
                  </Table.Td>
                  <Table.Td>{p.lots.length ? passedOverWords(p) : E.NO_LOTS_LISTED}</Table.Td>
                  {withTaken ? (
                    <Table.Td ta="right" className="ev-num">
                      {taken === null ? '' : count(taken)}
                    </Table.Td>
                  ) : null}
                  <Table.Td className="ev-nowrap" data-fact-id={next ? `lot:${next.lotId}` : undefined}>
                    {next?.expiry ? E.dayMonthYear(next.expiry) : ''}
                  </Table.Td>
                </Table.Tr>
              );
            })}
          </Table.Tbody>
        </Table>
      </ScrollTable>
    </Box>
  );
}

/** The view "Why not? · Lots passed over": every lot of one part at the order's turn, first to expire first. */
export function LotsPassedOver({ evidence, partId, board, onBack, onPart }: LotsPassedOverProps) {
  const part = lotsPartOf(evidence, partId);
  const o = evidence.order;
  const boundary = cellDate(o.expiryBoundary);
  return (
    <Stack gap={0} data-testid="lots-passed-over">
      <Box className="ev-head">
        <OrderTitle evidence={evidence} />
        <Anchor component="button" type="button" size="sm" onClick={onBack} className="ev-back">
          <IconArrowLeft size={14} aria-hidden /> {E.BACK_TO_ORDER}
        </Anchor>
      </Box>
      <Box className="ev-block">
        <FirstLines evidence={evidence} board={board} />
        <Text size="sm" mt={4} data-fact-id={o.factId} data-testid="lots-boundary">
          {E.boundaryLine(
            boundary,
            dayMonth(o.shipDateForPlanning),
            evidence.rulesInForce.shelfLifeDays,
            evidence.rulesInForce.shelfLifeLastDay,
          )}
        </Text>
      </Box>
      {part ? <LotsTable evidence={evidence} part={part} /> : null}
      {part ? <OtherParts evidence={evidence} shown={part} onPart={onPart} /> : null}
      <Text size="xs" c="dimmed" mt={12} data-testid="lots-definitions">
        {E.definitions(
          dayMonth(evidence.rulesInForce.planningDate),
          boundary,
          evidence.rulesInForce.shelfLifeLastDay,
        )}
      </Text>
    </Stack>
  );
}
