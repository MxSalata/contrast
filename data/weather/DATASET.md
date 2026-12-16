# The humidity dataset: `data/weather/fixture.json`

## What it is

Contrast's own dataset, added to the contest's: a curated, re-dated replay of archived estimates for warehouse
`LOC-WARE-001`. It holds 48 hourly estimates of outdoor relative humidity at 2 m for the grid cell nearest the warehouse
of `locations.csv`, recorded from 13 Nov 2026 14:00 UTC to 15 Nov 2026 13:00 UTC and moved 26 days later, so the last
reading falls on the snapshot's Friday, 11 Dec 2026 at 13:00 UTC (08:00 in New York). With them is the outcome
Contrast's damp-spell rule derives from them: one spell from 03:00 to 13:00 UTC on 11 Dec, 11 hours at or above 80 per
cent, peak 86, still active at the last reading, and one inspection decision in the product's Issue Management. That
outcome is derived by the rule, not observed: nobody inspected anything.

In plain words: a curated, re-dated extract of a public weather archive, Open-Meteo's. From the archive come each
hour's relative humidity, the hour it was recorded and the grid cell it was answered for; the warehouse's coordinates
come from the contest's `locations.csv`. Contrast authored the rest: the choice of these 48 hours, the 26-day shift that
shows them as 9 to 11 Dec 2026, the file's descriptive fields, and the expected outcome, which its rule derives. The
readings were not taken on the dates shown: they were recorded 13 to 15 Nov 2026.

## Why it is there

The contest's data has no weather, and the humidity task needs readings for the warehouse. These are estimates of the
outside air near the building, not measurements inside it: they show possible exposure, not indoor conditions or
damaged stock, as the humidity panel says.

## Where each value comes from

| Key | Type | Meaning | Where it comes from |
|---|---|---|---|
| `what` | string | One sentence on what the file is | ours |
| `provider` | string | The archive and the variable | ours, in a fixed form |
| `requestedCoordinates` | {latitude, longitude, from} | The warehouse's coordinates | `locations.csv`, row `LOC-WARE-001` |
| `gridCoordinates` | {latitude, longitude, note} | The grid cell the archive answered for | the archive's answer |
| `recordedWindowUtc` | {first, last} | The 48 hours as recorded | the archive's answer |
| `shownAsUtc` | {first, last} | The same hours moved to end on the snapshot's Friday morning | `recordedWindowUtc` plus `shiftDays` |
| `shiftDays` | integer | Days added to every hour | ours: 26 |
| `fetchedOn` | date | The day of the archive request | ours |
| `locationId` | string | The warehouse the readings belong to | `locations.csv` |
| `licence`, `credit` | string | The data's licence and the credit it asks for | Open-Meteo's licence page |
| `readings[]` | {observedAt, recordedAt, relativeHumidityPct} | One row per hour, in order, no gaps | `recordedAt` and the value from the archive; `observedAt` is `recordedAt` plus `shiftDays` |
| `expected` | {with, exposureEpisodes[], decision} | What the readings must give at 80 per cent and 3 hours | derived by the damp-spell rule from the readings |

## How Contrast uses it

With Docker, the container `weather` serves this file at `http://weather/fixture.json` on Contrast's own network, and
the weather service in the product's production reads it over HTTP; with IPM the package's own copy is read. The
readings are stored as rows of source `fixture`, the damp-spell rule finds the spell, and the product's Issue
Management gets one inspection decision. The first start compares the result with `expected`, read from the package's
own copy, and stops, naming the field, when they differ.

## How it is checked

- `SHA256SUMS` beside it: every start that replays the file checks the package's copy against it, and on the Docker
  route the recording read from the feed too, with the same SHA-256 code as the contest's data. A mismatch stops the
  start at its humidity step.
- `python3 -I scripts/data/humidity.py --check`, offline: every key with its type, the 48 hours in order, each shown
  hour 26 days after its recorded hour, the windows, every value a whole number from 0 to 100, the coordinates against
  `locations.csv` when it is there, and `expected` against the rule computed again by the script.

## How to make it again

`python3 -I scripts/data/humidity.py --fetch --out DIR` asks the archive again for the recorded window and the
warehouse's coordinates, rebuilds the file the same way, prints what differs, and writes the candidate only into `DIR`.
It needs the network, no key and no account. The archive may revise its values, so a new fetch need not match; the
committed file is what Contrast runs on, and replacing it is a reviewed change.

## Licence and credit

The readings are Open-Meteo API data, offered under Attribution 4.0 International (CC BY 4.0),
https://creativecommons.org/licenses/by/4.0/. Credit, as Open-Meteo asks, with a link to https://open-meteo.com/:
"Weather data by Open-Meteo.com". Open-Meteo's licence page names the source of its archive: "Weather reanalysis, air
quality forecasts and elevation data from Copernicus Climate Change Service C3S". Changes made: the hours are moved 26
days later, and `expected` is derived by Contrast's rule. This file is an exception to the repository's MIT licence,
which covers the code.
