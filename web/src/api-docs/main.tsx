import { StrictMode } from 'react';
import { createRoot } from 'react-dom/client';
import { ApiDocsPage } from './ApiDocsPage';
import './api-docs.css';

// The page reads the description its server keeps beside it: docs/ and openapi.json share one parent address.
createRoot(document.getElementById('root')!).render(
  <StrictMode>
    <ApiDocsPage descriptionUrl="../openapi.json" />
  </StrictMode>,
);
