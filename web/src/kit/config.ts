/**
 * The one place that names the app. Renaming it changes APP_SLUG here (and the brand layer
 * in src/brand); every storage key, the path IRIS serves the build at and the early colour-scheme script derive from it.
 *
 * This module must stay free of imports: vite.config.ts and the early script generator read it at build time.
 */

/** The app's slug: lower case letters, digits and hyphens. Used in storage keys and the served path. */
export const APP_SLUG = 'contrast';

/** The localStorage key of the appearance store (contrast, palette, detail level). */
export const APPEARANCE_KEY = `${APP_SLUG}.appearance`;

/** Mantine's own key for the colour scheme (light, dark, auto). Fixed by Mantine; listed so the early script agrees. */
export const COLOR_SCHEME_KEY = 'mantine-color-scheme-value';

/**
 * The attributes the system layer writes on <html>. The CSS in src/kit/theme/styles keys on these names, so they are
 * neutral (data-kit-*) and do not change with the slug.
 */
export const ATTR = {
  /** `normal` or `high`: the contrast in effect. */
  contrast: 'data-kit-contrast',
  /** `default` or `pastel`: the light palette as chosen (CSS applies it only to light at normal contrast). */
  palette: 'data-kit-palette',
} as const;

/** The dataset property for an attribute name: `data-kit-contrast` to `kitContrast`. */
export const datasetKey = (attr: string) =>
  attr.replace(/^data-/, '').replace(/-([a-z])/g, (_, c: string) => c.toUpperCase());

/** The path IRIS serves the built app at (`vite build --mode iris`). */
export const IRIS_BASE = `/${APP_SLUG}/`;
