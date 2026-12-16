// "Mark packing started" asks once before it acts, since a start cannot be cancelled without a recorded correction:
// the first press shows the question with its two answers in the button's place, and only "Yes" sends the start.
import { Button, Group, Text } from '@mantine/core';
import { useEffect, useId, useRef, useState, type ReactNode } from 'react';
import * as P from './words';
import './packing.css';

export function StartAsk({
  onStart,
  disabled = false,
  button,
  testId,
}: {
  onStart: () => void;
  disabled?: boolean;
  /** The first button, as its place draws it: given the press that asks, and whether it is off. */
  button: (ask: () => void, off: boolean) => ReactNode;
  testId: string;
}) {
  const [asking, setAsking] = useState(false);
  const askId = useId();
  const yes = useRef<HTMLButtonElement>(null);
  const first = useRef<HTMLDivElement>(null);
  const opened = useRef(false);
  useEffect(() => {
    if (asking) {
      opened.current = true;
      yes.current?.focus();
    } else if (opened.current) first.current?.querySelector<HTMLElement>('button')?.focus();
  }, [asking]);
  if (!asking)
    return (
      <div ref={first} className="pk-start-first">
        {button(() => setAsking(true), disabled)}
      </div>
    );
  return (
    <div role="group" aria-labelledby={askId} className="pk-start-ask" data-testid={`${testId}-ask`}>
      <Text size="sm" fw={600} id={askId}>
        {P.START_ASK}
      </Text>
      <Group gap="xs" mt={6} wrap="wrap">
        <Button
          ref={yes}
          size="sm"
          data-task-press
          onClick={() => {
            setAsking(false);
            onStart();
          }}
          disabled={disabled}
          data-testid={`${testId}-yes`}
        >
          {P.START_YES}
        </Button>
        <Button
          size="sm"
          variant="default"
          onClick={() => setAsking(false)}
          data-testid={`${testId}-not-yet`}
        >
          {P.START_NOT_YET}
        </Button>
      </Group>
    </div>
  );
}
