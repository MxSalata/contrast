import { readFileSync } from 'node:fs';
import { join } from 'node:path';
import { render, screen, within } from '@testing-library/react';
import { afterEach, describe, expect, it, vi } from 'vitest';
import { App } from '@/App';
import { createQueryClient } from '@/api/hooks';
import * as W from '@/api/words';
import { mockApi } from '@/devmock/testing';
import { STATE_PALETTE } from '@/kit/theme';
import { stateWords } from './stateWords';
import { whyNotName } from './words';

/**
 * The board's look: each state in its one colour wherever it is named (the due boxes, the orders line, the sentence of
 * every open order, the Released tab's count, the badges, the banner), "Why not?" as a button of the question's colour
 * with the question's mark, and no hover explanation on the board in the browser's own title.
 */

afterEach(() => {
  vi.restoreAllMocks();
  window.location.hash = '';
  localStorage.clear();
});

function renderPage({ later = false } = {}) {
  const mock = mockApi();
  document.documentElement.lang = 'en-GB';
  window.scrollTo = () => {};
  if (later) localStorage.setItem('contrast.board.selectedOrder', 'an-earlier-visit');
  render(<App client={createQueryClient()} />);
  return mock;
}

const STATES = ['ready', 'short', 'no_lasting_stock', 'released'] as const;
const css = (file: string) => readFileSync(join(process.cwd(), 'src', file), 'utf8');

describe('the states named in a sentence', () => {
  it('colours each non-zero state phrase and leaves the words exactly as they were', () => {
    const sentences = [
      W.dueNowLine({ ready: 94, open: 97, short: 3, noLastingStock: 0, released: 0 }),
      W.dueNowLine({ ready: 3, open: 3, short: 0, noLastingStock: 0, released: 94 }),
      W.summaryLine({ openOrders: 504, ready: 178, short: 144, noLastingStock: 182, released: 0 }),
    ];
    const { container } = render(
      <>
        {sentences.map((s) => (
          <p key={s}>{stateWords(s)}</p>
        ))}
      </>,
    );
    const lines = [...container.querySelectorAll('p')];
    lines.forEach((p, i) => expect(p.textContent).toBe(sentences[i]));
    const marked = (p: Element) =>
      [...p.querySelectorAll('.state-word')].map((s) => [s.getAttribute('data-state'), s.textContent]);
    expect(marked(lines[0])).toEqual([
      ['ready', '94 of 97 orders ready to pack'],
      ['short', '3 short'],
    ]);
    // "none short" and a count of nought keep the sentence's own colour: nothing there is good or needs attention.
    expect(marked(lines[1])).toEqual([
      ['released', '94 of 97 orders released'],
      ['ready', '3 ready to release'],
    ]);
    expect(marked(lines[2])).toEqual([
      ['ready', '178 ready'],
      ['short', '144 short'],
      ['no_lasting_stock', '182 whose stock expires too soon'],
    ]);
  });
});

describe('the board in its colours', () => {
  it('names every state of a due box in its state, with its icon and its words', async () => {
    renderPage();
    const box = await screen.findByTestId('due-card-later', {}, { timeout: 20_000 });
    const pills = [...box.querySelectorAll('.board-card-state')];
    expect(pills.map((p) => p.getAttribute('data-state'))).toEqual(['ready', 'short', 'no_lasting_stock']);
    for (const p of pills) expect(p.querySelector('svg')).not.toBeNull();
    expect(pills.map((p) => p.textContent)).toEqual([
      'ready',
      '88 short · ',
      '192 whose stock expires too soon · ',
    ]);
    const now = screen.getByTestId('due-card-due_now');
    expect([...now.querySelectorAll('.board-card-state')].map((p) => p.getAttribute('data-state'))).toEqual([
      'ready',
      'short',
    ]);
  });

  it('colours the headline, the sentence of every open order and the Released tab only where it counts a state', async () => {
    renderPage();
    const line = await screen.findByTestId('board-due-now', {}, { timeout: 20_000 });
    // The headline keeps the page's own colour: only its short orders wear their state, after the state's icon, and
    // every figure stands in a span of its own.
    expect([...line.querySelectorAll('.state-word')].map((s) => s.getAttribute('data-state'))).toEqual([
      'short',
    ]);
    expect(line.querySelector('.state-word svg')).not.toBeNull();
    expect([...line.querySelectorAll('.headline-num')].map((s) => s.textContent)).toEqual(['94', '97', '3']);
    expect(line).toHaveTextContent('Due now: 94 of 97 orders ready to pack, 3 short.');
    expect(
      [...screen.getByTestId('board-summary').querySelectorAll('.state-word')].map((s) =>
        s.getAttribute('data-state'),
      ),
    ).toEqual(['ready', 'short', 'no_lasting_stock']);
    // Nothing is released yet: the Released tab's nought keeps the tabs' own colour, as do the due groups' counts.
    expect(document.querySelectorAll('.board-tab-count[data-state]')).toHaveLength(0);
  });

  it('draws "Why not?" as a button of the question with its mark, and the sentence that points at it with the same mark', async () => {
    renderPage({ later: true });
    const region = await screen.findByRole('region', { name: 'Orders' }, { timeout: 20_000 });
    const button = await within(region).findByTestId('why-not-93', {}, { timeout: 20_000 });
    expect(button).toHaveClass('board-why-not');
    // Its name begins with its visible words, then says whose order it is and its place, and on the start order that it
    // is the one to start at, as long as "Start here" is drawn beside the store.
    const started = button.closest('tr')!.querySelector('[data-testid="start-here"][data-shown]') !== null;
    expect(button).toHaveAccessibleName(whyNotName('Lakeview Supermarket', 93, started));
    expect(button).toHaveAccessibleName(/^Why not\? Lakeview Supermarket, queue 93/);
    expect(button).toHaveTextContent(/^Why not\?$/);
    expect(button.querySelector('.app-question-mark')).not.toBeNull();
    expect(screen.getByTestId('evidence-none')).toHaveTextContent(W.EVIDENCE_NONE_SELECTED);
    // The words "Why not?" in that sentence take the question's colour too, by style only: the sentence is unchanged.
    const named = screen.getByTestId('evidence-none').querySelectorAll('.question-word');
    expect([...named].map((e) => e.textContent)).toEqual([W.WHY_NOT]);
    // The two marks are one rule of the style sheet: the disc of the question's colour.
    const app = css('app.css');
    expect(app).toMatch(
      /\.app-question-mark,\s*\[data-testid='evidence-none'\] > \.mantine-Text-root::before \{[^}]*background: var\(--kit-state-question-bg\)/,
    );
    expect(app).toMatch(/\.question-word \{[^}]*color: var\(--kit-state-question-text\)/);
  });

  it("carries no explanation in the browser's own title anywhere on the board", async () => {
    renderPage();
    const region = await screen.findByRole('region', { name: 'Orders' }, { timeout: 20_000 });
    await within(region).findByTestId('order-row-93', {}, { timeout: 20_000 });
    expect([...region.querySelectorAll('[title]')].map((e) => e.outerHTML.slice(0, 80))).toEqual([]);
  });
});

describe('the style sheets', () => {
  it("give each state the kit's tokens of its own name and no other colour", () => {
    const board = css('panels/board/board.css');
    for (const state of STATES) {
      expect(STATE_PALETTE[state]).toBeDefined();
      const rule = new RegExp(`\\[data-state='${state}'\\] \\{([^}]*)\\}`).exec(board)?.[1] ?? '';
      for (const part of ['fg', 'bg', 'bd', 'text'])
        expect(rule).toContain(`--state-${part}: var(--kit-state-${state}-${part});`);
    }
    // The state pill takes the state's colours, not a Mantine colour of its own.
    expect(board).toMatch(/\.state-badge\[data-state\] \{[^}]*background: var\(--state-bg\)/);
  });

  it("gives a due box's state its colour as text, with no fill of its own", () => {
    const board = css('panels/board/board.css');
    expect(board).toMatch(/\n\.board-card-state \{[^}]*color: var\(--state-text, inherit\);/);
    expect(board).not.toMatch(/\n\.board-card-state \{[^}]*background/);
  });
});

describe('the figures of a due box', () => {
  it("puts each state's count in a span of its own, leaving the state's words as they were", async () => {
    renderPage();
    const box = await screen.findByTestId('due-card-later', {}, { timeout: 20_000 });
    const states = [...box.querySelectorAll<HTMLElement>('.board-card-states > .board-card-state')];
    expect(states.length).toBeGreaterThan(0);
    for (const s of states) {
      const counts = [...s.querySelectorAll('.board-card-count')];
      expect(counts).toHaveLength(1);
      const figure = Number(counts[0].textContent!.replace(/,/g, ''));
      const words = W.cardStates[s.dataset.state as keyof typeof W.cardStates](figure);
      // The count is the words' own figure, and the words stay whole: "88 short · ".
      expect(words.startsWith(counts[0].textContent!)).toBe(true);
      expect(s.textContent).toBe(`${words} · `);
    }
    // The ready count and what it is out of stand in one span, so the line breaks only before the state.
    const ratio = within(box).getByTestId('due-card-later-headline').querySelector('.board-card-ratio');
    expect(ratio).not.toBeNull();
    expect([...ratio!.querySelectorAll('.board-card-num')]).toHaveLength(2);
    expect(ratio!.textContent).toMatch(/^\d[\d,]* of \d[\d,]*$/);
  });
});
