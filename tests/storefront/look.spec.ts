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

// The address of the emblem in a pseudo-element.
const emblem = (page: Page, selector: string) => page.locator(selector).evaluate((element) =>
  getComputedStyle(element, '::before').backgroundImage.replace(/^url\("?|"?\)$/g, ''));

for (const selector of ['.cms-section.sdwa5-hero-text', '.footer-columns']) {
  test(`the round emblem arrives in ${selector}`, async ({ page, request }) => {
    await page.goto('/');
    const url = await emblem(page, selector);
    expect(url).toContain('/logo/sdwa5-emblem.webp');
    const response = await request.get(url);
    expect([response.status(), response.headers()['content-type']]).toEqual([200, 'image/webp']);
  });
}

// The emblem has no box of its own to ask for, so the free space beside or above the menus tells where it is.
test('the emblem stands between Contact and the next menu', async ({ page }) => {
  await page.goto('/');
  const menus = await page.locator('.footer-column').evaluateAll((columns) => columns.map((column) => {
    const { left, top, width } = column.getBoundingClientRect();
    return { left, top, width };
  }));
  expect(menus.length).toBe(3);
  const { left, top, width } = menus[0];
  for (const [index, columnsBefore] of [0, 2, 3].entries()) {
    expect(Math.abs(menus[index].top - top)).toBeLessThan(1);
    expect(Math.abs(menus[index].left - left - columnsBefore * width)).toBeLessThan(1);
  }
});

// A narrow Contact column left the arrow of the German link alone on a line.
test('the lines of Contact do not break on a tablet', async ({ page }) => {
  await page.setViewportSize({ width: 768, height: 1024 });
  for (const path of ['/', '/de/']) {
    await page.goto(path);
    const rows = await page.locator('.footer-contact-hotline').evaluate((hotline) => {
      const walker = document.createTreeWalker(hotline, NodeFilter.SHOW_TEXT);
      const counts: number[] = [];
      while (walker.nextNode()) {
        if (!walker.currentNode.textContent!.trim()) continue;
        const range = document.createRange();
        range.selectNodeContents(walker.currentNode);
        counts.push(new Set([...range.getClientRects()].map((box) => Math.round(box.top))).size);
      }
      return counts;
    });
    expect(rows, path).toEqual([1, 1, 1]);
  }
});

test('the emblem stands above the folded menus on a phone', async ({ page }) => {
  await page.setViewportSize({ width: 390, height: 844 });
  await page.goto('/');
  const free = await page.locator('.footer-columns').evaluate((columns) =>
    columns.querySelector('.footer-column')!.getBoundingClientRect().top - columns.getBoundingClientRect().top);
  expect(free).toBeGreaterThan(128);
});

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
