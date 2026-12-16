import { DARK_QUERY, SCHEME_ATTRIBUTE } from './early';

export type Scheme = 'light' | 'dark';

/**
 * The colour scheme stored under the key the description names, when it holds "light" or "dark". The page only reads
 * it: the application the page belongs to keeps it.
 */
export function storedScheme(key: string | undefined): Scheme | undefined {
  if (!key) return undefined;
  try {
    const value = window.localStorage.getItem(key);
    return value === 'light' || value === 'dark' ? value : undefined;
  } catch {
    return undefined;
  }
}

/** The system's colour scheme. */
export const systemScheme = (): Scheme => (window.matchMedia?.(DARK_QUERY).matches ? 'dark' : 'light');

/** Sets the colour scheme on the root: the choice stored under the description's key, else the system's. */
export function applyScheme(key: string | undefined): Scheme {
  const scheme = storedScheme(key) ?? systemScheme();
  document.documentElement.setAttribute(SCHEME_ATTRIBUTE, scheme);
  return scheme;
}
