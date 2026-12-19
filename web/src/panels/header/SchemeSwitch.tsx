// The colour scheme's switch on the header's second line, right after "Limits": Light or Dark, one press away. Until a
// side is pressed the page follows the device's own setting and the side that matches it is drawn chosen; a press keeps
// the choice on this device (Mantine's own key, which the early script reads before the first paint and the API page
// reads too), and the page changes at once.
import { useRef, useState, type FocusEvent, type KeyboardEvent } from 'react';
import { UnstyledButton, useComputedColorScheme, useMantineColorScheme } from '@mantine/core';
import { useMediaQuery } from '@mantine/hooks';
import { IconMoon, IconMoonFilled, IconSun, IconSunFilled } from '@tabler/icons-react';
import { Hint } from '@/kit/components/Hint';
import { useAppearance, useResolvedContrast } from '@/kit/theme';
import { SCHEME_DARK, SCHEME_GROUP, SCHEME_LIGHT, schemeHint } from './words';

type Side = 'light' | 'dark';
const SIDES: readonly Side[] = ['light', 'dark'];
const WORDS: Record<Side, string> = { light: SCHEME_LIGHT, dark: SCHEME_DARK };

/** From 900 to 1,099 px the switch shows its icons only; its words stay as the sides' names and open its hint. */
export const SCHEME_ICONS_ONLY = '(max-width: 68.6875em) and (min-width: 56.25em)';

function SideIcon({ side, chosen }: { side: Side; chosen: boolean }) {
  const Icon = side === 'light' ? (chosen ? IconSunFilled : IconSun) : chosen ? IconMoonFilled : IconMoon;
  return <Icon size={15} aria-hidden className="header-scheme-icon" />;
}

export function SchemeSwitch() {
  const { colorScheme, setColorScheme } = useMantineColorScheme();
  // Read on the first render, so a dark device never sees Light drawn chosen for a frame.
  const shown = useComputedColorScheme('light', { getInitialValueInEffect: false });
  const iconsOnly = !!useMediaQuery(SCHEME_ICONS_ONLY, false, { getInitialValueInEffect: false });
  const contrast = useResolvedContrast();
  // The sentence about contrast is said only where the device asked for it, never for a setting made on the page.
  const deviceAsks = useAppearance((s) => s.contrast) === 'auto' && contrast === 'high';
  const hint = schemeHint({ stored: colorScheme !== 'auto', iconsOnly, moreContrast: deviceAsks });
  const buttons = useRef<Partial<Record<Side, HTMLButtonElement | null>>>({});
  // Escape puts the hint away until the focus or the pointer leaves the switch, or a side is chosen; the choice stays.
  const [quiet, setQuiet] = useState(false);
  const choose = (side: Side) => {
    setQuiet(false);
    setColorScheme(side);
  };

  // The arrows move between the two sides and choose the one they reach, as in any group of radio buttons.
  const onKeyDown = (event: KeyboardEvent<HTMLButtonElement>, side: Side) => {
    if (event.key === 'Escape') setQuiet(true);
    const step = { ArrowLeft: -1, ArrowUp: -1, ArrowRight: 1, ArrowDown: 1 }[event.key];
    if (!step) return;
    event.preventDefault();
    const next = SIDES[(SIDES.indexOf(side) + step + SIDES.length) % SIDES.length];
    choose(next);
    buttons.current[next]?.focus();
  };

  return (
    <div
      role="radiogroup"
      aria-label={SCHEME_GROUP}
      className="header-scheme"
      data-testid="header-scheme"
      onBlur={(event: FocusEvent<HTMLDivElement>) => {
        if (!event.currentTarget.contains(event.relatedTarget as Node | null)) setQuiet(false);
      }}
      onMouseLeave={() => setQuiet(false)}
    >
      {SIDES.map((side) => {
        const chosen = shown === side;
        return (
          <Hint key={side} label={quiet ? null : hint} testId={`header-scheme-${side}-tooltip`}>
            <UnstyledButton
              ref={(el: HTMLButtonElement | null) => {
                buttons.current[side] = el;
              }}
              role="radio"
              aria-checked={chosen}
              aria-label={WORDS[side]}
              tabIndex={chosen ? 0 : -1}
              className="header-scheme-side"
              data-testid={`header-scheme-${side}`}
              data-chosen={chosen || undefined}
              onClick={() => choose(side)}
              onKeyDown={(event: KeyboardEvent<HTMLButtonElement>) => onKeyDown(event, side)}
            >
              <SideIcon side={side} chosen={chosen} />
              <span className="header-scheme-word">{WORDS[side]}</span>
            </UnstyledButton>
          </Hint>
        );
      })}
    </div>
  );
}
