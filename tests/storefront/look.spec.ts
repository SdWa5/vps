import { expect, test, type Page } from '@playwright/test';

// The hand-drawn look fails silently: a drawing that does not load leaves an element without its frame or its mask,
// and a font that does not load falls back to the next one. So every drawing the theme names has to arrive.

const DRAWING = /url\("?([^")]+\/art\/[a-z-]+\.svg)"?\)/g;

// Every address of a drawing in the computed styles of the page, pseudo-elements included.
async function drawings(page: Page): Promise<string[]> {
  const styles = await page.evaluate(() => [...document.querySelectorAll('*')].flatMap((element) =>
    [undefined, '::before', '::after'].map((pseudo) => {
      const style = getComputedStyle(element, pseudo);
      return `${style.borderImageSource} ${style.maskImage}`;
    })));
  return [...new Set(styles.flatMap((style) => [...style.matchAll(DRAWING)].map((match) => match[1])))].sort();
}

const names = (urls: string[]) => urls.map((url) => url.replace(/.*\/|\.svg$/g, ''));

for (const colorScheme of ['dark', 'light'] as const) {
  test.describe(`in the ${colorScheme} mode`, () => {
    test.use({ colorScheme });

    test('the homepage gets every drawing', async ({ page, request }) => {
      await page.goto('/');
      const urls = await drawings(page);
      expect(names(urls)).toEqual(expect.arrayContaining([
        'brush', `frame-a-${colorScheme}`, `frame-b-${colorScheme}`, 'rule',
        'torn', 'torn-paper', 'torn-top', 'torn-top-paper',
      ]));
      const answers = await Promise.all(urls.map(async (url) => {
        const response = await request.get(url);
        return [url, response.status(), response.headers()['content-type']];
      }));
      expect(answers).toEqual(urls.map((url) => [url, 200, expect.stringContaining('image/svg+xml')]));
    });

    // The style sheet of the docs comes after the theme's and would win with a rule of the same weight.
    test('the cards of the docs have the frames', async ({ page }) => {
      await page.goto('/docs/');
      const card = page.locator('.sdwa5-docs .cards > li').first();
      await expect(card).toHaveCSS('border-image-source', new RegExp(`frame-a-${colorScheme}\\.svg`));
      await expect(card).toHaveCSS('border-top-width', '4px');
      await expect(page.locator('.sdwa5-docs h1')).toHaveCSS('font-family', /^"?SdWa5 Headline/);
    });
  });
}

// The docs and the rig bring style sheets of their own, which set a colour for their titles. The core colours the
// name of a product and the card for a new password by their class.
for (const path of [
  '/', '/Clothing-Merch/', '/Black-Hoodie-with-1-Colour-Print-white/SDWA5-PU-003', '/account/recover', '/docs/',
  '/docs/dsp/event-runbook.html', '/there-is-no-such-page',
]) {
  test(`the title of ${path} is green in the headline font`, async ({ page }) => {
    await page.goto(path);
    const green = await page.evaluate(() => {
      const probe = document.body.appendChild(document.createElement('i'));
      probe.style.color = 'var(--sdwa5-green-text-immutable)';
      return getComputedStyle(probe).color;
    });
    const title = page.locator('h1').first();
    await expect(title).toHaveCSS('color', green);
    await expect(title).toHaveCSS('font-family', /^"?SdWa5 Headline/);
  });
}

// The core centres a title with a class, the text editor of the shop with an attribute.
for (const path of ['/', '/Gallery/', '/there-is-no-such-page']) {
  test(`the brush stroke of ${path} stands below the middle of the title`, async ({ page }) => {
    await page.goto(path);
    const title = page.locator('h1').first();
    await expect(title).toHaveCSS('text-align', 'center');
    const [left, free] = await title.evaluate((element) => {
      const stroke = getComputedStyle(element, '::after');
      return [parseFloat(stroke.marginLeft), element.clientWidth - parseFloat(stroke.width)];
    });
    expect(free, 'room beside the stroke').toBeGreaterThan(100);
    expect(Math.abs(left - free / 2)).toBeLessThan(2);
  });
}

test('the headline font arrives', async ({ page }) => {
  await page.goto('/');
  const states = await page.evaluate(async () => {
    await document.fonts.ready;
    return [...document.fonts].filter((font) => font.family.includes('SdWa5 Headline')).map((font) => font.status);
  });
  expect(states).toEqual(['loaded']);
});

test('the error page shows the figure', async ({ page }) => {
  const response = await page.goto('/there-is-no-such-page');
  expect(response?.status()).toBe(404);
  const figure = page.locator('img[src*="/illustration/404_error"]');
  await expect(figure).toBeVisible();
  // The core's own picture under this name has other proportions.
  expect(await figure.evaluate((img: HTMLImageElement) => [img.naturalWidth, img.naturalHeight])).toEqual([860, 800]);
});
