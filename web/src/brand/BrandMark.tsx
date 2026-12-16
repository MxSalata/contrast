import { useId } from 'react';
import { BRAND } from './brand';

/**
 * The brand mark as an inline SVG, drawn from brand.json: the same source as the favicons and the inline copy for an
 * IRIS-served page (scripts/brand.mjs writes those), so the four copies cannot drift. Gradient ids are unique per
 * instance, so two marks on one page do not share (or lose) a gradient.
 */
export function BrandMark({ size = 28, title }: { size?: number; title?: string }) {
  const { mark } = BRAND;
  // Ids that url(#...) takes as they are (useId's may hold characters it does not).
  const id = useId().replace(/[^\w-]/g, '');
  const tile = `kit-mark-tile-${id}`;
  const blades = `kit-mark-blades-${id}`;
  const v = mark.viewBox;
  return (
    <svg
      width={size}
      height={size}
      viewBox={`0 0 ${v} ${v}`}
      focusable="false"
      {...(title ? { role: 'img', 'aria-label': title } : { 'aria-hidden': true })}
    >
      <defs>
        <linearGradient id={tile} gradientUnits="userSpaceOnUse" x1="0" y1="0" x2={v} y2={v}>
          <stop offset="0" stopColor={mark.tile.from} />
          <stop offset="1" stopColor={mark.tile.to} />
        </linearGradient>
        <linearGradient id={blades} gradientUnits="userSpaceOnUse" x1="10" y1="10" x2={v - 10} y2={v - 10}>
          <stop offset="0" stopColor={mark.blades.from} />
          <stop offset="1" stopColor={mark.blades.to} />
        </linearGradient>
      </defs>
      <rect
        x="1.25"
        y="1.25"
        width={v - 2.5}
        height={v - 2.5}
        rx={mark.tile.radius}
        fill={`url(#${tile})`}
        stroke={mark.tile.edge}
        strokeWidth="2.5"
      />
      <g fill={`url(#${blades})`} stroke={mark.blades.stroke} strokeWidth="1.8" strokeLinejoin="round">
        {mark.paths.map((d) => (
          <path key={d} d={d} />
        ))}
      </g>
    </svg>
  );
}
