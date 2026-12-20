// Guidance is drawn apart from the warehouse's data: the right column's sentence on how to open "Why not?" is a guide
// note with its label and no card edge, and the page's other guidance takes the same colour by its style sheet.
import { readFileSync } from 'node:fs';
import { join } from 'node:path';
import { render, screen, within } from '@testing-library/react';
import { afterEach, describe, expect, it, vi } from 'vitest';
import * as W from '@/api/words';
import { GuideNote } from '@/GuideNote';
import { GUIDE } from '@/guideWords';
import { renderPage } from '@/test/app';

// jsdom does not scroll, so it has no scrollIntoView for the page to call.
if (!Element.prototype.scrollIntoView) Element.prototype.scrollIntoView = () => {};

afterEach(() => {
  vi.unstubAllGlobals();
  window.location.hash = '';
  localStorage.clear();
});

const sheet = readFileSync(join(process.cwd(), 'src', 'guide.css'), 'utf8');
/** The body of the first rule of the sheet whose selector is exactly the one given. */
const rule = (selector: string) => {
  const at = sheet.indexOf(`\n${selector} {`);
  expect(at, `a rule for ${selector} in guide.css`).toBeGreaterThan(-1);
  return sheet.slice(at, sheet.indexOf('}', at));
};

describe('a guide note', () => {
  it('heads what it holds with the Guide label and its information mark, which a screen reader does not name', () => {
    render(
      <GuideNote testId="note" className="app-region">
        <p>Press a button.</p>
      </GuideNote>,
    );
    const note = screen.getByTestId('note');
    expect(note).toHaveClass('app-guide', 'app-region');
    const label = note.querySelector('.app-guide-label')!;
    expect(label).toHaveTextContent(new RegExp(`^${GUIDE}$`));
    expect(label.querySelector('svg')).toHaveAttribute('aria-hidden', 'true');
    expect(note).toHaveTextContent(`${GUIDE}Press a button.`);
  });

  it("is how the board's right column tells the reader to press Why not?, in a note of its own, not a card", async () => {
    renderPage('#/');
    const none = await screen.findByTestId('evidence-none', {}, { timeout: 20_000 });
    expect(none).toHaveClass('app-guide');
    expect(none).not.toHaveClass('mantine-Paper-root');
    expect(within(none).getByText(GUIDE)).toHaveClass('app-guide-label');
    // The sentence is unchanged and stays the note's own paragraph, where the question's mark is drawn before it.
    const sentence = none.querySelector(':scope > .mantine-Text-root')!;
    expect(sentence).toHaveTextContent(W.EVIDENCE_NONE_SELECTED);
  }, 60_000);

  it("draws guidance on a tint with a thin solid edge and a leading rule, in a blue that is no state colour, and marks the page's other guidance with it", () => {
    const note = rule('.app-guide,\n.release-tour-wait');
    expect(note).toMatch(/background: var\(--app-guide-bg\)/);
    expect(note).toMatch(/border: 1px solid var\(--app-guide-edge\)/);
    expect(note).toMatch(/border-inline-start: 3px solid var\(--app-guide-lead\)/);
    expect(note).not.toMatch(/dashed/);
    expect(rule(':root')).toMatch(/--app-guide-ink: var\(--mantine-color-blue-3\)/);
    expect(rule(":root[data-mantine-color-scheme='light']")).toMatch(
      /--app-guide-ink: var\(--mantine-color-blue-9\)/,
    );
    expect(sheet).not.toMatch(/--kit-state-/);
    // "Start here" takes the guide's colour for its words and outline and keeps no fill.
    const start = rule('html:root[data-mantine-color-scheme] .board-start');
    expect(start).toMatch(/color: var\(--app-guide-ink\)/);
    expect(start).not.toMatch(/background/);
    expect(sheet).toMatch(
      /\[data-testid='packs-how'\],\n\.hum-read-only \{[^}]*background: var\(--app-guide-bg\)/,
    );
  });
});
