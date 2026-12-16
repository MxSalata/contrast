// The page's words for what the model holds: the sign-in line, why a call is not sent, a status line, a path
// that wraps, a value as text. Plain functions shared by the page's parts.
import { Fragment } from 'react';
import { anonymous, browserCarries, type Operation, type Requirement, type Unsent } from './describe';
import { LIMIT_MS, sizeText, type Outcome } from './send';
import * as W from './words';

/** The first sentence of a description, for a field's hint; the whole text stays under Parameters. */
export const firstSentence = (text: string | undefined) => (text ?? '').trim().split(/(?<=\.)\s/)[0] ?? '';

/** The one plain line under a call the page does not send. */
export function unsentWords(unsent: Unsent): string {
  switch (unsent.kind) {
    case 'method':
      return W.UNSENT_METHOD;
    case 'body':
      return W.UNSENT_BODY;
    case 'parameter':
      return W.UNSENT_PARAMETER(unsent.in, unsent.name);
    case 'content':
      return W.UNSENT_CONTENT(unsent.types.join(', '));
    case 'credential':
      return W.UNSENT_CREDENTIAL;
    case 'origin':
      return W.UNSENT_ORIGIN;
  }
}

function schemeWords(s: Requirement[number]): string {
  const scheme = s.scheme;
  if (!scheme) return W.SCHEME_UNKNOWN(s.name);
  const name = typeof scheme.name === 'string' ? scheme.name : s.name;
  switch (scheme.type) {
    case 'apiKey':
      return scheme.in === 'cookie'
        ? W.SCHEME_COOKIE(name)
        : scheme.in === 'query'
          ? W.SCHEME_QUERY(name)
          : W.SCHEME_HEADER(name);
    case 'http':
      return W.SCHEME_HTTP(String(scheme.scheme ?? ''));
    case 'oauth2':
      return W.SCHEME_OAUTH;
    case 'openIdConnect':
      return W.SCHEME_OPENID;
    case 'mutualTLS':
      return W.SCHEME_CERTIFICATE;
    default:
      return W.SCHEME_UNKNOWN(s.name);
  }
}

/**
 * The sign-in line: the requirements that name a scheme, as alternatives; "No sign-in needed." only when none does.
 * An empty requirement beside them is not spelled out: the schemes' own descriptions say when one is needed. When
 * the server has said that it asks for no sign-in (`free`, the words the description gives for that), a call that
 * may go with none says those words instead, and no scheme is described.
 */
export function signInWords(op: Operation, free?: string): { line: string; notes: string[] } {
  const named = op.security.filter((r) => r.length > 0);
  if (named.length === 0) return { line: W.SIGN_IN_NONE, notes: [] };
  if (free !== undefined && anonymous(op)) return { line: free, notes: [] };
  const notes = named
    .flat()
    .map((s) => (typeof s.scheme?.description === 'string' ? s.scheme.description : ''))
    .filter((d, i, all) => d && all.indexOf(d) === i);
  return { line: W.SIGN_IN(named.map((r) => r.map(schemeWords).join(W.SIGN_IN_AND))), notes };
}

/** Whether the call goes with a session the browser holds: a requirement met by the browser's own cookie. */
export const usesSession = (op: Operation) =>
  op.security.some((r) => r.length > 0 && r.every(browserCarries));

/** The name of the cookie a call's sign-in goes in, when one of its requirements is a cookie the browser carries. */
export function cookieOf(op: Operation): string | undefined {
  for (const requirement of op.security)
    for (const s of requirement)
      if (s.scheme?.type === 'apiKey' && s.scheme.in === 'cookie' && typeof s.scheme.name === 'string')
        return s.scheme.name;
  return undefined;
}

/** A description's paragraphs: split at its blank lines, the lines of one paragraph joined by a space. */
export const paragraphsOf = (text: string | undefined): string[] =>
  (text ?? '')
    .split(/\n[ \t]*\n/)
    .map((p) => p.replace(/\s*\n\s*/g, ' ').trim())
    .filter(Boolean);

/** The status line of an outcome, in words. */
export function statusWords(outcome: Outcome): string {
  switch (outcome.kind) {
    case 'answer':
      return W.STATUS_LINE(
        `${outcome.status}${outcome.statusText ? ` ${outcome.statusText}` : ''}`,
        W.MS(Math.round(outcome.ms)),
        sizeText(outcome.bytes),
        outcome.contentType.split(';')[0].trim(),
      );
    case 'stopped':
      return W.STOPPED;
    case 'timeout':
      return W.TIMED_OUT(LIMIT_MS / 1000);
    case 'failed':
      return W.NO_ANSWER;
    case 'refused':
      return W.REFUSED_ADDRESS;
  }
}

/** A value of the description as its written JSON, as text. */
export const jsonText = (value: unknown): string =>
  typeof value === 'string' ? value : (JSON.stringify(value, null, 2) ?? String(value));

/** A path with a break opportunity after each "/", so a long one wraps there and never pushes the page sideways. */
export function breakable(path: string) {
  return path.split('/').map((part, i) => (
    <Fragment key={i}>
      {i > 0 && (
        <>
          <wbr />/
        </>
      )}
      {part}
    </Fragment>
  ));
}
