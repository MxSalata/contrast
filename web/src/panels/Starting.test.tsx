// The starting form by itself: what it says while the application starts, and what it says once the installation's
// readiness answer names a stage that failed, with and without that stage's own line.
import { QueryClient, QueryClientProvider } from '@tanstack/react-query';
import { screen, waitFor } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { afterEach, describe, expect, it, vi } from 'vitest';
import * as W from '@/api/words';
import { renderUi } from '@/test/render';
import { Starting, STOPPED_WHERE, stageLine, stoppedAt } from './Starting';

afterEach(() => {
  vi.unstubAllGlobals();
});

const STAGES = ['instance', 'ipm', 'code', 'data', 'workspace', 'product_loop'] as const;
type State = 'pending' | 'running' | 'done' | 'failed';

/** A readiness answer whose stages are done up to `at`, which has `state`; `detail` is check data's. */
function answer(at: (typeof STAGES)[number], state: State, detail: string) {
  const reached = STAGES.indexOf(at);
  return {
    state: 'not_ready',
    version: '0.2.0',
    checkedAt: '2026-12-11T12:00:00.000Z',
    stages: STAGES.map((stage, i) => ({
      stage,
      state: i < reached ? 'done' : i === reached ? state : 'pending',
    })),
    checks: [
      { id: 'data', state: 'fail', detail, figures: {} },
      { id: 'plan', state: 'fail', detail: 'stage workspace not done', figures: {} },
    ],
  };
}

/** Answers GET /health/ready with what `next` gives at each call: a body with its status, or null for no answer. */
function readiness(next: () => { status: number; body: unknown } | null) {
  const asked: string[] = [];
  vi.stubGlobal('fetch', (input: RequestInfo | URL) => {
    const url = String(input instanceof Request ? input.url : input);
    asked.push(url);
    const now = url.endsWith('/health/ready') ? next() : null;
    if (!now) return Promise.reject(new TypeError('Failed to fetch'));
    return Promise.resolve(new Response(JSON.stringify(now.body), { status: now.status }));
  });
  return asked;
}

function show(onRetry = () => {}) {
  const client = new QueryClient();
  return renderUi(
    <QueryClientProvider client={client}>
      <Starting onRetry={onRetry} testId="page-starting" />
    </QueryClientProvider>,
  );
}

/** The form once it says the install stopped at `stage`: it is drawn anew, so it is looked for again each time. */
async function stopped(stage: string) {
  await waitFor(() => expect(screen.getByTestId('page-starting')).toHaveAttribute('data-stopped-at', stage));
  return screen.getByTestId('page-starting');
}

const LACKS =
  "/home/irisowner/contrast/data/dataset/ lacks the contest's data files and -Dload=0 downloads none: install again with -Dload=1, which downloads and loads them";

const UNWRITABLE =
  '/tmp/contrast/data/dataset/ cannot be written by irisowner: give the copy to that user, or unpack it in a folder that user owns, then run the install again';

describe('the starting form', () => {
  it('says the page is starting, with its spinner, while every stage is still to run or running', async () => {
    const asked = readiness(() => ({ status: 503, body: answer('data', 'running', 'stage data not done') }));
    show();
    const form = screen.getByTestId('page-starting');
    await waitFor(() => expect(asked.length).toBeGreaterThan(0));
    expect(form).toHaveTextContent(W.STARTING);
    expect(form).not.toHaveAttribute('data-stopped-at');
    expect(form.querySelector('.mantine-Loader-root')).not.toBeNull();
  });

  it('says the page is starting while the installation answers nothing at all', async () => {
    const asked = readiness(() => null);
    show();
    await waitFor(() => expect(asked.length).toBeGreaterThan(0));
    expect(screen.getByTestId('page-starting')).toHaveTextContent(W.STARTING);
  });

  it("names the failed stage and gives that stage's own line in place of the promise that the board will appear", async () => {
    readiness(() => ({ status: 503, body: answer('data', 'failed', `stage data not done: ${LACKS}`) }));
    show();
    const form = await stopped('data');
    expect(form).toHaveAttribute('role', 'status');
    expect(form).toHaveTextContent(
      'Contrast stopped at stage data. Do what the next line says: this page then shows the board by itself.',
    );
    expect(form).toHaveTextContent(`${LACKS}.`);
    expect(form).not.toHaveTextContent(W.STARTING);
    expect(form).not.toHaveTextContent('by itself once it is ready');
    // Nothing is on its way, so nothing turns.
    expect(form.querySelector('.mantine-Loader-root')).toBeNull();
  });

  it("gives whole the line of a copy the instance's user cannot write to: the folder, the user and what to do", async () => {
    readiness(() => ({ status: 503, body: answer('data', 'failed', `stage data not done: ${UNWRITABLE}`) }));
    show();
    const form = await stopped('data');
    expect(form).toHaveTextContent(`${UNWRITABLE}.`);
    expect(form).not.toHaveTextContent('...');
    expect(form).not.toHaveTextContent('-Dload');
  });

  it('says where the line is read when the readiness answer carries none for the failed stage', async () => {
    readiness(() => ({ status: 503, body: answer('workspace', 'failed', 'Snapshot loaded and counted.') }));
    show();
    const form = await stopped('workspace');
    expect(form).toHaveTextContent(stoppedAt('workspace'));
    expect(form).toHaveTextContent(STOPPED_WHERE);
  });

  it('keeps Try again when a stage has failed, and goes back to starting once no stage is failed', async () => {
    const user = userEvent.setup();
    let failed = true;
    readiness(() => ({
      status: 503,
      body: failed
        ? answer('data', 'failed', `stage data not done: ${LACKS}`)
        : answer('data', 'running', 'stage data not done'),
    }));
    const pressed = vi.fn();
    show(pressed);
    await stopped('data');
    await user.click(screen.getByRole('button', { name: W.TRY_AGAIN }));
    expect(pressed).toHaveBeenCalledTimes(1);
    // The install is run again: the stage waits and runs, and the form asks again by itself.
    failed = false;
    await waitFor(() => expect(screen.getByTestId('page-starting')).toHaveTextContent(W.STARTING), {
      timeout: 12_000,
    });
    expect(screen.getByTestId('page-starting')).not.toHaveAttribute('data-stopped-at');
  }, 20_000);
});

describe("a failed stage's line", () => {
  const ready = (detail: string) => answer('data', 'failed', detail) as Parameters<typeof stageLine>[0];

  it('is what follows the words "stage data not done: ", as a sentence', () => {
    expect(
      stageLine(
        ready("stage data not done: the product's tables already hold data: install with -Dload=0 to use it"),
        'data',
      ),
    ).toBe("The product's tables already hold data: install with -Dload=0 to use it.");
    expect(stageLine(ready(`stage data not done: ${LACKS}`), 'data')).toBe(`${LACKS}.`);
    expect(stageLine(ready('stage data not done: it ended.'), 'data')).toBe('It ended.');
  });

  it('is nothing when the check only says the stage is not done, or speaks of another stage', () => {
    expect(stageLine(ready('stage data not done'), 'data')).toBeNull();
    expect(stageLine(ready('stage data not done: '), 'data')).toBeNull();
    expect(stageLine(ready('stage data not done: a line'), 'product_loop')).toBeNull();
  });
});
