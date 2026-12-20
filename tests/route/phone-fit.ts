import { mkdirSync, writeFileSync } from 'node:fs';
import { join } from 'node:path';
import { expect, type Page, type TestInfo } from '@playwright/test';

// The page on a phone: the measure run inside the page, and the helpers of the walk in phone-fit.spec.ts. A phone's
// screen is taken as the document's client width (so a classic scroll bar counts) and 640 px high, a phone's visible
// height under its toolbars.

/** The four phone widths every state is measured at. */
export const WIDTHS = [320, 360, 390, 430] as const;
export const PHONE_HEIGHT = 640;

/**
 * What the measure finds:
 * PAGE      the page itself scrolls sideways;
 * PAST-EDGE an element with text, or a control, crosses the screen's left or right edge;
 * CLIPPED   a box that hides its overflow (hidden or clip) holds more than it shows, in either direction;
 * SCROLLS   a box scrolls sideways without the line that says so directly before it;
 * COVERED   something else lies over the centre of a control;
 * SHORT     a control that a finger presses is under 44 px high;
 * UNREACHED a dialog's last control cannot be brought into view on a 640 px screen.
 */
export type Kind = 'PAGE' | 'PAST-EDGE' | 'CLIPPED' | 'SCROLLS' | 'COVERED' | 'SHORT' | 'UNREACHED';
export interface Fault {
  kind: Kind;
  /** The element: its test id, or its own class names after the nearest test id above it. */
  el: string;
  text: string;
  /** The figures: "344 in 254", "302..363 of 320", "28 px high". */
  measure: string;
  /** The ellipsis on purpose: the element's whole text is its accessible name or title. */
  named?: boolean;
}

/** A fault that is known and left, with the reason it is left. */
export interface Allowed {
  kind: Kind;
  el: RegExp;
  state?: RegExp;
  /** Only in this engine. */
  engine?: string;
  /** At most this many pixels past its box, for a fault that is allowed only while it stays that small. */
  within?: number;
  reason: string;
}

/** Controls a finger presses on these pages: under 44 px high they fail. */
export const FINGER = [
  '[data-testid="tasks-filter"] .mantine-SegmentedControl-label',
  '.board-tabs [role="tab"]',
  '.board-fold-content .mantine-Button-root',
  '[data-testid="shortage-jumps"] a',
  '[data-testid="header-more"]',
  '[data-testid="workflow-entry"]',
  '[data-testid="board-search"]',
  '[data-testid="board-state-filter"]',
] as const;

interface MeasureArgs {
  tol: number;
  finger: readonly string[];
}

/** Runs inside the page; it must hold everything it uses. */
function measureInPage({ tol, finger }: MeasureArgs): Fault[] {
  const doc = document.documentElement;
  const W = doc.clientWidth;
  const H = window.innerHeight;
  const out: Fault[] = [];
  const text = (el: Element) =>
    ((el as HTMLElement).innerText ?? el.textContent ?? '').replace(/\s+/g, ' ').trim().slice(0, 80);
  const own = (el: Element) =>
    [...el.classList]
      .filter((c) => !/^m_[0-9a-f]+$/.test(c) && !/^__/.test(c))
      .slice(0, 2)
      .join('.');
  const name = (el: Element): string => {
    const id = el.getAttribute('data-testid');
    if (id) return `[${id}]`;
    const above = el.parentElement?.closest('[data-testid]');
    const cls = own(el);
    const me = `${el.tagName.toLowerCase()}${cls ? '.' + cls : ''}`;
    return above ? `[${above.getAttribute('data-testid')}] ${me}` : me;
  };
  const visuallyHidden = (el: Element, cs: CSSStyleDeclaration, r: DOMRect) =>
    /inset\(50%\)/.test(cs.clipPath) || /rect\(0/.test(cs.clip) || (r.width <= 1 && r.height <= 1);
  // A closed layer or a closed fold: nothing in it is drawn for a reader.
  const closed = (el: Element): boolean => {
    for (let e: Element | null = el; e && e !== document.body; e = e.parentElement) {
      const cs = getComputedStyle(e);
      // A box drawn as its children only has no size of its own and hides nothing.
      if (cs.display === 'contents') continue;
      if (cs.display === 'none' || cs.visibility === 'hidden' || cs.opacity === '0') return true;
      if (e.getAttribute('aria-hidden') === 'true' || e.hasAttribute('inert')) return true;
      // Inside a closed <details> only its summary is drawn. Firefox keeps the hidden part's last layout, and its boxes
      // still report a size, so the fold's state is read rather than the box.
      const fold = e.parentElement;
      if (fold instanceof HTMLDetailsElement && !fold.open && e.tagName !== 'SUMMARY') return true;
      const r = e.getBoundingClientRect();
      if (e !== el && r.height === 0 && /hidden|clip/.test(cs.overflowY + cs.overflowX)) return true;
      if (visuallyHidden(e, cs, r)) return true;
    }
    return false;
  };
  const scrollsSideways = (e: Element) => {
    const cs = getComputedStyle(e);
    return /auto|scroll/.test(cs.overflowX) && e.scrollWidth > e.clientWidth + tol;
  };
  const inSidewaysBox = (el: Element) => {
    for (let e = el.parentElement; e && e !== document.body; e = e.parentElement)
      if (scrollsSideways(e)) return true;
    return false;
  };
  const offScreenDrawer = (el: Element, r: DOMRect) => {
    if (r.right > 0 && r.left < W) return false;
    for (let e: Element | null = el; e; e = e.parentElement)
      if (getComputedStyle(e).transform !== 'none') return true;
    return false;
  };
  const CONTROL = 'button, a[href], input, select, textarea, [role="tab"], [role="radio"], label';
  const isControl = (el: Element) => el.matches(CONTROL);
  const ownText = (el: Element) =>
    [...el.childNodes].some((n) => n.nodeType === Node.TEXT_NODE && (n.textContent ?? '').trim());

  if (doc.scrollWidth > W + tol)
    out.push({ kind: 'PAGE', el: 'html', text: '', measure: `${doc.scrollWidth} in ${W}` });

  // An open dialog, sheet or tour card: only what is in it can be pressed.
  const layers = [
    ...document.querySelectorAll('[role="dialog"], [aria-modal="true"], [data-testid="kit-tour-overlay"]'),
  ].filter((e) => !closed(e) && e.getBoundingClientRect().width > 0);
  const top = [
    ...document.querySelectorAll(
      '[role="dialog"], [aria-modal="true"], section[aria-label="Tour"], [role="region"][aria-label="Tour"]',
    ),
  ].filter((e) => !closed(e));
  // Sticky and fixed bars: a control under one at this scroll is left out of (e).
  const bars = [...document.querySelectorAll('body *')].filter((e) =>
    /sticky|fixed/.test(getComputedStyle(e).position),
  );

  for (const el of document.querySelectorAll('body *')) {
    if (el instanceof SVGElement && !(el instanceof SVGSVGElement)) continue;
    const r = el.getBoundingClientRect();
    if (r.width === 0 || r.height === 0) continue;
    const cs = getComputedStyle(el);
    const tag = el.tagName.toLowerCase();
    let isClosed: boolean | null = null;
    const shut = () => (isClosed ??= closed(el));

    // (b) past the screen's edge.
    if (
      (r.left < -tol || r.right > W + tol) &&
      (isControl(el) || ownText(el)) &&
      !shut() &&
      !inSidewaysBox(el) &&
      !offScreenDrawer(el, r)
    )
      out.push({
        kind: 'PAST-EDGE',
        el: name(el),
        text: text(el),
        measure: `${Math.round(r.left)}..${Math.round(r.right)} of ${W}`,
      });

    // (c) a box that hides what it holds.
    if (
      (/hidden|clip/.test(cs.overflowX) || /hidden|clip/.test(cs.overflowY)) &&
      !/^(input|textarea|select|img|svg|video|canvas|iframe)$/.test(tag) &&
      el.clientWidth > 0
    ) {
      const dx = /hidden|clip/.test(cs.overflowX) ? el.scrollWidth - el.clientWidth : 0;
      const dy = /hidden|clip/.test(cs.overflowY) ? el.scrollHeight - el.clientHeight : 0;
      if ((dx > tol || dy > tol) && text(el) && !shut()) {
        const whole = (el.textContent ?? '').replace(/\s+/g, ' ').trim();
        const named =
          !!whole &&
          [
            el.getAttribute('aria-label'),
            el.getAttribute('title'),
            el.closest('[aria-label]')?.getAttribute('aria-label'),
          ].some((n) => (n ?? '').replace(/\s+/g, ' ').trim().includes(whole));
        out.push({
          kind: 'CLIPPED',
          el: name(el),
          text: text(el),
          measure:
            dx > tol
              ? `${el.scrollWidth} in ${el.clientWidth}`
              : `${el.scrollHeight} high in ${el.clientHeight}`,
          named,
        });
      }
    }

    // (d) a sideways scroll without its cue.
    if (el !== document.body && scrollsSideways(el) && !shut()) {
      const cue = el.previousElementSibling;
      const shown =
        !!cue &&
        cue.matches('[data-testid="scroll-cue"]') &&
        cue.getBoundingClientRect().height > 0 &&
        !closed(cue);
      if (!shown)
        out.push({
          kind: 'SCROLLS',
          el: name(el),
          text: text(el).slice(0, 40),
          measure: `${el.scrollWidth} in ${el.clientWidth}`,
        });
    }

    // (e) covered, and (f) too short for a finger.
    if (isControl(el) && !shut() && !(tag === 'input' && (cs.opacity === '0' || r.width <= 2))) {
      if (finger.some((f) => el.matches(f)) && r.height < 44 - tol)
        out.push({ kind: 'SHORT', el: name(el), text: text(el), measure: `${Math.round(r.height)} px high` });
      if (layers.length && !top.some((t) => t.contains(el))) continue;
      const rects = tag === 'a' ? [...el.getClientRects()] : [r];
      for (const b of rects) {
        const x = b.left + b.width / 2;
        const y = b.top + b.height / 2;
        if (x < 0 || x >= W || y < 0 || y >= H || b.width < 1 || b.height < 1) continue;
        const under = bars.some((bar) => {
          if (bar.contains(el)) return false;
          const q = bar.getBoundingClientRect();
          return x >= q.left && x <= q.right && y >= q.top && y <= q.bottom;
        });
        if (under) continue;
        // A control scrolled or clipped out of a box above it is not in view to be covered.
        let outside = false;
        for (let e = el.parentElement; e && e !== document.body && !outside; e = e.parentElement) {
          const o = getComputedStyle(e);
          if (o.overflowX === 'visible' && o.overflowY === 'visible') continue;
          const q = e.getBoundingClientRect();
          outside = x < q.left || x > q.right || y < q.top || y > q.bottom;
        }
        if (outside) continue;
        const hit = document.elementFromPoint(x, y);
        if (!hit || hit === el || el.contains(hit) || hit.contains(el)) continue;
        // A label's own input and the input's label are one control.
        if (el instanceof HTMLLabelElement && el.control && (hit === el.control || el.control.contains(hit)))
          continue;
        if (
          el instanceof HTMLInputElement &&
          [...(el.labels ?? [])].some((l) => l === hit || l.contains(hit))
        )
          continue;
        out.push({
          kind: 'COVERED',
          el: name(el),
          text: text(el),
          measure: `by ${name(hit)} at ${Math.round(x)},${Math.round(y)}`,
        });
        break;
      }
    }
  }
  const seen = new Set<string>();
  return out.filter((f) => {
    const k = `${f.kind} ${f.el} ${f.measure}`;
    if (seen.has(k)) return false;
    seen.add(k);
    return true;
  });
}

/** The faults on the page as it stands. */
export async function measure(page: Page, browserName: string): Promise<Fault[]> {
  return page.evaluate(measureInPage, { tol: browserName === 'webkit' ? 2 : 1, finger: FINGER });
}

/** Waits until no transition or finite animation is running (a fold is never measured half open). */
export async function settle(page: Page): Promise<void> {
  await page
    .waitForFunction(
      () =>
        document.getAnimations().every((a) => {
          const t = a.effect?.getComputedTiming();
          return a.playState !== 'running' || !t || t.iterations === Infinity;
        }),
      undefined,
      { timeout: 5_000 },
    )
    .catch(() => undefined);
  // A button waiting for its answer hides its words under its loader on purpose: the page is measured once it has its
  // answer (a release's review, say, opened by the tour's Next).
  await page
    .waitForFunction(() => !document.querySelector('button[data-loading]'), undefined, { timeout: 15_000 })
    .catch(() => undefined);
  await page.evaluate(
    () => new Promise<void>((done) => requestAnimationFrame(() => requestAnimationFrame(() => done()))),
  );
}

/** The schemes a width is measured in: light at every width, and dark at 320 and 390 (a scheme moves no box). */
export function schemesAt(width: number): ('light' | 'dark')[] {
  return width === 320 || width === 390 ? ['light', 'dark'] : ['light'];
}

export interface Where {
  test: string;
  engine: string;
  state: string;
  width: number;
  scheme: string;
  /** A second measure of the same state: its last control scrolled into view, or the root's text at 125%. */
  pass?: string;
}
export type Found = Fault & Where & { allowed?: string };

/**
 * The faults of one walk. In report mode (PHONE_FIT_REPORT=1) every fault is written to report.json with a picture,
 * and nothing fails; otherwise every fault not allowed fails the test at its end.
 */
export class Sweep {
  readonly report = process.env.PHONE_FIT_REPORT === '1';
  readonly found: Found[] = [];
  readonly unreached: string[] = [];
  readonly notes: unknown[] = [];
  private shots = 0;
  constructor(
    private readonly info: TestInfo,
    private readonly allowed: Allowed[],
  ) {}

  private dir(): string {
    const root = process.env.CONTRAST_ROUTE_OUTPUT || this.info.outputDir;
    const d = join(root, 'phone-fit');
    mkdirSync(join(d, 'pictures'), { recursive: true });
    return d;
  }

  async add(page: Page, where: Where, faults: Fault[]): Promise<void> {
    let fresh = false;
    for (const f of faults) {
      const a = this.allowed.find(
        (x) =>
          x.kind === f.kind &&
          x.el.test(f.el) &&
          (!x.state || x.state.test(where.state)) &&
          (!x.engine || x.engine === where.engine) &&
          (x.within === undefined || overBy(f.measure) <= x.within),
      );
      const ellipsis = f.kind === 'CLIPPED' && f.named && !!a;
      this.found.push({
        ...where,
        ...f,
        allowed: a
          ? `${a.reason}${ellipsis ? '; named whole' : ''}`
          : undefined,
      });
      if (!a) fresh = true;
    }
    this.write();
    if (fresh && this.report && this.shots < 400) {
      this.shots += 1;
      const file =
        `${where.engine}-${where.test}-${where.state}-${where.width}-${where.scheme}${where.pass ? '-' + where.pass : ''}.png`.replace(
          /[^a-zA-Z0-9.-]+/g,
          '-',
        );
      await page.screenshot({ path: join(this.dir(), 'pictures', file) }).catch(() => undefined);
    }
  }

  /** A state the walk could not reach: in report mode written down, otherwise a failure. */
  missed(state: string, error: unknown): void {
    this.unreached.push(`${state}: ${String(error).split('\n')[0]}`);
    this.write();
  }

  /** In report mode, the report so far: written after each state, so a walk cut short still leaves its list. */
  write(): void {
    if (this.report || process.env.PHONE_FIT_PICTURES === '1')
      writeFileSync(
        join(this.dir(), `report-${this.info.project.name}-${this.info.title}.json`),
        JSON.stringify(
          {
            project: this.info.project.name,
            test: this.info.title,
            unreached: this.unreached,
            notes: this.notes,
            faults: this.found,
          },
          null,
          1,
        ),
      );
  }

  finish(): void {
    const open = this.found.filter((f) => !f.allowed);
    if (this.report) {
      this.write();
      return;
    }
    const lines = open.map(
      (f) =>
        `${f.state} ${f.width} ${f.scheme}${f.pass ? ' ' + f.pass : ''}: ${f.kind} ${f.el} ${f.measure} (${f.text})`,
    );
    expect(this.unreached, 'every state of the walk is reached').toEqual([]);
    expect(
      [...new Set(lines)],
      'nothing on a phone is wider than the screen, cut off, covered or scrolled without its cue',
    ).toEqual([]);
  }
}

/** How far a fault's figures run past the box: "344 in 324" is 20. */
function overBy(measure: string): number {
  const m = /^(\d+)(?: high)? in (\d+)/.exec(measure);
  if (m) return Number(m[1]) - Number(m[2]);
  // Past the edge, "25..365 of 320" is 45: the further of its two sides past the screen.
  const e = /^(-?\d+)\.\.(-?\d+) of (\d+)/.exec(measure);
  return e ? Math.max(Number(e[2]) - Number(e[3]), -Number(e[1])) : Number.POSITIVE_INFINITY;
}
