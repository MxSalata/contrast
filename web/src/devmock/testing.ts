// The mock for the page's unit tests: every fetch of a test goes to one mock, made fresh by each call.
import { vi } from 'vitest';
import { createMockApi, type MockOptions } from './api';

export function mockApi(options: MockOptions = {}) {
  const api = createMockApi({ analysisMs: 50, decisionMs: 50, ...options });
  const calls: Request[] = [];
  vi.stubGlobal('fetch', (input: RequestInfo | URL, init?: RequestInit) => {
    const url =
      typeof input === 'string' || input instanceof URL
        ? new URL(String(input), 'http://localhost')
        : input.url;
    const request = new Request(url, init);
    calls.push(request.clone());
    return api.handle(request);
  });
  return { api, calls };
}

/**
 * A gate for the mock's waits: a request given `gate.closed` waits until the test calls `gate.open()`, so a state the
 * page shows while it waits stays on screen until the test has looked at it.
 */
export function gate() {
  let open!: () => void;
  const closed = new Promise<void>((done) => {
    open = done;
  });
  return { closed, open };
}
