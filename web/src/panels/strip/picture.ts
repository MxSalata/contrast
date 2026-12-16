// Whether this build holds the picture of the BI dashboard (web/public/dashboard.png, copied into every build). The
// build writes the answer as a constant; a build that does not define it has no picture, so the demo draws neither
// the picture nor a link to it.
declare const __CONTRAST_DASHBOARD_PICTURE__: boolean | undefined;

// The development mock may stand a picture of its own in for it, so the picture's path can be worked on and shown
// before a build holds the real one; nothing else sets it.
let standIn: string | null = null;

/** For the development mock only: the address of a picture that stands in for the dashboard's. */
export function standInDashboardPicture(address: string | null): void {
  standIn = address;
}

export function hasDashboardPicture(): boolean {
  if (standIn !== null) return true;
  return typeof __CONTRAST_DASHBOARD_PICTURE__ !== 'undefined' && __CONTRAST_DASHBOARD_PICTURE__ === true;
}

/** The picture's address, beside the page wherever the page is served. */
export const dashboardPictureUrl = (): string => standIn ?? `${import.meta.env.BASE_URL}dashboard.png`;
