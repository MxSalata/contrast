// The one quiet line the page shows once a fresh demo workspace has taken the place of one that was gone: at the foot
// of the window, over the page rather than in it, so nothing on the board moves for it, and taken away by its cross.
import { CloseButton, Group, Paper, Text } from '@mantine/core';
import { useQueryClient } from '@tanstack/react-query';
import { useCallback, useSyncExternalStore } from 'react';
import { dismissFresh, freshWorkspace, subscribeFresh } from '@/api/visit';
import { FRESH_DISMISS, FRESH_LINE } from './startRefusedWords';

/**
 * Fixed at the foot of the window, clear of a phone's home bar; only the line itself takes a press. Over the page and its
 * header, under every window, drawer and tour card, so it never hides what one of those asks of the visitor.
 */
const PLACE = {
  position: 'fixed',
  left: 16,
  right: 16,
  bottom: 'max(16px, env(safe-area-inset-bottom))',
  zIndex: 110,
  display: 'flex',
  justifyContent: 'center',
  pointerEvents: 'none',
} as const;

export function FreshWorkspaceLine() {
  const client = useQueryClient();
  const subscribe = useCallback((changed: () => void) => subscribeFresh(client, changed), [client]);
  const read = useCallback(() => freshWorkspace(client), [client]);
  const shown = useSyncExternalStore(subscribe, read, read);
  return (
    <div role="status" style={PLACE} data-testid="fresh-workspace-status">
      {shown ? (
        <Paper
          withBorder
          shadow="sm"
          radius="md"
          px="md"
          py="xs"
          maw={560}
          style={{ pointerEvents: 'auto' }}
          data-testid="fresh-workspace"
        >
          <Group gap="sm" wrap="nowrap" align="flex-start">
            <Text size="sm" style={{ flex: 1 }}>
              {FRESH_LINE}
            </Text>
            <CloseButton size="sm" aria-label={FRESH_DISMISS} onClick={() => dismissFresh(client)} />
          </Group>
        </Paper>
      ) : null}
    </div>
  );
}
