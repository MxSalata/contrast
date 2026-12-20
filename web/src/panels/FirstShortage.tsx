// The address that opens on the comparison: #/shortages. It draws the home page's frame, the same cards a first visit
// shows while the workspace is opened, with one line in the first card that says the shortage is being opened, until
// the shortage list is in; then it replaces itself with the first shortage's own address, so the visitor lands on the
// shortage view and Back leaves the page rather than coming back here. A workspace with no shortage lands on the
// board, and so does a list that cannot be read (the board then says so itself, with its "Try again").
import { Loader, Text } from '@mantine/core';
import { useEffect } from 'react';
import { useNavigate } from 'react-router';
import { useShortages } from '@/api/hooks';
import { PageFrame } from './PageFrame';

/** The address itself, as the shell's route table and a link name it. */
export const SHORTAGES_PATH = '/shortages';

/** The first card's line while the list is read: the workspace is open by then, so it names what comes next. */
export const OPENING_SHORTAGE = 'Opening the shortage.';

/** Where the address leads once the list has answered: the first shortage's view, or the board when none is listed. */
export function firstShortageAddress(items: readonly { episodeId: string }[] | undefined): string {
  const first = items?.[0]?.episodeId;
  return first ? `/shortages/${encodeURIComponent(first)}` : '/';
}

/** The line in the frame's first card, drawn at once: the frame's own opening line has already been shown. */
function OpeningShortageLine() {
  return (
    <div role="status" aria-live="polite" data-testid="first-shortage-opening">
      <div className="app-headline">
        <Text className="board-due-now board-reading page-frame-line">
          <Loader size="xs" aria-hidden className="board-reading-mark" />
          {OPENING_SHORTAGE}
        </Text>
      </div>
      <div className="app-shortage-wait" />
    </div>
  );
}

export function FirstShortage() {
  const list = useShortages();
  const navigate = useNavigate();
  const items = list.data?.items;
  const failed = list.isError;
  useEffect(() => {
    if (items) navigate(firstShortageAddress(items), { replace: true });
    else if (failed) navigate('/', { replace: true });
  }, [items, failed, navigate]);
  return <PageFrame state={<OpeningShortageLine />} />;
}
