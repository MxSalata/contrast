import { useEffect, useId, useRef, useState, type FormEvent } from 'react';
import { AnswerBox, type Phase } from './Answer';
import { copyText } from './copy';
import { curlOf, IDEMPOTENCY_KEY, newUuid } from './curl';
import { fieldKey, prefillOf, type Description, type Operation, type Param } from './describe';
import { Fields } from './Fields';
import {
  breakable,
  cookieOf,
  firstSentence,
  paragraphsOf,
  signInWords,
  unsentWords,
  usesSession,
} from './present';
import { addressOf, send } from './send';
import { Shape } from './Shape';
import { Paragraph, Paragraphs } from './Text';
import * as W from './words';

export interface PanelProps {
  doc: unknown;
  description: Description;
  op: Operation;
  origin: string;
  fetchImpl?: typeof fetch;
  /** True when the description's session read answered 401: the browser holds no session yet. */
  sessionMissing: boolean;
  /** The description's words for a server that asks for no sign-in, once its session read has said that it is one. */
  noSignIn?: string;
  /** Told the status of each answer, so a 401 or a success can change what the page says of the session. */
  onAnswer: (op: Operation, status: number) => void;
  /** Values for some of the call's fields, by field, in place of the description's: those the page's address gave. */
  filled?: Record<string, string>;
  /** True when the call is sent as soon as it opens: the description's first call, named with a query by the address. */
  arrival?: boolean;
}

/**
 * One call: what it is for, its fields, Send for a GET the page can send, the call as a curl command to copy, its
 * example, and what it takes and answers. A call the page does not send says what it changes before its fields.
 */
export function CallPanel(props: PanelProps) {
  const { doc, description, op, origin } = props;
  const sign = signInWords(op, props.noSignIn);
  // The description's first paragraph says what the call is for; the others (what it changes, its rules) follow.
  const [opening, ...rest] = paragraphsOf(op.description);
  const sendable = op.unsent === null;
  const about = rest.length > 0 && (
    <section className="part about">
      <h3>{W.ABOUT}</h3>
      {rest.map((p, i) => (
        <Paragraph key={i} text={p} />
      ))}
    </section>
  );
  const label = op === description.first ? description.key.label : undefined;
  const serverPath = op.server.pathname.replace(/\/+$/, '');
  // The server's origin is written out only when it is not the page's own.
  const serverOrigin = op.server.origin === origin ? '' : op.server.origin;
  return (
    <article className="panel" aria-labelledby="api-call">
      {label && <p className="kicker">{label}</p>}
      <h2 id="api-call" tabIndex={-1}>
        {op.summary ?? `${op.method.toUpperCase()} ${op.path}`}
      </h2>
      <p className="line">
        <span className={op.unsent === null ? 'method sendable' : 'method'}>{op.method.toUpperCase()}</span>{' '}
        <code className="addr">{breakable(serverOrigin + serverPath + op.path)}</code>
      </p>
      <p className="sign-in">
        {sign.line}
        {sign.notes.map((n) => (
          <span key={n} className="muted note">
            {n}
          </span>
        ))}
      </p>
      {op.deprecated && <p className="warn-line">{W.DEPRECATED}</p>}
      {opening && <Paragraph text={opening} className="text opening" />}
      {!sendable && about}
      <CallForm {...props} />
      {sendable && about}
      <Parameters op={op} />
      {op.body && (
        <section className="part">
          <h3>{W.REQUEST_BODY}</h3>
          {op.body.required && <p>{W.BODY_REQUIRED}</p>}
          <Paragraphs text={op.body.description} />
          <MediaList doc={doc} media={op.body.media} open />
        </section>
      )}
      {op.answers.length > 0 && (
        <section className="part">
          <h3>{W.ANSWERS}</h3>
          <dl className="answers">
            {op.answers.map((a) => (
              <div key={a.status} className="answer-row">
                <dt>
                  <code>{a.status}</code>
                </dt>
                <dd>
                  <Paragraphs text={a.description} />
                  {a.headers.length > 0 && <p className="muted">{W.HEADERS(a.headers)}</p>}
                  <MediaList doc={doc} media={a.media} open={/^2/.test(a.status)} />
                </dd>
              </div>
            ))}
          </dl>
        </section>
      )}
    </article>
  );
}

/** Each media type of a body: its fields as a table (open for the bodies a caller meets first), its examples, its schema. */
function MediaList({
  doc,
  media,
  open = false,
}: {
  doc: unknown;
  media: Operation['answers'][number]['media'];
  open?: boolean;
}) {
  return (
    <>
      {media.map((m) => (
        <div key={m.type} className="media">
          <p className="muted">
            <code>{m.type}</code>
          </p>
          {m.schema !== undefined && <Fields doc={doc} schema={m.schema} open={open} />}
          {m.examples.map((e, i) =>
            e.hasValue ? (
              <Shape
                key={i}
                doc={doc}
                value={e.value}
                label={e.name ? W.EXAMPLE_NAMED(e.summary ?? e.name) : W.EXAMPLE}
              />
            ) : (
              <p key={i} className="muted">
                {W.OUTSIDE_EXAMPLE(e.outside ?? '')}
              </p>
            ),
          )}
          {m.schema !== undefined && <Shape doc={doc} value={m.schema} label={W.SHAPE} />}
        </div>
      ))}
    </>
  );
}

function Parameters({ op }: { op: Operation }) {
  const unformed = op.params.filter((p) => p.form === null).map((p) => `${p.in} ${p.name}`);
  return (
    <section className="part">
      <h3>{W.PARAMETERS}</h3>
      {op.params.length === 0 ? (
        <p>{W.NO_PARAMETERS}</p>
      ) : (
        <dl className="params">
          {op.params.map((p) => (
            <div key={fieldKey(p)} className="param-row">
              <dt>
                <code>{p.name}</code> <span className="muted">{W.PARAMETER_WHERE(p.in)}</span>
                {p.required && <span> {W.REQUIRED}</span>}
              </dt>
              <dd>
                <Paragraphs text={p.description} />
              </dd>
            </div>
          ))}
        </dl>
      )}
      {op.unsent === null && unformed.length > 0 && <p className="muted">{W.NOT_FORMED(unformed)}</p>}
    </section>
  );
}

/**
 * A call's fields, filled in from the description's examples; Send and the answer for a call the page sends; and,
 * for every call, the same call as a curl command that follows the fields.
 */
function CallForm({
  description,
  op,
  origin,
  fetchImpl,
  sessionMissing,
  noSignIn,
  onAnswer,
  filled,
  arrival,
}: PanelProps) {
  const [values, setValues] = useState(() => ({ ...prefillOf(op), ...filled }));
  // Sent on arrival only when the call is one the page sends and the address's values make a whole address.
  const [arriving] = useState(() => !!arrival && op.unsent === null && addressOf(op, values).ok);
  const [phase, setPhase] = useState<Phase>(() =>
    arriving ? { phase: 'sending', arrival: true } : { phase: 'idle' },
  );
  // The key a change carries: a new one each time the call is opened.
  const [changeKey] = useState(() => newUuid());
  const stop = useRef<AbortController | null>(null);
  const sendable = op.unsent === null;
  const built = addressOf(op, values);
  const fields = op.params.filter((p) => p.form !== null);

  // Leaving the call stops a request still out for it.
  useEffect(() => {
    const out = stop;
    return () => out.current?.abort();
  }, []);

  // The call sent on arrival, once, with the values the address gave; Stop stops it as it stops a press.
  useEffect(() => {
    if (!arriving) return;
    const first = addressOf(op, values);
    if (!first.ok) return;
    const control = new AbortController();
    stop.current = control;
    let live = true;
    void send(op, first.url, { origin, stop: control.signal, fetchImpl }).then((outcome) => {
      if (!live) return;
      stop.current = null;
      setPhase({ phase: 'done', outcome });
      if (outcome.kind === 'answer') onAnswer(op, outcome.status);
    });
    return () => {
      live = false;
      control.abort();
    };
    // Only on opening: the values the reader types afterwards are sent by Send.
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [arriving]);

  const press = async () => {
    if (stop.current) {
      stop.current.abort();
      return;
    }
    if (!built.ok || !sendable) return;
    const control = new AbortController();
    stop.current = control;
    setPhase({ phase: 'sending' });
    const outcome = await send(op, built.url, { origin, stop: control.signal, fetchImpl });
    stop.current = null;
    setPhase({ phase: 'done', outcome });
    if (outcome.kind === 'answer') onAnswer(op, outcome.status);
  };

  const onSubmit = (e: FormEvent<HTMLFormElement>) => {
    e.preventDefault();
    // Enter in a field sends; while a request is out only the button (Stop) acts.
    const submitter = (e.nativeEvent as SubmitEvent).submitter;
    if (stop.current && !submitter) return;
    void press();
  };

  const sending = phase.phase === 'sending';
  const app = description.key.app;
  return (
    <>
      <form className="send-form" onSubmit={onSubmit} noValidate>
        {fields.length > 0 && (
          <div className="fields">
            {fields.map((p) => (
              <Field
                key={fieldKey(p)}
                param={p}
                value={values[fieldKey(p)] ?? ''}
                set={(v) => setValues((old) => ({ ...old, [fieldKey(p)]: v }))}
              />
            ))}
          </div>
        )}
        {sendable && (
          <div className="send-row">
            <button type="submit" className="send" disabled={!built.ok && !sending} data-testid="send">
              {sending ? W.STOP : W.SEND}
            </button>
            <p className="address" data-testid="address">
              {built.ok ? (
                <>
                  <span className="sr-only">{W.ADDRESS}: </span>
                  <code>{breakable(built.url.pathname + built.url.search)}</code>
                </>
              ) : built.why === 'dots' ? (
                W.NOT_DOTS(built.missing)
              ) : (
                W.FILL_IN(built.missing)
              )}
            </p>
          </div>
        )}
      </form>
      {op.unsent !== null && (
        <p className="unsent" data-testid="unsent">
          {unsentWords(op.unsent)}
        </p>
      )}
      <CurlBlock op={op} values={values} changeKey={changeKey} signIn={noSignIn === undefined} />
      {sendable && sessionMissing && usesSession(op) && (
        <p className="session" data-testid="session-note">
          {W.SESSION_NONE}{' '}
          {app ? (
            <>
              {W.SESSION_OPEN(app.name)}{' '}
              <a href={app.href} target="_blank" rel="noopener">
                {W.SESSION_OPEN_LINK(app.name)}
              </a>
            </>
          ) : (
            W.SESSION_OPEN_PLAIN
          )}
        </p>
      )}
      <AnswerBox op={op} phase={phase} />
    </>
  );
}

/**
 * The call as one curl command, with Copy. The command follows the fields above it; under it, one line for each
 * thing a reader still has to put in, and where the body's values come from.
 */
function CurlBlock({
  op,
  values,
  changeKey,
  signIn,
}: {
  op: Operation;
  values: Record<string, string>;
  changeKey: string;
  /** False once the server has said that it asks for no sign-in. */
  signIn: boolean;
}) {
  const curl = curlOf(op, values, changeKey);
  // The command last copied, and whether the browser took it: Copy reads "Copied" until the command changes.
  const [copied, setCopied] = useState<{ line: string; taken: boolean } | null>(null);
  const state = copied?.line === curl.line ? (copied.taken ? 'copied' : 'failed') : 'idle';
  const keyHeader = op.params.find(
    (p) =>
      p.in === 'header' &&
      p.required &&
      p.only === undefined &&
      p.prefill === undefined &&
      p.name.toLowerCase() === IDEMPOTENCY_KEY,
  );
  const cookie = signIn ? cookieOf(op) : undefined;
  return (
    <section className="curl" aria-labelledby={`curl-${op.id}`}>
      <div className="curl-head">
        <h3 id={`curl-${op.id}`}>{W.CURL}</h3>
        <button
          type="button"
          className="quiet"
          data-testid="copy"
          onClick={() => void copyText(curl.line).then((taken) => setCopied({ line: curl.line, taken }))}
        >
          {state === 'copied' ? W.COPIED : W.COPY}
        </button>
      </div>
      <pre className="code curl-line" tabIndex={0} aria-label={W.CURL} data-testid="curl">
        {curl.line}
      </pre>
      <p className={state === 'failed' ? 'warn-line' : 'sr-only'} role="status">
        {state === 'copied' ? W.COPIED : state === 'failed' ? W.NOT_COPIED : ''}
      </p>
      {curl.missing.length > 0 && <p className="muted curl-note">{W.CURL_MISSING(curl.missing)}</p>}
      {curl.placeholders.length > 0 && (
        <p className="muted curl-note">{W.CURL_PLACEHOLDER(curl.placeholders)}</p>
      )}
      {curl.body && op.body?.description && (
        <p className="muted curl-note" data-testid="curl-body-note">
          {paragraphsOf(op.body.description).join(' ')}
        </p>
      )}
      {keyHeader && <p className="muted curl-note">{W.CURL_KEY(keyHeader.name)}</p>}
      {cookie && <p className="muted curl-note">{W.CURL_COOKIE(cookie)}</p>}
    </section>
  );
}

function Field({ param, value, set }: { param: Param; value: string; set: (v: string) => void }) {
  const id = useId();
  const hint = [
    firstSentence(param.description),
    param.defaultValue !== undefined ? W.DEFAULT_IS(param.defaultValue) : '',
    param.form === 'list' ? W.LIST_HINT : '',
  ]
    .filter(Boolean)
    .join(' ');
  return (
    <div className="field">
      <label htmlFor={id}>
        {param.name}
        {param.required && <span className="req"> {W.REQUIRED}</span>}
      </label>
      {param.choices ? (
        <select
          id={id}
          value={value}
          onChange={(e) => set(e.target.value)}
          aria-describedby={hint ? `${id}-hint` : undefined}
        >
          <option value="">{W.NOT_SENT_OPTION}</option>
          {param.choices.map((c) => (
            <option key={c} value={c}>
              {c}
            </option>
          ))}
        </select>
      ) : (
        <input
          id={id}
          type="text"
          value={value}
          onChange={(e) => set(e.target.value)}
          inputMode={param.numeric ? 'numeric' : undefined}
          autoComplete="off"
          spellCheck={false}
          aria-describedby={hint ? `${id}-hint` : undefined}
        />
      )}
      {hint && (
        <p id={`${id}-hint`} className="hint">
          {hint}
        </p>
      )}
    </div>
  );
}
