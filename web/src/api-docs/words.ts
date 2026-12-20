// Every sentence the API page writes. The page names no application of its own: the API's title, version, summary
// and descriptions, the first call, its label, the application's name and address all come from the description it
// reads. Plain words, present tense, and only what the page does.

/** The document's title until the description names the API. */
export const PAGE_TITLE = 'API';

export const SKIP_TO_CALL = 'Skip to the call';
export const CALLS = 'Calls';
export const READING = (url: string) => `Reading the description from ${url}.`;
export const NOT_READ = (url: string, why: string) => `The description could not be read from ${url}: ${why}`;
export const TRY_AGAIN = 'Try again';
export const WHY_STATUS = (status: number, text: string) =>
  `the answer was ${status}${text ? ` ${text}` : ''}.`;
export const WHY_NO_ANSWER = 'no answer came.';
export const WHY_NOT_JSON = 'the answer is not JSON.';
export const WHY_NOT_OPENAPI = 'the answer is not an OpenAPI description (it needs openapi, info and paths).';
export const WHY_TOO_LONG = 'the answer is longer than this page reads.';

export const VERSION = (version: string, openapi: string) => `version ${version} · OpenAPI ${openapi}`;
export const BACK_TO = (name: string) => `Back to ${name}`;
/** Read after the API's name in the link the mark and the name make, so the link's name begins with its visible words. */
export const HOME_WHERE = (name: string) => `, back to ${name}`;
export const INTRO =
  'This page reads the description served beside it. It sends GET requests from this browser to the server that ' +
  'serves it. Every call, of any method, comes with a curl command to copy.';
export const COUNTS = (calls: number, sendable: number) =>
  `${calls} ${calls === 1 ? 'call' : 'calls'} · ${sendable} can be sent`;
export const NOT_SENT_SR = 'not sent from this page';
export const NO_TAG = 'Other calls';

export const DEPRECATED = 'The description marks this call as deprecated.';
export const SIGN_IN_NONE = 'No sign-in needed.';
export const SIGN_IN = (alternatives: string[]) => `Sign-in: ${alternatives.join(', or ')}.`;
export const SIGN_IN_AND = ' and ';
export const SCHEME_COOKIE = (name: string) =>
  `the cookie ${name}, which this browser sends when it holds it`;
export const SCHEME_HEADER = (name: string) => `the header ${name}`;
export const SCHEME_QUERY = (name: string) => `the query parameter ${name}`;
export const SCHEME_HTTP = (scheme: string) => `HTTP ${scheme}`;
export const SCHEME_OAUTH = 'OAuth 2.0';
export const SCHEME_OPENID = 'OpenID Connect';
export const SCHEME_CERTIFICATE = 'a client certificate';
export const SCHEME_UNKNOWN = (name: string) => `${name}, which the description does not define`;

// One plain line under a call the page does not send, for each reason.
export const UNSENT_METHOD = 'This page sends GET requests only. To make this call, copy the command below.';
export const UNSENT_BODY = 'This call needs a request body, which this page does not send.';
export const UNSENT_PARAMETER = (where: string, name: string) =>
  `This call needs the ${where} parameter ${name}, which this page does not form.`;
export const UNSENT_CONTENT = (types: string) =>
  `This call answers in a form this page does not read (${types}).`;
export const UNSENT_CREDENTIAL = 'This call needs a credential that this page does not send.';
export const UNSENT_ORIGIN =
  'This description names a server on another origin; this page sends only to its own.';

export const REQUIRED = '(required)';
export const NOT_SENT_OPTION = '(not sent)';
export const DEFAULT_IS = (value: string) => `Default: ${value}.`;
export const LIST_HINT = 'Several values, separated by commas.';
export const FILL_IN = (name: string) => `Fill in ${name} first.`;
export const NOT_DOTS = (name: string) => `${name} cannot be only dots: the address would step back a level.`;
export const SEND = 'Send';
/** Over the call as a command to copy, and its button. */
export const CURL = 'As a curl command';
export const COPY = 'Copy';
export const COPIED = 'Copied';
export const NOT_COPIED = 'Not copied: select the command and copy it by hand.';
export const CURL_MISSING = (names: string[]) =>
  `Fill in ${names.join(' and ')} above, or replace ${names.map((n) => `{${n}}`).join(' and ')} in the command.`;
export const CURL_PLACEHOLDER = (names: string[]) =>
  `Replace ${names.map((n) => `<${n}>`).join(' and ')} with a value of your own.`;
export const CURL_KEY = (name: string) => `${name} is a new one each time this call is opened.`;
export const CURL_COOKIE = (name: string) =>
  `Where a sign-in is asked, add your browser's cookie: -b "${name}=<its value>".`;
export const STOP = 'Stop';
export const ADDRESS = 'Address sent';

export const SESSION_NONE = "This page uses this browser's session, and this browser has none yet.";
export const SESSION_OPEN = (name: string) => `Opening ${name} first gives it one:`;
export const SESSION_OPEN_LINK = (name: string) => `Open ${name}`;
export const SESSION_OPEN_PLAIN = 'Opening the application in this browser first gives it one.';

export const EXAMPLE = 'Example';
/** Over the description's example of an answer, folded once a request has been sent; and over the answer itself. */
export const EXAMPLE_ANSWER = 'Example answer';
export const ANSWER = 'Answer from this instance';
export const NO_EXAMPLE = 'The description gives no example of this answer.';
export const SENDING = 'Sending…';
/** In the place of the example while a call the address named is sent on arrival, so the example is never read as it. */
export const READING_ANSWER = "Reading this instance's answer…";
export const STATUS_LINE = (status: string, ms: string, size: string, type: string) =>
  [status, ms, size, type].filter(Boolean).join(' · ');
export const MS = (ms: number) => `${ms.toLocaleString('en-GB')} ms`;
export const NO_BODY = 'The answer has no body.';
export const STOPPED = 'Stopped before the answer came.';
export const TIMED_OUT = (seconds: number) => `No answer within ${seconds} seconds; the request was stopped.`;
export const NO_ANSWER =
  'No answer: the request did not complete. The server may be stopped or unreachable, or it answered with a ' +
  'redirect, which this page does not follow.';
export const REFUSED_ADDRESS =
  "Not sent: the address is not on this page's origin under the server's path given by the description.";
export const TOO_LONG = (limit: string) =>
  `The answer is longer than ${limit}; this shows its first ${limit}.`;
export const ANSWER_BODY = 'Answer body';
export const SHOW_ALL = (lines: number) => `Show all ${lines.toLocaleString('en-GB')} lines`;

export const ABOUT = 'About this call';
export const ABOUT_API = 'About this API';
export const PARAMETERS = 'Parameters';
/**
 * No parameter is in the description. On the discovered page a route map holds no query parameters, so the call's own
 * comment, its title above, says what it needs.
 */
export const NO_PARAMETERS = 'The description names no parameters for this call.';
export const NOT_FORMED = (names: string[]) => `Not formed by this page, so never sent: ${names.join(', ')}.`;
export const PARAMETER_WHERE = (where: string) => `in ${where}`;
export const REQUEST_BODY = 'Request body';
export const BODY_REQUIRED = 'Required.';
export const ANSWERS = 'Answers';
export const HEADERS = (names: string[]) => `Headers: ${names.join(', ')}.`;
export const SHAPE = 'The JSON Schema, as written';
/** The table of a body's fields. */
export const FIELDS = 'Fields';
export const FIELDS_OF = (name: string) => `Fields of ${name}`;
export const FIELD = 'Field';
export const TYPE = 'Type';
export const MEANING = 'What it is';
export const FIELD_OPTIONAL = 'optional';
export const VALUES = (values: string[]) => `One of: ${values.join(', ')}.`;
export const INSIDE = (count: number, name?: string) =>
  `${name ? `${name}: its` : 'Its'} ${count} ${count === 1 ? 'field' : 'fields'}`;
export const INSIDE_AGAIN = (name?: string) =>
  `The same fields as ${name ?? 'the shape'} open above; not opened again.`;
export const NO_FIELDS = 'This body has no named fields.';
/** Under the status line of an answer: the headers the description names for it, then all of them, folded. */
export const ALL_HEADERS = (count: number) => `All ${count} response ${count === 1 ? 'header' : 'headers'}`;
export const EXAMPLE_NAMED = (name: string) => `Example: ${name}`;
export const OUTSIDE_EXAMPLE = (url: string) =>
  `An example kept outside the description, at ${url}; not fetched.`;
export const REFERENCES = 'References in this shape';
export const CYCLE = 'leads back into a shape open above; not followed';
export const OUTSIDE_REFERENCE = 'a reference to another file; not followed';
export const MISSING_REFERENCE = 'not found in this description';
export const SHOWN_ABOVE = 'Go to it';

export const SUBSET_TITLE = 'What this page reads of OpenAPI';
export const SUBSET = [
  'Every operation of every method is listed, grouped by its first tag in the order the description declares them.',
  'Local references are resolved, with their escapes; a reference that leads back into a shape already open is ' +
    'shown as a link and not followed, and a reference to another file is not followed.',
  'A body is shown as a table of its fields, each with its type in plain words and its description, local ' +
    "references resolved and an allOf's parts joined; alternatives (oneOf, anyOf) are listed one after the other. " +
    'Its written JSON Schema is kept beside the table, folded.',
  "Parameters of the path and of the operation are merged by name and place; the operation's win.",
  "The server's path comes from the operation, else its path, else the root; with none, it is /.",
  "An operation's security replaces the root's.",
  "Send is offered for GET only, to this page's own origin under the server's path, with path and query " +
    'parameters in their simple and form styles. A redirect is refused, a request stops after 15 seconds or at a ' +
    'press of Stop, and at most 1 MB of an answer is read.',
  "The curl command of a call holds its whole address on this page's origin, each header the description " +
    'requires (its one allowed value, else its example; a new UUID for Idempotency-Key) and the first example of ' +
    'its JSON body. The page never runs it.',
  'Descriptions are shown as plain text in their paragraphs, a first word that ends in a colon as the ' +
    "paragraph's label; Markdown is not rendered. A call the page cannot send says why.",
];
