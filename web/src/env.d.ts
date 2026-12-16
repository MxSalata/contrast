/// <reference types="vite/client" />

/** The package's version (package.json), set by vite.config.ts at build time. */
declare const __APP_VERSION__: string;

/** Whether web/public/dashboard.png is in this build (vite.config.ts), so the demo can show the dashboard's picture. */
declare const __CONTRAST_DASHBOARD_PICTURE__: boolean;
