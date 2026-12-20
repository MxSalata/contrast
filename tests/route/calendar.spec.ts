import { test, expect, type Page } from '@playwright/test';

// The calendar beside the board's table, on a real instance through the real gateway, as a person reads it at the
// size under test. It opens with the planning date's column, marked "Today", whole in view, whichever tab is chosen:
// on a computer Due now starts at its first overdue day, and on a phone the planning date comes to the start of the
// strip of days. Each day of the strip writes its count on top of its bar and its date on one line under it, inside
// its own column; the marks above the days have a key that draws each of them; the last line names the keys on a
// computer and says "Tap a day" on a phone. In Mon 14 Dec's map every tile stays inside the map, and every order whose
// tile cuts its store's name short or shows no name is listed by name under the map, where it opens that order's
// explanation as its tile does. It changes nothing on the fixture.

// The page's address on the install route under test (see first-screen.spec.ts).
const pagePath = process.env.CONTRAST_PAGE_PATH || '/contrast/';
const KEYS = 'Left and right move between days. Enter picks a day. Home goes to today.';
const TAP_A_DAY = 'Tap a day to see its orders.';

async function openCalendar(page: Page) {
  await page.goto(pagePath);
  await page.getByRole('button', { name: 'Calendar', exact: true }).click();
  await expect(page.locator('.calendar-day').first()).toBeVisible({ timeout: 60_000 });
}

test('calendar: each day says its count on top of its bar and its date on one line, with a key to the marks', async ({
  page,
}, info) => {
  await openCalendar(page);
  const days = await page.evaluate(() =>
    [...document.querySelectorAll('.calendar-day')]
      .filter((d) => d.querySelector('.calendar-date'))
      .map((d) => {
        const date = d.querySelector('.calendar-date')!;
        const count = d.querySelector('.calendar-count')!;
        const column = d.closest('.calendar-column')!.getBoundingClientRect();
        const bars = [...d.querySelectorAll('.calendar-bars > span')]
          .map((s) => s.getBoundingClientRect())
          .filter((r) => r.height > 0);
        const barTop = Math.min(d.querySelector('.calendar-bars')!.getBoundingClientRect().bottom, ...bars.map((r) => r.top));
        const range = document.createRange();
        range.selectNodeContents(date);
        const tops = new Set([...range.getClientRects()].filter((r) => r.width > 0).map((r) => Math.round(r.top)));
        const box = range.getBoundingClientRect();
        return {
          day: d.getAttribute('aria-label'),
          dateLines: tops.size,
          dateInColumn: box.left >= column.left - 0.5 && box.right <= column.right + 0.5,
          countOnTop: count.getBoundingClientRect().bottom <= barTop + 0.5,
          countIsTheDay: (d.getAttribute('aria-label') ?? '').includes(`: ${count.textContent} order`),
        };
      }),
  );
  expect(days.length).toBeGreaterThan(20);
  for (const d of days)
    expect(d, d.day ?? '').toEqual({ day: d.day, dateLines: 1, dateInColumn: true, countOnTop: true, countIsTheDay: true });

  // The key to the marks above the days: each mark drawn beside its words.
  const key = page.getByTestId('calendar-mark-key');
  await expect(key).toHaveText(
    /^Marks above the days:\s*an undelivered shipment on its expected day\s*carries a short ingredient\s*past its date and not received\s*a line along the top: the board's tab's days$/,
  );
  await expect(key.locator('.calendar-shipment')).toHaveCount(3);
  // The tab's line, drawn as along the top of the tab's columns.
  await expect(key.locator('.calendar-key-tab')).toHaveCSS('box-shadow', /inset$/);
  const drawn = await key.locator('.calendar-shipment').evaluateAll((els) =>
    els.map((el) => {
      const s = getComputedStyle(el);
      return { style: s.borderTopStyle, width: el.getBoundingClientRect().width };
    }),
  );
  expect(drawn.map((d) => d.style)).toEqual(['solid', 'solid', 'dashed']);
  for (const d of drawn) expect(d.width).toBeGreaterThan(10);

  // On a phone, "Tap a day" in the place of the keys; on a computer, the keys.
  const phone = info.project.name === 'phone';
  await expect(page.getByText(phone ? TAP_A_DAY : KEYS, { exact: true })).toBeVisible();
  await expect(page.getByText(phone ? KEYS : TAP_A_DAY, { exact: true })).toHaveCount(0);
});

test("calendar: the picked day's map keeps every tile inside it and lists by name each order whose name it cuts short", async ({
  page,
}) => {
  await openCalendar(page);
  await page.getByRole('button', { name: /^Mon 14 Dec:/ }).first().click();
  const map = page.getByRole('group', { name: 'Orders due Mon 14 Dec, by state' });
  await expect(map).toBeVisible({ timeout: 60_000 });
  // The page's type is in place before anything is measured.
  await page.evaluate(async () => {
    await document.fonts.ready;
  });
  const facts = await map.evaluate((m) => {
    const box = m.getBoundingClientRect();
    const outside = [...m.querySelectorAll('[data-treemap-tile], [data-treemap-heading], button')]
      .map((el) => el.getBoundingClientRect())
      .filter((b) => b.left < box.left - 0.5 || b.right > box.right + 0.5 || b.top < box.top - 0.5 || b.bottom > box.bottom + 0.5);
    const unnamed = [...m.querySelectorAll<HTMLElement>('button.calendar-tile')]
      .filter((t) => {
        const name = t.querySelector<HTMLElement>('.calendar-tile-name')!;
        if (getComputedStyle(name).display === 'none') return true;
        const below = name.getBoundingClientRect().bottom - t.getBoundingClientRect().bottom;
        return name.scrollHeight > name.clientHeight + 1 || name.scrollWidth > name.clientWidth + 1 || below > 0.5;
      })
      .map((t) => t.getAttribute('aria-label'));
    return { outside: outside.length, tiles: m.querySelectorAll('button').length, unnamed };
  });
  expect(facts.outside).toBe(0);
  expect(facts.tiles).toBeGreaterThan(0);
  const listed = page.getByRole('group', { name: 'Tiles too small for their names:' }).getByRole('button');
  // Each order whose name the map does not show whole is listed once, in the map's order, and nothing else is.
  expect(await listed.evaluateAll((bs) => bs.map((b) => b.getAttribute('aria-label')))).toEqual(facts.unnamed);
  if (!facts.unnamed.length) return;
  const first = listed.first();
  const store = (await first.getAttribute('aria-label'))!.split(', ')[0];
  await expect(first).toContainText(store);
  await first.click();
  const dialog = page.getByRole('dialog', { name: new RegExp(`^${store.replace(/[.*+?^${}()|[\]\\]/g, '\\$&')} · queue \\d+ · `) });
  await expect(dialog).toBeVisible({ timeout: 30_000 });
  await dialog.getByRole('button', { name: 'Close', exact: true }).first().click();
  await expect(page.getByRole('dialog')).toHaveCount(0);
});

/** Where the strip of days stands once the calendar has opened: the planning date's column and the first column in view. */
async function stripView(page: Page) {
  const strip = page.locator('.calendar-scroll').first();
  return strip.evaluate((s) => {
    const box = s.getBoundingClientRect();
    const today = s.querySelector('.calendar-column[data-today="true"]');
    const t = today?.getBoundingClientRect();
    const columns = [...s.querySelectorAll('.calendar-column')];
    const first = columns.find((c) => Math.round(c.getBoundingClientRect().left - box.left) >= 0);
    return {
      mark: today?.querySelector('.calendar-mark')?.textContent ?? 'no column marked today',
      today: t ? Math.round(t.left - box.left) : -1,
      whole: !!t && t.left >= box.left - 1 && t.right <= box.right + 1,
      firstIsFirstOverdue: !!first && first === columns.find((c) => c.getAttribute('data-overdue') === 'true'),
      firstAt: first ? Math.round(first.getBoundingClientRect().left - box.left) : -1,
      scrolls: s.scrollWidth > s.clientWidth + 1,
    };
  });
}

test('calendar: Due now opens with Today whole in view, at its first overdue day on a computer and at Today on a phone', async ({
  page,
}) => {
  await openCalendar(page);
  const phone = page.viewportSize()!.width <= 576;
  await expect
    .poll(async () => (await stripView(page)).whole, { message: "the planning date's column is whole in view", timeout: 10_000 })
    .toBe(true);
  const view = await stripView(page);
  expect(view.mark).toBe('Today');
  if (phone) {
    // The overdue days are a scroll to the left; the planning date is at the strip's start.
    expect(view.today).toBe(0);
  } else {
    // The tab's own first day, its first overdue day, is at the start, and Today further along, both in view.
    expect(view.firstIsFirstOverdue).toBe(true);
    expect(view.firstAt).toBe(0);
    expect(view.today).toBeGreaterThan(0);
  }
  await expect(page.locator('.calendar-column[data-today="true"] .calendar-day').first()).toHaveAttribute(
    'aria-label',
    /, today/,
  );
});

test('calendar: opened from the Next 7 days tab, it starts at the planning date, marked Today', async ({ page }) => {
  await page.goto(pagePath);
  await page.getByRole('tab', { name: /^Next 7 days/ }).click();
  await page.getByRole('button', { name: 'Calendar', exact: true }).click();
  await expect(page.locator('.calendar-day').first()).toBeVisible({ timeout: 60_000 });
  // The tab's first day at the start would leave the planning date out of view to its left, so it comes to the start.
  await expect
    .poll(async () => {
      const v = await stripView(page);
      return `${v.mark} at ${v.today}`;
    }, { message: "the planning date's column is at the strip's start", timeout: 10_000 })
    .toBe('Today at 0');
  // At the sizes under test the strip is wider than its box, so it has scrolled to the planning date.
  expect((await stripView(page)).scrolls).toBe(true);
  expect(await page.locator('.calendar-scroll').first().evaluate((s) => s.scrollLeft > 0)).toBe(true);
});

test("calendar: on a phone, the switch brings the calendar into view, its heading in the window with the focus", async ({
  page,
}) => {
  await page.setViewportSize({ width: 390, height: 844 });
  await page.goto(pagePath);
  const calendarSwitch = page.getByRole('button', { name: 'Calendar', exact: true });
  await expect(calendarSwitch).toBeVisible({ timeout: 60_000 });
  await calendarSwitch.click();
  const heading = page.getByRole('heading', { name: 'Order calendar', exact: true });
  await expect(heading).toBeFocused({ timeout: 60_000 });
  // Whole in the window and below the page's sticky header, so the person sees what the switch turned on.
  await expect
    .poll(
      async () =>
        heading.evaluate((h) => {
          const box = h.getBoundingClientRect();
          const header = document.querySelector('.app-header')?.getBoundingClientRect().bottom ?? 0;
          return box.top >= header - 1 && box.bottom <= window.innerHeight + 1;
        }),
      { message: "the calendar's heading is in the window", timeout: 10_000 },
    )
    .toBe(true);
  await expect(page.getByRole('region', { name: 'Order calendar' }).locator('.calendar-day').first()).toBeVisible();
});
