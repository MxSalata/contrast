import { Box, Group, Text } from '@mantine/core';
import { IconInfoCircle } from '@tabler/icons-react';
import type { ShipmentLine } from '@/api/types';
import { Hint } from '@/kit/components/Hint';
import { enteredDateSentence, guideLines } from './receiptWords';

export function ReceiptRuler({
  line,
  planningDate,
  entered,
  id,
}: {
  line: ShipmentLine;
  planningDate: string;
  entered: string | null;
  id: string;
}) {
  const g = line.guide;
  const [stock, orders, rule, earliest] = guideLines(line.partName, g, planningDate);
  const dates = [g.stockEarliestExpiry, g.stockLatestExpiry, g.dueNowFrom, g.everyOrderFrom, entered].filter(
    (date): date is string => !!date,
  );
  const times = dates.map((date) => Date.parse(date));
  const start = Math.min(...times);
  const end = Math.max(...times);
  const position = (date: string) =>
    end === start ? 50 : 5 + (90 * (Date.parse(date) - start)) / (end - start);
  const suits = entered && g.waitingOrders > 0 && entered >= (g.everyOrderFrom ?? g.dueNowFrom);
  return (
    <Box id={id} data-testid={`receipt-guide-${line.partId}`} mt="sm">
      <Text size="xs">{earliest}</Text>
      <div className="rc-ruler" aria-hidden="true">
        {g.stockLots > 0 && g.stockEarliestExpiry && g.stockLatestExpiry ? (
          <span
            className="rc-stock-range"
            style={{
              left: `${position(g.stockEarliestExpiry)}%`,
              width: `${position(g.stockLatestExpiry) - position(g.stockEarliestExpiry)}%`,
            }}
          />
        ) : null}
        {g.waitingDueNow > 0 ? (
          <span
            className="rc-date-mark"
            data-testid="receipt-due-marker"
            style={{ left: `${position(g.dueNowFrom)}%` }}
          >
            D
          </span>
        ) : null}
        {g.waitingOrders > 0 && g.everyOrderFrom ? (
          <span
            className="rc-date-mark rc-all-mark"
            data-testid="receipt-all-marker"
            style={{ left: `${position(g.everyOrderFrom)}%` }}
          >
            A
          </span>
        ) : null}
        {entered ? (
          <span
            className="rc-date-mark rc-entered-mark"
            data-suits={!!suits}
            data-testid="receipt-entered-marker"
            style={{ left: `${position(entered)}%` }}
          >
            E
          </span>
        ) : null}
      </div>
      <Text size="xs" c="dimmed">
        {stock}
      </Text>
      <Group gap={6} wrap="nowrap" align="flex-start">
        <Text size="xs">{orders}</Text>
        <Hint label={rule}>
          <button type="button" className="rc-rule" aria-label="How long stock must keep">
            <IconInfoCircle size={14} aria-hidden />
          </button>
        </Hint>
      </Group>
      <Text size="xs" c="dimmed">
        D: orders due now. A: all orders waiting. E: entered expiry date.
      </Text>
      {entered ? (
        // Which dates the entered date keeps past is said in words; the colour of a date that suits every waiting
        // order is a second sign only.
        <Text size="xs" className="rc-entered-date" data-suits={!!suits} data-testid="receipt-entered-date">
          {enteredDateSentence(entered, g)}
        </Text>
      ) : null}
    </Box>
  );
}
