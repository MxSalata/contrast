import { create } from 'zustand';
import { persist } from 'zustand/middleware';
import { APPEARANCE_KEY } from '@/kit/config';

/**
 * Device preferences that must outlive a closed tab: kept in localStorage under APPEARANCE_KEY (from APP_SLUG) and
 * never touched by sign-out. The colour scheme itself stays with Mantine (light, dark, auto); contrast and palette are
 * independent axes on top of it. The early script (early.ts) reads the same key and the same fields before the first
 * paint: change a field's name or values here and change them there too (appearance.test.ts runs both).
 */
export type ContrastSetting = 'auto' | 'normal' | 'high';
/**
 * Which light theme: the default, or Pastel. Stored as chosen and written to `<html data-kit-palette>`; the system
 * styles apply it only while the scheme resolves to light at normal contrast, so it does nothing in dark or high
 * contrast.
 */
export type PaletteSetting = 'default' | 'pastel';
/** How much the pages say: the plain words only, or the technical detail too. */
export type DetailLevel = 'plain' | 'technical';

interface AppearanceState {
  /** `auto` follows the OS `prefers-contrast: more` setting. */
  contrast: ContrastSetting;
  palette: PaletteSetting;
  detail: DetailLevel;
  setContrast(contrast: ContrastSetting): void;
  setPalette(palette: PaletteSetting): void;
  setDetail(detail: DetailLevel): void;
}

export const useAppearance = create<AppearanceState>()(
  persist(
    (set) => ({
      contrast: 'auto',
      palette: 'default',
      detail: 'plain',
      setContrast: (contrast) => set({ contrast }),
      setPalette: (palette) => set({ palette }),
      setDetail: (detail) => set({ detail }),
    }),
    { name: APPEARANCE_KEY },
  ),
);

/**
 * `?detail=technical` (before the `#`) sets the Detail level at start, so a link can open in Technical; it is kept as
 * the device's choice from then on.
 */
export function detailFromAddress(search: string): DetailLevel | null {
  const v = new URLSearchParams(search).get('detail');
  return v === 'plain' || v === 'technical' ? v : null;
}
if (typeof window !== 'undefined') {
  const d = detailFromAddress(window.location.search);
  if (d) useAppearance.setState({ detail: d });
}

/** The Detail level the pages read, through this hook and never the store directly, so a page test can set it. */
export const useDetail = (): DetailLevel => useAppearance((s) => s.detail);

/** Whether the pages show their technical detail. */
export const useTechnical = (): boolean => useAppearance((s) => s.detail === 'technical');
