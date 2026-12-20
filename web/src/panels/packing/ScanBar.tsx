// The scan bar above the packing list: a scan, or a lot typed and Enter, picks the next line in queue order that takes
// from that lot, through the release's own route; a refusal says why in the page's warning box. The bar stays under the
// page's header while the list scrolls (not on a phone), and none of it is printed.
import { Alert, Anchor, Button, Group, Text, TextInput } from '@mantine/core';
import { useMediaQuery } from '@mantine/hooks';
import { IconAlertTriangle, IconCheck } from '@tabler/icons-react';
import { useQueryClient } from '@tanstack/react-query';
import { memo, useEffect, useLayoutEffect, useRef, useState, type FormEvent, type RefObject } from 'react';
import { ApiError, newAction } from '@/api/client';
import { actionTime, clockTime, sentenceDate } from '@/api/format';
import {
  keepAnswer,
  sendScan,
  sendUndo,
  standingPicks,
  usePicks,
  type PickAnswer,
  type PickRecord,
  type Picks,
  type PickTrace,
} from '@/api/picks';
import type { Release } from '@/api/types';
import * as W from '@/api/words';
import { Hint } from '@/kit/components/Hint';
import { shortId } from './manifest';
import { readCode, scanQueue, type Code } from './scan';
import * as S from './scanWords';

/** The width below which the bar is not sticky and its hint goes once a line is picked. */
const PHONE = '(max-width: 36em)';
/** The bar's height, kept on the page's root so a row brought into view is never under the bar. */
export const SCAN_HEIGHT_PROPERTY = '--packing-scan-now';

type Said = { kind: 'picked' | 'undone'; text: string; pickId: string | null; trace: PickTrace | null };

/** A code to try without a scanner: what the button shows and what it sends, as a scanner of the printed code would. */
export type TryCode = { lot: string; code: string; hint: string };

/**
 * The lot of the release's next line not yet picked, in queue order, and a lot the instance names whose scan is
 * refused for a later expiry; each null when there is none or the picks are not read yet.
 */
export function tryCodes(
  release: Release,
  picks: Picks | undefined,
): { next: TryCode | null; later: TryCode | null } {
  if (!picks) return { next: null, later: null };
  const standing = standingPicks(picks);
  let next: TryCode | null = null;
  for (const o of [...(release.orders ?? [])].sort((a, b) => a.position - b.position)) {
    const k = o.picks.find((x) => !standing.has(`${o.orderId} ${x.lotId}`));
    if (k) {
      const lot = shortId(k.lotId);
      next = {
        lot,
        code: `${release.releaseId} ${k.partId} ${k.lotId}`,
        hint: S.tryNextHint(lot, o.position, o.customerName),
      };
      break;
    }
  }
  const t = (picks.tryRefused ?? []).find((x) => x.reason === 'earlier_lot_first');
  const later = t
    ? { lot: shortId(t.lotId), code: t.code, hint: S.tryLaterHint(shortId(t.lotId), t.partName) }
    : null;
  return { next, later };
}

/** The sentence of one answer, from its own figures and names. */
export function answerWords(a: PickAnswer, code: Code | null, planningDate: string): string {
  const day = (d: string | null | undefined) => (d ? sentenceDate(d, planningDate) : '');
  const p = a.pick;
  if (a.result === 'picked' && p && a.order) {
    const line = S.picked({
      quantity: p.quantity,
      lot: shortId(p.lotId),
      ingredient: p.partName,
      position: p.position ?? 0,
      store: p.customerName ?? '',
      picked: a.order.picked,
      lines: a.order.lines,
    });
    return a.release.picked >= a.release.lines ? `${line} ${S.RELEASE_DONE}` : line;
  }
  if (a.result === 'undone' && p) return S.undone(shortId(p.lotId), p.position ?? 0, p.customerName ?? '');
  const typed = code?.lot ?? '';
  const lot = a.lot ? shortId(a.lot.lotId) : typed;
  switch (a.reason) {
    case 'already_picked':
      return S.alreadyPicked(lot);
    case 'may_not_ship':
      return a.lot?.status === 'expired'
        ? S.expired(lot, day(a.rule?.shipDate), day(a.lot?.expiry))
        : S.mayNotShip(lot, day(a.rule?.shipDate), day(a.lot?.expiry), a.rule?.shelfLifeDays ?? 0);
    case 'earlier_lot_first':
      return S.earlierLotFirst(
        shortId(a.useLot?.lotId ?? ''),
        day(a.useLot?.expiry),
        lot,
        day(a.lot?.expiry),
      );
    case 'not_in_release':
      return S.notInRelease(lot);
    case 'part_not_in_release':
      return S.partNotInRelease(a.lot?.partName ?? '');
    case 'another_release':
      return S.anotherRelease(code?.kind === 'printed' ? code.releaseId : '');
    case 'ambiguous_code':
      return S.ambiguous(typed);
    case 'unknown_code':
      return S.unknown(typed);
    case 'not_picked':
      return S.ALREADY_UNDONE;
    default:
      return a.message;
  }
}

/** The sentence of a scan that met an error or no answer. */
export function errorWords(e: unknown): string {
  if (e instanceof ApiError && e.code === 'production_stopped') return S.PRODUCTION_STOPPED;
  if (e instanceof ApiError && e.status > 0) return `${e.message} ${S.NOTHING_PICKED}`;
  return `${W.NO_ANSWER} ${S.NOTHING_PICKED}`;
}

/** One frame later, so a live region emptied first announces the same sentence again. */
const nextFrame = (f: () => void) => {
  if (typeof window.requestAnimationFrame === 'function') window.requestAnimationFrame(() => f());
  else window.setTimeout(f, 16);
};

export function ScanBar({ release }: { release: Release }) {
  const client = useQueryClient();
  const picks = usePicks(release.releaseId);
  const [said, setSaid] = useState<Said | null>(null);
  const [refused, setRefused] = useState('');
  /** Once a scan has been answered the hint has done its work, and the bar keeps to its field and the answer. */
  const [answeredOnce, setAnsweredOnce] = useState(false);
  const queue = useRef(scanQueue());
  const field = useRef<HTMLInputElement>(null);
  const bar = useRef<HTMLDivElement>(null);
  /** The pick whose line is brought into view once its sentence is drawn. */
  const pending = useRef<PickRecord | null>(null);
  const phone = useMediaQuery(PHONE, false);
  const lines = picks.data?.lines ?? (release.orders ?? []).reduce((sum, o) => sum + o.picks.length, 0);
  const picked = picks.data?.picked ?? 0;
  const tries = tryCodes(release, picks.data);

  // The bar's height on the page's root, for the rows' scroll margin.
  useEffect(() => {
    const el = bar.current;
    const root = document.documentElement;
    if (!el || typeof ResizeObserver === 'undefined') return;
    const observer = new ResizeObserver(() => keepHeight(el));
    observer.observe(el);
    return () => {
      observer.disconnect();
      root.style.removeProperty(SCAN_HEIGHT_PROPERTY);
    };
  }, []);

  // The picked line is brought into view only after the sentence above it is drawn, so that sentence cannot push the
  // line back out of the window.
  useLayoutEffect(() => {
    const pick = pending.current;
    if (!said || !pick) return;
    pending.current = null;
    bringIntoView(pick, bar.current);
  }, [said]);

  const show = (next: Said | null, refusal: string, pick: PickRecord | null = null) => {
    pending.current = pick;
    setSaid(null);
    setRefused('');
    setAnsweredOnce(true);
    nextFrame(() => {
      setSaid(next);
      setRefused(refusal);
    });
  };

  const answered = (a: PickAnswer, code: Code | null) => {
    keepAnswer(client, release.releaseId, a);
    const text = answerWords(a, code, release.planningDate);
    if (a.result === 'refused') return show(null, text);
    const pick = a.result === 'picked' ? (a.pick ?? null) : null;
    show({ kind: a.result, text, pickId: a.pick?.pickId ?? null, trace: a.trace ?? null }, '', pick);
  };

  const submit = (e: FormEvent<HTMLFormElement>) => {
    e.preventDefault();
    // Read and cleared at once, so the next burst of a scanner never joins this code.
    const input = field.current;
    const raw = input?.value ?? '';
    if (input) input.value = '';
    // A tap on Pick on a touch screen closes the keyboard, so the row picked is seen; Enter keeps the field.
    const submitter = (e.nativeEvent as SubmitEvent).submitter;
    if (submitter && window.matchMedia?.('(pointer: coarse)').matches) field.current?.blur();
    send(raw);
  };

  /** One code, typed, scanned or tried, sent in its turn through the release's scan route. */
  const send = (raw: string) => {
    const code = readCode(raw);
    if (!code) return;
    const action = newAction();
    void queue
      .current(() => sendScan(release.releaseId, code.text, action))
      .then(
        (a) => answered(a, code),
        (err: unknown) => show(null, errorWords(err)),
      );
  };

  const undo = (pickId: string) => {
    const action = newAction();
    field.current?.focus();
    void queue
      .current(() => sendUndo(release.releaseId, pickId, action))
      .then(
        (a) => answered(a, null),
        (err: unknown) => show(null, errorWords(err)),
      );
  };

  return (
    <div ref={bar} className="packing-noprint packing-scan" data-testid="scan-bar">
      <form className="packing-scan-form" onSubmit={submit} noValidate>
        <Group gap="sm" align="flex-end" wrap="nowrap" className="packing-scan-row">
          <ScanField inputRef={field} />
          <Button type="submit" data-testid="scan-pick">
            {S.PICK}
          </Button>
        </Group>
        {tries.next || tries.later ? (
          <Group gap={6} wrap="wrap" role="group" aria-label={S.TRY_GROUP} className="packing-scan-try">
            <Text size="xs" c="dimmed" aria-hidden>
              {S.TRY}
            </Text>
            {tries.next ? (
              <TryButton
                code={tries.next}
                words={S.tryNext}
                onTry={send}
                testId="scan-try-next"
                phone={phone}
              />
            ) : null}
            {tries.later ? (
              <TryButton
                code={tries.later}
                words={S.tryLater}
                onTry={send}
                testId="scan-try-later"
                phone={phone}
              />
            ) : null}
          </Group>
        ) : null}
        <Text size="sm" c="dimmed" className="packing-scan-count" data-testid="scan-count">
          {S.linesPicked(picked, lines)}
        </Text>
      </form>
      {answeredOnce || (phone && picked > 0) ? null : (
        <Text size="xs" c="dimmed" className="packing-scan-hint">
          {S.HINT}
        </Text>
      )}
      <div role="status" aria-live="polite" className="packing-scan-said" data-testid="scan-said">
        {said ? (
          <Group gap={6} wrap="nowrap" align="flex-start" className="packing-scan-line" data-kind={said.kind}>
            {said.kind === 'picked' ? (
              <IconCheck size={16} aria-hidden className="packing-scan-mark" />
            ) : null}
            <Text size="sm">{said.text}</Text>
            {said.kind === 'picked' && said.pickId ? (
              <Button
                variant="subtle"
                size="compact-sm"
                className="packing-scan-undo"
                onClick={() => undo(said.pickId!)}
                data-testid="scan-undo"
              >
                {S.UNDO}
              </Button>
            ) : null}
            {said.trace ? <TraceRef trace={said.trace} /> : null}
          </Group>
        ) : null}
      </div>
      <div
        aria-live="assertive"
        aria-atomic="true"
        className="packing-scan-refused"
        data-testid="scan-refused"
      >
        {refused ? (
          <Alert
            role="none"
            color="yellow"
            py={1}
            px={8}
            className="packing-scan-refusal"
            icon={<IconAlertTriangle size={16} aria-hidden />}
          >
            <Text size="sm">{refused}</Text>
          </Alert>
        ) : null}
      </div>
    </div>
  );
}

/**
 * The field, apart from the bar so that nothing the bar shows draws it again: an input drawn again has its attributes
 * written again, which a reader's own action may be watching. It holds its own value; Escape clears it.
 */
const ScanField = memo(function ScanField({ inputRef }: { inputRef: RefObject<HTMLInputElement | null> }) {
  return (
    <TextInput
      ref={inputRef}
      label={S.LABEL}
      onKeyDown={(e) => {
        if (e.key === 'Escape') e.currentTarget.value = '';
      }}
      autoComplete="off"
      autoCorrect="off"
      autoCapitalize="off"
      spellCheck={false}
      enterKeyHint="go"
      classNames={{ input: 'packing-scan-input', root: 'packing-scan-field' }}
      data-testid="scan-field"
    />
  );
});

/**
 * A small button that sends one code as a scanner would. On a phone a tap sends the code without opening the
 * explanation, and the explanation, when it opens, stands under the button: above it, it would cover the field and Pick
 * on the row over the buttons.
 */
function TryButton({
  code,
  words,
  onTry,
  testId,
  phone,
}: {
  code: TryCode;
  words: (lot: string) => string;
  onTry: (code: string) => void;
  testId: string;
  phone: boolean;
}) {
  return (
    <Hint label={code.hint} touch={!phone} position={phone ? 'bottom' : undefined}>
      <Button
        variant="default"
        size="compact-xs"
        className="packing-scan-try-button"
        onClick={() => onTry(code.code)}
        data-testid={testId}
      >
        {words(code.lot)}
      </Button>
    </Hint>
  );
}

/** The reference of a scan's message in the product's production: its session, linked to its trace where one opens. */
function TraceRef({ trace }: { trace: PickTrace }) {
  const words = S.traceRef(trace.sessionId);
  return trace.href ? (
    <Anchor
      href={trace.href}
      target="_blank"
      rel="noopener"
      size="sm"
      className="packing-scan-trace"
      aria-label={S.traceLabel(trace.sessionId)}
      data-testid="scan-trace"
    >
      {words}
    </Anchor>
  ) : (
    <Hint label={S.traceLabel(trace.sessionId)}>
      <Text size="sm" c="dimmed" className="packing-scan-trace" data-testid="scan-trace">
        {words}
      </Text>
    </Hint>
  );
}

/** The bar's height as drawn now, on the page's root, for the rows' scroll margin. */
function keepHeight(bar: HTMLElement) {
  const height = Math.round(bar.getBoundingClientRect().height);
  document.documentElement.style.setProperty(SCAN_HEIGHT_PROPERTY, `${height}px`);
}

/**
 * Brings the Picked cell of a pick into view, below the header and the bar, and sideways too where the orders' table
 * scrolls in its own box (a narrow window); the focus stays in the field.
 */
function bringIntoView(pick: PickRecord, bar: HTMLElement | null) {
  const cell = document.querySelector(`[data-pick-line="${pick.orderId} ${pick.lotId}"]`);
  if (bar) keepHeight(bar);
  cell?.scrollIntoView?.({ block: 'nearest', inline: 'nearest' });
}

/** A picked line's mark in its Picked cell: a tick and the time, on screen only. */
export function PickedMark({ pick, timeZone }: { pick: PickRecord; timeZone: string }) {
  const label = S.pickedAt(actionTime(pick.pickedAt, timeZone), pick.source === 'page');
  return (
    <Hint label={label}>
      <span className="packing-noprint packing-picked" role="img" aria-label={label} data-testid="pick-mark">
        <IconCheck size={14} aria-hidden />
        {clockTime(pick.pickedAt, timeZone)}
      </span>
    </Hint>
  );
}

/** The progress at the end of an order's heading, once one of its lines is picked; on screen only. */
export function OrderProgress({ picked, lines }: { picked: number; lines: number }) {
  if (picked <= 0) return null;
  const all = picked >= lines;
  return (
    <span className="packing-noprint packing-order-progress" data-all={all} data-testid="order-progress">
      {all ? <IconCheck size={14} aria-hidden /> : null}
      {all ? S.orderAllPicked(lines) : S.orderPicked(picked, lines)}
    </span>
  );
}
