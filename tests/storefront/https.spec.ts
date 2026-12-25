import { test, expect } from '@playwright/test';

// Shopware stands behind a proxy that ends TLS and has to name itself with https all the same. The mirror speaks plain
// HTTP, so the test sends the header that Caddy sends on the server. Caddy there overwrites it.
test.use({ extraHTTPHeaders: { 'X-Forwarded-Proto': 'https' } });

test('the administration calls its API with https', async ({ request }) => {
  expect(await (await request.get('/admin')).text()).toMatch(/schemeAndHttpHost: 'https:/);
});

test('robots.txt names the sitemap of the docs with https', async ({ request, baseURL }) => {
  test.skip(new URL(baseURL!).hostname === 'localhost', 'a staging copy names no sitemap');
  expect(await (await request.get('/robots.txt')).text()).toMatch(/^Sitemap: https:\S+\/docs\/sitemap\.xml$/m);
});
