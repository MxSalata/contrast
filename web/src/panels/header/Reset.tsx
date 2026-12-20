// The workspace's reset: the button, the confirmation it opens, "Resetting" while the answer is awaited, and the
// refusal in the answer's own words. A reset that succeeds starts a new generation; the page then goes back to the
// board and reads everything again, which the shell does for every change of generation. A reset that meets a reset
// made first in another tab or browser (409 generation_ended) is no fault: the page follows that reset, and the
// confirmation says so in place of the reset's button.
import { useEffect, useRef, useState, useSyncExternalStore } from 'react';
import { Alert, Box, Button, Group, Loader, Modal, Text } from '@mantine/core';
import { IconAlertTriangle, IconRefresh } from '@tabler/icons-react';
import { ApiError, isStaleAnswer, newAction, type Action } from '@/api/client';
import { actionTime } from '@/api/format';
import { useAudit, useGenerationChange, useResetting, useResetWorkspace } from '@/api/hooks';
import type { Context, WorkspaceInfo } from '@/api/types';
import { isLost } from '@/api/ownChange';
import * as W from '@/api/words';
import { LostLine } from '@/panels/LostLine';
import { Hint } from '@/kit/components/Hint';
import { useAnswerClose } from '@/panels/answerClose';
import {
  KEEP_WORKING,
  RESET_CONFIRM_BODY,
  RESET_CONFIRM_PRODUCT,
  RESET_CONFIRM_TITLE,
  RESET_ELSEWHERE,
  RESET_IDLE,
  resetAt,
} from './words';

/**
 * Whether the reset pressed here met a reset made elsewhere first. Kept outside the control: while the page reads the
 * new generation from its start the header draws no reset for a moment, and the confirmation says what happened once it
 * is back, until the reader closes it.
 */
let metElsewhere = false;
const elsewhereHeard = new Set<() => void>();
function setMetElsewhere(value: boolean): void {
  if (metElsewhere === value) return;
  metElsewhere = value;
  for (const heard of [...elsewhereHeard]) heard();
}
const subscribeElsewhere = (heard: () => void) => {
  elsewhereHeard.add(heard);
  return () => void elsewhereHeard.delete(heard);
};
const readElsewhere = () => metElsewhere;
const endedElsewhere = (error: unknown) =>
  error instanceof ApiError && error.status === 409 && error.code === 'generation_ended';

/**
 * "Reset <HH:MM>": when this workspace was last reset, from the newest reset in its record, in the warehouse's time
 * zone. Nothing before the first reset.
 */
export function ResetTime({ info }: { info: WorkspaceInfo }) {
  const reset = info.context.generation > 1;
  const audit = useAudit({ type: 'workspace_reset' });
  const newest = reset ? audit.data?.items.find((item) => item.type === 'workspace_reset') : undefined;
  if (!newest) return null;
  return (
    <Hint label={W.ACTION_TIME_TITLE}>
      <Text size="sm" component="span" className="header-reset-time" data-testid="header-reset-time">
        {resetAt(actionTime(newest.at, info.rules.timeZone))}
      </Text>
    </Hint>
  );
}

/**
 * The refusal of a reset in words: the answer's own message, or the page's words when nothing answered. The reset
 * route answers no 404 of its own, so a 404 means the installation does not have the route yet: that is said plainly,
 * rather than the server's "nothing by that name".
 */
function refusalOf(error: unknown): string | null {
  if (!error || isStaleAnswer(error)) return null;
  if (error instanceof ApiError && error.status === 404) return W.RESET_NOT_AVAILABLE;
  return error instanceof ApiError ? error.message : W.NO_ANSWER;
}

/**
 * The reset button and its confirmation. It reads the context POST /workspace gave (which a reset replaces at once with
 * the new generation's), not the answer of GET /workspace, so it stays in place while the page reads the workspace
 * again after a reset.
 */
export function ResetControl({ context }: { context: Context }) {
  const reset = useResetWorkspace();
  const resetting = useResetting();
  const [opened, setOpened] = useState(false);
  const elsewhere = useSyncExternalStore(subscribeElsewhere, readElsewhere, readElsewhere);
  const leave = useAnswerClose();
  // Closed by the reset's answer, which starts the new generation: the confirmation leaves at once, before anything of
  // the new generation is drawn. (A generation started elsewhere closes it the same way: its workspace is gone.) The
  // reset pressed here, refused because the workspace was reset elsewhere first, met that reset: the confirmation stays
  // and says so. A refusal shown before is not shown again on the next opening. An end the page hears of from another
  // read while this reset is still on its way decides nothing: it may be this reset's own end or one made elsewhere,
  // and the reset's own answer says which.
  useGenerationChange((change) => {
    if (change.reason === 'ended' && reset.isPending && !change.ownReset) return;
    if (change.ownReset) {
      setMetElsewhere(true);
      return;
    }
    if (!reset.isPending) reset.reset();
    if (opened) leave.answered(() => setOpened(false));
  });
  // One key per reset the person confirms. A press that got no answer is sent again with the same key, so the
  // server answers it once; after a definite refusal the next press is a new request.
  const action = useRef<Action | null>(null);
  // Focus goes back to the reset button when the confirmation closes, once the button can take it again (it is off
  // while the reset runs).
  const button = useRef<HTMLButtonElement>(null);
  const refocus = useRef(false);
  useEffect(() => {
    if (!refocus.current || resetting || opened) return;
    refocus.current = false;
    button.current?.focus();
  }, [resetting, opened]);
  if (context.readOnly) return null;

  const label = resetting ? W.RESETTING : RESET_IDLE;
  const close = () => {
    if (resetting) return;
    reset.reset();
    setOpened(false);
    setMetElsewhere(false);
    refocus.current = true;
  };
  // The answer is taken from the promise, which settles even when the header was drawn again meanwhile (the page reads
  // the workspace again from its start as soon as it hears of an end). A reset made elsewhere first: the confirmation
  // stays and says so. An answer that came after the page had left the generation: the confirmation leaves, as for
  // any change of generation.
  const confirm = () => {
    action.current ??= newAction();
    reset.mutateAsync(action.current).then(
      () => {
        action.current = null;
        setOpened(false);
        refocus.current = true;
      },
      (error: unknown) => {
        if (error instanceof ApiError && error.status > 0) action.current = null;
        if (endedElsewhere(error)) setMetElsewhere(true);
        else if (isStaleAnswer(error)) {
          action.current = null;
          setOpened(false);
          refocus.current = true;
        }
      },
    );
  };
  // A reset whose answer was lost: the workspace, read again, says whether it was reset (the page then starts the new
  // generation and this confirmation leaves) or not (it says so, and the reset is offered again).
  const lost = isLost(reset.error);
  const refusal = lost || elsewhere || endedElsewhere(reset.error) ? null : refusalOf(reset.error);

  return (
    <>
      <Button
        ref={button}
        variant="default"
        size="compact-xs"
        leftSection={resetting ? <Loader size={12} aria-hidden /> : <IconRefresh size={14} aria-hidden />}
        onClick={() => setOpened(true)}
        disabled={resetting}
        aria-haspopup="dialog"
        className="header-reset-button"
        data-testid="header-reset"
      >
        {label}
      </Button>
      <Modal
        key={leave.key}
        opened={opened || elsewhere}
        onClose={close}
        title={RESET_CONFIRM_TITLE}
        withCloseButton={false}
        closeOnEscape={!resetting}
        closeOnClickOutside={!resetting}
        centered
        returnFocus={false}
        data-testid="header-reset-dialog"
      >
        {elsewhere ? (
          <Alert role="status" color="blue" data-testid="header-reset-elsewhere">
            {RESET_ELSEWHERE}
          </Alert>
        ) : (
          <>
            <Text size="sm" data-testid="header-reset-body">
              {RESET_CONFIRM_BODY}
            </Text>
            <Text size="sm" mt="xs" data-testid="header-reset-product">
              {RESET_CONFIRM_PRODUCT}
            </Text>
          </>
        )}
        {lost ? (
          <Box mt="md">
            <LostLine pressed={reset.context} words={W.LOST_RESET} testId="header-reset-lost" />
          </Box>
        ) : null}
        {refusal ? (
          <Alert
            mt="md"
            role="alert"
            color="red"
            icon={<IconAlertTriangle size={18} aria-hidden />}
            data-testid="header-reset-error"
          >
            {refusal}
          </Alert>
        ) : null}
        <Group justify="flex-end" mt="lg" gap="sm">
          <Button variant="default" onClick={close} disabled={resetting} data-testid="header-reset-keep">
            {KEEP_WORKING}
          </Button>
          {elsewhere ? null : (
            <Button
              color="red"
              onClick={confirm}
              disabled={resetting}
              leftSection={resetting ? <Loader size={12} color="white" aria-hidden /> : undefined}
              data-testid="header-reset-confirm"
            >
              {label}
            </Button>
          )}
        </Group>
      </Modal>
    </>
  );
}
