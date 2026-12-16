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
  ],
});
