// The home page's frame, drawn from the first paint until the workspace answers: the same grid, cells and cards the
// home page draws, so its cards stand where they will stand, and one place in the first card that says what is
// happening. While nothing has failed that place says the workspace is being opened (empty for a moment first, so a
// fast start shows only the board's own reading line); when the application is starting, or nothing answers, the
// page's starting form or its alert stands there instead, with its "Try again". Every other card is a still grey
// placeholder, hidden from a screen reader and out of the keyboard's way: it holds no fact yet.
import { Loader, Paper, Skeleton, Stack, Text, Title } from '@mantine/core';
import { useEffect, useState, type ReactNode } from 'react';
import { matchPath } from 'react-router';
import * as W from '@/api/words';
import { PACKING_ROUTE, TASK_ROUTE, TASKS_PATH } from '@/routes';
import * as F from './frameWords';
import './frame.css';

/** The addresses that draw a page of their own rather than the home page: they keep their own loading line. */
const OWN_PAGES = ['/shortages/:episodeId', PACKING_ROUTE, TASKS_PATH, TASK_ROUTE];

/** Whether the address draws the home page (the board, an order on it, and the views that open over it). */
export function isBoardAddress(pathname: string): boolean {
  return !OWN_PAGES.some((pattern) => matchPath(pattern, pathname));
}

/**
 * The line while the workspace is being opened: nothing for a moment, then that it is being opened, then, after a
 * longer wait, that the board appears by itself. One polite status, so each change is heard once. The second
 * sentence stands in the room the shortage's lines will take, so the cards under it do not move when it comes.
 */
function OpeningLine() {
  const [stage, setStage] = useState<'none' | 'short' | 'long'>('none');
  useEffect(() => {
    const short = setTimeout(() => setStage('short'), F.OPENING_AFTER_MS);
    const long = setTimeout(() => setStage('long'), F.OPENING_LONG_AFTER_MS);
    return () => {
      clearTimeout(short);
      clearTimeout(long);
    };
  }, []);
  return (
    <div role="status" aria-live="polite" data-testid="page-frame-opening" data-stage={stage}>
      <div className="app-headline">
        <Text className="board-due-now board-reading page-frame-line">
          {stage === 'none' ? (
            // The line's room is kept while it is empty, so nothing under it moves when the words come.
            <span aria-hidden="true">{' '}</span>
          ) : (
            <>
              <Loader size="xs" aria-hidden className="board-reading-mark" />
              {F.OPENING}
            </>
          )}
        </Text>
      </div>
      <div className="app-shortage-wait">
        {stage === 'long' ? (
          <Text size="sm">
            <span className="app-sr"> </span>
            {F.OPENING_MORE}
          </Text>
        ) : null}
      </div>
    </div>
  );
}

/** A card of the frame that holds no fact yet: drawn, but neither read out nor reached by the keyboard. */
function Placeholder({ area, children, testId }: { area: string; children?: ReactNode; testId: string }) {
  return (
    <div className={area} aria-hidden="true" inert data-testid={testId}>
      {children}
    </div>
  );
}

/** The frame's still grey rows, in the Orders card. */
function Rows() {
  return (
    <Stack gap={14} pt={6}>
      {Array.from({ length: F.FRAME_ROWS }, (_, i) => (
        <Skeleton key={i} height={12} radius="sm" animate={false} />
      ))}
    </Stack>
  );
}

/**
 * The frame. `state` is what the first card says when something is to be said (the starting form, or the alert that
 * nothing answers); without it the card says the workspace is being opened.
 */
export function PageFrame({ state }: { state?: ReactNode }) {
  return (
    <div className="app-home" data-testid="page-frame">
      <div className="app-shortages">
        <Paper withBorder radius="md" className="app-region">
          <div data-testid="page-frame-state">{state ?? <OpeningLine />}</div>
        </Paper>
      </div>
      <Placeholder area="app-release" testId="page-frame-release">
        <Paper withBorder radius="md" className="app-region">
          <div className="app-region-head">
            <Title order={2} className="app-h2">
              {W.RELEASE}
            </Title>
          </div>
          <div className="release-region">
            {/* The room of the release's button and of the line under it. */}
            <Skeleton height={36} width="12.5rem" maw="100%" radius="sm" animate={false} />
            {/* The release review's place, empty until it opens: it takes the region's gap, as on the home page. */}
            <div />
            <div className="release-lines">
              <Text size="xs" className="board-wait">
                {' '}
              </Text>
            </div>
          </div>
        </Paper>
      </Placeholder>
      <Placeholder area="app-tasks-cell" testId="page-frame-tasks">
        <Paper withBorder radius="md" className="app-region app-tasks">
          <p className="app-tasks-title">{W.CONTEST_TASKS}</p>
        </Paper>
      </Placeholder>
      <Placeholder area="app-orders" testId="page-frame-orders">
        <Paper withBorder radius="md" className="app-region">
          <div className="board-head">
            <Title order={2} className="app-h2">
              {W.ORDERS}
            </Title>
          </div>
          <Rows />
        </Paper>
      </Placeholder>
      {/* The help card's place: empty until the page knows which order it is about. */}
      <Placeholder area="app-evidence" testId="page-frame-evidence" />
    </div>
  );
}
