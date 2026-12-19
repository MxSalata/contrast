import { test, expect, type Page } from '@playwright/test';
import { randomUUID } from 'node:crypto';
import { inflateSync } from 'node:zlib';

// The packing list on paper, through the real gateway: the browser's own PDF of the print, as A4 and as Letter, ends
// on a page that holds text, and no page of it is empty. Under the print styles only the sheet is drawn: the header
// with its second line, the foot, the bar of the ticked orders, the tour and whatever the page keeps in the document
// beside its root take no room, and nothing lies below the sheet's last line. Chromium makes the PDF, at desktop width.
// On a start that already holds a release it prints that release's list and changes nothing. On a start with none it
// releases today's orders due now as the page's Release region does (a preview, then the release), prints their list,
// and at its end puts the workspace back to its first start, so the start is left as it was found.

const pagePath = process.env.CONTRAST_PAGE_PATH || '/contrast/';
const api = (route: string) => `${pagePath}api/v1${route}`;

/** Whether the workspace holds a release that has not been cancelled. */
async function holdsARelease(page: Page) {
  const answer = await page.request.get(api('/releases'));
  expect(answer.status(), 'GET /releases answers 200').toBe(200);
  return ((await answer.json()).items as { state: string }[]).some((release) => release.state === 'released');
}

/** Today's orders due now released, by the two calls the page's Release region makes. */
async function releaseDueNow(page: Page) {
  const preview = await page.request.post(api('/releases/preview'), {
    headers: { 'X-Contrast-Request': '1' },
    data: { selection: 'due_now' },
  });
  expect(preview.status(), 'the preview of the release').toBe(200);
  const approved = await page.request.post(api('/releases'), {
    headers: { 'X-Contrast-Request': '1', 'Idempotency-Key': randomUUID() },
    data: { previewToken: (await preview.json()).previewToken },
  });
  expect(approved.status(), 'the release is approved').toBe(201);
}

/** The workspace put back to its first start. */
async function resetTheWorkspace(page: Page) {
  const now = await page.request.get(api('/workspace'));
  expect(now.status(), 'GET /workspace answers 200').toBe(200);
  const generation = (await now.json()).context.generation as number;
  const reset = await page.request.post(api('/workspace/reset'), {
    headers: { 'X-Contrast-Request': '1', 'X-Contrast-Generation': String(generation), 'Idempotency-Key': randomUUID() },
    data: {},
  });
  expect(reset.status(), 'the reset answers 200').toBe(200);
}

/**
 * How many times each page of a PDF shows text, in the pages' order: the document's objects are read as written, the
 * pages found from the root of the page tree, and each page's content streams inflated and searched for the two
 * operators that show text (Tj and TJ).
 */
function textShownPerPage(pdf: Buffer): number[] {
  const file = pdf.toString('latin1');
  const objects = new Map<number, string>();
  for (const found of file.matchAll(/(\d+) 0 obj\b([\s\S]*?)endobj/g)) objects.set(Number(found[1]), found[2]);
  const pagesUnder = (id: number): number[] => {
    const body = objects.get(id);
    if (!body) return [];
    if (/\/Type\s*\/Page(?![a-zA-Z])/.test(body)) return [id];
    const kids = /\/Kids\s*\[([^\]]*)\]/.exec(body);
    return kids ? [...kids[1].matchAll(/(\d+) 0 R/g)].flatMap((kid) => pagesUnder(Number(kid[1]))) : [];
  };
  const root = [...objects].find(([, body]) => /\/Type\s*\/Pages(?![a-zA-Z])/.test(body) && !/\/Parent/.test(body));
  return (root ? pagesUnder(root[0]) : []).map((id) => {
    const contents = /\/Contents\s*\[?\s*((?:\d+ 0 R\s*)+)/.exec(objects.get(id)!);
    let operators = '';
    for (const ref of contents ? contents[1].matchAll(/(\d+) 0 R/g) : []) {
      const body = objects.get(Number(ref[1])) ?? '';
      const stream = /stream\r?\n([\s\S]*?)\r?\nendstream/.exec(body);
      if (!stream) continue;
      const bytes = Buffer.from(stream[1], 'latin1');
      operators += /FlateDecode/.test(body) ? inflateSync(bytes).toString('latin1') : bytes.toString('latin1');
    }
    return (operators.match(/T[jJ]\b/g) ?? []).length;
  });
}

test('prints the packing list as A4 and as Letter with text on its last page and no empty page', async ({
  page,
  browserName,
}, testInfo) => {
  test.skip(
    browserName !== 'chromium' || /phone/.test(testInfo.project.name),
    "The browser's own PDF of the print is Chromium's, at desktop width.",
  );
  test.setTimeout(240_000);
  await page.goto(pagePath);
  await expect(page.getByTestId('board-summary')).toBeVisible({ timeout: 120_000 });
  const made = !(await holdsARelease(page));
  try {
    if (made) {
      await releaseDueNow(page);
      await page.reload();
      await expect(page.getByTestId('board-summary')).toBeVisible({ timeout: 120_000 });
    }
    await printsThePackingList(page);
  } finally {
    if (made) await resetTheWorkspace(page);
  }
  if (made) expect(await holdsARelease(page), 'after the reset the start holds no release').toBe(false);
});

async function printsThePackingList(page: Page) {
  const link = page.locator('[data-kit-tour="release"] [data-testid$="-packing-list"]').first();
  await expect(link, 'the release with its packing list').toBeVisible({ timeout: 60_000 });
  await link.click();
  await expect(page.getByTestId('packing-list')).toBeVisible({ timeout: 60_000 });
  await expect(page.getByTestId('packing-footer')).toBeAttached({ timeout: 60_000 });
  await expect(page).toHaveURL(/#\/releases\/[^/]+\/packing$/);

  for (const format of ['A4', 'Letter'] as const) {
    const shown = textShownPerPage(await page.pdf({ format, printBackground: true }));
    expect(shown.length, `the ${format} print has pages`).toBeGreaterThan(0);
    expect(shown[shown.length - 1], `the last page of the ${format} print holds text`).toBeGreaterThan(0);
    expect(
      shown.map((n, i) => (n === 0 ? i + 1 : 0)).filter(Boolean),
      `pages of the ${format} print with no text`,
    ).toEqual([]);
  }

  // Under the print styles only the sheet is drawn, and the document ends where the sheet ends.
  await page.emulateMedia({ media: 'print' });
  const paper = await page.evaluate(() => {
    const drawn = (selector: string) =>
      [...document.querySelectorAll(selector)].filter((el) => {
        const box = el.getBoundingClientRect();
        return getComputedStyle(el).display !== 'none' && box.width > 0 && box.height > 0;
      }).length;
    const sheet = document.querySelector('.packing-sheet')!.getBoundingClientRect();
    return {
      header: drawn('.app-header'),
      secondLine: drawn('.app-limits'),
      foot: drawn('.app-footer, .app-reach'),
      bar: drawn('.selection-bar, .selection-slot'),
      tour: drawn('.kit-tour-host, .kit-tour-phone-bar, .kit-tour-card, .kit-tour-overlay'),
      controls: drawn('.packing-noprint'),
      besideRoot: [...document.body.children].filter(
        (el) => el.id !== 'root' && getComputedStyle(el).display !== 'none',
      ).length,
      below: Math.round(document.documentElement.scrollHeight - (sheet.bottom + window.scrollY)),
      rootMinHeight: getComputedStyle(document.getElementById('root')!).minHeight,
    };
  });
  expect(paper).toEqual({
    header: 0,
    secondLine: 0,
    foot: 0,
    bar: 0,
    tour: 0,
    controls: 0,
    besideRoot: 0,
    below: 0,
    rootMinHeight: '0px',
  });
}
