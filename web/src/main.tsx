import '@mantine/core/styles.css';
import './kit/theme/styles/index.css';
import './brand/brand.css';

import { StrictMode } from 'react';
import { createRoot } from 'react-dom/client';
import App from './App';

/**
 * Start: in the development mode "mock" the page's calls go to the mock of the API first (src/devmock); in every
 * other build the mode is a constant that is not "mock", so the bundler drops this branch and the mock with it.
 */
async function start() {
  if (import.meta.env.MODE === 'mock') {
    const { installMockApi } = await import('./devmock/install');
    installMockApi();
  }
  createRoot(document.getElementById('root')!).render(
    <StrictMode>
      <App />
    </StrictMode>,
  );
}

void start();
