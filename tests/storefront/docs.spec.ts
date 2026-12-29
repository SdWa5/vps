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

for (const [home, docs] of [['/', '/docs/'], ['/de/', '/de/docs/']] as const) {
  test(`the first tiles on ${home} lead to the docs, the 3D builder, Jami and the XDJ-RR modding`, async ({ page }) => {
    await page.goto(home);
    const first = await page.locator('.sdwa5-tiles .cms-block')
      .evaluateAll(tiles => tiles.slice(0, 4).map(tile => tile.querySelector('a')?.getAttribute('href')));
    expect(first).toEqual([docs, 'https://3d.sdwa5.org/', 'https://jami.net/download/', `${docs}software/xdj-rr/mods/`]);
  });
}

// The entries of the menu and the cabinets are data of the shop, so nothing else notices when a docs page they name is
// gone.
for (const path of ['/', '/de/', '/Hardware/', '/de/Hardware/']) {
  test(`every link from ${path} into the docs opens`, async ({ page, request }) => {
    await page.goto(path);
    const links = await page.locator('a[href*="/docs/"]')
      .evaluateAll(found => [...new Set(found.map(link => (link as HTMLAnchorElement).href))]);
    for (const link of links) expect((await request.get(link)).status(), link).toBe(200);
  });
}

// The pictures of the cabinets come with the docs, one for each mode.
for (const [path, colorScheme, picture] of [
  ['/Hardware/', 'light', 'preview-closed-light.webp'],
  ['/de/Hardware/', 'dark', 'preview-closed.webp'],
] as const) {
  test(`every cabinet on ${path} shows the picture of its docs page for ${colorScheme} mode`, async ({ page, request }) => {
    await page.emulateMedia({ colorScheme });
    await page.goto(path);
    const cabinets = await page.locator('.card img[src*="/build-plans/"]').evaluateAll(images => images
      .filter(image => image.checkVisibility())
      .map(image => ({ src: image.getAttribute('src')!, page: image.closest('.card')!.querySelector('a')!.pathname })));
    expect(cabinets).not.toEqual([]);
    for (const { src, page } of cabinets) {
      expect(src).toBe(page.replace(/^\/de/, '') + picture);
      expect((await request.get(src)).status(), src).toBe(200);
    }
  });
}

// The index comes from SdWa5/docs, so nothing else notices a section that the menu does not lead to.
test('the menu leads to every section of the docs, in the order of the index', async ({ page }) => {
  await page.goto('/docs/');
  const sections = (await page.locator('.sdwa5-docs section').evaluateAll(found => found.map(section => ({
    name: section.querySelector('h2')!.textContent,
    links: [...section.querySelectorAll('a')].map(link => link.pathname),
  })))).filter(({ links }) => links.some(link => link.startsWith('/docs/')));
  const entries = (await page.locator('.main-navigation-link.active + .dropdown-menu .navigation-flyout-link')
    .evaluateAll(found => found.map(link => (link as HTMLAnchorElement).pathname))).filter(entry => entry !== '/docs/');
  const reached = entries.map(entry => sections.find(({ links }) => links.includes(entry))?.name ?? entry);
  expect([...new Set(reached)]).toEqual(sections.map(({ name }) => name));
});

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
