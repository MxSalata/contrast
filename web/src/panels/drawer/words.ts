// The words of "How this was calculated": its headings, the plan's refresh, the data loaded, the recent changes, and
// the sentence for each fallback switch an installation has moved from its default. A switch is known here by the
// setting's name, which the page never prints: only its sentence is shown.
import { count } from '@/api/format';
import type { AuditEvent, ProposalReason } from '@/api/types';
import * as W from '@/api/words';
import type { LastDay } from '@/api/words';
import { reasonWords } from '@/panels/shortage/words';

export const PLAN = 'The plan';
export const CHANGED = 'Changed for this installation';
export const DATA_LOADED = 'The data loaded';
export const RECENT = 'Recent changes';
export const SETTINGS_NOTE = "Rules come from the installation's settings.";
/**
 * How the options of a shortage are ranked here, in plain words: by the rules, and why no language model ranked them;
 * or by a language model within what the rules allow.
 */
export function rankedLine(mode: 'rules' | 'model', reason: ProposalReason | null): string {
  if (mode === 'model') return 'Options ranked by a language model, within what the rules allow.';
  if (reason === null || reason === 'no_key')
    return 'Options ranked by the rules (no language model is set).';
  return `Options ranked by the rules (${reasonWords(reason)}).`;
}

/** Said once: the plan's day and the times of the person's own actions are two different clocks. */
export const TIMES_NOTE =
  "The plan is for the snapshot's day. The times of your own actions, such as a decision, a release or a receipt, are the real time in the warehouse's time zone.";
export const REFRESH = 'Calculate the plan again';
export const REFRESH_SAME = 'Nothing changed: the plan stands.';
export const refreshNew = (planId: string) => `A new plan was published: ${planId}.`;
export const CLOSE = 'Close';
export const NO_RECENT = 'Nothing has changed in this workspace yet.';
export const EFFECTS = 'Shipments and quantities';
/**
 * How quantities are counted, naming how each short ingredient whose name gives a count is listed: "Quantities count
 * units as the supplied data lists them: candy canes are listed as packs of 12."
 */
export function quantitiesLine(packs: { name: string; size: number }[]): string {
  const head = 'Quantities count units as the supplied data lists them';
  if (packs.length === 0) return `${head}.`;
  const [first, ...rest] = packs;
  const listed = [
    `${first.name} are listed as packs of ${count(first.size)}`,
    ...rest.map((p) => `${p.name} as packs of ${count(p.size)}`),
  ];
  return `${head}: ${listed.join(', ')}.`;
}
/** What the column "If received alone" in the shortage view means. */
export const RECEIVED_ALONE_MEANS =
  '"If received alone" is what one undelivered shipment would change on its own: the allocation is run again with ' +
  "that shipment's lines added and nothing else changed. Nothing is received by looking.";

export const importLine = (files: number, snapshotId: string, snapshotMatch: boolean) =>
  `${count(files)} files of snapshot ${snapshotId} loaded; ${
    snapshotMatch ? 'every checksum matches.' : 'a checksum differs.'
  }`;
export const checksLine = (passed: number, failed: number) =>
  `Import checks: ${count(passed)} passed, ${count(failed)} failed.`;

/**
 * What each fallback switch changes, when it is away from its default: the README's sentence for it, word for word.
 * The AI mode switch has none (the header already says the options are ranked by rules), and the weather source's sentence needs the
 * service's name, which no answer gives yet, so neither is listed.
 */
export const SWITCH_SENTENCES: Record<string, string> = {
  CONTRAST_ISSUE_ROUTE:
    "Contrast raises its issues through the product's issue API; the trigger from the KPI is our code, not the product's.",
  CONTRAST_HUMIDITY_ROUTE: 'The damp-spell issue is raised by our code through the issue API.',
  CONTRAST_VISITOR_ISSUES:
    "On the public demo, visitors' decisions are simulated; Supply Chain Orchestrator's own issue loop runs in the shared read-only view.",
  CONTRAST_RESERVATION_MIRROR:
    "Reservations are held in Contrast's own ledger; the product's reserved quantity is not written.",
  CONTRAST_PACKING_ROUTE: 'Packing tasks are kept in Contrast; they are not product workflow tasks.',
};

/** A message Contrast handed to the product, as the recent changes count them. */
const SENT = 'Sent to Supply Chain Orchestrator';

/** The words of one audit item, after its time. */
function auditWords(e: AuditEvent): string {
  const summary = e.summary ?? {};
  const said = (key: string) => (typeof summary[key] === 'string' ? (summary[key] as string) : null);
  switch (e.type) {
    case 'release_approved':
      return `Release ${e.subject.id} made.`;
    case 'release_cancelled':
      return `Release ${e.subject.id} cancelled.`;
    case 'packing_started':
      return `Packing started for release ${said('releaseId') ?? e.subject.id}.`;
    case 'workspace_reset':
      return 'Workspace reset.';
    case 'plan_published':
      return `Plan ${said('planId') ?? e.subject.id} published.`;
    case 'late_work_refused':
      return 'A late packing start was refused.';
    case 'ai_fallback':
      return 'Options ranked by the rules.';
    case 'exposure_opened':
      return 'Damp spell recorded.';
    case 'exposure_ended':
      return 'Damp spell recorded as ended.';
    case 'ai_called':
      return 'A language model ranked the options.';
    case 'handoff_delivered':
      return `${SENT}.`;
    case 'handoff_failed':
      return 'A message to Supply Chain Orchestrator was not accepted.';
    default: {
      const words = e.type.replace(/_/g, ' ');
      return `${words.charAt(0).toUpperCase()}${words.slice(1)}.`;
    }
  }
}

/** "<HH:MM> Release rel-1-1 made." and the like, the time in the rules' time zone. */
export const auditLine = (e: AuditEvent, time: string) => `${time} ${auditWords(e)}`;

/** One line of the recent changes: an item, and how many items in a row before it say the same. */
export interface AuditRun {
  /** The newest item of the run: its time is the line's. */
  last: AuditEvent;
  count: number;
}

/**
 * The items, newest first, with each run of items in a row that say the same joined into one: "Handoff delivered." eight
 * times becomes one line with its count and the time of the last of them.
 */
export function joinRepeats(items: AuditEvent[]): AuditRun[] {
  const runs: AuditRun[] = [];
  for (const e of items) {
    const previous = runs[runs.length - 1];
    if (previous && auditWords(previous.last) === auditWords(e)) previous.count += 1;
    else runs.push({ last: e, count: 1 });
  }
  return runs;
}

/**
 * "04:55 Sent to Supply Chain Orchestrator: 8 messages." for a run of messages sent, "04:55 Release rel-1-1 made,
 * 2 times." for any other run; a single item as `auditLine` writes it.
 */
export function auditRunLine(r: AuditRun, time: string): string {
  if (r.last.type === 'handoff_delivered')
    return `${time} ${SENT}: ${count(r.count)} ${r.count === 1 ? 'message' : 'messages'}.`;
  return r.count === 1
    ? auditLine(r.last, time)
    : `${time} ${auditWords(r.last).replace(/\.$/, '')}, ${r.count} times.`;
}

/** How many of a commit's digits the page shows: enough to find it on any host, as the health answer's sentence does. */
export const COMMIT_DIGITS = 12;
/**
 * What this installation was built from, in one line: "Built from tag v1.0.0, commit 442ce0cb25a9.", "Built from commit
 * 442ce0cb25a9.", "Built from tag v1.0.0, commit not recorded." or "Built from a copy that names no commit or tag."
 * The last is true of any installation that recorded neither, an install with IPM included. The health
 * answer's own sentence is the same.
 */
export function builtFromLine(commit: string | null, tag: string | null): string {
  const short = commit ? commit.slice(0, COMMIT_DIGITS) : null;
  if (short && tag) return `Built from tag ${tag}, commit ${short}.`;
  if (short) return `Built from commit ${short}.`;
  if (tag) return `Built from tag ${tag}, commit not recorded.`;
  return 'Built from a copy that names no commit or tag.';
}

/** A term and its one line, as the two help sections list them: "Ready: at its turn, every ingredient ...". */
export interface Definition {
  id: string;
  term: string;
  text: string;
}

/** The section of the page's own words, each in one line. */
export const WORDS = 'Words';
/** The link at the top of the drawer to its words, further down. */
export const WHAT_THE_WORDS_MEAN = 'What the words mean';

/**
 * The shelf-life rule in one line, with the days and the reading of the last day this workspace's rules give: a lot
 * that expires exactly that many days after the ship date counts, or is too soon.
 */
export function shelfLifeLine(days: number, lastDay: LastDay): string {
  const d = count(days);
  return lastDay === 'too_soon'
    ? `a lot may ship only if it expires more than ${d} days after the ship date; exactly ${d} days is too soon.`
    : `a lot may ship only if it expires at least ${d} days after the ship date; exactly ${d} days still counts.`;
}

/**
 * The page's words, each in one line: ready and the queue in the board's own definitions (the queue by the priority rule
 * the rules give), shelf life with the rule this workspace follows (left out until the rules are read), and the rest in
 * the words the page uses for them.
 */
export function wordLines(
  rules: {
    shelfLifeDays: number;
    shelfLifeLastDay?: LastDay;
    priorityRule?: 'committed_placed_id' | 'requested_placed_id';
  } | null,
): Definition[] {
  const lines: Definition[] = [
    { id: 'ready', term: W.STATE_WORDS.ready, text: W.READY_DEFINITION },
    {
      id: 'short',
      term: W.STATE_WORDS.short,
      text: 'at its turn, an ingredient it needs is missing: there is no free stock of it, or earlier orders took it.',
    },
    {
      id: 'released',
      term: W.STATE_WORDS.released,
      text: 'approved in the release review, so its stock is reserved for packing.',
    },
    {
      id: 'lot',
      term: 'Lot',
      text: "one batch of an ingredient in stock. The shelf life is checked lot by lot, against each lot's expiry date.",
    },
  ];
  if (rules)
    lines.push({
      id: 'shelf-life',
      term: 'Shelf life',
      text: shelfLifeLine(rules.shelfLifeDays, rules.shelfLifeLastDay ?? 'counts'),
    });
  lines.push(
    {
      id: 'queue',
      term: 'Queue',
      text: `the line the open orders take stock in, ${W.queueDefinition(rules?.priorityRule).replace(/\.$/, '')}; "queue 93" is the 93rd place in it.`,
    },
    {
      id: 'at-its-turn',
      term: 'At its turn',
      text: 'when the queue reaches the order, after every order ahead of it has taken its stock.',
    },
  );
  return lines;
}

/** The section that says how each headline figure is counted. */
export const COUNTED = 'How each number is counted';

/** How each headline figure is counted, one line each, and which other views count with the same rules. */
export const COUNTED_LINES: Definition[] = [
  {
    id: 'open',
    term: 'Open orders',
    text: 'every order with something still to ship, released ones included. The board\'s "All dates" line counts them all.',
  },
  {
    id: 'states',
    term: `${W.STATE_WORDS.ready}, ${W.STATE_IN_SENTENCE.short}, ${W.STATE_IN_SENTENCE.no_lasting_stock} and ${W.STATE_IN_SENTENCE.released}`,
    text: 'each open order is in exactly one of the four, so they add up to the open orders.',
  },
  {
    id: 'too-soon',
    term: W.STATE_WORDS.no_lasting_stock,
    text: 'there is enough free stock of an ingredient, but too little of it in lots that may still ship for this order. Any other order that cannot be packed is short.',
  },
  {
    id: 'due-now',
    term: W.TAB_WORDS.due_now,
    text: 'open orders whose committed ship date is the planning date or earlier. The headline counts these.',
  },
  {
    id: 'same-rules',
    term: 'The same rules elsewhere',
    text: "the shortage and stock figures of Contrast's Business KPIs, cubes and dashboard in Supply Chain Orchestrator are counted with these rules, from the warehouse's own plan. The Power BI report reckons overdue shipments against the same planning date.",
  },
];
