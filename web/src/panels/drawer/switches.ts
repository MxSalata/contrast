// Which fallback switches this installation has moved from their defaults, and what each one changes in words.
// The workspace answer lists them with their values when it carries the list; until it does, the readiness answer's
// mode check names them. Either way the page shows only the sentences, never a setting's name.
import type { Ready, WorkspaceInfo } from '@/api/types';
import { SWITCH_SENTENCES } from './words';

/** The names in the workspace answer's own list of changed switches, or null when the answer carries no such list. */
function fromWorkspace(info: WorkspaceInfo | undefined): string[] | null {
  const list = (info as { switches?: unknown } | undefined)?.switches;
  if (!Array.isArray(list)) return null;
  return list
    .map((s: unknown) => (s && typeof s === 'object' ? (s as { name?: unknown }).name : null))
    .filter((name): name is string => typeof name === 'string');
}

/** The names the readiness answer's mode check lists as away from their defaults, or null before it has answered. */
function fromReady(ready: Ready | undefined): string[] | null {
  const mode = ready?.checks.find((c) => c.id === 'mode')?.mode;
  return mode ? [...(mode.changedSwitches ?? [])] : null;
}

/**
 * The sentences for the switches away from their defaults, in the order the answer lists them, each once; a switch
 * with no sentence is left out. Null while neither answer can say (nothing is drawn then, rather than a guess).
 */
export function switchSentences(info: WorkspaceInfo | undefined, ready: Ready | undefined): string[] | null {
  const names = fromWorkspace(info) ?? fromReady(ready);
  if (!names) return null;
  const sentences: string[] = [];
  for (const name of names) {
    const sentence = SWITCH_SENTENCES[name];
    if (sentence && !sentences.includes(sentence)) sentences.push(sentence);
  }
  return sentences;
}
