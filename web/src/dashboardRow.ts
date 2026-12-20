// Where the dashboard's row of the contest tasks opens, and its second line: shared by the contest tasks' block and
// the menu, so both open the same place and say the same thing.
import * as W from '@/api/words';
import { dashboardSignInAs } from '@/contestTasksWords';
import { DASHBOARD_PATH, type useDashboardTarget } from '@/panels/strip';

/** Where the dashboard's row opens, and its second line. */
export function dashboardRow(
  info: { mode: string; dashboardSignIn?: { userName: string } } | undefined,
  target: ReturnType<typeof useDashboardTarget>,
): { href: string | null; newTab: boolean; figure: string | null } {
  // The product's dashboards, and the user to sign in as where the workspace's answer gives it (its password stays
  // behind "Show the sign-in").
  if (target?.kind === 'bi')
    return {
      href: target.href,
      newTab: true,
      figure: info?.dashboardSignIn ? dashboardSignInAs(info.dashboardSignIn.userName) : W.DASHBOARD_BI,
    };
  if (target?.kind === 'picture') return { href: DASHBOARD_PATH, newTab: false, figure: W.DASHBOARD_PICTURE };
  if (!info) return { href: null, newTab: false, figure: null };
  // The hosted demo cannot open the product's own dashboard, and this build holds no picture of it.
  if (info.mode === 'demo') return { href: null, newTab: false, figure: W.DASHBOARD_ON_AN_INSTALL };
  // An installation whose dashboard's check has not passed yet.
  return { href: null, newTab: false, figure: W.DASHBOARD_BEING_BUILT };
}
