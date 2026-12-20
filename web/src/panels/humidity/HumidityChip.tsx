// The humidity chip for the header: the newest spell of the source in use in a few words, the page's tooltip carrying
// the readings' label, and a link to the panel. Nothing is drawn until the workspace's answer carries a humidity status.
import { IconDroplet } from '@tabler/icons-react';
import type { ReactNode } from 'react';
import { useWorkspaceInfo } from '@/api/hooks';
import { Hint } from '@/kit/components/Hint';
import { useHumidityStatus } from './hooks';
import { chipAttention, chipName, chipState, chipText, type WeatherStatus } from './status';
import './humidity.css';

export const HUMIDITY_PATH = '/humidity';
export const HUMIDITY_HREF = '#/humidity';

/** The chip itself, for a status and the warehouse's time zone. */
export function ChipLink({ status, timeZone }: { status: WeatherStatus; timeZone: string }) {
  const name = chipName(status, timeZone);
  const state = chipState(status);
  // Explained like the rule chips beside it: the page's one tooltip, its words already the link's name.
  return (
    <Hint label={name} describes={false} testId="header-humidity-tooltip">
      <a
        href={HUMIDITY_HREF}
        className="hum-chip"
        data-state={state}
        data-attention={chipAttention(status) ? 'true' : undefined}
        data-testid="humidity-chip"
        data-kit-tour="humidity"
        aria-label={name}
      >
        <IconDroplet size={14} aria-hidden className="hum-chip-icon" />
        <span>{chipText(status, timeZone)}</span>
      </a>
    </Hint>
  );
}

/**
 * The header's chip: GET /weather/status once it has answered, else the workspace's own humidity status; null while
 * the workspace's answer has none.
 */
export function HumidityChip() {
  const info = useWorkspaceInfo();
  const status = useHumidityStatus();
  const timeZone = info.data?.rules.timeZone;
  if (!status || !timeZone) return null;
  return <ChipLink status={status} timeZone={timeZone} />;
}

/** The chip for the header's slot once the workspace has a humidity status, else undefined so no box is drawn. */
export function useHumidityChip(): ReactNode | undefined {
  const info = useWorkspaceInfo();
  return info.data?.humidity ? <HumidityChip /> : undefined;
}
