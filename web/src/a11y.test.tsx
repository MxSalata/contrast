import { readFileSync } from 'node:fs';
import { resolve } from 'node:path';
import { Text } from '@mantine/core';
import { render, screen, waitFor, within } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { afterEach, describe, expect, it, vi } from 'vitest';
import { listTasks } from '@/api/client';
import { ApiDocsPage } from '@/api-docs/ApiDocsPage';
import { apiDescription } from '@/api-docs/test-description';
import * as ApiWords from '@/api-docs/words';
import { TaskNamed } from '@/panels/TaskNamed';
import { axeViolations } from '@/test/a11y';
import { renderPage } from '@/test/app';
import { renderUi } from '@/test/render';

afterEach(() => {
  vi.unstubAllGlobals();
  window.location.hash = '';
});

describe('accessibility of the page on the mock', () => {
  it('has no axe violation on the first screen', async () => {
    renderPage();
    await screen.findByTestId('board-summary');
    await screen.findByTestId('shortage-line-se-1-PART001-1');
    expect(await axeViolations()).toEqual([]);
  });

  it('has no axe violation on the shortage view', async () => {
    renderPage('#/shortages/se-1-PART001-1');
    await screen.findByTestId('proposal-source');
    expect(await axeViolations()).toEqual([]);
  });

  it('has no axe violation on the workflow tasks, with the answered ones unfolded', async () => {
    const user = userEvent.setup();
    renderPage('#/tasks', { startState: 'decided', startReleased: true, handoffMs: 0 });
    await screen.findByTestId('task-row-101');
    await user.click(screen.getByTestId('tasks-answered-fold'));
    await screen.findByTestId('task-row-82');
    expect(await axeViolations()).toEqual([]);
  });

  it('has no axe violation on one workflow task', async () => {
    renderPage('#/tasks/82');
    await screen.findByTestId('task-facts');
    expect(await axeViolations()).toEqual([]);
  });

  it("has no axe violation on a decision task's form, open with its choices and once answered", async () => {
    const user = userEvent.setup();
    const { unmount } = renderPage('#/tasks/82');
    await screen.findByRole('radiogroup', { name: 'Choose one card, then Decide: it answers task 82' });
    await user.click(screen.getByTestId('task-fold-button'));
    expect(await axeViolations()).toEqual([]);
    unmount();
    renderPage('#/tasks/82', { startState: 'decided' });
    await screen.findByTestId('task-done');
    expect(await axeViolations()).toEqual([]);
  });

  it("has no axe violation on a damp spell's decision task", async () => {
    renderPage('#/tasks/83');
    await screen.findByRole('radiogroup', { name: 'Choose one card, then Decide: it answers task 83' });
    expect(await axeViolations()).toEqual([]);
  });

  it("has no axe violation on a packing task's form, open with its actions and once answered", async () => {
    const { unmount, api } = renderPage('#/tasks/101', { startReleased: true, handoffMs: 0 });
    await screen.findByRole('group', { name: "The task's own actions: each button answers task 101" });
    expect(await axeViolations()).toEqual([]);
    api.setPacking('rel-1-1', 'started', '101');
    await screen.findByTestId('task-done', {}, { timeout: 10_000 });
    expect(await axeViolations()).toEqual([]);
    unmount();
  });

  it('has no axe violation on an inspection task, nor on a task of the demo shared view', async () => {
    const user = userEvent.setup();
    const { unmount } = renderPage('#/tasks/83');
    await user.click(await screen.findByRole('radio', { name: 'A · Inspect' }));
    expect(await axeViolations()).toEqual([]);
    await user.click(screen.getByRole('button', { name: 'Decide: inspect' }));
    await screen.findByTestId('task-done');
    // The inspection task opens once the choice to inspect is recorded, which can come after its task reads answered.
    await waitFor(async () => expect((await listTasks()).items.map((t) => t.taskId)).toContain('90'));
    window.location.hash = '#/tasks/90';
    await screen.findByTestId('task-mark-inspected');
    expect(await axeViolations()).toEqual([]);
    unmount();
    renderPage('#/tasks/82', { workspace: 'shared' });
    await screen.findByTestId('task-read-only');
    expect(await axeViolations()).toEqual([]);
  });

  it('has no axe violation with a release preview open', async () => {
    const user = userEvent.setup();
    renderPage();
    await user.click(await screen.findByRole('button', { name: "Review today's release (94 orders)" }));
    await screen.findByTestId('release-preview');
    expect(await axeViolations()).toEqual([]);
  });

  it('has no axe violation with the line under the header while Contrast cannot be reached', async () => {
    const user = userEvent.setup();
    renderPage();
    await screen.findByTestId('board-summary');
    const inner = globalThis.fetch;
    vi.stubGlobal('fetch', (input: RequestInfo | URL, init?: RequestInit) =>
      (init?.method ?? 'GET') === 'GET'
        ? Promise.reject(new TypeError('Failed to fetch'))
        : inner(input, init),
    );
    await user.click(screen.getByRole('tab', { name: /^Next 7 days\b/ }));
    await waitFor(
      () =>
        expect(screen.getByTestId('reach-line')).toHaveTextContent(
          'This page cannot reach Contrast just now. It shows what it last read and keeps trying.',
        ),
      { timeout: 10_000 },
    );
    expect(await axeViolations()).toEqual([]);
  }, 30_000);
});

// The page's style sheet, read as a file: the tests' build hands a style sheet's import nothing.
const appCss = () => readFileSync(resolve(process.cwd(), 'src/app.css'), 'utf8');

describe('the focus ring and the links in sentences', () => {
  it("draws one focus ring over the panels' own, in the theme's colour and width", () => {
    const css = appCss();
    const rule =
      /\n:focus-visible,\nlabel:has\(> input:is\(\[type='radio'\], \[type='checkbox'\]\):focus-visible\) \{([^}]*)\}/.exec(
        css,
      );
    expect(rule, 'the one ring rule').not.toBeNull();
    expect(rule![1]).toMatch(/outline-color: var\(--kit-focus-ring\) !important;/);
    expect(rule![1]).toMatch(/outline-width: var\(--kit-focus-ring-width\) !important;/);
    // A control with no ring of its own gets a solid one, not the browser's own.
    expect(css).toMatch(/:where\(:focus-visible\) \{\s*outline-style: solid;/);
    // And no rule of this sheet draws a ring in another colour.
    expect(css).not.toMatch(/outline: 2px solid var\(--mantine-primary-color-filled\)/);
  });

  it('underlines a link inside a sentence, so it is told from the words around it by more than colour', () => {
    expect(appCss()).toMatch(/\.mantine-Anchor-root\[data-inherit\] \{\s*text-decoration: underline;/);
    // A sentence that names a task links it as such a link, which the rule finds by the attribute it carries.
    renderUi(
      <Text>
        <TaskNamed sentence="Packing task 11 is open." tasks={[{ words: 'Packing task 11', taskId: '11' }]} />
      </Text>,
    );
    expect(screen.getByRole('link', { name: 'Packing task 11' })).toHaveAttribute('data-inherit');
  });
});

describe('the API page by keys', () => {
  it('reaches the list of calls by Tab before the call it opens, as the list is seen first', async () => {
    window.history.replaceState(null, '', '/contrast/api/v1/docs/');
    const fetchImpl = vi.fn(async (input: RequestInfo | URL) => {
      const url = new URL(String(input));
      if (url.pathname === '/contrast/api/v1/openapi.json')
        return new Response(JSON.stringify(apiDescription()), {
          status: 200,
          headers: { 'Content-Type': 'application/json' },
        });
      return new Response(
        JSON.stringify({ code: 'visitor_required', message: 'Open the demo page first.' }),
        {
          status: 401,
          headers: { 'Content-Type': 'application/json' },
        },
      );
    });
    try {
      render(<ApiDocsPage descriptionUrl="../openapi.json" fetchImpl={fetchImpl} />);
      const calls = await screen.findByRole('navigation', { name: ApiWords.CALLS }, { timeout: 5000 });
      const main = screen.getByRole('main');
      // In the document, so in the order Tab takes, the list comes before the call.
      expect(calls.compareDocumentPosition(main) & Node.DOCUMENT_POSITION_FOLLOWING).toBeTruthy();
      // Tab from the top of the page: the first control past the header is the list's first call.
      const user = userEvent.setup();
      const firstCall = within(calls).getAllByRole('link')[0];
      let reached: Element | null = null;
      for (let i = 0; i < 40 && !reached; i += 1) {
        await user.tab();
        const now = document.activeElement;
        if (now && (calls.contains(now) || main.contains(now))) reached = now;
      }
      expect(reached).toBe(firstCall);
    } finally {
      window.history.replaceState(null, '', '/');
    }
  });
});
