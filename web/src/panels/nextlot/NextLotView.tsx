// "Next lot to use" at #/next-lot: for one ingredient, a quantity and a ship date, the lot to use next with its
// expiry and what is free in it, why that lot, and the lots passed over, first to expire first, each with its reason.
// It opens over the board, as the supplier list does, and reads GET /lots/next and nothing else. Every figure, date
// and id comes from that answer; the request comes from the address, or else from the answers the page holds.
import {
  Alert,
  Anchor,
  Badge,
  Box,
  Button,
  Group,
  Loader,
  Modal,
  NativeSelect,
  Stack,
  Table,
  Text,
  TextInput,
} from '@mantine/core';
import { IconAlertTriangle, IconExternalLink, IconX } from '@tabler/icons-react';
import { Fragment, useId, useState } from 'react';
import { type Location, useLocation, useNavigate } from 'react-router';
import { ApiError, apiPageCall, nextLotAddress, nextLotQuery, type NextLotRequest } from '@/api/client';
import { count } from '@/api/format';
import { useWorkspaceInfo } from '@/api/hooks';
import { useHeldLine } from '@/api/ownChange';
import { ReadAgain } from '@/panels/ReadAgain';
import type { Ingredient, LotView, NextLotResponse } from '@/api/types';
import * as W from '@/api/words';
import { LOT_STATUS_WORDS } from '@/panels/evidence/words';
import { OPENS_NEW_TAB } from '@/panels/shortage/words';
import { ScrollTable } from '@/ScrollTable';
import { ShipDateInput } from './ShipDateInput';
import {
  NEXT_LOT_PATH,
  nextLotPath,
  requestInSearch,
  useIngredients,
  nextLotKey,
  useNextLot,
  useShortRunOut,
} from './request';
import * as N from './words';
import './nextlot.css';

/** The reasons a lot is passed over, in the order the lot function tests them. */
const SKIP_ORDER: readonly LotView['status'][] = [
  'expired',
  'no_expiry',
  'shelf_life_too_short',
  'empty',
  'fully_reserved',
];

const LOT_COLOR: Partial<Record<LotView['status'], string>> = {
  expired: 'gray',
  no_expiry: 'gray',
  shelf_life_too_short: 'yellow',
  empty: 'gray',
  fully_reserved: 'red',
};

/**
 * Whether the view was opened from within the page, so going back returns there. An address opened directly has the
 * router's first entry; a change of the form replaces the entry and carries this fact on in its state.
 */
function openedFromPage(location: Location): boolean {
  const carried = (location.state as { fromPage?: boolean } | null)?.fromPage;
  return carried ?? location.key !== 'default';
}

/**
 * The view over the board while the address is its own; Close and Escape go back to where it was opened from, or to
 * the board when it was opened at its own address.
 */
export function NextLotView() {
  const location = useLocation();
  const navigate = useNavigate();
  const opened = location.pathname === NEXT_LOT_PATH;
  const close = () => (openedFromPage(location) ? navigate(-1) : navigate('/'));
  return (
    <Modal.Root
      opened={opened}
      onClose={close}
      size="min(1080px, calc(100vw - 32px))"
      centered
      returnFocus
      // A view to read, with no form in it: a press on the dimmed page closes it by its own Close.
      closeOnClickOutside
      data-testid="next-lot"
    >
      <Modal.Overlay />
      <Modal.Content className="nl-content" data-kit-tour="next-lot">
        <Modal.Header component="div" className="nl-header">
          <Stack gap={2}>
            <Text className="nl-source">{N.SOURCE}</Text>
            <Modal.Title className="nl-title" tabIndex={-1} data-autofocus data-testid="next-lot-heading">
              {N.HEADING}
            </Modal.Title>
          </Stack>
          {/* The title bar stays in view while the view scrolls, with its Close at the top. */}
          <Button
            variant="default"
            onClick={close}
            leftSection={<IconX size={18} aria-hidden />}
            className="nl-close"
            data-testid="next-lot-close"
          >
            {N.CLOSE}
          </Button>
        </Modal.Header>
        <Modal.Body className="nl-body">{opened ? <Body search={location.search} /> : null}</Modal.Body>
      </Modal.Content>
    </Modal.Root>
  );
}

/** The answer for the request the address names, the default filled in for what it leaves out. */
function Body({ search }: { search: string }) {
  const navigate = useNavigate();
  const location = useLocation();
  const info = useWorkspaceInfo();
  const ingredients = useIngredients();
  const named = requestInSearch(search);
  const planningDate = info.data?.context.planningDate;
  const part = named.part ?? ingredients.first;
  const request: NextLotRequest | null =
    part && planningDate
      ? { part, quantity: named.quantity ?? 1, shipDate: named.shipDate ?? planningDate }
      : null;
  const answer = useNextLot(request);
  // From the reader's own receipt, release, cancel or reset until it is read again, the answer is the plan's before.
  const held = useHeldLine(nextLotKey(request));
  const runOut = useShortRunOut(answer.data ? answer.data.partId : null);
  // A change of the form is a new request: the address names it, so it can be shared and Close still goes back.
  const ask = (change: Partial<NextLotRequest>) => {
    if (!request) return;
    navigate(nextLotPath({ ...request, ...change }), {
      replace: true,
      state: { fromPage: openedFromPage(location) },
    });
  };
  if (!request) {
    if (info.isError) return <Failed error={info.error} onRetry={() => void info.refetch()} />;
    if (ingredients.error) return <Failed error={ingredients.error} onRetry={ingredients.retry} />;
    if (ingredients.ready && ingredients.list.length === 0)
      return (
        <Text size="sm" py="md" data-testid="next-lot-no-ingredients">
          {N.NO_INGREDIENTS}
        </Text>
      );
    return <Waiting words={N.LOADING_INGREDIENTS} />;
  }
  return (
    <Stack gap="md">
      {answer.data && held ? (
        <Box>
          <Text size="sm" role="status" py="md" data-testid="next-lot-planning">
            {held}
          </Text>
          <ReadAgain readKey={nextLotKey(request)} />
        </Box>
      ) : answer.data ? (
        <Box>
          <Answer answer={answer.data} />
          {runOut !== null ? (
            <Text className="nl-agree" data-testid="next-lot-free-means">
              {N.freeMeans({
                partName: runOut.partName,
                position: runOut.position!,
                usableUnits: runOut.usableUnits,
              })}
            </Text>
          ) : null}
        </Box>
      ) : answer.isError ? (
        <Failed error={answer.error} onRetry={() => void answer.refetch()} />
      ) : (
        <Waiting words={N.LOADING} />
      )}
      <RequestForm
        request={request}
        planningDate={planningDate!}
        ingredients={ingredients.list}
        onAsk={ask}
      />
      {answer.data && !held ? <PassedOver answer={answer.data} /> : null}
      <ApiAddress request={request} />
    </Stack>
  );
}

function Waiting({ words }: { words: string }) {
  return (
    <Group gap="xs" role="status" py="md" data-testid="next-lot-loading">
      <Loader size="sm" aria-hidden />
      <Text size="sm">{words}</Text>
    </Group>
  );
}

function Failed({ error, onRetry }: { error: unknown; onRetry(): void }) {
  return (
    <Alert
      role="alert"
      color="red"
      icon={<IconAlertTriangle size={18} aria-hidden />}
      title={error instanceof ApiError ? error.message : W.NO_ANSWER}
      data-testid="next-lot-error"
    >
      <Button size="xs" variant="light" color="red" onClick={onRetry}>
        {W.TRY_AGAIN}
      </Button>
    </Alert>
  );
}

/** Why no lot may still ship: the lots passed over, counted by reason in the lot function's order. */
function noLotReason(answer: NextLotResponse): string {
  if (answer.skipped.length === 0) return N.NO_STOCK;
  return SKIP_ORDER.map((s) => [s, answer.skipped.filter((l) => l.status === s).length] as const)
    .filter(([, n]) => n > 0)
    .map(([s, n]) => N.reasonCount(s, n))
    .join(', ');
}

/** The view's first three lines: the request, the answer, and why. */
function Answer({ answer }: { answer: NextLotResponse }) {
  // The words of the rule follow the reading of the shelf life's last day the answer itself names.
  const lastDay = answer.shelfLifeLastDay;
  const asked = answer.shipDateRaised ? answer.shipDate : null;
  const lot = answer.lot;
  const several = answer.result === 'covered' && answer.picks.length > 1;
  return (
    <Box className="nl-answer" data-testid="next-lot-answer" data-result={answer.result}>
      <Text className="nl-request" data-testid="next-lot-request">
        {N.requestLine(answer.partName, answer.quantity, answer.shipDateForPlanning, asked)}
      </Text>
      {answer.result === 'covered' && lot && !several ? (
        <Text className="nl-line" data-testid="next-lot-line">
          {N.oneLot(lot.lotId, lot.expiry ?? '', lot.freeQuantity)}
        </Text>
      ) : null}
      {several ? (
        <>
          <Text className="nl-line" data-testid="next-lot-line">
            {N.severalLots(answer.picks.length)}
          </Text>
          <ol className="nl-picks" data-testid="next-lot-picks">
            {answer.picks.map((k) => (
              <li key={k.lotId}>{N.fromLot(k.lotId, k.quantity, k.expiry)}</li>
            ))}
          </ol>
        </>
      ) : null}
      {answer.result === 'not_enough' ? (
        <Text className="nl-line nl-line-short" data-testid="next-lot-line">
          {N.notEnough(answer.freeEligibleUnits, answer.shortfall, answer.quantity)}
        </Text>
      ) : null}
      {answer.result === 'none_free' ? (
        <Text className="nl-line nl-line-short" data-testid="next-lot-line">
          {N.noLot(noLotReason(answer))}
        </Text>
      ) : null}
      <Text className="nl-why" data-testid="next-lot-why">
        {answer.result === 'covered'
          ? N.whyFirst(answer.boundary, answer.shelfLifeDays, answer.freeEligibleUnits, lastDay)
          : N.lastTo(answer.boundary, answer.shelfLifeDays, lastDay)}
      </Text>
      {/* Only where the other reading of the last day takes other lots: each reading's lots on a row of their own. */}
      {answer.otherReading ? <Readings answer={answer} /> : null}
    </Box>
  );
}

/** Whether a lot's expiry falls on the answer's last day itself: its date is the boundary's. */
const onBoundary = (expiry: string | null, boundary: string) =>
  !!expiry && expiry.slice(0, 10) === boundary.slice(0, 10);

/**
 * Both readings of the shelf life's last day, a row each in a fixed order: the lots each takes and the first one's
 * expiry, the reading the answer follows marked in force, and a lot that expires on the last day itself marked. Every
 * lot, date and mark comes from the answer and its `otherReading`.
 */
function Readings({ answer }: { answer: NextLotResponse }) {
  const headingId = useId();
  const other = answer.otherReading!;
  const rows = [
    { ...answer, reading: answer.shelfLifeLastDay, inForce: true },
    { ...other, reading: other.shelfLifeLastDay, inForce: false },
  ].sort((a, b) => (a.reading === 'counts' ? 0 : 1) - (b.reading === 'counts' ? 0 : 1));
  return (
    <Box className="nl-readings">
      <Text component="h3" id={headingId} className="nl-h3">
        {N.readingsHeading(answer.shelfLifeDays)}
      </Text>
      <Table
        aria-labelledby={headingId}
        verticalSpacing={4}
        className="nl-table"
        data-testid="next-lot-readings"
      >
        <Table.Thead>
          <Table.Tr>
            {N.READINGS_COLUMNS.map((c) => (
              <Table.Th key={c} scope="col">
                {c}
              </Table.Th>
            ))}
          </Table.Tr>
        </Table.Thead>
        <Table.Tbody>
          {rows.map((r) => {
            const several = r.result === 'covered' && r.picks.length > 1;
            return (
              <Table.Tr
                key={r.reading}
                data-testid={`next-lot-reading-${r.reading}`}
                data-in-force={r.inForce}
              >
                <Table.Th scope="row" fw={400}>
                  {N.readingName(r.reading)}
                  {r.inForce ? (
                    <>
                      {' '}
                      <Badge variant="light" radius="xl" tt="none" data-testid="next-lot-in-force">
                        {N.IN_FORCE}
                      </Badge>
                    </>
                  ) : null}
                </Table.Th>
                <Table.Td>
                  {/* Each lot on its own, the mark right after the lot that expires on the last day itself. */}
                  {N.readingLotItems(r).map((item, i) => (
                    <Fragment key={i}>
                      <span className="nl-lots">{item.text}</span>
                      {item.lot && onBoundary(item.lot.expiry ?? null, answer.boundary) ? (
                        <>
                          {' '}
                          <Badge
                            color="yellow"
                            variant="light"
                            radius="xl"
                            tt="none"
                            data-testid="next-lot-on-the-day"
                          >
                            {N.onTheLastDay(answer.shelfLifeDays)}
                          </Badge>
                        </>
                      ) : null}
                    </Fragment>
                  ))}
                </Table.Td>
                <Table.Td className="nl-nowrap">
                  {r.lot?.expiry ? N.readingExpiry(r.lot.expiry, several) : ''}
                </Table.Td>
              </Table.Tr>
            );
          })}
        </Table.Tbody>
      </Table>
    </Box>
  );
}

/** The ingredient, the quantity and the ship date of the request, each change asked at once. */
function RequestForm({
  request,
  planningDate,
  ingredients,
  onAsk,
}: {
  request: NextLotRequest;
  planningDate: string;
  ingredients: Ingredient[];
  onAsk(change: Partial<NextLotRequest>): void;
}) {
  const headingId = useId();
  // An ingredient the list does not hold (named in the address) is offered as its id, so the choice shows the request.
  const options = ingredients.some((p) => p.partId === request.part)
    ? ingredients
    : [{ partId: request.part, partName: request.part }, ...ingredients];
  return (
    <Box
      component="form"
      className="nl-form"
      aria-labelledby={headingId}
      onSubmit={(e) => e.preventDefault()}
    >
      <Text id={headingId} className="nl-form-title">
        {N.ANOTHER_REQUEST}
      </Text>
      <Group gap="sm" align="flex-end" wrap="wrap">
        <NativeSelect
          label={N.INGREDIENT}
          value={request.part}
          onChange={(e) => onAsk({ part: e.currentTarget.value })}
          data={options.map((p) => ({ value: p.partId, label: p.partName }))}
          data-testid="next-lot-ingredient"
          className="nl-ingredient"
        />
        <QuantityInput quantity={request.quantity} onAsk={onAsk} />
        <ShipDateInput
          value={request.shipDate ?? planningDate}
          planningDate={planningDate}
          onAsk={(shipDate) => onAsk({ shipDate })}
        />
      </Group>
    </Box>
  );
}

/**
 * The quantity as typed, so a number of several digits is typed into one field that keeps the focus; each whole number
 * of at least one is asked at once. A quantity the address changes otherwise (going back) replaces what was typed.
 */
function QuantityInput({
  quantity,
  onAsk,
}: {
  quantity: number;
  onAsk(change: Partial<NextLotRequest>): void;
}) {
  const [draft, setDraft] = useState(String(quantity));
  const [asked, setAsked] = useState(quantity);
  if (quantity !== asked) {
    setAsked(quantity);
    if (Number(draft) !== quantity) setDraft(String(quantity));
  }
  return (
    <TextInput
      label={N.QUANTITY}
      type="number"
      min={1}
      step={1}
      value={draft}
      onChange={(e) => {
        const typed = e.currentTarget.value;
        setDraft(typed);
        const n = Number(typed);
        if (typed !== '' && Number.isInteger(n) && n >= 1) onAsk({ quantity: n });
      }}
      data-testid="next-lot-quantity"
      className="nl-quantity"
    />
  );
}

/**
 * The lots passed over, first to expire first, each with its reason in the lots view's words. An empty lot holds
 * nothing to weigh, so the empty ones are counted on one folded line under the others instead of listed with them.
 */
function PassedOver({ answer }: { answer: NextLotResponse }) {
  const headingId = useId();
  const sorted = [...answer.skipped].sort(
    (a, b) => (a.expiry ?? '9').localeCompare(b.expiry ?? '9') || a.lotId.localeCompare(b.lotId),
  );
  const lots = sorted.filter((l) => l.status !== 'empty');
  const empty = sorted.filter((l) => l.status === 'empty');
  return (
    <Box className="nl-block">
      <Text component="h3" id={headingId} className="nl-h3">
        {N.PASSED_OVER} <span className="nl-dim">· {N.PASSED_OVER_ORDER}</span>
      </Text>
      {sorted.length === 0 ? (
        <Text size="sm" data-testid="next-lot-none-passed-over">
          {N.NONE_PASSED_OVER}
        </Text>
      ) : lots.length === 0 ? null : (
        <ScrollTable minWidth={520}>
          <Table
            aria-labelledby={headingId}
            verticalSpacing={5}
            className="nl-table"
            data-testid="next-lot-passed-over"
          >
            <Table.Thead>
              <Table.Tr>
                {N.PASSED_OVER_COLUMNS.map((c, i) => (
                  <Table.Th key={c} scope="col" ta={i === 1 || i === 2 ? 'right' : undefined}>
                    {c}
                  </Table.Th>
                ))}
              </Table.Tr>
            </Table.Thead>
            <Table.Tbody>
              {lots.map((l) => (
                <Table.Tr key={l.lotId} data-testid={`next-lot-skipped-${l.lotId}`}>
                  <Table.Th scope="row" fw={400}>
                    <span className="nl-nowrap">
                      {l.expiry ? N.expiryDate(l.expiry) : LOT_STATUS_WORDS.no_expiry}
                    </span>{' '}
                    <span className="nl-id">{N.shortLot(l.lotId)}</span>
                  </Table.Th>
                  <Table.Td ta="right" className="nl-num">
                    {count(l.quantity)}
                  </Table.Td>
                  <Table.Td ta="right" className="nl-num">
                    {l.status === 'expired' ? N.expiredUnits(l.freeQuantity) : count(l.freeQuantity)}
                  </Table.Td>
                  <Table.Td>
                    <Badge color={LOT_COLOR[l.status] ?? 'gray'} variant="light" radius="xl" tt="none">
                      {LOT_STATUS_WORDS[l.status]}
                    </Badge>
                  </Table.Td>
                </Table.Tr>
              ))}
            </Table.Tbody>
          </Table>
        </ScrollTable>
      )}
      {empty.length ? (
        <details className="nl-empty" data-testid="next-lot-empty">
          <summary className="nl-empty-line">{N.emptyLots(empty.length)}</summary>
          <ul className="nl-empty-list">
            {empty.map((l) => (
              <li key={l.lotId} data-testid={`next-lot-skipped-${l.lotId}`}>
                {N.emptyLot(l.lotId, l.expiry)}
              </li>
            ))}
          </ul>
        </details>
      ) : null}
    </Box>
  );
}

/** The call's name in the API's description, which the API page's address takes. */
const NEXT_LOT_CALL = 'getNextLot';

/** The same request as an address of the API, which opens its answer in a new tab; and the call on the API page. */
function ApiAddress({ request }: { request: NextLotRequest }) {
  const address = nextLotAddress(request);
  return (
    <Text size="sm" c="dimmed" className="nl-api" data-testid="next-lot-api">
      {N.SAME_FROM_API}{' '}
      <Anchor href={address} target="_blank" rel="noopener" className="nl-api-link">
        <code>{address}</code>
        <IconExternalLink size={12} aria-hidden className="nl-api-icon" />
        <span className="nl-hidden">{OPENS_NEW_TAB}</span>
      </Anchor>{' '}
      {/* The address alone answers raw JSON: the API page shows the same call with its fields named and filled. */}
      <Anchor
        href={apiPageCall(NEXT_LOT_CALL, nextLotQuery(request))}
        target="_blank"
        rel="noopener"
        className="nl-api-page"
        data-testid="next-lot-api-page"
      >
        {N.OPEN_IN_API_PAGE}
        <IconExternalLink size={12} aria-hidden className="nl-api-icon" />
        <span className="nl-hidden">{OPENS_NEW_TAB}</span>
      </Anchor>
    </Text>
  );
}
