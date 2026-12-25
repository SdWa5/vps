import { test, expect } from '@playwright/test';

// The docs come from SdWa5/docs and SdWa5/dsp, the frame around them from DocsController of SdWa5Theme.

for (const [path, entry, canonical] of [
  ['/docs/build-plans/', 'Docs', '/docs/build-plans/'],
  ['/de/docs/dsp/stack.html', 'Doku', '/docs/dsp/stack.html'],
]) {
  test(`${path} stands in the frame of the shop`, async ({ page }) => {
    expect((await page.goto(path))?.status()).toBe(200);
    await expect(page.locator('.main-navigation-link.active')).toContainText(entry);
    await expect(page.locator('#content-main h1')).toHaveCount(1);
    await expect(page.locator('footer')).toBeVisible();
    expect(new URL((await page.locator('link[rel="canonical"]').getAttribute('href'))!).pathname).toBe(canonical);
  });
}

test('an unknown docs page gets the error page of the shop', async ({ page }) => {
  expect((await page.goto('/docs/missing/'))?.status()).toBe(404);
  await expect(page.locator('.main-navigation-link').first()).toBeVisible();
});

// The entries of the menu are data of the shop, so nothing else notices when a docs page they name is gone.
for (const path of ['/', '/de/']) {
  test(`every link from ${path} into the docs opens`, async ({ page, request }) => {
    await page.goto(path);
    const links = await page.locator('a[href*="/docs/"]')
      .evaluateAll(found => [...new Set(found.map(link => (link as HTMLAnchorElement).href))]);
    for (const link of links) expect((await request.get(link)).status(), link).toBe(200);
  });
}

// One search over docs, landing pages and products, from every page.
for (const [path, word, target] of [
  ['/', 'flexy', '/docs/build-plans/flexy-folded-horn-hybrid/'],
  ['/docs/', 'membership', '/About-SdWa5/Membership/'],
  ['/Hardware/', 'hoodie', /\/Hoodie-/],
  ['/de/Hardware/', 'Statuten', '/de/docs/association/statutes/'],
] as const) {
  test(`the search on ${path} finds ${word}`, async ({ page }) => {
    await page.goto(path);
    await page.locator('.sdwa5-header__search .pf-trigger-btn').click();
    await page.keyboard.type(word);
    await expect(page.locator('dialog a[href]').first()).toHaveAttribute('href', target);
  });
}
