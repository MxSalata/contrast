// One supplier's record, opened from its name in "Late deliveries by supplier": the row's own figures, then the
// shipments behind them as GET /suppliers/{supplierId}/deliveries reads them from the product's supply shipment
// records, the overdue ones still on the way first. The page counts nothing: every figure is the row's or the answer's.
import { Anchor, Box, Button, Group, Loader, Stack, Table, Text, Title } from '@mantine/core';
import { useMediaQuery } from '@mantine/hooks';
import { useQuery } from '@tanstack/react-query';
import { IconArrowLeft } from '@tabler/icons-react';
import { useEffect, useRef } from 'react';
import { ApiError, getSupplierDeliveries } from '@/api/client';
import { cellDate, count } from '@/api/format';
import type { SupplierDeliveries, SupplierShipment } from '@/api/types';
import * as W from '@/api/words';
import { ScrollTable } from '@/ScrollTable';
import type { SupplierLate } from './figures';
import * as S from './words';

export interface SupplierRecordProps {
  /** The row pressed in the list, whose figures head the record. */
  row: SupplierLate & { supplierId: string };
  /** The plan the list was drawn from, so a new plan reads the record again. */
  planId: string;
  onBack(): void;
}

export function SupplierRecord({ row, planId, onBack }: SupplierRecordProps) {
  const record = useQuery({
    queryKey: ['supplierDeliveries', planId, row.supplierId],
    queryFn: () => getSupplierDeliveries(row.supplierId),
    staleTime: 0,
    retry: false,
  });
  const heading = useRef<HTMLHeadingElement>(null);
  // The record takes the place of the ranking in the same window, so the focus moves to its heading.
  useEffect(() => heading.current?.focus(), []);
  return (
    <Stack gap={10} className="sr-record" data-testid="supplier-record">
      <Group>
        <Anchor
          component="button"
          type="button"
          size="sm"
          onClick={onBack}
          className="sr-back"
          data-testid="supplier-record-back"
        >
          <IconArrowLeft size={14} aria-hidden /> {S.BACK_TO_RANKING}
        </Anchor>
      </Group>
      <Title order={3} className="sr-name" tabIndex={-1} ref={heading} data-testid="supplier-record-heading">
        {row.supplierName}
      </Title>
      <dl className="sr-figures" data-testid="supplier-record-figures">
        <Figure
          term={S.RECORD_FIGURES.delivered}
          value={count(row.delivered)}
          testId="supplier-record-delivered"
        />
        <Figure
          term={S.RECORD_FIGURES.promised}
          value={S.recordShare(row.lateCommitted)}
          testId="supplier-record-late-promised"
        />
        <Figure
          term={S.RECORD_FIGURES.asked}
          value={S.recordShare(row.lateRequested)}
          testId="supplier-record-late-asked"
        />
        {row.overdueShipments !== undefined ? (
          <Figure
            term={S.RECORD_FIGURES.overdue}
            value={count(row.overdueShipments)}
            testId="supplier-record-overdue"
          />
        ) : null}
      </dl>
      {record.isPending ? (
        <Group gap="xs" role="status" py="md">
          <Loader size="sm" aria-hidden />
          <Text size="sm">{S.LOADING_RECORD}</Text>
        </Group>
      ) : record.isError ? (
        <Stack gap="xs" py="md" role="alert">
          <Text size="sm">
            {S.RECORD_NOT_READ}
            {record.error instanceof ApiError ? record.error.message : W.NO_ANSWER}
          </Text>
          <Group>
            <Button size="xs" variant="default" onClick={() => void record.refetch()}>
              {W.TRY_AGAIN}
            </Button>
          </Group>
        </Stack>
      ) : (
        <Shipments answer={record.data} />
      )}
    </Stack>
  );
}

function Figure({ term, value, testId }: { term: string; value: string; testId: string }) {
  return (
    <Box className="sr-figure">
      <dt>{term}</dt>
      <dd data-testid={testId}>{value}</dd>
    </Box>
  );
}

function Shipments({ answer }: { answer: SupplierDeliveries }) {
  const phone = useMediaQuery('(max-width: 36em)', false, { getInitialValueInEffect: false });
  const C = S.SHIPMENT_COLUMNS;
  return (
    <>
      <Title order={4} className="sr-section" data-testid="supplier-record-overdue-heading">
        {S.OVERDUE_HEADING}
      </Title>
      {answer.overdue.length === 0 ? (
        <Text size="sm" data-testid="supplier-record-no-overdue">
          {S.NO_OVERDUE}
        </Text>
      ) : (
        <ScrollTable minWidth={phone ? 0 : 640}>
          <Table
            className="sr-table"
            aria-label={S.OVERDUE_HEADING}
            verticalSpacing={6}
            data-testid="supplier-record-overdue-table"
          >
            <Table.Thead>
              <Table.Tr>
                <Table.Th>{C.shipment}</Table.Th>
                <Table.Th>{C.carried}</Table.Th>
                <Table.Th className="sr-date">{C.asked}</Table.Th>
                <Table.Th className="sr-date">{C.promised}</Table.Th>
                <Table.Th className="sr-num">{C.overdue}</Table.Th>
              </Table.Tr>
            </Table.Thead>
            <Table.Tbody>
              {answer.overdue.map((s) => (
                <Table.Tr key={s.shipmentId} data-testid={`supplier-record-overdue-${s.shipmentId}`}>
                  <ShipmentCells s={s} />
                  <Table.Td className="sr-num" data-label={C.overdue}>
                    {s.daysOverdue === null ? '' : S.daysOverdue(s.daysOverdue)}
                  </Table.Td>
                </Table.Tr>
              ))}
            </Table.Tbody>
          </Table>
        </ScrollTable>
      )}
      <Title order={4} className="sr-section" data-testid="supplier-record-deliveries-heading">
        {S.DELIVERIES_HEADING}
      </Title>
      <ScrollTable minWidth={phone ? 0 : 860}>
        <Table
          className="sr-table"
          aria-label={S.DELIVERIES_HEADING}
          verticalSpacing={6}
          data-testid="supplier-record-deliveries-table"
        >
          <Table.Thead>
            <Table.Tr>
              <Table.Th>{C.shipment}</Table.Th>
              <Table.Th>{C.carried}</Table.Th>
              <Table.Th className="sr-date">{C.asked}</Table.Th>
              <Table.Th className="sr-date">{C.promised}</Table.Th>
              <Table.Th className="sr-date">{C.delivered}</Table.Th>
              <Table.Th className="sr-against">{C.againstAsked}</Table.Th>
              <Table.Th className="sr-against">{C.againstPromised}</Table.Th>
            </Table.Tr>
          </Table.Thead>
          <Table.Tbody>
            {answer.deliveries.map((s) => (
              <Table.Tr key={s.shipmentId} data-testid={`supplier-record-delivery-${s.shipmentId}`}>
                <ShipmentCells s={s} />
                <Table.Td className="sr-date" data-label={C.delivered}>
                  {s.delivered === null ? '' : cellDate(s.delivered)}
                </Table.Td>
                <Table.Td
                  className="sr-against"
                  data-label={C.againstAsked}
                  data-late={lateOf(s.daysLateRequested)}
                >
                  {s.daysLateRequested === null ? '' : S.againstDate(s.daysLateRequested)}
                </Table.Td>
                <Table.Td
                  className="sr-against"
                  data-label={C.againstPromised}
                  data-late={lateOf(s.daysLateCommitted)}
                >
                  {s.daysLateCommitted === null ? '' : S.againstDate(s.daysLateCommitted)}
                </Table.Td>
              </Table.Tr>
            ))}
          </Table.Tbody>
        </Table>
      </ScrollTable>
      <Text size="sm" c="dimmed" data-testid="supplier-record-foot">
        {S.recordFoot(answer.deliveries.length, answer.deliveriesTotal)}
      </Text>
    </>
  );
}

/** Whether a delivery came after the date: "true", "false", or nothing while it is still on the way. */
const lateOf = (days: number | null): string | undefined => (days === null ? undefined : String(days > 0));

/** The four cells every shipment begins with: its id, what it carried, and the two dates it was judged against. */
function ShipmentCells({ s }: { s: SupplierShipment }) {
  const C = S.SHIPMENT_COLUMNS;
  return (
    <>
      <Table.Td className="sr-id" data-label={C.shipment}>
        {S.shortShipmentId(s.shipmentId)}
      </Table.Td>
      <Table.Td className="sr-carried" data-label={C.carried}>
        {s.lines.map((l) => (
          <span key={l.partId} className="sr-line">
            {S.carriedLine(l.quantity, l.partId, l.partName)}
          </span>
        ))}
      </Table.Td>
      <Table.Td className="sr-date" data-label={C.asked}>
        {cellDate(s.requested)}
      </Table.Td>
      <Table.Td className="sr-date" data-label={C.promised}>
        {cellDate(s.committed)}
      </Table.Td>
    </>
  );
}
