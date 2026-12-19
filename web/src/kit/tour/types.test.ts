import { describe, expect, it } from 'vitest';
import { EVERY_STATE, roleOf, TOUR, TOUR_ROUTE } from '@/tour';
import { TEST_TOUR as T } from './fixtures';
import {
  defineTour,
  forwardLabel,
  stepAt,
  stepForRole,
  tourMinutes,
  WORD_BUDGET,
  wordCount,
  type TourDefinition,
  type TourStep,
} from './types';

const one = (more: Partial<TourDefinition> = {}): TourDefinition => ({
  routes: [{ id: 'r', label: 'R', finish: 'Done.' }],
  chapters: [{ id: 'c', title: 'C', steps: [{ id: 's', target: 't', title: 'T', say: 'S', routes: ['r'] }] }],
  ...more,
});

describe('defineTour', () => {
  it('works out each route in chapter order', () => {
    expect(T.order).toEqual({
      quick: ['a/one', 'b/one', 'b/two'],
      all: ['a/one', 'a/two', 'b/one', 'b/two', 'c/one'],
    });
  });

  it('refuses what would break a tour at run time', () => {
    expect(() => defineTour(one({ routes: [] }))).toThrow(/at least one route/);
    const step = { id: 's', target: 't', title: 'T', say: 'S', routes: ['r'] };
    expect(() => defineTour(one({ chapters: [{ id: 'c', title: 'C', steps: [step, step] }] }))).toThrow(
      /duplicate/,
    );
    expect(() =>
      defineTour(one({ chapters: [{ id: 'c', title: 'C', steps: [{ ...step, routes: ['x'] }] }] })),
    ).toThrow(/Unknown route/);
    expect(() =>
      defineTour(one({ routes: [...one().routes, { id: 'empty', label: 'E', finish: '.' }] })),
    ).toThrow(/no steps/);
  });

  it('leaves out a step its enabled rule turns off', () => {
    const t = defineTour({ ...T, enabled: (c, s) => !(c.id === 'b' && s.id === 'two') });
    expect(t.order.quick).toEqual(['a/one', 'b/one']);
  });
});

describe('stepForRole', () => {
  it("gives a role its own words and drops the try-it when they say so; other roles read the step's", () => {
    const step = stepAt(T, 'b/one')!.step;
    expect(stepForRole(step, 'viewer')).toMatchObject({ say: 'You may look, not press.', tryIt: undefined });
    expect(stepForRole(step, 'viewer').title).toBe('B one');
    expect(stepForRole(step, 'editor')).toBe(step);
    expect(stepForRole(step, undefined)).toBe(step);
  });
});

describe('tourMinutes', () => {
  it('rounds the reading time and the pauses up to whole minutes', () => {
    expect(tourMinutes(T, 'quick')).toBe(1);
    expect(tourMinutes(T, 'all')).toBe(2);
  });
});

describe("Contrast's tour", () => {
  it('takes its route through the seven steps in order and keeps to the word budgets', () => {
    expect(TOUR.order[TOUR_ROUTE]).toEqual(
      ['board', 'why-not', 'options', 'decide', 'release', 'approve', 'receipt'].map((id) => `route/${id}`),
    );
    for (const c of TOUR.chapters)
      for (const s of c.steps) {
        const variants = [s, ...Object.values(s.forRole ?? {})];
        for (const v of variants) {
          expect(wordCount(v.say)).toBeLessThanOrEqual(WORD_BUDGET.say);
          if (v.title) expect(wordCount(v.title)).toBeLessThanOrEqual(WORD_BUDGET.title);
          if (v.detail) expect(wordCount(v.detail)).toBeLessThanOrEqual(WORD_BUDGET.detail);
        }
        if (s.tryIt) expect(wordCount(s.tryIt.text)).toBeLessThanOrEqual(WORD_BUDGET.chip);
      }
  });
});

describe('what a card asks, by role and by page', () => {
  const step = {
    id: 's',
    target: 't',
    title: 'T',
    say: 'Press it.',
    routes: ['r'],
    turn: true as const,
    press: ['#it'],
    at: { '/there': { say: 'Press it there.', near: 'there' } },
    forRole: {
      done: { say: 'It is done.', turn: false, press: undefined, at: undefined },
      viewer: { say: 'Someone else presses it.', turn: false, at: { '/there': { say: 'Not yours there.' } } },
    },
  };

  it("reads the step's own words and asks with no role and no page", () => {
    expect(stepForRole(step, undefined)).toMatchObject({ say: 'Press it.', turn: true, press: ['#it'] });
    expect(stepForRole(step, undefined).near).toBeUndefined();
  });

  it("lays a page's words over the step's, and a role's page words over the role's", () => {
    expect(stepForRole(step, undefined, '/there')).toMatchObject({
      say: 'Press it there.',
      near: 'there',
      turn: true,
      press: ['#it'],
    });
    expect(stepForRole(step, undefined, '/elsewhere').say).toBe('Press it.');
    expect(stepForRole(step, 'viewer', '/there')).toMatchObject({ say: 'Not yours there.', turn: false });
    expect(stepForRole(step, 'viewer', '/there').near).toBeUndefined();
  });

  it("drops the step's ask and its page words where a role's words say so", () => {
    const done = stepForRole(step, 'done', '/there');
    expect(done.say).toBe('It is done.');
    expect([done.turn, done.press, done.near]).toEqual([false, undefined, undefined]);
  });

  it('names the forward button for what pressing it does', () => {
    expect(forwardLabel(false, false)).toBe('Next');
    expect(forwardLabel(false, true)).toBe('Skip this step');
    expect(forwardLabel(true, false)).toBe('Finish');
    expect(forwardLabel(true, true)).toBe('End the tour here');
  });
});

describe("Contrast's tour", () => {
  const steps = () => TOUR.chapters.flatMap((c) => c.steps);
  const roles = (step: TourStep) => [undefined, ...EVERY_STATE.map(roleOf)].map((r) => stepForRole(step, r));
  const pages = (step: TourStep) => [undefined, ...Object.keys(step.at ?? {})];

  it('keeps every line to its budget in every state: line 1 within 25 words, line 2 within 12, the hood within 25', () => {
    for (const step of steps()) {
      expect(step.hood, step.id).toBeDefined();
      expect(wordCount(step.hood!.say), step.id).toBeLessThanOrEqual(WORD_BUDGET.hood);
      for (const read of roles(step)) {
        for (const page of pages(read)) {
          const card = page ? { ...read, ...read.at![page] } : read;
          expect(wordCount(card.say), `${step.id}: ${card.say}`).toBeLessThanOrEqual(WORD_BUDGET.say);
          if (card.next) expect(wordCount(card.next), card.next).toBeLessThanOrEqual(WORD_BUDGET.next);
        }
      }
    }
  });

  it('says on a first visit, in each step, what you see, what happens next and what runs it, word for word', () => {
    const first = steps().map((s) => [s.say, s.next, s.hood?.say, s.hood?.link?.text]);
    expect(first).toEqual([
      [
        'Orders take stock in queue order, due today first. Start here marks the order we follow.',
        'Next opens Why not? on this order.',
        "The queue is planned by Contrast's engine in Python, run inside InterSystems IRIS by Embedded Python (Contrast.Engine).",
        'The API page',
      ],
      [
        'Why this order cannot be packed today: (1) what it needs, (2) what is left at its turn, (3) the shipments on the way, expected, not stock.',
        'Next opens See the shortage.',
        'Built again from the current plan on every open, by Contrast.Evidence and the same engine, never from a stored answer.',
        'The API page',
      ],
      [
        '(1) What each delivery frees and leaves short, (2) the options the rules produce, (3) their pick.',
        'Next moves down to the choice.',
        "Supply Chain Orchestrator runs Contrast's BPL process, Contrast.BP.ShortageAnalysis, on this issue: one scenario per option in its issue analysis.",
        undefined,
      ],
      [
        'Choose a card, then press Decide under the cards. Contrast does not contact the dock or the supplier: that call is yours. Nothing is released.',
        'Your turn: choose a card, then press Decide.',
        "The decision is a real InterSystems Workflow task, sent by Contrast.BP.ShortageAnalysis. Decide completes it through the product's issue workflow call.",
        'Workflow',
      ],
      [
        'Before anything is reserved: the orders, baskets, units and lots, the short orders left out, and how long this preview holds.',
        "Your turn: press Review today's release.",
        "The preview runs the engine's release check under the workspace lock. Nothing is reserved until you release.",
        undefined,
      ],
      [
        'Releasing reserves the lots once and asks Supply Chain Orchestrator for a packing task; then its Packing list is here to print.',
        'Your turn: press the Release button.',
        "One transaction writes the release and its reserved lots (Contrast.Release). Then Contrast's packing process sends the packing task to the product's Workflow.",
        'Workflow',
      ],
      [
        'A shipment of candy canes is expected today. To record that it came, press See the shortage.',
        'Your turn: press See the shortage.',
        'Contrast records the receipt and plans again with the same engine (Contrast.Release).',
        undefined,
      ],
    ]);
    // Each "(n)" of a first line is one of its step's marks.
    for (const s of steps()) {
      const numbers = [...s.say.matchAll(/\((\d)\)/g)].map((m) => Number(m[1]));
      expect(
        numbers.every((n) => n <= (s.marks?.length ?? 0)),
        s.id,
      ).toBe(true);
    }
  });

  it('keeps the bubble beside what it names on the board, and the cards over the shortage view in the flow above it', () => {
    expect(steps().map((s) => s.place ?? 'above')).toEqual([
      'beside',
      'beside',
      'above',
      'above',
      'beside',
      'beside',
      'beside',
    ]);
  });
});
