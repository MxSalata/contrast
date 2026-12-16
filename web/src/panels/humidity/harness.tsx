// What the folder's tests share: the page's providers around a piece, the development mock for the workspace's own
// routes (with the humidity status GET /workspace should carry), and stand-ins for the two weather requests.
import { MantineProvider } from '@mantine/core';
import { QueryClientProvider } from '@tanstack/react-query';
import { render } from '@testing-library/react';
import type { ReactElement } from 'react';
import { vi } from 'vitest';
import type { Action } from '@/api/client';
import { createQueryClient } from '@/api/hooks';
import type { OperationEnvelope } from '@/api/types';
import { createMockApi, type MockOptions } from '@/devmock/api';
import { theme } from '@/kit/theme';
import { connectHumidity } from './hooks';
import type { HumidityDecideRequest, WeatherStatus, WeatherStatusEnvelope } from './status';

/**
 * Every fetch goes to the development mock; GET /workspace answers with `workspaceHumidity` in place of the mock's null, so
 * it carries the status a test names.
 */
export function mockRoutes({
  workspaceHumidity = null,
  ...options
}: MockOptions & { workspaceHumidity?: WeatherStatus | null } = {}) {
  const api = createMockApi({ analysisMs: 50, decisionMs: 50, ...options });
  vi.stubGlobal('fetch', async (input: RequestInfo | URL, init?: RequestInit) => {
    const url =
      typeof input === 'string' || input instanceof URL
        ? new URL(String(input), 'http://localhost')
        : new URL(input.url);
    const request = new Request(url, init);
    const answer = await api.handle(request);
    if (request.method === 'GET' && url.pathname.endsWith('/workspace') && answer.ok) {
      const body = await answer.json();
      return new Response(JSON.stringify({ ...body, humidity: workspaceHumidity }), {
        status: answer.status,
        headers: answer.headers,
      });
    }
    return answer;
  });
  return api;
}

/** Stand-ins for GET /weather/status and the decide route: the status a test sets, and the decisions sent. */
export function fakeWeather(first: WeatherStatusEnvelope) {
  let current = first;
  let refusal: Error | null = null;
  const getWeatherStatus = vi.fn(async () => structuredClone(current));
  const decideHumidity = vi.fn(
    async (
      decisionIssueId: string,
      _request: HumidityDecideRequest,
      action: Action,
    ): Promise<OperationEnvelope> => {
      if (refusal) throw refusal;
      return {
        operation: {
          operationId: 'op-1-6',
          kind: 'decision',
          state: 'running',
          subject: { type: 'decision_issue', id: decisionIssueId },
          step: 'deciding',
          createdAt: '2026-12-11T14:40:00Z',
          updatedAt: '2026-12-11T14:40:00Z',
          deadlineAt: null,
          pollAfterSeconds: 1,
          result: null,
          error: null,
          correlationId: action.correlationId,
        },
        context: current.context,
      };
    },
  );
  connectHumidity({ getWeatherStatus, decideHumidity });
  return {
    getWeatherStatus,
    decideHumidity,
    /** The status the next read answers. */
    set(next: WeatherStatusEnvelope) {
      current = next;
    },
    /** The next decisions are refused with this error, until it is cleared with null. */
    refuse(error: Error | null) {
      refusal = error;
    },
  };
}

/** A piece of the page with its query cache and theme; the cache is returned, so a test can wait on an answer. */
export function renderWithPage(ui: ReactElement) {
  const client = createQueryClient();
  const view = render(
    <QueryClientProvider client={client}>
      <MantineProvider theme={theme}>{ui}</MantineProvider>
    </QueryClientProvider>,
  );
  return { ...view, client };
}
