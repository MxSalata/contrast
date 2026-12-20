// "See Monday": a quiet link in the right column that opens a sheet with the next working day previewed. The sheet
// reads GET /days/next only while it is open, and every figure in it comes from that answer: the orders due today and
// on the next working day with nothing received, and what waiting costs. Nothing is recorded, and focus returns to the
// link when the sheet closes.
import { Button, Drawer, Group, Loader, Stack, Table, Text, UnstyledButton } from '@mantine/core';
import { useMediaQuery, useReducedMotion } from '@mantine/hooks';
import { IconChevronRight } from '@tabler/icons-react';
import { WindowClose } from '@/kit/components/WindowClose';
import { useQuery } from '@tanstack/react-query';
import { useState } from 'react';
import { getDayAhead } from '@/api/client';
import { count } from '@/api/format';
import { useWorkspaceInfo } from '@/api/hooks';
import type { DayAheadResponse } from '@/api/types';
import * as A from './words';
import './ahead.css';

/** The link, and the sheet it opens. Drawn once the page knows its planning date, which names the link's day. */
export function DayAheadLine() {
  const info = useWorkspaceInfo();
  const [opened, setOpened] = useState(false);
  const planningDate = info.data?.context.planningDate;
  if (!planningDate) return null;
  return (
    <>
      <UnstyledButton
        className="da-line"
        onClick={() => setOpened(true)}
        aria-haspopup="dialog"
        data-testid="day-ahead-open"
      >
        <span className="da-line-text">
          <span className="da-line-name">{A.linkName(planningDate)}</span>
          <span className="da-line-sub">{A.LINK_SUB}</span>
        </span>
        <IconChevronRight size={14} aria-hidden className="da-line-icon" />
      </UnstyledButton>
      <DayAheadSheet opened={opened} onClose={() => setOpened(false)} />
    </>
  );
}

/** The sheet over the page, from the right; the whole width on a phone. */
export function DayAheadSheet({ opened, onClose }: { opened: boolean; onClose(): void }) {
  const phone = useMediaQuery('(max-width: 36em)', false);
  const reduced = useReducedMotion();
  return (
    <Drawer.Root
      opened={opened}
      onClose={onClose}
      position="right"
      size={phone ? '100%' : 'md'}
      transitionProps={reduced ? { duration: 0 } : undefined}
    >
      <Drawer.Overlay />
      <Drawer.Content data-testid="day-ahead">
        <Drawer.Body>{opened ? <DayAheadAnswer onClose={onClose} /> : null}</Drawer.Body>
      </Drawer.Content>
    </Drawer.Root>
  );
}

/**
 * Asks for the answer each time the sheet opens, and shows it, the wait or the failure. While it waits or after a
 * failure the sheet is titled with the day the link names, so the dialog always has a name.
 */
function DayAheadAnswer({ onClose }: { onClose(): void }) {
  const planningDate = useWorkspaceInfo().data?.context.planningDate;
  const answer = useQuery({
    queryKey: ['days', 'next'],
    queryFn: getDayAhead,
    gcTime: 0,
    staleTime: 0,
    retry: false,
  });
  if (answer.data) return <DayAheadView answer={answer.data} onClose={onClose} />;
  return (
    <Stack gap="md" pt="md">
      <Group justify="space-between" align="flex-start" wrap="nowrap" gap="sm">
        <Drawer.Title className="da-title">
          {planningDate ? A.sheetTitle(A.nextWorkingDay(planningDate)) : A.WORKING}
        </Drawer.Title>
        <WindowClose onClick={onClose} label={A.CLOSE} />
      </Group>
      {answer.isError ? (
        <Stack gap="xs" data-testid="day-ahead-error">
          <Text size="sm">{A.NOT_WORKED_OUT}</Text>
          <Group>
            <Button size="compact-sm" variant="default" onClick={() => void answer.refetch()}>
              {A.TRY_AGAIN}
            </Button>
          </Group>
        </Stack>
      ) : (
        <Group gap="xs" role="status" data-testid="day-ahead-working">
          <Loader size="xs" aria-hidden />
          <Text size="sm">{A.WORKING}</Text>
        </Group>
      )}
    </Stack>
  );
}

/**
 * The two rows and the sentence, from one answer. A column for released orders, or for orders whose stock expires too
 * soon, is shown only when either day has one.
 */
export function DayAheadView({ answer, onClose }: { answer: DayAheadResponse; onClose?: () => void }) {
  const extra = (['noLastingStock', 'released'] as const).filter(
    (key) => answer.today[key] > 0 || answer.next[key] > 0,
  );
  const columns = ['due', 'ready', 'short', ...extra] as const;
  const rows = [
    { key: 'today', name: A.todayRow(answer.today.date), day: answer.today },
    { key: 'next', name: A.nextRow(answer.next.date), day: answer.next },
  ];
  return (
    <Stack gap="md" pt="md">
      <Group justify="space-between" align="flex-start" wrap="nowrap" gap="sm">
        <Drawer.Title className="da-title">{A.sheetTitle(answer.next.date)}</Drawer.Title>
        {onClose ? <WindowClose onClick={onClose} label={A.CLOSE} /> : null}
      </Group>
      <Text size="sm" c="dimmed">
        {A.SHEET_LEAD}
      </Text>
      <Table className="da-table" data-testid="day-ahead-table" withTableBorder>
        <caption className="da-caption">{A.TABLE_CAPTION}</caption>
        <Table.Thead>
          <Table.Tr>
            <Table.Th scope="col">{A.COLUMNS.day}</Table.Th>
            {columns.map((c) => (
              <Table.Th scope="col" key={c} className="da-number">
                {A.COLUMNS[c]}
              </Table.Th>
            ))}
          </Table.Tr>
        </Table.Thead>
        <Table.Tbody>
          {rows.map((r) => (
            <Table.Tr key={r.key} data-testid={`day-ahead-row-${r.key}`}>
              <Table.Th scope="row" className="da-day">
                {r.name}
              </Table.Th>
              {columns.map((c) => (
                <Table.Td key={c} className="da-number" data-column={c}>
                  {count(r.day[c])}
                </Table.Td>
              ))}
            </Table.Tr>
          ))}
        </Table.Tbody>
      </Table>
      <Text size="sm" className="da-cost" data-testid="day-ahead-cost">
        {A.costSentence(answer)}
      </Text>
    </Stack>
  );
}
