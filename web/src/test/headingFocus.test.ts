import { readFileSync } from 'node:fs';
import { resolve } from 'node:path';
import { afterEach, describe, expect, it } from 'vitest';

/**
 * A heading that takes the focus when a view opens shows no focus outline, in every dialog and panel, while the
 * controls a person reaches with the keyboard keep theirs. The page's own style sheet is loaded into the document, a
 * view's heading and a control are drawn, and each is focused in turn.
 */
const APP_CSS = readFileSync(resolve(process.cwd(), 'src/app.css'), 'utf8');
const RING = 'button:focus, a:focus { outline: 2px solid rgb(255, 128, 0); }';

afterEach(() => {
  document.head.innerHTML = '';
  document.body.innerHTML = '';
});

function draw(html: string) {
  const style = document.createElement('style');
  style.textContent = `h2:focus, h3:focus { outline: 2px solid rgb(255, 128, 0); }\n${RING}\n${APP_CSS}`;
  document.head.append(style);
  document.body.innerHTML = html;
}

describe('the focus outline', () => {
  it.each(['h2', 'h3'])('is not drawn round a %s that takes the focus when its view opens', (tag) => {
    draw(
      `<div role="dialog"><${tag} tabindex="-1" id="t">Next lot to use</${tag}><button>Close</button></div>`,
    );
    const heading = document.getElementById('t')!;
    heading.focus();
    expect(document.activeElement).toBe(heading);
    expect(getComputedStyle(heading).getPropertyValue('outline')).toBe('none');
  });

  it('is kept on a control, and on a heading that is not a focus target', () => {
    draw(
      '<section><h2 id="h">Orders</h2><button id="b">Close</button><a id="a" href="#x">Dashboard</a></section>',
    );
    for (const id of ['b', 'a']) {
      const control = document.getElementById(id)!;
      control.focus();
      expect(getComputedStyle(control).getPropertyValue('outline')).toBe('2px solid rgb(255, 128, 0)');
    }
    expect(document.getElementById('h')!.hasAttribute('tabindex')).toBe(false);
  });

  it("shows the page's focus mark on the board's heading where the page puts the focus back on the board", () => {
    draw('<section><h2 tabindex="-1" id="h" data-focus-mark="true">Orders</h2></section>');
    const heading = document.getElementById('h')!;
    heading.focus();
    expect(document.activeElement).toBe(heading);
    expect(getComputedStyle(heading).getPropertyValue('outline')).toMatch(/^2px solid/);
    expect(getComputedStyle(heading).getPropertyValue('outline')).not.toBe('none');
  });
});
