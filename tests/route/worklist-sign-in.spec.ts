import { test, expect, type Page } from '@playwright/test';

// The worklist's own sign-in, on a local install, in a real browser against a running instance. GET /workspace gives
// the user contrast_worklist with its password, and its Cache-Control keeps it from any shared cache and asks for it
// again each time (private, no-cache). On the workflow view, under the link to the product's worklist, "Show the
// sign-in" is pressed by the keyboard and unfolds the password; the link opens the product's sign-in page, the user signs in with that password, and the worklist lists the decision task the
// tasks route gives. As the same user the production's page, the message viewer and the visual trace refuse, with no
// sign-in form, and the SQL page asks for a sign-in again; so the unfolded line says to press Logout at the top of the
// worklist first, and after that press the message viewer and the visual trace ask for a sign-in. The user is signed
// out at the end either way: each sign-in holds one of the instance's licence units for a while.
// The password is read from the page and typed into the product's form; no trace or picture of this test is kept.

test.use({ trace: 'off', screenshot: 'off', video: 'off' });

/** The product's visual trace of one session: for this user every session answers the same. */
const TRACE = 'EnsPortal.VisualTrace.zen?SESSIONID=1&$NAMESPACE=SC';

interface Task {
  kind: string;
  role: string;
}

/** The product's page at `path`, as the signed-in user: the answer's status and the page's text. */
async function asTheUser(portal: Page, path: string) {
  const answer = await portal.goto(path);
  return { status: answer?.status() ?? 0, text: await portal.locator('body').innerText() };
}

test('signs in to the worklist as its own user, which lists the tasks and nothing more', async ({ page, context }) => {
  test.setTimeout(420_000);
  const workspace = await page.request.get('api/v1/workspace');
  expect(workspace.status(), 'GET /workspace answers 200').toBe(200);
  const cache = workspace.headers()['cache-control'] ?? '';
  expect(cache, 'GET /workspace is kept from shared caches').toContain('private');
  expect(cache, 'GET /workspace is asked for again each time').toContain('no-cache');
  const info = await workspace.json();
  test.skip(info.mode !== 'local', "The worklist's own sign-in is a local install's; the demo links no worklist.");
  expect(info.links?.worklist, 'the worklist is linked').toBeTruthy();
  expect(info.worklistSignIn?.userName, "the worklist's own user").toBe('contrast_worklist');

  // The decision task, once the product has analysed the shortage: within a minute or so of a start.
  let decision = undefined as Task | undefined;
  await expect
    .poll(
      async () => {
        // A start still settling may drop a connection: that read counts as not yet.
        const tasks = await page.request.get('api/v1/tasks').catch(() => null);
        if (tasks?.status() !== 200) return false;
        decision = ((await tasks.json()).items as Task[]).find((task) => task.kind === 'shortage_decision');
        return !!decision;
      },
      { message: 'a decision task open on this start', timeout: 180_000, intervals: [5_000] },
    )
    .toBe(true);

  await page.goto('./#/tasks');
  const foot = page.getByTestId('tasks-admin-list');
  await expect(foot).toBeVisible({ timeout: 120_000 });
  const link = foot.getByTestId('tasks-admin-link');
  await expect(link).toHaveAccessibleDescription(
    "Opens the product's sign-in page: sign in as contrast_worklist, a user limited to the worklist, which lists the open tasks.",
  );
  const toggle = foot.getByRole('button', { name: 'Show the sign-in' });
  await expect(toggle).toHaveAttribute('aria-expanded', 'false');
  await expect(foot.getByTestId('tasks-admin-sign-in-open-password')).toHaveCount(0);
  await toggle.focus();
  await page.keyboard.press('Enter');
  await expect(foot.getByRole('button', { name: 'Hide the sign-in' })).toHaveAttribute('aria-expanded', 'true');
  // The toggle's focus ring, drawn now that the keyboard pressed it, stays clear of the sentences above and below it.
  const room = await foot.getByTestId('tasks-admin-sign-in-toggle').evaluate((element) => {
    const style = getComputedStyle(element);
    const box = element.getBoundingClientRect();
    return {
      ring: parseFloat(style.outlineWidth) + parseFloat(style.outlineOffset),
      above: box.top - (element.previousElementSibling?.getBoundingClientRect().bottom ?? 0),
      below: (element.nextElementSibling?.getBoundingClientRect().top ?? 0) - box.bottom,
    };
  });
  expect(room.ring, 'a focus ring is drawn').toBeGreaterThan(0);
  expect(room.above, 'room for the ring above the toggle').toBeGreaterThanOrEqual(room.ring);
  expect(room.below, 'room for the ring below the toggle').toBeGreaterThanOrEqual(room.ring);
  await expect(foot.getByTestId('tasks-admin-sign-in-open')).toContainText(
    'The worklist asks you to sign in: user contrast_worklist, with this password.',
  );
  await expect(foot.getByTestId('tasks-admin-sign-in-other-pages')).toHaveText(
    "The product's other pages refuse this user or ask for another sign-in: press Logout at the top of the worklist, then sign in as SuperUser.",
  );
  await foot.getByRole('button', { name: 'Show the password' }).focus();
  await page.keyboard.press('Enter');
  await expect(foot.getByRole('button', { name: 'Hide the password' })).toHaveAttribute('aria-pressed', 'true');
  const password = ((await foot.getByTestId('tasks-admin-sign-in-open-password').textContent()) ?? '').trim();
  expect(password.length, 'a password is shown').toBeGreaterThan(8);

  const [portal] = await Promise.all([context.waitForEvent('page'), link.click()]);
  try {
    await portal.waitForLoadState();
    const user = portal.locator('input[name="IRISUsername"]');
    await expect(user, "the product's own sign-in page").toBeVisible({ timeout: 60_000 });
    await user.fill('contrast_worklist');
    await portal.locator('input[name="IRISPassword"]').fill(password);
    await portal.locator('input[name="IRISPassword"]').press('Enter');
    await expect(portal, 'the worklist opens once signed in').toHaveURL(/EnsPortal\.WFWorklist\.zen/, { timeout: 60_000 });
    await expect(portal.locator('input[name="IRISUsername"]'), 'signed in').toHaveCount(0, { timeout: 60_000 });
    await expect(portal.locator('body'), "the decision task's role in the list").toContainText(decision!.role, {
      timeout: 60_000,
    });

    for (const name of ['EnsPortal.ProductionConfig.zen', 'EnsPortal.MessageViewer.zen']) {
      const refused = await asTheUser(portal, `/csp/sc/${name}?$NAMESPACE=SC`);
      expect(refused.status, `${name} refuses the worklist's user`).toBe(403);
      expect(refused.text, `${name} says why`).toContain('Insufficient privileges');
    }
    const trace = await asTheUser(portal, `/csp/sc/${TRACE}`);
    expect(trace.status, 'the visual trace refuses the worklist\'s user').toBe(403);
    await expect(portal.locator('input[name="IRISUsername"]'), 'with no sign-in form').toHaveCount(0);
    await asTheUser(portal, '/csp/sys/exp/%25CSP.UI.Portal.SQL.Home.zen?$NAMESPACE=SC');
    await expect(portal.locator('input[name="IRISUsername"]'), 'the SQL page asks for a sign-in again').toBeVisible({
      timeout: 30_000,
    });

    // As the unfolded line says: Logout at the top of the worklist, and the product's other pages ask for a sign-in.
    await portal.goto('/csp/sc/EnsPortal.WFWorklist.zen?$NAMESPACE=SC');
    await expect(portal.locator('body'), 'still signed in to the worklist').toContainText('contrast_worklist', {
      timeout: 60_000,
    });
    await portal.getByText('Logout', { exact: true }).first().click();
    await expect(portal.locator('input[name="IRISUsername"]'), 'signed out').toBeVisible({ timeout: 60_000 });
    for (const name of ['EnsPortal.MessageViewer.zen?$NAMESPACE=SC', TRACE]) {
      await asTheUser(portal, `/csp/sc/${name}`);
      await expect(portal.locator('input[name="IRISUsername"]'), `${name} asks for a sign-in`).toBeVisible({
        timeout: 30_000,
      });
    }
  } finally {
    await portal.goto('/csp/sc/EnsPortal.WFWorklist.zen?IRISLogout=end').catch(() => undefined);
    await portal.close();
  }
});
