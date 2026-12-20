import { test, expect, type APIRequestContext, type Page } from '@playwright/test';
import { existsSync, mkdirSync, readFileSync } from 'node:fs';
import { randomUUID } from 'node:crypto';
import { join } from 'node:path';
import { ANSWERED_IN_WORKLIST, HUMIDITY, HUMIDITY_DECIDE, TRY_AGAIN, askedInspect, inspectionTaskSentOn } from './page-words';

// Humidity, through the real gateway. "chip": the header's humidity chip says the replayed damp spell with its hours and
// opens the humidity alerts over the board (AC-16.2, F1). "panel": the dialog opened from the chip gives the readings in
// one sentence first, then the replay's label, the spell's hours, peak and start, the two options with what each means,
// and the decision's state (AC-42, F1). "read only on the demo": a demo visitor sees the dialog without Inspect or Dismiss, the decide route answers 403 read_only, and the base workspace's humidity decision is
// unchanged (AC-70, F5). "inspect": the Inspect card chosen in the dialog and decided by the one Decide button under the
// cards, then what was asked, when and where, both while the
// decision is saved and once it is (AC-42). Every test but "inspect" only reads; "inspect" decides the installation's
// humidity alert, so it runs on an instance of its own, where that alert still awaits a decision.
//
// Every expected figure is read from the weather fixture's expected block and from the routes' answers, never written
// into this file. The fixture's file is found where CONTRAST_WEATHER_FIXTURE names it or in data/weather/ of the
// repository; without it, the expected block the weather route returns unchanged from that file is used.

const pagePath = process.env.CONTRAST_PAGE_PATH || '/contrast/';

interface FixtureEpisode { id: string; firstHourAt: string; lastHourAt: string; hours: number; peakPct: number; state: string }
interface Expected { exposureEpisodes: FixtureEpisode[]; decision: { issues: number; options: string[] } }
interface WeatherStatus {
  context: { workspaceId: string; kind: string; readOnly: boolean };
  source: 'live' | 'fixture' | 'off';
  freshness: 'fresh' | 'stale' | 'replay' | 'none';
  threshold: number;
  minHours: number;
  latestReading: { observedAt: string; relativeHumidity: number } | null;
  episode: { exposureEpisodeId: string; state: 'active' | 'ended'; startedAt: string; endedAt: string | null; hours: number; peak: number; peakAt?: string } | null;
  humidityDecision: { decisionIssueId: string; state: string; options: { optionId: string; letter: string }[]; chosen: unknown; readOnly: boolean; workflowTaskId?: string | null; failureCause?: string | null } | null;
  expected: Expected | null;
  fixtureWindow: { recordedFirst: string; recordedLast: string; shownFirst: string; shownLast: string } | null;
  location?: { locationId: string; name: string | null; city: string | null; state: string | null };
}

// The fixture's expected block: from its file when the file is found, else as the weather route returns it.
function fixtureExpected(status: WeatherStatus): Expected {
  const candidates = [process.env.CONTRAST_WEATHER_FIXTURE, join(__dirname, '..', '..', 'data', 'weather', 'fixture.json')];
  for (const file of candidates) {
    if (file && existsSync(file)) return JSON.parse(readFileSync(file, 'utf8')).expected;
  }
  expect(status.expected, "the fixture's expected block in the weather route's answer").not.toBeNull();
  return status.expected!;
}

const monthNames = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
const weekdays = ['Sun', 'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat'];
// The parts of a moment in the warehouse's time zone.
function local(instant: string, timeZone: string) {
  const parts = Object.fromEntries(
    new Intl.DateTimeFormat('en-GB', { year: 'numeric', month: 'numeric', day: 'numeric', hour: '2-digit', minute: '2-digit', hourCycle: 'h23', timeZone })
      .formatToParts(new Date(instant))
      .map((p) => [p.type, p.value]),
  );
  const y = Number(parts.year), m = Number(parts.month), d = Number(parts.day);
  return { y, m, d, weekday: weekdays[new Date(Date.UTC(y, m - 1, d)).getUTCDay()], hhmm: `${parts.hour}:${parts.minute}` };
}
// Two dates as one span: "13 to 15 Nov 2026", or "9 to 11 Dec" without the year.
function span(first: string, last: string, timeZone: string, withYear: boolean): string {
  const a = local(first, timeZone), b = local(last, timeZone);
  const year = withYear ? ` ${b.y}` : '';
  if (a.m === b.m && a.y === b.y) return `${a.d} to ${b.d} ${monthNames[b.m - 1]}${year}`;
  return `${a.d} ${monthNames[a.m - 1]}${withYear && a.y !== b.y ? ` ${a.y}` : ''} to ${b.d} ${monthNames[b.m - 1]}${year}`;
}
// The replay's label: "Replay of recorded humidity (13 to 15 Nov 2026), shown as 9 to 11 Dec".
const windowLabel = (w: NonNullable<WeatherStatus['fixtureWindow']>, timeZone: string) =>
  `Replay of recorded humidity (${span(w.recordedFirst, w.recordedLast, timeZone, true)}), shown as ${span(w.shownFirst, w.shownLast, timeZone, false)}`;
const hours = (n: number) => `${n} ${n === 1 ? 'hour' : 'hours'}`;

// Every install stage is listed by the readiness route, whatever its answer; humidity needs the last stage,
// product_loop, done. The fixture has already waited for readiness, so this is a short, bounded check.
async function expectProductLoopDone(request: APIRequestContext) {
  await expect
    .poll(
      async () => {
        const answer = await request.get('api/v1/health/ready').catch(() => null);
        const body = answer ? await answer.json().catch(() => null) : null;
        const stage = body?.stages?.find((s: { stage: string; state: string }) => s.stage === 'product_loop');
        return stage?.state ?? 'not listed';
      },
      { message: 'install stage product_loop is done', timeout: 30_000 },
    )
    .toBe('done');
}

// The workspace's answer as the page reads it on opening, once the weather service has reported: until then the humidity
// of GET /workspace is null and the header draws no chip.
async function openWithHumidity(page: Page, path: string) {
  await expect
    .poll(
      async () => {
        const answer = await page.request.get('api/v1/workspace').catch(() => null);
        const body = answer ? await answer.json().catch(() => null) : null;
        return body?.humidity ? 'reported' : 'not yet';
      },
      { message: 'the weather service has reported', timeout: 60_000 },
    )
    .toBe('reported');
  const answered = page.waitForResponse(
    (r) => r.request().method() === 'GET' && new URL(r.url()).pathname.endsWith('/api/v1/workspace'),
    { timeout: 30_000 },
  );
  await page.goto(pagePath + path);
  return (await answered).json();
}

async function weatherStatus(request: APIRequestContext): Promise<WeatherStatus> {
  const answer = await request.get('api/v1/weather/status');
  expect(answer.status(), 'the weather route answers 200').toBe(200);
  return answer.json();
}

test('chip', async ({ page }, testInfo) => {
  test.skip(testInfo.project.name === 'phone', 'The header is checked at desktop width.');
  test.setTimeout(90_000);
  const out = testInfo.project.outputDir;
  mkdirSync(out, { recursive: true });

  await expectProductLoopDone(page.request);
  const workspace = await openWithHumidity(page, '');
  const timeZone: string = workspace.rules.timeZone;
  const status = await weatherStatus(page.request);
  const expected = fixtureExpected(status);
  const spell = expected.exposureEpisodes[expected.exposureEpisodes.length - 1];

  // The replay's newest episode is the fixture's expected one, in the route and in the workspace's answer.
  expect(status.source, 'the source in use').toBe('fixture');
  expect(status.freshness, 'its freshness').toBe('replay');
  expect(
    { id: status.episode?.exposureEpisodeId, hours: status.episode?.hours, peak: status.episode?.peak },
    'the newest episode',
  ).toEqual({ id: spell.id, hours: spell.hours, peak: spell.peakPct });
  expect(workspace.humidity.episode?.hours, "the workspace's humidity").toBe(spell.hours);

  const chip = page.getByRole('banner').getByTestId('humidity-chip');
  const visible = `Humidity: damp spell, ${hours(spell.hours)} (replay)`;
  await expect(chip).toHaveAttribute('data-state', 'replay', { timeout: 30_000 });
  await expect(chip).toHaveText(visible);
  await expect(chip).toHaveAttribute('href', '#/humidity');
  await expect(chip).toHaveAccessibleName(new RegExp(`^${escapeRe(visible)}.*${escapeRe(windowLabel(status.fixtureWindow!, timeZone))}`));
  await page.getByRole('banner').screenshot({ path: join(out, 'a-16-header-humidity.png') });

  await chip.click();
  await expect(page).toHaveURL(/#\/humidity$/);
  await expect(page.getByRole('dialog', { name: 'Humidity alerts' })).toBeVisible();
});

test('panel', async ({ page }, testInfo) => {
  test.skip(testInfo.project.name === 'phone', 'The panel is checked at desktop width.');
  test.setTimeout(90_000);
  const out = testInfo.project.outputDir;
  mkdirSync(out, { recursive: true });

  await expectProductLoopDone(page.request);
  const workspace = await openWithHumidity(page, '');
  const timeZone: string = workspace.rules.timeZone;
  const status = await weatherStatus(page.request);
  const expected = fixtureExpected(status);
  const spell = expected.exposureEpisodes[expected.exposureEpisodes.length - 1];

  // Opened from the chip, as a judge opens it: the dialog over the board, named by the contest's own name for the task,
  // with the panel's name above its title; focus moves to its heading.
  await page.getByRole('banner').getByTestId('humidity-chip').click();
  const panel = page.getByRole('dialog', { name: 'Humidity alerts' });
  await expect(panel).toBeVisible({ timeout: 30_000 });
  await expect(panel.getByRole('heading', { name: 'Humidity alerts', level: 2 })).toBeFocused();
  await expect(panel).toContainText('Evidence · damp spell');

  // The first line: the readings in one sentence, begun "Humidity alert:" for a damp spell, the replay said after it.
  const place = status.location?.name;
  const ended = status.episode?.state === 'ended' && !!status.episode.endedAt;
  await expect(panel.getByTestId('humidity-first-line')).toContainText(
    new RegExp(
      `^Humidity alert: (estimated )?outdoor humidity near ${place ? escapeRe(place) : '.+'} ${ended ? 'was' : 'has been'} ` +
        `at or above ${status.threshold}% for ${escapeRe(hours(spell.hours))}, peak ${spell.peakPct}%\\. \\(replay\\)`,
    ),
  );
  if (place) await expect(panel.getByTestId('humidity-place')).toContainText(`Damp spell at ${place}`);
  await expect(panel.getByTestId('humidity-label')).toContainText(windowLabel(status.fixtureWindow!, timeZone));
  await expect(panel.getByTestId('humidity-spell-state')).toHaveText(
    spell.state === 'active' ? 'Still above at the last reading' : /^Ended at /,
  );
  await expect(panel.getByRole('group', { name: 'Hours', exact: true })).toContainText(hours(spell.hours));
  await expect(panel.getByRole('group', { name: 'Hours', exact: true })).toContainText(`at or above ${status.threshold}% outdoor humidity`);
  await expect(panel.getByRole('group', { name: 'Peak humidity', exact: true })).toContainText(`${spell.peakPct}%`);
  const started = local(status.episode!.startedAt, timeZone);
  await expect(panel.getByRole('group', { name: 'Started', exact: true })).toContainText(`${started.hhmm} ${started.weekday}`);
  await expect(panel.getByTestId('humidity-chart')).toBeVisible();
  await expect(panel.getByTestId('humidity-not-damage')).toHaveText('This shows possible exposure, not damage. It never changes stock.');
  await expect(panel.getByTestId('humidity-expected')).toContainText('The recorded weather is meant to raise');
  // It opens with one plain sentence on what it is: recorded weather replayed as practice, why damp matters, what the
  // two options mean.
  await expect(panel.getByTestId('humidity-intro')).toHaveText(
    "This is a practice alert from recorded weather, replayed as this week's: long damp spells can soften biscuits " +
      'and sweets in their packs, so Inspect asks for a check of the stock and Dismiss decides that none is needed.',
  );
  // Inspect means asking for an inspection of the stock at the place the answer names.
  if (place) await expect(panel.getByTestId('humidity-option-inspect')).toContainText(`Ask for an inspection of the stock at ${place}.`);
  await expect(panel.getByTestId('humidity-option-dismiss')).toContainText('Choose not to inspect.');

  // The decision's state, in the sentence the panel gives for the state the route reports.
  expect(status.humidityDecision, 'the humidity decision of the base workspace').not.toBeNull();
  const decision = status.humidityDecision!;
  const sentence: Record<string, string | RegExp> = {
    raising: 'Checking.',
    analysing: 'Analysing in Supply Chain Orchestrator.',
    awaiting_decision: 'Awaiting a decision.',
    failed:
      decision.failureCause === 'worklist'
        ? ANSWERED_IN_WORKLIST
        : decision.chosen
          ? HUMIDITY.productDidNotAnswer
          : HUMIDITY.analysisDidNotFinish,
  };
  await expect(panel.getByTestId('humidity-state')).toBeVisible();
  if (sentence[decision.state]) await expect(panel.getByTestId('humidity-state')).toContainText(sentence[decision.state]);
  // A failed alert says why once, in its state line above; where the buttons were, "Try again" alone, while this
  // workspace may decide.
  if (decision.state === 'failed' && !decision.readOnly) {
    const failed = panel.getByTestId('humidity-failed');
    await expect(failed).not.toContainText(sentence.failed as string);
    await expect(failed.getByRole('button', { name: TRY_AGAIN, exact: true })).toBeVisible();
  }
  // While the alert awaits a decision this workspace may make, the two cards are the choice, and one Decide button
  // under them, off until a card is chosen, says what its press records and that it is final.
  if (decision.state === 'awaiting_decision' && !decision.readOnly) {
    await expect(panel.getByRole('radiogroup', { name: 'Options' }).getByRole('radio')).toHaveCount(2);
    await expect(panel.getByRole('group', { name: 'Decide' }).getByRole('button')).toHaveCount(1);
    await expect(panel.getByRole('group', { name: 'Decide' }).getByRole('button', { name: 'Decide', exact: true })).toBeDisabled();
    await expect(panel.getByTestId('humidity-decide-hint')).toHaveText(HUMIDITY_DECIDE.chooseAnOption);
    await expect(panel.getByTestId('humidity-decide-note')).toHaveText(HUMIDITY_DECIDE.note);
  }
  await page.screenshot({ path: join(out, 'a-42-humidity-panel.png') });
});

test('read only on the demo', async ({ browser, baseURL }, testInfo) => {
  test.skip(testInfo.project.name === 'phone', 'The panel is checked at desktop width.');
  test.setTimeout(90_000);
  const visitorsFile = process.env.CONTRAST_FIXTURE_VISITORS;
  expect(visitorsFile && existsSync(visitorsFile), 'the demo fixture names its visitors (CONTRAST_FIXTURE_VISITORS)').toBeTruthy();
  const visitor = JSON.parse(readFileSync(visitorsFile!, 'utf8')).visitors[0] as { workspaceId: string; cookies: { name: string; value: string }[] };

  // The first visitor's browser, with the cookie the demo gave it.
  const context = await browser.newContext({ baseURL, viewport: { width: 1280, height: 800 } });
  try {
    const host = new URL(baseURL!).hostname;
    await context.addCookies(visitor.cookies.map((c) => ({ name: c.name, value: c.value, domain: host, path: '/' })));
    const page = await context.newPage();
    await expectProductLoopDone(page.request);

    const before = await weatherStatus(page.request);
    expect(before.context.workspaceId, "the visitor's own workspace").toBe(visitor.workspaceId);
    expect(before.humidityDecision, 'the humidity decision of the base workspace, shown to the visitor').not.toBeNull();
    const expected = fixtureExpected(before);
    const spell = expected.exposureEpisodes[expected.exposureEpisodes.length - 1];
    const decisionId = before.humidityDecision!.decisionIssueId;
    expect(decisionId, "the decision issue of the fixture's damp spell").toMatch(new RegExp(`^dh-\\d+-${escapeRe(spell.id)}$`));
    expect(before.humidityDecision!.readOnly, 'read only for the visitor').toBe(true);

    await openWithHumidity(page, '#/humidity');
    const panel = page.getByRole('dialog', { name: 'Humidity alerts' });
    await expect(panel).toBeVisible({ timeout: 30_000 });
    await expect(panel.getByTestId('humidity-read-only')).toHaveText(
      'Read only on the demo: this decision belongs to the installation, not to your demo session.',
    );
    // The sentence stands above the cards, where it is read before anyone tries to press one.
    const readOnlyTop = (await panel.getByTestId('humidity-read-only').boundingBox())!.y;
    const cardsTop = (await panel.getByTestId('humidity-options').boundingBox())!.y;
    expect(readOnlyTop, 'the read-only sentence above the cards').toBeLessThan(cardsTop);
    await expect(panel.getByTestId('humidity-decide')).toHaveCount(0);
    await expect(panel.getByRole('button', { name: 'Inspect', exact: true })).toHaveCount(0);
    await expect(panel.getByRole('button', { name: 'Dismiss', exact: true })).toHaveCount(0);
    // The cards are there to read, and none can be chosen.
    await expect(panel.getByRole('radio')).toHaveCount(0);

    // The decide route refuses the visitor and stores nothing.
    const refused = await page.request.post(`api/v1/weather/decisions/${encodeURIComponent(decisionId)}/decide`, {
      headers: { 'X-Contrast-Request': '1', 'Idempotency-Key': randomUUID(), 'Content-Type': 'application/json' },
      data: { optionId: before.humidityDecision!.options[0].optionId },
    });
    expect(refused.status(), 'the decide route answers 403').toBe(403);
    expect((await refused.json()).code, 'its code').toBe('read_only');

    const after = await weatherStatus(page.request);
    expect(
      { id: after.humidityDecision?.decisionIssueId, state: after.humidityDecision?.state, chosen: after.humidityDecision?.chosen },
      'the humidity decision after the refusal',
    ).toEqual({ id: decisionId, state: before.humidityDecision!.state, chosen: before.humidityDecision!.chosen });
  } finally {
    await context.close();
  }
});

test('inspect', async ({ page }, testInfo) => {
  test.skip(testInfo.project.name === 'phone', 'The alert is decided once; a second browser would meet it decided.');
  // The analysis (at most 120 seconds), the decision (at most 60 seconds) and the page's reads fit inside four minutes.
  test.setTimeout(240_000);
  const out = testInfo.project.outputDir;
  mkdirSync(out, { recursive: true });

  await expectProductLoopDone(page.request);
  // The alert must await a decision before Inspect is offered: the product's analysis may still be running.
  await expect
    .poll(async () => (await weatherStatus(page.request)).humidityDecision?.state ?? 'none', {
      message: 'the humidity alert awaits a decision',
      timeout: 130_000,
    })
    .toBe('awaiting_decision');
  const workspace = await openWithHumidity(page, '#/humidity');
  const timeZone: string = workspace.rules.timeZone;
  const before = await weatherStatus(page.request);
  expect(before.humidityDecision!.readOnly, 'this workspace may decide').toBe(false);
  const decisionId = before.humidityDecision!.decisionIssueId;
  const place = before.location?.name ?? HUMIDITY.theWarehouse;

  const panel = page.getByRole('dialog', { name: 'Humidity alerts' });
  await expect(panel).toBeVisible({ timeout: 30_000 });
  const decided = page.waitForResponse(
    (r) => r.request().method() === 'POST' && new URL(r.url()).pathname.endsWith(`/weather/decisions/${encodeURIComponent(decisionId)}/decide`),
    { timeout: 30_000 },
  );
  // A press on the card chooses it and sends nothing; the Decide button under the cards, which then names it, decides.
  const posts = { count: 0 };
  const countPost = (r: { method: () => string }) => void (r.method() === 'POST' && (posts.count += 1));
  page.on('request', countPost);
  await panel.getByTestId('humidity-option-inspect').click();
  await expect(panel.getByRole('radio', { name: 'Inspect', exact: true })).toBeChecked();
  const decideButton = panel.getByRole('group', { name: 'Decide' }).getByRole('button', { name: HUMIDITY_DECIDE.decideAs('Inspect'), exact: true });
  await expect(decideButton).toBeEnabled();
  page.off('request', countPost);
  expect(posts.count, 'a press on a card sends nothing').toBe(0);
  await page.screenshot({ path: join(out, 'a-42-humidity-chosen.png') });
  await decideButton.click();
  const answer = await decided;
  expect(answer.status(), 'Decide answers 202 with an operation').toBe(202);

  // The choice as the weather route records it: Inspect, made in this panel, at its time.
  type Chosen = { optionId: string; decidedAt: string; choiceSource: string } | null;
  const chosenNow = async () => (await weatherStatus(page.request)).humidityDecision?.chosen as Chosen;
  await expect
    .poll(
      async () => {
        const c = await chosenNow();
        return c ? `${c.optionId} ${c.choiceSource}` : 'none';
      },
      { message: 'the choice is recorded', timeout: 30_000 },
    )
    .toBe('inspect panel');
  const chosen = (await chosenNow())!;
  // The time of the reader's own press carries its zone's short name ("09:40 EST").
  const zone =
    new Intl.DateTimeFormat('en-US', { timeZone, timeZoneName: 'short' })
      .formatToParts(new Date(chosen.decidedAt))
      .find((p) => p.type === 'timeZoneName')?.value ?? timeZone;
  const asked = askedInspect(`${local(chosen.decidedAt, timeZone).hhmm} ${zone}`, place);

  // Where the buttons were: what was asked, when and where, then that it is being saved, then the
  // task it made once the product has recorded it, with the decision task the choice was saved on when the answer names
  // it. The buttons do not come back.
  const where = panel.getByTestId('humidity-asked');
  const sent = `(${escapeRe(HUMIDITY.inspectionTaskSent)}|${escapeRe(inspectionTaskSentOn('NUMBER')).replace('NUMBER', '\\d+')})`;
  await expect(where).toHaveText(new RegExp(`^${escapeRe(asked)} (${escapeRe(HUMIDITY.saving)}|${sent})$`));
  await expect(panel.getByTestId('humidity-decide')).toHaveCount(0);
  await expect
    .poll(async () => (await weatherStatus(page.request)).humidityDecision?.state ?? 'none', {
      message: 'the decision is saved',
      timeout: 70_000,
    })
    .toBe('decided');
  const taskId = (await weatherStatus(page.request)).humidityDecision?.workflowTaskId ?? null;
  const saved = `${asked} ${taskId ? inspectionTaskSentOn(taskId) : HUMIDITY.inspectionTaskSent}`;
  await expect(where).toHaveText(saved, { timeout: 30_000 });
  // Said once: the state line above leaves what was asked to the line where the buttons were.
  await expect(panel.getByTestId('humidity-state')).toHaveCount(0);
  await expect(panel.getByTestId('humidity-decide')).toHaveCount(0);
  await page.screenshot({ path: join(out, 'a-42-humidity-inspected.png') });

  const after = await weatherStatus(page.request);
  expect({ id: after.humidityDecision?.decisionIssueId, state: after.humidityDecision?.state }, 'the alert once saved').toEqual({
    id: decisionId,
    state: 'decided',
  });
});

function escapeRe(s: string): string {
  return s.replace(/[.*+?^${}()|[\]\\]/g, '\\$&');
}

test('window: the body scrolls under the title bar and fades at the bottom edge, ending with room for the fade', async ({
  page,
}, testInfo) => {
  test.skip(testInfo.project.name === 'phone', 'The window is checked at desktop width.');
  await page.setViewportSize({ width: 1280, height: 800 });
  await page.goto(pagePath + '#/humidity');
  const panel = page.getByTestId('humidity-panel');
  await expect(panel.getByTestId('humidity-heading')).toBeVisible({ timeout: 30_000 });
  const body = panel.locator('.hum-dialog-body');
  // The chart and readings arrive after the title bar; measure once they make the body taller than the window.
  await expect
    .poll(() => body.evaluate((el) => el.scrollHeight > el.clientHeight), { timeout: 30_000 })
    .toBe(true);
  const look = await body.evaluate((el) => {
    const style = getComputedStyle(el);
    const box = el.getBoundingClientRect();
    const win = el.closest('[data-testid="humidity-panel"]')!.getBoundingClientRect();
    return {
      scrolls: el.scrollHeight > el.clientHeight,
      overflow: style.overflowY,
      mask: style.maskImage || style.getPropertyValue('-webkit-mask-image'),
      room: parseFloat(style.paddingBottom),
      inside: box.bottom <= win.bottom + 0.5,
    };
  });
  expect(look.inside, 'the body ends inside the window').toBe(true);
  expect(look.scrolls, 'at 1280 by 800 the chart and readings are taller than the window').toBe(true);
  expect(look.overflow, 'the body scrolls').toBe('auto');
  expect(look.mask, 'the body fades at the bottom edge').toContain('linear-gradient');
  expect(look.room, 'the room under the last line covers the fade').toBeGreaterThanOrEqual(32);
  // The title bar with its Close stays whole while the body scrolls to its end.
  await body.evaluate((el) => el.scrollTo(0, el.scrollHeight));
  await expect(panel.getByTestId('humidity-close')).toBeInViewport({ ratio: 1 });
  await expect(panel.getByTestId('humidity-heading')).toBeInViewport({ ratio: 1 });
  await panel.screenshot({ path: testInfo.outputPath('humidity-window-end.png') });
});

test('window: keeps its width on a wide screen and on a phone, with its height up to the screen', async ({
  page,
}, testInfo) => {
  test.skip(testInfo.project.name === 'phone', 'Both sizes are set here in turn.');
  for (const [width, height] of [
    [1920, 1080],
    [390, 844],
  ]) {
    await page.setViewportSize({ width, height });
    await page.goto(pagePath + '#/humidity');
    const panel = page.getByTestId('humidity-panel');
    await expect(panel.getByTestId('humidity-heading')).toBeVisible({ timeout: 30_000 });
    await page.waitForTimeout(500);
    const box = (await panel.boundingBox())!;
    // The window's size, held inside the centring layer's side margins of 5% of the screen each.
    const wide = Math.min(1180, width - 32, width * 0.9);
    expect(Math.abs(box.width - wide), `at ${width} the window is ${Math.round(wide)} px wide`).toBeLessThanOrEqual(1);
    // On a phone the chart and readings are taller than the window is wide, so the window's height follows them.
    if (width < height)
      await expect
        .poll(async () => (await panel.boundingBox())!.height, {
          message: 'on a phone the window is taller than it is wide',
          timeout: 30_000,
        })
        .toBeGreaterThan(wide + 1);
    await panel.screenshot({ path: testInfo.outputPath(`humidity-window-${width}.png`) });
  }
});
