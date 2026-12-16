import { useState } from 'react';
import { exampleAnswer, type Operation } from './describe';
import { laidOut } from './layout';
import { statusWords } from './present';
import { LIMIT_BYTES, sizeText, type Outcome } from './send';
import * as W from './words';

/** The lines the box shows before "Show all". */
export const FIRST_LINES = 400;

/** A request out; `arrival` when it is the one the page sent by itself on opening at the call. */
export type Phase =
  { phase: 'idle' } | { phase: 'sending'; arrival?: boolean } | { phase: 'done'; outcome: Outcome };

const tone = (outcome: Outcome) =>
  outcome.kind !== 'answer' ? 'fail' : outcome.status < 300 ? 'ok' : outcome.status < 500 ? 'warn' : 'fail';

/**
 * The answer box. Before a press it shows the description's example under "Example answer", with no status, time or
 * size; while a request is out, "Sending"; after it, the answer in a box of its own under "Answer from this instance",
 * with the status, the time, the size and the answer as text, and the example folded under its heading below it, so
 * the one is never taken for the other. While the request the page sent by itself on opening is out, "Reading this
 * instance's answer" stands in the example's place, and the example comes back, folded, under the answer.
 */
export function AnswerBox({ op, phase }: { op: Operation; phase: Phase }) {
  const example = exampleAnswer(op);
  const outcome = phase.phase === 'done' ? phase.outcome : undefined;
  const idle = phase.phase === 'idle';
  const arriving = phase.phase === 'sending' && !!phase.arrival;
  return (
    <div className="answer" data-testid="answer" aria-busy={phase.phase === 'sending' ? 'true' : undefined}>
      {!idle && (
        <p className="answer-head" data-testid="answer-head">
          <strong>{W.ANSWER}</strong>
        </p>
      )}
      {/* One live region for the whole life of the box: it says the status and the time, never the body. */}
      <p
        className={outcome ? `status ${tone(outcome)}` : 'status'}
        role="status"
        aria-live="polite"
        data-testid="status"
      >
        {outcome
          ? statusWords(outcome)
          : arriving
            ? W.READING_ANSWER
            : phase.phase === 'sending'
              ? W.SENDING
              : ''}
      </p>
      {outcome?.kind === 'answer' && <AnswerHeaders op={op} outcome={outcome} />}
      {outcome?.kind === 'answer' && outcome.truncated && (
        <p className="warn-line">{W.TOO_LONG(sizeText(LIMIT_BYTES))}</p>
      )}
      {outcome?.kind === 'answer' &&
        (outcome.text === '' ? (
          <p className="muted">{W.NO_BODY}</p>
        ) : (
          <Body text={outcome.text} testId="answer-body" />
        ))}
      {arriving ? null : example ? (
        // Open before any press; once a request is sent the example folds under its heading.
        <details className="example" open={idle} key={idle ? 'idle' : 'sent'} data-testid="example">
          <summary className="answer-head">
            <strong>{W.EXAMPLE_ANSWER}</strong>
            {example.example.summary && <span className="muted"> {example.example.summary}</span>}
          </summary>
          <Body
            text={
              typeof example.example.value === 'string'
                ? example.example.value
                : laidOut(example.example.value)
            }
            testId="example-body"
            label={W.EXAMPLE_ANSWER}
          />
        </details>
      ) : idle ? (
        <p className="muted">{W.NO_EXAMPLE}</p>
      ) : null}
    </div>
  );
}

/**
 * The answer's headers: on one line those the description names for an answer of this status (an ETag, a correlation
 * id), each with its value; then every header the browser lets the page read, folded.
 */
function AnswerHeaders({ op, outcome }: { op: Operation; outcome: Extract<Outcome, { kind: 'answer' }> }) {
  if (outcome.headers.length === 0) return null;
  const answer =
    op.answers.find((a) => a.status === String(outcome.status)) ??
    op.answers.find((a) => a.status.toUpperCase() === `${String(outcome.status)[0]}XX`) ??
    op.answers.find((a) => a.status === 'default');
  const named = (answer?.headers ?? []).flatMap((name) => {
    const found = outcome.headers.find(([n]) => n.toLowerCase() === name.toLowerCase());
    return found ? [[name, found[1]] as const] : [];
  });
  return (
    <div className="headers" data-testid="answer-headers">
      {named.length > 0 && (
        <p className="header-line">
          {named.map(([name, value]) => (
            <code key={name}>
              {name}: {value}
            </code>
          ))}
        </p>
      )}
      <details className="fold">
        <summary>{W.ALL_HEADERS(outcome.headers.length)}</summary>
        <pre className="code" tabIndex={0} aria-label={W.ALL_HEADERS(outcome.headers.length)}>
          {outcome.headers.map(([name, value]) => `${name}: ${value}`).join('\n')}
        </pre>
      </details>
    </div>
  );
}

/** A body as text in a box that scrolls inside itself and takes the focus, so it scrolls by keyboard too. */
function Body({ text, testId, label = W.ANSWER_BODY }: { text: string; testId: string; label?: string }) {
  const [all, setAll] = useState(false);
  const lines = text.split('\n');
  const long = lines.length > FIRST_LINES && !all;
  return (
    <>
      <pre className="code box" tabIndex={0} aria-label={label} data-testid={testId}>
        {long ? lines.slice(0, FIRST_LINES).join('\n') : text}
      </pre>
      {long && (
        <button type="button" className="quiet" onClick={() => setAll(true)}>
          {W.SHOW_ALL(lines.length)}
        </button>
      )}
    </>
  );
}
