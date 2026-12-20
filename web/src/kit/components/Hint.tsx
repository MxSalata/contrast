import { Tooltip, type TooltipProps } from '@mantine/core';
import { cloneElement, useId, type ReactElement } from 'react';
import { createPortal } from 'react-dom';
import { HINT_EVENTS } from '@/kit/theme';

/** How long the pointer rests on an element before its explanation opens, and lingers after it leaves. */
export const HINT_OPEN_DELAY = 300;
export const HINT_CLOSE_DELAY = 100;
/** The widest an explanation is drawn; a short one takes only the width it needs. */
export const HINT_MAX_WIDTH = 320;
/**
 * The class that keeps an explanation inside a narrow screen, on the explanation itself: a tooltip's own `className`
 * lands on the element it explains, which the cap would squeeze.
 */
export const HINT_CLASS_NAMES = { tooltip: 'kit-hint' };

interface HintProps {
  /**
   * The explanation, one or two plain sentences. Null or empty where the element has nothing to explain in its
   * present state: it is then drawn as it is, with no tooltip and no tab stop added.
   */
  label: string | null | undefined;
  /** The element explained: it takes the keyboard's focus (a tab stop is added where it has none) and the description. */
  children: ReactElement<{ tabIndex?: number; 'aria-describedby'?: string }>;
  /** False for an element that must not become a tab stop (hidden, or the explanation is not for keyboard use). */
  focusable?: boolean;
  /** False where the label is a detail rather than a description (an id): it is shown, not read with the element. */
  describes?: boolean;
  /** Put on the tooltip itself. */
  testId?: string;
  /** Where the tooltip stands against the element: above it, centred, unless a mark at a row's end needs its edge. */
  position?: TooltipProps['position'];
  /** False where a tap must only press the element: the tooltip then opens on a mouse or a pen and on focus. */
  touch?: boolean;
}

/**
 * Where the hidden copies of the explanations live: one hidden box at the end of the document, made again if it has
 * gone. Each copy stays a child of the box it was put in, so taking it away later never fails, even when the page
 * around it was emptied first.
 */
function hintTexts(): HTMLElement {
  const found = document.getElementById(HINT_TEXTS_ID);
  if (found) return found;
  const box = document.createElement('div');
  box.id = HINT_TEXTS_ID;
  box.hidden = true;
  document.body.append(box);
  return box;
}
const HINT_TEXTS_ID = 'kit-hint-texts';

/**
 * The page's one way of explaining an element on hover: the same tooltip everywhere, opened by the pointer after a short
 * rest, by keyboard focus (the element becomes a tab stop if it is not one) and by a tap, closed by Escape or by leaving
 * it. The explanation also describes the element at all times, through a hidden copy outside the element, so a screen
 * reader reads it however the element is reached and the element's own text stays its own. No element carries the
 * browser's native title for an explanation: that one opens only on hover, after a long wait, in the browser's style.
 */
export function Hint({
  label,
  children,
  focusable = true,
  describes = true,
  testId,
  position,
  touch = true,
}: HintProps) {
  const id = useId();
  // The tree stays the same with or without an explanation, so an element whose state gains one is not drawn anew.
  const explained = !!label;
  const own = children.props['aria-describedby'];
  const target = cloneElement(children, {
    ...(explained && describes ? { 'aria-describedby': own ? `${own} ${id}` : id } : {}),
    ...(explained && focusable && children.props.tabIndex === undefined ? { tabIndex: 0 } : {}),
  });
  return (
    <>
      <Tooltip
        label={label ?? ''}
        disabled={!explained}
        events={touch ? HINT_EVENTS : { ...HINT_EVENTS, touch: false }}
        position={position}
        openDelay={HINT_OPEN_DELAY}
        closeDelay={HINT_CLOSE_DELAY}
        multiline
        maw={HINT_MAX_WIDTH}
        withArrow
        classNames={HINT_CLASS_NAMES}
        data-testid={testId}
      >
        {target}
      </Tooltip>
      {!explained || !describes || typeof document === 'undefined'
        ? null
        : createPortal(
            <span id={id} hidden data-kit-hint-text="">
              {label}
            </span>,
            hintTexts(),
          )}
    </>
  );
}

/**
 * A text that describes an element without being drawn: the hidden copy an explanation leaves, for an element that
 * names it in its own `aria-describedby` (a due box, whose explanations stand on the marks inside it).
 */
export function HiddenText({ id, text }: { id: string; text: string }) {
  if (typeof document === 'undefined') return null;
  return createPortal(
    <span id={id} hidden data-kit-hint-text="">
      {text}
    </span>,
    hintTexts(),
  );
}
