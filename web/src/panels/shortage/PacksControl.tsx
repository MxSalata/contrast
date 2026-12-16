import {
  ActionIcon,
  Anchor,
  Badge,
  Box,
  Button,
  Group,
  Loader,
  NumberInput,
  Text,
  VisuallyHidden,
} from '@mantine/core';
import { IconAlertTriangle } from '@tabler/icons-react';
import {
  useCallback,
  useId,
  useLayoutEffect,
  useRef,
  useState,
  type CSSProperties,
  type KeyboardEvent,
} from 'react';
import { useOrderEvidence, useWorkspaceInfo } from '@/api/hooks';
import type { InboundView, PacksAt, ShortageDetail } from '@/api/types';
import * as W from '@/api/words';
import {
  aheadOfNamed,
  dueNowFreed,
  freesAny,
  openingQuantity,
  packsStops,
  stepAt,
  usePacks,
  usePacksAt,
  useSettled,
} from './packs';
import { publishPacksShown } from './packsShown';
import * as R from './packsWords';
import * as P from './words';
import './packs.css';

/** How long the control rests on a quantity before the orders it makes short are asked for. */
export const PACKS_SETTLE_MS = 300;
/** How many orders made short are listed before "Show the other N". */
export const PACKS_ROWS_SHOWN = 3;
/** How far Page Up and Page Down move the control. */
export const PACKS_PAGE_STEP = 10;

type Lost = PacksAt['lost']['orders'][number];
/** The order the control names (the one marked on the board), as the rows of the orders made short need it. */
type Named = { orderId: string; customerName: string; position: number; readyFrom: number | null };

/**
 * One order made short, as a row of one shape: the store (another order of the store named is said to be another), its
 * place in the queue, the day it is due, the tag "Becomes short" with its icon, what it lacks and the baskets it can no
 * longer ship, its own reason where it differs from the one said above the rows, and "Why?", which names the earlier
 * orders that take what it needs. Between the cells, words a screen reader reads as a pause.
 */
function LostRow({ order, named, shared }: { order: Lost; named: Named | null; shared: string | null }) {
  const [open, setOpen] = useState(false);
  const whyId = useId();
  const taken = order.shortOf.filter((p) => p.takenBy.total > 0);
  const another = !!named && order.customerName === named.customerName && order.orderId !== named.orderId;
  const key = R.reasonKey(order.shortOf);
  const own = key !== null && key !== shared ? R.ownReasonWords(order.shortOf) : '';
  const lacks = R.rowLacks(order.shortOf);
  const pause = <VisuallyHidden>, </VisuallyHidden>;
  return (
    <li className="pk-row" data-testid={`packs-lost-${order.position}`} data-another={another || undefined}>
      <span className="pk-row-store">{R.rowStore(order.customerName, another)}</span>
      {pause}
      <span className="pk-row-queue">{R.rowQueue(order.position)}</span>
      {pause}
      <span className="pk-row-due">{R.rowDue(order.committedShipDate)}</span>
      {pause}
      <Badge
        variant="light"
        radius="xl"
        tt="none"
        size="sm"
        className="pk-tag"
        leftSection={<IconAlertTriangle size={12} aria-hidden />}
      >
        {R.BECOMES_SHORT}
      </Badge>
      {lacks ? (
        <>
          {pause}
          <span className="pk-row-lacks">{lacks}</span>
        </>
      ) : null}
      {pause}
      <span className="pk-row-baskets">{R.rowBaskets(order.remainingBaskets)}</span>
      {own ? (
        <>
          {pause}
          <span className="pk-row-own">{own}</span>
        </>
      ) : null}
      {taken.length > 0 ? (
        <>
          <VisuallyHidden>. </VisuallyHidden>
          <Anchor
            component="button"
            type="button"
            size="sm"
            className="sh-inline-button pk-row-why"
            aria-expanded={open}
            aria-controls={whyId}
            onClick={() => setOpen((o) => !o)}
            data-testid={`packs-why-${order.position}`}
          >
            {P.PACKS_WHY}
          </Anchor>
          <Box id={whyId} hidden={!open} className="pk-row-why-text">
            {open
              ? taken.map((p) => (
                  <Text size="sm" c="dimmed" key={p.partId}>
                    {P.packsWhy(p.partName, p.takenBy)}
                  </Text>
                ))
              : null}
          </Box>
        </>
      ) : null}
    </li>
  );
}

/**
 * The orders the quantity chosen makes short, read for that quantity once the control rests on it, as rows of one
 * shape under the reason most of them share, said once. Where one of them is another order of the store named, a line
 * above them says that the order named is still freed at that quantity, when every quantity from there on keeps it ready.
 */
function LostRows({
  at,
  quantity,
  partName,
  named,
  loading,
  failed,
  onRetry,
}: {
  at: PacksAt | null;
  quantity: number;
  partName: string;
  named: Named | null;
  loading: boolean;
  failed: boolean;
  onRetry: () => void;
}) {
  const [all, setAll] = useState(false);
  if (!at || at.quantity !== quantity) {
    if (failed)
      return (
        <Group gap={8} mt={4} data-testid="packs-rows-not-read">
          <Text size="sm">{P.PACKS_ROWS_NOT_READ}</Text>
          <Button size="compact-xs" variant="default" onClick={onRetry}>
            {W.TRY_AGAIN}
          </Button>
        </Group>
      );
    return loading ? (
      <Group gap={6} mt={4} role="status" data-testid="packs-rows-loading">
        <Loader size={12} aria-hidden />
        <Text size="sm">{P.PACKS_ROWS_LOADING}</Text>
      </Group>
    ) : null;
  }
  const orders = at.lost.orders;
  if (orders.length === 0) return null;
  const shown = all ? orders : orders.slice(0, PACKS_ROWS_SHOWN);
  // "Show the other N" shows what the list holds (50 at most); those past it are said as a number once all are shown.
  const rest = orders.length - PACKS_ROWS_SHOWN;
  const unlisted = Math.max(at.lost.total - orders.length, 0);
  // The reason most of the rows share is said once above them, worked out over every order the list holds, so that it
  // stays the same when the rest are shown.
  const shared = R.sharedReason(orders);
  const stillFreed =
    named !== null &&
    named.readyFrom !== null &&
    quantity >= named.readyFrom &&
    orders.some((o) => o.customerName === named.customerName && o.orderId !== named.orderId);
  return (
    <Box mt={4}>
      {named && stillFreed ? (
        <Text size="sm" data-testid="packs-still-freed">
          {P.packsStillFreed(named.customerName, named.position, quantity, partName)}
        </Text>
      ) : null}
      {shared ? (
        <Text size="sm" className="pk-reason" data-testid="packs-reason">
          {R.sharedReasonWords(shared.shortOf, orders.length)}
        </Text>
      ) : null}
      <ul className="pk-rows" aria-label={P.packsLostName(quantity, partName)} data-testid="packs-rows">
        {shown.map((o) => (
          <LostRow key={o.orderId} order={o} named={named} shared={shared?.key ?? null} />
        ))}
      </ul>
      {rest > 0 ? (
        <Anchor
          component="button"
          type="button"
          size="sm"
          className="sh-inline-button"
          aria-expanded={all}
          onClick={() => setAll((a) => !a)}
          data-testid="packs-more-rows"
        >
          {all ? P.PACKS_FEWER_ROWS : P.packsMoreRows(rest)}
        </Anchor>
      ) : null}
      {unlisted > 0 && (all || rest <= 0) ? (
        <Text size="sm" c="dimmed" data-testid="packs-unlisted">
          {P.packsUnlisted(unlisted)}
        </Text>
      ) : null}
    </Box>
  );
}

/**
 * "How many packs are enough?", of the shipment picked above, named under the heading: one control that moves the packs
 * received from none to all of them. It opens with the sentence that answers its heading (the fewest that free the
 * orders due now, and the last quantity before the first ready order becomes short), then the fewest that free the order
 * marked on the board and why that is more than it is short by, and the control on the last quantity before the first
 * loss (else on that fewest). Its stops come next, each named for what it is, directly above the three figures (gained,
 * lost as a count, and net) and the orders made short, which follow the control. A stop goes to its quantity with one
 * press, and once the control rests on one, a sentence says what that quantity frees and costs. The bar of gains and
 * losses is the picture's, for the whole shipment, so the view never shows two bars for one shipment. Exploring it
 * records nothing; how the losses run, what every figure assumes and the shipments weighed alone are behind "How this
 * is counted".
 */
export function PacksControl({ detail, ship }: { detail: ShortageDetail; ship: InboundView }) {
  const headingId = useId();
  const noteId = useId();
  const countedId = useId();
  const [counted, setCounted] = useState(false);
  const info = useWorkspaceInfo();
  // The order marked on the board; asked for once the workspace has said which it is (none on some workspaces).
  const orderId = info.data ? (info.data.startOrderId ?? null) : null;
  const { episodeId } = detail.shortage;
  const { planId } = detail.context;
  const query = usePacks(episodeId, planId, ship.shipmentId, orderId, !!info.data);
  const answer = query.data;
  // The heading takes the focus when the link under the tiles is pressed, brought into view under the page's header.
  const headingRef = useRef<HTMLHeadingElement>(null);
  const focusHeading = useCallback(() => {
    const h = headingRef.current;
    if (!h) return;
    h.scrollIntoView?.({ block: 'start' });
    h.focus({ preventScroll: true });
  }, []);
  // "Compare 119 and 120 packs": the control comes to the last quantity before the first loss, if it was moved, its
  // heading under the page's header, and the stop at the first loss takes the focus, so one Enter shows it.
  const [chosen, setChosen] = useState<number | null>(null);
  const answerRef = useRef(answer);
  useLayoutEffect(() => {
    answerRef.current = answer;
  }, [answer]);
  const lossRef = useRef<HTMLButtonElement>(null);
  const compare = useCallback(() => {
    const a = answerRef.current;
    if (!a || a.packs.firstLoss === null) return focusHeading();
    setChosen(a.packs.firstLoss - 1);
    headingRef.current?.scrollIntoView?.({ block: 'start' });
    (lossRef.current ?? headingRef.current)?.focus({ preventScroll: true });
  }, [focusHeading]);
  // Which shipment it shows and what it asked with, for the link under the tiles, said before the page is painted so
  // that the link's line stands from the first paint.
  const asked = !!info.data;
  const { shipmentId } = ship;
  useLayoutEffect(
    () => publishPacksShown({ episodeId, planId, shipmentId, orderId, asked, focus: focusHeading, compare }),
    [episodeId, planId, shipmentId, orderId, asked, focusHeading, compare],
  );
  // Where the answer names no order to free (once a receipt has freed the order marked on the board), the marked order
  // is read from its own evidence, so that an order of the same store made short is still said to be another one.
  const nameless = !!answer && !(answer.order?.fewest != null && answer.order.customerName);
  const marked = useOrderEvidence(nameless ? orderId : null).data?.order;
  const range = useRef<HTMLInputElement>(null);
  const figuresRef = useRef<HTMLDListElement>(null);
  // While the control is moved by keys, its figures stay in view: when it takes the focus the browser scrolls only far
  // enough to show the slider, so the figures under it are brought up too, as little as that needs.
  const keepFiguresInView = () => {
    const show = () => figuresRef.current?.scrollIntoView?.({ block: 'nearest' });
    if (typeof requestAnimationFrame === 'function') requestAnimationFrame(show);
    else show();
  };
  const opening = answer ? openingQuantity(answer) : null;
  const quantity = chosen ?? opening ?? 0;
  const steps = answer?.packs.steps ?? [];
  const step = stepAt(steps, quantity);
  // The orders made short are asked for where the figures say there are some, once the control rests there; the
  // quantity the control opened on came with its own.
  const settled = useSettled(quantity, PACKS_SETTLE_MS);
  const openAt = answer?.at ?? null;
  const needsRows =
    !!answer && settled === quantity && (step?.ordersLost ?? 0) > 0 && openAt?.quantity !== quantity;
  const atQuery = usePacksAt(episodeId, planId, ship.shipmentId, needsRows ? quantity : null);
  const at = openAt?.quantity === quantity ? openAt : (atQuery.data ?? null);

  const partName = detail.shortage.partName;
  const fullQuantity =
    answer?.packs.fullQuantity ??
    ship.lines.filter((l) => l.partId === detail.shortage.partId).reduce((n, l) => n + l.quantity, 0);

  const move = (n: number) => setChosen(Math.min(Math.max(Math.round(n), 0), fullQuantity));
  // The control's keys, the same in every browser: one pack with an arrow, ten with Page Up and Page Down, none or all
  // of them with Home and End.
  const KEYS: Record<string, (n: number) => number> = {
    ArrowRight: (n) => n + 1,
    ArrowUp: (n) => n + 1,
    ArrowLeft: (n) => n - 1,
    ArrowDown: (n) => n - 1,
    PageUp: (n) => n + PACKS_PAGE_STEP,
    PageDown: (n) => n - PACKS_PAGE_STEP,
    Home: () => 0,
    End: () => fullQuantity,
  };
  const onKeyDown = (event: KeyboardEvent<HTMLInputElement>) => {
    const to = KEYS[event.key];
    if (!to || event.altKey || event.ctrlKey || event.metaKey) return;
    event.preventDefault();
    move(to(quantity));
    keepFiguresInView();
  };

  const heading = (
    <Text
      component="h4"
      fw={700}
      id={headingId}
      ref={headingRef}
      tabIndex={-1}
      className="sh-packs-heading pk-heading"
      data-testid="packs-heading"
    >
      {P.PACKS_HEADING}
      <Text component="span" display="block" size="sm" fw={400} data-testid="packs-shipment">
        {P.packsHeadingOf(fullQuantity, partName, ship.supplierName, ship.pastCommitted)}
      </Text>
    </Text>
  );
  if (!answer) {
    return (
      <Box className="sh-packs" role="group" aria-labelledby={headingId} data-testid="packs">
        {heading}
        {query.isError ? (
          <Group gap={8} data-testid="packs-not-read">
            <Text size="sm">{P.PACKS_NOT_READ}</Text>
            <Button size="compact-xs" variant="default" onClick={() => void query.refetch()}>
              {W.TRY_AGAIN}
            </Button>
          </Group>
        ) : (
          <Group gap={6} role="status" data-testid="packs-working">
            <Loader size={14} aria-hidden />
            <Text size="sm">{P.packsWorking(fullQuantity, partName)}</Text>
          </Group>
        )}
      </Box>
    );
  }

  const { packs, order } = answer;
  const gained = step?.ordersGained ?? 0;
  const lost = step?.ordersLost ?? 0;
  const named =
    order && order.fewest !== null && order.customerName && order.position !== null ? order : null;
  const stops = packsStops(answer);
  const due = dueNowFreed(packs.steps);
  const blocked = detail.shortage.figures.blockedOrders;
  const blockedDueNow = blocked.overdue + blocked.today;
  const ahead = named
    ? aheadOfNamed(answer, Object.values(detail.evidence.blockedOrdersByGroup).flat(), detail.shortage.partId)
    : null;
  // The sentence at a stop shows only once the control rests there, never while it moves.
  const restingStop = settled === quantity ? stops.find((s) => s.quantity === quantity) : undefined;
  // Each stop names the shipment it is a quantity of ("the late 440"), so none reads as advice about another one.
  const shipment = R.controlShipment(detail, ship);
  const stopWords = (s: (typeof stops)[number]) =>
    s.kind === 'fewest' && named
      ? P.packsStopFewest(s.quantity, shipment, named.customerName!)
      : s.kind === 'safe'
        ? P.packsStopSafe(s.quantity, shipment)
        : s.kind === 'loss'
          ? P.packsStopLoss(s.quantity)
          : P.packsStopWhole(shipment);
  return (
    <Box
      className="sh-packs"
      role="group"
      aria-labelledby={headingId}
      data-testid="packs"
      data-quantity={quantity}
    >
      {heading}
      <Text fw={600} data-testid="packs-opening">
        {freesAny(packs.steps)
          ? P.packsOpening({
              dueNow: due ? { ...due, blocked: blockedDueNow } : null,
              shortDueNow: blockedDueNow,
              firstLoss: packs.firstLoss,
              full: packs.fullQuantity,
              partName,
            })
          : P.packsFreeNothing(packs.fullQuantity, partName)}
      </Text>
      {named ? (
        <Text size="sm" data-testid="packs-fewest">
          {P.packsFewest(named.fewest!, partName, named.customerName!, named.position!)}
          {ahead ? (
            <>
              {' '}
              <span data-testid="packs-ahead">{P.packsAhead({ ...ahead, partName })}</span>
            </>
          ) : null}
        </Text>
      ) : null}
      <div className="pk-control">
        <input
          ref={range}
          type="range"
          className="pk-range"
          style={
            {
              '--pk-fill': `${packs.fullQuantity > 0 ? (quantity / packs.fullQuantity) * 100 : 0}%`,
            } as CSSProperties
          }
          min={0}
          max={packs.fullQuantity}
          step={1}
          value={quantity}
          onChange={(e) => move(Number(e.currentTarget.value))}
          onKeyDown={onKeyDown}
          onFocus={keepFiguresInView}
          aria-label={P.packsControlName(partName, ship.supplierName)}
          aria-valuetext={step ? P.packsValueText(quantity, partName, step) : undefined}
          aria-describedby={noteId}
          data-testid="packs-range"
        />
        <Group gap={4} wrap="nowrap" className="pk-box">
          <ActionIcon
            variant="default"
            size={30}
            aria-label={P.packsFewer(partName)}
            onClick={() => move(quantity - 1)}
            data-testid="packs-fewer"
          >
            <span aria-hidden>{'\u2212'}</span>
          </ActionIcon>
          <NumberInput
            size="xs"
            w={64}
            value={quantity}
            min={0}
            max={packs.fullQuantity}
            step={1}
            allowDecimal={false}
            allowNegative={false}
            clampBehavior="strict"
            hideControls
            onChange={(v) => {
              if (typeof v === 'number') move(v);
            }}
            aria-label={P.packsBoxName(packs.fullQuantity, partName)}
            classNames={{ input: 'pk-box-input' }}
            onFocus={keepFiguresInView}
            data-testid="packs-box"
          />
          <ActionIcon
            variant="default"
            size={30}
            aria-label={P.packsMore(partName)}
            onClick={() => move(quantity + 1)}
            data-testid="packs-more"
          >
            <span aria-hidden>+</span>
          </ActionIcon>
          <Text size="sm" fw={600} className="pk-of" data-testid="packs-value">
            {P.packsOfFull(packs.fullQuantity, partName)}
          </Text>
        </Group>
      </div>
      <Group gap={6} wrap="wrap" role="group" aria-label={P.PACKS_STOPS_NAME} className="sh-packs-stops">
        {stops.map((s) => (
          <Button
            key={s.kind}
            size="compact-xs"
            variant={s.quantity === quantity ? 'light' : 'default'}
            aria-pressed={s.quantity === quantity}
            onClick={() => setChosen(s.quantity)}
            ref={s.kind === 'loss' ? lossRef : undefined}
            data-testid={`packs-stop-${s.kind}`}
          >
            {stopWords(s)}
          </Button>
        ))}
      </Group>
      {step ? (
        <dl
          ref={figuresRef}
          className="sh-packs-figures pk-figures"
          aria-label={P.packsAt(quantity, partName)}
          data-testid="packs-figures"
        >
          <div className="sh-packs-figure" data-state={gained > 0 ? 'ready' : undefined}>
            <dt>{P.PACKS_GAINED}</dt>
            <dd>
              <span className="sh-packs-num">{P.packsFigure(gained)}</span>
              <span className="sh-packs-baskets">
                {P.packsBaskets(step.basketsGained)}
                {step.gainedDueNow > 0 ? ` · ${P.packsDueNow(step.gainedDueNow)}` : null}
              </span>
            </dd>
          </div>
          <div className="sh-packs-figure" data-state={lost > 0 ? 'short' : undefined}>
            <dt>{P.PACKS_LOST}</dt>
            <dd>
              <span className="sh-packs-num">{R.lostFigure(lost)}</span>
              <span className="sh-packs-baskets">{R.lostBaskets(step.basketsLost)}</span>
            </dd>
          </div>
          <div className="sh-packs-figure">
            <dt>{P.PACKS_NET}</dt>
            <dd>
              <span className="sh-packs-num">{P.packsFigure(step.netOrders)}</span>
              <span className="sh-packs-baskets">{P.packsBaskets(step.netBaskets)}</span>
            </dd>
          </div>
        </dl>
      ) : null}
      {restingStop && step ? (
        <Text size="sm" fw={600} mt={6} data-testid="packs-said">
          {P.packsSaid(quantity, partName, step, {
            whole: restingStop.kind === 'whole',
            next: stepAt(steps, quantity + 1),
          })}
        </Text>
      ) : null}
      {lost > 0 ? (
        <LostRows
          at={at}
          quantity={quantity}
          partName={partName}
          named={
            named
              ? {
                  orderId: named.orderId,
                  customerName: named.customerName!,
                  position: named.position!,
                  readyFrom: named.readyFrom,
                }
              : marked
                ? {
                    orderId: marked.orderId,
                    customerName: marked.customerName,
                    position: marked.position,
                    readyFrom: null,
                  }
                : null
          }
          loading={!at && (settled !== quantity || atQuery.isFetching || atQuery.isPending)}
          failed={atQuery.isError}
          onRetry={() => void atQuery.refetch()}
        />
      ) : null}
      <Group gap={6} mt={6} wrap="wrap" align="baseline">
        <Text size="xs" c="dimmed" id={noteId} data-testid="packs-note">
          {R.PACKS_EXPLORING}
        </Text>
        <Anchor
          component="button"
          type="button"
          size="xs"
          className="sh-inline-button"
          aria-expanded={counted}
          aria-controls={countedId}
          onClick={() => setCounted((c) => !c)}
          data-testid="packs-counted"
        >
          {P.PACKS_COUNTED}
        </Anchor>
      </Group>
      <Box id={countedId} hidden={!counted} data-testid="packs-counted-text">
        {counted ? (
          <>
            <Text size="xs" c="dimmed" mt={2} data-testid="packs-losses">
              {P.packsLosses({
                firstLoss: packs.firstLoss,
                every: packs.lossAtEveryQuantityFrom,
                steps: packs.steps,
                full: packs.fullQuantity,
                partName,
              })}
            </Text>
            <Text size="xs" c="dimmed" mt={2} data-testid="packs-basis">
              {P.packsBasis(partName, packs.otherLines.length > 0)}
            </Text>
            {packs.eachAlone.shipments > 1 ? (
              <Text size="xs" c="dimmed" mt={2} data-testid="packs-counted-once">
                {P.packsCountedOnce(
                  packs.eachAlone.shipments,
                  partName,
                  packs.eachAlone.ordersGained,
                  packs.eachAlone.ordersLost,
                )}
              </Text>
            ) : null}
          </>
        ) : null}
      </Box>
    </Box>
  );
}
