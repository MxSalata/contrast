import { useEffect, useState } from 'react';
import { ATTR, datasetKey } from '@/kit/config';
import { useAppearance } from './appearance';
import type { Contrast } from './theme';

const QUERY = '(prefers-contrast: more)';

function systemPrefersMore(): boolean {
  try {
    return typeof window !== 'undefined' && !!window.matchMedia && window.matchMedia(QUERY).matches;
  } catch {
    return false;
  }
}

/** The contrast actually in effect: the explicit setting, or the OS preference when set to auto. */
export function useResolvedContrast(): Contrast {
  const setting = useAppearance((s) => s.contrast);
  const [system, setSystem] = useState(systemPrefersMore);
  useEffect(() => {
    if (!window.matchMedia) return;
    const mq = window.matchMedia(QUERY);
    const onChange = (e: MediaQueryListEvent) => setSystem(e.matches);
    mq.addEventListener?.('change', onChange);
    return () => mq.removeEventListener?.('change', onChange);
  }, []);
  return setting === 'auto' ? (system ? 'high' : 'normal') : setting;
}

/**
 * Writes the resolved contrast to `<html data-kit-contrast>` and the palette setting to `<html data-kit-palette>`,
 * the siblings of Mantine's `data-mantine-color-scheme`, which the system styles key their high-contrast layer and
 * the Pastel tokens on. The early script (early.ts) writes the same attributes before the first paint. Mount it above
 * the router so every page, the error screens included, is covered.
 */
export function useApplyAppearance(): Contrast {
  const contrast = useResolvedContrast();
  const palette = useAppearance((s) => s.palette);
  useEffect(() => {
    document.documentElement.dataset[datasetKey(ATTR.contrast)] = contrast;
  }, [contrast]);
  useEffect(() => {
    document.documentElement.dataset[datasetKey(ATTR.palette)] = palette;
  }, [palette]);
  return contrast;
}
