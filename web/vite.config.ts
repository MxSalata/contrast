/// <reference types="vitest/config" />
import { defineConfig, type Plugin } from 'vite';
import react from '@vitejs/plugin-react';
import { fileURLToPath, URL } from 'node:url';
import { existsSync, readFileSync } from 'node:fs';
import { earlyScript } from './src/kit/theme/early';
import { earlyScript as apiPageEarlyScript } from './src/api-docs/early';

// The web page's Vite configuration.
//
//   vite build              web/dist/, which the web gateway serves at /contrast/ (committed; CI builds it again and
//                           compares the bytes)
//   vite --mode mock        the development server on a mock of the API made from tests/reference, at /contrast/
//   vite build --mode mock  the same page with the mock, into dist-mock/, which is never committed
//   vite                    the development server; /contrast/api goes to CONTRAST_URL when it is set
//   vite build --mode api-docs
//                           the API page, from src/api-docs/ into web/dist/api-docs/ (committed with web/dist/), which
//                           the instance serves beside the API's description at /contrast/api/v1/docs/; npm run build
//                           makes it after the page, whose build empties web/dist/ first
//
// Only the mock mode loads the mock: main.tsx asks for it behind a test of the mode, which Vite writes as a constant, so
// every other build drops the branch and its chunk. scripts/check-dist.mjs proves that on web/dist/.

const brand = JSON.parse(readFileSync(new URL('./src/brand/brand.json', import.meta.url), 'utf8')) as {
  name: string;
  tagline: string;
};
const { version } = JSON.parse(readFileSync(new URL('./package.json', import.meta.url), 'utf8')) as {
  version: string;
};

/**
 * The page's Content-Security-Policy: scripts, styles, images and calls from the page's own origin only (Mantine
 * writes some styles inline). Nothing is fetched from anywhere else.
 */
const PAGE_POLICY = [
  "default-src 'self'",
  "script-src 'self'",
  "style-src 'self' 'unsafe-inline'",
  "img-src 'self' data:",
  "font-src 'self' data:",
  "connect-src 'self'",
  "base-uri 'none'",
  "form-action 'self'",
].join('; ');

/**
 * The API page's policy: the one the instance sends with it, less frame-ancestors, which a meta element cannot carry.
 * No inline style, no inline script, no evaluation: the page is written for it.
 */
const API_PAGE_POLICY = [
  "default-src 'self'",
  "script-src 'self'",
  "style-src 'self'",
  "img-src 'self' data:",
  "font-src 'self'",
  "connect-src 'self'",
  "object-src 'none'",
  "base-uri 'none'",
  "form-action 'self'",
].join('; ');

/** A policy as a meta element right after the charset, for any way the built file is served. */
function contentSecurityPolicy(policy: string): Plugin {
  return {
    name: 'contrast-content-security-policy',
    apply: 'build',
    transformIndexHtml: (html) =>
      html.replace(
        '<meta charset="UTF-8" />',
        `$&\n    <meta http-equiv="Content-Security-Policy" content="${policy}" />`,
      ),
  };
}

/** The colour scheme applied before the first paint, as a file of its own because the policy allows no inline script. */
function earlyAppearance(): Plugin {
  const source = earlyScript();
  return {
    name: 'contrast-early-appearance',
    configureServer(server) {
      server.middlewares.use((req, res, next) => {
        if (req.url?.split('?')[0].endsWith('/color-scheme.js')) {
          res.setHeader('Content-Type', 'text/javascript');
          res.end(source);
          return;
        }
        next();
      });
    },
    generateBundle() {
      this.emitFile({ type: 'asset', fileName: 'color-scheme.js', source });
    },
    transformIndexHtml: (html) =>
      html.replaceAll('%KIT_APP_NAME%', brand.name).replaceAll('%KIT_APP_TAGLINE%', brand.tagline),
  };
}

/**
 * The API page's own early script, emitted beside it as `color-scheme.js` and served to the development server: the
 * system's colour scheme before the first paint. It reads nothing the application stores.
 */
function apiPageEarlyScheme(): Plugin {
  const source = apiPageEarlyScript();
  return {
    name: 'api-page-early-scheme',
    configureServer(server) {
      server.middlewares.use((req, res, next) => {
        if (req.url?.split('?')[0].endsWith('/color-scheme.js')) {
          res.setHeader('Content-Type', 'text/javascript');
          res.end(source);
          return;
        }
        next();
      });
    },
    generateBundle() {
      this.emitFile({ type: 'asset', fileName: 'color-scheme.js', source });
    },
  };
}

export default defineConfig(({ mode }) => {
  if (mode === 'api-docs')
    return {
      root: fileURLToPath(new URL('./src/api-docs', import.meta.url)),
      base: './',
      publicDir: false,
      plugins: [react(), apiPageEarlyScheme(), contentSecurityPolicy(API_PAGE_POLICY)],
      resolve: { alias: { '@': fileURLToPath(new URL('./src', import.meta.url)) } },
      esbuild: { charset: 'ascii' },
      build: {
        outDir: fileURLToPath(new URL('./dist/api-docs', import.meta.url)),
        emptyOutDir: true,
        sourcemap: false,
      },
    };
  const mock = mode === 'mock';
  const target = process.env.CONTRAST_URL;
  const web = fileURLToPath(new URL('.', import.meta.url));
  const reference = fileURLToPath(new URL('../tests/reference', import.meta.url));
  // The supplied files, from which the mock names the baskets on a packing list.
  const dataset = fileURLToPath(new URL('../data/dataset', import.meta.url));
  // The weather file, from which the mock answers the humidity routes.
  const weather = fileURLToPath(new URL('../data/weather', import.meta.url));
  return {
    base: '/contrast/',
    plugins: [react(), earlyAppearance(), contentSecurityPolicy(PAGE_POLICY)],
    define: {
      __APP_VERSION__: JSON.stringify(version),
      // The dashboard's picture is drawn only when the build holds it, never as a broken image.
      __CONTRAST_DASHBOARD_PICTURE__: JSON.stringify(
        existsSync(new URL('./public/dashboard.png', import.meta.url)),
      ),
    },
    resolve: { alias: { '@': fileURLToPath(new URL('./src', import.meta.url)) } },
    server: {
      port: 5173,
      strictPort: true,
      fs: { allow: mock || mode === 'test' ? [web, reference, dataset, weather] : [web] },
      proxy: !mock && target ? { '/contrast/api': { target, changeOrigin: true } } : undefined,
    },
    preview: { port: 4174, strictPort: true },
    // Every character outside ASCII is written as an escape in the built scripts and style sheets, so the page reads
    // the same whatever character set the gateway names for them.
    esbuild: { charset: 'ascii' },
    build: {
      outDir: mock ? 'dist-mock' : 'dist',
      emptyOutDir: true,
      sourcemap: false,
      chunkSizeWarningLimit: mock ? 3000 : 800,
    },
    test: {
      environment: 'jsdom',
      globals: true,
      setupFiles: ['src/test/setup.ts'],
      css: false,
      testTimeout: 30_000,
    },
  };
});
