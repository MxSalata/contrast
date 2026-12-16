import { ActionIcon, Button, Group, Menu, Paper, Stack, Text, Title } from '@mantine/core';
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
import { useEffect, useState, type RefObject } from 'react';
import type { TourPosition } from './controller';
import { bringToHand, pressers, toTry, tryControl, type Motion } from './motion';
import { useMenuHandOver } from './reveal';
import { TourButton } from './TourButton';
import { forwardLabel, type TourStep } from './types';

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
        <TourButton variant="default" rightSection={<IconChevronDown size={16} aria-hidden />}>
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
        <Menu.Item leftSection={<IconX size={16} aria-hidden />} onClick={onExit}>
          Exit tour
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
          color={turn ? undefined : 'brand'}
          variant={turn ? 'default' : undefined}
          rightSection={
            pos.last ? <IconCheck size={16} aria-hidden /> : <IconArrowRight size={16} aria-hidden />
          }
          onClick={onNext}
          data-testid="kit-tour-forward"
        >
          {forwardLabel(pos.last, turn)}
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
            <Title order={2} fz={17} tabIndex={-1} ref={titleRef} className="kit-tour-title">
              {step.title}
            </Title>
            <Text fz={15} className="kit-tour-say">
              {step.say}
            </Text>
            {offer}
          </div>
          {buttons}
        </div>
      ) : (
        <Stack gap="xs">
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
          <Title order={2} fz={22} tabIndex={-1} ref={titleRef} className="kit-tour-title">
            {step.title}
          </Title>
          <Text fz={18} className="kit-tour-say">
            {step.say}
          </Text>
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
          {buttons}
        </Stack>
      )}
      {docked ? null : (
        <div className="kit-tour-pointer kit-tour-notch" data-kit-motion={ring} aria-hidden>
          <IconArrowDown size={20} />
        </div>
      )}
    </Paper>
  );
}
