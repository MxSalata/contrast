// The words of the workflow view: Contrast's own list of the workflow tasks Supply Chain Orchestrator holds for the
// workspace, and one task among them. A task is the product's; the role it is routed to answers it, never a person.
import { count } from '@/api/format';
import type { LostPart, Task, TaskKind } from '@/api/types';
import { shortOf } from '@/api/words';

/** The header's entry. */
export const WORKFLOW = 'Workflow';
/** After the header's count, for a screen reader: what the figure counts. */
export const TO_ANSWER = ' to answer';
export const WORKFLOW_HINT =
  "Contrast's page of the workflow tasks Supply Chain Orchestrator holds for this workspace.";

type Counted = Pick<Task, 'kind' | 'readOnly' | 'roleLabel' | 'title'>;
/** A name as it reads inside a sentence: a capitalised first word lowered ("Candy canes"), an id or acronym kept. */
const lowerFirst = (s: string) => (/^[A-Z][^A-Z]/.test(s) ? s.charAt(0).toLowerCase() + s.slice(1) : s);
/**
 * What a decision task is about, from its title in the product's worklist: "candy canes" for "Candy canes short: 3 due
 * now blocked", the part's id for "Shortage of PART001" or "PART001 short: ...", "the damp spell" for a damp spell's.
 */
export function decisionSubject(task: Pick<Task, 'kind' | 'title'>): string {
  if (task.kind === 'humidity_decision') return 'the damp spell';
  const short = /^(.+?) short:/.exec(task.title);
  if (short) return lowerFirst(short[1]);
  const of = /^Shortage of (.+)$/.exec(task.title);
  return of ? of[1] : task.title;
}
/** Names in a sentence: "a", "a and b", "a, b and c". */
const listed = (names: string[]) =>
  names.length <= 1 ? (names[0] ?? '') : `${names.slice(0, -1).join(', ')} and ${names[names.length - 1]}`;
/** "1 task waits", "2 tasks wait". */
const waits = (n: number, one: string, many: string) =>
  `${count(n)} ${n === 1 ? `${one} waits` : `${many} wait`}`;
/**
 * What the header's count holds, from the open tasks of the answer, so the figure never reads as the result of the
 * reader's last press: the decisions with what each is about, then the packing and the inspections with the role each
 * is routed to ("1 task waits for a decision: candy canes. 2 packing tasks wait for the packer."). A read-only copy is
 * neither counted nor named.
 */
export function whatWaits(open: readonly Counted[]): string {
  const mine = open.filter(answerable);
  const lines: string[] = [];
  const decisions = mine.filter((t) => t.kind === 'shortage_decision' || t.kind === 'humidity_decision');
  if (decisions.length > 0)
    lines.push(
      `${waits(decisions.length, 'task', 'tasks')} for a decision: ${listed([...new Set(decisions.map(decisionSubject))])}.`,
    );
  for (const [kind, one, many] of [
    ['packing', 'packing task', 'packing tasks'],
    ['inspection', 'inspection', 'inspections'],
  ] as const) {
    const of = mine.filter((t) => t.kind === kind);
    for (const role of [...new Set(of.map((t) => t.roleLabel))])
      lines.push(
        `${waits(of.filter((t) => t.roleLabel === role).length, one, many)} for the ${role.toLowerCase()}.`,
      );
  }
  if (lines.length === 0) lines.push('Nothing to answer on this page.');
  return lines.join(' ');
}
/**
 * The header entry's name for assistive technology while it shows a count: the word it shows, then what the count
 * holds, so the figure is said once ("Workflow: 2 tasks wait for a decision: candy canes and the damp spell."). The
 * name holds the entry's visible "Workflow 2" word for word, punctuation aside: where the first sentence counts every
 * open task it follows the word directly; where tasks of several kinds wait, the whole count comes first ("Workflow:
 * 3 tasks wait in all. 2 tasks wait for a decision: candy canes. 1 packing task waits for the packer.").
 */
export function entryName(open: readonly Counted[]): string {
  const total = open.filter(answerable).length;
  const what = whatWaits(open);
  return what.startsWith(`${count(total)} `)
    ? `${WORKFLOW}: ${what}`
    : `${WORKFLOW}: ${waits(total, 'task', 'tasks')} in all. ${what}`;
}
/** The header entry's tooltip: what its count holds, then what the page is. */
export const workflowHint = (open: readonly Counted[]) => `${whatWaits(open)} ${WORKFLOW_HINT}`;
/**
 * The tasks page's line beside the filter: the tasks this page answers, in the header's own words, then the open tasks
 * this page shows without answering them (an inspection, answered in the product; a read-only copy), so the filter's
 * "All · N open" and the header's count are seen to add up.
 */
export const waitingLine = (open: readonly Counted[], onlyViewed: number) =>
  `${whatWaits(open)}${
    onlyViewed > 0
      ? ` ${count(onlyViewed)} more ${onlyViewed === 1 ? 'is' : 'are'} answered in Supply Chain Orchestrator; this page shows ${onlyViewed === 1 ? 'it' : 'them'}.`
      : ''
  }`;
/** Whether this page can answer a task: every task but a read-only copy. */
export const answerable = (task: Pick<Task, 'kind' | 'readOnly'>) => !task.readOnly;

/** The list's frame. */
export const TASKS_EYEBROW = 'Supply Chain Orchestrator · workflow';
export const TASKS_TITLE = 'Workflow tasks';
export const TASKS_INTRO =
  "The tasks Supply Chain Orchestrator's workflow holds for this workspace, each routed to the role that answers it. Contrast reads them from the product every 5 seconds while this page is open.";
export const TASKS_ORDER = 'Decisions first, then packing, then inspections; the longest waiting first';
export const LOADING_TASKS = 'Reading the workflow tasks';
export const ALL_TASKS = 'All workflow tasks';
/** One task's page before its answer, and in place of a task it cannot show. */
export const workflowTask = (taskId: string) => `Workflow task ${taskId}`;
export const LOADING_TASK = 'Reading the workflow task';
export const NO_SUCH_TASK = 'No such workflow task';
export const TASK_NOT_READ = 'The workflow task could not be read';
/** A task's link from the list; its name for assistive technology starts with the words shown and adds the task. */
export const OPEN_TASK = 'Open task';
/** A task this page cannot answer opens to be read: "View". */
export const VIEW_TASK = 'View';
export const openTaskName = (task: Pick<Task, 'taskId' | 'title'>, state: string, words = OPEN_TASK) =>
  `${words} ${words === OPEN_TASK ? '' : 'task '}${task.taskId}: ${task.title}, ${state}`;
/** On a task this page cannot answer: who answers it, and where. */
export const answeredIn = (task: Pick<Task, 'roleLabel'>) =>
  `The ${task.roleLabel.toLowerCase()} answers it in Supply Chain Orchestrator`;

/** The filter by role: every open task, or those routed to one role, each with its count. */
export const FILTER_LABEL = 'Show the open tasks routed to';
export const filterAll = (n: number) => `All · ${n} open`;
export const filterRole = (label: string, n: number) => `${label} · ${n}`;

/** What the list says with nothing to show. */
export const NO_OPEN_TASK = 'No workflow task is open for this workspace in Supply Chain Orchestrator.';
export const NO_TASK_SIMULATED =
  "This demo simulates the product's issues for visitors, so no workflow task is open: decisions are made in the shortage view.";
export const noTaskForRole = (label: string) => `No open task is routed to the ${label.toLowerCase()}.`;
/** Under the empty list: how tasks come to exist, for every role or for one. */
export const HOW_TASKS_COME =
  'A decision task appears here once a shortage is analysed, and a packing task after you release orders.';
export const HOW_DECISION_TASKS_COME = 'A decision task appears here once a shortage is analysed.';
export const HOW_PACKING_TASKS_COME = 'Packing tasks appear here after you release orders.';
/** The sentence under the empty list by the filter: every role, the warehouse manager's or the packer's. */
export const howTasksCome = (filter: string) =>
  filter === 'all' ? HOW_TASKS_COME : filter === 'Packer' ? HOW_PACKING_TASKS_COME : HOW_DECISION_TASKS_COME;

/** The fold of the tasks answered lately, with how many it holds. */
export const ANSWERED_LATELY = 'Answered in the last 24 hours';
export const answeredCount = (n: number) => `${n} answered`;
export const NONE_ANSWERED = 'No task was answered in the last 24 hours.';
/** The same under a role's filter: tasks of other roles may have been answered. */
export const noneAnswered = (filter: string) =>
  filter === 'all'
    ? NONE_ANSWERED
    : `No task routed to the ${filter.toLowerCase()} was answered in the last 24 hours.`;

/** A task's kind, as its chip names it. */
export const KIND_WORDS: Record<TaskKind, string> = {
  shortage_decision: 'Decision',
  humidity_decision: 'Decision',
  packing: 'Packing',
  inspection: 'Inspection',
};

/** What the task belongs to, as the link to it says. */
export const BELONGS_SHORTAGE = 'Shortage';
export const BELONGS_HUMIDITY = 'Humidity alert';
/** A release, in the list's word; its id is in the task's facts, behind "Details". */
export const BELONGS_RELEASE = 'Release';

/**
 * How many answers the task takes: a decision's choices, or the task's own actions, named as the answers they are so
 * that none reads as the task's state ("Answers: Done or Withdrawn").
 */
export function answersWords(task: Pick<Task, 'choices' | 'actions'>): string | null {
  if (task.choices && task.choices.length > 0)
    return task.choices.length === 1 ? '1 choice' : `${task.choices.length} choices`;
  if (task.actions.length > 0) return `Answers: ${task.actions.join(' or ')}`;
  return null;
}

/** The task's number in the product. */
export const taskNumber = (taskId: string) => `task ${taskId}`;

/** Where the task is routed: the role in plain words, with the product's own role name beside. */
export const routedTo = (task: Pick<Task, 'roleLabel' | 'role'>) =>
  `Routed to: ${task.roleLabel} (${task.role})`;
/**
 * The workflow user the product records when Contrast's server answers a task of this kind: the user it answers for,
 * whom nobody signs in as. The inspection task is not here: its form names its own user.
 */
export const ANSWERED_AS: Record<Exclude<TaskKind, 'inspection'>, string> = {
  shortage_decision: 'contrast_sam',
  humidity_decision: 'contrast_sam',
  packing: 'contrast_packer',
};
/** After the role, on a task this page can answer: nobody signs in, and the workflow user the record names. */
export const routedNoSignIn = (kind: Exclude<TaskKind, 'inspection'>) =>
  kind === 'packing'
    ? `No personal sign-in is needed. Contrast's server records your answer as the workflow user ${ANSWERED_AS[kind]}.`
    : `No personal sign-in is needed. Contrast's server submits your choice as the workflow user ${ANSWERED_AS[kind]}.`;

/** The state a task is shown in, in words: waiting on its role, being recorded, done or ended. */
export const WAITING_WORDS: Record<TaskKind, string> = {
  shortage_decision: 'Waiting for a decision',
  humidity_decision: 'Waiting for a decision',
  packing: 'Waiting to start',
  inspection: 'Waiting for the inspection',
};
export const BEING_RECORDED = 'Being recorded';
export const DONE = 'Done';
export const WITHDRAWN = 'Withdrawn';
export const ENDED = 'Ended without an answer';
/** A task the product closed with something that is not one of its own answers, such as its worklist's Approve. */
export const answeredWith = (answer: string) => `Answered ${answer}`;

/** How long a task has waited, from its creation in the product: "waiting 6 min", "waiting 2 h", "waiting 1 day". */
export function waitingFor(ms: number): string {
  const minutes = Math.floor(Math.max(0, ms) / 60_000);
  if (minutes < 1) return 'waiting under a minute';
  if (minutes < 60) return `waiting ${minutes} min`;
  const hours = Math.floor(minutes / 60);
  if (hours < 24) return `waiting ${hours} h`;
  const days = Math.floor(hours / 24);
  return `waiting ${days} ${days === 1 ? 'day' : 'days'}`;
}

/** When the product made the task and when it was answered, in the warehouse's time zone. */
export const openedAt = (time: string) =>
  `Opened in Supply Chain Orchestrator at ${time}, the warehouse's time.`;
export const opened = (time: string) => `opened ${time}`;
export const answeredAt = (time: string) => `answered ${time}`;

/** A task's answer as the product records it: a decision's letter with its choice's name, else the action. */
export function answerWords(task: Pick<Task, 'answer' | 'choices'>): string | null {
  if (!task.answer) return null;
  const choice = task.choices?.find((c) => c.letter === task.answer);
  return choice ? `${choice.letter}, ${choice.name}` : task.answer;
}
export const answerLine = (answer: string) => `Answer: ${answer}`;
/** The workflow user the product records on an answered task: a user of the workflow, never the person who chose. */
export const recordedOn = (userName: string) => `recorded on the workflow user ${userName}`;

/** One task's facts. */
export const eyebrowOf = (task: Pick<Task, 'kind' | 'taskId'>) =>
  `${KIND_WORDS[task.kind]} · task ${task.taskId} in Supply Chain Orchestrator`;
export const FACT_ABOUT = 'About';
export const FACT_STATUS = 'Status in Supply Chain Orchestrator';
export const FACT_OPENED = 'Opened';
export const FACT_ANSWERED = 'Answered';
export const FACT_ANSWER = 'Answer';
export const FACT_RECORDED = 'Recorded on';
export const NOT_YET = 'Not yet';
export const workflowUser = (userName: string) => `the workflow user ${userName}`;
export const SEE_SHORTAGE = 'See the shortage';
export const SEE_HUMIDITY = 'See the humidity alert';
export const OPEN_PACKING_LIST = 'Open the packing list of this release';

/** The foot of the list: the same tasks in the product's own list, which an administrator opens. */
export const ADMIN_LIST_LEAD = "For a developer: the same tasks in the product's own list, ";
export const ADMIN_LIST_LINK = "the Management Portal's Workflow Worklist";

/** A decision task's form: the choices of its issue, each a button that answers the task. */
export const chooseOne = (taskId: string) => `Choose one card, then Decide: it answers task ${taskId}`;
export const CHOOSE_SHORTAGE =
  "Choose a resolution for this shortage. Contrast submits your choice through Supply Chain Orchestrator's issue workflow call, which completes the linked decision task.";
export const CHOOSE_HUMIDITY =
  "Choose whether to inspect after this damp spell. Contrast submits your choice through Supply Chain Orchestrator's issue workflow call, which completes the linked decision task.";
/** A choice's button: its letter and its name, as the product's issue holds them. */
export const choiceButton = (letter: string, name: string) => `${letter} · ${name}`;
/**
 * What a choice about a shipment gains and costs once the shipment is received, in the shortage view's figures: "113
 * more orders ready, 240 baskets"; "10 orders ready now become short of gingerbread cookies, 16 baskets".
 */
export const GAINS = 'Gains:';
export const COSTS = 'Costs:';
export const gainsLine = (orders: number, baskets: number) =>
  `${count(orders)} more ${orders === 1 ? 'order' : 'orders'} ready, ${count(baskets)} ${baskets === 1 ? 'basket' : 'baskets'}`;
export function costsLine(
  orders: number,
  baskets: number,
  lostByPart: LostPart[] | null | undefined,
): string {
  if (orders === 0) return 'No order that is ready now becomes short';
  const what =
    orders === 1 ? '1 order ready now becomes short' : `${count(orders)} orders ready now become short`;
  return `${what}${shortOf(lostByPart)}, ${count(baskets)} ${baskets === 1 ? 'basket' : 'baskets'}`;
}
/**
 * A choice's sentence with the shipment it names in place of the product's "a shipment of the part": "Ask the dock
 * whether the shipment of 117 packs of candy canes from Prairie Crunch Snacks has arrived." `shipment` is that
 * shipment in words, or the ingredient alone where the choice names none ("a shipment of candy canes").
 */
export const PART_PHRASE = 'a shipment of the part';
export const namedShipment = (sentence: string, shipment: string) => sentence.replace(PART_PHRASE, shipment);
export const shipmentFrom = (what: string, supplierName: string) =>
  `the shipment of ${what} from ${supplierName}`;
export const shipmentOfPart = (part: string) => `a shipment of ${part}`;
/** Under the gains and costs: the condition they hold under, as the shortage view's block says it. */
export const ifReceived = (condition: string) => `If the shipment is received, ${condition}.`;

/** What the form knows around a decision before its choices. */
export const AROUND_HEADING = 'What Contrast knows';
export const LOADING_SHORTAGE = 'Reading the shortage';
export const LOADING_HUMIDITY = 'Reading the humidity alert';
export const SHORTAGE_NOT_READ = 'The shortage could not be read, so no choice is offered here.';
export const HUMIDITY_NOT_READ = 'The humidity alert could not be read, so no choice is offered here.';
/**
 * A decision task the product has closed with one of its choices, whose decision Contrast could not read: the product's
 * fact, and no word of whether Contrast has recorded it.
 */
export const closedShortageNotRead = (taskId: string, answer: string) =>
  `Task ${taskId} was answered ${answer} in Supply Chain Orchestrator; the shortage could not be read, so this page cannot say whether Contrast has recorded it.`;
export const closedHumidityNotRead = (taskId: string, answer: string) =>
  `Task ${taskId} was answered ${answer} in Supply Chain Orchestrator; the humidity alert could not be read, so this page cannot say whether Contrast has recorded it.`;
/** An open decision task whose issue does not wait for a choice as the task shows it: where the decision stands. */
export const NOT_DECIDABLE_SHORTAGE =
  'No choice can be sent from here now: the shortage view shows where this decision stands.';
export const NOT_DECIDABLE_HUMIDITY =
  'No choice can be sent from here now: the humidity alert shows where this decision stands.';

/** While the product records the answer: the choice pressed and when, where it was pressed here. */
export function recordingLine(taskId: string, pressed: { choice: string; time: string } | null): string {
  const rest = `Supply Chain Orchestrator is recording the choice on task ${taskId} and closing its issue. The other choices are off until it answers.`;
  return pressed ? `${pressed.choice}, pressed ${pressed.time}. ${rest}` : rest;
}
/** Once the product has answered: the task's answer as the product holds it. */
export const taskAnswered = (taskId: string, answer: string) =>
  `Task ${taskId} answered ${answer} in Supply Chain Orchestrator.`;
/** A task answered while its form was open, with no press sent from this page. */
export const ANSWERED_ELSEWHERE = 'Answered elsewhere';
export const ANSWERED_ELSEWHERE_LINE =
  'It was answered while this page was open; nothing was sent from here.';
/** Beside the worklist's sentence: where a new decision can be opened. */
export const TRY_IN_SHORTAGE = 'Try again in the shortage view';

/** The fold of the task as the product holds it: its subject, its message word for word, and its own actions. */
export const AS_PRODUCT_HOLDS = 'The task as the product holds it';
export const HOLDS_SUBJECT = 'Subject';
export const HOLDS_MESSAGE = 'Message';
export const HOLDS_ACTIONS = 'Its own actions';
export const NO_OWN_ACTIONS =
  "None: a decision task takes its issue's choices, sent through the product's issue workflow call.";
export const ADMIN_LIST_FOLD = "The same task in the product's own list, ";

/**
 * A packing task's form: the release in four figures, its totals by ingredient, then the task's own two actions. A
 * cancelled release reserves nothing, so its units are only units.
 */
export const RELEASE_FIGURES = {
  orders: 'Orders',
  baskets: 'Baskets',
  units: 'Units reserved',
  unitsCancelled: 'Units',
  lots: 'Lots to pick from',
} as const;
export const LOADING_RELEASE = 'Reading the release';
export const RELEASE_NOT_READ = 'The release could not be read, so no action is offered here.';
/** The heading over the two actions, which also names their group. */
export const ownActions = (taskId: string) => `The task's own actions: each button answers task ${taskId}`;
/** Beside each button: the action the product records on the task, as the task itself names it. */
export const taskAction = (action: string) => `Task action: ${action}`;
/** Under "Cancel release": what the press does to the task, and that the release's own dialog asks first. */
export const withdrawsLine = (orders: number) =>
  `Cancelling the release withdraws this task. The release's dialog asks first; its ${count(orders)} ${orders === 1 ? 'order returns' : 'orders return'} to the board in their plan state.`;
/** While the product records a packing task's answer sent from this page. */
export const recordingStarted = (taskId: string, pressed: string | null) =>
  `${pressed ? `Mark packing started, pressed ${pressed}. ` : ''}Supply Chain Orchestrator is recording Started on task ${taskId}. Cancel release is off until it answers.`;
export const recordingWithdrawn = (taskId: string, cancelled: string | null) =>
  `The release was cancelled${cancelled ? ` at ${cancelled}` : ''}. Supply Chain Orchestrator is recording Withdrawn on task ${taskId}.`;
/** Once the product has answered a packing task. */
export const packingStartedAt = (time: string) => `Packing marked started ${time}.`;
export const releaseCancelledAt = (time: string) => `The release was cancelled at ${time}.`;
/** An open packing task whose release no longer waits for either action: where the release stands. */
export const NOT_ANSWERABLE_PACKING =
  'No action can be sent from here now: the packing list shows where this release stands.';

export const INSPECTION_AROUND = 'The damp spell it follows';

/** The demo's shared view, which answers nothing: said once on the form, as the receipt says it. */
export const READ_ONLY_SHARED = 'Read only: workflow tasks are answered in your own demo workspace.';
/** Over a decision's choices where no button is drawn. */
export const choicesOf = (taskId: string) => `The choices task ${taskId} takes`;

/** The one button under a decision task's cards: it names the chosen card, as "Decide: ask the dock". */
export const decideAs = (name: string) => `Decide: ${name.charAt(0).toLowerCase()}${name.slice(1)}`;
export const CHOOSE_A_CARD = 'Choose a card above.';
/** On the chosen card once the task is answered, with the time of the decision, and while it is being saved. */
export const yourDecision = (time: string | null) => (time ? `Your decision, ${time}` : 'Your decision');
export const SAVING_DECISION = 'Saving your decision';
/** Beside a humidity decision's Decide button: what the press does, then that it is final. */
export const HUMIDITY_RECORDS =
  'This records your choice in Supply Chain Orchestrator. Contrast contacts nobody. A decision cannot be taken back.';
