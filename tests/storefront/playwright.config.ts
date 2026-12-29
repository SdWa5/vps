import { defineConfig, type Project } from '@playwright/test';

// Three widths, because the theme changes at 992 px (settings column versus
// offcanvas) and at 768 px (the offcanvas language text appears). Each in both
// colour schemes, because the DNE toggle shows a different icon in each.
const viewports = {
  desktop: { viewport: { width: 1280, height: 800 } },
  tablet: { viewport: { width: 800, height: 1024 }, isMobile: true, hasTouch: true },
  phone: { viewport: { width: 390, height: 844 }, isMobile: true, hasTouch: true },
};

const projects: Project[] = Object.entries(viewports).flatMap(([name, use]) =>
  (['light', 'dark'] as const).map((colorScheme) => ({
    name: `${name}-${colorScheme}`,
    testMatch: 'layout.spec.ts',
    use: { browserName: 'chromium' as const, ...use, colorScheme },
  })),
);

// The Content-Security-Policy check runs once. Every viewport and colour
// scheme loads its sources from the same origin.
projects.push({
  name: 'csp',
  testMatch: 'csp.spec.ts',
  use: { browserName: 'chromium' as const, ...viewports.desktop },
});

projects.push({
  name: 'docs',
  testMatch: 'docs.spec.ts',
  use: { browserName: 'chromium' as const, ...viewports.desktop },
});

projects.push({
  name: 'https',
  testMatch: 'https.spec.ts',
});

// The colours of the theme are checked once. One test reads only the theme CSS
// bundle, the others open a page in one of the two modes.
projects.push({
  name: 'theme-colours',
  testMatch: 'theme-colours.spec.ts',
  use: { browserName: 'chromium' as const, ...viewports.desktop },
});

// Drawings, headline font and titles.
projects.push({
  name: 'look',
  testMatch: 'look.spec.ts',
  use: { browserName: 'chromium' as const, ...viewports.desktop },
});

// Share links of a computer and of a phone. The tests set the phone themselves.
projects.push({
  name: 'share',
  testMatch: 'share.spec.ts',
  use: { browserName: 'chromium' as const, ...viewports.desktop },
});

// The kick drum of the homepage.
projects.push({
  name: 'kick',
  testMatch: 'kick.spec.ts',
  use: { browserName: 'chromium' as const, ...viewports.desktop },
});

// The guest order runs once, and only on the local mirror.
projects.push({
  name: 'checkout',
  testMatch: 'checkout.spec.ts',
  use: { browserName: 'chromium' as const, ...viewports.desktop },
});

export default defineConfig({
  testDir: '.',
  forbidOnly: true,
  retries: 0,
  reporter: 'list',
  use: {
    baseURL: process.env.SDWA5_STOREFRONT_URL || 'https://sdwa5.org',
    trace: 'retain-on-failure',
    screenshot: 'only-on-failure',
  },
  expect: {
    // Baselines and runs come from the same pinned image. Ten pixels of slack
    // cover antialiasing, while a 1 px shift of the offcanvas flag measured
    // 88 differing pixels on 2026-10-16.
    toHaveScreenshot: { maxDiffPixels: 10, animations: 'disabled' },
  },
  projects,
});
