// "Send again" beside "Packing task not sent": sends a packing task the product did not accept once more. One press
// sends once: the button is off from the press until the answer, and each press carries its own key. A refusal is
// shown in the product's own words beside the button; after any answer the release is read again, so a task sent
// again reads pending and the button goes with the sentence.
import { Button, Group, Text } from '@mantine/core';
import { useRef } from 'react';
import { ApiError, isStaleAnswer, newAction } from '@/api/client';
import { useReleasesHeld, useResetting, useSendPacking } from '@/api/hooks';
import { isLost } from '@/api/ownChange';
import * as W from '@/api/words';
import { LostLine } from '@/panels/LostLine';

export function SendAgain({ releaseId }: { releaseId: string }) {
  const send = useSendPacking(releaseId);
  const resetting = useResetting();
  // From the press until the release is read again, the task's state is the one before: the button stays off.
  const holder = useReleasesHeld();
  const held = !!holder && (holder.only === null || holder.only === releaseId);
  // Set at the press itself, so a second click before the button is drawn off sends nothing.
  const inFlight = useRef(false);
  const press = () => {
    if (inFlight.current) return;
    inFlight.current = true;
    send.mutate(newAction(), {
      onSettled: () => {
        inFlight.current = false;
      },
    });
  };
  const error = send.error && !isStaleAnswer(send.error) && !isLost(send.error) ? send.error : null;
  return (
    <Group component="span" gap={8} wrap="wrap" className="packing-send-again">
      <Button
        size="xs"
        variant="default"
        onClick={press}
        loading={send.isPending}
        disabled={send.isPending || held || resetting}
        data-testid={`send-again-${releaseId}`}
      >
        {W.SEND_AGAIN}
      </Button>
      {isLost(send.error) ? (
        <LostLine pressed={send.context} words={W.LOST_SEND} testId={`send-again-lost-${releaseId}`} />
      ) : null}
      {error ? (
        <Text span size="xs" role="alert" c="red" data-testid={`send-again-error-${releaseId}`}>
          {error instanceof ApiError ? error.message : W.NO_ANSWER}
        </Text>
      ) : null}
    </Group>
  );
}
