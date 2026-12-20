// Late deliveries by supplier: the list the board's answer sends with the suppliers' figure, as sent. The page ranks
// nothing and works out no percentage: rows, order and figures are the answer's own. Each supplier's name opens its
// record, the shipments behind its row, in the same window (SupplierRecord).
import { Anchor, Box, Button, Group, Loader, Modal, Stack, Table, Text } from '@mantine/core';
import { useMediaQuery } from '@mantine/hooks';
import { useEffect, useRef, useState } from 'react';
import { count, percent } from '@/api/format';
import * as W from '@/api/words';
import { ScrollTable } from '@/ScrollTable';
import type { BoardFigures } from './boardFigures';
import { barWidth, figureById, productReads, type SupplierLate, type SuppliersList } from './figures';
import { SupplierRecord } from './SupplierRecord';
import * as S from './words';
import { WindowClose } from '@/kit/components/WindowClose';

export interface SupplierListProps {
  opened: boolean;
  onClose(): void;
  board: BoardFigures;
  /** The warehouse's time zone, for the time Supply Chain Orchestrator's figures were read. */
  timeZone: string | undefined;
  onRetry(): void;
}

export function SupplierList({ opened, onClose, board, timeZone, onRetry }: SupplierListProps) {
  // The supplier whose record is shown in place of the ranking; none when the window opens again.
  const [chosen, setChosen] = useState<string | null>(null);
  const body = useRef<HTMLDivElement>(null);
  const back = useRef<string | null>(null);
  // Closed, however it was closed, the window forgets the supplier, so it opens again on the ranking.
  const [shownOpen, setShownOpen] = useState(opened);
  if (opened !== shownOpen) {
    setShownOpen(opened);
    if (!opened) setChosen(null);
  }
  // Back on the ranking, the focus returns to the name that opened the record.
  useEffect(() => {
    if (chosen !== null || back.current === null) return;
    const id = back.current;
    const names = body.current?.querySelectorAll<HTMLElement>('[data-supplier-open]') ?? [];
    [...names].find((el) => el.dataset.supplierOpen === id)?.focus();
    back.current = null;
  }, [chosen]);
  const list = listOf(board);
  const row = chosen === null ? undefined : list?.rows.find((r) => r.supplierId === chosen);
  const record = row && board.state === 'ready' ? { ...row, supplierId: chosen! } : null;
  return (
    <Modal.Root
      opened={opened}
      onClose={onClose}
      size="min(1080px, calc(100vw - 32px))"
      centered
      returnFocus
      // A view to read, with no form in it: a press on the dimmed page closes it by its own Close.
      closeOnClickOutside
      data-testid="supplier-list"
    >
      <Modal.Overlay />
      <Modal.Content className="sl-content">
        {/* The title bar stays in view while the list scrolls, with its Close at the top. */}
        <Modal.Header component="div" className="sl-header">
          <Stack gap={2}>
            <Text className="sl-source">{S.SUPPLIERS_SOURCE}</Text>
            <Modal.Title
              className="sl-title"
              tabIndex={-1}
              data-autofocus
              data-testid="supplier-list-heading"
            >
              {S.LATE_DELIVERIES_BY_SUPPLIER}
            </Modal.Title>
          </Stack>
          <WindowClose onClick={onClose} label={S.CLOSE} className="sl-close" testId="supplier-list-close" />
        </Modal.Header>
        <Modal.Body className="sl-body" ref={body}>
          {record && board.state === 'ready' ? (
            <SupplierRecord
              key={record.supplierId}
              row={record}
              planId={board.boardPlanId}
              onBack={() => {
                back.current = record.supplierId;
                setChosen(null);
              }}
            />
          ) : (
            <ListBody board={board} timeZone={timeZone} onRetry={onRetry} onOpen={setChosen} />
          )}
          {/* The ranking's foot belongs to the ranking: the record ends on its own foot. */}
          {record === null ? (
            <Stack className="sl-foot" gap={6}>
              <Text size="sm" c="dimmed" data-testid="supplier-list-foot">
                {S.suppliersFoot(listOf(board)?.inTransit)}
              </Text>
              {listOf(board) ? (
                <Text size="sm" c="dimmed" data-testid="supplier-list-sources">
                  {S.SOURCES_LINE}
                </Text>
              ) : null}
            </Stack>
          ) : null}
        </Modal.Body>
      </Modal.Content>
    </Modal.Root>
  );
}

function listOf(board: BoardFigures): SuppliersList | null {
  return board.state === 'ready' ? (figureById(board.figures, 'supplier_on_time')?.bySupplier ?? null) : null;
}

function ListBody({
  board,
  timeZone,
  onRetry,
  onOpen,
}: Omit<SupplierListProps, 'opened' | 'onClose'> & { onOpen(supplierId: string): void }) {
  // On a phone the share late against the promised date, the list's answer, comes straight after the supplier, and each
  // supplier is drawn as a block of named lines (strip.css), so the table is never wider than the screen.
  const phone = useMediaQuery('(max-width: 36em)', false, { getInitialValueInEffect: false });
  if (board.state === 'loading')
    return (
      <Group gap="xs" role="status" py="md">
        <Loader size="sm" aria-hidden />
        <Text size="sm">{S.LOADING_SUPPLIERS}</Text>
      </Group>
    );
  if (board.state === 'held')
    return (
      <Text size="sm" py="md" role="status" data-testid="supplier-list-planning">
        {board.line}
      </Text>
    );
  if (board.state === 'error')
    return (
      <Stack gap="xs" py="md" role="alert">
        <Text size="sm">
          {S.FIGURES_NOT_READ}
          {board.message}
        </Text>
        <Group>
          <Button size="xs" variant="default" onClick={onRetry}>
            {W.TRY_AGAIN}
          </Button>
        </Group>
      </Stack>
    );
  const figure = figureById(board.figures, 'supplier_on_time');
  const list = figure?.bySupplier;
  if (!figure || !list)
    return (
      <Text size="sm" py="md" data-testid="supplier-list-not-built">
        {S.SUPPLIERS_NOT_BUILT}
      </Text>
    );
  const [first, last] = list.dateRange;
  const reads = productReads(figure);
  const order = phone ? S.PHONE_COLUMN_ORDER : S.COLUMN_ORDER;
  const worst = list.rows[0];
  return (
    <>
      <Text className="sl-first" data-testid="supplier-list-first-line">
        {S.allLateLine(
          percent(list.all.lateCommitted),
          worst
            ? {
                name: worst.supplierName,
                share: percent(worst.lateCommitted),
                requested: worst.lateRequested.tenths === null ? null : percent(worst.lateRequested),
              }
            : null,
        )}
      </Text>
      <Text size="sm" c="dimmed" className="sl-subtitle" data-testid="supplier-list-subtitle">
        {S.suppliersSubtitle(list.rows.length, first, last)}
      </Text>
      {list.rows.length === 0 ? (
        <Text size="sm" py="md" data-testid="supplier-list-empty">
          {S.NO_SUPPLIERS}
        </Text>
      ) : (
        <ScrollTable minWidth={phone ? 0 : 860}>
          <Table className="sl-table" aria-label={S.LATE_DELIVERIES_BY_SUPPLIER} verticalSpacing={8}>
            <Table.Thead>
              <Table.Tr>
                {order.map((i) => (
                  <Table.Th
                    key={i}
                    className={i === 0 || i === 2 || i === 5 ? 'sl-num' : i === 1 ? undefined : 'sl-fig'}
                  >
                    {S.SUPPLIER_COLUMNS[i]}
                  </Table.Th>
                ))}
              </Table.Tr>
            </Table.Thead>
            <Table.Tbody>
              {list.rows.map((row) => (
                <SupplierRow
                  key={row.supplierId ?? row.supplierName}
                  row={row}
                  order={order}
                  onOpen={onOpen}
                />
              ))}
              <SupplierRow row={list.all} lateInTen={list.allLateInTen} order={order} />
            </Table.Tbody>
          </Table>
        </ScrollTable>
      )}
      <dl className="sl-meanings" data-testid="supplier-list-meanings">
        {S.MEANINGS.map((m) => (
          <Box key={m.term} className="sl-meaning">
            <dt>{m.term}</dt>
            <dd>{m.meaning}</dd>
          </Box>
        ))}
      </dl>
      {reads && timeZone ? (
        <Text size="sm" className="sl-product" data-testid="supplier-list-product">
          {S.productLine(reads.promised, reads.asked, timeZone)}
        </Text>
      ) : null}
    </>
  );
}

function SupplierRow({
  row,
  lateInTen,
  order,
  onOpen,
}: {
  row: SupplierLate;
  lateInTen?: number;
  order: readonly number[];
  onOpen?(supplierId: string): void;
}) {
  const all = row.supplierId === null;
  // The row's cells in the order of the columns' names, by their place in the list's six columns. Each figure carries
  // its column's name, which a phone's block shows before it.
  const label = (i: number) => S.SUPPLIER_COLUMNS[i];
  const cells = [
    <Table.Td key={0} className="sl-num sl-rank" data-label={label(0)}>
      {row.rank ?? ''}
    </Table.Td>,
    <Table.Td key={1} className="sl-name">
      {all || !onOpen ? (
        all ? (
          S.ALL_SUPPLIERS
        ) : (
          row.supplierName
        )
      ) : (
        // The name opens the supplier's record: its shipments, the evidence behind the row's figures.
        <Anchor
          component="button"
          type="button"
          className="sl-open"
          aria-label={S.openRecord(row.supplierName)}
          data-supplier-open={row.supplierId}
          data-testid={`supplier-open-${row.supplierId}`}
          onClick={() => onOpen(row.supplierId!)}
        >
          {row.supplierName}
        </Anchor>
      )}
    </Table.Td>,
    <Table.Td key={2} className="sl-num" data-label={label(2)}>
      {count(row.delivered)}
    </Table.Td>,
    <Table.Td key={3} className="sl-fig" data-label={label(3)}>
      <LateCell p={row.lateCommitted} tone="promised" />
      {lateInTen !== undefined ? (
        <Text span className="sl-in-ten" data-testid="supplier-row-all-late-in-ten">
          {S.lateInTen(lateInTen)}
        </Text>
      ) : null}
    </Table.Td>,
    <Table.Td key={4} className="sl-fig" data-label={label(4)}>
      <LateCell p={row.lateRequested} tone="asked" />
    </Table.Td>,
    <Table.Td
      key={5}
      className="sl-num"
      data-label={label(5)}
      data-testid={all ? 'supplier-row-all-overdue' : `supplier-overdue-${row.supplierId}`}
    >
      {S.overdueCell(row.overdueShipments)}
    </Table.Td>,
  ];
  return (
    <Table.Tr
      className={all ? 'sl-all' : undefined}
      data-testid={all ? 'supplier-row-all' : `supplier-row-${row.supplierId}`}
    >
      {order.map((i) => cells[i])}
    </Table.Tr>
  );
}

function LateCell({ p, tone }: { p: SupplierLate['lateCommitted']; tone: 'promised' | 'asked' }) {
  return (
    <span className="sl-late">
      <span className="sl-late-figure">
        <b>{S.lateCount(p)}</b> <span className="sl-late-pct">{S.latePercent(p)}</span>
      </span>
      <span className={`sl-bar sl-bar-${tone}`} aria-hidden>
        <span style={{ width: barWidth(p.tenths) }} />
      </span>
    </span>
  );
}
