import type { MantineColorsTuple } from '@mantine/core';
import source from './brand.json';

/**
 * The brand layer, read from brand.json: the one file a brand swap edits. `npm run brand` then rewrites the copies
 * that cannot read JSON (brand.css, the favicons, the boot screen's CSS and the inline mark for an IRIS-served page).
 */
export interface BrandMarkSource {
  viewBox: number;
  tile: { from: string; to: string; edge: string; radius: number };
  blades: { from: string; to: string; stroke: string };
  paths: string[];
}

export interface BrandSource {
  name: string;
  tagline: string;
  /** Ten shades, light to dark. Shades 7 to 9 must carry white text at 4.5:1 (theme.test.ts checks). */
  primary: string[];
  /** The dark scheme's surfaces, light to dark: body dark-7, page dark-8. */
  surfaceDark: string[];
  /** The page behind the cards in the light scheme. */
  pageLight: string;
  mark: BrandMarkSource;
}

export const BRAND: BrandSource = source;

export const BRAND_NAME = BRAND.name;
export const BRAND_TAGLINE = BRAND.tagline;
export const brandPrimary = BRAND.primary as unknown as MantineColorsTuple;
export const brandSurfaceDark = BRAND.surfaceDark as unknown as MantineColorsTuple;
