import { describe as group, expect, it, vi } from 'vitest';
import { describe, prefillOf, type Obj, type Operation } from './describe';
import { apiDescription } from './test-description';
import { addressOf, allowed, LIMIT_BYTES, send, sizeText } from './send';
import { statusWords } from './present';

const ORIGIN = 'http://localhost:3000';
const AT = new URL('/contrast/api/v1/openapi.json', ORIGIN);
const doc = apiDescription();
const model = describe(doc, AT, ORIGIN);
const call = (id: string) => model.operations.find((o) => o.operationId === id)!;
const urlOf = (op: Operation, values = prefillOf(op)) => {
  const built = addressOf(op, values);
  if (!built.ok) throw new Error(`no address: fill in ${built.missing}`);
  return built.url;
};

/** A fetch that answers once with this body and status, and remembers what it was asked. */
function answering(body: BodyInit | null, init: ResponseInit = {}) {
  return vi.fn(async (input: RequestInfo | URL, options?: RequestInit) => {
    void input;
    void options;
    return new Response(body, init);
  });
}

group('Send', () => {
  it('sends the first call as one GET to the page own origin, with only Accept', async () => {
    const op = call('getNextLot');
    const url = urlOf(op);
    expect(url.href).toBe(`${ORIGIN}/contrast/api/v1/lots/next?part=PART004&quantity=1&shipDate=2026-12-11`);
    const fetchImpl = answering('{"result":"covered"}', {
      status: 200,
      headers: { 'Content-Type': 'application/json' },
    });
    const outcome = await send(op, url, { origin: ORIGIN, fetchImpl });
    expect(fetchImpl).toHaveBeenCalledTimes(1);
    const [address, options] = fetchImpl.mock.calls[0];
    expect(address).toBe(url.href);
    expect(options).toMatchObject({
      method: 'GET',
      credentials: 'same-origin',
      cache: 'no-store',
      redirect: 'error',
      headers: { Accept: 'application/json' },
    });
    expect(Object.keys(options!.headers as object)).toEqual(['Accept']);
    expect(outcome).toMatchObject({ kind: 'answer', status: 200, bytes: 20, truncated: false });
    expect(outcome.kind === 'answer' && outcome.text).toBe('{"result": "covered"}');
  });

  it('puts path values in percent-encoded, keeps a value of dots from stepping out, and waits for a path value', () => {
    const op = call('getPart');
    expect(urlOf(op, { 'path:partId': 'a/b c' }).pathname).toBe('/contrast/api/v1/parts/a%2Fb%20c');
    expect(addressOf(op, { 'path:partId': '..' })).toEqual({ ok: false, missing: 'partId', why: 'dots' });
    expect(urlOf(op, { 'path:partId': '...x' }).pathname).toBe('/contrast/api/v1/parts/...x');
    expect(addressOf(op, { 'path:partId': '' })).toEqual({ ok: false, missing: 'partId', why: 'empty' });
  });

  it('leaves an empty optional field out of the address', () => {
    const op = call('getNextLot');
    expect(urlOf(op, { 'query:part': 'PART004', 'query:quantity': '', 'query:scenario': '' }).search).toBe(
      '?part=PART004',
    );
  });

  it('refuses another origin, and an address outside the server path, without a request', async () => {
    const op = call('getNextLot');
    const fetchImpl = answering('{}');
    expect(
      await send(op, new URL('https://elsewhere.example/contrast/api/v1/lots/next'), {
        origin: ORIGIN,
        fetchImpl,
      }),
    ).toEqual({
      kind: 'refused',
    });
    expect(await send(op, new URL(`${ORIGIN}/contrast/other`), { origin: ORIGIN, fetchImpl })).toEqual({
      kind: 'refused',
    });
    expect(allowed(op, new URL(`${ORIGIN}/contrast/api/v1x/lots/next`), ORIGIN)).toBe(false);
    const elsewhere = describe(
      { ...doc, servers: [{ url: 'https://elsewhere.example/contrast/api/v1' }] } as Obj,
      AT,
      ORIGIN,
    ).operations.find((o) => o.operationId === 'getNextLot')!;
    expect(elsewhere.unsent).toEqual({ kind: 'origin' });
    expect(await send(elsewhere, urlOf(elsewhere), { origin: ORIGIN, fetchImpl })).toEqual({
      kind: 'refused',
    });
    const post = call('approveRelease');
    expect(
      await send(post, new URL(`${ORIGIN}/contrast/api/v1/releases`), { origin: ORIGIN, fetchImpl }),
    ).toEqual({
      kind: 'refused',
    });
    expect(fetchImpl).not.toHaveBeenCalled();
  });

  it('refuses a redirect: the request fails, and an answer that came from elsewhere is not shown', async () => {
    const op = call('getLive');
    // redirect: 'error' makes the browser's fetch reject when the answer is a redirect.
    const rejecting = vi.fn(async () => {
      throw new TypeError('Failed to fetch');
    });
    const failed = await send(op, urlOf(op), { origin: ORIGIN, fetchImpl: rejecting });
    expect(failed.kind).toBe('failed');
    expect(statusWords(failed)).toMatch(/^No answer: the request did not complete\..*redirect/);
    const redirected = vi.fn(async () => {
      const r = new Response('{}', { status: 200 });
      Object.defineProperty(r, 'redirected', { value: true });
      return r;
    });
    expect((await send(op, urlOf(op), { origin: ORIGIN, fetchImpl: redirected })).kind).toBe('failed');
  });

  it('stops after the time limit, and at a press of Stop', async () => {
    const op = call('getLive');
    const hanging = vi.fn(
      (_: RequestInfo | URL, options?: RequestInit) =>
        new Promise<Response>((_resolve, reject) => {
          options?.signal?.addEventListener('abort', () => reject(new DOMException('aborted', 'AbortError')));
        }),
    );
    const late = await send(op, urlOf(op), { origin: ORIGIN, fetchImpl: hanging, limitMs: 30 });
    expect(late.kind).toBe('timeout');
    expect(statusWords(late)).toBe('No answer within 15 seconds; the request was stopped.');
    const stop = new AbortController();
    const pending = send(op, urlOf(op), { origin: ORIGIN, fetchImpl: hanging, stop: stop.signal });
    stop.abort();
    const stopped = await pending;
    expect(stopped.kind).toBe('stopped');
    expect(statusWords(stopped)).toBe('Stopped before the answer came.');
  });

  it('reads at most 1 MB of a longer answer and says so', async () => {
    const op = call('getOpenApi');
    let pulled = 0;
    const stream = new ReadableStream<Uint8Array>({
      pull(controller) {
        pulled += 1;
        if (pulled > 40) controller.close();
        else controller.enqueue(new Uint8Array(64 * 1024).fill(97));
      },
    });
    const fetchImpl = answering(stream, { status: 200, headers: { 'Content-Type': 'application/json' } });
    const outcome = await send(op, urlOf(op), { origin: ORIGIN, fetchImpl });
    expect(outcome).toMatchObject({ kind: 'answer', truncated: true, bytes: LIMIT_BYTES });
    expect(pulled).toBeLessThan(40);
    expect(outcome.kind === 'answer' && outcome.text.length).toBe(LIMIT_BYTES);
  });

  it('shows any status with its time, size and type, and a body that is not JSON as it came', async () => {
    const op = call('getNextLot');
    const refused = await send(op, urlOf(op), {
      origin: ORIGIN,
      fetchImpl: answering(
        '{"code":"visitor_required","message":"Open the demo page first to get a workspace."}',
        {
          status: 401,
          statusText: 'Unauthorized',
          headers: { 'Content-Type': 'application/json; charset=utf-8' },
        },
      ),
      now: (() => {
        let t = 0;
        return () => (t += 38);
      })(),
    });
    expect(statusWords(refused)).toBe('401 Unauthorized · 38 ms · 84 B · application/json');
    expect(refused.kind === 'answer' && refused.text).toContain(
      '"message": "Open the demo page first to get a workspace."',
    );
    const text = await send(op, urlOf(op), {
      origin: ORIGIN,
      fetchImpl: answering('<html>Bad gateway</html>', {
        status: 502,
        headers: { 'Content-Type': 'text/html' },
      }),
    });
    expect(text).toMatchObject({ kind: 'answer', status: 502, text: '<html>Bad gateway</html>' });
  });

  it('writes sizes in bytes, kilobytes and megabytes', () => {
    expect(sizeText(84)).toBe('84 B');
    expect(sizeText(3480)).toBe('3.4 KB');
    expect(sizeText(LIMIT_BYTES)).toBe('1 MB');
  });
});
