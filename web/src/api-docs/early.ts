/** The attribute on the root that the page's style sheet reads for its colour scheme: "light" or "dark". */
export const SCHEME_ATTRIBUTE = 'data-mantine-color-scheme';

/** The media query that tells the system's colour scheme. */
export const DARK_QUERY = '(prefers-color-scheme: dark)';

/**
 * The page's early script, as source text. vite.config.ts serves it to the development server and emits it beside the
 * page as `color-scheme.js`, which index.html loads before the bundle (the page's policy allows no inline script), so
 * the first paint already has the system's colour scheme. A choice stored by the application the page belongs to is
 * applied by the page itself, once its description has named the key it is stored under.
 *
 * This module must import nothing: vite.config.ts loads it at build time. Plain ES5 inside the string.
 */
export function earlyScript(): string {
  const j = JSON.stringify;
  return `// Sets the system's colour scheme before the first paint. Built from the page's early.ts.
(function () {
  try {
    var dark = window.matchMedia && matchMedia(${j(DARK_QUERY)}).matches;
    document.documentElement.setAttribute(${j(SCHEME_ATTRIBUTE)}, dark ? 'dark' : 'light');
  } catch (e) {
    /* no media queries: the style sheet follows the system by itself */
  }
})();
`;
}
