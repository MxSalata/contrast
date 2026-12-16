import { test, expect } from '@playwright/test';
import { mkdirSync } from 'node:fs';
import { join } from 'node:path';

// What the installation was built from, through the real gateway: both health answers carry the same build, its
// sentence says what its commit and tag say (the commit's first 12 digits, or that it was not recorded), and "How this
// was calculated" shows that sentence, word for word, in one line under the rules. It changes nothing on the fixture.

const pagePath = process.env.CONTRAST_PAGE_PATH || '/contrast/';

interface Build {
  commit: string | null;
  tag: string | null;
  summary: string;
}

/** The sentence the health answer and the page give for a commit and a tag. */
function sentence(commit: string | null, tag: string | null): string {
  const short = commit ? commit.slice(0, 12) : null;
  if (short && tag) return `Built from tag ${tag}, commit ${short}.`;
  if (short) return `Built from commit ${short}.`;
  if (tag) return `Built from tag ${tag}, commit not recorded.`;
  return 'The commit and tag it was built from were not recorded.';
}

test('how this was calculated', async ({ page }, testInfo) => {
  test.skip(testInfo.project.name === 'phone', 'The drawer is checked at desktop width.');
  test.setTimeout(60_000);
  const out = testInfo.project.outputDir;
  mkdirSync(out, { recursive: true });

  const live = await page.request.get('api/v1/health/live');
  expect(live.status(), 'GET /health/live').toBe(200);
  const build: Build = (await live.json()).build;
  expect(Object.keys(build), "the build's fields").toEqual(['commit', 'tag', 'summary']);
  if (build.commit !== null) expect(build.commit, 'a commit id in small letters').toMatch(/^[0-9a-f]{7,64}$/);
  expect(build.summary, 'the sentence says what the commit and the tag say').toBe(sentence(build.commit, build.tag));
  const ready = await page.request.get('api/v1/health/ready');
  expect((await ready.json()).build, 'the readiness answer carries the same build').toEqual(build);

  await page.goto(pagePath);
  await page.getByRole('banner').getByRole('button', { name: 'How this was calculated' }).first().click();
  const drawer = page.getByTestId('calculation-drawer');
  const line = drawer.getByTestId('drawer-built-from');
  await expect(line).toHaveText(build.summary, { timeout: 30_000 });
  await expect(drawer.getByTestId('drawer-rules')).toContainText(build.summary);
  await drawer.getByTestId('drawer-rules').screenshot({ path: join(out, 'built-from.png') });
});
