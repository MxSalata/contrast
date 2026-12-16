// A refusal that is not the application's JSON: a short sentence of plain text (the edge's own) is shown as it was
// sent, a 429 is read as a rate limit with its Retry-After, and anything else keeps the one sentence for no answer.
import { afterEach, describe, expect, it, vi } from 'vitest';
import { ApiError, getWorkspace } from './client';
import { NO_ANSWER } from './words';

afterEach(() => vi.unstubAllGlobals());

function answer(response: () => Response) {
  vi.stubGlobal('fetch', async () => response());
}

async function refusal(): Promise<ApiError> {
  try {
    await getWorkspace();
  } catch (e) {
    if (e instanceof ApiError) return e;
    throw e;
  }
  throw new Error('The read was answered.');
}

const plain = (status: number, text: string, headers: Record<string, string> = {}) =>
  new Response(text, { status, headers: { 'Content-Type': 'text/plain; charset=utf-8', ...headers } });

describe("the edge's plain-text refusals", () => {
  it("reads the edge's 429 as a rate limit, with its own sentence and its Retry-After", async () => {
    answer(() =>
      plain(429, 'Too many requests from your address: wait a few seconds and try again.\n', {
        'Retry-After': '10',
      }),
    );
    const e = await refusal();
    expect(e.status).toBe(429);
    expect(e.code).toBe('rate_limited');
    expect(e.message).toBe('Too many requests from your address: wait a few seconds and try again.');
    expect(e.retryAfter).toBe(10);
  });

  it("shows the edge's 503 sentence in place of the installer's", async () => {
    answer(() =>
      plain(503, 'The demo is not answering just now: try again in a minute.\n', { 'Retry-After': '30' }),
    );
    const e = await refusal();
    expect(e.status).toBe(503);
    expect(e.message).toBe('The demo is not answering just now: try again in a minute.');
    expect(e.message).not.toBe(NO_ANSWER);
    expect(e.retryAfter).toBe(30);
  });

  it("shows the edge's 403 sentence as it was sent", async () => {
    answer(() => plain(403, 'Too many refused requests came from your address: try again later.\n'));
    const e = await refusal();
    expect(e.status).toBe(403);
    expect(e.code).toBe('server_error');
    expect(e.message).toBe('Too many refused requests came from your address: try again later.');
  });

  it('keeps the sentence for no answer for a page, an empty answer or a long text', async () => {
    answer(
      () =>
        new Response('<html><body>Bad Gateway</body></html>', {
          status: 502,
          headers: { 'Content-Type': 'text/html' },
        }),
    );
    expect((await refusal()).message).toBe(NO_ANSWER);
    answer(() => plain(502, '<html>Bad Gateway</html>'));
    expect((await refusal()).message).toBe(NO_ANSWER);
    answer(() => plain(503, '   '));
    expect((await refusal()).message).toBe(NO_ANSWER);
    answer(() => plain(503, 'x'.repeat(201)));
    expect((await refusal()).message).toBe(NO_ANSWER);
  });

  it('keeps the JSON refusal of the application as it was sent, a 429 too', async () => {
    answer(
      () =>
        new Response(
          JSON.stringify({
            code: 'quota_exceeded',
            message: 'This address has made its new visits for the hour.',
          }),
          { status: 429, headers: { 'Content-Type': 'application/json' } },
        ),
    );
    const e = await refusal();
    expect(e.code).toBe('quota_exceeded');
    expect(e.message).toBe('This address has made its new visits for the hour.');
  });
});
