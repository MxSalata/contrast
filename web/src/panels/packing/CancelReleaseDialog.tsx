// "Cancel release": a dialog that asks for an optional reason and sends the cancel once per opening, with one key, so
// a second press or a press after no answer sends the same request again. A refusal is shown in the dialog in the
// answer's own words; after the cancel the dialog closes and focus goes back to the control that opened it.
import { Alert, Button, Group, Modal, Stack, Text, Textarea } from '@mantine/core';
import { IconAlertTriangle } from '@tabler/icons-react';
import { useQueryClient } from '@tanstack/react-query';
import { useEffect, useEffectEvent, useLayoutEffect, useRef, useState } from 'react';
import { ApiError, isStaleAnswer, newAction, type Action } from '@/api/client';
import { keys, useCancelRelease, useResetting } from '@/api/hooks';
import type { Release } from '@/api/types';
import { isLost, useLostOutcome } from '@/api/ownChange';
import * as W from '@/api/words';
import { useAnswerClose } from '@/panels/answerClose';
import { LostLine } from '@/panels/LostLine';
import * as P from './words';

/** The longest reason the cancel takes. */
export const REASON_MOST = 500;

export interface CancelReleaseDialogProps {
  /** The release to cancel, from the release list or the release itself. */
  release: Release;
  opened: boolean;
  /** Called on "Keep the release", Escape, and after the cancel succeeds. */
  onClose(): void;
}

export function CancelReleaseDialog({ release, opened, onClose }: CancelReleaseDialogProps) {
  const client = useQueryClient();
  const leave = useAnswerClose();
  // Each opening has its own form (its own key, reason and answer). The outgoing form stays drawn only while the dialog
  // fades after "Keep the release" or Escape, so it keeps its last content; opened again meanwhile, a new form is drawn.
  const [opening, setOpening] = useState(opened ? 1 : 0);
  const [wasOpened, setWasOpened] = useState(opened);
  const [form, setForm] = useState(opened);
  if (opened !== wasOpened) {
    setWasOpened(opened);
    if (opened) {
      setOpening(opening + 1);
      setForm(true);
    }
  }
  // Which opening is on the page now, for an answer that arrives after its own opening was closed.
  const now = useRef({ opening, opened });
  useLayoutEffect(() => {
    now.current = { opening, opened };
  }, [opening, opened]);
  // Whatever the dialog met (a refusal says the release moved on), the page reads the release again as it closes.
  const close = () => {
    void client.invalidateQueries({ queryKey: ['release'] });
    void client.invalidateQueries({ queryKey: keys.releases });
    onClose();
  };
  // The control that opened the dialog: a dialog that leaves at once gives the focus back itself.
  const opener = useRef<HTMLElement | null>(null);
  useLayoutEffect(() => {
    if (opened && document.activeElement instanceof HTMLElement) opener.current = document.activeElement;
  }, [opened]);
  // Closed by the cancel's answer: the dialog leaves at once, but only the opening that sent it; a later opening stays.
  // The focus goes back to the opener, or, where the cancel took it away, to the Released tab (the board's banner) or to
  // the strip that says what became of a packing task's answer (the task's own form).
  const cancelled = (from: number) => {
    if (!now.current.opened || now.current.opening !== from) return;
    leave.answered(() => {
      setForm(false);
      close();
    });
    setTimeout(() => {
      if (opener.current?.isConnected) opener.current.focus();
      else
        (
          document.querySelector<HTMLElement>('[data-testid="board-tab-released"]') ??
          document.querySelector<HTMLElement>('[data-testid="task-live"]')
        )?.focus();
    }, 10);
  };
  return (
    <Modal
      key={leave.key}
      opened={opened}
      onClose={close}
      onExitTransitionEnd={() => {
        if (!now.current.opened) setForm(false);
      }}
      title={P.CANCEL_TITLE}
      centered
      returnFocus
      data-testid="cancel-release-dialog"
    >
      {form ? (
        <CancelForm key={opening} release={release} onClose={close} onCancelled={() => cancelled(opening)} />
      ) : null}
    </Modal>
  );
}

/** The dialog's body: drawn afresh at each opening, so each opening has its own key and its own reason. */
function CancelForm({
  release,
  onClose,
  onCancelled,
}: {
  release: Release;
  onClose(): void;
  onCancelled(): void;
}) {
  const cancel = useCancelRelease(release.releaseId, onCancelled);
  const resetting = useResetting();
  const [action] = useState<Action>(() => newAction());
  const [reason, setReason] = useState('');

  const send = () => {
    const text = reason.trim();
    cancel.mutate({ action, reason: text === '' ? undefined : text });
  };

  const error = cancel.error;
  const lost = isLost(error);
  const message =
    error && !isStaleAnswer(error) && !lost
      ? error instanceof ApiError
        ? error.message
        : W.NO_ANSWER
      : null;
  // A cancel whose answer was lost: once the release, read again, says it is cancelled, the dialog leaves as after an
  // answer; while it says it is not, the dialog says so and the cancel is offered again.
  const outcome = useLostOutcome(lost ? cancel.context : undefined);
  const done = useEffectEvent(onCancelled);
  useEffect(() => {
    if (outcome === 'done') done();
  }, [outcome]);

  return (
    <Stack gap="sm">
      <Text size="sm">{P.CANCEL_BODY}</Text>
      <Textarea
        label={P.CANCEL_REASON}
        value={reason}
        onChange={(e) => setReason(e.currentTarget.value.slice(0, REASON_MOST))}
        maxLength={REASON_MOST}
        autosize
        minRows={2}
        description={P.reasonCount(reason.length, REASON_MOST)}
        data-testid="cancel-reason"
        data-autofocus
      />
      {lost ? <LostLine pressed={cancel.context} words={W.LOST_CANCEL} testId="cancel-lost" /> : null}
      {message ? (
        <Alert
          role="alert"
          color="red"
          icon={<IconAlertTriangle size={18} aria-hidden />}
          data-testid="cancel-error"
        >
          {message}
        </Alert>
      ) : null}
      <Group justify="flex-end" gap="sm">
        <Button variant="default" onClick={onClose} data-testid="cancel-keep">
          {P.KEEP_RELEASE}
        </Button>
        <Button
          color="red"
          onClick={send}
          loading={cancel.isPending}
          disabled={resetting}
          data-testid="cancel-confirm"
        >
          {W.CANCEL_RELEASE}
        </Button>
      </Group>
    </Stack>
  );
}
