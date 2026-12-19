// The humidity chip's and panel's own words. Every figure, time, date and name in them is passed in from the answer;
// none is typed here.
import { BOARD_RAISING } from '@/api/words';

/** The chip's visible words, one per state. */
export const chipReplay = (hours: string) => `Humidity: damp spell, ${hours} (replay)`;
export const CHIP_REPLAY_DRY = 'Humidity: no damp spell (replay)';
export const chipLiveDry = (time: string) => `Humidity: no damp spell (live, ${time})`;
export const chipLiveDamp = (hours: string, time: string) =>
  `Humidity: damp spell now, ${hours} (live, ${time})`;
export const CHIP_NO_READINGS = 'Humidity: no readings';
export const chipStale = (time: string) => `Humidity: feed stale since ${time}`;
export const CHIP_OFF = 'Humidity: not available';

/** The chip's title text, after its visible words. */
export const OPEN_THE_SPELL = 'Open the damp spell.';
export const OPEN_THE_PANEL = 'Open the humidity panel.';
export const chipLiveTitle = (place: string, time: string, day: string) =>
  `Live readings for ${place}; last reading ${time} ${day}.`;
export const CHIP_EMPTY_TITLE = 'No humidity readings are stored.';

/** "1 hour", "11 hours". */
export const hoursText = (n: number) => `${n} ${n === 1 ? 'hour' : 'hours'}`;

/** The label of the replay: where the readings were recorded and the dates they are shown as. */
export const replayLabel = (recorded: string, shown: string) =>
  `Replay of recorded humidity (${recorded}), shown as ${shown}`;
/** The label line of the live source. */
export const liveLabel = (place: string, time: string, day: string) =>
  `Live readings for ${place}, hourly; last reading ${time} ${day}.`;
/** The place when the answer names none. */
export const THE_WAREHOUSE = 'the warehouse';

/** The panel. */
export const PANEL_HEADING = 'Evidence · damp spell';
/** The panel's title over the board: the contest's own name for the task. */
export const DIALOG_TITLE = 'Humidity alerts';
export const CLOSE = 'Close';

/** The panel's first line: the readings in one sentence, begun "Humidity alert:" when they hold a damp spell. */
const outdoor = (estimated: boolean) => (estimated ? 'estimated outdoor humidity' : 'outdoor humidity');
export const firstSpell = (
  estimated: boolean,
  place: string,
  threshold: number,
  hours: number,
  peak: number,
  ongoing: boolean,
) =>
  `Humidity alert: ${outdoor(estimated)} near ${place} ${ongoing ? 'has been' : 'was'} at or above ` +
  `${threshold}% for ${hoursText(hours)}, peak ${peak}%.`;
export const firstNoSpell = (estimated: boolean, place: string, threshold: number, minHours: number) =>
  `No humidity alert: ${outdoor(estimated)} near ${place} did not stay at or above ${threshold}% for ` +
  `${hoursText(minHours)} in a row.`;
/** Beside the first line: the source in use, and the last reading's time. */
export const FIRST_REPLAY = '(replay)';
export const firstLive = (time: string) => `(live, ${time})`;
export const firstStale = (time: string) => `(feed stale since ${time})`;
export const lastReading = (time: string, day: string, zone: string) =>
  `Last reading ${time} ${day}, warehouse time (${zone}).`;
export const spellAt = (place: string) => `Damp spell at ${place}`;
export const STILL_ABOVE = 'Still above at the last reading';
export const endedAt = (timeDay: string) => `Ended at ${timeDay}`;
export const RAISED_BY_KPI = 'Raised by the damp-spell KPI for the warehouse.';
export const RAISED_BY_API = 'Contrast created this issue in Supply Chain Orchestrator, for the warehouse.';
/** The board's own word while an issue is being raised: the panel says the same. */
export const STATE_RAISING = BOARD_RAISING;
export const STATE_ANALYSING = 'Analysing in Supply Chain Orchestrator.';
export const STATE_AWAITING = 'Awaiting a decision.';
export const STATE_DECIDING = 'Saving the decision in Supply Chain Orchestrator.';
/** The inspection task as the sentences below name it; those words open the task in Contrast's workflow view. */
export const AN_INSPECTION_TASK = 'An inspection task';
export const AN_INSPECTION_TASK_LOWER = 'an inspection task';
export const inspectionRequested = (time: string) =>
  `Inspection requested at ${time}. ${AN_INSPECTION_TASK} was sent to Supply Chain Orchestrator's worklist.`;
/**
 * After Inspect is pressed in this panel, what was asked and when, as the shortage's decided line says it: "Asked 14:40:
 * inspect the stock at CrunchCo Distribution Center."
 */
export const askedInspect = (time: string, place: string) => `Asked ${time}: inspect the stock at ${place}.`;
/** After the asked line once the decision is saved: the task it made. */
export const INSPECTION_TASK_SENT = "An inspection task was sent to Supply Chain Orchestrator's worklist.";
/**
 * The same once the answer names the decision task the choice was saved on, as the shortage names its decision task:
 * "Saved on decision task 83, and an inspection task was sent to Supply Chain Orchestrator's worklist." The number is
 * the decision task's, not the inspection task's, which the answer does not give.
 */
export const inspectionTaskSent = (decisionTaskId: string | null) =>
  decisionTaskId
    ? `Saved on ${decisionTaskWords(decisionTaskId)}, and an inspection task was sent to Supply Chain Orchestrator's worklist.`
    : INSPECTION_TASK_SENT;
/** The decision task as the sentence names it; those words open the task in Contrast's workflow view. */
export const decisionTaskWords = (decisionTaskId: string) => `decision task ${decisionTaskId}`;
export const NO_INSPECTION_NEEDED = 'No inspection needed.';
export const DECIDED_IN_WORKLIST = "Decided in Supply Chain Orchestrator's worklist.";
export const STATE_CANCELLED = 'This alert was withdrawn when Contrast was reset.';
export const NO_DECISION_HERE = 'No inspection decision for this spell in this workspace.';
export const NO_SPELL = 'No damp spell in these readings.';

/** The three facts of the spell: the group's name, then the figure and the line under it. */
export const HOURS_GROUP = 'Hours';
export const hoursAbove = (threshold: number, minHours: number) =>
  `at or above ${threshold}% outdoor humidity (the alert needs ${minHours} in a row)`;
export const PEAK_GROUP = 'Peak humidity';
export const percentText = (n: number) => `${n}%`;
export const peakAt = (timeDayDate: string | null) => (timeDayDate ? `peak, at ${timeDayDate}` : 'peak');
export const STARTED_GROUP = 'Started';
export const startedLine = (lastTime: string, lastDay: string, zone: string) =>
  `start of the spell; last reading ${lastTime} ${lastDay}, warehouse time (${zone})`;

/** The chart and its table. */
export const chartName = (n: number, from: string, to: string, spell: string) =>
  `Hourly outdoor humidity, ${n} readings from ${from} to ${to}, warehouse time; ${spell}.`;
export const chartSpell = (hours: number, threshold: number, peak: number) =>
  `${hours} hours at or above ${threshold}%, peak ${peak}%`;
export const CHART_NO_SPELL = 'no damp spell';
export const CHART_NO_READINGS = 'Hourly outdoor humidity: no readings are stored.';
export const peakMark = (peak: number) => `peak ${peak}%`;
export const SHOW_TABLE = 'Show the readings as a table';
export const HIDE_TABLE = 'Hide the table';
export const TABLE_CAPTION = 'Hourly outdoor humidity';
export const TABLE_TIME = 'Time';
export const TABLE_HUMIDITY = 'Humidity';

/** The source line: who recorded the readings and what they are. */
export const sourceModelled = (recordedBy: string, measure: string) =>
  `Source: ${recordedBy}. Hourly estimates of ${measure} near the warehouse, not measurements at the building.`;
export const sourceMeasured = (recordedBy: string, measure: string) =>
  `Source: ${recordedBy}. Hourly readings of ${measure} near the warehouse.`;
/** The answer's name for what is measured, in words; another value is printed as sent. */
export const MEASURES: Record<string, string> = { relative_humidity_2m: 'outdoor humidity' };
export const fetchedOn = (date: string) => `Fetched ${date}.`;
/** After the source line when the recording was read from the package itself (an install by the package manager). */
export const READ_FROM_PACKAGE = "Read from the package's own copy of the recording.";
/** Under the source line: how the readings come in, and what a read that fails does. */
export const FEED_HOW =
  "The readings come in through an Interoperability business service that Contrast adds to Supply Chain Orchestrator's production: it reads the weather feed over HTTP and stores each hour's reading.";
export const FEED_FAILS = 'A read that fails stores nothing, and the next one tries again.';

/** The replay's own check: what its file expects against what the answer found. */
const COUNT_WORDS = ['none', 'one', 'two'];
export const countWord = (n: number) => COUNT_WORDS[n] ?? String(n);
export const replayExpected = (expected: number, found: number) =>
  `The recorded weather is meant to raise ${countWord(expected)} inspection ` +
  `${expected === 1 ? 'decision' : 'decisions'}; this workspace has ${countWord(found)}.`;

/**
 * The panel's opening sentence while the readings hold a damp spell: what the alert is, why damp matters for the stock
 * and what each option means. The replay's says it is practice from recorded weather.
 */
const WHY_DAMP =
  'damp spells can soften biscuits and sweets in their packs, so Inspect asks for a check of the stock and ' +
  'Dismiss decides that none is needed.';
export const INTRO_REPLAY = `This is a practice alert from recorded weather, replayed as this week's: long ${WHY_DAMP}`;
export const INTRO_LIVE = `Long ${WHY_DAMP}`;

export const NOT_DAMAGE = 'This shows possible exposure, not damage. It never changes stock.';

/** The two options, what each means and what each does. */
export const OPTIONS = 'Options';
export const INSPECT = 'Inspect';
/** What Inspect means, naming whose stock: the place the answer gives. */
export const inspectMeans = (place: string) => `Ask for an inspection of the stock at ${place}.`;
export const INSPECT_DOES = "Sends one inspection task to Supply Chain Orchestrator's worklist.";
export const DISMISS = 'Dismiss';
export const DISMISS_MEANS = 'Choose not to inspect.';
export const DISMISS_DOES = 'Sends no task.';
export const DECIDE = 'Decide';
/** The one button under the cards, naming the card chosen, as the shortage's: "Decide: inspect". */
export const decideAs = (name: string) => `Decide: ${name.charAt(0).toLowerCase()}${name.slice(1)}`;
export const CHOOSE_AN_OPTION = 'Choose an option above.';
/** Beside the Decide button, before the press: what the press does, then that it is final. */
export const DECIDE_NOTE =
  'This records your choice in Supply Chain Orchestrator. A decision cannot be taken back.';
export const COMMENT = 'Comment (optional)';
export const COMMENT_MAX = 500;
export const VERSION_NOTE = 'One inspection task is recorded per damp spell; findings and follow-up are not.';
export const READ_ONLY_DEMO =
  'Read only on the demo: this decision belongs to the installation, not to your demo session.';
export const READ_ONLY_WORKSPACE =
  'Read only in this workspace: this decision is made in the base workspace.';

export const LOADING = 'Loading the humidity readings';
