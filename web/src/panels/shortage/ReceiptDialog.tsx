// "Record receipt": the dock's receipt of one expected shipment. The form starts from the shipment's own lines with the
// expiry date empty (the data gives a shipment none and the page suggests none), with the facts under each date that
// the manager cannot read off the packs. "See what this changes" asks the instance to plan again with the entered lines,
// storing nothing; "Record receipt" records exactly the values previewed, with the plan the preview ran on. Any change
// after a preview takes "Record receipt" away until he looks again. Each press of "Record receipt" has its own key; an
// answer that never came is asked again with the same key and body, never a new key.
import {
  Accordion,
  Alert,
  Box,
  Button,
  Checkbox,
  Group,
  Loader,
  Modal,
  NativeSelect,
  ScrollArea,
  Stack,
  Text,
  TextInput,
  VisuallyHidden,
} from '@mantine/core';
import { IconCheck, IconFileText, IconInfoCircle } from '@tabler/icons-react';
import { WindowClose } from '@/kit/components/WindowClose';
import { useQueryClient } from '@tanstack/react-query';
import { useMediaQuery } from '@mantine/hooks';
import { useEffect, useId, useRef, useState, type CSSProperties, type ReactNode } from 'react';
import { ApiError, isStaleAnswer, newAction, recordReceipt, type Action } from '@/api/client';
import { actionTime, cellDate, quantityWithUnit, shortPartName } from '@/api/format';
import {
  afterReceipt,
  keys,
  planPress,
  readAgainAfterReceipt,
  usePreviewReceipt,
  useShipment,
} from '@/api/hooks';
import { dropOwnAction, lostOwnAction, pressOwnAction, readSince } from '@/api/ownChange';
import type {
  ReceiptPreview,
  ReceiptRequest,
  ShipmentDetail,
  ShipmentLine,
  ShortageDetail,
} from '@/api/types';
import * as W from '@/api/words';
import { TourDock, useTourCardShown, useTourTarget, type DockWords } from '@/kit/tour';
import { Details } from '@/panels/Details';
import { LostLine } from '@/panels/LostLine';
import { RECEIPT_TARGET } from '@/tour';
import { useAnswerClose } from '@/panels/answerClose';
import { receiptDetail } from './afterWords';
import * as R from './receiptWords';
import { NoteInput, NoteReadout } from './NoteInput';
import { sampleNote, type NoteLine } from './deliveryNote';
import { ReceiptRuler } from './ReceiptRuler';
import { OrderListView } from './OrderListView';
import { setRecordedReceipt } from './receiptStore';

const MONTHS = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
/** Years offered: the one before the planning date's (a date already past is accepted) to ten after it. */
const YEARS_BACK = 1;
const YEARS_AHEAD = 10;
/** How many times an answer that never came is asked for again, a second apart, before the page says so. */
const LOST_TRIES = 3;
/**
 * Seconds a preview or a record may wait before the waiting words give way to the server's fault. The request goes on
 * waiting: a record still answers once, and an answer that never comes is sent again with the same key.
 */
export const SLOW_SECONDS = 30;

const two = (n: string) => n.padStart(2, '0');
const wait = (ms: number) => new Promise((done) => setTimeout(done, ms));

interface LineForm {
  /** True when the note gave the value, false once the reader changed it, absent while neither has happened. */
  quantityRead?: boolean;
  expiryRead?: boolean;
  ticked: boolean;
  quantity: string;
  day: string;
  month: string;
  year: string;
}

/** The date three lists give, as YYYY-MM-DD; null until all three are chosen or when it is not on the calendar. */
export function dateOf(f: { day: string; month: string; year: string }): string | null {
  if (!f.day || !f.month || !f.year) return null;
  const d = `${f.year}-${two(f.month)}-${two(f.day)}`;
  const t = new Date(`${d}T00:00:00Z`);
  return !Number.isNaN(t.getTime()) && t.toISOString().slice(0, 10) === d ? d : null;
}

const wholeIn = (q: string, max: number) => /^\d+$/.test(q.trim()) && Number(q) >= 1 && Number(q) <= max;

/** What a form that holds no request still needs: the ticked lines without a date or a whole quantity, by name. */
export function needsOf(lines: ShipmentLine[], form: LineForm[]) {
  const ticked = lines.filter((_, i) => form[i].ticked);
  const name = (l: ShipmentLine) => shortPartName(l.partName, true);
  return {
    noneTicked: ticked.length === 0,
    noDate: lines.filter((_, i) => form[i].ticked && !dateOf(form[i])).map(name),
    badQuantity: lines.filter((l, i) => form[i].ticked && !wholeIn(form[i].quantity, l.quantity)).map(name),
  };
}

/** The request the form holds, or null while a ticked line lacks a quantity or a date. */
export function requestOf(
  shipmentId: string,
  lines: ShipmentLine[],
  form: LineForm[],
): ReceiptRequest | null {
  const out: ReceiptRequest['lines'] = [];
  for (const [i, l] of lines.entries()) {
    const f = form[i];
    if (!f.ticked) continue;
    const date = dateOf(f);
    if (!date || !wholeIn(f.quantity, l.quantity)) return null;
    out.push({ partId: l.partId, quantity: Number(f.quantity), expiryDate: date });
  }
  return out.length ? { shipmentId, lines: out } : null;
}

function ExpiryDate({
  form,
  planningDate,
  onChange,
  first,
  describedBy,
  marked,
}: {
  form: LineForm;
  planningDate: string;
  onChange(next: Partial<LineForm>): void;
  first: boolean;
  describedBy: string;
  /** Whether a delivery note was read: each field then says whether it was read from the note or typed. */
  marked: boolean;
}) {
  const year = Number(planningDate.slice(0, 4));
  const years = Array.from({ length: YEARS_BACK + YEARS_AHEAD + 1 }, (_, i) => String(year - YEARS_BACK + i));
  if (form.year && !years.includes(form.year)) years.push(form.year);
  const date = dateOf(form);
  const complete = !!(form.day && form.month && form.year);
  return (
    <fieldset className="rc-date">
      <legend className="rc-date-legend">{R.EXPIRY_DATE}</legend>
      <Group gap={6} wrap="wrap" align="center">
        <NativeSelect
          aria-label={R.EXPIRY_DAY}
          aria-describedby={describedBy}
          value={form.day}
          onChange={(e) => onChange({ day: e.currentTarget.value })}
          data={[{ value: '', label: R.DAY }, ...Array.from({ length: 31 }, (_, i) => String(i + 1))]}
          data-autofocus={first || undefined}
          className="rc-date-day"
        />
        <NativeSelect
          aria-label={R.EXPIRY_MONTH}
          value={form.month}
          onChange={(e) => onChange({ month: e.currentTarget.value })}
          data={[
            { value: '', label: R.MONTH },
            ...MONTHS.map((m, i) => ({ value: String(i + 1), label: m })),
          ]}
          className="rc-date-month"
        />
        <NativeSelect
          aria-label={R.EXPIRY_YEAR}
          value={form.year}
          onChange={(e) => onChange({ year: e.currentTarget.value })}
          data={[{ value: '', label: R.YEAR }, ...years]}
          className="rc-date-year"
        />
        <Text size="sm" fw={600} aria-live="polite" data-testid="receipt-reads" className="rc-reads">
          {date ? R.readsAs(date) : ''}
        </Text>
      </Group>
      {marked && form.expiryRead !== undefined && (form.day || form.month || form.year) ? (
        <FieldMark read={form.expiryRead} />
      ) : null}
      {complete && !date ? (
        <Text size="sm" c="red" mt={4}>
          {R.NOT_A_DATE}
        </Text>
      ) : null}
    </fieldset>
  );
}

/**
 * Where a field's value came from, once a delivery note was read: the note, or the reader's own typing. A field
 * carries no mark while it is empty, or while it holds what the shipment gave and nobody has changed it: nothing was
 * typed in it.
 */
function FieldMark({ read }: { read: boolean }) {
  return (
    <Text size="xs" className="rc-mark" data-read={read}>
      {read ? 'read from the note' : 'typed'}
    </Text>
  );
}

function Line({
  line,
  form,
  planningDate,
  onChange,
  first,
  several,
  fault,
  marked,
}: {
  line: ShipmentLine;
  form: LineForm;
  planningDate: string;
  onChange(next: Partial<LineForm>): void;
  first: boolean;
  several: boolean;
  fault: string | null;
  marked: boolean;
}) {
  const guideId = useId();
  const q = form.quantity.trim();
  const whole = /^\d+$/.test(q) && Number(q) >= 1;
  const over = whole && Number(q) > line.quantity;
  const lowered = form.ticked && whole && Number(q) < line.quantity;
  return (
    <Box className="rc-line" data-testid={`receipt-line-${line.partId}`}>
      {/* With several lines the name heads the line's own section, so the line does not repeat it. */}
      {several ? (
        <Checkbox
          label={R.RECEIVED}
          checked={form.ticked}
          onChange={(e) => onChange({ ticked: e.currentTarget.checked })}
        />
      ) : (
        <Text fw={700} className="rc-line-name">
          {R.lineName(line.partName)}
        </Text>
      )}
      {form.ticked ? (
        <>
          <Group gap="lg" align="flex-start" wrap="wrap" mt={6}>
            <Box>
              <TextInput
                label={R.QUANTITY}
                description={`of ${quantityWithUnit(line.quantity, line.partName)} shipped`}
                value={form.quantity}
                onChange={(e) => onChange({ quantity: e.currentTarget.value })}
                inputMode="numeric"
                className="rc-qty"
                data-testid={`receipt-quantity-${line.partId}`}
              />
              {marked && form.quantityRead !== undefined && form.quantity.trim() ? (
                <FieldMark read={form.quantityRead} />
              ) : null}
            </Box>
            <ExpiryDate
              form={form}
              planningDate={planningDate}
              onChange={onChange}
              first={first}
              describedBy={guideId}
              marked={marked}
            />
          </Group>
          {over ? (
            <Text size="sm" c="red" mt={4} data-testid="receipt-over">
              {R.overShipment(line.partName, line.quantity)}
            </Text>
          ) : q && !whole ? (
            <Text size="sm" c="red" mt={4}>
              {R.NOT_A_WHOLE_NUMBER}
            </Text>
          ) : null}
        </>
      ) : null}
      {lowered || !form.ticked ? (
        // A short delivery is a legitimate entry: the page's notice (an information mark and plain words), never a
        // fault's colour.
        <Group
          gap="xs"
          wrap="nowrap"
          align="flex-start"
          mt={4}
          data-testid={`receipt-rest-${line.partId}`}
          className="rc-notice"
        >
          <IconInfoCircle size={16} aria-hidden className="sh-icon" />
          <Text size="sm">
            {R.restNotExpected(line.partName, line.quantity, Number(q) || 0, form.ticked)}
          </Text>
        </Group>
      ) : null}
      {fault ? (
        <Text size="sm" c="red" mt={4} role="alert">
          {fault}
        </Text>
      ) : null}
      {form.ticked ? (
        <ReceiptRuler line={line} planningDate={planningDate} entered={dateOf(form)} id={guideId} />
      ) : null}
    </Box>
  );
}

function OrderLists({ preview, planningDate }: { preview: ReceiptPreview; planningDate: string }) {
  const c = preview.change;
  // The orders past a list's limit are all due later when the list already holds every one due now.
  const later = (list: typeof c.gained, dueNow: number) =>
    list.more > 0 && list.orders.filter((o) => ['overdue', 'today'].includes(o.dueGroup)).length >= dueNow;
  return (
    <Stack gap={4} mt={6}>
      {c.gained.total > 0 ? (
        <details className="rc-list" data-testid="receipt-gained-list">
          <summary>{R.gainedListLabel(c.gained.total)}</summary>
          <OrderListView
            list={c.gained}
            planningDate={planningDate}
            label={R.gainedListLabel(c.gained.total)}
            testId="receipt-gained"
            allDueLater={later(c.gained, c.gainedDueNow)}
          />
        </details>
      ) : null}
      {c.lost.total > 0 ? (
        <details className="rc-list" data-testid="receipt-lost-list">
          <summary>{R.lostListLabel(c.lost.total)}</summary>
          <OrderListView
            list={c.lost}
            planningDate={planningDate}
            label={R.lostListLabel(c.lost.total)}
            testId="receipt-lost"
            withShortOf
            allDueLater={later(c.lost, c.lostByDueGroup.overdue + c.lostByDueGroup.today)}
          />
        </details>
      ) : null}
    </Stack>
  );
}

type Phase = 'idle' | 'previewing' | 'recording' | 'checking';

/** The sentence for a refusal of the preview or the record, by its code; null where the lines carry it. */
function refusalOf(
  e: ApiError,
  ctx: { previewPlanId: string | null; timeZone: string; recording: boolean },
): string | null {
  const d = e.details ?? {};
  switch (e.code) {
    case 'bad_request':
      return R.unreadable(String(d.field ?? 'body'));
    case 'read_only':
      return R.READ_ONLY;
    case 'generation_ended':
      return R.RESET;
    case 'workspace_busy':
      return R.BUSY;
    case 'not_found':
      return R.NOT_IN_DATA;
    case 'invalid_state':
      return d.state === 'received' && typeof d.receiptId === 'string' && typeof d.receivedAt === 'string'
        ? R.alreadyReceived(actionTime(d.receivedAt, ctx.timeZone))
        : R.notExpected(String(d.state ?? ''));
    case 'plan_changed':
      return R.planMoved(ctx.previewPlanId ?? '', String(d.currentPlanId ?? ''));
    case 'quota_exceeded':
      return R.quotaReached(typeof d.value === 'number' ? d.value : 100);
    case 'rate_limited':
      return R.TOO_MANY;
    case 'data_error': {
      const items = Array.isArray(d.errors) ? (d.errors as { table?: string }[]) : [];
      if (items.some((x) => x.table === 'receiptLines')) return null;
      return ctx.recording ? R.planNotMade(e.message) : e.message;
    }
    default:
      return ctx.recording && e.status >= 500 ? R.planNotMade(e.message) : e.message;
  }
}

/** The receipt a refusal names when the shipment was received already: the sentence says when, Details holds its id. */
function receivedIdOf(e: unknown): string | null {
  if (!(e instanceof ApiError) || e.code !== 'invalid_state') return null;
  const d = e.details ?? {};
  return d.state === 'received' && typeof d.receiptId === 'string' && typeof d.receivedAt === 'string'
    ? d.receiptId
    : null;
}

/** The faults a 422 names, by part: the line's own sentence for each. */
function lineFaultsOf(e: unknown, shipment: ShipmentDetail): Record<string, string> {
  if (!(e instanceof ApiError) || e.code !== 'data_error') return {};
  const items = Array.isArray(e.details?.errors)
    ? (e.details.errors as { table?: string; id?: string; code?: string }[])
    : [];
  const out: Record<string, string> = {};
  for (const x of items) {
    if (x.table !== 'receiptLines' || !x.id) continue;
    const partId = x.id.split('/').pop() ?? '';
    const line = shipment.lines.find((l) => l.partId === partId);
    if (x.code === 'bad_receipt_quantity' && line) out[partId] = R.overShipment(line.partName, line.quantity);
    else if (x.code === 'unknown_reference') out[partId] = R.NOT_ON_SHIPMENT;
    else if (x.code === 'invalid_date') out[partId] = R.NOT_A_DATE;
  }
  return out;
}

function Form({
  shipment,
  episodeId,
  timeZone,
  onClose,
  onRecorded,
}: {
  shipment: ShipmentDetail;
  episodeId: string;
  timeZone: string;
  onClose(): void;
  /** Called once the receipt is recorded: the dialog closes on that answer. */
  onRecorded(): void;
}) {
  const client = useQueryClient();
  const planningDate = shipment.context.planningDate;
  const preview = usePreviewReceipt();
  const [form, setForm] = useState<LineForm[]>(() =>
    shipment.lines.map((l) => ({ ticked: true, quantity: String(l.quantity), day: '', month: '', year: '' })),
  );
  const [shown, setShown] = useState<{ request: ReceiptRequest; answer: ReceiptPreview } | null>(null);
  // The dialog opens on its first step, the quantities and expiry, with the quantity filled in and the date empty, so the
  // presses the judges' guide names stay the same. The shipment's facts and the ways to fill the form from a delivery
  // note are one press away, in the form's place, and are no step of their own.
  const [step, setStep] = useState(0);
  const [noteOpen, setNoteOpen] = useState(false);
  const [note, setNote] = useState<{ lines: NoteLine[]; photo: boolean } | null>(null);
  const fillNote = (lines: NoteLine[], photo: boolean) => {
    setRefusal(null);
    setFaults({});
    setNote({ lines, photo });
    noteRead.current = true;
    // A line the note does not carry keeps what the form holds, to be typed: reading a note never says that part of
    // the shipment is no longer expected.
    setForm((f) =>
      shipment.lines.map((line, i) => {
        const read = lines.find((item) => item.partId === line.partId);
        if (!read) return f[i];
        const [year, month, day] = read.expiryDate.split('-');
        return {
          ticked: true,
          quantity: String(read.quantity),
          day: String(Number(day)),
          month: String(Number(month)),
          year,
          quantityRead: true,
          expiryRead: true,
        };
      }),
    );
    setNoteOpen(false);
    setStep(0);
  };
  const [moved, setMoved] = useState(false);
  const [phase, setPhase] = useState<Phase>('idle');
  const [refusal, setRefusal] = useState<string | null>(null);
  const [refusedReceipt, setRefusedReceipt] = useState<string | null>(null);
  // The press of a receipt whose answer never came, while the page reads again whether it was recorded.
  const [lostPress, setLostPress] = useState<number | null>(null);
  const [faults, setFaults] = useState<Record<string, string>>({});
  const kept = useRef<{ action: Action; body: ReceiptRequest } | null>(null);
  const previewRef = useRef<HTMLDivElement>(null);
  const rootRef = useRef<HTMLDivElement>(null);
  // Whether a delivery note has filled the form.
  const noteRead = useRef(false);
  // While the tour's seventh step is up, its card stands at the top of this form and says which press comes next here.
  const tourCardShown = useTourCardShown();
  const onTourStep = useTourTarget() === RECEIPT_TARGET;
  useEffect(() => {
    const selector = noteOpen
      ? '[data-note-heading]'
      : step === 0
        ? '.rc-date-day select'
        : '[data-step-heading]';
    rootRef.current?.querySelector<HTMLElement>(selector)?.focus({ preventScroll: true });
    // Once a delivery note has filled the form, the expiry date it gave is brought into view, to be checked.
    if (step === 0 && !noteOpen && noteRead.current)
      rootRef.current?.querySelector<HTMLElement>('.rc-date')?.scrollIntoView?.({ block: 'nearest' });
  }, [step, noteOpen]);
  // Going back to the quantities takes the preview and "Record receipt" away until he looks again; the last preview is
  // kept only to say when a value has changed since it.
  const edit = () => setStep(0);
  const request = requestOf(shipment.shipment.shipmentId, shipment.lines, form);
  const current = !!shown && !!request && JSON.stringify(shown.request) === JSON.stringify(request);
  const busy = phase !== 'idle';
  // The waiting words give way to the server's fault once one wait has lasted too long; each press starts a new wait.
  const [waitNo, setWaitNo] = useState(0);
  const [slowFor, setSlowFor] = useState(-1);
  useEffect(() => {
    if (!busy) return;
    const t = setTimeout(() => setSlowFor(waitNo), SLOW_SECONDS * 1000);
    return () => clearTimeout(t);
  }, [busy, waitNo]);
  const slow = busy && slowFor === waitNo;

  // A new preview takes the focus; a refusal takes it instead, so a keyboard user reads why nothing was recorded.
  const refusalRef = useRef<HTMLDivElement>(null);
  useEffect(() => {
    if (phase === 'idle' && shown && current && !refusal) previewRef.current?.focus();
  }, [shown, current, phase, refusal]);
  useEffect(() => {
    if (refusal) refusalRef.current?.focus();
  }, [refusal]);

  const change = (i: number, next: Partial<LineForm>) => {
    setForm((f) =>
      f.map((x, j) =>
        j === i
          ? {
              ...x,
              ...next,
              quantityRead: next.quantity === undefined ? x.quantityRead : false,
              expiryRead:
                next.day === undefined && next.month === undefined && next.year === undefined
                  ? x.expiryRead
                  : false,
            }
          : x,
      ),
    );
    setRefusal(null);
    setFaults({});
  };
  const firstDate = form.find((f) => f.ticked && dateOf(f));
  const useForAll = () => {
    if (!firstDate) return;
    setForm((f) =>
      f.map((x) =>
        x.ticked
          ? { ...x, day: firstDate.day, month: firstDate.month, year: firstDate.year, expiryRead: false }
          : x,
      ),
    );
  };

  const ask = () => {
    if (!request || busy) return;
    setWaitNo((n) => n + 1);
    setPhase('previewing');
    setRefusal(null);
    setFaults({});
    setMoved(false);
    preview.mutate(request, {
      onSuccess: (answer) => {
        setShown({ request, answer });
        setStep(1);
        setPhase('idle');
      },
      onError: (e) => {
        setPhase('idle');
        if (isStaleAnswer(e)) return;
        setShown(null);
        setFaults(lineFaultsOf(e, shipment));
        setRefusedReceipt(receivedIdOf(e));
        setRefusal(
          e instanceof ApiError
            ? refusalOf(e, { previewPlanId: null, timeZone, recording: false })
            : String(e),
        );
      },
    });
  };

  const record = async () => {
    if (!shown || !current || moved || busy) return;
    const body: ReceiptRequest = { ...shown.request, basedOnPlanId: shown.answer.basis.planId };
    // A press after an answer that never came sends that same key and body again; any other press has its own key.
    const attempt =
      kept.current && JSON.stringify(kept.current.body) === JSON.stringify(body)
        ? kept.current
        : { action: newAction(), body };
    kept.current = attempt;
    setRefusal(null);
    setWaitNo((n) => n + 1);
    setPhase('recording');
    // From the press, nothing of the plan before the receipt is shown as current; a refusal takes that back. An answer
    // lost every time is no refusal: the shortage, read again, says whether this shipment's receipt is recorded.
    setLostPress(null);
    const shipmentOf = shipment.shipment.shipmentId;
    const pressed = pressOwnAction(
      client,
      planPress({
        tells: [keys.shortage(episodeId)],
        settle: (c, since) => {
          const detail = readSince<ShortageDetail>(c, keys.shortage(episodeId), since);
          return detail ? detail.evidence.receipts.some((r) => r.shipmentId === shipmentOf) : undefined;
        },
      }),
    );
    let lost = 0;
    let busyAgain = false;
    for (;;) {
      try {
        const answer = await recordReceipt(attempt.body, attempt.action);
        kept.current = null;
        // The dialog leaves first, at once; then the confirmation and the reads the receipt changes.
        onRecorded();
        setRecordedReceipt({ episodeId, answer: answer.data });
        // A receipt that closed this shortage: the view says so from this answer and asks for the shortage no more.
        const partId = client.getQueryData<ShortageDetail>(keys.shortage(episodeId))?.shortage.partId;
        const closesThis = answer.data.change.shortages.closed.some((x) => x.partId === partId);
        afterReceipt(client, pressed, closesThis ? episodeId : undefined);
        return;
      } catch (e) {
        if (isStaleAnswer(e)) return;
        const err = e instanceof ApiError ? e : null;
        const again =
          (err?.code === 'no_answer' && lost < LOST_TRIES) || (err?.code === 'workspace_busy' && !busyAgain);
        const lostEveryTime = err?.code === 'no_answer' && !again;
        if (!again && !lostEveryTime) dropOwnAction(client, pressed);
        if (err?.code === 'no_answer' && lost < LOST_TRIES) {
          lost += 1;
          setPhase('checking');
          await wait(1000);
          continue;
        }
        if (err?.code === 'workspace_busy' && !busyAgain) {
          busyAgain = true;
          await wait((err.retryAfter ?? 1) * 1000);
          continue;
        }
        setPhase('idle');
        if (lostEveryTime) {
          lostOwnAction(client, pressed);
          readAgainAfterReceipt(client);
          setLostPress(pressed);
          return;
        }
        kept.current = null;
        if (err?.code === 'plan_changed') setMoved(true);
        setFaults(lineFaultsOf(e, shipment));
        setRefusedReceipt(receivedIdOf(e));
        setRefusal(
          err
            ? refusalOf(err, { previewPlanId: shown.answer.basis.planId, timeZone, recording: true })
            : String(e),
        );
        return;
      }
    }
  };

  const answer = current ? shown!.answer : null;
  const sentences = answer ? R.previewSentences(answer, planningDate) : [];
  const comparison = answer ? R.comparisonSentence(answer) : null;
  const several = shipment.lines.length > 1;
  const lineOf = (l: ShipmentLine, i: number) => (
    <Line
      line={l}
      form={form[i]}
      planningDate={planningDate}
      onChange={(next) => change(i, next)}
      first={i === form.findIndex((f) => f.ticked)}
      several={several}
      marked={!!note}
      fault={faults[l.partId] ?? null}
    />
  );
  const finalRefusal = refusal === R.RESET || (refusal?.startsWith('This shipment was received') ?? false);
  // The button that records the receipt, where it is shown: the foot's line then says that pressing it records it.
  const recordShown = !finalRefusal && step >= 1 && !!answer && !moved;
  const seeShown = !finalRefusal && !noteOpen && (step === 0 || moved);
  // Under "See what this changes" while it cannot be pressed: what the form still needs, by line.
  const needed = seeShown && !request && !busy ? R.stillNeeded(needsOf(shipment.lines, form)) : null;
  const neededId = useId();
  const tourWords = onTourStep
    ? tourWordsOf({
        recording: phase === 'recording' || phase === 'checking',
        record: recordShown && answer ? R.recordLabel(answer) : null,
        filled: step === 0 && !noteOpen && !!request,
        sample: !!sampleNote(shipment.shipment.shipmentId),
      })
    : null;
  return (
    <Stack gap="sm" ref={rootRef} className="rc-form-root">
      {tourCardShown ? <TourDock words={tourWords} /> : null}
      {/* Everything above the foot: on a phone's sheet it scrolls alone, and the foot stays under it. */}
      <Stack gap="sm" className="rc-scroll">
        {/* The four steps as numbered circles joined by a line: a tick on each step done, the current one filled. The
          list role is kept for screen readers that drop it from a list drawn without markers. */}
        <ol className="rc-steps" aria-label="Receipt progress" role="list">
          {R.STEPS.map((label, i) => (
            <li key={label} aria-current={step === i ? 'step' : undefined} data-done={i < step || undefined}>
              <span className="rc-step-mark" aria-hidden="true">
                {i < step ? <IconCheck size={14} stroke={2.5} /> : i + 1}
              </span>
              <span className="rc-step-label">{label}</span>
              {i < step ? <VisuallyHidden>{R.STEP_DONE}</VisuallyHidden> : null}
            </li>
          ))}
        </ol>
        <Text component="h3" tabIndex={-1} data-step-heading className="rc-step-heading">
          {R.STEPS[step]}
        </Text>
        {step === 0 && noteOpen ? (
          <Text component="h4" tabIndex={-1} data-note-heading fw={700} m={0}>
            {R.THE_SHIPMENT}
          </Text>
        ) : null}
        {step === 0 && noteOpen ? (
          <div className="rc-shipment-facts">
            <Box className="rc-fact">
              <Text fw={600}>On this shipment</Text>
              {shipment.lines.map((line) => (
                <Text key={line.partId}>{quantityWithUnit(line.quantity, line.partName)}</Text>
              ))}
            </Box>
            <Box className="rc-fact">
              <Text fw={600}>Expected, not stock</Text>
              <Text>{cellDate(shipment.shipment.eta)}</Text>
              {shipment.shipment.committed ? (
                <Text size="sm" c="dimmed" data-testid="receipt-promised">
                  {R.promisedOn(shipment.shipment.committed)}
                </Text>
              ) : null}
            </Box>
            <Box className="rc-fact">
              <Text fw={600}>{R.RECEIVED_ON}</Text>
              <Text>{R.planningDay(planningDate)}</Text>
            </Box>
          </div>
        ) : null}
        {step === 0 && noteOpen ? (
          <NoteInput shipment={shipment} onRead={fillNote} onType={() => setNoteOpen(false)} />
        ) : null}
        {step === 0 && !noteOpen ? (
          // What a delivery note gave stays beside the form while the reader reviews it.
          <div className={note ? 'rc-read-grid' : undefined}>
            {note ? <NoteReadout lines={note.lines} photo={note.photo} shipment={shipment} /> : null}
            <Stack gap="sm" className="rc-form">
              <Group gap="sm" justify="space-between" wrap="wrap">
                <Text size="sm">{R.receivedOn(planningDate)}</Text>
                {/* Reading a delivery note is one press away and seen at once; typing the values needs no press of it. */}
                <Button
                  variant="outline"
                  size="sm"
                  leftSection={<IconFileText size={16} aria-hidden />}
                  onClick={() => setNoteOpen(true)}
                  disabled={busy}
                  data-testid="receipt-read-note"
                >
                  {R.READ_A_NOTE}
                </Button>
              </Group>
              {several ? (
                // One folding section per line, named by its ingredient; a single line stands alone, with no section.
                <Accordion multiple defaultValue={[shipment.lines[0].partId]}>
                  {shipment.lines.map((l, i) => (
                    <Accordion.Item key={l.partId} value={l.partId}>
                      <Accordion.Control>{R.lineName(l.partName)}</Accordion.Control>
                      <Accordion.Panel>{lineOf(l, i)}</Accordion.Panel>
                    </Accordion.Item>
                  ))}
                </Accordion>
              ) : (
                lineOf(shipment.lines[0], 0)
              )}
              {several && firstDate ? (
                <Box>
                  <Button variant="subtle" size="compact-sm" onClick={useForAll} disabled={busy}>
                    {R.USE_THIS_DATE}
                  </Button>
                </Box>
              ) : null}
            </Stack>
          </div>
        ) : null}
        {/* Said where the values are, and after them; the shipment's own step changes nothing to see again. */}
        {shown && !current && !busy && !noteOpen ? (
          <Text size="sm" fw={600} data-testid="receipt-changed">
            {R.CHANGED_SINCE_PREVIEW}
          </Text>
        ) : null}
        {answer && step >= 1 ? (
          <Box
            ref={previewRef}
            tabIndex={-1}
            className="rc-preview"
            data-testid="receipt-preview"
            aria-label={R.SEE_WHAT_THIS_CHANGES}
          >
            {answer.lines.length > 1 ? (
              // A shipment of several lines: each line recording records, with its quantity and date, folded or not.
              <Box data-testid="receipt-preview-lines" mb={4}>
                <Text size="sm" fw={600}>
                  {R.RECORDS_THESE_LINES}
                </Text>
                <ul className="rc-records">
                  {answer.lines.map((l) => (
                    <li key={l.partId}>
                      <Text size="sm" span>
                        {R.recordsLine(l)}
                      </Text>
                    </li>
                  ))}
                </ul>
              </Box>
            ) : null}
            {sentences.map((s) => (
              <Text key={s} size="sm" mb={4}>
                {s}
              </Text>
            ))}
            <OrderLists preview={answer} planningDate={planningDate} />
            {comparison ? (
              <Text size="xs" c="dimmed" mt={4} data-testid="receipt-comparison">
                {comparison}
              </Text>
            ) : null}
            {/* Apart from the preview's sentences: what recording does beyond this workspace's plan. */}
            {answer.productWrite?.writes ? (
              <Box mt={4}>
                <Text size="xs" c="dimmed" data-testid="receipt-adds-to-product">
                  {R.addsToProduct(answer.lines.length)}
                </Text>
              </Box>
            ) : null}
          </Box>
        ) : null}
        {lostPress !== null ? (
          <LostLine pressed={lostPress} words={W.LOST_RECEIPT} testId="receipt-lost" />
        ) : null}
        {refusal ? (
          <Alert
            ref={refusalRef}
            tabIndex={-1}
            color={finalRefusal ? 'gray' : 'red'}
            role="alert"
            data-testid="receipt-refusal"
          >
            {refusal}
          </Alert>
        ) : null}
        {refusal && refusedReceipt ? (
          <Details lines={[receiptDetail(refusedReceipt)]} testId="receipt-refusal-ids" />
        ) : null}
      </Stack>
      <Group gap="sm" className="rc-actions" justify="space-between" wrap="wrap">
        <Text size="xs" c="dimmed" className="rc-step-count" data-testid="receipt-step-count">
          {R.stepOf(step + 1, recordShown && answer ? R.recordLabel(answer) : null)}
        </Text>
        {/* The buttons stay together: on a narrow dialog they go under the step line, never one of them alone. */}
        <Group gap="sm" justify="flex-end" wrap="wrap" className="rc-buttons">
          {busy ? (
            <Group gap={6} role="status" data-testid="receipt-waiting">
              <Loader size="xs" aria-hidden />
              <Text size="sm">
                {slow
                  ? R.SERVER_SLOW
                  : phase === 'previewing'
                    ? R.WORKING_OUT
                    : phase === 'checking'
                      ? R.CHECKING
                      : R.RECORDING}
              </Text>
            </Group>
          ) : null}
          <Button
            variant="default"
            onClick={onClose}
            disabled={phase === 'recording' || phase === 'checking'}
          >
            {R.CLOSE}
          </Button>
          {finalRefusal ? null : (
            <>
              {step >= 1 ? (
                <Button variant="default" onClick={edit} disabled={busy}>
                  Back to quantities and expiry
                </Button>
              ) : null}
              {seeShown ? (
                <Button
                  onClick={ask}
                  disabled={!request || busy}
                  aria-describedby={needed ? neededId : undefined}
                  data-testid="receipt-see"
                >
                  {R.SEE_WHAT_THIS_CHANGES}
                </Button>
              ) : null}
              {recordShown && answer ? (
                <Button
                  onClick={() => {
                    setStep(2);
                    void record();
                  }}
                  disabled={busy}
                  data-testid="receipt-record"
                >
                  {R.recordLabel(answer)}
                </Button>
              ) : null}
            </>
          )}
        </Group>
        {/* In the foot that stays in view, on a line of its own under the buttons. */}
        {needed ? (
          <Text size="sm" ta="right" w="100%" id={neededId} data-testid="receipt-needed">
            {needed}
          </Text>
        ) : null}
      </Group>
    </Stack>
  );
}

/** The widths at which the dialog is a sheet over the whole screen: a phone's. */
export const RECEIPT_SHEET = '(max-width: 36em)';

/**
 * On a phone the dialog is a sheet over the whole screen: its title, then the form, which scrolls alone, then its foot
 * with the buttons, under the form and never over it.
 */
function Sheet({ children, style }: { children?: ReactNode; style?: CSSProperties }) {
  return (
    <div className="rc-sheet" style={style} data-testid="receipt-sheet">
      {children}
    </div>
  );
}

/**
 * What the tour's card says in the form while its seventh step is up: the next press here, in the buttons' own names.
 * Nothing in the form is pressed for the reader.
 */
export function tourWordsOf(s: {
  recording: boolean;
  /** The record button's words, once the preview offers it. */
  record: string | null;
  /** The form holds every value it needs, and "See what this changes" can be pressed. */
  filled: boolean;
  /** The shipment has a sample delivery note. */
  sample: boolean;
}): DockWords {
  if (s.recording) return { say: R.TOUR_RECORDING };
  if (s.record) return { say: R.tourRecord(s.record), press: ['[data-testid="receipt-record"]'] };
  if (s.filled) return { say: R.TOUR_SEE, press: ['[data-testid="receipt-see"]'] };
  if (s.sample)
    return {
      say: R.TOUR_FROM_NOTE,
      press: ['[data-testid="receipt-read-note"]', '[data-testid="receipt-sample-note"]'],
    };
  return { say: R.TOUR_TYPE_DATE };
}

/** The dialog of one shipment's receipt, opened from its row of the shipments table. */
export function ReceiptDialog({
  shipmentId,
  supplierName,
  episodeId,
  timeZone,
  onClose,
  onClosed,
}: {
  shipmentId: string | null;
  supplierName: string;
  episodeId: string;
  timeZone: string;
  onClose(): void;
  /** Called once the dialog has finished leaving the page, its fade included. */
  onClosed?(): void;
}) {
  const leave = useAnswerClose();
  const sheet = !!useMediaQuery(RECEIPT_SHEET, false, { getInitialValueInEffect: false });
  // While the dialog fades after Cancel or Escape it keeps the shipment it showed, not its loading line.
  const [lastId, setLastId] = useState(shipmentId);
  if (shipmentId && shipmentId !== lastId) setLastId(shipmentId);
  const id = shipmentId ?? lastId;
  const shipment = useShipment(id);
  const d = shipment.data;
  const title = d
    ? R.dialogTitle(d.shipment.supplierName, d.lines, d.shipment.eta)
    : `Record a receipt: ${supplierName}`;
  const whyNot =
    d && !d.canRecord
      ? d.whyNot === 'received' && d.shipment.received
        ? R.alreadyReceived(actionTime(d.shipment.received.recordedAt, timeZone))
        : d.whyNot === 'read_only'
          ? R.READ_ONLY
          : R.notExpected(d.shipment.status)
      : null;
  // Closed by the receipt's answer: the dialog leaves at once, and reads its shipment no more.
  const recorded = () =>
    leave.answered(() => {
      setLastId(null);
      onClose();
    });
  return (
    // The window's title bar is a plain box, not a header element: a header in the window would be a second banner
    // beside the page's own while the window is open.
    <Modal.Root
      key={leave.key}
      opened={shipmentId !== null}
      onClose={onClose}
      onExitTransitionEnd={() => {
        setLastId(null);
        onClosed?.();
      }}
      size={760}
      fullScreen={sheet}
      scrollAreaComponent={sheet ? Sheet : ScrollArea.Autosize}
      returnFocus={false}
      closeOnClickOutside={false}
      classNames={{ title: 'rc-title', body: 'rc-body' }}
      data-testid="receipt-dialog"
    >
      <Modal.Overlay />
      <Modal.Content>
        <Modal.Header component="div">
          <Modal.Title>{title}</Modal.Title>
          <WindowClose onClick={onClose} label={R.CLOSE} />
        </Modal.Header>
        <Modal.Body>
          {id ? (
            <Text size="xs" c="dimmed" mb={8} data-testid="receipt-shipment-id">
              {R.shipmentLine(id)}
            </Text>
          ) : null}
          {shipment.isError ? (
            <Alert color="red" role="alert">
              {shipment.error instanceof ApiError && shipment.error.code === 'not_found'
                ? R.NOT_IN_DATA
                : shipment.error instanceof Error
                  ? shipment.error.message
                  : R.NOT_IN_DATA}
            </Alert>
          ) : !d ? (
            <Group gap="xs" role="status">
              <Loader size="sm" aria-hidden />
              <Text size="sm">{R.LOADING_SHIPMENT}</Text>
            </Group>
          ) : whyNot ? (
            <Stack gap="sm">
              <Box>
                <Text size="sm" data-testid="receipt-why-not">
                  {whyNot}
                </Text>
                {d.whyNot === 'received' && d.shipment.received ? (
                  <Details
                    lines={[receiptDetail(d.shipment.received.receiptId)]}
                    testId="receipt-why-not-ids"
                  />
                ) : null}
              </Box>
              <Group justify="flex-end">
                <Button variant="default" onClick={onClose} data-autofocus>
                  {R.CLOSE}
                </Button>
              </Group>
            </Stack>
          ) : (
            <Form
              shipment={d}
              episodeId={episodeId}
              timeZone={timeZone}
              onClose={onClose}
              onRecorded={recorded}
            />
          )}
        </Modal.Body>
      </Modal.Content>
    </Modal.Root>
  );
}
