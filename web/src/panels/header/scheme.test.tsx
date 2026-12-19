// The colour scheme's switch beside "Limits": a group of two radio buttons, Light and Dark, that follows the device until
// a side is pressed, keeps the pressed side on this device, moves by the arrows, and says in its hint what it keeps and,
// where the device asks for it, that higher contrast is on.
import { act, fireEvent, screen, waitFor, within } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { afterEach, describe, expect, it, vi } from 'vitest';
import { axeViolations } from '@/test/a11y';
import { SCHEME_ICONS_ONLY } from './SchemeSwitch';
import { renderHeaderPage } from './test-page';
import {
  LIMITS,
  SCHEME_DARK,
  SCHEME_FOLLOWS,
  SCHEME_GROUP,
  SCHEME_ICONS_LEAD,
  SCHEME_KEPT,
  SCHEME_LIGHT,
  SCHEME_MORE_CONTRAST,
} from './words';

const KEY = 'mantine-color-scheme-value';
const WAIT = 20_000;

afterEach(() => {
  vi.unstubAllGlobals();
  window.location.hash = '';
  localStorage.clear();
  document.documentElement.removeAttribute('data-mantine-color-scheme');
});

/** The window answers the given media queries with yes and every other one with no. */
function device(...yes: string[]) {
  vi.stubGlobal('matchMedia', (query: string) => ({
    matches: yes.includes(query),
    media: query,
    onchange: null,
    addListener: () => {},
    removeListener: () => {},
    addEventListener: () => {},
    removeEventListener: () => {},
    dispatchEvent: () => false,
  }));
}
const DARK_DEVICE = '(prefers-color-scheme: dark)';
const MORE_CONTRAST = '(prefers-contrast: more)';

async function openSwitch() {
  renderHeaderPage();
  const header = await screen.findByRole('banner');
  const group = await within(header).findByRole('radiogroup', { name: SCHEME_GROUP }, { timeout: WAIT });
  return {
    header,
    group,
    light: within(group).getByRole('radio', { name: SCHEME_LIGHT }),
    dark: within(group).getByRole('radio', { name: SCHEME_DARK }),
  };
}

describe('the colour scheme switch', () => {
  it('stands right after "Limits" on the second line, as two radio buttons named Light and Dark', async () => {
    const { header, group, light, dark } = await openSwitch();
    const limits = within(header).getByRole('button', { name: LIMITS });
    const line = within(header).getByTestId('header-limits');
    expect(line).toContainElement(group);
    expect(limits.nextElementSibling).toBe(group);
    expect(within(group).getAllByRole('radio')).toEqual([light, dark]);
    expect(await axeViolations(header)).toEqual([]);
  });

  it('draws the dark side chosen from the first render on a dark device with nothing kept', async () => {
    device(DARK_DEVICE);
    // Every change of a side's checked state is recorded from before the page is drawn: none may happen, so Light is
    // never drawn chosen for a frame before the device's setting is read.
    const changes: string[] = [];
    const note = (records: MutationRecord[]) => {
      for (const r of records)
        changes.push(`${(r.target as Element).getAttribute('data-testid')}: was ${r.oldValue}`);
    };
    const watch = new MutationObserver(note);
    watch.observe(document.body, {
      subtree: true,
      attributes: true,
      attributeOldValue: true,
      attributeFilter: ['aria-checked'],
    });
    const { light, dark } = await openSwitch();
    await waitFor(() =>
      expect(document.documentElement).toHaveAttribute('data-mantine-color-scheme', 'dark'),
    );
    note(watch.takeRecords());
    watch.disconnect();
    expect(dark).toHaveAttribute('aria-checked', 'true');
    expect(light).toHaveAttribute('aria-checked', 'false');
    expect(changes).toEqual([]);
    expect(localStorage.getItem(KEY)).toBeNull();
  });

  it('switches the page at once on a press and keeps the side on this device', async () => {
    device(DARK_DEVICE);
    const { light, dark } = await openSwitch();
    const user = userEvent.setup();
    await user.click(light);
    expect(document.documentElement).toHaveAttribute('data-mantine-color-scheme', 'light');
    expect(localStorage.getItem(KEY)).toBe('light');
    expect(light).toHaveAttribute('aria-checked', 'true');
    expect(dark).toHaveAttribute('aria-checked', 'false');
  });

  it('is one tab stop, on the chosen side, and the arrows move and choose', async () => {
    localStorage.setItem(KEY, 'light');
    const { light, dark } = await openSwitch();
    await waitFor(() => expect(light).toHaveAttribute('aria-checked', 'true'));
    expect(light).toHaveAttribute('tabindex', '0');
    expect(dark).toHaveAttribute('tabindex', '-1');
    act(() => light.focus());
    fireEvent.keyDown(light, { key: 'ArrowRight' });
    await waitFor(() => expect(dark).toHaveAttribute('aria-checked', 'true'));
    expect(dark).toHaveFocus();
    expect(dark).toHaveAttribute('tabindex', '0');
    expect(light).toHaveAttribute('tabindex', '-1');
    expect(document.documentElement).toHaveAttribute('data-mantine-color-scheme', 'dark');
    expect(localStorage.getItem(KEY)).toBe('dark');
    fireEvent.keyDown(dark, { key: 'ArrowLeft' });
    await waitFor(() => expect(light).toHaveAttribute('aria-checked', 'true'));
    expect(light).toHaveFocus();
  });

  it('says in its hint that it follows the device until a side is chosen, then that the side is kept; Escape closes the hint and leaves the choice', async () => {
    const { light, dark } = await openSwitch();
    expect(light).toHaveAccessibleDescription(SCHEME_FOLLOWS);
    act(() => light.focus());
    expect(await screen.findByRole('tooltip')).toHaveTextContent(SCHEME_FOLLOWS);
    fireEvent.keyDown(light, { key: 'Escape' });
    await waitFor(() => expect(screen.queryByRole('tooltip')).toBeNull());
    // The switch quiets its own hint on Escape, which some engines do not do for it.
    expect(light).not.toHaveAttribute('aria-describedby');
    expect(light).toHaveAttribute('aria-checked', 'true');
    expect(localStorage.getItem(KEY)).toBeNull();
    fireEvent.click(dark);
    await waitFor(() => expect(dark).toHaveAccessibleDescription(SCHEME_KEPT));
    expect(light).toHaveAccessibleDescription(SCHEME_KEPT);
  });

  it('adds to its hint that higher contrast is on only where the device asks for it', async () => {
    device(MORE_CONTRAST);
    const { light } = await openSwitch();
    await waitFor(() =>
      expect(light).toHaveAccessibleDescription(`${SCHEME_FOLLOWS} ${SCHEME_MORE_CONTRAST}`),
    );
  });

  it('says nothing of contrast where the device does not ask for more', async () => {
    device();
    const { light } = await openSwitch();
    expect(light).toHaveAccessibleDescription(SCHEME_FOLLOWS);
    expect(light.getAttribute('aria-describedby')).toBeTruthy();
    expect(document.body).not.toHaveTextContent(SCHEME_MORE_CONTRAST);
  });

  it('names its two sides in its hint where it shows its icons only', async () => {
    device(SCHEME_ICONS_ONLY);
    const { light, dark } = await openSwitch();
    expect(light).toHaveAccessibleDescription(`${SCHEME_ICONS_LEAD} ${SCHEME_FOLLOWS}`);
    expect(light).toHaveAccessibleName(SCHEME_LIGHT);
    expect(dark).toHaveAccessibleName(SCHEME_DARK);
  });
});
