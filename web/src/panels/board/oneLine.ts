// Whether a sentence fits on one line of an element, measured in the element's own font and width; and the hooks that
// keep a shorter sentence where a longer one would take a line more than it, of two forms or of a list. The first screen's lines are one line
// each at a desk's width, so a sentence that would wrap there gives way to the words it replaces.
import { useLayoutEffect, useRef, useState, type RefObject } from 'react';

/**
 * A piece of a line to measure, with the weight it is drawn in where that is not the element's own, and the class that
 * gives it its own face where it has one.
 */
export type Measured = { text: string; weight?: number; className?: string };

/**
 * The width a sentence takes in the font of `el`, laid out on one line by the browser itself: a hidden copy is put in
 * the element for the measure and taken out at once. Zero where the page is not laid out (as in the unit tests).
 */
export function textWidth(el: HTMLElement, text: string | Measured[]): number {
  const probe = document.createElement('span');
  probe.setAttribute('aria-hidden', 'true');
  probe.style.cssText =
    'position:absolute;visibility:hidden;white-space:nowrap;left:0;top:0;pointer-events:none';
  if (typeof text === 'string') probe.textContent = text;
  else
    for (const piece of text) {
      // Each piece in its own weight, as the line draws it, so a heavier action is measured as wide as it is drawn.
      const span = document.createElement('span');
      if (piece.className) span.className = piece.className;
      if (piece.weight) span.style.fontWeight = String(piece.weight);
      span.textContent = piece.text;
      probe.appendChild(span);
    }
  el.appendChild(probe);
  const width = probe.getBoundingClientRect().width;
  probe.remove();
  return width;
}

/**
 * How many lines a form takes laid out in the element's room, wrapped at its spaces as the browser wraps it: each word,
 * with the space after it, measured in its own piece's weight and face in one hidden copy, then set word by word.
 */
export function wrappedLines(el: HTMLElement, text: string | Measured[], room: number): number {
  const pieces = typeof text === 'string' ? [{ text }] : text;
  const probe = document.createElement('span');
  probe.setAttribute('aria-hidden', 'true');
  probe.style.cssText =
    'position:absolute;visibility:hidden;white-space:nowrap;left:0;top:0;pointer-events:none';
  const words: { span: HTMLSpanElement; space: boolean }[] = [];
  for (const piece of pieces)
    for (const word of piece.text.split(/(?<= )/)) {
      if (!word) continue;
      const span = document.createElement('span');
      if (piece.className) span.className = piece.className;
      if (piece.weight) span.style.fontWeight = String(piece.weight);
      span.textContent = word;
      probe.appendChild(span);
      words.push({ span, space: word.endsWith(' ') });
    }
  el.appendChild(probe);
  const widths = words.map((w) => w.span.getBoundingClientRect().width);
  probe.remove();
  // Word by word, a word that would pass the room starts a line (its space after it counted too, which can only
  // make the count a line higher, never lower); words joined with no space between them move together.
  let lines = 1;
  let used = 0;
  let run = 0;
  for (let i = 0; i < words.length; i += 1) {
    run += widths[i];
    if (!words[i].space && i < words.length - 1) continue;
    if (used > 0 && used + run > room + 0.5) {
      lines += 1;
      used = 0;
    }
    used += run;
    run = 0;
  }
  return lines;
}

/** The width of the line box the element gives its text: its own width less its padding. */
function roomOf(el: HTMLElement): number {
  const style = getComputedStyle(el);
  return el.clientWidth - (parseFloat(style.paddingLeft) || 0) - (parseFloat(style.paddingRight) || 0);
}

/**
 * Of two sentences for one place, the longer one, unless it would wrap there while the shorter one would not: then
 * the shorter one. Measured again whenever the element's width changes. Where nothing can be measured (no layout),
 * the longer one.
 */
export function useOneLineOr(ref: RefObject<HTMLElement | null>, longer: string, shorter: string): string {
  return useOneLineOf(ref, [longer, shorter]) === 1 ? shorter : longer;
}

/**
 * Of several forms for one place, longest first, the index of the first that keeps to one line there; where none does,
 * the first (or, with `fewestLines`, the first of those that take the fewest lines there, so a form that wraps once
 * more than another gives way to it); the first where nothing can be measured (no layout). Each form is a sentence, or
 * pieces drawn in their own weights. Measured again whenever the element's width or the forms change.
 */
export function useOneLineOf(
  ref: RefObject<HTMLElement | null>,
  forms: (string | Measured[])[],
  { fewestLines = false }: { fewestLines?: boolean } = {},
): number {
  const [chosen, setChosen] = useState(0);
  // Whether the form chosen was measured to fit: only then is a form that still wraps as drawn given up for the next.
  const measuredFit = useRef(false);
  // The forms' words, so a new array of the same forms is not measured again.
  const key = JSON.stringify(forms);
  useLayoutEffect(() => {
    const el = ref.current;
    const all = JSON.parse(key) as (string | Measured[])[];
    measuredFit.current = false;
    if (!el || all.length < 2) {
      setChosen(0);
      return;
    }
    let width = -1;
    const check = () => {
      const room = roomOf(el);
      // Only a change of width is measured again: the line's own height changes as a form is chosen.
      if (room === width) return;
      width = room;
      // No room measured: nothing is laid out, so nothing can be said to wrap.
      if (room <= 0) return setChosen(0);
      // A pixel's slack: an engine may round a width a fraction past the room it then lays the text in.
      const fits = all.findIndex((form) => textWidth(el, form) <= room + 0.5);
      measuredFit.current = fits >= 0;
      if (fits >= 0 || !fewestLines) return setChosen(fits < 0 ? 0 : fits);
      const lines = all.map((form) => wrappedLines(el, form, room));
      setChosen(lines.indexOf(Math.min(...lines)));
    };
    check();
    if (typeof ResizeObserver !== 'function') return;
    const watch = new ResizeObserver(check);
    watch.observe(el);
    return () => watch.disconnect();
  }, [ref, key, fewestLines]);
  const shown = Math.min(chosen, Math.max(forms.length - 1, 0));
  // A form measured to fit that the browser still lays out on two lines (its spacing or rounding differs from the
  // measure's) gives way to the next form, before the page is painted.
  useLayoutEffect(() => {
    const el = ref.current;
    if (!el || !measuredFit.current || shown >= forms.length - 1) return;
    if (drawnLines(el) > 1) setChosen(shown + 1);
  }, [ref, shown, forms.length, key]);
  return shown;
}

/** How many lines the element's text takes as drawn; 1 where nothing is laid out. */
function drawnLines(el: HTMLElement): number {
  if (typeof document.createRange !== 'function') return 1;
  const range = document.createRange();
  range.selectNodeContents(el);
  if (typeof range.getClientRects !== 'function') return 1;
  // Boxes on one line may start a pixel or two apart (a heavier piece, a nested element): a new line starts lower.
  const tops = Array.from(range.getClientRects())
    .filter((r) => r.width > 0)
    .map((r) => r.top)
    .sort((a, b) => a - b);
  let lines = tops.length ? 1 : 0;
  for (let i = 1; i < tops.length; i += 1) if (tops[i] - tops[i - 1] > 4) lines += 1;
  return Math.max(lines, 1);
}
