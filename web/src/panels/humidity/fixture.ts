// The folder's local fixture for its tests: the replay's answer built from the repository's weather file and
// locations.csv, read from the repository's root (the tests run in web/). The page itself never loads this module.
import { readFileSync } from 'node:fs';
import { resolve } from 'node:path';
import { weatherFixture } from './replay';

const repository = (path: string) => readFileSync(resolve(process.cwd(), '..', path), 'utf8');

/** The warehouse's time zone, as GET /workspace gives it on the snapshot. */
export const TIME_ZONE = 'America/New_York';

export const {
  FILE,
  READINGS,
  EXPECTED_EPISODE,
  DECISION_ISSUE_ID,
  awaitingDecision,
  replay,
  live,
  noReadings,
} = weatherFixture(repository('data/weather/fixture.json'), repository('data/dataset/locations.csv'));
