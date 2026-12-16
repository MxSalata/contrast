// The header's tests open the whole page on the development mock, as a base workspace on an installation or as a
// visitor's workspace on the public demo. The mock answers as the base workspace; for a visitor the page's two reads of
// the workspace itself are answered as the demo answers them, everything else as the mock does.
import { render } from '@testing-library/react';
import { vi } from 'vitest';
import { App } from '@/App';
import { createQueryClient } from '@/api/hooks';
import type { MockOptions } from '@/devmock/api';
import { mockApi } from '@/devmock/testing';

export interface PageOptions extends MockOptions {
  /** `visitor`: a visitor's own workspace on the public demo; `shared`: the demo's read-only shared view. */
  workspace?: 'base' | 'visitor' | 'shared';
  /** Answers a request before the mock does; return nothing to let the mock answer. */
  before?: (path: string, request: Request) => Response | undefined | Promise<Response | undefined>;
}

const WORKSPACE = '/contrast/api/v1/workspace';

/** The demo's way of describing a workspace, applied to the mock's answers of POST /workspace, GET /workspace and
 * POST /workspace/reset. */
const workspaceIdOf = (workspace: 'visitor' | 'shared') =>
  workspace === 'visitor' ? 'v-0123456789abcdef-friday' : 'base';

function asDemo(body: Record<string, unknown>, workspace: 'visitor' | 'shared') {
  const context = body.context as Record<string, unknown>;
  body.context = {
    ...context,
    workspaceId: workspaceIdOf(workspace),
    kind: workspace === 'visitor' ? 'visitor' : 'base',
    readOnly: workspace === 'shared',
    expiresAt: workspace === 'visitor' ? new Date(Date.now() + 86_400_000).toISOString() : null,
  };
  if ('mode' in body) body.mode = 'demo';
  return body;
}

export function renderHeaderPage(hash = '#/', { workspace = 'base', before, ...options }: PageOptions = {}) {
  const mock = mockApi(options);
  if (workspace !== 'base' || before) {
    vi.stubGlobal('fetch', async (input: RequestInfo | URL, init?: RequestInit) => {
      const request =
        typeof input === 'string' || input instanceof URL
          ? new Request(new URL(String(input), 'http://localhost'), init)
          : new Request(input, init);
      mock.calls.push(request.clone());
      const path = new URL(request.url).pathname;
      const early = await before?.(path.replace('/contrast/api/v1', ''), request);
      if (early) return early;
      const answer = await mock.api.handle(request);
      const describesWorkspace = path === WORKSPACE || path === `${WORKSPACE}/reset`;
      if (workspace === 'base' || !answer.ok) return answer;
      if (!describesWorkspace) {
        // Every other answer names the same workspace, as the instance's do.
        if (!(answer.headers.get('Content-Type') ?? '').includes('json')) return answer;
        const body = (await answer.json()) as { context?: Record<string, unknown> } | null;
        if (body?.context) body.context.workspaceId = workspaceIdOf(workspace);
        return new Response(JSON.stringify(body), { status: answer.status, headers: answer.headers });
      }
      const body = asDemo(await answer.json(), workspace);
      return new Response(JSON.stringify(body), { status: answer.status, headers: answer.headers });
    });
  }
  document.documentElement.lang = 'en-GB';
  document.title = 'Contrast';
  window.scrollTo = () => {};
  window.location.hash = hash;
  const view = render(<App client={createQueryClient()} />);
  return { ...view, ...mock };
}

/** A refusal as the API words it. */
export const refusal = (status: number, code: string, message: string) =>
  new Response(JSON.stringify({ code, message, correlationId: 'c-000000000000000000000001' }), {
    status,
    headers: { 'Content-Type': 'application/json' },
  });
