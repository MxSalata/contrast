/**
 * The tour's content: an app writes its chapters as data (one file, say `src/app/tour.ts`), each chapter holding
 * steps, each step naming the `data-kit-tour` target on the page it is about and the words its card says. A route is one
 * way through the chapters (a quick tour, every screen): each step lists the routes it belongs to. Targets are names the
 * screens carry, never positions on the page. Nothing here knows about any one app.
 */

import type { ComponentType } from 'react';

/** An action a step invites: the control's `data-kit-tour-action`, and the chip's words (at most 8). */
export interface TourAction {
  action: string;
  text: string;
}

/**
 * A line a card offers under its words: a short sentence and a button that presses a control of the page (by CSS
 * selector), shown only while that control is on the page and can be pressed, wherever it is drawn (folded away in a
 * menu, say). The card itself changes nothing: the page's own control does what it always does.
 */
export interface StepOffer {
  /** At most WORD_BUDGET.offer words. */
  say: string;
  /** The button's words: the control's own name. */
  text: string;
  /** The control the button presses. */
  press: string;
}

/**
 * What a card may say besides its words, for a step that asks something of the reader. Each is optional, and a role's
 * words or a page's words (`at`) that give one replace the step's own.
 */
export interface StepAsk {
  /**
   * The step asks the reader for an act that is still to do: the card is marked "Your turn" and its forward button says
   * that it skips the step. `true` holds until other words take its place (the app's role changes once the act is
   * done); `'press'` holds until the control named by `press` is pressed.
   */
  turn?: boolean | 'press';
  /** The control the act is a press of: CSS selectors tried in order, the first on the page carries the halo. */
  press?: string[];
  /** The section (its `data-kit-tour` name) the card stands above instead of the step's target while these words hold. */
  near?: string;
  /** A line the card offers under its words while these words hold. */
  offer?: StepOffer;
  /** The card's second line: what happens next, at most WORD_BUDGET.next words ("Next presses ..."). */
  next?: string;
  /** The press Next makes for the reader, shown before it is made; the reader's own press of it counts the same. */
  nextPress?: StepNextPress;
  /**
   * The forward button waits (it cannot be pressed) while these words hold: the page is still reading or working out
   * what the step is about, and the card says so. It is never pressed for the reader: the reader goes on once it can.
   */
  wait?: boolean;
}

/**
 * A press Next makes for the reader, of a control that only reads or moves (never one that writes: the tour's
 * `writes`). Next shows it first (a pointer from Next to the control, or under reduced motion a short caption), then
 * clicks the control; the tour then goes on to the next step, once the page has moved there. A press of the same control
 * by the reader while the step is up does the same. The next card starts with what was pressed, and by whom.
 */
export interface StepNextPress {
  /** The control, CSS selectors tried in order: the first on the page that can be pressed. */
  control: string[];
  /** The control's name, as the page shows it: "Why not?". */
  name: string;
  /** Words after the name, read from the page at the press (" on Lakeview Supermarket's order"); "" for none. */
  of?: (control: HTMLElement) => string;
  /**
   * A section (CSS selector) that shows the press is already made (the window it opens, open): then Next goes on
   * without a press, and the card's second line says `doneNext` instead.
   */
  done?: string;
  doneNext?: string;
  /**
   * The press opens a panel that offers the card its dock (a dialog): while the card stands in a panel's dock, the press
   * is made, and Next goes on without it. Left out, a dock the step's own section offers (a window) says nothing of it.
   */
  opensDock?: boolean;
  /**
   * The press is made by the forward button only: its control is not marked for the reader, and the reader's own press
   * of it is not the step's (a press that puts a panel away, as a review's Discard, leaves the reader on the step).
   */
  forwardOnly?: boolean;
}

/** The card's "Under the hood": one line on what runs the step, and one link where it can be seen. */
export interface StepHood {
  /** At most WORD_BUDGET.hood words. */
  say: string;
  link?: { text: string; href: string; newTab?: boolean };
}

/** What a floating card stands beside, inside the step's target: an element by its `data-kit-tour` name, or its ancestor. */
export interface StepPoint {
  name: string;
  /** A CSS selector of the ancestor to point at instead (`tr`: the row that holds the named control). */
  up?: string;
}

/**
 * What a role reads instead of a step's own words, within the same word budgets: nothing tells someone to do what their
 * role cannot. `tryIt: null` drops the step's try-it for that role; left out, the step's own try-it stays.
 */
export interface RoleWords extends StepAsk {
  say: string;
  title?: string;
  detail?: string;
  tryIt?: TourAction | null;
  /** The words instead while the reader is on one of these pages (the provider's `location`), over the ones above. */
  at?: Record<string, Partial<Omit<RoleWords, 'at'>>>;
}

export interface TourStep extends StepAsk {
  /** Unique within its chapter; the step's path is `<chapter id>/<step id>`. */
  id: string;
  /** At most 9 words. */
  title: string;
  /** At most 25 words. */
  say: string;
  /** For the expert, at most 40 words: shown under the step's words, smaller. */
  detail?: string;
  /** The `data-kit-tour` name of the section the step shows. The card is placed just before it. */
  target: string;
  /** The page the step is on, when the tour spans pages: the provider's `navigate` is called with it. */
  page?: string;
  /**
   * Other pages the step also stands on: opened on one of them it stays there, and a person who goes there from `page`
   * is not taken back. The app opens the step again (the store's `resume`) when the element carrying its target moves.
   */
  alsoOn?: string[];
  /**
   * The control (its `data-kit-tour` name) that opens the step's section. When the section is not on the page a moment
   * after the step's page is shown, the tour presses it once, so a step reached by Back shows its section as it did
   * when it was reached by Next.
   */
  open?: string;
  /** Where the card sits instead while the step invites a press: just above that control, when the section is long. */
  nearTry?: string;
  tryIt?: TourAction;
  chip?: TourAction;
  /**
   * Where the card stands. `beside`: a bubble floating beside what it names (the target, or `point`), on the first side
   * with room (right, left, below, above), clear of the numbered marks and of any `[data-kit-tour-keep-clear]` section
   * other than its own. Left out: in the page's flow just above its section, as wide as a bubble.
   */
  place?: 'beside';
  /** What a bubble stands beside and rings, inside the target, where that is not the whole target. */
  point?: StepPoint;
  /**
   * The sections the card's words number "(1)", "(2)" ... by their `data-kit-tour` names, in order: each is marked on the
   * page with its number, and each number in the words is a button that brings its section into view.
   */
  marks?: string[];
  /** Under the hood: what runs the step, shown folded under the words. */
  hood?: StepHood;
  /** Drawn under the card's first line: a line the app works out from what the page holds (null draws nothing). */
  aside?: ComponentType;
  /** The routes the step belongs to (route ids). */
  routes: string[];
  /** The words instead, for a role (`TourProvider`'s `role`). */
  forRole?: Record<string, RoleWords>;
  /** The words instead while the reader is on one of these pages, over the step's own or its role's. */
  at?: Record<string, Partial<Omit<RoleWords, 'at'>>>;
}

export interface TourChapter {
  id: string;
  /** In sentence case. */
  title: string;
  /** The group the chapter is listed under in the chapter picker; chapters without one are listed first. */
  group?: string;
  steps: TourStep[];
}

/** One way through the chapters, as the welcome offers it. */
export interface TourRoute {
  id: string;
  /** The welcome's name for it: "Quick tour". */
  label: string;
  /** The step card's overline: "Quick tour" (defaults to the label). */
  overline?: string;
  /**
   * The card's one line above its title, with `{n}` and `{m}` for the step and the route's number of steps: "Quick
   * tour: step {n} of {m}". Given, it stands in place of the overline and the separate "Step n of m", and the step is
   * announced by it.
   */
  stepLine?: string;
  /** False: the welcome names the route's steps without the reading time worked out from their words. */
  estimate?: boolean;
  /** One sentence under the label in the welcome; the step count and minutes are added. */
  blurb?: string;
  /** The finish card's one sentence on what the route showed. */
  finish: string;
  /** The finish card's sentence instead, for a role (`TourProvider`'s `role`). */
  finishForRole?: Record<string, string>;
}

export interface TourDefinition {
  chapters: TourChapter[];
  routes: TourRoute[];
  /**
   * The controls that write (CSS selectors: a decision, a release, a receipt): the tour never presses them for the
   * reader, whatever a step names.
   */
  writes?: string[];
  /** Leaves a step out of every route (content not ready, a recording that lacks it). Default: every step is in. */
  enabled?: (chapter: TourChapter, step: TourStep) => boolean;
}

/** A tour with its routes worked out: what the controller and the UI take. */
export interface Tour extends TourDefinition {
  /** Each route's step paths, in order: the chapters' order, each chapter's steps on the route. */
  order: Record<string, string[]>;
}

/** A step's path, as the routes and the stored progress name it: `basics/intro`. */
export const pathOf = (chapter: TourChapter, step: TourStep) => `${chapter.id}/${step.id}`;

/** The chapter id of a step path. */
export const chapterOf = (path: string) => path.split('/')[0];

/**
 * Checks a definition and works out its routes. Throws on what would break a tour at run time: no routes, a duplicate
 * chapter or step id, a step on a route that is not defined, a route with no steps.
 */
export function defineTour(def: TourDefinition): Tour {
  if (def.routes.length === 0) throw new Error('A tour needs at least one route');
  const routeIds = new Set(def.routes.map((r) => r.id));
  if (routeIds.size !== def.routes.length) throw new Error('Route ids must be unique');
  const chapterIds = new Set<string>();
  for (const c of def.chapters) {
    if (chapterIds.has(c.id) || c.id.includes('/')) throw new Error(`Bad or duplicate chapter id: ${c.id}`);
    chapterIds.add(c.id);
    const stepIds = new Set<string>();
    for (const s of c.steps) {
      if (stepIds.has(s.id) || s.id.includes('/'))
        throw new Error(`Bad or duplicate step id: ${c.id}/${s.id}`);
      stepIds.add(s.id);
      for (const r of s.routes)
        if (!routeIds.has(r)) throw new Error(`Unknown route ${r} on ${c.id}/${s.id}`);
    }
  }
  const enabled = def.enabled ?? (() => true);
  const order: Record<string, string[]> = {};
  for (const r of def.routes) {
    order[r.id] = def.chapters.flatMap((c) =>
      c.steps.filter((s) => enabled(c, s) && s.routes.includes(r.id)).map((s) => pathOf(c, s)),
    );
    if (order[r.id].length === 0) throw new Error(`Route ${r.id} has no steps`);
  }
  return { ...def, order };
}

export function chapterById(tour: TourDefinition, id: string | null | undefined): TourChapter | undefined {
  return tour.chapters.find((c) => c.id === id);
}

/** The chapter and step a path names. */
export function stepAt(
  tour: TourDefinition,
  path: string | null | undefined,
): { chapter: TourChapter; step: TourStep } | undefined {
  if (!path) return undefined;
  const [c, s] = path.split('/');
  const chapter = chapterById(tour, c);
  const step = chapter?.steps.find((x) => x.id === s);
  return chapter && step ? { chapter, step } : undefined;
}

export function routeById(tour: TourDefinition, id: string): TourRoute | undefined {
  return tour.routes.find((r) => r.id === id);
}

/** The route's own line for step n of m, when it gives one (`stepLine`). */
export function stepLineOf(route: TourRoute | undefined, n: number, m: number): string | null {
  return route?.stepLine ? route.stepLine.replaceAll('{n}', String(n)).replaceAll('{m}', String(m)) : null;
}

/** The finish card's sentence as this role reads it. */
export function finishFor(route: TourRoute | undefined, role: string | undefined): string | undefined {
  return (role ? route?.finishForRole?.[role] : undefined) ?? route?.finish;
}

/**
 * The step as this role reads it, on this page: the role's words over the step's own (its try-it dropped when they say
 * so), then the page's words (`at`) over those.
 */
export function stepForRole(step: TourStep, role: string | undefined, page?: string): TourStep {
  const words = role ? step.forRole?.[role] : undefined;
  const over = (base: TourStep, w: Partial<RoleWords>): TourStep => {
    const { tryIt, ...rest } = w;
    return { ...base, ...rest, tryIt: tryIt === null ? undefined : (tryIt ?? base.tryIt) };
  };
  const read = words ? over(step, words) : step;
  const there = page === undefined ? undefined : read.at?.[page];
  return there ? over(read, there) : read;
}

/** What a card's forward button says: passing a step whose act is still to do is named for what it is. */
export function forwardLabel(last: boolean, turn: boolean): string {
  if (last) return turn ? 'End the tour here' : 'Finish';
  return turn ? 'Skip this step' : 'Next';
}

/** A waiting step's second line once it has waited its longest: what its forward button does now. */
export function waitedOutLine(last: boolean): string {
  return last ? 'End the tour here closes it without waiting.' : 'Skip this step goes on without waiting.';
}

/** A card's words counted: a mark's number, "(1)", is a button to its section, not a word. */
export const wordCount = (s: string) => s.split(/\s+/).filter((w) => w && !/^\(\d\)$/.test(w)).length;

/** The word budgets a step's words keep to (the README's "what to test" checks them). */
export const WORD_BUDGET = { title: 9, say: 25, detail: 40, chip: 8, offer: 15, next: 12, hood: 25 } as const;

/**
 * A route's length in minutes, as the welcome says it: the words of its steps' titles and `say` read at 200 words a
 * minute, plus 10 s a step and 20 s a step that invites an action, rounded up to a whole minute.
 */
export function tourMinutes(tour: Tour, routeId: string): number {
  const seconds = (tour.order[routeId] ?? []).reduce((sum, path) => {
    const s = stepAt(tour, path)!.step;
    return sum + ((wordCount(s.title) + wordCount(s.say)) / 200) * 60 + 10 + (s.tryIt ? 20 : 0);
  }, 0);
  return Math.max(1, Math.ceil(seconds / 60));
}
