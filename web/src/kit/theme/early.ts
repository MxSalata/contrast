import { APPEARANCE_KEY, ATTR, COLOR_SCHEME_KEY } from '../config';

/**
 * The early colour-scheme script, as source text. vite.config.ts serves and emits it as `color-scheme.js`, which
 * index.html loads before the bundle, so the first paint already has the right colour scheme, contrast and palette (no
 * white flash for dark-mode users, no white page before Pastel). It is built from the same constants as the appearance
 * store and useApplyAppearance (src/kit/config.ts), so the key and the attribute names cannot drift apart; appearance
 * test runs it against the store's own storage format.
 *
 * This module must import nothing but ../config: vite.config.ts loads it at build time. Plain ES5 inside the string.
 */
export function earlyScript(): string {
  const j = JSON.stringify;
  return `// Applies the stored colour scheme, contrast and palette before the first paint. Built from src/kit/theme/early.ts.
(function () {
  var root = document.documentElement;
  try {
    var stored = localStorage.getItem(${j(COLOR_SCHEME_KEY)});
    var scheme =
      stored === 'light' || stored === 'dark'
        ? stored
        : window.matchMedia && matchMedia('(prefers-color-scheme: dark)').matches
          ? 'dark'
          : 'light';
    root.setAttribute('data-mantine-color-scheme', scheme);
  } catch (e) {
    /* storage unavailable: Mantine decides after boot */
  }
  try {
    var raw = localStorage.getItem(${j(APPEARANCE_KEY)});
    var state = (raw && JSON.parse(raw).state) || {};
    var setting = state.contrast || 'auto';
    var high =
      setting === 'high' ||
      (setting !== 'normal' && window.matchMedia && matchMedia('(prefers-contrast: more)').matches);
    root.setAttribute(${j(ATTR.contrast)}, high ? 'high' : 'normal');
    // Stored as chosen; the styles apply it only to the light scheme at normal contrast.
    root.setAttribute(${j(ATTR.palette)}, state.palette === 'pastel' ? 'pastel' : 'default');
  } catch (e) {
    /* same */
  }
})();
`;
}
