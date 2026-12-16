import { useCallback, useEffect, useRef, useState } from 'react';
import { CallList } from './CallList';
import { CallPanel } from './CallPanel';
import { fieldKey, isObj, prefillOf, type Description, type Obj, type Operation } from './describe';
import { readDescription } from './load';
import { usesSession } from './present';
import { DARK_QUERY } from './early';
import { applyScheme } from './scheme';
import { addressOf, send, sentOnArrival } from './send';
import { Paragraphs } from './Text';
import * as W from './words';

type Load =
  | { phase: 'loading' }
  | { phase: 'failed'; why: string }
  | { phase: 'ready'; doc: Obj; description: Description };

/** A call the address names, and the values its fields are filled with from the address's query, when it gives one. */
interface Named {
  op: Operation;
  filled: Record<string, string>;
}

/**
 * The call the address's hash names by its operation id, such as #getItem, and the fields its query fills, such as
 * #getItem?id=7&size=2: each name in the query that is one of the call's fields takes that value, and the other fields
 * keep the description's.
 */
const fromHash = (description: Description): Named | undefined => {
  const raw = window.location.hash.slice(1);
  if (!raw) return undefined;
  const at = raw.indexOf('?');
  let id = at < 0 ? raw : raw.slice(0, at);
  try {
    id = decodeURIComponent(id);
  } catch {
    /* kept as written */
  }
  const op = description.operations.find((o) => o.id === id);
  if (!op) return undefined;
  const query = new URLSearchParams(at < 0 ? '' : raw.slice(at + 1));
  const filled: Record<string, string> = {};
  for (const p of op.params) {
    const value = query.get(p.name);
    if (p.form && value !== null) filled[fieldKey(p)] = value;
  }
  return { op, filled };
};

/**
 * The API page: the description served beside it, every call in a list, one call open with Send for a GET, and the
 * subset of OpenAPI it reads at its foot. It reads `descriptionUrl` (relative to the page's own address).
 */
export function ApiDocsPage({
  descriptionUrl,
  fetchImpl,
}: {
  descriptionUrl: string;
  fetchImpl?: typeof fetch;
}) {
  const origin = window.location.origin;
  const url = new URL(descriptionUrl, window.location.href);
  const shownUrl = url.origin === origin ? url.pathname : url.href;
  const [load, setLoad] = useState<Load>({ phase: 'loading' });
  const [attempt, setAttempt] = useState(0);
  const [current, setCurrent] = useState<Operation | undefined>();
  // The fields the address's query filled for the call it named, until another call is chosen.
  const [filled, setFilled] = useState<Record<string, string>>({});
  const [sessionMissing, setSessionMissing] = useState(false);
  // The description's words for a server that asks for no sign-in, once the session's read has said that it is one.
  const [noSignIn, setNoSignIn] = useState<string | undefined>();
  const focusNext = useRef(false);

  useEffect(() => {
    let live = true;
    void readDescription(url, origin, fetchImpl).then((r) => {
      if (!live) return;
      if ('why' in r) setLoad({ phase: 'failed', why: r.why });
      else {
        setLoad({ phase: 'ready', ...r });
        const named = fromHash(r.description);
        setFilled(named?.filled ?? {});
        setCurrent(named?.op ?? r.description.first);
      }
    });
    return () => {
      live = false;
    };
    // The address and origin are the page's own and do not change while it is open.
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [attempt, fetchImpl]);

  const description = load.phase === 'ready' ? load.description : undefined;

  useEffect(() => {
    if (description?.title) document.title = description.title;
  }, [description]);

  // The colour scheme: the choice the application stores under the key its description names, else the system's,
  // followed again whenever the system's scheme changes while the page is open. Before the description is read, the
  // early script has set the system's.
  const schemeKey = description?.key.schemeKey;
  useEffect(() => {
    applyScheme(schemeKey);
    const media = window.matchMedia?.(DARK_QUERY);
    const follow = () => applyScheme(schemeKey);
    media?.addEventListener?.('change', follow);
    return () => media?.removeEventListener?.('change', follow);
  }, [schemeKey]);

  // The application's mark, when its description gives one, is also the page's icon.
  const mark = description?.key.mark;
  useEffect(() => {
    if (!mark) return;
    const icon = document.createElement('link');
    icon.rel = 'icon';
    icon.href = mark;
    document.head.appendChild(icon);
    return () => icon.remove();
  }, [mark]);

  // The read the description names for the session: asked once on load, and again each time the reader comes back to
  // the page, so opening the application in another tab is seen on return. Its status and whether its answer says
  // that the server asks for no sign-in (the field and value the description's key names), or undefined when there is
  // no such read or no answer.
  const sessionRead = useCallback(async (): Promise<{ status: number; free: boolean } | undefined> => {
    const op = description?.session;
    if (!op) return undefined;
    const built = addressOf(op, prefillOf(op));
    if (!built.ok) return undefined;
    const outcome = await send(op, built.url, { origin, fetchImpl });
    if (outcome.kind !== 'answer') return undefined;
    const rule = description?.key.noSignIn;
    let free = false;
    if (rule && outcome.status >= 200 && outcome.status < 300)
      try {
        const body: unknown = JSON.parse(outcome.text);
        const value = isObj(body) ? body[rule.field] : undefined;
        free =
          (typeof value === 'string' || typeof value === 'number' || typeof value === 'boolean') &&
          String(value) === rule.is;
      } catch {
        /* an answer that is not JSON says nothing of the sign-in */
      }
    return { status: outcome.status, free };
  }, [description, origin, fetchImpl]);

  const noSignInWords = description?.key.noSignIn?.words;
  useEffect(() => {
    let live = true;
    const ask = () =>
      sessionRead().then((read) => {
        if (!live || read === undefined) return;
        setSessionMissing(read.status === 401);
        setNoSignIn(read.free ? noSignInWords : undefined);
      });
    void ask();
    const back = () => {
      if (document.visibilityState === 'visible') void ask();
    };
    document.addEventListener('visibilitychange', back);
    return () => {
      live = false;
      document.removeEventListener('visibilitychange', back);
    };
  }, [sessionRead, noSignInWords]);

  useEffect(() => {
    if (!description) return;
    const onHash = () => {
      const named = fromHash(description);
      if (!named) return;
      setFilled(named.filled);
      setCurrent(named.op);
    };
    window.addEventListener('hashchange', onHash);
    return () => window.removeEventListener('hashchange', onHash);
  }, [description]);

  useEffect(() => {
    if (!focusNext.current) return;
    focusNext.current = false;
    document.getElementById('api-call')?.focus();
  }, [current]);

  const choose = (op: Operation) => {
    // The address names the call, without a new history entry: Back still leaves the page in one step.
    window.history.replaceState(null, '', `#${encodeURIComponent(op.id)}`);
    focusNext.current = true;
    setFilled({});
    setCurrent(op);
    if (op === current) document.getElementById('api-call')?.focus();
  };

  const onAnswer = (op: Operation, status: number) => {
    if (!description?.session || !usesSession(op)) return;
    if (status === 401) setSessionMissing(true);
    else if (status < 300) setSessionMissing(false);
  };

  return (
    <>
      <a
        className="skip"
        href="#api-call"
        onClick={(e) => {
          e.preventDefault();
          document.getElementById('api-call')?.focus();
        }}
      >
        {W.SKIP_TO_CALL}
      </a>
      <header>
        <div className="top">
          {/* The mark and the API's name are one link, one tab stop, to the application the description names; the
              link "Back to" it stays at the row's end. Where the description names none, they are not a link. */}
          {description?.key.app ? (
            <a className="home" href={description.key.app.href}>
              {mark && <img className="mark" src={mark} alt="" width={28} height={28} />}
              <h1>{description.title || W.PAGE_TITLE}</h1>
              <span className="sr-only">{W.HOME_WHERE(description.key.app.name)}</span>
            </a>
          ) : (
            <div className="home">
              {mark && <img className="mark" src={mark} alt="" width={28} height={28} />}
              <h1>{description?.title || W.PAGE_TITLE}</h1>
            </div>
          )}
          {description && (
            <p className="muted version">{W.VERSION(description.version, description.openapi)}</p>
          )}
          <p className="top-links">
            <a href={url.href}>{url.pathname.split('/').pop() || shownUrl}</a>
            {description?.key.app && (
              <a href={description.key.app.href}>{W.BACK_TO(description.key.app.name)}</a>
            )}
          </p>
        </div>
        {description && (
          <div className="intro">
            {description.summary && <p className="summary">{description.summary}</p>}
            <p>{W.INTRO}</p>
            {description.key.also && (
              <p className="also">
                <a href={description.key.also.href}>{description.key.also.text}</a>
              </p>
            )}
          </div>
        )}
      </header>
      {load.phase === 'loading' && (
        <main className="intro">
          <p role="status">{W.READING(shownUrl)}</p>
        </main>
      )}
      {load.phase === 'failed' && (
        <main className="intro">
          <div role="alert">
            <p>{W.NOT_READ(shownUrl, load.why)}</p>
          </div>
          <button
            type="button"
            className="quiet"
            onClick={() => {
              setLoad({ phase: 'loading' });
              setAttempt((n) => n + 1);
            }}
          >
            {W.TRY_AGAIN}
          </button>
        </main>
      )}
      {load.phase === 'ready' && description && (
        <>
          {/* The list of calls comes first, as it is seen first (on the left, or above the call in one column), so Tab
              reaches it before the call it opens. */}
          <div className="cols">
            <CallList description={description} current={current} choose={choose} />
            <main className="main">
              {current && (
                <CallPanel
                  key={`${current.id}?${new URLSearchParams(filled)}`}
                  filled={filled}
                  arrival={sentOnArrival(current, description.key.firstCall, Object.keys(filled).length > 0)}
                  doc={load.doc}
                  description={description}
                  op={current}
                  origin={origin}
                  fetchImpl={fetchImpl}
                  sessionMissing={sessionMissing}
                  noSignIn={noSignIn}
                  onAnswer={onAnswer}
                />
              )}
              {description.description && (
                <details className="fold about-api">
                  <summary>{W.ABOUT_API}</summary>
                  <Paragraphs text={description.description} />
                </details>
              )}
            </main>
          </div>
        </>
      )}
      <footer className="foot">
        <h2>{W.SUBSET_TITLE}</h2>
        <ul>
          {W.SUBSET.map((line) => (
            <li key={line}>{line}</li>
          ))}
        </ul>
      </footer>
    </>
  );
}
