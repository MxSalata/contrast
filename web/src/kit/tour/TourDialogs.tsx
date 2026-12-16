import { Badge, Button, Group, Paper, Radio, SimpleGrid, Stack, Text, Title } from '@mantine/core';
import { IconCheck, IconList, IconPlayerPlay, IconX } from '@tabler/icons-react';
import { useEffect, useRef, useState } from 'react';
import { createPortal } from 'react-dom';
import { useTour, useTourContext } from './context';
import { positionOf, stepsIn } from './controller';
import { focusFrom, tourSelector } from './reveal';
import { TourButton } from './TourButton';
import { finishFor, routeById, stepAt, tourMinutes, type TourChapter } from './types';

const steps = (n: number) => (n === 1 ? '1 step' : `${n} steps`);

/** The welcome: what the app is, a choice of route when there is more than one, and the three ways out. */
export function Welcome() {
  const { tour, store, options } = useTourContext();
  const initial = useTour((s) => s.progress.route);
  const [route, setRoute] = useState(initial);
  const { begin, notNow, dontShowAgain } = store.getState();
  const words = (id: string) => {
    const r = routeById(tour, id)!;
    const n = tour.order[id].length;
    const time = r.estimate === false ? '' : `, about ${tourMinutes(tour, id)} min`;
    return `${steps(n)}${time}.${r.blurb ? ` ${r.blurb}` : ''}`;
  };
  return (
    <Stack gap="md">
      {options.welcomeIntro ? <div>{options.welcomeIntro}</div> : null}
      {tour.routes.length > 1 ? (
        <Radio.Group value={route} onChange={setRoute} label="Choose a tour">
          <SimpleGrid cols={{ base: 1, sm: Math.min(3, tour.routes.length) }} spacing="sm" mt="xs">
            {tour.routes.map((r) => (
              <Radio.Card key={r.id} value={r.id} className="kit-tour-route-card" p="sm" radius="md">
                <Group gap="sm" wrap="nowrap" align="flex-start">
                  <Radio.Indicator color="brand" />
                  <div>
                    <Text fw={600}>{r.label}</Text>
                    <Text size="sm">{words(r.id)}</Text>
                  </div>
                </Group>
              </Radio.Card>
            ))}
          </SimpleGrid>
        </Radio.Group>
      ) : (
        <Text size="sm">{words(tour.routes[0].id)}</Text>
      )}
      <Group gap="sm" wrap="wrap">
        <TourButton
          color="brand"
          leftSection={<IconPlayerPlay size={16} aria-hidden />}
          onClick={() => begin(route)}
          data-autofocus
        >
          Start the tour
        </TourButton>
        <TourButton variant="default" onClick={notNow}>
          Explore on my own
        </TourButton>
      </Group>
      <div>
        <Button variant="subtle" color="gray" size="compact-sm" onClick={dontShowAgain}>
          Don&apos;t show again
        </Button>
      </div>
    </Stack>
  );
}

/** The chapter picker: every chapter on a route, by group, with its steps on the current route, finished and Current. */
export function Chapters() {
  const { tour, store } = useTourContext();
  const progress = useTour((s) => s.progress);
  const pos = positionOf(tour, progress);
  const listed = tour.chapters.filter((c) =>
    Object.values(tour.order).some((o) => o.some((p) => p.startsWith(`${c.id}/`))),
  );
  const groups: (string | undefined)[] = [];
  for (const c of listed) if (!groups.includes(c.group)) groups.push(c.group);
  groups.sort((a, b) => (a === undefined ? -1 : b === undefined ? 1 : 0));
  const item = (c: TourChapter) => {
    const done = progress.completed.includes(c.id);
    const current = pos?.chapter.id === c.id;
    const n = stepsIn(tour, c.id, progress.route);
    return (
      <li key={c.id}>
        <TourButton
          variant={current ? 'light' : 'default'}
          color={current ? 'brand' : undefined}
          fullWidth
          justify="space-between"
          onClick={() => store.getState().chooseChapter(c.id)}
          aria-label={`${c.title} ${steps(n)}${done ? ' (finished)' : ''}${current ? ' Current' : ''}`}
          rightSection={
            <Group gap={6} wrap="nowrap">
              {done ? <IconCheck size={16} aria-hidden /> : null}
              {current ? (
                <Badge size="sm" color="brand" variant="light" style={{ textTransform: 'none' }}>
                  Current
                </Badge>
              ) : null}
            </Group>
          }
          styles={{ label: { flex: 1, justifyContent: 'space-between', gap: 8 } }}
        >
          <span>{c.title}</span>
          <Text span size="sm" className="muted" fw={400}>
            {steps(n)}
          </Text>
        </TourButton>
      </li>
    );
  };
  return (
    <Stack gap="sm">
      {groups.map((group) => {
        const id = `kit-tour-group-${group ?? 'none'}`;
        const list = (
          <Stack gap={4} component="ul" style={{ listStyle: 'none', padding: 0, margin: 0 }}>
            {listed.filter((c) => c.group === group).map(item)}
          </Stack>
        );
        return group === undefined ? (
          <div key={id}>{list}</div>
        ) : (
          <div key={id} role="group" aria-labelledby={id}>
            <Text id={id} size="xs" fw={700} tt="uppercase" className="muted" mb={4}>
              {group}
            </Text>
            {list}
          </div>
        );
      })}
      <Group>
        <TourButton
          variant="subtle"
          color="gray"
          leftSection={<IconX size={16} aria-hidden />}
          onClick={() => store.getState().exit()}
        >
          Exit tour
        </TourButton>
      </Group>
    </Stack>
  );
}

/**
 * The finish card, in place of the last step's card: what the route showed, and what to do next. It stands where the
 * last step's card stood, before its section, when that is still on the page; else at the foot of the screen.
 */
export function Finish() {
  const { tour, store, options, role } = useTourContext();
  const route = useTour((s) => s.progress.route);
  const titleRef = useRef<HTMLHeadingElement | null>(null);
  const [host] = useState(() => {
    const d = document.createElement('div');
    d.className = 'kit-tour-host';
    return d;
  });
  useEffect(() => {
    const last = stepAt(tour, tour.order[route]?.at(-1))?.step.target;
    const el = last ? document.querySelector<HTMLElement>(tourSelector(last)) : null;
    if (el) el.insertAdjacentElement('beforebegin', host);
    else {
      host.classList.add('kit-tour-host-floating');
      document.body.append(host);
    }
    const timer = window.setTimeout(() => titleRef.current && focusFrom(titleRef.current), 0);
    return () => {
      window.clearTimeout(timer);
      host.remove();
    };
  }, [host, route, tour]);
  const exit = () => store.getState().exit();
  return createPortal(
    <Paper
      className="kit-tour-card kit-tour-card-enter"
      role="region"
      aria-label="Tour"
      withBorder
      shadow="sm"
      p="md"
      maw={720}
      onKeyDown={(e) => {
        if (e.key === 'Escape') exit();
      }}
    >
      <Stack gap="sm">
        <Title order={2} fz={22} tabIndex={-1} ref={titleRef} className="kit-tour-title">
          That is the tour.
        </Title>
        <Text fz={18}>{finishFor(routeById(tour, route), role)}</Text>
        <Group gap="sm" wrap="wrap">
          <TourButton color="brand" onClick={exit}>
            Explore on my own
          </TourButton>
          <TourButton
            variant="default"
            leftSection={<IconList size={16} aria-hidden />}
            onClick={() => store.getState().openChapters()}
          >
            Choose a chapter
          </TourButton>
          {options.finishActions}
        </Group>
      </Stack>
    </Paper>,
    host,
  );
}
