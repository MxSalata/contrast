// The header's colours: the rules in force are one quiet line of grey text, with no fill, no hue and no edge, each fact
// a button in the same grey, which reads at 4.5:1 or more on the header in both schemes; the workflow entry's icon keeps
// the identity hue farthest from everything beside it, at 3:1 or more on the entry's fill, in no state's colour nor
// the brand's.
import { readFileSync } from 'node:fs';
import { join } from 'node:path';
import { DEFAULT_THEME } from '@mantine/core';
import { screen, within } from '@testing-library/react';
import { afterEach, describe, expect, it, vi } from 'vitest';
import { BRAND } from '@/brand/brand';
import { STATE_PALETTE } from '@/kit/theme';
import { renderPage } from '@/test/app';

afterEach(() => {
  vi.unstubAllGlobals();
  window.location.hash = '';
  localStorage.clear();
});

const css = (file: string) => readFileSync(join(process.cwd(), 'src', file), 'utf8');
const hues = css('kit/theme/styles/hues.css');
const headerCss = css('panels/header/header.css');
/** The declarations of the first rule whose selector is exactly `selector`. */
const block = (sheet: string, selector: string) => {
  const at = sheet.indexOf(`${selector} {`);
  expect(at, selector).toBeGreaterThanOrEqual(0);
  const body = sheet.slice(at + selector.length + 2);
  return body.slice(0, body.indexOf('}'));
};
/** The light header's cyan, as header.css sets it. */
const HEADER_CYAN = /--kit-hue-cyan: (#[0-9a-f]{6});/.exec(
  block(headerCss, ":root[data-mantine-color-scheme='light']:not([data-kit-contrast='high']) .app-header"),
)![1];

/** Cyan in a scheme, as hues.css gives it: the dark block's own value, else the shared one; the light header's own. */
function cyanValue(scheme: 'light' | 'dark'): string {
  if (scheme === 'light') return HEADER_CYAN;
  const token = '--kit-hue-cyan: ';
  const dark = block(hues, ":root[data-mantine-color-scheme='dark']");
  const from = dark.includes(token) ? dark : block(hues, ':root');
  const at = from.indexOf(token);
  return from.slice(at + token.length, from.indexOf(';', at));
}

const rgb = (hex: string) => [1, 3, 5].map((i) => parseInt(hex.slice(i, i + 2), 16) / 255);
const linear = (c: number) => (c <= 0.04045 ? c / 12.92 : ((c + 0.055) / 1.055) ** 2.4);
const luminance = (hex: string) => {
  const [r, g, b] = rgb(hex).map(linear);
  return 0.2126 * r + 0.7152 * g + 0.0722 * b;
};
const ratio = (a: string, b: string) => {
  const [hi, lo] = [luminance(a), luminance(b)].sort((x, y) => y - x);
  return (hi + 0.05) / (lo + 0.05);
};
const mix = (over: string, share: number, base: string) =>
  `#${rgb(over)
    .map((c, i) => Math.round((share * c + (1 - share) * rgb(base)[i]) * 255))
    .map((c) => c.toString(16).padStart(2, '0'))
    .join('')}`;

/** What the rules line sits on: the header, white or the soft card in light, dark-7 in dark. */
const HEADER = { light: ['#ffffff', '#f9fafb'], dark: [BRAND.surfaceDark[7]] };
/** The dimmed text colour of each scheme (colour.css): gray-7 in light, dark-1 of the brand's slate in dark. */
const DIMMED = { light: DEFAULT_THEME.colors.gray[7], dark: BRAND.surfaceDark[1] };
/** The workflow entry's fill at rest, hovered and pressed (tasks.css). */
const ENTRY = {
  light: ['#f1f3f5', mix(BRAND.primary[7], 0.12, '#f1f3f5'), mix(BRAND.primary[7], 0.16, '#f1f3f5')],
  dark: [
    BRAND.surfaceDark[6],
    mix(BRAND.primary[7], 0.16, BRAND.surfaceDark[6]),
    mix(BRAND.primary[7], 0.1, BRAND.surfaceDark[7]),
  ],
};

describe("the header's rules line", () => {
  it('draws the facts as one line of grey text: no fill, no hue and no edge, one colour for all', () => {
    const fact = block(headerCss, '.header-rules > .header-rule');
    expect(fact).toContain('background: none');
    expect(fact).toContain('border: 0');
    expect(fact).toContain('color: var(--mantine-color-dimmed)');
    const button = block(headerCss, '.header-fact');
    expect(button).toContain('color: var(--mantine-color-dimmed)');
    expect(button).toContain('background: none');
    // Quiet at rest, no line under it; a dotted line and the text's colour under the pointer, the focus and while open.
    expect(button).toContain('text-decoration: none');
    const pressed = block(
      headerCss,
      ".header-fact:hover,\n.header-fact:focus-visible,\n.header-fact[aria-expanded='true']",
    );
    expect(pressed).toContain('text-decoration-line: underline');
    expect(pressed).toContain('text-decoration-style: dotted');
    expect(pressed).toContain('color: var(--mantine-color-text)');
    // Each fact's mark keeps the line's grey, under the pointer as at rest.
    expect(block(headerCss, '.header-fact-icon')).toContain('color: var(--mantine-color-dimmed)');
    // No fact carries a hue of its own anywhere in the page's styles.
    for (const sheet of [headerCss, css('app.css')]) expect(sheet).not.toContain('--rule-hue');
  });

  for (const scheme of ['light', 'dark'] as const)
    it(`reads the facts' grey at 4.5:1 or more on the header in ${scheme}`, () => {
      for (const surface of HEADER[scheme])
        expect(
          ratio(DIMMED[scheme], surface),
          `dimmed ${DIMMED[scheme]} on ${surface}`,
        ).toBeGreaterThanOrEqual(4.5);
      const colour = css('kit/theme/styles/colour.css');
      expect(colour).toContain(
        scheme === 'light'
          ? '--mantine-color-dimmed: var(--mantine-color-gray-7)'
          : '--mantine-color-dimmed: var(--mantine-color-dark-1)',
      );
    });

  for (const scheme of ['light', 'dark'] as const)
    it(`draws the workflow entry's icon at 3:1 or more on its fill in ${scheme}, in no state's colour nor the brand's`, () => {
      const taken = new Set(
        [...Object.values(STATE_PALETTE).flatMap((p) => [p[scheme].fg, p[scheme].bd]), ...BRAND.primary].map(
          (c) => c.toLowerCase(),
        ),
      );
      const cyan = cyanValue(scheme);
      expect(taken.has(cyan.toLowerCase())).toBe(false);
      for (const surface of ENTRY[scheme])
        expect(ratio(cyan, surface), `cyan ${cyan} on ${surface}`).toBeGreaterThanOrEqual(3);
      const tasks = css('panels/tasks/tasks.css');
      expect(block(tasks, '.tasks-entry-icon')).toContain('color: var(--kit-hue-cyan)');
      // Under high contrast the icon takes the text colour.
      expect(block(hues, ":root[data-kit-contrast='high']")).toContain('--kit-hue-cyan: currentColor');
    });

  it('puts each of the four facts on the page as a button of the one grey, with no hue of its own', async () => {
    renderPage('#/');
    const list = await screen.findByTestId('header-rules', {}, { timeout: 20_000 });
    await within(list).findByTestId('header-rule-mode', {}, { timeout: 20_000 });
    const facts = within(list).getAllByRole('listitem');
    expect(facts.map((f) => f.dataset.testid)).toEqual([
      'header-rule-snapshot',
      'header-rule-priority',
      'header-rule-shelf-life',
      'header-rule-mode',
    ]);
    for (const fact of facts) {
      const buttons = within(fact).getAllByRole('button');
      expect(buttons, fact.dataset.testid).toHaveLength(1);
      expect(buttons[0]).toHaveClass('header-fact');
      expect(buttons[0]).toHaveTextContent(fact.textContent!);
      // Nothing gives a fact a colour or a fill of its own; its one mark is hidden from screen readers and takes the
      // line's grey from the style sheet, never a colour of its own.
      expect(fact.getAttribute('style')).toBeNull();
      expect(buttons[0].style.color).toBe('');
      const marks = fact.querySelectorAll('svg');
      expect(marks, fact.dataset.testid).toHaveLength(1);
      expect(marks[0]).toHaveClass('header-fact-icon');
      expect(marks[0]).toHaveAttribute('aria-hidden', 'true');
      expect(marks[0].getAttribute('style')).toBeNull();
      expect(buttons[0]).toContainElement(marks[0]!);
    }
  }, 60_000);
});
