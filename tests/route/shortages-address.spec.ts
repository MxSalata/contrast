import { test, expect, type Page } from '@playwright/test';

// The address that opens on the comparison, /contrast/#/shortages, on a real start. A fresh visitor (a browser of its
// own, with nothing kept from an earlier visit) who opens it lands on the first shortage's own address with the table
// of the two deliveries in view, and Back then leaves the page rather than coming back to the address that led there.
// While the workspace is opened and the shortage list is read, the home page's frame stands, its first card saying what
// is being opened: from the first paint of the page's main region to the table, that region is never empty. A
// workspace with no shortage lands on the board. The workspace of a real start always lists the candy canes'
// shortage, so for that case the list's own answer is read and given to the page with its items taken out.
// Each visitor is sent from an address kept for documentation (X-Forwarded-For, as the demo's edge writes it), so the
// spec holds on a demo start too, where each fresh visitor is given a workspace of its own.

const pagePath = process.env.CONTRAST_PAGE_PATH || '/contrast/';
const ADDRESS = `${pagePath}#/shortages`;
const OPENING_SHORTAGE = 'Opening the shortage.';
const LAND_WITHIN = 120_000;

test.use({ extraHTTPHeaders: { 'X-Forwarded-For': `198.51.100.${200 + (process.pid % 50)}` } });

const escape = (s: string) => s.replace(/[.*+?^${}()|[\]\\]/g, '\\$&');

type Seen = { s: string; at: number; hash: string };

// Records what the main region holds at each change, from its first paint: the frame, the table, or the text it shows.
async function recordMain(page: Page) {
  await page.addInitScript(() => {
    const w = window as unknown as { __seen: { s: string; at: number; hash: string }[]; __entries: number };
    w.__seen = [];
    // How many history entries the visit holds as the page first opens, before the page's own code runs.
    w.__entries = history.length;
    const look = () => {
      const main = document.querySelector('main');
      if (!main) return;
      let s: string;
      if (main.querySelector('[data-testid="compare-table"]')) s = 'table';
      else if (main.querySelector('[data-testid="page-frame"]')) s = 'frame';
      else {
        const text = (main.textContent ?? '').replace(/\s+/g, ' ').trim();
        s = text ? `other: ${text.slice(0, 80)}` : 'empty';
      }
      const last = w.__seen[w.__seen.length - 1];
      if (!last || last.s !== s) w.__seen.push({ s, at: Math.round(performance.now()), hash: location.hash });
    };
    new MutationObserver(look).observe(document, { childList: true, subtree: true, characterData: true });
  });
}

const seen = (page: Page) => page.evaluate(() => (window as unknown as { __seen: Seen[] }).__seen);

async function firstListed(page: Page): Promise<string> {
  const answer = await page.request.get('api/v1/shortages');
  expect(answer.status(), 'GET /shortages answers 200').toBe(200);
  const items: { episodeId: string }[] = (await answer.json()).items;
  expect(items.length, 'the workspace lists a shortage').toBeGreaterThan(0);
  return items[0].episodeId;
}

async function expectLanded(page: Page) {
  const table = page.getByTestId('compare-table');
  await expect(table).toBeVisible({ timeout: LAND_WITHIN });
  const first = await firstListed(page);
  await expect(page).toHaveURL(new RegExp(`#/shortages/${escape(encodeURIComponent(first))}$`));
  // At a desk's size the whole table and Why this order? are on the first screen; on a phone the table is in view.
  const width = page.viewportSize()?.width ?? 0;
  await expect(table).toBeInViewport(width >= 1000 ? { ratio: 1 } : undefined);
  if (width >= 1000) await expect(page.getByRole('button', { name: /^Why this order\?/ }).first()).toBeInViewport();
  return first;
}

function expectNeverEmpty(states: Seen[]) {
  console.log(`main region: ${states.map((x) => `${x.at} ms ${x.hash} ${x.s}`).join(' | ')}`);
  expect(states.length, 'the main region was seen').toBeGreaterThan(0);
  expect(states[0].s, 'the first thing the main region shows is the frame').toBe('frame');
  expect(states.filter((x) => x.s === 'empty'), 'the main region is never empty').toEqual([]);
  expect(states[states.length - 1].s, 'the last thing the main region shows is the table').toBe('table');
}

test("a fresh visitor lands on the first shortage's address with the two deliveries' table in view", async ({ page }) => {
  await recordMain(page);
  const t0 = Date.now();
  expect((await page.goto(ADDRESS))?.status(), 'the page answers 200').toBe(200);
  await expectLanded(page);
  console.log(`landed with the table in view ${Date.now() - t0} ms after the address`);
  expectNeverEmpty(await seen(page));
  // The address replaced itself: the visit holds no more history entries than when the page first opened, so Back
  // leaves the page, never to the address that would open the view again.
  const entries = await page.evaluate(() => ({
    atStart: (window as unknown as { __entries: number }).__entries,
    now: history.length,
  }));
  expect(entries.now, 'the address replaced itself in the history').toBe(entries.atStart);
  await page.goBack();
  expect(page.url()).not.toMatch(/#\/shortages$/);
});

test("while the list is read the frame stands with its first card's line, never an empty view", async ({ page }) => {
  await recordMain(page);
  // The list's answer is held for 4 seconds, so the wait can be looked at.
  await page.route('**/api/v1/shortages*', async (route) => {
    await new Promise((done) => setTimeout(done, 4_000));
    await route.continue();
  });
  expect((await page.goto(ADDRESS))?.status(), 'the page answers 200').toBe(200);
  const line = page.getByTestId('first-shortage-opening');
  await expect(line).toBeVisible({ timeout: LAND_WITHIN });
  await expect(line).toHaveText(OPENING_SHORTAGE);
  await expect(line).toHaveAttribute('role', 'status');
  await expect(page.getByTestId('page-frame')).toBeVisible();
  await expect(page).toHaveURL(/#\/shortages$/);
  await expectLanded(page);
  expectNeverEmpty(await seen(page));
});

test('a workspace with no shortage lands on the board', async ({ page }) => {
  await page.route('**/api/v1/shortages*', async (route) => {
    const answer = await route.fetch();
    const body = await answer.json();
    await route.fulfill({ response: answer, json: { ...body, items: [] } });
  });
  expect((await page.goto(ADDRESS))?.status(), 'the page answers 200').toBe(200);
  // The board's own address: the start order the board then marks by itself is not named in it.
  await expect(page).toHaveURL(/#\/$/, { timeout: LAND_WITHIN });
  await expect(page.getByTestId('board-summary')).toBeVisible({ timeout: LAND_WITHIN });
  await expect(page.getByTestId('compare-table')).toHaveCount(0);
});
