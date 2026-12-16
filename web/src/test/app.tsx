// Renders the whole page on the development mock at a hash route, as a browser would open it.
import { render } from '@testing-library/react';
import { App } from '@/App';
import { createQueryClient } from '@/api/hooks';
import { mockApi } from '@/devmock/testing';
import type { MockOptions } from '@/devmock/api';

export function renderPage(hash = '#/', options: MockOptions = {}) {
  const mock = mockApi(options);
  // The document as index.html makes it: its language and title.
  document.documentElement.lang = 'en-GB';
  document.title = 'Contrast';
  // jsdom does not scroll; the tour scrolls each section into view.
  window.scrollTo = () => {};
  window.location.hash = hash;
  const client = createQueryClient();
  const view = render(<App client={client} />);
  return { ...view, ...mock, client };
}
