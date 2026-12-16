// The states named in a sentence of the board ("Due now: 94 of 97 orders ready to pack, 3 short."), each phrase in its
// state's colour. The words stay exactly as the sentence gives them; a count of nought keeps the sentence's own colour,
// since nothing in it is good or needs attention. The page's headline is the first of those sentences, set large.
import type { ReactNode } from 'react';
import type { OrderState } from '@/api/types';

const N = '(?:\\d[\\d,]*)';
const PHRASES: [OrderState, string][] = [
  ['no_lasting_stock', `${N} whose stock expires too soon`],
  ['released', `${N}(?: of ${N})?(?: more)?(?: orders)? released`],
  ['ready', `${N}(?: of ${N} orders)? ready(?: to (?:pack|release))?`],
  ['short', `${N} short`],
];
const FIND = new RegExp(PHRASES.map(([, p]) => `(${p})`).join('|'), 'g');

/** The sentence with each non-zero state phrase in a span of its state's colour (`data-state`, board.css). */
export function stateWords(sentence: string): ReactNode[] {
  const out: ReactNode[] = [];
  let at = 0;
  for (const m of sentence.matchAll(FIND)) {
    const which = m.slice(1).findIndex((g) => g !== undefined);
    const state = PHRASES[which][0];
    if (/^0\D/.test(m[0])) continue;
    if (m.index > at) out.push(sentence.slice(at, m.index));
    out.push(
      <span key={m.index} className="state-word" data-state={state}>
        {m[0]}
      </span>,
    );
    at = m.index + m[0].length;
  }
  if (at < sentence.length) out.push(sentence.slice(at));
  return out;
}

/** A sentence with every figure in a span of the class given, so a figure can be set larger than its words. */
export function figureSpans(text: string, className: string, key = 'figure'): ReactNode[] {
  return text.split(/(\d[\d,]*)/).map((piece, i) =>
    i % 2 ? (
      <span key={`${key}-${i}`} className={className}>
        {piece}
      </span>
    ) : (
      piece
    ),
  );
}

/**
 * The headline's sentence: every figure in a span of its own (tabular, heavier: `.headline-num`), and only the short
 * orders in their state's colour, after the state's icon. The words stay exactly as the sentence gives them.
 */
export function headlineWords(sentence: string, shortIcon: ReactNode): ReactNode[] {
  const figures = (text: string, key: string) => figureSpans(text, 'headline-num', key);
  const short = new RegExp(`${N} short`).exec(sentence);
  if (!short || /^0\D/.test(short[0])) return figures(sentence, 'all');
  return [
    ...figures(sentence.slice(0, short.index), 'before'),
    <span key="short" className="state-word headline-short" data-state="short">
      {shortIcon}
      {figures(short[0], 'short')}
    </span>,
    ...figures(sentence.slice(short.index + short[0].length), 'after'),
  ];
}

/**
 * A sentence that names "Why not?" with those words in the question's colour, as the button they name is drawn
 * (`.question-word`, app.css). The words stay exactly as the sentence gives them.
 */
export function questionWords(sentence: string, words: string): ReactNode[] {
  const at = sentence.indexOf(words);
  if (at < 0) return [sentence];
  return [
    sentence.slice(0, at),
    <span key="question" className="question-word">
      {words}
    </span>,
    sentence.slice(at + words.length),
  ].filter((part) => part !== '');
}
