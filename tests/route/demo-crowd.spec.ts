import { test, expect, type Browser, type Locator, type Page } from '@playwright/test';
import { existsSync, readFileSync } from 'node:fs';
import { OPEN_TO_ANALYSE } from './page-words';

// Eight visitors opening the demo at the same moment, more than the analyses a start lets run ahead
// (CONTRAST_MAX_ANALYSES_AHEAD): some of their workspaces are made with no analysis started, because the instance has
// no room for it then. Every one of them still meets the act the rules recommend on the board's first card within 90
// seconds of the page's address, with nothing pressed: the board asks for the analysis by itself, and says "Working
// out the advice." while it waits. Each visitor is a browser of its own, sent from an address of its own
// (X-Forwarded-For, as the demo's edge writes it). Skipped unless the start is a demo start whose limit of analyses
// ahead is 1 to 7, so that eight arriving at once go past it.

const pagePath = process.env.CONTRAST_PAGE_PATH || '/contrast/';
const VISITORS = 8;
const ACT_WITHIN = 90_000;
const CANDY_CANES = 'PART001';
const LINE = `[data-testid^="shortage-line-se-"][data-testid*="-${CANDY_CANES}-"]`;
/** The board's words in place of "Open to analyse." once it has asked for the analysis itself. */
const WORKING_OUT_ADVICE = 'Working out the advice.';

// This start's limit of analyses started ahead.
function ahead(): number {
  const own = Number(process.env.CONTRAST_MAX_ANALYSES_AHEAD || 0);
  if (own > 0) return own;
  const file = process.env.CONTRAST_FIXTURE_VISITORS;
  if (!file || !existsSync(file)) return 0;
  return Number(JSON.parse(readFileSync(file, 'utf8')).analysesAhead || 0);
}

interface Seen {
  visitor: number;
  address: string;
  headlineMs: number | null;
  actMs: number | null;
  openToAnalyse: boolean;
  workingOut: boolean;
  texts: { ms: number; text: string }[];
}

// Opens the page as one visitor and reads the candy canes' line every 500 ms until it leads with the act, or the bound
// passes. Nothing on the page is pressed.
async function visit(browser: Browser, baseURL: string | undefined, n: number, address: string): Promise<Seen> {
  const context = await browser.newContext({ baseURL, viewport: { width: 1280, height: 800 }, extraHTTPHeaders: { 'X-Forwarded-For': address } });
  const page: Page = await context.newPage();
  const line: Locator = page.getByRole('region', { name: 'Shortages' }).locator(LINE).first();
  const seen: Seen = { visitor: n, address, headlineMs: null, actMs: null, openToAnalyse: false, workingOut: false, texts: [] };
  const started = Date.now();
  try {
    expect((await page.goto(pagePath))?.status(), 'the page answers 200').toBe(200);
    while (Date.now() - started <= ACT_WITHIN) {
      const text = ((await line.textContent({ timeout: 1_000 }).catch(() => '')) ?? '').trim();
      const ms = Date.now() - started;
      if (text && seen.headlineMs === null) seen.headlineMs = ms;
      if (text && seen.texts[seen.texts.length - 1]?.text !== text) seen.texts.push({ ms, text });
      if (text.includes(OPEN_TO_ANALYSE)) seen.openToAnalyse = true;
      if (text.includes(WORKING_OUT_ADVICE)) seen.workingOut = true;
      if ((await line.getAttribute('data-act', { timeout: 1_000 }).catch(() => null)) === 'first') {
        seen.actMs = Date.now() - started;
        break;
      }
      await page.waitForTimeout(500);
    }
  } finally {
    await context.close();
  }
  return seen;
}

test('eight visitors arriving at once all meet the act on the first card within 90 seconds, with nothing pressed', async ({ browser, baseURL }, testInfo) => {
  test.skip(testInfo.project.name !== 'desktop', 'Checked once, at desktop width in Chromium.');
  const limit = ahead();
  test.skip(limit < 1 || limit >= VISITORS, `This start's limit of analyses ahead (${limit}) is not between 1 and ${VISITORS - 1}.`);
  test.setTimeout(ACT_WITHIN + 120_000);
  // A documentation address of its own for each visitor, apart from the other specs' addresses.
  const base = ((process.pid * 11) % 40) + 200;
  const seen = await Promise.all(Array.from({ length: VISITORS }, (_, i) => visit(browser, baseURL, i + 1, `203.0.113.${base + i}`)));
  for (const s of seen)
    console.log(
      `visitor ${s.visitor} (${s.address}): first text ${s.headlineMs} ms, act ${s.actMs} ms, ` +
        `"${OPEN_TO_ANALYSE}" ${s.openToAnalyse}, "${WORKING_OUT_ADVICE}" ${s.workingOut}; ` +
        `last: ${s.texts[s.texts.length - 1]?.text ?? ''}`,
    );
  await testInfo.attach('visitors.json', { body: JSON.stringify({ limit, seen }, null, 1), contentType: 'application/json' });
  // How many visitors the board asked for: a start quiet enough to give every visitor its analysis ahead passes with
  // none, and this says so beside the result.
  const asked = seen.filter((s) => s.workingOut).length;
  console.log(`visitors that read "${WORKING_OUT_ADVICE}": ${asked} of ${VISITORS}`);
  testInfo.annotations.push({ type: 'asked by the board', description: `${asked} of ${VISITORS} visitors read "${WORKING_OUT_ADVICE}"` });
  expect(
    seen.filter((s) => s.actMs === null).map((s) => `visitor ${s.visitor}: ${s.texts[s.texts.length - 1]?.text ?? 'no text'}`),
    `every visitor meets the act within ${ACT_WITHIN / 1000} s`,
  ).toEqual([]);
});
