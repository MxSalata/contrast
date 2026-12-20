import { randomUUID } from 'node:crypto';
import AxeBuilder from '@axe-core/playwright';
import { test, expect, type Page, type Route, type TestInfo } from '@playwright/test';

// The first screen on a phone, on a real instance through the real gateway.
// - The first card: the headline stands 12 px over the shortage's line, the line under the shortage 4 px under that
//   line and as tall as the lines it draws, and the button 16 px under them; the card holds those parts and gaps and no
//   other room. While the workspace, the board and the shortages are on their way, and while a first start's shortage
//   is checked until its line names its action, the Release card stands where it stands once the action comes (within
//   2 px, measured from the first card's top, in every frame).
// - The due boxes: one under another, full width, each count with its state on one line, every state line one line,
//   nothing past a box's edge, the figures starting at one place, no empty room in a box; with the root's text at 130 %
//   nothing passes its box and the ready state stays whole. axe finds no contrast, name or nesting fault in them.
// - A faint tint of its own state's colour behind each figure that counts a state that needs a look, at a phone's size
//   and at a desk's, with the text at 4.5:1 or more on it, a ready count plain on the card, and no tint under more
//   contrast; at a desk the tint adds no height.
// Run at 320, 360, 390 and 430 by 844, light and dark, in Chromium (`phone`, Pixel 7, a finger), Firefox (a mouse) and
// WebKit (iPhone 14, a finger) (projects of playwright.config.ts), fresh and on the fixture after the release of the
// orders due now; every figure is read from the page. The move test puts the workspace back to its first start before
// each width, as the tour's test does; nothing else on the fixture is changed.

const pagePath = process.env.CONTRAST_PAGE_PATH || '/contrast/';
const WIDTHS = [320, 360, 390, 430] as const;
const HEIGHT = 844;
const SCHEMES = ['light', 'dark'] as const;
const PHONES = ['phone', 'phone-first-screen-firefox', 'phone-first-screen-webkit'];
const START = /\/api\/v1\/workspace$/;
const BOARD = /\/api\/v1\/board(\?|$)/;
const SHORTAGES = /\/api\/v1\/shortages(\?|$)/;

/** The phone tests run in the phone projects; the desk project runs the tint alone. */
const phoneOnly = (info: TestInfo) =>
  test.skip(!PHONES.includes(info.project.name), 'A phone test: it runs in the phone projects.');

/** The page at a size and in a scheme, once the board, the shortage and the line under it have answered. */
async function open(page: Page, width: number, scheme: 'light' | 'dark', height = HEIGHT) {
  await page.setViewportSize({ width, height });
  await page.emulateMedia({ colorScheme: scheme });
  await page.goto(pagePath);
  await expect(page.getByTestId('board-summary')).toBeVisible({ timeout: 90_000 });
  await expect(page.getByTestId('due-card-later')).toBeVisible({ timeout: 60_000 });
  await expect(page.locator('[data-testid="shortages-wait"]')).toHaveCount(0, { timeout: 60_000 });
  // The line under a shortage, where one is drawn, has its figures.
  await expect(page.locator('.app-shortage-trade[data-state="waiting"]')).toHaveCount(0, { timeout: 60_000 });
  await expect(page.locator('.app-release').getByTestId('release-hint').or(page.locator('.app-release .release-line')).first()).toBeVisible();
}

async function shot(page: Page, info: TestInfo, name: string) {
  await page.screenshot({ path: info.outputPath(`${name}.png`) });
}

/** Whether the fixture holds a release of the orders due now (read from the board's answer). */
async function released(page: Page): Promise<boolean> {
  const body = await (await page.request.get('api/v1/board?tab=due_now')).json();
  return body.summary.dueNow.released.orders > 0;
}

type Card = {
  card: { height: number; padding: number };
  head: { top: number; bottom: number; height: number };
  line: { top: number; bottom: number; height: number } | null;
  trade: { top: number; bottom: number; height: number; lineBox: number; lines: number; state: string; form: string } | null;
  button: { top: number; height: number } | null;
  action: string;
};

/** The first card's parts: the headline, the first shortage's line, the line under it and its button. */
async function firstCard(page: Page): Promise<Card> {
  return page.evaluate(() => {
    const box = (e: Element) => {
      const b = e.getBoundingClientRect();
      return { top: b.top, bottom: b.bottom, height: b.height };
    };
    const card = document.querySelector('.app-shortages .app-region')!;
    const cs = getComputedStyle(card);
    const shortage = document.querySelector('.app-shortages .app-shortage');
    const line = shortage?.querySelector('.app-shortage-line') ?? null;
    const trade = shortage?.querySelector('.app-shortage-trade') ?? null;
    const button = shortage?.querySelector('[data-testid="shortage-list-link"]') ?? null;
    let tradeBox: Card['trade'] = null;
    if (trade) {
      const lineBox = parseFloat(getComputedStyle(trade).lineHeight);
      const range = document.createRange();
      range.selectNodeContents(trade);
      const bottoms: number[] = [];
      for (const r of range.getClientRects())
        if (r.height > 0 && !bottoms.some((b) => Math.abs(b - r.bottom) < 3)) bottoms.push(r.bottom);
      tradeBox = {
        ...box(trade),
        lineBox,
        lines: bottoms.length,
        state: (trade as HTMLElement).dataset.state ?? '',
        form: (trade as HTMLElement).dataset.form ?? '',
      };
    }
    return {
      card: {
        height: card.getBoundingClientRect().height,
        padding:
          parseFloat(cs.paddingTop) + parseFloat(cs.paddingBottom) + parseFloat(cs.borderTopWidth) + parseFloat(cs.borderBottomWidth),
      },
      head: box(document.querySelector('.app-headline [data-testid="board-due-now"]')!),
      line: line ? box(line) : null,
      trade: tradeBox,
      button: button ? box(button) : null,
      action: shortage?.querySelector<HTMLElement>('[data-action]')?.dataset.action ?? '',
    };
  });
}

/** The Release card's top, measured from the first card's top (the header above them grows on a phone when its chips come). */
async function releaseFromFirst(page: Page): Promise<number> {
  return page.evaluate(() => {
    const top = (area: string) => document.querySelector(`.${area} > *`)!.getBoundingClientRect().top;
    return top('app-release') - top('app-shortages');
  });
}

/** Puts the workspace back to its first start, as the tour's test does, so its shortage is raised and checked again. */
async function fromTheFirstStart(page: Page) {
  const now = await page.request.get('api/v1/workspace');
  expect(now.status(), 'GET /workspace answers 200').toBe(200);
  const generation = (await now.json()).context.generation as number;
  const reset = await page.request.post('api/v1/workspace/reset', {
    headers: { 'X-Contrast-Request': '1', 'X-Contrast-Generation': String(generation), 'Idempotency-Key': randomUUID() },
    data: {},
  });
  expect(reset.status(), 'the reset answers 200').toBe(200);
}

/** A gate for the answers of one path: the requests wait until it is opened. */
function hold() {
  let open!: () => void;
  const opened = new Promise<void>((done) => {
    open = done;
  });
  return {
    open,
    handler: async (route: Route) => {
      await opened;
      await route.continue().catch(() => undefined);
    },
  };
}

for (const width of WIDTHS)
  test(`headline card at ${width}`, async ({ page }, info) => {
    phoneOnly(info);
    test.setTimeout(240_000);
    for (const scheme of SCHEMES) {
      await open(page, width, scheme);
      const m = await firstCard(page);
      await shot(page, info, `headline-${width}-${scheme}`);
      const at = `${width} ${scheme}`;
      console.log(`first card at ${at}: ${JSON.stringify({ card: m.card.height, action: m.action, trade: m.trade })}`);
      expect(m.line, `a shortage is listed at ${at}`).not.toBeNull();
      const line = m.line!;
      expect(Math.abs(line.top - m.head.bottom - 12), `headline to the shortage's line at ${at}`).toBeLessThanOrEqual(1);
      let above = line.bottom;
      if (m.trade) {
        expect(Math.abs(m.trade.top - line.bottom - 4), `the shortage's line to the line under it at ${at}`).toBeLessThanOrEqual(1);
        // Once the line above names its action, or once it is said in words, its room is the lines it draws: no empty
        // line under it. (While the action is read, its short figures' form keeps the room of the words to come.)
        if (m.trade.state === 'shown' && (m.trade.form === 'words' || m.action === 'shown'))
          expect(
          Math.abs(m.trade.height - m.trade.lines * m.trade.lineBox),
          `the line under the shortage at ${at}: ${m.trade.height} px for ${m.trade.lines} lines of ${m.trade.lineBox}`,
        ).toBeLessThanOrEqual(1);
        above = m.trade.bottom;
      }
      expect(m.button, `the shortage's button at ${at}`).not.toBeNull();
      expect(Math.abs(m.button!.top - above - 16), `the lines to the button at ${at}`).toBeLessThanOrEqual(1);
      // The card holds its parts and those three gaps, and no other room.
      const parts = m.card.padding + m.head.height + 12 + line.height + (m.trade ? 4 + m.trade.height : 0) + 16 + m.button!.height;
      expect(Math.abs(m.card.height - parts), `the card at ${at}: ${m.card.height} against its parts' ${parts}`).toBeLessThanOrEqual(1);
    }
  });

for (const width of WIDTHS)
  test(`release card stays put from the first frame at ${width}`, async ({ page }, info) => {
    phoneOnly(info);
    test.setTimeout(240_000);
    test.skip(await released(page), 'The fresh start is measured: after a release the shortage has no line under it.');
    // Each width meets the shortage as a first start does: checked again ("Checking.") while the page loads.
    await fromTheFirstStart(page);
    await page.setViewportSize({ width, height: HEIGHT });
    // From the moment the shortage's line is drawn, in every frame: the Release card's top from the first card's top,
    // and the line's words, until the line names the action the rules put first.
    await page.addInitScript(() => {
      const tops: number[] = [];
      const lines: string[] = [];
      Object.assign(window, { releaseTops: tops, shortageLines: lines });
      const tick = () => {
        const line = document.querySelector('.app-shortages [data-testid^="shortage-line-"]');
        const first = document.querySelector('.app-shortages > *');
        const release = document.querySelector('.app-release > *');
        if (line && first && release) {
          const top = Math.round((release.getBoundingClientRect().top - first.getBoundingClientRect().top) * 10) / 10;
          if (tops[tops.length - 1] !== top) tops.push(top);
          const text = line.textContent ?? '';
          if (lines[lines.length - 1] !== text) lines.push(text);
        }
        requestAnimationFrame(tick);
      };
      requestAnimationFrame(tick);
    });
    const start = hold();
    const board = hold();
    const shortages = hold();
    await page.route(START, start.handler);
    await page.route(BOARD, board.handler);
    await page.route(SHORTAGES, shortages.handler);
    await page.goto(pagePath);
    const tops: [string, number][] = [];
    await expect(page.getByTestId('page-frame')).toBeVisible();
    tops.push(['the page frame', await releaseFromFirst(page)]);
    start.open();
    await expect(page.getByTestId('board-reading')).toBeVisible({ timeout: 60_000 });
    await expect(page.locator('.app-release').getByTestId('release-hint').or(page.locator('.app-release .release-line')).first()).toBeVisible();
    tops.push(["the board's first frame", await releaseFromFirst(page)]);
    board.open();
    await expect(page.getByTestId('board-summary')).toBeVisible({ timeout: 90_000 });
    await expect(page.getByTestId('shortages-wait')).toBeVisible();
    tops.push(['the board read, the shortages not', await releaseFromFirst(page)]);
    shortages.open();
    await expect(page.getByTestId('shortages-wait')).toHaveCount(0, { timeout: 60_000 });
    await expect(page.locator('.app-shortage-trade[data-state="shown"]').first()).toBeVisible({ timeout: 60_000 });
    tops.push(['the figures', await releaseFromFirst(page)]);
    // The shortage is checked again after the start: the line goes from "Checking." to its action within seconds.
    const named = await expect(page.locator('.app-shortages [data-action="shown"]').first())
      .toBeVisible({ timeout: 30_000 })
      .then(() => true, () => false);
    await page.waitForTimeout(300);
    tops.push([named ? 'the action named' : 'after 30 s', await releaseFromFirst(page)]);
    await shot(page, info, `settled-${width}`);
    const frames = await page.evaluate(() => {
      const w = window as unknown as { releaseTops: number[]; shortageLines: string[] };
      return { tops: w.releaseTops, lines: w.shortageLines };
    });
    info.annotations.push({ type: `the shortage's line at ${width}`, description: frames.lines.join(' | ') });
    const all = [...tops.map(([, t]) => t), ...frames.tops];
    // The room kept is the fresh start's shape on the default reading of the shelf life's last day. On the other
    // reading the figures are a little longer, and the line under the shortage may take one line more than that room.
    const reading = (await (await page.request.get('api/v1/workspace')).json()).rules.shelfLifeLastDay;
    const lineBox = await page.locator('.app-shortage-trade').first().evaluate((e) => parseFloat(getComputedStyle(e).lineHeight));
    expect(
      Math.max(...all) - Math.min(...all),
      `the Release card from the first card's top (${reading}): ${JSON.stringify(tops)}; in each frame from the line: ${frames.tops.join(', ')}; the line: ${frames.lines.join(' | ')}`,
    ).toBeLessThanOrEqual(reading === 'too_soon' ? 2 : lineBox + 2);
  });

type Boxes = {
  list: { left: number; width: number };
  boxes: {
    id: string;
    left: number;
    width: number;
    contentRight: number;
    bottom: number;
    lastBottom: number;
    paddingBottom: number;
    figureLeft: number;
    ratio: { top: number; bottom: number; lines: number } | null;
    state: { top: number; bottom: number; lines: number; word: string } | null;
    parts: { name: string; right: number; lines: number }[];
    scrolls: boolean;
  }[];
  pageScrolls: boolean;
  past: { ours: string[]; others: string[] };
};

/** Each due box: its place, its parts' drawn right edges and line counts, the count and the state beside it. */
async function dueBoxes(page: Page): Promise<Boxes> {
  return page.evaluate(() => {
    const drawn = (e: Element) => {
      const range = document.createRange();
      range.selectNodeContents(e);
      const rects = [...range.getClientRects()].filter((r) => r.width > 0 && r.height > 0);
      const bottoms: number[] = [];
      for (const r of rects) if (!bottoms.some((b) => Math.abs(b - r.bottom) < 3)) bottoms.push(r.bottom);
      return { right: Math.max(e.getBoundingClientRect().left, ...rects.map((r) => r.right)), lines: bottoms.length };
    };
    const list = document.querySelector('.board-cards')!.getBoundingClientRect();
    return {
      list: { left: list.left, width: list.width },
      boxes: [...document.querySelectorAll<HTMLElement>('.board-card')].map((b) => {
        const cs = getComputedStyle(b);
        const box = b.getBoundingClientRect();
        const contentRight = box.right - parseFloat(cs.borderRightWidth) - parseFloat(cs.paddingRight);
        const shown = [
          ...b.querySelectorAll('.board-card-title-short, .board-card-figure, .board-card-bar, .board-card-states > *'),
        ].filter((p) => p.getClientRects().length > 0 && getComputedStyle(p).display !== 'none');
        const ratio = b.querySelector('.board-card-figure .board-card-ratio, .board-card-figure > .board-card-num');
        const state = b.querySelector<HTMLElement>('.board-card-figure > .board-card-state');
        const figure = b.querySelector('.board-card-figure')!;
        return {
          id: b.dataset.testid ?? '',
          left: box.left,
          width: box.width,
          contentRight,
          bottom: box.bottom - parseFloat(cs.borderBottomWidth),
          lastBottom: Math.max(...shown.map((p) => p.getBoundingClientRect().bottom)),
          paddingBottom: parseFloat(cs.paddingBottom),
          figureLeft: drawnLeft(figure),
          ratio: ratio
            ? {
                top: ratio.getBoundingClientRect().top,
                bottom: ratio.getBoundingClientRect().bottom,
                lines: lineCount(ratio),
              }
            : null,
          state: state
            ? {
                top: state.getBoundingClientRect().top,
                bottom: state.getBoundingClientRect().bottom,
                lines: lineCount(state),
                word: state.textContent ?? '',
              }
            : null,
          parts: shown.map((p) => ({ name: `${p.className} ${p.textContent ?? ''}`.trim(), ...drawn(p) })),
          scrolls: b.scrollWidth > b.clientWidth + 1,
        };
      }),
      pageScrolls: document.documentElement.scrollWidth > window.innerWidth + 1,
      past: pastTheEdge(),
    };
    // What passes the screen's right edge, deepest first: all of it in the first card or the due boxes, and the first
    // six elsewhere, to be named beside the result.
    function pastTheEdge() {
      const past = [...document.querySelectorAll<HTMLElement>('body *')]
        .filter((e) => e.getBoundingClientRect().right > window.innerWidth + 1 && e.getClientRects().length > 0)
        .filter((e) => ![...e.children].some((c) => c.getBoundingClientRect().right > window.innerWidth + 1));
      const name = (e: Element) =>
        `${e.tagName.toLowerCase()}.${String(e.className).split(' ').slice(0, 2).join('.')} "${(e.textContent ?? '').slice(0, 30)}"`;
      const ours = (e: Element) => !!e.closest('.board-cards, .app-shortages');
      return { ours: past.filter(ours).map(name), others: past.filter((e) => !ours(e)).slice(0, 6).map(name) };
    }
    // The lines a figure's text is drawn on. A figure mixes sizes on one baseline ("94" and "of" beside it), so a text
    // run starts a new line only where its middle stands apart from the line's by half the height of either.
    function lineCount(e: Element) {
      const range = document.createRange();
      range.selectNodeContents(e);
      const rects = [...range.getClientRects()]
        .filter((r) => r.width > 0 && r.height > 0)
        .sort((a, b) => a.top + a.bottom - b.top - b.bottom);
      const lines: { middle: number; height: number }[] = [];
      for (const r of rects) {
        const middle = (r.top + r.bottom) / 2;
        const last = lines[lines.length - 1];
        if (!last || Math.abs(middle - last.middle) >= Math.min(last.height, r.height) / 2) lines.push({ middle, height: r.height });
      }
      return lines.length;
    }
    function drawnLeft(e: Element) {
      const range = document.createRange();
      range.selectNodeContents(e);
      const rects = [...range.getClientRects()].filter((r) => r.width > 0);
      return Math.min(...rects.map((r) => r.left));
    }
  });
}

/** What every phone width holds of the due boxes. */
function checkBoxes(m: Boxes, at: string, { large = false } = {}) {
  expect(m.boxes.map((b) => b.id), `the three boxes at ${at}`).toEqual(['due-card-due_now', 'due-card-next_7_days', 'due-card-later']);
  // Nothing of the first card or the boxes passes the screen's edge; what else does is named beside the result.
  expect(m.past.ours, `past the screen's edge at ${at}`).toEqual([]);
  if (!large) expect(m.pageScrolls, `the page scrolls sideways at ${at}: ${m.past.others.join('; ')}`).toBe(false);
  else if (m.pageScrolls) {
    const past = m.past.others.join('; ');
    test.info().annotations.push({ type: `the page scrolls sideways at ${at}`, description: past });
    console.log(`the page scrolls sideways at ${at}: ${past}`);
  }
  for (const b of m.boxes) {
    const of = `${b.id} at ${at}`;
    expect(b.scrolls, `${of} scrolls sideways`).toBe(false);
    for (const p of b.parts) expect(p.right, `${of}: "${p.name}" passes the box's edge`).toBeLessThanOrEqual(b.contentRight + 0.5);
    // The count never breaks inside, and the ready or released state is whole: its mark never stands without its word.
    // (Counted from the drawn text: the count and the state are items of a flex row, each one box however it wraps.)
    if (b.ratio) expect(b.ratio.lines, `${of}: the count on one line`).toBe(1);
    if (b.state) expect(b.state.lines, `${of}: the state "${b.state.word}" on one line`).toBe(1);
    if (large) continue;
    // One column, each box the list's whole width.
    expect(Math.abs(b.left - m.list.left), `${of} starts at the list's left`).toBeLessThanOrEqual(1);
    expect(Math.abs(b.width - m.list.width), `${of} takes the list's width`).toBeLessThanOrEqual(1);
    // The count and its state on one line; every state line one line.
    if (b.ratio && b.state)
      expect(
        b.state.top >= b.ratio.top - 2 && b.state.bottom <= b.ratio.bottom + 2,
        `${of}: the state ${JSON.stringify(b.state)} on the count's line ${JSON.stringify(b.ratio)}`,
      ).toBe(true);
    for (const p of b.parts) expect(p.lines, `${of}: "${p.name}" on one line`).toBe(1);
    // No empty room: the box ends under its last line, at its padding.
    expect(b.bottom - b.lastBottom, `${of}: room under its last line`).toBeLessThanOrEqual(b.paddingBottom + 1);
  }
  if (!large) {
    const lefts = m.boxes.map((b) => b.figureLeft);
    expect(Math.max(...lefts) - Math.min(...lefts), `the figures start at one place at ${at}: ${lefts}`).toBeLessThanOrEqual(1);
  }
}

for (const width of WIDTHS)
  test(`due boxes at ${width}`, async ({ page }, info) => {
    phoneOnly(info);
    test.setTimeout(240_000);
    for (const scheme of SCHEMES) {
      await open(page, width, scheme);
      await page.getByTestId('due-card-due_now').scrollIntoViewIfNeeded();
      await shot(page, info, `boxes-${width}-${scheme}`);
      checkBoxes(await dueBoxes(page), `${width} ${scheme}`);
      const axe = await new AxeBuilder({ page })
        .include('.board-cards')
        .withRules(['color-contrast', 'label-content-name-mismatch', 'nested-interactive'])
        .analyze();
      expect(axe.violations.map((v) => `${v.id}: ${v.nodes.map((n) => n.target.join(' ')).join(', ')}`), `axe at ${width} ${scheme}`).toEqual([]);
    }
    // One press on a box shows its group's orders.
    await page.getByTestId('due-card-later').click();
    await expect(page.getByTestId('board-tab-later')).toHaveAttribute('aria-selected', 'true');
    await expect(page.getByTestId('due-card-later')).toHaveAttribute('aria-pressed', 'true');
  });

test('due boxes at 320 with the text at 130 %', async ({ page }, info) => {
  phoneOnly(info);
  test.setTimeout(120_000);
  await open(page, 320, 'light');
  await page.addStyleTag({ content: 'html { font-size: 130% !important; }' });
  await page.getByTestId('due-card-due_now').scrollIntoViewIfNeeded();
  await page.waitForTimeout(300);
  await shot(page, info, 'boxes-320-130');
  checkBoxes(await dueBoxes(page), '320 at 130 %', { large: true });
});

type Tinted = { text: string; state: string; background: string; padding: string; tint: string; contrast: number }[];

/** Each figure that counts a state, its background, its own state's tint (read through a probe) and its contrast on it. */
async function tinted(page: Page): Promise<Tinted> {
  return page.evaluate(() => {
    const figures: [Element, string][] = [];
    const short = document.querySelector('.app-headline .headline-short > .headline-num');
    if (short) figures.push([short, 'short']);
    for (const f of document.querySelectorAll<HTMLElement>('.board-card-figure')) {
      const n = f.dataset.figure === 'released' ? f.querySelector(':scope > .board-card-num') : f.querySelector('.board-card-num:not(.board-card-of)');
      if (n) figures.push([n, f.dataset.figure ?? '']);
    }
    for (const c of document.querySelectorAll('.board-card-state > .board-card-count'))
      figures.push([c, (c.parentElement as HTMLElement).dataset.state ?? '']);
    const probe = document.createElement('div');
    document.body.append(probe);
    const parse = (c: string) => {
      const m = /rgba?\(([\d.]+),\s*([\d.]+),\s*([\d.]+)(?:,\s*([\d.]+))?\)/.exec(c);
      return m ? { rgb: [m[1], m[2], m[3]].map(Number), a: m[4] === undefined ? 1 : Number(m[4]) } : { rgb: [0, 0, 0], a: 0 };
    };
    const lum = (c: number[]) => {
      const lin = (v: number) => (v / 255 <= 0.03928 ? v / 255 / 12.92 : ((v / 255 + 0.055) / 1.055) ** 2.4);
      return 0.2126 * lin(c[0]) + 0.7152 * lin(c[1]) + 0.0722 * lin(c[2]);
    };
    const out = figures.map(([el, state]) => {
      probe.style.background = `var(--kit-state-${state}-tint)`;
      const tint = getComputedStyle(probe).backgroundColor;
      const background = getComputedStyle(el).backgroundColor;
      // What lies under the figure: the first ancestor with a colour of its own.
      let under = 'rgba(0, 0, 0, 0)';
      for (let e = el.parentElement; e && parse(under).a === 0; e = e.parentElement) under = getComputedStyle(e).backgroundColor;
      const u = parse(under);
      const t = parse(background);
      const shown = t.rgb.map((v, i) => t.a * v + (1 - t.a) * u.rgb[i]);
      const [hi, lo] = [lum(parse(getComputedStyle(el).color).rgb), lum(shown)].sort((x, y) => y - x);
      const padding = getComputedStyle(el).paddingInlineStart;
      return { text: el.textContent ?? '', state, background, padding, tint, contrast: (hi + 0.05) / (lo + 0.05) };
    });
    probe.remove();
    return out;
  });
}

const SIZES = [
  { width: 390, height: HEIGHT },
  { width: 1280, height: 800 },
] as const;

for (const size of SIZES)
  test(`tint at ${size.width}`, async ({ page }, info) => {
    test.skip(![...PHONES, 'desktop'].includes(info.project.name), 'Run in the phone projects and at the desk.');
    test.setTimeout(240_000);
    const after = await released(page);
    for (const scheme of SCHEMES) {
      await open(page, size.width, scheme, size.height);
      await shot(page, info, `tint-${size.width}-${scheme}`);
      const figures = await tinted(page);
      // The headline's short count (fresh), each box's ready or released count and each count in the state lines.
      expect(figures.filter((f) => f.state === 'released').length > 0, 'a released count after the release').toBe(after);
      expect(figures.length, `figures at ${size.width} ${scheme}`).toBeGreaterThanOrEqual(after ? 4 : 7);
      expect(figures.some((f) => f.state === 'ready'), `a ready count at ${size.width} ${scheme}`).toBe(true);
      for (const f of figures) {
        const of = `"${f.text}" (${f.state}) at ${size.width} ${scheme}`;
        if (f.state === 'ready') {
          // A ready count stands plain on the card: the tints mark only what needs a look.
          expect(f.background, `${of}: no tint`).toBe('rgba(0, 0, 0, 0)');
          expect(f.padding, `${of}: no room for a tint`).toBe('0px');
          expect(f.contrast, `${of} reads on the card`).toBeGreaterThanOrEqual(4.5);
          continue;
        }
        expect(f.tint, `${of}: the tint is drawn`).not.toBe('rgba(0, 0, 0, 0)');
        expect(f.background, of).toBe(f.tint);
        expect(f.contrast, `${of} reads on its tint`).toBeGreaterThanOrEqual(4.5);
      }
      const axe = await new AxeBuilder({ page })
        .include('.app-headline')
        .include('.board-cards')
        .withRules(['color-contrast'])
        .analyze();
      expect(axe.violations.map((v) => `${v.id}: ${v.nodes.map((n) => n.target.join(' ')).join(', ')}`), `axe at ${size.width} ${scheme}`).toEqual([]);
      if (size.width < 1000) continue;
      // At a desk the headline is one line, and the tint adds no height to a box.
      const head = await page.getByTestId('board-due-now').evaluate((e) => e.getBoundingClientRect().height / parseFloat(getComputedStyle(e).lineHeight));
      expect(head, 'the headline on one line at 1280 by 800').toBeLessThan(1.5);
      const heights = () => page.locator('.board-card').evaluateAll((bs) => bs.map((b) => b.getBoundingClientRect().height));
      const tintedHeights = await heights();
      const plain = await page.addStyleTag({
        content: '.board-card-num, .board-card-count, .headline-num { padding: 0 !important; background: none !important; }',
      });
      const plainHeights = await heights();
      await plain.evaluate((e) => (e as Element).remove());
      for (const [i, h] of tintedHeights.entries())
        expect(Math.abs(h - plainHeights[i]), `box ${i} with and without the tint`).toBeLessThanOrEqual(0.5);
    }
    // Under more contrast the figures stand on the card with no tint, and with no room for one, in both schemes.
    for (const scheme of SCHEMES) {
      await page.emulateMedia({ colorScheme: scheme, contrast: 'more' });
      await page.goto(pagePath);
      await expect(page.getByTestId('due-card-later')).toBeVisible({ timeout: 90_000 });
      await expect(page.locator('html')).toHaveAttribute('data-kit-contrast', 'high');
      await shot(page, info, `tint-${size.width}-${scheme}-more`);
      const figures = await tinted(page);
      expect(figures.length, `figures under more contrast at ${size.width} ${scheme}`).toBeGreaterThanOrEqual(after ? 4 : 7);
      for (const f of figures) {
        const of = `"${f.text}" under more contrast at ${size.width} ${scheme}`;
        expect(f.background, of).toBe('rgba(0, 0, 0, 0)');
        expect(f.padding, `${of}: no room for a tint`).toBe('0px');
      }
    }
  });
