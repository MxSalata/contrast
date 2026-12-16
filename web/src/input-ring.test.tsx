// The text boxes, lists and number boxes the library draws show the page's one focus ring. The library's own rule for
// a focused input takes the outline away (outline: none) and only colours the border; the page's rule, after the ring
// block of app.css, gives the outline back its style and outweighs the library's rule, so the ring's colour and width
// from the block hold there too. The route spec tests/route/keys.spec.ts measures the ring itself in three engines.
import { readFileSync } from 'node:fs';
import { resolve } from 'node:path';
import { NativeSelect, NumberInput, TextInput } from '@mantine/core';
import { screen } from '@testing-library/react';
import { describe, expect, it } from 'vitest';
import { renderUi } from '@/test/render';

const appCss = () => readFileSync(resolve(process.cwd(), 'src/app.css'), 'utf8');
const libraryCss = () =>
  readFileSync(resolve(process.cwd(), 'node_modules/@mantine/core/styles.css'), 'utf8');

/** A simple selector's weight as [ids, classes and pseudo-classes, elements]: enough for the two compared here. */
function weight(selector: string): [number, number, number] {
  const ids = (selector.match(/#[\w-]+/g) ?? []).length;
  const classes = (selector.match(/\.[\w-]+|\[[^\]]+\]|:(?!:)[\w-]+/g) ?? []).length;
  const elements = (selector.replace(/[.#:[][^\s>+~]*/g, ' ').match(/[a-z][\w-]*/gi) ?? []).length;
  return [ids, classes, elements];
}
const heavier = (a: number[], b: number[]) => {
  for (let i = 0; i < 3; i += 1) if (a[i] !== b[i]) return a[i] > b[i];
  return false;
};

/** The class the library gives a focused input's rule, and that rule's selector, read from its own style sheet. */
function libraryInputFocus() {
  const css = libraryCss();
  const rule = /(\.(m_[0-9a-f]+)):focus,\s*\1:focus-within\s*\{([^}]*)\}/.exec(css);
  if (!rule) throw new Error("The library's rule for a focused input was not found in its style sheet.");
  return { className: rule[2], selector: `${rule[1]}:focus`, body: rule[3] };
}

describe("the library's inputs and the page's one ring", () => {
  it("takes the outline away in the library's own rule for a focused input", () => {
    expect(libraryInputFocus().body).toMatch(/outline:\s*none/);
  });

  it('gives a focused input a solid outline in a rule that follows the ring block and outweighs the library', () => {
    const css = appCss();
    const block = css.indexOf("The page's one focus ring.");
    const rule = /\n(:root \.mantine-Input-input:focus-visible) \{([^}]*)\}/.exec(css);
    expect(block, 'the ring block').toBeGreaterThan(0);
    expect(rule, "the inputs' rule").not.toBeNull();
    expect(rule!.index, 'after the ring block').toBeGreaterThan(block);
    expect(rule![2]).toMatch(/outline-style: solid;/);
    expect(
      heavier(weight(rule![1]), weight(libraryInputFocus().selector)),
      'more specific than the library',
    ).toBe(true);
  });

  it('is the rule of the Store box, the state filter and the packs number box: each input carries both classes', () => {
    const { className } = libraryInputFocus();
    renderUi(
      <>
        <TextInput aria-label="Store" type="search" />
        <NativeSelect aria-label="State" data={['All states', 'Ready']} />
        <NumberInput aria-label="Packs" hideControls />
      </>,
    );
    for (const name of ['Store', 'State', 'Packs']) {
      const input = screen.getByLabelText(name);
      expect(input, name).toHaveClass('mantine-Input-input');
      expect(input, name).toHaveClass(className);
    }
  });
});
