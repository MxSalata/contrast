import { useEffect, useState } from 'react';
import { tourDock, tourDockWords, type DockWords } from './dock';

/**
 * The dock a panel that covers the page offers the tour's card (a dialog, a help sheet, an assistant drawer): while it
 * is mounted, an open step's card moves into it and drops its notch. Render it just before the panel's content, so the
 * reading and tab order are the card, then the panel. It works without a TourProvider: a panel can offer it whether or
 * not a tour runs.
 *
 * `form` says how the card is drawn there. `bar` (the default) is the short bar: it stands in the flow where the dock
 * is rendered, as wide as the panel, so it takes its own room at the panel's top and never lies on what the panel
 * shows. `card` is the whole card, fixed beside the panel, for a panel that leaves room for it.
 *
 * `words`, when given, are what the card says and asks while it is in this dock, in place of the step's own: a panel
 * with a form of its own says which of its controls comes next.
 */
export function TourDock({
  form = 'bar',
  words = null,
}: {
  form?: 'bar' | 'card';
  words?: DockWords | null;
}) {
  const [el, setEl] = useState<HTMLDivElement | null>(null);
  useEffect(() => {
    if (!el) return;
    tourDock.set(el);
    return () => {
      if (tourDock.get() === el) tourDock.set(null);
    };
  }, [el]);
  // Kept by value: a new object with the same words is no change.
  const say = words?.say ?? null;
  const press = words?.press?.join('\n') ?? '';
  useEffect(() => {
    if (!el || say === null) return;
    const now = { say, press: press ? press.split('\n') : undefined };
    tourDockWords.set(now);
    return () => {
      if (tourDockWords.get() === now) tourDockWords.set(null);
    };
  }, [el, say, press]);
  return <div ref={setEl} className="kit-tour-dock" data-form={form} data-testid="kit-tour-dock" />;
}
