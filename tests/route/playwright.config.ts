import { defineConfig, devices } from '@playwright/test';

// The judge's address: http://localhost:${CONTRAST_WEB_PORT}/contrast/ (the port of .env, 8080 by default).
const port = process.env.CONTRAST_WEB_PORT || '8080';
const baseURL = process.env.CONTRAST_BASE_URL || `http://localhost:${port}/contrast/`;

export default defineConfig({
  testDir: '.',
  testMatch: '**/*.spec.ts',
  outputDir: process.env.CONTRAST_ROUTE_OUTPUT || 'test-results',
  forbidOnly: !!process.env.CI,
  retries: 0,
  workers: 1,
  reporter: process.env.CI ? [['list'], ['junit', { outputFile: `${process.env.CONTRAST_ROUTE_OUTPUT || 'test-results'}/junit.xml` }]] : 'list',
  use: {
    baseURL,
    screenshot: 'only-on-failure',
    trace: 'retain-on-failure',
  },
  // Every spec in Chromium, at a desktop's size and a phone's; the first screen in Firefox and WebKit (Safari's engine)
  // too, at the same desktop size, since a visitor may open the page in any of the three.
  projects: [
    { name: 'desktop', use: { ...devices['Desktop Chrome'], viewport: { width: 1280, height: 800 } } },
    { name: 'phone', use: { ...devices['Pixel 7'] } },
    // One workspace in two tabs, in WebKit too.
    { name: 'two-tabs-webkit', testMatch: 'two-tabs.spec.ts', use: { ...devices['Desktop Safari'], viewport: { width: 1280, height: 800 } } },
    // The keyboard's way through "Why not?" in the two other engines.
    { name: 'keys-firefox', testMatch: 'keys.spec.ts', use: { ...devices['Desktop Firefox'], viewport: { width: 1280, height: 800 } } },
    { name: 'keys-webkit', testMatch: 'keys.spec.ts', use: { ...devices['Desktop Safari'], viewport: { width: 1280, height: 800 } } },
    {
      name: 'first-screen-firefox',
      testMatch: 'first-screen.spec.ts',
      use: { ...devices['Desktop Firefox'], viewport: { width: 1280, height: 800 } },
    },
    {
      name: 'first-screen-webkit',
      testMatch: 'first-screen.spec.ts',
      use: { ...devices['Desktop Safari'], viewport: { width: 1280, height: 800 } },
    },
    // How many packs are enough, in the other two engines, at the first screen's size.
    {
      name: 'packs-firefox',
      testMatch: 'packs.spec.ts',
      use: { ...devices['Desktop Firefox'], viewport: { width: 1280, height: 800 } },
    },
    {
      name: 'packs-webkit',
      testMatch: 'packs.spec.ts',
      use: { ...devices['Desktop Safari'], viewport: { width: 1280, height: 800 } },
    },
    // The board's tabs and its three tables on a phone in WebKit too, Safari's engine on an iPhone.
    { name: 'phone-webkit', testMatch: 'phone-board.spec.ts', use: { ...devices['iPhone 14'] } },
    // The shortage view's whole choice on one screen, in the other two engines, at the first screen's size.
    {
      name: 'one-screen-firefox',
      testMatch: 'one-screen.spec.ts',
      use: { ...devices['Desktop Firefox'], viewport: { width: 1280, height: 800 } },
    },
    {
      name: 'one-screen-webkit',
      testMatch: 'one-screen.spec.ts',
      use: { ...devices['Desktop Safari'], viewport: { width: 1280, height: 800 } },
    },
    // The bar of the ticked orders in the other two engines, at the desktop size and at a phone's (Firefox has no
    // phone of its own: its window is a phone's size with a touch screen).
    {
      name: 'selection-bar-firefox',
      testMatch: 'selection-bar.spec.ts',
      use: { ...devices['Desktop Firefox'], viewport: { width: 1280, height: 800 } },
    },
    {
      name: 'selection-bar-webkit',
      testMatch: 'selection-bar.spec.ts',
      use: { ...devices['Desktop Safari'], viewport: { width: 1280, height: 800 } },
    },
    {
      name: 'selection-bar-phone-firefox',
      testMatch: 'selection-bar.spec.ts',
      use: { ...devices['Desktop Firefox'], viewport: { width: 390, height: 844 }, hasTouch: true },
    },
    { name: 'selection-bar-phone-webkit', testMatch: 'selection-bar.spec.ts', use: { ...devices['iPhone 14'] } },
    // accessibility.spec.ts: the colour scheme's switch, more contrast and a release by the keyboard, in the other two engines.
    {
      name: 'accessibility-firefox',
      testMatch: 'accessibility.spec.ts',
      use: { ...devices['Desktop Firefox'], viewport: { width: 1280, height: 800 } },
    },
    {
      name: 'accessibility-webkit',
      testMatch: 'accessibility.spec.ts',
      use: { ...devices['Desktop Safari'], viewport: { width: 1280, height: 800 } },
    },
    // The date cell counted from the snapshot's day (due-dates.spec.ts) in the other two engines, and on WebKit's phone.
    {
      name: 'due-dates-firefox',
      testMatch: 'due-dates.spec.ts',
      use: { ...devices['Desktop Firefox'], viewport: { width: 1280, height: 800 } },
    },
    {
      name: 'due-dates-webkit',
      testMatch: 'due-dates.spec.ts',
      use: { ...devices['Desktop Safari'], viewport: { width: 1280, height: 800 } },
    },
    { name: 'due-dates-phone-webkit', testMatch: 'due-dates.spec.ts', use: { ...devices['iPhone 14'] } },
    // The page's frame before the workspace answers (first-frame.spec.ts) in the other two engines; each test sets its sizes.
    { name: 'first-frame-firefox', testMatch: 'first-frame.spec.ts', use: { ...devices['Desktop Firefox'], viewport: { width: 1280, height: 800 } } },
    { name: 'first-frame-webkit', testMatch: 'first-frame.spec.ts', use: { ...devices['Desktop Safari'], viewport: { width: 1280, height: 800 } } },
    // The Due now tab at the route's end (route-end.spec.ts) in the other two engines; each test sets its size.
    { name: 'route-end-firefox', testMatch: 'route-end.spec.ts', use: { ...devices['Desktop Firefox'], viewport: { width: 1280, height: 800 } } },
    { name: 'route-end-webkit', testMatch: 'route-end.spec.ts', use: { ...devices['Desktop Safari'], viewport: { width: 1280, height: 800 } } },
    // packs-track.spec.ts: the track's marks where each engine's own slider puts their quantities.
    {
      name: 'packs-track-firefox',
      testMatch: 'packs-track.spec.ts',
      use: { ...devices['Desktop Firefox'], viewport: { width: 1280, height: 800 } },
    },
    {
      name: 'packs-track-webkit',
      testMatch: 'packs-track.spec.ts',
      use: { ...devices['Desktop Safari'], viewport: { width: 1280, height: 800 } },
    },
    // decision.spec.ts and hints.spec.ts in the other two engines: after a decision, the one line and the solid button; hints opaque.
    {
      name: 'after-decide-firefox',
      testMatch: ['decision.spec.ts', 'hints.spec.ts'],
      use: { ...devices['Desktop Firefox'], viewport: { width: 1280, height: 800 } },
    },
    {
      name: 'after-decide-webkit',
      testMatch: ['decision.spec.ts', 'hints.spec.ts'],
      use: { ...devices['Desktop Safari'], viewport: { width: 1280, height: 800 } },
    },
    // tour.spec.ts: the tour's card beside what it names, in the other two engines.
    {
      name: 'tour-firefox',
      testMatch: 'tour.spec.ts',
      grep: /@place/,
      use: { ...devices['Desktop Firefox'], viewport: { width: 1280, height: 800 } },
    },
    {
      name: 'tour-webkit',
      testMatch: 'tour.spec.ts',
      grep: /@place/,
      use: { ...devices['Desktop Safari'], viewport: { width: 1280, height: 800 } },
    },
    // The states' marks that explain themselves (marks.spec.ts) and a press outside what is open (outside-press.spec.ts) in the other two engines; each test sets its sizes.
    { name: 'marks-firefox', testMatch: 'marks.spec.ts', use: { ...devices['Desktop Firefox'], viewport: { width: 1280, height: 800 } } },
    { name: 'marks-webkit', testMatch: 'marks.spec.ts', use: { ...devices['Desktop Safari'], viewport: { width: 1280, height: 800 } } },
    { name: 'outside-press-firefox', testMatch: 'outside-press.spec.ts', use: { ...devices['Desktop Firefox'], viewport: { width: 1280, height: 800 } } },
    { name: 'outside-press-webkit', testMatch: 'outside-press.spec.ts', use: { ...devices['Desktop Safari'], viewport: { width: 1280, height: 800 } } },
    // compare.spec.ts: the deliveries compared in one table, its figures whole and lined up, in the other two engines.
    {
      name: 'compare-firefox',
      testMatch: 'compare.spec.ts',
      use: { ...devices['Desktop Firefox'], viewport: { width: 1280, height: 800 } },
    },
    {
      name: 'compare-webkit',
      testMatch: 'compare.spec.ts',
      use: { ...devices['Desktop Safari'], viewport: { width: 1280, height: 800 } },
    },
    // Scan to pick on the packing list (scan-pick.spec.ts) in the other two engines, at the desktop size.
    {
      name: 'scan-pick-firefox',
      testMatch: 'scan-pick.spec.ts',
      use: { ...devices['Desktop Firefox'], viewport: { width: 1280, height: 800 } },
    },
    {
      name: 'scan-pick-webkit',
      testMatch: 'scan-pick.spec.ts',
      use: { ...devices['Desktop Safari'], viewport: { width: 1280, height: 800 } },
    },
    // packs-pair.spec.ts: the last quantity before the first loss beside the first loss, in view after "Compare".
    {
      name: 'packs-pair-firefox',
      testMatch: 'packs-pair.spec.ts',
      use: { ...devices['Desktop Firefox'], viewport: { width: 1280, height: 800 } },
    },
    {
      name: 'packs-pair-webkit',
      testMatch: 'packs-pair.spec.ts',
      use: { ...devices['Desktop Safari'], viewport: { width: 1280, height: 800 } },
    },
    // The contest tasks' rows that state their answers (tasks-answers.spec.ts) in the other two engines.
    {
      name: 'tasks-answers-firefox',
      testMatch: 'tasks-answers.spec.ts',
      use: { ...devices['Desktop Firefox'], viewport: { width: 1280, height: 800 } },
    },
    {
      name: 'tasks-answers-webkit',
      testMatch: 'tasks-answers.spec.ts',
      use: { ...devices['Desktop Safari'], viewport: { width: 1280, height: 800 } },
    },
    // The demo's first screen of a new visitor (demo-first-screen.spec.ts) in the other two engines, at the desk's size.
    { name: 'demo-first-screen-firefox', testMatch: 'demo-first-screen.spec.ts', use: { ...devices['Desktop Firefox'], viewport: { width: 1280, height: 800 } } },
    { name: 'demo-first-screen-webkit', testMatch: 'demo-first-screen.spec.ts', use: { ...devices['Desktop Safari'], viewport: { width: 1280, height: 800 } } },
    // The first screen on a phone (phone-first-screen.spec.ts) in the other two engines: Firefox with a mouse, WebKit's phone.
    {
      name: 'phone-first-screen-firefox',
      testMatch: 'phone-first-screen.spec.ts',
      use: { ...devices['Desktop Firefox'], viewport: { width: 390, height: 844 } },
    },
    { name: 'phone-first-screen-webkit', testMatch: 'phone-first-screen.spec.ts', use: { ...devices['iPhone 14'] } },
    // phone-fit.spec.ts: every page and state on a phone, in the three engines; each test sets its widths.
    { name: 'phone-fit-chromium', testMatch: 'phone-fit.spec.ts', use: { ...devices['Pixel 7'] } },
    {
      name: 'phone-fit-firefox',
      testMatch: 'phone-fit.spec.ts',
      use: { ...devices['Desktop Firefox'], viewport: { width: 390, height: 844 }, hasTouch: true },
    },
    { name: 'phone-fit-webkit', testMatch: 'phone-fit.spec.ts', use: { ...devices['iPhone 14'] } },
    // tour.spec.ts: Next's presses and the reader's own in the other two engines, and the tour under reduced motion.
    {
      name: 'tour-press-firefox',
      testMatch: 'tour.spec.ts',
      grep: /@press/,
      use: { ...devices['Desktop Firefox'], viewport: { width: 1280, height: 800 } },
    },
    {
      name: 'tour-press-webkit',
      testMatch: 'tour.spec.ts',
      grep: /@press/,
      use: { ...devices['Desktop Safari'], viewport: { width: 1280, height: 800 } },
    },
    {
      name: 'tour-reduced-motion',
      testMatch: 'tour.spec.ts',
      grep: /@motion/,
      use: { ...devices['Desktop Chrome'], viewport: { width: 1280, height: 800 }, reducedMotion: 'reduce' },
    },
  ],
});
