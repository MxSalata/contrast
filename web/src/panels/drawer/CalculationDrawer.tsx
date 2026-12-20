// "How this was calculated": a drawer, opened from the header, that says how this installation reached the plan on
// the board. The rules in force, the plan and its time, the page's words and how each headline figure is counted, how
// quantities are counted and what one shipment would change, the switches moved from their defaults (in words, never
// by name), the data loaded, the latest changes and what the installation was built from. It reads only while open;
// its one control calculates the plan again. Focus stays inside while it is open and goes back to the button that
// opened it.
import { Anchor, Button, Drawer, Stack, Text, Title } from '@mantine/core';
import { useMediaQuery, useReducedMotion } from '@mantine/hooks';
import { IconRefresh } from '@tabler/icons-react';
import { WindowClose } from '@/kit/components/WindowClose';
import type { ReactNode } from 'react';
import { isStaleAnswer } from '@/api/client';
import { actionTime, packSize, shortPartName } from '@/api/format';
import {
  keys,
  useAudit,
  useBoard,
  useContextReady,
  useImportReport,
  useReady,
  useRefreshPlan,
  useResetting,
  useShortages,
  useWorkspaceInfo,
} from '@/api/hooks';
import type { ImportReport, ReadyWithBuild } from '@/api/types';
import * as W from '@/api/words';
import { useHeldLine, isLost } from '@/api/ownChange';
import { planText } from '@/panels/board/BoardSummary';
import { LostLine } from '@/panels/LostLine';
import { ReadAgain } from '@/panels/ReadAgain';
import { rulesInForce } from '@/panels/header';
import { switchSentences } from './switches';
import * as D from './words';
import './drawer.css';

/** How many lines of the newest audit items the drawer lists, after repeats in a row are joined. */
const RECENT_ITEMS = 10;

export interface CalculationDrawerProps {
  opened: boolean;
  /** Closes the drawer; focus then returns to the control that opened it. */
  onClose(): void;
}

function Section({
  title,
  testId,
  headingId,
  children,
}: {
  title: string;
  testId: string;
  /** Given where a link leads to the section: its heading then takes the focus the link moves to it. */
  headingId?: string;
  children: ReactNode;
}) {
  return (
    <section className="drawer-section" data-testid={testId}>
      <Title order={3} className="drawer-heading" id={headingId} tabIndex={headingId ? -1 : undefined}>
        {title}
      </Title>
      {children}
    </section>
  );
}

function Problem({ error }: { error: unknown }) {
  if (!error || isStaleAnswer(error)) return null;
  return (
    <Text size="sm" c="red" role="alert">
      {error instanceof Error ? error.message : String(error)}
    </Text>
  );
}

function RulesSection() {
  const info = useWorkspaceInfo();
  return (
    <Section title={W.RULES_IN_FORCE} testId="drawer-rules">
      {info.data ? (
        <ul className="drawer-list" aria-label={W.RULES_IN_FORCE}>
          {rulesInForce(info.data).map((item) => (
            <li key={item.id}>{item.text}</li>
          ))}
        </ul>
      ) : null}
      {info.data ? (
        <Text size="sm" data-testid="drawer-ranking">
          {D.rankedLine(
            info.data.ai.effectiveMode === 'live' ? 'model' : 'rules',
            info.data.ai.effectiveMode === 'live' ? null : info.data.ai.fallbackReason,
          )}
        </Text>
      ) : null}
      <Problem error={info.error} />
      <Text size="sm" data-testid="drawer-settings-note">
        {D.SETTINGS_NOTE}
      </Text>
      <Text size="sm" data-testid="drawer-times-note">
        {D.TIMES_NOTE}
      </Text>
      <BuiltFromLine />
    </Section>
  );
}

/**
 * What this installation was built from, in one quiet line under the rules: the tag and commit its image's build
 * recorded, or that none was. Read from the readiness answer the drawer already holds; nothing while it is not read.
 */
function BuiltFromLine() {
  const ready = useReady();
  const build = (ready.data as ReadyWithBuild | undefined)?.build;
  if (!build) return null;
  return (
    <Text size="xs" c="dimmed" data-testid="drawer-built-from">
      {D.builtFromLine(build.commit, build.tag)}
    </Text>
  );
}

function PlanSection() {
  const context = useContextReady();
  const info = useWorkspaceInfo();
  const board = useBoard('due_now');
  const refresh = useRefreshPlan();
  const resetting = useResetting();
  const answer = board.data?.pages[0];
  // From the reader's own change until the board is read again, the plan line is that of the plan before: held.
  const held = useHeldLine(keys.board('due_now'));
  const line = held ?? (answer ? (planText(answer, info.data?.rules.timeZone) ?? null) : null);
  const result = refresh.data;
  return (
    <Section title={D.PLAN} testId="drawer-plan">
      {line ? (
        <Text size="sm" data-testid="drawer-plan-line" role={held ? 'status' : undefined}>
          {line}
        </Text>
      ) : null}
      <ReadAgain readKey={keys.board('due_now')} testId="drawer-plan-read-again" />
      <Problem error={board.error} />
      {context && !context.readOnly ? (
        <div>
          <Button
            variant="default"
            size="sm"
            leftSection={<IconRefresh size={16} aria-hidden />}
            onClick={() => refresh.mutate()}
            loading={refresh.isPending}
            disabled={resetting}
            data-testid="drawer-refresh"
          >
            {D.REFRESH}
          </Button>
        </div>
      ) : null}
      <div role="status" data-testid="drawer-refresh-answer">
        {result && !refresh.isPending ? (
          <Text size="sm">{result.published ? D.refreshNew(result.context.planId) : D.REFRESH_SAME}</Text>
        ) : null}
      </div>
      {isLost(refresh.error) ? (
        <LostLine pressed={refresh.context} words={W.LOST_REFRESH} />
      ) : (
        <Problem error={refresh.error} />
      )}
    </Section>
  );
}

/** A list of terms, each with its one line: "Ready: at its turn, ...". */
function Definitions({ label, items, testId }: { label: string; items: D.Definition[]; testId: string }) {
  return (
    <ul className="drawer-list" aria-label={label}>
      {items.map((item) => (
        <li key={item.id} data-testid={`${testId}-${item.id}`}>
          <strong>{item.term}:</strong> {item.text}
        </li>
      ))}
    </ul>
  );
}

/** The id of the heading of the page's own words, where "What the words mean" moves the focus. */
const WORDS_HEADING = 'drawer-words-heading';

/**
 * The first line of the drawer: a link to the page's own words, further down, for a reader who came for them. Pressed,
 * it brings the section into view and puts the focus on its heading, so the next Tab reads on from there.
 */
function WordsLink() {
  const reduced = useReducedMotion();
  const go = () => {
    const heading = document.getElementById(WORDS_HEADING);
    if (!heading) return;
    heading.scrollIntoView?.({ block: 'start', behavior: reduced ? 'auto' : 'smooth' });
    heading.focus({ preventScroll: true });
  };
  return (
    <Anchor component="button" type="button" size="sm" className="drawer-words-link" onClick={go}>
      {D.WHAT_THE_WORDS_MEAN}
    </Anchor>
  );
}

/** The page's own words, each in one line; the shelf life with the rule this workspace's answer gives. */
function WordsSection() {
  const info = useWorkspaceInfo();
  return (
    <Section title={D.WORDS} testId="drawer-words" headingId={WORDS_HEADING}>
      <Definitions label={D.WORDS} items={D.wordLines(info.data?.rules ?? null)} testId="drawer-word" />
    </Section>
  );
}

/** How each headline figure is counted, and which other views count with the same rules. */
function CountedSection() {
  return (
    <Section title={D.COUNTED} testId="drawer-counted">
      <Definitions label={D.COUNTED} items={D.COUNTED_LINES} testId="drawer-counted" />
    </Section>
  );
}

function SwitchesSection() {
  const info = useWorkspaceInfo();
  const ready = useReady();
  const sentences = switchSentences(info.data, ready.data);
  // At the defaults nothing is drawn: the section exists only to say what differs.
  if (!sentences || sentences.length === 0) return null;
  return (
    <Section title={D.CHANGED} testId="drawer-switches">
      <ul className="drawer-list">
        {sentences.map((sentence, i) => (
          <li key={sentence} data-testid={`drawer-switch-${i}`}>
            {sentence}
          </li>
        ))}
      </ul>
    </Section>
  );
}

function importFigures(report: ImportReport) {
  const passed = report.checks.filter((c) => c.result === 'passed').length;
  return { files: report.files.length, passed, failed: report.checks.length - passed };
}

function EffectsSection() {
  const shortages = useShortages();
  const held = useHeldLine(keys.shortages);
  // The short ingredients whose names give a count, each once: their units are packs of that count.
  const packs = [...new Set((shortages.data?.items ?? []).map((s) => s.partName))]
    .map((name) => ({ name: shortPartName(name, false), size: packSize(name) }))
    .filter((p): p is { name: string; size: number } => p.size !== null);
  return (
    <Section title={D.EFFECTS} testId="drawer-effects">
      <Text size="sm" data-testid="drawer-quantities" role={held ? 'status' : undefined}>
        {held ?? D.quantitiesLine(packs)}
      </Text>
      <ReadAgain readKey={keys.shortages} testId="drawer-quantities-read-again" />
      <Text size="sm" data-testid="drawer-received-alone">
        {D.RECEIVED_ALONE_MEANS}
      </Text>
    </Section>
  );
}

function ImportSection() {
  const report = useImportReport();
  const data = report.data?.report;
  const figures = data ? importFigures(data) : null;
  return (
    <Section title={D.DATA_LOADED} testId="drawer-import">
      {data && figures ? (
        <>
          <Text size="sm">{D.importLine(figures.files, data.snapshotId, data.snapshotMatch)}</Text>
          <Text size="sm">{D.checksLine(figures.passed, figures.failed)}</Text>
        </>
      ) : null}
      <Problem error={report.error} />
    </Section>
  );
}

function AuditSection() {
  const info = useWorkspaceInfo();
  const audit = useAudit();
  // From the reader's own change until the audit is read again, its newest entries are not there yet: held.
  const held = useHeldLine(keys.audit());
  const timeZone = info.data?.rules.timeZone;
  const items = audit.data ? D.joinRepeats(audit.data.items).slice(0, RECENT_ITEMS) : undefined;
  return (
    <Section title={D.RECENT} testId="drawer-audit">
      {held ? (
        <>
          <Text size="sm" role="status" data-testid="drawer-audit-held">
            {held}
          </Text>
          <ReadAgain readKey={keys.audit()} testId="drawer-audit-read-again" />
        </>
      ) : items && timeZone ? (
        items.length > 0 ? (
          <ul className="drawer-list">
            {items.map((r) => (
              <li key={r.last.auditId} data-testid={`drawer-audit-${r.last.auditId}`} data-count={r.count}>
                {D.auditRunLine(r, actionTime(r.last.at, timeZone))}
              </li>
            ))}
          </ul>
        ) : (
          <Text size="sm">{D.NO_RECENT}</Text>
        )
      ) : null}
      <Problem error={audit.error} />
    </Section>
  );
}

export function CalculationDrawer({ opened, onClose }: CalculationDrawerProps) {
  const phone = useMediaQuery('(max-width: 36em)', false);
  const reduced = useReducedMotion();
  return (
    <Drawer.Root
      opened={opened}
      onClose={onClose}
      position="right"
      size={phone ? '100%' : 'md'}
      transitionProps={reduced ? { duration: 0 } : undefined}
      data-testid="calculation-drawer"
    >
      <Drawer.Overlay />
      <Drawer.Content>
        <Drawer.Header>
          <Drawer.Title className="drawer-title">{W.HOW_CALCULATED}</Drawer.Title>
          <WindowClose onClick={onClose} label={D.CLOSE} />
        </Drawer.Header>
        <Drawer.Body>
          <Stack gap="lg">
            <WordsLink />
            <RulesSection />
            <PlanSection />
            <WordsSection />
            <CountedSection />
            <EffectsSection />
            <SwitchesSection />
            <ImportSection />
            <AuditSection />
          </Stack>
        </Drawer.Body>
      </Drawer.Content>
    </Drawer.Root>
  );
}
