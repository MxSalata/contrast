// The accessibility check of the page's unit tests: axe-core over the rendered document. jsdom draws nothing, so the
// colour contrast rule is left to the browser; every other rule of axe's default set runs.
import axe from 'axe-core';

// jsdom has no canvas; axe asks for one only to measure icon fonts, so it is told there is none.
HTMLCanvasElement.prototype.getContext = (() => null) as typeof HTMLCanvasElement.prototype.getContext;

export async function axeViolations(root: Element | Document = document): Promise<string[]> {
  const result = await axe.run(root as Element, {
    rules: { 'color-contrast': { enabled: false } },
    resultTypes: ['violations'],
  });
  return result.violations.map(
    (v) => `${v.id} (${v.impact}): ${v.help} at ${v.nodes.map((n) => n.target.join(' ')).join(' | ')}`,
  );
}
