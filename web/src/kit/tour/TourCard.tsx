import {
  ActionIcon,
  Anchor,
  Button,
  Group,
  Menu,
  Paper,
  Stack,
  Text,
  Title,
  VisuallyHidden,
} from '@mantine/core';
import {
  IconArrowDown,
  IconArrowLeft,
  IconArrowRight,
  IconCheck,
  IconChevronDown,
  IconList,
  IconPlayerSkipForward,
  IconRotate,
  IconX,
} from '@tabler/icons-react';
import { Fragment, useEffect, useState, type ReactNode, type RefObject } from 'react';
import type { TourPosition } from './controller';
import { bringToHand, pressers, toTry, tryControl, type Motion } from './motion';
import { tourSelector, useMenuHandOver } from './reveal';
import { tourKey } from './storage';
import { TourButton } from './TourButton';
import type { Side } from './place';
import { forwardLabel, type TourStep } from './types';

/**
 * Where "Under the hood" may stand open on a card: a window at least this wide and this high. Elsewhere (a phone, a
 * short window) it is always folded, so the card stays small over the page.
 */
export const HOOD_ROOM_QUERY = '(min-width: 48em) and (min-height: 700px)';

/**
 * "Under the hood" is folded on every card until the reader opens it; once opened it stays open on the cards after,
 * and after a reload, until the reader folds it again. The choice is kept on this device under this key (in memory for
 * the visit where storage refuses).
 */
export const HOOD_KEY = `${tourKey()}:hood-open`;
let hoodInMemory: boolean | null = null;

function hoodRemembered(): boolean {
  try {
    return window.localStorage.getItem(HOOD_KEY) === 'true';
  } catch {
    return hoodInMemory === true;
  }
}

function rememberHood(open: boolean) {
  hoodInMemory = open;
  try {
    if (open) window.localStorage.setItem(HOOD_KEY, 'true');
    else window.localStorage.removeItem(HOOD_KEY);
  } catch {
    // Storage refuses (a private window, blocked site data): the choice lasts for the visit.
  }
}

/**
 * A card's first line with each mark's number, "(1)", as a button that shows its section: the words around them stay
 * as they are. A number with no mark of that number stays words.
 */
function withMarks(say: string, marks: readonly string[], onMark?: (n: number) => void): ReactNode {
  if (!marks.length || !onMark) return say;
  return say.split(/(\(\d\))/).map((piece, i) => {
    const n = /^\((\d)\)$/.exec(piece)?.[1];
    const name = n ? marks[Number(n) - 1] : undefined;
    if (!name || !document.querySelector(tourSelector(name))) return <Fragment key={i}>{piece}</Fragment>;
    return (
      <button
        key={i}
        type="button"
        className="kit-tour-mark-ref"
        data-kit-tour-mark-ref={n}
        onClick={() => onMark(Number(n))}
      >
        ({n})
      </button>
    );
  });
}

/** The card's "Under the hood": folded until the reader opens it, then open where there is room; with its one link. */
function Hood({ step }: { step: TourStep }) {
  const [open] = useState(
    () => typeof window !== 'undefined' && !!window.matchMedia?.(HOOD_ROOM_QUERY).matches && hoodRemembered(),
  );
  if (!step.hood) return null;
  const { say, link } = step.hood;
  return (
    <details
      className="kit-tour-hood"
      open={open}
      data-testid="kit-tour-hood"
      onToggle={(event) => rememberHood(event.currentTarget.open)}
    >
      <summary>Under the hood</summary>
      <Text fz="sm" className="kit-tour-hood-say">
        {say}
        {link ? (
          <>
            {' '}
            {/* Underlined, so the link is told from its sentence by more than its colour. */}
            <Anchor
              href={link.href}
              fz="sm"
              underline="always"
              target={link.newTab ? '_blank' : undefined}
              rel={link.newTab ? 'noopener' : undefined}
            >
              {link.text}
              {link.newTab ? <VisuallyHidden> (opens a new tab)</VisuallyHidden> : null}
            </Anchor>
          </>
        ) : null}
      </Text>
    </details>
  );
}

/** What the card does when pressed: the store's moves, passed in so the card itself holds no state of the tour's. */
export interface TourCardActions {
  onNext(): void;
  onBack(): void;
  onExit(): void;
  onRestart(): void;
  onSkipChapter(): void;
  onChapters(): void;
}

/** The card's menu, named for what it is: the tour's own moves. Its chapter moves show only where there are chapters to move between. */
function TourCardMenu({
  first,
  chapters,
  opened,
  onOpened,
  onRestart,
  onSkipChapter,
  onChapters,
  onExit,
}: Omit<TourCardActions, 'onNext' | 'onBack'> & {
  first: boolean;
  chapters: number;
  opened: boolean;
  onOpened(opened: boolean): void;
}) {
  const { menu, handOver } = useMenuHandOver();
  return (
    <Menu position="top" withinPortal shadow="md" opened={opened} onChange={onOpened} {...menu}>
      <Menu.Target>
        <TourButton
          variant="default"
          className="kit-tour-menu"
          rightSection={<IconChevronDown size={16} aria-hidden />}
        >
          Tour menu
        </TourButton>
      </Menu.Target>
      <Menu.Dropdown>
        {chapters > 1 ? (
          <>
            <Menu.Item leftSection={<IconPlayerSkipForward size={16} aria-hidden />} onClick={onSkipChapter}>
              Skip chapter
            </Menu.Item>
            <Menu.Item leftSection={<IconList size={16} aria-hidden />} onClick={handOver(onChapters)}>
              Choose a chapter
            </Menu.Item>
          </>
        ) : null}
        <Menu.Item
          leftSection={<IconRotate size={16} aria-hidden />}
          onClick={handOver(onRestart)}
          disabled={first}
        >
          Start again at step 1
        </Menu.Item>
        {/* Closes the tour where it is, as the card's cross ("Exit tour") does: the page is the reader's again. */}
        <Menu.Item leftSection={<IconX size={16} aria-hidden />} onClick={onExit}>
          Explore on my own
        </Menu.Item>
      </Menu.Dropdown>
    </Menu>
  );
}

export interface TourCardProps extends TourCardActions {
  pos: TourPosition;
  /** The step as the reader's role reads it (stepForRole). */
  step: TourStep;
  /** "Quick tour: Getting started". */
  overline: string;
  /** The overline already says which step this is of how many, so the card does not say it again beside it. */
  counted?: boolean;
  ring: Motion;
  /** In a dock a covering panel offers, not before its section: no notch pointing down at it. */
  docked: boolean;
  /** How the card is drawn: the whole card, or the short bar of a dialog's dock and of a phone. */
  form?: 'card' | 'bar';
  /** The step asks the reader for an act that is still to do. */
  turn?: boolean;
  /** How many chapters the tour has: the menu offers its chapter moves only with more than one. */
  chapters?: number;
  reduced: boolean;
  titleRef: RefObject<HTMLHeadingElement | null>;
  /** A bubble's arrow: the side of the card it stands on and how far along that edge. No notch is drawn with it. */
  arrow?: { side: Side; at: number } | null;
  /** The sections the words number (the step's marks), and what a press of a mark's number in the words does. */
  marks?: readonly string[];
  onMark?: (n: number) => void;
  /** What the last step's press was, and by whom ("Next pressed Why not? on ..."), as the card's first line. */
  came?: string | null;
  /** The forward button waits: the step's section is still being read or worked out (the words say so). */
  waiting?: boolean;
  /** The card is in a modal dialog's dock: there Escape is the dialog's, and the tour stays where it is. */
  inDialog?: boolean;
  /** The step has waited its longest: the forward button, still marked waiting, offers "Skip this step". */
  waitedOut?: boolean;
  /** Next is making its press: the forward button cannot be pressed again until it is made. */
  pressing?: boolean;
}

/**
 * A step's card: the overline, "Step n of m" with a progress bar, the title (focused on every step), the words, an
 * optional try-it chip and quiet detour chip (each shown only while its control is on the page), the expert detail,
 * Back, the Tour menu (start again, exit, and the chapter moves of a tour with chapters) and Next or Finish, and the
 * notch pointing at the section below. A step that asks the reader for an act is marked "Your turn", and until the act
 * is done its forward button says "Skip this step" and is drawn as a quiet button: nothing is locked, and nothing is
 * passed without the button saying so. Escape exits the tour where it is; with the Tour menu open it closes the menu
 * only. As a bar (a dialog's dock, a phone) the same parts are drawn small, with no notch.
 */
export function TourCard({
  pos,
  step,
  overline,
  counted = false,
  ring,
  docked,
  form = 'card',
  turn = false,
  chapters = 2,
  reduced,
  titleRef,
  arrow = null,
  marks = [],
  onMark,
  came = null,
  waiting = false,
  waitedOut = false,
  inDialog = false,
  pressing = false,
  onNext,
  onBack,
  onExit,
  onRestart,
  onSkipChapter,
  onChapters,
}: TourCardProps) {
  const tryAction = step.tryIt?.action;
  const chipAction = step.chip?.action;
  const [present, setPresent] = useState({ tryIt: false, chip: false, offer: false });
  const offerPress = step.offer?.press;
  const [menuOpen, setMenuOpen] = useState(false);
  const bar = form === 'bar';

  // The chips show only while their control is on the page and not already open: the try-it never leads nowhere. The
  // offer shows while its control is on the page and can be pressed, drawn or folded away.
  useEffect(() => {
    const look = () =>
      setPresent({
        tryIt: !!tryAction && toTry(tryAction),
        chip: !!chipAction && toTry(chipAction),
        offer: !!offerPress && !!document.querySelector(offerPress)?.matches(':not(:disabled)'),
      });
    look();
    const timer = window.setInterval(look, 500);
    return () => window.clearInterval(timer);
  }, [tryAction, chipAction, offerPress]);
  const offer =
    step.offer && present.offer ? (
      <Group gap="xs" wrap="wrap" className="kit-tour-offer" data-testid="kit-tour-offer">
        <Text fz={bar ? 14 : 16}>{step.offer.say}</Text>
        <Button
          size="compact-sm"
          variant="light"
          color="brand"
          onClick={() => document.querySelector<HTMLElement>(step.offer!.press)?.click()}
        >
          {step.offer.text}
        </Button>
      </Group>
    ) : null;

  const cameLine = came ? (
    <Text component="p" className="kit-tour-came" data-testid="kit-tour-came">
      {came}
    </Text>
  ) : null;
  const yourTurn = turn ? (
    <Text component="span" className="kit-tour-turn" data-testid="kit-tour-turn">
      Your turn
    </Text>
  ) : null;
  const buttons = (
    <Group justify="space-between" gap="sm" wrap="wrap" mt={bar ? 0 : 4} className="kit-tour-buttons">
      <TourButton
        variant="default"
        className="kit-tour-back"
        leftSection={<IconArrowLeft size={16} aria-hidden />}
        onClick={onBack}
        disabled={pos.first}
      >
        Back
      </TourButton>
      <Group gap="sm" wrap="nowrap">
        <TourCardMenu
          first={pos.first}
          chapters={chapters}
          opened={menuOpen}
          onOpened={setMenuOpen}
          onRestart={onRestart}
          onSkipChapter={onSkipChapter}
          onChapters={onChapters}
          onExit={onExit}
        />
        <TourButton
          color={turn || waitedOut ? undefined : 'brand'}
          variant={turn || waitedOut ? 'default' : undefined}
          rightSection={
            pos.last ? <IconCheck size={16} aria-hidden /> : <IconArrowRight size={16} aria-hidden />
          }
          onClick={onNext}
          disabled={(waiting && !waitedOut) || pressing}
          data-testid="kit-tour-forward"
          data-waiting={waiting || undefined}
        >
          {forwardLabel(pos.last, turn || waitedOut)}
        </TourButton>
      </Group>
    </Group>
  );
  return (
    <Paper
      className={`kit-tour-card kit-tour-card-enter${bar ? ' kit-tour-bar' : ''}`}
      role="region"
      aria-label="Tour"
      withBorder
      radius="md"
      shadow={docked ? 'lg' : 'sm'}
      p={bar ? 'sm' : 'md'}
      maw={bar ? undefined : 720}
      data-kit-tour-card
      data-docked={docked || undefined}
      data-form={form}
      onKeyDown={(e) => {
        if (e.key !== 'Escape') return;
        // With the Tour menu open, Escape closes the menu and the tour stays where it is.
        if (menuOpen || (e.target as Element).closest('[role="menu"]')) {
          setMenuOpen(false);
          return;
        }
        // In a modal dialog's dock Escape closes the dialog (its own key), not the tour: the card goes back to the page.
        if (inDialog) return;
        onExit();
      }}
    >
      {bar ? (
        <div className="kit-tour-bar-parts">
          <div className="kit-tour-bar-words">
            <Group gap="xs" wrap="wrap">
              <Text className="kit-tour-overline">{overline}</Text>
              {counted ? null : (
                <Text className="kit-tour-overline">
                  Step {pos.n} of {pos.m}
                </Text>
              )}
              {yourTurn}
            </Group>
            {cameLine}
            <Title order={2} fz={17} tabIndex={-1} ref={titleRef} className="kit-tour-title">
              {step.title}
            </Title>
            <Text fz={15} className="kit-tour-say">
              {withMarks(step.say, marks, onMark)}
            </Text>
            {step.next ? (
              <Text fz={14} className="kit-tour-next" data-testid="kit-tour-next">
                {step.next}
              </Text>
            ) : null}
            {offer}
            <Hood step={step} />
          </div>
          {buttons}
        </div>
      ) : (
        <Stack gap="xs" className="kit-tour-frame">
          {/* The words: on a short screen they scroll inside the bubble, and the buttons under them stay in view. */}
          <Stack gap="xs" className="kit-tour-body">
            <Group justify="space-between" wrap="nowrap" gap="xs">
              <Group gap="xs" wrap="wrap">
                <Text className="kit-tour-overline">{overline}</Text>
                {yourTurn}
              </Group>
              <Group gap="xs" wrap="nowrap">
                {counted ? null : (
                  <Text size="sm" fw={600} style={{ whiteSpace: 'nowrap' }}>
                    Step {pos.n} of {pos.m}
                  </Text>
                )}
                <ActionIcon variant="subtle" color="gray" size="lg" aria-label="Exit tour" onClick={onExit}>
                  <IconX size={18} aria-hidden />
                </ActionIcon>
              </Group>
            </Group>
            <div className="kit-tour-progress" aria-hidden>
              <div style={{ width: `${(pos.n / pos.m) * 100}%` }} />
            </div>
            {cameLine}
            <Title order={2} fz="1rem" fw={600} tabIndex={-1} ref={titleRef} className="kit-tour-title">
              {step.title}
            </Title>
            {/* The words at the size of the page's table text (0.9rem), so the card reads as the rows beside it do. */}
            <Text fz="0.9rem" className="kit-tour-say">
              {withMarks(step.say, marks, onMark)}
            </Text>
            {step.aside ? <step.aside /> : null}
            {step.next ? (
              <Text fz="0.9rem" className="kit-tour-next" data-testid="kit-tour-next">
                {step.next}
              </Text>
            ) : null}
            <Hood step={step} />
            {offer}
            {step.tryIt && present.tryIt ? (
              <div>
                <Button
                  color="brand"
                  variant="light"
                  className="kit-tour-control"
                  leftSection={<IconArrowRight size={16} aria-hidden />}
                  onClick={() => pressers.get(step.tryIt!.action)?.()}
                >
                  {step.tryIt.text}
                </Button>
              </div>
            ) : null}
            {step.chip && present.chip ? (
              <div>
                <Button
                  variant="subtle"
                  color="brand"
                  size="compact-sm"
                  onClick={() => {
                    const el = tryControl(step.chip!.action);
                    if (el) bringToHand(el, reduced);
                  }}
                >
                  {step.chip.text}
                </Button>
              </div>
            ) : null}
            {step.detail ? (
              <Text size="sm" className="muted">
                {step.detail}
              </Text>
            ) : null}
          </Stack>
          {buttons}
        </Stack>
      )}
      {arrow ? (
        <div
          className="kit-tour-arrow"
          data-side={arrow.side}
          style={{ ['--kit-tour-arrow-at' as string]: `${Math.round(arrow.at)}px` }}
          aria-hidden
        />
      ) : docked ? null : (
        <div className="kit-tour-pointer kit-tour-notch" data-kit-motion={ring} aria-hidden>
          <IconArrowDown size={20} />
        </div>
      )}
    </Paper>
  );
}
