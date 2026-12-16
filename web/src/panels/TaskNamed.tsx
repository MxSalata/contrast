// A sentence that names workflow tasks, with each task it names linked to that task in Contrast's workflow view. The
// sentence keeps its words: only the words that name a task become a link.
import { Anchor } from '@mantine/core';
import { Fragment, type ReactNode } from 'react';
import { taskHref } from '@/routes';

/** A task the sentence names: the words that name it, the task's number in the product, and the link's test id. */
export interface NamedTask {
  words: string;
  taskId: string | null;
  testId?: string;
}

export function TaskNamed({ sentence, tasks }: { sentence: string; tasks: NamedTask[] }) {
  // Each named task's place in the sentence, in the order they come; a task whose words are not there stays unlinked.
  const found = tasks
    .filter((t): t is NamedTask & { taskId: string } => !!t.taskId && t.words !== '')
    .map((t) => ({ ...t, at: sentence.indexOf(t.words) }))
    .filter((t) => t.at >= 0)
    .sort((a, b) => a.at - b.at);
  const parts: ReactNode[] = [];
  let from = 0;
  for (const t of found) {
    if (t.at < from) continue;
    parts.push(sentence.slice(from, t.at));
    parts.push(
      <Anchor key={`${t.taskId}-${t.at}`} href={taskHref(t.taskId)} inherit data-testid={t.testId}>
        {t.words}
      </Anchor>,
    );
    from = t.at + t.words.length;
  }
  parts.push(sentence.slice(from));
  return (
    <>
      {parts.map((p, i) => (
        <Fragment key={i}>{p}</Fragment>
      ))}
    </>
  );
}
