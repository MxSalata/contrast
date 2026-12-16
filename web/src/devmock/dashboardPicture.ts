// A picture that stands in for the IRIS BI dashboard's on the development mock (`?picture=1`), so the dashboard's row
// and its picture view can be worked on and pictured before a build holds the real picture. It says what it is in its
// own title; the figures on it are drawn shapes, not data.
const SVG = `<svg xmlns="http://www.w3.org/2000/svg" width="1200" height="675" viewBox="0 0 1200 675">
<rect width="1200" height="675" fill="#f4f6f8"/>
<rect x="0" y="0" width="1200" height="56" fill="#1f2a37"/>
<text x="24" y="36" font-family="sans-serif" font-size="22" fill="#ffffff">Development stand-in for the picture of the IRIS BI dashboard</text>
<g font-family="sans-serif" font-size="16" fill="#1f2a37">
<rect x="24" y="80" width="560" height="270" rx="8" fill="#ffffff" stroke="#c9d1db"/>
<text x="44" y="112">On-time deliveries by supplier</text>
<rect x="44" y="140" width="420" height="22" fill="#3b82c4"/><rect x="44" y="176" width="380" height="22" fill="#3b82c4"/>
<rect x="44" y="212" width="350" height="22" fill="#3b82c4"/><rect x="44" y="248" width="300" height="22" fill="#3b82c4"/>
<rect x="44" y="284" width="260" height="22" fill="#3b82c4"/>
<rect x="616" y="80" width="560" height="270" rx="8" fill="#ffffff" stroke="#c9d1db"/>
<text x="636" y="112">Stock by time to expiry</text>
<rect x="660" y="230" width="60" height="100" fill="#d98a1e"/><rect x="740" y="170" width="60" height="160" fill="#d98a1e"/>
<rect x="820" y="200" width="60" height="130" fill="#d98a1e"/><rect x="900" y="140" width="60" height="190" fill="#d98a1e"/>
<rect x="980" y="250" width="60" height="80" fill="#d98a1e"/>
<rect x="24" y="374" width="560" height="270" rx="8" fill="#ffffff" stroke="#c9d1db"/>
<text x="44" y="406">Ingredients short</text>
<rect x="616" y="374" width="560" height="270" rx="8" fill="#ffffff" stroke="#c9d1db"/>
<text x="636" y="406">Damp spells</text>
</g></svg>`;

/** The stand-in picture as an address the page's policy allows for images. */
export const STAND_IN_PICTURE = `data:image/svg+xml;charset=utf-8,${encodeURIComponent(SVG)}`;
