// A stand-in in front of the development data that refuses the page's next starts (POST /workspace) with the answer
// given and passes every other request on, as the demo does when it cannot open another workspace.
import { vi } from 'vitest';

const isStart = (input: RequestInfo | URL, init?: RequestInit) => {
  const url = new URL(
    typeof input === 'string' || input instanceof URL ? String(input) : input.url,
    'http://localhost',
  );
  return url.pathname.endsWith('/api/v1/workspace') && (init?.method ?? 'GET').toUpperCase() === 'POST';
};

/** Refuses the next `times` starts with `answer`; returns the count of starts sent from then on, refused or not. */
export function refuseStarts(times: number, answer: () => Response) {
  const inner = globalThis.fetch;
  let left = times;
  const sent = { starts: 0 };
  vi.stubGlobal('fetch', (input: RequestInfo | URL, init?: RequestInit) => {
    if (!isStart(input, init)) return inner(input, init);
    sent.starts += 1;
    if (left <= 0) return inner(input, init);
    left -= 1;
    return Promise.resolve(answer());
  });
  return sent;
}

/** The demo's answer when every place for a visitor is taken. */
export const DEMO_FULL = 'The demo is full right now; come back in a few minutes.';
export const demoFull = () =>
  new Response(
    JSON.stringify({
      code: 'quota_exceeded',
      message: DEMO_FULL,
      correlationId: 'c-000000000000000000000000',
      details: { limit: 'visitors', value: 200 },
    }),
    { status: 429, headers: { 'Content-Type': 'application/json' } },
  );

/** The demo's answer when this address has opened as many visits as it may in an hour. */
export const HOURLY_LIMIT =
  'Too many new visits came from your address in the last hour; wait an hour and try again.';
export const hourlyLimit = () =>
  new Response(
    JSON.stringify({
      code: 'quota_exceeded',
      message: HOURLY_LIMIT,
      correlationId: 'c-000000000000000000000000',
      details: { limit: 'new_visitors', value: 20 },
    }),
    { status: 429, headers: { 'Content-Type': 'application/json', 'Retry-After': '3600' } },
  );
