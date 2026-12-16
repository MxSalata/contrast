import { Menu } from '@mantine/core';
import { IconChevronDown, IconList, IconPlayerPlay, IconRotate } from '@tabler/icons-react';
import { useTour, useTourContext } from './context';
import { positionOf } from './controller';
import { useMenuHandOver } from './reveal';
import { TourButton } from './TourButton';

/**
 * The tour's menu, for a page header or a help area: "Resume tour" while a tour left part way waits on this device,
 * else "Tour"; resume where it was left, start or restart it from the welcome, or open one chapter.
 */
export function TourMenu() {
  const { tour, store } = useTourContext();
  const progress = useTour((s) => s.progress);
  const phase = useTour((s) => s.phase);
  const pos = positionOf(tour, progress);
  const started = !!pos || progress.completed.length > 0 || progress.dismissed;
  const { menu, handOver } = useMenuHandOver();
  const { resume, openWelcome, openChapters } = store.getState();
  return (
    <Menu shadow="md" width={260} position="bottom-end" withinPortal {...menu}>
      <Menu.Target>
        <TourButton variant="default" rightSection={<IconChevronDown size={16} aria-hidden />}>
          {phase === 'closed' && pos ? 'Resume tour' : 'Tour'}
        </TourButton>
      </Menu.Target>
      <Menu.Dropdown>
        <Menu.Label>The tour</Menu.Label>
        {pos ? (
          <Menu.Item
            className="kit-tour-control"
            leftSection={<IconPlayerPlay size={16} />}
            onClick={handOver(resume)}
          >
            Resume the tour
          </Menu.Item>
        ) : null}
        <Menu.Item
          className="kit-tour-control"
          leftSection={started ? <IconRotate size={16} /> : <IconPlayerPlay size={16} />}
          onClick={handOver(openWelcome)}
        >
          {started ? 'Restart the tour' : 'Start the tour'}
        </Menu.Item>
        <Menu.Item
          className="kit-tour-control"
          leftSection={<IconList size={16} />}
          onClick={handOver(openChapters)}
        >
          Choose a chapter
        </Menu.Item>
      </Menu.Dropdown>
    </Menu>
  );
}
