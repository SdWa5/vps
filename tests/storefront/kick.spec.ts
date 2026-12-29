import { expect, test, type Page } from '@playwright/test';
import { buyableProduct } from './sitemap';

// The green 5 of the logo and its box, see "The kicking 5" in docs/shopware/theme.md. Where the rhythm matters, the page
// runs on a clock that the test moves on, because a busy computer lets the real one stumble.
const PATTERN = 'X...X...X...X...X...X...X...X.X.X...X..XX...X...X...X.......XXXX';
const SIXTEENTH = 15000 / 175;
const LINK = '.header-logo-main-link';
const SPEAKER = '.sdwa5-kick-switch';
const BOX = '.sdwa5-kick-box';
const DOCS = '/docs/build-plans/flexy-folded-horn-hybrid/';

declare global {
  interface Window {
    kicks: number[];
    swells: number[];
    isFirst: boolean;
    PluginManager: any;
  }
}

// Notes when each kick of the 5 and of the headline is planned to begin.
async function open(page: Page, path = '/'): Promise<void> {
  await page.addInitScript(() => {
    window.kicks = [];
    window.swells = [];
    const { get, set } = Object.getOwnPropertyDescriptor(Animation.prototype, 'startTime')!;
    Object.defineProperty(Animation.prototype, 'startTime', {
      get,
      set(this: Animation, time: number) {
        const target = (this.effect as KeyframeEffect).target!;
        if (target.matches('.sdwa5-logo-five')) window.kicks.push(time);
        if (target.matches('h1')) window.swells.push(time);
        set!.call(this, time);
      },
    });
  });
  await page.goto(path);
}

const kicks = (page: Page) => page.evaluate(() => window.kicks);
const forget = (page: Page) => page.evaluate(() => { window.kicks = []; window.swells = []; });
const marks = (pattern: string) => [...pattern].flatMap((mark, step) => (mark === 'X' ? [step] : []));
const planned = (page: Page) => page.evaluate(() => document.querySelector('.sdwa5-logo-five')!.getAnimations()
  .filter((kick) => Number(kick.startTime) > performance.now()).length);
const inSteps = (times: number[]) => times.map((time) => (time - times[0]) / SIXTEENTH);

// Rounded, because the times add up in fractions of a millisecond.
function expectSteps(times: number[], pattern: string): void {
  expect(inSteps(times).map((step) => Math.round(step * 100) / 100)).toEqual(marks(pattern));
}

test.describe('on a clock of its own', () => {
  test.beforeEach(async ({ page }) => {
    await page.clock.install();
  });

  // A page that moves by itself has to come to rest within five seconds, WCAG 2.2.2.
  test('the homepage opens with three bars and the kick after them', async ({ page }) => {
    await open(page);
    await page.clock.runFor(10_000);
    const times = await kicks(page);
    expectSteps(times, `${PATTERN.slice(16)}X`);
    expect(times.at(-1)! - times[0] + 4.5 * SIXTEENTH).toBeLessThan(5000);
    expect(await page.evaluate(() => window.swells)).toEqual(times);
  });

  test('the 5 kicks as long as the mouse rests on the logo', async ({ page }) => {
    await open(page);
    await page.clock.runFor(10_000);
    await forget(page);
    await page.hover(LINK);
    await page.clock.runFor(2 * 64 * SIXTEENTH);
    const times = await kicks(page);
    expect(times.length).toBeGreaterThan(marks(PATTERN).length);
    expectSteps(times, PATTERN.repeat(3).slice(0, Math.round(inSteps(times).at(-1)!) + 1));

    await expect.poll(() => planned(page)).toBeGreaterThan(0);
    await page.mouse.move(640, 700);
    expect(await planned(page)).toBe(0);
    await forget(page);
    await page.clock.runFor(3000);
    expect(await kicks(page)).toEqual([]);
  });

  test.describe('for visitors who want less motion', () => {
    test.use({ contextOptions: { reducedMotion: 'reduce' } });

    test('nothing moves', async ({ page }) => {
      await open(page);
      await page.hover(LINK);
      await page.clock.runFor(10_000);
      expect(await kicks(page)).toEqual([]);
    });
  });
});

test('the speaker plays the pattern again and again until the next click', async ({ page }) => {
  await open(page);
  const speaker = page.locator(SPEAKER);
  const box = page.locator(BOX);
  await expect(box).toBeHidden();
  const off = await speaker.evaluate((button) => getComputedStyle(button).backgroundColor);

  await speaker.click();
  await expect(speaker).toHaveAttribute('aria-pressed', 'true');
  await expect(speaker).not.toHaveCSS('background-color', off);
  await expect(box).toBeVisible();
  await page.getByLabel('Tempo').fill('250');
  await expect(page.locator('output[name="bpm"]')).toHaveText('250 bpm');
  await forget(page);
  await expect.poll(async () => (await kicks(page)).length, { timeout: 15_000 }).toBeGreaterThan(marks(PATTERN).length);

  await speaker.click();
  await expect(speaker).toHaveAttribute('aria-pressed', 'false');
  await expect(speaker).toHaveCSS('background-color', off); // although the mouse still rests on it
  await expect(box).toBeHidden();
  await forget(page);
  await page.waitForTimeout(1000);
  expect(await kicks(page)).toEqual([]);
});

test('the page stays where it is when the box opens and closes', async ({ page }) => {
  await open(page, '/Hardware/');
  await page.evaluate(() => scrollTo({ top: 1500, behavior: 'instant' }));
  const part = await page.evaluateHandle(() => document.elementFromPoint(innerWidth / 2, innerHeight * 0.8)!);
  const place = () => part.evaluate((element) => Math.round(element.getBoundingClientRect().top));
  const before = await place();
  for (const hidden of [false, true]) {
    await page.locator(SPEAKER).click();
    await expect(page.locator(BOX)).toBeVisible({ visible: !hidden });
    // The header has a fraction of a pixel, and the browser scrolls whole ones.
    await expect.poll(async () => Math.abs(await place() - before)).toBeLessThanOrEqual(1);
  }
});

test('only a visitor who opens the box has something stored', async ({ page }) => {
  const stored = () => page.evaluate(() => sessionStorage.getItem('sdwa5-kick'));
  await open(page);
  await page.reload();
  expect(await stored()).toBeNull();
  await page.locator(SPEAKER).click();
  await page.reload();
  expect(await stored()).not.toBeNull();
});

test('the box shows our kick and brings it back', async ({ page }) => {
  await open(page);
  await page.locator(SPEAKER).click();
  const shown = () => page.locator(BOX).evaluate((box: HTMLFormElement) => {
    const steps = [...box.querySelectorAll<HTMLInputElement>('[type="checkbox"]')];
    return [
      steps.map((step) => (step.checked ? 'X' : '.')).join(''),
      ...[...box.querySelectorAll('output')].map((output) => output.value),
      ...['way', 'kick', 'wave'].map((name) => (box.elements.namedItem(name) as RadioNodeList).value),
    ];
  });
  const ours = [PATTERN, '175 bpm', 'G#0 · 26 Hz', '15 %', '70 %', 'pump', 'deep', 'sine'];
  expect(await shown()).toEqual(ours);

  await page.getByLabel('Bar 1, step 3', { exact: true }).check();
  await page.getByRole('radio', { name: 'Hard' }).check();
  await page.getByRole('radio', { name: 'Triangle' }).check();
  await page.getByRole('radio', { name: 'Press' }).check();
  await page.getByLabel('Distortion').fill('0');
  const changed = [`X.X.${PATTERN.slice(4)}`, '175 bpm', 'B1 · 62 Hz', '0 %', '70 %', 'press', 'hard', 'triangle'];
  expect(await shown()).toEqual(changed);

  await page.reload();
  await expect(page.locator(BOX)).toBeVisible();
  expect(await shown()).toEqual(changed);

  await page.getByRole('button', { name: 'Reset' }).click();
  await expect.poll(shown).toEqual(ours);
});

test.describe('while the box is open', () => {
  // The first page notes that it is the first. What a link leads to has the note only while that page still stands.
  const start = async (page: Page, path = '/') => {
    await open(page, path);
    await page.locator(SPEAKER).click();
    await page.evaluate(() => { window.isFirst = true; });
  };
  const isFirst = (page: Page) => page.evaluate(() => window.isFirst === true);
  const headline = (page: Page) => page.locator('main h1');
  const entry = (page: Page, name: string) => page.locator('.main-navigation-link', { hasText: name });

  test('it plays on from page to page', async ({ page }) => {
    await start(page);
    await page.getByLabel('Bar 1, step 3', { exact: true }).check();
    // Shopware follows an entry with a menu below it by script, the others are plain links.
    for (const [name, title] of [['Hardware', /hardware/i], ['Docs', /build plans/i], ['Gallery', /gallery/i]] as const) {
      await entry(page, name).click();
      await expect(headline(page)).toHaveText(title);
      await expect(headline(page)).toBeFocused();
      await expect(page).toHaveTitle(title);
      await expect(entry(page, name)).toHaveClass(/active/);
      await expect(page.locator('.main-navigation-link.active')).toHaveCount(1);
    }
    await page.goBack();
    await expect(page).toHaveURL(/\/docs\/$/);
    await expect(headline(page)).toHaveText(/docs/i);

    expect(await isFirst(page)).toBe(true);
    await expect(page.locator(BOX)).toBeVisible();
    await expect(page.getByLabel('Bar 1, step 3', { exact: true })).toBeChecked();
    await forget(page);
    await expect.poll(async () => (await kicks(page)).length).toBeGreaterThan(4);
  });

  // Shopware's scripts are told which page this is, and its plugins start in the new content.
  for (const path of ['/Hardware/', '/Clothing-Merch/', '/Music-Mixes/', DOCS, '/docs/dsp/measurements.html']) {
    test(`${path} is the same as loaded`, async ({ page, context }) => {
      const state = (tab: Page) => tab.evaluate(() => ({
        title: document.title,
        body: document.body.className,
        marked: [...document.querySelectorAll('.sdwa5-nav .active')].map((link) => link.textContent!.trim()),
        shared: [...document.querySelectorAll<HTMLAnchorElement>('.sdwa5-share a')].map((link) => link.href),
        skips: [...document.querySelectorAll('.skip-to-content a')].map((link) => link.getAttribute('href')),
        elements: document.querySelectorAll('main *').length,
        facts: ['activeNavigationId', 'activeRoute', 'activeRouteParameters'].map((name) => (window as any)[name]),
        language: window.PluginManager.getPluginInstances('FormAddDynamicRedirect')
          .map(({ options }: any) => [options.redirectTo, options.redirectParameter]),
        plugins: Object.keys(window.PluginManager.getPluginList()).map((name) => [name, new Set(
          window.PluginManager.getPluginInstances(name).map(({ el }: any) => el).filter((el: Element) => el?.isConnected),
        ).size]),
      }));
      await start(page, '/Gallery/');
      await page.evaluate((address) => { location.href = address; }, path);
      const loaded = await context.newPage();
      await loaded.goto(path);
      const wanted = await state(loaded);
      await expect.poll(() => state(page)).toEqual(wanted);
      expect(await isFirst(page)).toBe(true);
    });
  }

  // Bootstrap prepares the tabs of a product, and Shopware its pictures and its form, when a page loads.
  test('a product is ready for the visitor', async ({ page, request }) => {
    const product = await buyableProduct(request);
    test.skip(!product, 'no product can be bought');
    await start(page, '/Gallery/');
    await page.evaluate((address) => { location.href = address; }, product!);
    await expect(headline(page)).toBeFocused();
    expect(await isFirst(page)).toBe(true);
    for (const tab of await page.locator('main [role="tab"]').all()) {
      await tab.click();
      await expect(tab).toHaveAttribute('aria-selected', 'true');
      await expect(page.locator('main .tab-pane.active')).toHaveCount(1);
    }

    // The browser answers itself, so nothing reaches the cart of the shop.
    await page.route('**/checkout/line-item/add', (route) =>
      route.fulfill({ contentType: 'text/html', body: '<p class="answer">In the cart</p>' }));
    const sent = page.waitForRequest('**/checkout/line-item/add');
    await page.locator('#productDetailPageBuyProductForm .btn-buy').click();
    expect((await sent).postData()).toContain('lineItems');
    await expect(page.locator('.offcanvas .answer')).toBeVisible();
    expect(await isFirst(page)).toBe(true);
  });

  // The smooth scrolling of the shop, and the footer that a browser holds on to, would lead somewhere else.
  test('a page starts at its top, and back leads to where it was left', async ({ page }) => {
    // Where the new content stands in its first 30 frames.
    const places = (address?: string) => page.evaluate(async (next) => {
      const before = document.querySelector('main');
      const seen: number[] = [];
      if (next) location.href = next;
      else history.back();
      while (seen.length < 30) {
        await new Promise(requestAnimationFrame);
        if (document.querySelector('main') !== before) seen.push(Math.round(scrollY));
      }
      return [...new Set(seen)];
    }, address);
    await start(page, '/Hardware/');
    await page.evaluate(() => scrollTo({ top: 1500, behavior: 'instant' }));
    expect(await places('/Gallery/')).toEqual([0]);
    await page.evaluate(() => scrollTo({ top: document.body.scrollHeight, behavior: 'instant' }));
    expect(await places()).toEqual([1500]);
    expect(await isFirst(page)).toBe(true);
  });

  test('nothing hides behind the header', async ({ page }) => {
    await start(page);
    await page.evaluate((address) => { location.href = address; }, DOCS);
    await expect(headline(page)).toHaveText(/flexy/i);
    await page.locator('main a[href$="#files"]').first().evaluate((link: HTMLElement) => link.click());
    const tops = () => page.evaluate(() => {
      const [header, menu, heading] = ['.sdwa5-nav', '.sdwa5-docs .side', '#files']
        .map((part) => document.querySelector(part)!.getBoundingClientRect());
      return { menu: Math.round(menu.top - header.bottom), heading: Math.round(heading.top - header.bottom) };
    });
    await expect.poll(async () => (await tops()).heading).toBeLessThan(60);
    const { menu, heading } = await tops();
    expect(heading).toBeGreaterThanOrEqual(0);
    expect(Math.abs(menu)).toBeLessThan(8);
  });

  test('the cart loads as usual, and the page after it has the box open again', async ({ page }) => {
    await start(page);
    await page.evaluate(() => { location.href = '/checkout/cart'; });
    await expect(page.locator('body')).toHaveClass(/is-ctl-checkout/);
    expect(await isFirst(page)).toBe(false);
    await expect(page.locator(SPEAKER)).toHaveCount(0);
    await page.goto('/Hardware/');
    await expect(page.locator(BOX)).toBeVisible();
  });

  // The browser takes exchanged pages for one document and changes only the address between them.
  test('the way back leads out of the cart, and on with the box closed', async ({ page }) => {
    await start(page, '/Hardware/');
    await page.evaluate(() => { location.href = '/Gallery/'; });
    await expect(headline(page)).toHaveText(/gallery/i);
    await page.evaluate(() => { location.href = '/checkout/cart'; });
    await expect(page.locator('body')).toHaveClass(/is-ctl-checkout/);
    await page.goBack();
    await expect(headline(page)).toHaveText(/gallery/i);
    await page.locator(SPEAKER).click();
    await page.goBack();
    await expect(page).toHaveURL(/\/Hardware\/$/);
    await expect(headline(page)).toHaveText(/hardware/i);
  });

  test('an open cart closes with its page', async ({ page }) => {
    await start(page, '/Hardware/');
    await page.locator('.header-cart-btn').first().evaluate((button: HTMLElement) => button.click());
    await expect(page.locator('.offcanvas.show')).toBeVisible();
    await page.evaluate(() => { location.href = '/Gallery/'; });
    await expect(headline(page)).toHaveText(/gallery/i);
    await expect(page.locator('.offcanvas, .offcanvas-backdrop')).toHaveCount(0);
  });

  // Shopware's list of products asks for them again on the way back and puts them into the list it finds then.
  test('the products of one page do not follow to the page before', async ({ page }) => {
    await start(page, '/search?search=hoodie');
    await page.evaluate(() => { location.href = '/Clothing-Merch/'; });
    await expect(headline(page)).toHaveText(/merch/i);
    const asked: string[] = [];
    page.on('request', (request) => asked.push(new URL(request.url()).pathname));
    await page.goBack();
    await expect(page.locator('body')).toHaveClass(/is-ctl-search/);
    expect(asked).toContain('/search');
    expect(asked.filter((path) => path.startsWith('/widgets/'))).toEqual([]);
  });

  test.describe('on a phone', () => {
    test.use({ viewport: { width: 390, height: 844 } });

    test('the next page has it closed', async ({ page }) => {
      await start(page);
      await page.evaluate(() => { location.href = '/Hardware/'; });
      await expect(headline(page)).toHaveText(/hardware/i);
      expect(await isFirst(page)).toBe(false);
      await expect(page.locator(SPEAKER)).toBeVisible();
      await expect(page.locator(BOX)).toBeHidden();
    });
  });
});

test('the green 5 lies on the red one', async ({ page }) => {
  await open(page);
  const [logo, five] = await page.locator(`${LINK} img`).evaluateAll((pictures: HTMLImageElement[]) =>
    pictures.map((picture) => {
      const { left, top, width, height } = picture.getBoundingClientRect();
      return [left, top, width, height, picture.naturalWidth, picture.naturalHeight];
    }));
  expect(five).toEqual(logo);
  await expect(page.locator('.sdwa5-logo-five')).toHaveCSS('opacity', '0');
});

for (const [width, path] of [320, 390, 768, 1280].flatMap((size) => [[size, '/'], [size, '/de/']] as const)) {
  test.describe(`${path} at ${width} px`, () => {
    test.use({ viewport: { width, height: 850 } });

    test('the box fits', async ({ page }) => {
      await open(page, path);
      await page.locator(SPEAKER).click();
      const box = page.locator(BOX);
      await expect(box).toBeVisible();
      expect(await box.evaluate((form) => [
        form.scrollWidth - form.clientWidth,
        document.documentElement.scrollWidth - document.documentElement.clientWidth,
      ])).toEqual([0, 0]);
    });

    // The core scrolls a text that gets wider than its box.
    test('the swollen headline brings no scrollbar', async ({ page }) => {
      await open(page, path);
      const added = await page.evaluate(() => {
        const page = document.documentElement;
        const scrolling = () => [
          ...(page.scrollWidth > page.clientWidth ? [page] : []),
          ...[...document.querySelectorAll('body *')].filter((box) => /auto|scroll/.test(getComputedStyle(box).overflow)
            && (box.scrollWidth > box.clientWidth || box.scrollHeight > box.clientHeight)),
        ];
        const before = scrolling();
        document.querySelector<HTMLElement>('.sdwa5-hero-text h1')!.style.transform = 'scale(1.06)';
        return scrolling().filter((box) => !before.includes(box)).map((box) => box.className || box.localName);
      });
      expect(added).toEqual([]);
    });
  });
}
