import { mkdirSync, writeFileSync } from 'node:fs';
import { join } from 'node:path';
import { test, expect, type APIRequestContext, type Locator, type Page } from '@playwright/test';
import { candyCanesEpisode } from './shortages';
import {
  measure,
  PHONE_HEIGHT,
  schemesAt,
  settle,
  Sweep,
  WIDTHS,
  type Allowed,
  type Fault,
} from './phone-fit';

// Every page and state a visitor reaches, on a phone: at 320, 360, 390 and 430 px wide and 640 high, light and dark,
// nothing is wider than the screen, cut off by a box that hides its overflow, covered, or scrolled sideways without
// the line that says so, and the controls a finger presses most are 44 px high. "fresh" walks a first start, "decided"
// the same after a decision, "released" the start after the release of the orders due now. The Workflow page's filter
// by role, the board's tabs and its "Show them", the shortage view's line of jumps and the release review's time left
// are held by name as well. Above 576 px the phone's stylesheet matches nothing.
// PHONE_FIT_REPORT=1 writes every fault to report.json with a picture instead of failing; PHONE_FIT_PICTURES=1 also
// keeps a picture of each named state at 320 and 390 and of four views at 1280 by 800.

const pagePath = process.env.CONTRAST_PAGE_PATH || '/contrast/';
const REPORT = process.env.PHONE_FIT_REPORT === '1';
const PICTURES = process.env.PHONE_FIT_PICTURES === '1';

/** Known and left, each with the reason it is left: an entry goes when its element is corrected. */
const ALLOWED: Allowed[] = [
  {
    kind: 'SCROLLS',
    el: /calendar-scroll/,
    state: /^calendar$/,
    reason: 'the calendar is a week grid wider than any phone on purpose, with its own checks in calendar.spec.ts',
  },
  {
    kind: 'COVERED',
    el: /^\[kit-tour-hood\] a/,
    state: /^tour /,
    reason: "at 390 px with larger text the tour's bar on a phone lies over the card's link under the hood, left to the tour's own stylesheet",
  },
  {
    kind: 'SCROLLS',
    el: /^\[shortage-result\] div\.cmp-wrap/,
    reason:
      'the table comparing the deliveries scrolls at 320 px, and at 390 px with larger text, as a region with no line that says so, left to the table\'s own files',
  },
  {
    kind: 'SCROLLS',
    el: /^\[kit-tour-phone-bar\]/,
    state: /^tour /,
    reason: "the tour's bar on a phone scrolls sideways at 320 to 390 px, left to the tour's own stylesheet",
  },
  {
    kind: 'SCROLLS',
    el: /field-scroll/,
    state: /^api page$/,
    reason: "the API page's table of fields scrolls sideways without the line that says so; its cue is a component change",
  },
  {
    kind: 'PAST-EDGE',
    el: /^\[task-(done|about)-ids\] li$/,
    reason: "at 320 px a task's line of record ids runs past the screen inside its fold of ids, left to the fold's own file",
  },
  {
    kind: 'PAST-EDGE',
    el: /^p\.text$/,
    state: /^api page$/,
    reason: "the API page's long example runs past a 320 or 360 px screen, left to the API page's own stylesheet",
  },
  {
    kind: 'COVERED',
    el: /^\[situation\] button/,
    state: /^shortage folds open$/,
    reason: "at 430 px, with every fold open, the line of receipts lies over the situation's button, left to the view's files",
  },
  {
    kind: 'SCROLLS',
    el: /^\[fold-(figures|shipments)\] div\.app-scroll/,
    reason: "the shortage view's two tables at 320 and 390 px show no line that they scroll, left to the shortage view's own files",
  },
  {
    kind: 'CLIPPED',
    el: /^\[packs-stop-(safe|loss|whole)\] span\.mantine-Button-label/,
    reason: "the packs track's stops at a phone's larger text are 3 px short of their words, left to the track's own stylesheet",
  },
  {
    kind: 'PAST-EDGE',
    el: /./,
    state: /^(shortage|shortage folds open|packs|receipt form|receipt preview)$/,
    engine: 'firefox',
    within: 45,
    reason:
      "in Firefox the shortage view's panel runs up to 45 px past a 320 px screen and 5 px past 360, left to the view's own files",
  },
  {
    kind: 'PAST-EDGE',
    el: /^\[(evidence-details\] dt|order-fact-)/,
    state: /^(why not|tour \d+)$/,
    engine: 'firefox',
    reason: "in Firefox the facts of an order's window run past a 320 or 360 px screen, left to the window's own stylesheet",
  },
];

interface TaskItem {
  taskId: string;
  kind: string;
  readOnly?: boolean;
  roleLabel: string;
  choices?: { letter: string; name: string }[];
}
async function tasks(request: APIRequestContext): Promise<{ items: TaskItem[]; recent: TaskItem[] }> {
  const answer = await request.get(`${pagePath}api/v1/tasks`);
  expect(answer.status(), 'GET /tasks answers 200').toBe(200);
  return answer.json();
}

test.beforeEach(async ({ page }, info) => {
  test.skip(!info.project.name.startsWith('phone-fit-'), 'The phone walk runs in its own three projects.');
  test.setTimeout(3_600_000);
  await page.setViewportSize({ width: 390, height: PHONE_HEIGHT });
  await page.emulateMedia({ reducedMotion: 'reduce' });
  // A control that never becomes pressable fails its step within 15 s instead of holding the walk.
  page.setDefaultTimeout(15_000);
});

/** The walk of one test: each state measured at the four widths in its schemes, its faults kept in the sweep. */
function walker(page: Page, browserName: string, sweep: Sweep, testName: string) {
  const look = async (state: string, last?: () => Locator): Promise<void> => {
    for (const width of WIDTHS) {
      await page.setViewportSize({ width, height: PHONE_HEIGHT });
      for (const scheme of schemesAt(width)) {
        await page.emulateMedia({ colorScheme: scheme });
        await settle(page);
        const where = { test: testName, engine: browserName, state, width, scheme };
        await sweep.add(page, where, await measure(page, browserName));
        if (last) {
          // On a 640 px screen a dialog's last control is still reached.
          const control = last();
          await control.scrollIntoViewIfNeeded({ timeout: 5_000 }).catch(() => undefined);
          await settle(page);
          const seen = await control.evaluate((el) => {
            const r = el.getBoundingClientRect();
            return (
              r.top >= 0 &&
              r.bottom <= window.innerHeight &&
              r.left >= 0 &&
              r.right <= document.documentElement.clientWidth
            );
          });
          const faults: Fault[] = await measure(page, browserName);
          if (!seen)
            faults.push({
              kind: 'UNREACHED',
              el: 'last control',
              text: '',
              measure: 'not whole in view after scrolling',
            });
          await sweep.add(page, { ...where, pass: 'last' }, faults);
        }
        if (PICTURES && browserName === 'chromium' && (width === 320 || width === 390))
          await picture(page, `${testName}-${state}-${width}-${scheme}`);
      }
    }
    if (browserName === 'chromium') {
      // A phone's larger text: the root's text at 125%, at 390.
      await page.setViewportSize({ width: 390, height: PHONE_HEIGHT });
      await page.emulateMedia({ colorScheme: 'light' });
      await page.evaluate(() => (document.documentElement.style.fontSize = '125%'));
      await settle(page);
      await sweep.add(
        page,
        { test: testName, engine: browserName, state, width: 390, scheme: 'light', pass: '125%' },
        await measure(page, browserName),
      );
      await page.evaluate(() => (document.documentElement.style.fontSize = ''));
    }
    await page.setViewportSize({ width: 390, height: PHONE_HEIGHT });
  };
  /** A state of the walk: one it cannot reach is written down in report mode, and fails the test otherwise. */
  const step = async (state: string, act: () => Promise<void>): Promise<void> => {
    try {
      await act();
    } catch (error) {
      if (!REPORT) throw error;
      sweep.missed(state, error);
    }
  };
  return { look, step };
}

async function picture(page: Page, name: string): Promise<void> {
  const dir = join(process.env.CONTRAST_ROUTE_OUTPUT || test.info().outputDir, 'phone-fit', 'states');
  mkdirSync(dir, { recursive: true });
  await page.screenshot({ path: join(dir, `${name}.png`.replace(/[^a-zA-Z0-9.-]+/g, '-')) });
}

async function home(page: Page): Promise<void> {
  await page.goto(pagePath);
  await expect(page.getByTestId('order-row-93')).toBeAttached({ timeout: 90_000 });
}

async function workflow(page: Page): Promise<Locator> {
  await page.goto(`${pagePath}#/tasks`);
  const filter = page.getByTestId('tasks-filter');
  await expect(filter).toBeVisible({ timeout: 60_000 });
  return filter;
}

/** The Workflow page's filter by role, held by name at every width: three whole radios, none cut, none covered. */
async function holdRoleRow(
  page: Page,
  request: APIRequestContext,
  browserName: string,
  packers: number | null,
): Promise<void> {
  const filter = await workflow(page);
  const radios = filter.getByRole('radio');
  await expect.soft(radios).toHaveCount(3);
  const list = await tasks(request);
  await expect.soft(filter.getByRole('radio', { checked: true })).toHaveAccessibleName(
    `All · ${list.items.length} open`,
  );
  for (const width of WIDTHS) {
    await page.setViewportSize({ width, height: PHONE_HEIGHT });
    await settle(page);
    const boxes = await filter.evaluate((root) => {
      const card = root.closest('.mantine-Paper-root, section, main') ?? document.body;
      const c = card.getBoundingClientRect();
      const screen = document.documentElement.clientWidth;
      return [...root.querySelectorAll('label')].map((l) => {
        const r = l.getBoundingClientRect();
        const cs = getComputedStyle(l);
        return {
          text: (l.textContent ?? '').trim(),
          inside: r.left >= Math.max(0, c.left) - 1 && r.right <= Math.min(screen, c.right) + 1,
          clipped: l.scrollWidth > l.clientWidth + 1 || l.scrollHeight > l.clientHeight + 1,
          height: r.height,
          border: `${cs.borderTopWidth} ${cs.borderTopColor}`,
          fill: cs.backgroundColor,
          chosen: l.hasAttribute('data-active'),
        };
      });
    });
    expect.soft(boxes.length, `three choices at ${width}`).toBe(3);
    for (const b of boxes) {
      expect.soft(b.inside, `"${b.text}" inside the screen and its card at ${width}`).toBe(true);
      expect.soft(b.clipped, `"${b.text}" whole at ${width}`).toBe(false);
      expect.soft(b.height, `"${b.text}" 44 px high at ${width}`).toBeGreaterThanOrEqual(
        44 - (browserName === 'webkit' ? 2 : 1),
      );
    }
    const chosen = boxes.filter((b) => b.chosen);
    expect.soft(chosen.length, `one choice marked chosen at ${width}`).toBe(1);
    for (const b of boxes.filter((x) => !x.chosen))
      expect.soft(b.border, `the chosen pill's border differs from "${b.text}"'s`).not.toBe(chosen[0].border);
    // The chosen pill stands on the control's raised surface, which the others do not.
    for (const b of chosen)
      expect.soft(b.fill, `"${b.text}" is filled at ${width}`).not.toBe('rgba(0, 0, 0, 0)');
    for (const b of boxes.filter((x) => !x.chosen))
      expect.soft(b.fill, `the chosen pill's fill differs from "${b.text}"'s`).not.toBe(chosen[0].fill);
    const faults = (await measure(page, browserName)).filter(
      (f) => /tasks-filter/.test(f.el) && f.kind !== 'SHORT',
    );
    expect.soft(faults, `nothing of the filter cut, past the edge or covered at ${width}`).toEqual([]);
    // Each open task's state reads on one line inside its round pill.
    const states = await page
      .getByTestId('tasks-open')
      .locator('[data-testid="task-state"]')
      .evaluateAll((els) =>
        els.map((el) => {
          const range = document.createRange();
          range.selectNodeContents(el);
          const tops = new Set([...range.getClientRects()].map((r) => Math.round(r.top)));
          return { text: (el.textContent ?? '').trim(), lines: tops.size };
        }),
      );
    expect.soft(states.length, `the open tasks' states at ${width}`).toBeGreaterThan(0);
    for (const st of states) expect.soft(st.lines, `"${st.text}" on one line at ${width}`).toBe(1);
  }
  await page.setViewportSize({ width: 390, height: PHONE_HEIGHT });
  // The keys work as before: the arrows move the choice within the one group.
  await filter.getByRole('radio', { checked: true }).focus();
  await page.keyboard.press('ArrowRight');
  await expect.soft(filter.getByRole('radio', { checked: true })).toHaveAccessibleName(
    /^Warehouse manager · \d+$/,
  );
  await page.keyboard.press('ArrowLeft');
  await expect.soft(filter.getByRole('radio', { checked: true })).toHaveAccessibleName(/^All · \d+ open$/);
  // "Packer" lists only the packer's tasks.
  await filter.getByText(/^Packer · \d+$/).click();
  const packing = list.items.filter((t) => t.roleLabel === 'Packer').length;
  if (packers !== null) expect.soft(packing, 'open tasks routed to the packer').toBe(packers);
  await expect.soft(filter.getByRole('radio', { checked: true })).toHaveAccessibleName(`Packer · ${packing}`);
  await expect.soft(page.getByTestId('tasks-open').locator('[data-testid^="task-row-"]')).toHaveCount(packing);
  await filter.getByText(/^All · \d+ open$/).click();
}

/** The board's four tabs: two rows of two whole cells, the list not scrolling; the arrows choose them in order. */
async function holdTabs(page: Page, browserName: string): Promise<void> {
  const list = page.getByRole('tablist', { name: 'Board tabs' });
  for (const width of WIDTHS) {
    await page.setViewportSize({ width, height: PHONE_HEIGHT });
    await settle(page);
    const fit = await list.evaluate((el) => {
      const box = el.getBoundingClientRect();
      const tabs = [...el.querySelectorAll('[role="tab"]')].map((t) => t.getBoundingClientRect());
      return {
        scrolls: el.scrollWidth > el.clientWidth + 1,
        whole: tabs.every(
          (t) =>
            t.left >= box.left - 1 &&
            t.right <= box.right + 1 &&
            t.right <= document.documentElement.clientWidth + 1,
        ),
        tops: tabs.map((t) => Math.round(t.top)),
        heights: tabs.map((t) => t.height),
      };
    });
    expect.soft(fit.scrolls, `the tabs do not scroll at ${width}`).toBe(false);
    expect.soft(fit.whole, `every tab whole at ${width}`).toBe(true);
    expect.soft(fit.tops[0], `two tabs a row at ${width}`).toBe(fit.tops[1]);
    expect.soft(fit.tops[2]).toBe(fit.tops[3]);
    expect.soft(fit.tops[2]).toBeGreaterThan(fit.tops[0]);
    for (const h of fit.heights)
      expect.soft(h, `each tab 44 px high at ${width}`).toBeGreaterThanOrEqual(
        44 - (browserName === 'webkit' ? 2 : 1),
      );
    const show = page.locator('.board-fold-content .mantine-Button-root').first();
    if (await show.count())
      expect.soft(
        await show.evaluate((b) =>
          [...b.querySelectorAll('*'), b].some((e) => e.scrollWidth > e.clientWidth + 1),
        ),
        `"Show them" whole at ${width}`,
      ).toBe(false);
  }
  await page.setViewportSize({ width: 390, height: PHONE_HEIGHT });
  const tabs = list.getByRole('tab');
  await tabs.nth(0).click();
  for (const i of [1, 2, 3]) {
    await page.keyboard.press('ArrowRight');
    await expect.soft(tabs.nth(i)).toHaveAttribute('aria-selected', 'true');
  }
  for (const i of [2, 1, 0]) {
    await page.keyboard.press('ArrowLeft');
    await expect.soft(tabs.nth(i)).toHaveAttribute('aria-selected', 'true');
  }
}

/** The shortage view's three jumps: whole, not scrolling, 44 px high; "How many packs" lands on the packs control. */
async function holdJumps(page: Page, browserName: string): Promise<void> {
  const nav = page.getByTestId('shortage-jumps');
  for (const width of WIDTHS) {
    await page.setViewportSize({ width, height: PHONE_HEIGHT });
    await settle(page);
    const fit = await nav.evaluate((el) => ({
      scrolls: el.scrollWidth > el.clientWidth + 1,
      links: [...el.querySelectorAll('a')].map((a) => {
        const r = a.getBoundingClientRect();
        return { right: r.right, left: r.left, height: r.height, cut: a.scrollWidth > a.clientWidth + 1 };
      }),
      screen: document.documentElement.clientWidth,
    }));
    expect.soft(fit.scrolls, `the jumps do not scroll at ${width}`).toBe(false);
    expect.soft(fit.links.length).toBe(3);
    for (const l of fit.links) {
      expect.soft(l.left >= -1 && l.right <= fit.screen + 1 && !l.cut, `each jump whole at ${width}`).toBe(true);
      expect.soft(l.height, `each jump 44 px high at ${width}`).toBeGreaterThanOrEqual(
        44 - (browserName === 'webkit' ? 2 : 1),
      );
    }
  }
  await page.setViewportSize({ width: 390, height: PHONE_HEIGHT });
  await page.getByTestId('jump-packs').click();
  await expect.soft(page.getByTestId('packs')).toBeInViewport({ timeout: 10_000 });
}

/** The release review's time left reads in full: the whole sentence, cut in neither direction. */
async function holdTimer(page: Page): Promise<void> {
  const chip = page.getByTestId('release-review-expires');
  await expect.soft(chip).toHaveText(/^Preview valid for \d+:\d\d$/);
  // With time in hand the clock is quiet, not amber.
  await expect.soft(chip).not.toHaveAttribute('data-soon');
  for (const width of WIDTHS) {
    await page.setViewportSize({ width, height: PHONE_HEIGHT });
    await settle(page);
    const cut = await chip.evaluate((c) =>
      [c, ...c.querySelectorAll('*')].some(
        (e) => e.scrollWidth > e.clientWidth + 1 || e.scrollHeight > e.clientHeight + 1,
      ),
    );
    expect.soft(cut, `the time left whole at ${width}`).toBe(false);
  }
  await page.setViewportSize({ width: 390, height: PHONE_HEIGHT });
}

/** Above 576 px the phone's rules match nothing, and the Workflow filter is the control it was. */
async function holdDesk(page: Page): Promise<void> {
  const PHONE_RULES = [
    ':root .tasks-tools .mantine-SegmentedControl-label',
    ':root .board-tabs-row > .mantine-Tabs-list',
    ':root .board-fold-content .mantine-Button-root',
    ':root .sh-jumps',
    ':root .release-review-expires',
  ];
  for (const [width, height] of [
    [577, 800],
    [1280, 800],
  ]) {
    await page.setViewportSize({ width, height });
    const found = await page.evaluate((selectors) => {
      const out: { selector: string; media: string; matches: boolean }[] = [];
      const walk = (rules: CSSRuleList) => {
        for (const rule of rules) {
          if (rule instanceof CSSStyleRule && selectors.includes(rule.selectorText)) {
            const media = rule.parentRule instanceof CSSMediaRule ? rule.parentRule.media.mediaText : '';
            out.push({
              selector: rule.selectorText,
              media,
              matches: media === '' || window.matchMedia(media).matches,
            });
          }
          if (rule instanceof CSSGroupingRule) walk(rule.cssRules);
        }
      };
      for (const sheet of document.styleSheets) walk(sheet.cssRules);
      return out;
    }, PHONE_RULES);
    expect.soft([...new Set(found.map((f) => f.selector))].sort(), 'every phone rule is in the page').toEqual(
      [...PHONE_RULES].sort(),
    );
    for (const f of found)
      expect.soft(f.matches, `${f.selector} (${f.media}) matches nothing at ${width}`).toBe(false);
    const filter = page.getByTestId('tasks-filter');
    if (await filter.count()) {
      await expect.soft(filter).not.toHaveAttribute('data-orientation', 'vertical');
      await expect.soft(filter).not.toHaveAttribute('data-full-width', /.*/);
    }
  }
  await page.setViewportSize({ width: 390, height: PHONE_HEIGHT });
}

async function desk(page: Page, name: string): Promise<void> {
  if (!PICTURES || test.info().project.name !== 'phone-fit-chromium') return;
  await page.setViewportSize({ width: 1280, height: 800 });
  for (const scheme of ['light', 'dark'] as const) {
    await page.emulateMedia({ colorScheme: scheme });
    await settle(page);
    await picture(page, `desk-${name}-1280x800-${scheme}`);
  }
  await page.setViewportSize({ width: 390, height: PHONE_HEIGHT });
}

test('fresh', async ({ page, request, browserName }, info) => {
  const sweep = new Sweep(info, ALLOWED);
  const { look, step } = walker(page, browserName, sweep, 'fresh');

  await home(page);
  await desk(page, 'board');
  await look('board');
  for (const key of ['next_7_days', 'later', 'released', 'due_now'])
    await step(`tab ${key}`, async () => {
      await page.getByTestId(`board-tab-${key}`).click();
      await look(`tab ${key}`);
    });
  if (!REPORT) await holdTabs(page, browserName);
  await step('calendar', async () => {
    await page.getByRole('button', { name: 'Calendar', exact: true }).click();
    await look('calendar');
    await page.getByRole('button', { name: 'Table', exact: true }).click();
  });
  await step('show them', async () => {
    await page.locator('.board-fold-content .mantine-Button-root').first().click();
    await look('show them');
  });
  await step('why not', async () => {
    await page.getByTestId('why-not-93').click();
    await look('why not');
    await page.keyboard.press('Escape');
  });
  await step('order window', async () => {
    await home(page);
    await page.locator('[data-testid="order-row-93"] .board-store-name').click();
    await look('order window');
    await page.keyboard.press('Escape');
  });
  await step('ticked', async () => {
    await home(page);
    const show = page.locator('.board-fold-content .mantine-Button-root').first();
    if (await show.count()) await show.click();
    await page.getByTestId('select-order-1').check({ force: true });
    await expect(page.getByTestId('selection-bar-line')).toBeVisible();
    await look('ticked');
    await page.getByTestId('selection-bar-clear').click();
  });
  await step('state filter', async () => {
    await page.getByTestId('board-state-filter').click();
    await look('state filter');
    await page.keyboard.press('Escape');
  });
  await step('release review', async () => {
    await home(page);
    await page.getByTestId('review-today').click();
    const review = page.getByTestId('release-preview');
    await expect(review.getByTestId('release-discard')).toBeVisible({ timeout: 60_000 });
    await desk(page, 'release-review');
    await look('release review', () => review.getByTestId('release-discard'));
    if (!REPORT) await holdTimer(page);
    await review.getByTestId('release-discard').click();
  });

  // The shortage view, with every fold opened, then the packs control and the receipt form.
  const episode = await candyCanesEpisode(request);
  await step('shortage', async () => {
    await page.goto(`${pagePath}#/shortages/${encodeURIComponent(episode)}`);
    await expect(page.getByTestId('shortage-jumps')).toBeVisible({ timeout: 60_000 });
    await desk(page, 'shortage');
    await look('shortage');
    if (!REPORT) await holdJumps(page, browserName);
    await page.evaluate(() => window.scrollTo(0, 0));
    // Each closed fold of the view opened once, the first that cannot be pressed left as it is.
    const folds = await page.locator('main button[aria-expanded="false"]').all();
    for (const fold of folds.slice(0, 12)) await fold.click({ timeout: 5_000 }).catch(() => undefined);
    await look('shortage folds open');
  });
  await step('packs', async () => {
    await page.getByTestId('jump-packs').click();
    await expect(page.getByTestId('packs')).toBeInViewport({ timeout: 10_000 });
    await look('packs');
  });
  await step('receipt form', async () => {
    await page.getByTestId('jump-shipments').click();
    const record = page.locator('[data-testid^="record-receipt-"]').first();
    await record.scrollIntoViewIfNeeded();
    await record.click();
    const dialog = page.getByRole('dialog').last();
    await expect(dialog).toBeVisible({ timeout: 30_000 });
    await look('receipt form', () => dialog.getByRole('button').last());
    const see = dialog.getByRole('button', { name: 'See what this changes', exact: true });
    if (await see.isEnabled()) {
      await see.click();
      await expect(dialog.getByTestId('receipt-preview')).toBeVisible({ timeout: 60_000 });
      await look('receipt preview', () => dialog.getByRole('button').last());
    }
    await page.keyboard.press('Escape');
  });

  // The Workflow page with each role pressed, and the decision task's own page.
  await step('workflow', async () => {
    const filter = await workflow(page);
    await desk(page, 'workflow');
    if ((REPORT || PICTURES) && browserName === 'chromium') {
      // Which element carries the chosen state: kept beside the report.
      const dir = join(process.env.CONTRAST_ROUTE_OUTPUT || test.info().outputDir, 'phone-fit');
      mkdirSync(dir, { recursive: true });
      writeFileSync(join(dir, 'tasks-filter.html'), await filter.evaluate((el) => el.outerHTML));
    }
    for (const [name, choice] of [
      ['all', /^All · \d+ open$/],
      ['manager', /^Warehouse manager · \d+$/],
      ['packer', /^Packer · \d+$/],
    ] as const) {
      await filter.getByText(choice).click();
      await look(`workflow ${name}`);
    }
    await filter.getByText(/^All · \d+ open$/).click();
  });
  if (!REPORT) await holdRoleRow(page, request, browserName, null);
  await step('task page', async () => {
    const decision = (await tasks(request)).items.find((t) => t.kind === 'shortage_decision');
    expect(decision, 'a decision task').toBeTruthy();
    await page.goto(`${pagePath}#/tasks/${encodeURIComponent(decision!.taskId)}`);
    await expect(page.getByTestId('task-facts')).toBeVisible({ timeout: 60_000 });
    await look('task page');
  });

  // The header's panels, the contest tasks, the tour and the reset dialog.
  await step('more', async () => {
    await home(page);
    await page.getByTestId('header-more').click();
    await look('more');
    await page.keyboard.press('Escape');
  });
  await step('limits', async () => {
    await home(page);
    const limits = page.getByTestId('header-limits-control');
    if (!(await limits.isVisible())) await page.getByTestId('header-more').click();
    await limits.click();
    await expect(page.getByTestId('header-limits-list')).toBeVisible();
    await look('limits');
    await page.keyboard.press('Escape');
  });
  await step('how calculated', async () => {
    await home(page);
    const how = page.getByTestId('header-how');
    if (!(await how.isVisible())) await page.getByTestId('header-more').click();
    await how.click();
    await expect(page.getByTestId('drawer-rules')).toBeVisible({ timeout: 30_000 });
    await look('how calculated');
    await page.keyboard.press('Escape');
  });
  // In Firefox the dashboard's view never finishes a change of the screen's size, so it is measured in the other two.
  for (const id of browserName === 'firefox' ? ['next-lot', 'humidity', 'suppliers'] : ['next-lot', 'humidity', 'suppliers', 'dashboard'])
    await step(`contest ${id}`, async () => {
      await home(page);
      const task = page.getByTestId(`contest-task-${id}`);
      await task.scrollIntoViewIfNeeded();
      await task.click();
      await page.waitForTimeout(1_000);
      await look(`contest ${id}`);
    });
  await step('tour', async () => {
    await home(page);
    await page.getByTestId('header-tour').click();
    const card = page.getByRole('region', { name: 'Tour', exact: true });
    await expect(card).toBeVisible({ timeout: 30_000 });
    for (let i = 1; i <= 10; i += 1) {
      await look(`tour ${i}`, () => card.getByRole('button').last());
      const forward = card.getByTestId('kit-tour-forward');
      if (!(await forward.isVisible()) || !(await forward.isEnabled())) break;
      await forward.click();
      await page.waitForTimeout(800);
    }
    await page.keyboard.press('Escape');
  });
  await step('reset dialog', async () => {
    await home(page);
    const reset = page.getByTestId('header-reset');
    if (!(await reset.isVisible())) await page.getByTestId('header-more').click();
    await reset.click();
    await expect(page.getByTestId('header-reset-keep')).toBeVisible();
    await look('reset dialog', () => page.getByTestId('header-reset-confirm'));
    await page.getByTestId('header-reset-keep').click();
  });
  for (const hash of ['#/orders/no-such-order', '#/nowhere', '#/tasks/999'])
    await step(hash, async () => {
      await page.goto(`${pagePath}${hash}`);
      await page.waitForTimeout(3_000);
      await look(hash);
    });
  await step('api page', async () => {
    await page.goto(`${pagePath}api/v1/docs/`);
    await page.waitForLoadState('networkidle');
    await look('api page');
  });

  if (!REPORT) {
    await home(page);
    await holdDesk(page);
    await workflow(page);
    await holdDesk(page);
  }
  sweep.finish();
});

test('decided', async ({ page, request, browserName }, info) => {
  const sweep = new Sweep(info, ALLOWED);
  const { look, step } = walker(page, browserName, sweep, 'decided');
  // A decision made on the decision task's page (or already made by an earlier engine on this instance).
  await expect
    .poll(
      async () =>
        (await tasks(request)).items
          .concat((await tasks(request)).recent)
          .some((t) => t.kind === 'shortage_decision'),
      {
        timeout: 180_000,
      },
    )
    .toBe(true);
  const list = await tasks(request);
  const open = list.items.find((t) => t.kind === 'shortage_decision' && !t.readOnly);
  const decision = open ?? list.recent.find((t) => t.kind === 'shortage_decision');
  await page.goto(`${pagePath}#/tasks/${encodeURIComponent(decision!.taskId)}`);
  if (open) {
    const choice = open.choices![0];
    await page.getByRole('radio', { name: `${choice.letter} · ${choice.name}` }).check();
    await page.getByTestId('task-decide').click();
  }
  await expect(page.getByTestId('task-done')).toBeVisible({ timeout: 180_000 });
  await look('task done');
  const episode = await candyCanesEpisode(request);
  await step('shortage decided', async () => {
    await page.goto(`${pagePath}#/shortages/${encodeURIComponent(episode)}`);
    await expect(page.getByTestId('shortage-jumps')).toBeVisible({ timeout: 60_000 });
    await look('shortage decided');
  });
  await step('board decided', async () => {
    await home(page);
    await look('board decided');
  });
  await step('workflow decided', async () => {
    await workflow(page);
    await look('workflow decided');
  });
  if (!REPORT) await holdRoleRow(page, request, browserName, null);
  sweep.finish();
});

test('released', async ({ page, request, browserName }, info) => {
  const sweep = new Sweep(info, ALLOWED);
  const { look, step } = walker(page, browserName, sweep, 'released');
  // The release's packing task reaches the packer.
  await expect
    .poll(async () => (await tasks(request)).items.filter((t) => t.kind === 'packing').length, {
      timeout: 180_000,
    })
    .toBeGreaterThan(0);
  await home(page);
  await look('board released');
  await step('released tab', async () => {
    await page.getByTestId('board-tab-released').click();
    await look('released tab');
  });
  if (!REPORT) await holdTabs(page, browserName);
  await step('packing list', async () => {
    await home(page);
    await page.getByTestId('board-tab-due_now').click();
    await page.locator('a[href*="/releases/"][href*="/packing"]').first().click();
    await expect(page.getByTestId('packing-list')).toBeVisible({ timeout: 60_000 });
    await look('packing list');
  });
  await step('workflow packer', async () => {
    const filter = await workflow(page);
    await filter.getByText(/^Packer · \d+$/).click();
    await look('workflow packer');
    if (PICTURES && browserName === 'chromium') await picture(page, 'released-workflow-packer');
  });
  if (!REPORT) await holdRoleRow(page, request, browserName, 1);
  await step('packing task', async () => {
    const packing = (await tasks(request)).items.find((t) => t.kind === 'packing');
    await page.goto(`${pagePath}#/tasks/${encodeURIComponent(packing!.taskId)}`);
    await expect(page.getByTestId('task-facts')).toBeVisible({ timeout: 60_000 });
    await look('packing task');
  });
  sweep.finish();
});
