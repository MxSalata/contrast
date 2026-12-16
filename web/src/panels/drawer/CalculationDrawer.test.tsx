import { MantineProvider } from '@mantine/core';
import { QueryClientProvider } from '@tanstack/react-query';
import { render, screen, waitFor, within } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { useState } from 'react';
import { afterEach, describe, expect, it, vi } from 'vitest';
import { clockTime, zoneName } from '@/api/format';
import { createQueryClient, useReady } from '@/api/hooks';
import type { AuditEvent, BoardResponse, BuildMark, WorkspaceInfo } from '@/api/types';
import * as W from '@/api/words';
import type { MockOptions } from '@/devmock/api';
import { mockApi } from '@/devmock/testing';
import { theme } from '@/kit/theme';
import { planText } from '@/panels/board/BoardSummary';
import { rulesInForce } from '@/panels/header';
import { axeViolations } from '@/test/a11y';
import { CalculationDrawer } from './CalculationDrawer';
import { switchSentences } from './switches';
import * as D from './words';

afterEach(() => {
  vi.unstubAllGlobals();
  window.localStorage.clear();
});

/** Marks when the page holds the readiness answer: drawn in the same pass as the drawer's sections that read it. */
function ReadyProbe() {
  const ready = useReady();
  return <output data-testid="ready-probe" data-read={ready.data ? 'yes' : 'no'} />;
}

/** The header's part in small: the button that opens the drawer, and the drawer. */
function Host() {
  const [opened, setOpened] = useState(false);
  return (
    <>
      <ReadyProbe />
      <button type="button" onClick={() => setOpened(true)}>
        {W.HOW_CALCULATED}
      </button>
      <CalculationDrawer opened={opened} onClose={() => setOpened(false)} />
    </>
  );
}

/**
 * Renders the host on the mock. `switches`, when given, is added to the workspace answer as its list of changed
 * switches, as the workspace route carries it once it lists them.
 */
function renderHost(
  options: MockOptions = {},
  switches?: { name: string; value: string }[],
  rules?: Partial<WorkspaceInfo['rules']>,
) {
  const mock = mockApi(options);
  // The document as index.html makes it: its language and title.
  document.documentElement.lang = 'en-GB';
  document.title = 'Contrast';
  if (switches || rules) {
    const handle = mock.api.handle.bind(mock.api);
    vi.stubGlobal('fetch', async (input: RequestInfo | URL, init?: RequestInit) => {
      const request = new Request(new URL(String(input), 'http://localhost'), init);
      mock.calls.push(request.clone());
      const answer = await handle(request);
      if (!new URL(request.url).pathname.endsWith('/workspace') || request.method !== 'GET') return answer;
      const read = (await answer.json()) as WorkspaceInfo;
      const body = {
        ...read,
        ...(switches ? { switches } : {}),
        ...(rules ? { rules: { ...read.rules, ...rules } } : {}),
      };
      return new Response(JSON.stringify(body), { status: answer.status, headers: answer.headers });
    });
  }
  const client = createQueryClient();
  render(
    <MantineProvider theme={theme}>
      <QueryClientProvider client={client}>
        <Host />
      </QueryClientProvider>
    </MantineProvider>,
  );
  return { ...mock, client };
}

async function get<T>(api: ReturnType<typeof mockApi>['api'], path: string): Promise<T> {
  return (await api.handle(new Request(`http://localhost/contrast/api/v1${path}`))).json();
}

/** Waits until the readiness route has answered and the page has drawn from its answer. */
async function readyRead() {
  await waitFor(() => expect(screen.getByTestId('ready-probe')).toHaveAttribute('data-read', 'yes'));
}

async function openDrawer(user: ReturnType<typeof userEvent.setup>) {
  await user.click(screen.getByRole('button', { name: W.HOW_CALCULATED }));
  return screen.findByRole('dialog', { name: W.HOW_CALCULATED });
}

describe('How this was calculated, at the defaults', () => {
  it('lists the rules, the plan, the settings note and the data loaded, and no switch line', async () => {
    const user = userEvent.setup();
    const { api } = renderHost();
    const dialog = await openDrawer(user);

    const info = await get<WorkspaceInfo>(api, '/workspace');
    const rules = await within(dialog).findByRole('list', { name: W.RULES_IN_FORCE });
    expect(
      within(rules)
        .getAllByRole('listitem')
        .map((li) => li.textContent),
    ).toEqual(rulesInForce(info).map((r) => r.text));
    // The engine's version is read here, not in the header.
    expect(within(rules).getByText(`Engine ${info.rules.engineVersion}`)).toBeInTheDocument();

    const board = await get<BoardResponse>(api, '/board?tab=due_now&limit=50');
    const plan = await within(dialog).findByTestId('drawer-plan-line');
    expect(plan).toHaveTextContent(planText(board, info.rules.timeZone) ?? 'no plan line');
    // The mock makes its plan at the test's own time, so the zone's name is the one it has now.
    const zone = zoneName(new Date().toISOString(), info.rules.timeZone);
    expect(plan.textContent).toMatch(new RegExp(`^Plan pl-1-1, calculated \\d\\d:\\d\\d ${zone}$`));

    // How the options are ranked here, in plain words: by the rules, since no language model is set.
    expect(within(dialog).getByTestId('drawer-ranking')).toHaveTextContent(
      'Options ranked by the rules (no language model is set).',
    );
    expect(dialog).not.toHaveTextContent(/no AI key set/);
    expect(within(dialog).getByTestId('drawer-settings-note')).toHaveTextContent(
      "Rules come from the installation's settings.",
    );
    // Said once: the plan's day and the times of a person's own actions are two clocks.
    expect(within(dialog).getByTestId('drawer-times-note')).toHaveTextContent(
      "The plan is for the snapshot's day. The times of your own actions, such as a decision, a release or a receipt, are the real time in the warehouse's time zone.",
    );
    expect(within(dialog).getAllByText(/real time in the warehouse's time zone/)).toHaveLength(1);
    // Quantities count units as the data lists them, and the short ingredient's units are packs of the count in its name.
    await waitFor(() =>
      expect(within(dialog).getByTestId('drawer-quantities').textContent).toBe(
        'Quantities count units as the supplied data lists them: candy canes are listed as packs of 12.',
      ),
    );
    expect(D.quantitiesLine([])).toBe('Quantities count units as the supplied data lists them.');
    // What "If received alone" means, in one plain paragraph.
    expect(within(dialog).getByTestId('drawer-received-alone').textContent).toBe(
      '"If received alone" is what one undelivered shipment would change on its own: the allocation is run again ' +
        "with that shipment's lines added and nothing else changed. Nothing is received by looking.",
    );
    const loaded = within(dialog).getByTestId('drawer-import');
    await waitFor(() =>
      expect(loaded).toHaveTextContent(
        '17 files of snapshot crunchco-2026-12-11 loaded; every checksum matches.',
      ),
    );
    expect(loaded).toHaveTextContent('Import checks: 2 passed, 0 failed.');
    await waitFor(() => expect(within(dialog).getByTestId('drawer-audit')).toHaveTextContent(D.NO_RECENT));

    // The readiness answer is in, with no switch away from its default: the section is not drawn.
    await readyRead();
    expect(within(dialog).queryByTestId('drawer-switches')).toBeNull();
    expect(within(dialog).queryByRole('heading', { name: D.CHANGED })).toBeNull();
    expect(dialog.textContent).not.toMatch(/CONTRAST_/);
    // Each try runs axe over the whole page, which takes seconds on a busy machine.
    await waitFor(async () => expect(await axeViolations()).toEqual([]), { timeout: 20_000 });
  }, 60_000);

  it('calculates the plan again on request, with no request key, and says the plan stands', async () => {
    const user = userEvent.setup();
    const { calls } = renderHost();
    const dialog = await openDrawer(user);
    await user.click(await within(dialog).findByRole('button', { name: D.REFRESH }));
    await waitFor(() => expect(within(dialog).getByRole('status')).toHaveTextContent(D.REFRESH_SAME));
    const sent = calls.find((c) => c.method === 'POST' && c.url.endsWith('/plan/refresh'));
    expect(sent).toBeDefined();
    expect(sent?.headers.get('Idempotency-Key')).toBeNull();
  }, 60_000);
});

describe('a switch away from its default', () => {
  it("says what the packing switch changes in the README's words, from the readiness answer, without its name", async () => {
    const user = userEvent.setup();
    renderHost({ changedSwitches: ['CONTRAST_PACKING_ROUTE'] });
    const dialog = await openDrawer(user);
    const section = await within(dialog).findByTestId('drawer-switches');
    expect(within(section).getByRole('heading', { name: D.CHANGED })).toBeInTheDocument();
    expect(
      within(section)
        .getAllByRole('listitem')
        .map((li) => li.textContent),
    ).toEqual(['Packing tasks are kept in Contrast; they are not product workflow tasks.']);
    expect(dialog.textContent).not.toMatch(/CONTRAST_|packing route|PACKING_ROUTE/i);
    // Each try runs axe over the whole page, which takes seconds on a busy machine.
    await waitFor(async () => expect(await axeViolations()).toEqual([]), { timeout: 20_000 });
  }, 60_000);

  it("takes the workspace answer's list over the readiness answer once the workspace carries one", async () => {
    const user = userEvent.setup();
    renderHost({ changedSwitches: ['CONTRAST_PACKING_ROUTE'] }, [
      { name: 'CONTRAST_RESERVATION_MIRROR', value: '0' },
    ]);
    const dialog = await openDrawer(user);
    const section = await within(dialog).findByTestId('drawer-switches');
    expect(
      within(section)
        .getAllByRole('listitem')
        .map((li) => li.textContent),
    ).toEqual([
      "Reservations are held in Contrast's own ledger; the product's reserved quantity is not written.",
    ]);
  });

  it('draws nothing when the workspace answer lists no switch, whatever the readiness answer said', async () => {
    const user = userEvent.setup();
    renderHost({ changedSwitches: ['CONTRAST_PACKING_ROUTE'] }, []);
    const dialog = await openDrawer(user);
    await within(dialog).findByTestId('drawer-plan-line');
    await readyRead();
    expect(within(dialog).queryByTestId('drawer-switches')).toBeNull();
  });
});

describe('the keyboard', () => {
  it('opens from the button, keeps focus inside, closes with Escape and gives focus back', async () => {
    const user = userEvent.setup();
    renderHost();
    const opener = screen.getByRole('button', { name: W.HOW_CALCULATED });
    opener.focus();
    await user.keyboard('{Enter}');
    const dialog = await screen.findByRole('dialog', { name: W.HOW_CALCULATED });
    await within(dialog).findByRole('button', { name: D.REFRESH });
    await waitFor(() => expect(dialog.contains(document.activeElement)).toBe(true));

    // Every press of Tab, forwards and back, stays inside the drawer.
    for (let i = 0; i < 6; i += 1) {
      await user.tab();
      expect(dialog.contains(document.activeElement)).toBe(true);
    }
    for (let i = 0; i < 6; i += 1) {
      await user.tab({ shift: true });
      expect(dialog.contains(document.activeElement)).toBe(true);
    }

    await user.keyboard('{Escape}');
    await waitFor(() => expect(screen.queryByRole('dialog', { name: W.HOW_CALCULATED })).toBeNull());
    await waitFor(() => expect(document.activeElement).toBe(opener));
  });

  it('closes from its close button, named in words, and gives focus back', async () => {
    const user = userEvent.setup();
    renderHost();
    const opener = screen.getByRole('button', { name: W.HOW_CALCULATED });
    const dialog = await openDrawer(user);
    await user.click(within(dialog).getByRole('button', { name: D.CLOSE }));
    await waitFor(() => expect(screen.queryByRole('dialog', { name: W.HOW_CALCULATED })).toBeNull());
    await waitFor(() => expect(document.activeElement).toBe(opener));
  });

  it('opens on a link to its words, which moves the focus to their heading when pressed', async () => {
    const user = userEvent.setup();
    renderHost();
    const dialog = await openDrawer(user);
    // The first control under the drawer's title is the link; the close button stands in the title bar.
    const link = within(dialog).getByRole('button', { name: D.WHAT_THE_WORDS_MEAN });
    const controls = within(dialog)
      .getAllByRole('button')
      .filter((b) => b.closest('.mantine-Drawer-body'));
    expect(controls[0]).toBe(link);
    await user.click(link);
    const heading = within(screen.getByTestId('drawer-words')).getByRole('heading', { name: D.WORDS });
    expect(heading).toHaveFocus();
  });
});

describe("the drawer's words", () => {
  const ready = (changed: string[]) =>
    ({ checks: [{ id: 'mode', mode: { changedSwitches: changed } }] }) as never;

  it('has a sentence for each switch the README describes, none for the AI mode, and never repeats one', () => {
    expect(switchSentences(undefined, undefined)).toBeNull();
    expect(switchSentences(undefined, ready([]))).toEqual([]);
    expect(switchSentences(undefined, ready(['CONTRAST_AI_MODE', 'CONTRAST_WEATHER_SOURCE']))).toEqual([]);
    expect(
      switchSentences(
        undefined,
        ready([
          'CONTRAST_ISSUE_ROUTE',
          'CONTRAST_HUMIDITY_ROUTE',
          'CONTRAST_VISITOR_ISSUES',
          'CONTRAST_RESERVATION_MIRROR',
          'CONTRAST_PACKING_ROUTE',
          'CONTRAST_PACKING_ROUTE',
        ]),
      ),
    ).toEqual([
      "Contrast raises its issues through the product's issue API; the trigger from the KPI is our code, not the product's.",
      'The damp-spell issue is raised by our code through the issue API.',
      "On the public demo, visitors' decisions are simulated; Supply Chain Orchestrator's own issue loop runs in the shared read-only view.",
      "Reservations are held in Contrast's own ledger; the product's reserved quantity is not written.",
      'Packing tasks are kept in Contrast; they are not product workflow tasks.',
    ]);
  });

  it('says each audit item in words, with its time', () => {
    const at = '2026-12-11T15:42:00Z';
    const item = (type: string, subject: string, summary: Record<string, string> = {}) =>
      ({
        auditId: 'au-1-1',
        type,
        at,
        subject: { type: 'release', id: subject },
        summary,
      }) as unknown as AuditEvent;
    const time = clockTime(at, 'America/New_York');
    expect(time).toBe('10:42');
    expect(D.auditLine(item('release_approved', 'rel-1-1'), time)).toBe('10:42 Release rel-1-1 made.');
    expect(D.auditLine(item('release_cancelled', 'rel-1-1'), time)).toBe('10:42 Release rel-1-1 cancelled.');
    expect(D.auditLine(item('packing_started', 'pk-1-1', { releaseId: 'rel-1-1' }), time)).toBe(
      '10:42 Packing started for release rel-1-1.',
    );
    expect(D.auditLine(item('workspace_reset', 'base'), time)).toBe('10:42 Workspace reset.');
    expect(D.auditLine(item('plan_published', 'pl-1-2'), time)).toBe('10:42 Plan pl-1-2 published.');
    expect(D.auditLine(item('late_work_refused', 'pk-1-1'), time)).toBe(
      '10:42 A late packing start was refused.',
    );
    expect(D.auditLine(item('shortage_opened', 'se-1-1'), time)).toBe('10:42 Shortage opened.');
    expect(D.importLine(17, 'crunchco-2026-12-11', false)).toBe(
      '17 files of snapshot crunchco-2026-12-11 loaded; a checksum differs.',
    );
  });
  it('joins a run of the same item in a row into one line with its count and the time of the last', () => {
    let n = 0;
    const item = (type: string, at: string, subject = 'hd-1') =>
      ({
        auditId: `au-1-${(n += 1)}`,
        type,
        at,
        subject: { type: 'handoff', id: subject },
        summary: {},
      }) as unknown as AuditEvent;
    // Newest first, as the route lists them.
    const items = [
      item('decision_recorded', '2026-12-11T09:55:00Z'),
      ...Array.from({ length: 8 }, (_, i) =>
        item('handoff_delivered', `2026-12-11T09:5${4 - Math.floor(i / 2)}:00Z`),
      ),
      item('packing_started', '2026-12-11T09:52:00Z', 'pk-1-1'),
      item('handoff_delivered', '2026-12-11T09:51:00Z'),
    ];
    const runs = D.joinRepeats(items);
    expect(runs.map((r) => r.count)).toEqual([1, 8, 1, 1]);
    // The run's line carries the time of its newest item, the last of the eight.
    expect(runs[1].last).toBe(items[1]);
    const zone = 'America/New_York';
    expect(runs.map((r) => D.auditRunLine(r, clockTime(r.last.at, zone)))).toEqual([
      '04:55 Decision recorded.',
      '04:54 Sent to Supply Chain Orchestrator: 8 messages.',
      '04:52 Packing started for release pk-1-1.',
      '04:51 Sent to Supply Chain Orchestrator: 1 message.',
    ]);
    // Two items of one type that say different things stay two lines.
    expect(
      D.joinRepeats([
        item('release_approved', '2026-12-11T09:55:00Z', 'rel-1-2'),
        item('release_approved', '2026-12-11T09:50:00Z', 'rel-1-1'),
      ]),
    ).toHaveLength(2);
  });
});

describe('the plain words of "How this was calculated"', () => {
  it('says how the options are ranked, and why no language model ranked them, in words a newcomer reads', () => {
    expect(D.rankedLine('rules', 'no_key')).toBe('Options ranked by the rules (no language model is set).');
    expect(D.rankedLine('rules', null)).toBe('Options ranked by the rules (no language model is set).');
    expect(D.rankedLine('rules', 'model_not_priced')).toBe(
      "Options ranked by the rules (the model's price is not listed, so it was not asked).",
    );
    expect(D.rankedLine('model', null)).toBe(
      'Options ranked by a language model, within what the rules allow.',
    );
  });

  it("names the record's items in plain words: the rules ranked the options, messages sent to the product", () => {
    const item = (type: string) =>
      ({
        auditId: `au-${type}`,
        type,
        at: '2026-12-11T09:55:00Z',
        subject: { type: 'x', id: 'x-1' },
        summary: {},
      }) as unknown as AuditEvent;
    expect(D.auditLine(item('ai_fallback'), '04:55')).toBe('04:55 Options ranked by the rules.');
    expect(D.auditLine(item('ai_called'), '04:55')).toBe('04:55 A language model ranked the options.');
    // The damp spell's two items carry the time Contrast recorded them, which a replay can put far from the spell's
    // own hours, so they say it was recorded, never that it began or ended then.
    expect(D.auditLine(item('exposure_opened'), '04:55')).toBe('04:55 Damp spell recorded.');
    expect(D.auditLine(item('exposure_ended'), '04:55')).toBe('04:55 Damp spell recorded as ended.');
    expect(D.auditLine(item('handoff_delivered'), '04:55')).toBe('04:55 Sent to Supply Chain Orchestrator.');
    expect(D.auditLine(item('handoff_failed'), '04:55')).toBe(
      '04:55 A message to Supply Chain Orchestrator was not accepted.',
    );
    expect(D.auditRunLine({ last: item('handoff_delivered'), count: 31 }, '04:55')).toBe(
      '04:55 Sent to Supply Chain Orchestrator: 31 messages.',
    );
  });
});

/**
 * Renders the host on the mock with `build` added to the readiness answer, as an instance gives it; `undefined` leaves
 * the mock's answer as it is, with no `build`.
 */
/** The page with the readiness answer's `build` replaced by `build`, or left out of the answer when it is undefined. */
function renderWithBuild(build: BuildMark | undefined) {
  const mock = mockApi();
  document.documentElement.lang = 'en-GB';
  document.title = 'Contrast';
  const handle = mock.api.handle.bind(mock.api);
  vi.stubGlobal('fetch', async (input: RequestInfo | URL, init?: RequestInit) => {
    const request = new Request(new URL(String(input), 'http://localhost'), init);
    const answer = await handle(request);
    if (!new URL(request.url).pathname.endsWith('/health/ready')) return answer;
    const { build: _given, ...rest } = await answer.json();
    const body = build === undefined ? rest : { ...rest, build };
    return new Response(JSON.stringify(body), { status: answer.status, headers: answer.headers });
  });
  render(
    <MantineProvider theme={theme}>
      <QueryClientProvider client={createQueryClient()}>
        <Host />
      </QueryClientProvider>
    </MantineProvider>,
  );
}

const COMMIT = '442ce0cb25a9a43fecf58c593fad82a0086a7901';

describe('what this installation was built from', () => {
  it('says the tag and the commit the build recorded, in one line under the rules', async () => {
    const user = userEvent.setup();
    renderWithBuild({
      commit: COMMIT,
      tag: 'v1.0.0',
      summary: 'Built from tag v1.0.0, commit 442ce0cb25a9.',
    });
    await readyRead();
    const dialog = await openDrawer(user);
    const line = await within(dialog).findByTestId('drawer-built-from');
    expect(line).toHaveTextContent(/^Built from tag v1\.0\.0, commit 442ce0cb25a9\.$/);
    expect(within(dialog).getByTestId('drawer-rules')).toContainElement(line);
    await waitFor(async () => expect(await axeViolations()).toEqual([]), { timeout: 20_000 });
  });

  it('says that the commit was not recorded when the build had none, never a value of its own', async () => {
    const user = userEvent.setup();
    renderWithBuild({
      commit: null,
      tag: null,
      summary: 'The commit and tag it was built from were not recorded.',
    });
    await readyRead();
    const dialog = await openDrawer(user);
    expect(await within(dialog).findByTestId('drawer-built-from')).toHaveTextContent(
      /^The commit and tag it was built from were not recorded\.$/,
    );
  });

  it('draws no line when the readiness answer does not say', async () => {
    const user = userEvent.setup();
    renderWithBuild(undefined);
    await readyRead();
    const dialog = await openDrawer(user);
    await within(dialog).findByTestId('drawer-rules');
    expect(within(dialog).queryByTestId('drawer-built-from')).toBeNull();
  });

  it('writes the line as the health answer writes its sentence, for each case', () => {
    expect(D.builtFromLine(COMMIT, 'v1.0.0')).toBe('Built from tag v1.0.0, commit 442ce0cb25a9.');
    expect(D.builtFromLine(COMMIT, null)).toBe('Built from commit 442ce0cb25a9.');
    expect(D.builtFromLine('442ce0cb', null)).toBe('Built from commit 442ce0cb.');
    expect(D.builtFromLine(null, 'v1.0.0')).toBe('Built from tag v1.0.0, commit not recorded.');
    expect(D.builtFromLine(null, null)).toBe('The commit and tag it was built from were not recorded.');
  });
});

describe('the words help, and how each number is counted', () => {
  const lineText = (d: D.Definition) => `${d.term}: ${d.text}`;

  it("lists the page's words, each in one line, with the board's own definitions and this workspace's shelf life", async () => {
    const user = userEvent.setup();
    const { api } = renderHost();
    const dialog = await openDrawer(user);
    const info = await get<WorkspaceInfo>(api, '/workspace');
    const words = await within(dialog).findByRole('list', { name: D.WORDS });
    await waitFor(() => expect(within(words).getAllByRole('listitem')).toHaveLength(7));
    const lines = within(words)
      .getAllByRole('listitem')
      .map((li) => li.textContent);
    expect(lines).toEqual(D.wordLines(info.rules).map(lineText));
    expect(lines.map((l) => l?.split(':')[0])).toEqual([
      'Ready',
      'Short',
      'Released',
      'Lot',
      'Shelf life',
      'Queue',
      'At its turn',
    ]);
    // Ready and the queue say what the board's definition line says, word for word.
    expect(within(dialog).getByTestId('drawer-word-ready')).toHaveTextContent(`Ready: ${W.READY_DEFINITION}`);
    expect(within(dialog).getByTestId('drawer-word-queue').textContent).toContain(
      W.queueDefinition(info.rules.priorityRule).replace(/\.$/, ''),
    );
    // The shelf life with the days and the reading of the last day the workspace answer gives.
    expect(within(dialog).getByTestId('drawer-word-shelf-life')).toHaveTextContent(
      `Shelf life: ${D.shelfLifeLine(info.rules.shelfLifeDays, info.rules.shelfLifeLastDay)}`,
    );
    expect(within(dialog).getByTestId('drawer-word-shelf-life').textContent).toContain(
      `${info.rules.shelfLifeDays} days after the ship date`,
    );
    // Every line is one sentence or two, and none names a setting.
    for (const line of lines) expect(line).toMatch(/^[A-Z][^:]*: [a-z"].*\.$/);
    expect(dialog.textContent).not.toMatch(/CONTRAST_/);
  }, 60_000);

  it('says the reading of the last day the workspace follows, under either reading', async () => {
    const user = userEvent.setup();
    const { api } = renderHost({}, undefined, { shelfLifeLastDay: 'too_soon' });
    const dialog = await openDrawer(user);
    const days = (await get<WorkspaceInfo>(api, '/workspace')).rules.shelfLifeDays;
    await waitFor(() =>
      expect(within(dialog).getByTestId('drawer-word-shelf-life')).toHaveTextContent(
        `Shelf life: a lot may ship only if it expires more than ${days} days after the ship date; exactly ${days} days is too soon.`,
      ),
    );
    expect(D.shelfLifeLine(days, 'counts')).toBe(
      `a lot may ship only if it expires at least ${days} days after the ship date; exactly ${days} days still counts.`,
    );
  }, 60_000);

  it('defines each headline figure in one line and says which other views count with the same rules', async () => {
    const user = userEvent.setup();
    renderHost();
    const dialog = await openDrawer(user);
    const counted = await within(dialog).findByRole('list', { name: D.COUNTED });
    expect(
      within(counted)
        .getAllByRole('listitem')
        .map((li) => li.textContent),
    ).toEqual(D.COUNTED_LINES.map(lineText));
    // Every headline figure is there: ready, short, expires too soon and released together, due now and the open orders.
    expect(D.COUNTED_LINES.map((d) => d.term)).toEqual([
      'Open orders',
      'Ready, short, stock expires too soon and released',
      W.STATE_WORDS.no_lasting_stock,
      W.TAB_WORDS.due_now,
      'The same rules elsewhere',
    ]);
    // "All dates" is a label on the board, so the open orders' line names it as the board's line.
    expect(D.COUNTED_LINES[0].text).toBe(
      'every order with something still to ship, released ones included. The board\'s "All dates" line counts them all.',
    );
    expect(within(counted).getByTestId('drawer-counted-same-rules')).toHaveTextContent(
      /Business KPIs, cubes and dashboard in Supply Chain Orchestrator are counted with these rules.*Power BI report/,
    );
    // The two sections sit between the plan and the quantities, in that order.
    const headings = within(dialog)
      .getAllByRole('heading', { level: 3 })
      .map((h) => h.textContent);
    expect(headings.slice(headings.indexOf(D.PLAN), headings.indexOf(D.EFFECTS) + 1)).toEqual([
      D.PLAN,
      D.WORDS,
      D.COUNTED,
      D.EFFECTS,
    ]);
  }, 60_000);

  for (const scheme of ['light', 'dark'] as const)
    it(`has no axe violation with both sections drawn, in the ${scheme} theme`, async () => {
      window.localStorage.setItem('mantine-color-scheme-value', scheme);
      const user = userEvent.setup();
      renderHost();
      const dialog = await openDrawer(user);
      await waitFor(() => expect(within(dialog).getByTestId('drawer-word-shelf-life')).toBeInTheDocument());
      await within(dialog).findByRole('list', { name: D.COUNTED });
      expect(document.documentElement.getAttribute('data-mantine-color-scheme')).toBe(scheme);
      // Each try runs axe over the whole page, which takes seconds on a busy machine.
      await waitFor(async () => expect(await axeViolations()).toEqual([]), { timeout: 20_000 });
    }, 60_000);
});
