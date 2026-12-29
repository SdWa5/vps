import { expect, test, type Page } from '@playwright/test';

// The core fills the main block of each of these pages in another way. The row hung on that block until SdWa5Theme
// 1.8.0 and was missing on all but a few pages.
const PAGES = [
  '/', '/About-SdWa5', '/Clothing-Merch/', '/Black-Hoodie-with-1-Colour-Print-white/SDWA5-PU-003',
  '/docs/', '/docs/dsp/stack.html',
];
const BAR = '.sdwa5-share--bar';
const ROW = '.sdwa5-share--row';

// The entries a visitor sees, in their order.
const entries = (page: Page, part: string) => page.locator(`${part} .sdwa5-share__link:visible`);

declare global {
  interface Window {
    shared: ShareData[];
  }
}

test.describe('on a computer', () => {
  test.use({ permissions: ['clipboard-read', 'clipboard-write'] });

  for (const path of PAGES) {
    test(`${path} has the bar and no row`, async ({ page }) => {
      await page.goto(path);
      await expect(entries(page, BAR)).toHaveText(['Jami', 'WhatsApp', 'Email', 'More']);
      await expect(page.locator(ROW)).toBeHidden();
    });
  }

  test('Jami copies the address and says where to paste it', async ({ page }) => {
    await page.goto('/About-SdWa5');
    const note = page.locator(`${BAR} .sdwa5-share__note`);
    await expect(note).toBeHidden();

    await page.locator(`${BAR} .sdwa5-share__jami`).click();
    await expect(note).toBeVisible();
    await expect(note.getByRole('link')).toHaveAttribute('href', 'https://jami.net/download/');
    expect(await page.evaluate(() => navigator.clipboard.readText())).toBe(page.url());

    // It stays beside the bar until the visitor closes it.
    const [left, right] = await Promise.all([note, page.locator(BAR)].map((part) => part.boundingBox()));
    expect(left!.x + left!.width).toBeLessThan(right!.x);
    await page.keyboard.press('Escape');
    await expect(note).toBeHidden();
  });

  test('"More" holds Telegram and the copied address', async ({ page }) => {
    await page.goto('/de/');
    const list = page.locator(`${BAR} .sdwa5-share__list`);
    await expect(list).toBeHidden();

    await page.locator(`${BAR} .sdwa5-share__more`).click();
    await expect(entries(page, `${BAR} .sdwa5-share__list`)).toHaveText(['Telegram', 'Link kopieren']);
    await expect(list.getByRole('link')).toHaveAttribute('href', new RegExp(`url=${encodeURIComponent(page.url())}&`));
    await list.getByRole('button', { name: 'Link kopieren' }).click();
    await expect(list.getByRole('button', { name: 'Link kopiert' })).toBeVisible();
    expect(await page.evaluate(() => navigator.clipboard.readText())).toBe(page.url());
  });
});

test.describe('on a phone', () => {
  test.use({ viewport: { width: 390, height: 844 }, isMobile: true, hasTouch: true });

  test.beforeEach(async ({ page }) => {
    await page.addInitScript(() => {
      window.shared = [];
      navigator.share = async (data) => { window.shared.push(data!); };
    });
  });

  for (const path of PAGES) {
    test(`${path} has the row and no bar`, async ({ page }) => {
      await page.goto(path);
      await expect(entries(page, ROW)).toHaveText(['Jami', 'WhatsApp', 'Email', 'More']);
      await expect(page.locator(BAR)).toBeHidden();
    });
  }

  test('Jami and Instagram open the share sheet', async ({ page }) => {
    await page.goto('/About-SdWa5');
    await page.locator(`${ROW} .sdwa5-share__jami`).tap();
    await page.locator(`${ROW} .sdwa5-share__more`).tap();
    await expect(entries(page, `${ROW} .sdwa5-share__list`))
      .toHaveText(['Telegram', 'Copy link', 'Instagram and other apps']);
    await page.locator(`${ROW} .sdwa5-share__apps`).tap();

    const sheet = { title: await page.title(), url: page.url() };
    expect(await page.evaluate(() => window.shared)).toEqual([sheet, sheet]);
  });

  test('what a finger has to hit is large enough', async ({ page }) => {
    await page.goto('/');
    await page.locator(`${ROW} .sdwa5-share__more`).tap();
    const heights = (part: string) => entries(page, part)
      .evaluateAll((links) => links.map((link) => link.getBoundingClientRect().height));
    expect(Math.min(...await heights(`${ROW} .sdwa5-share__list`))).toBeGreaterThanOrEqual(44);
    expect(Math.min(...await heights(`${ROW} >`))).toBeGreaterThanOrEqual(24);
  });
});

// Whoever runs no scripts still gets the links that are plain addresses.
test.describe('without scripts', () => {
  test.use({ javaScriptEnabled: false });

  test('only the links that work stand there', async ({ page }) => {
    await page.goto('/');
    await expect(entries(page, BAR)).toHaveText(['WhatsApp', 'Email', 'More']);
    await page.locator(`${BAR} .sdwa5-share__more`).click();
    await expect(entries(page, `${BAR} .sdwa5-share__list`)).toHaveText(['Telegram']);
  });
});

for (const path of ['/checkout/cart', '/account/login']) {
  test(`${path} has no share links`, async ({ page }) => {
    await page.goto(path);
    await expect(page.locator('.sdwa5-share')).toHaveCount(0);
  });
}
