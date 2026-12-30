import { test, expect, type Locator, type Page } from '@playwright/test';

// Box centres may differ by sub-pixel rounding, not by a nudge. The fixes of
// SdWa5Theme 1.2.2 to 1.2.4 removed offsets of 0.8 to 3.2 px.
const TOLERANCE = 0.5;

async function centreY(locator: Locator): Promise<number> {
  const box = await locator.boundingBox();
  expect(box, `${locator} is not rendered`).not.toBeNull();
  return box!.y + box!.height / 2;
}

async function expectLevel(reference: Locator, pieces: Record<string, Locator>): Promise<void> {
  const line = await centreY(reference);
  for (const [name, piece] of Object.entries(pieces)) {
    expect.soft(Math.abs((await centreY(piece)) - line), `${name} off the centre line`).toBeLessThanOrEqual(TOLERANCE);
  }
}

async function openHome(page: Page): Promise<void> {
  await page.goto('/');
  await page.evaluate(() => document.fonts.ready);
}

async function openOffcanvas(page: Page): Promise<Locator> {
  await openHome(page);
  await page.locator('.nav-main-toggle-btn:visible').click();
  const offcanvas = page.locator('.offcanvas');
  await expect(offcanvas.locator('.sdwa5-donate-offcanvas')).toBeVisible();
  // The panel slides in. Wait for its transition before measuring or shooting.
  await page.waitForFunction(() => {
    const panel = document.querySelector('.offcanvas.show');
    return panel !== null && panel.getAnimations().every((a) => a.playState === 'finished');
  });
  return offcanvas;
}

// Range boxes include the font's line gap, so text spacing compares the glyphs:
// the baseline from the font box, the ink from the measured text. Installed
// into the page, because evaluate() cannot take a function argument.
function inkLines(root: Element): { top: number; bottom: number }[] {
  const context = document.createElement('canvas').getContext('2d')!;
  const lines: { top: number; bottom: number }[] = [];
  const walker = document.createTreeWalker(root, NodeFilter.SHOW_TEXT, { acceptNode: (n) => (n.textContent!.trim() ? NodeFilter.FILTER_ACCEPT : NodeFilter.FILTER_SKIP) });
  for (let node = walker.nextNode(); node; node = walker.nextNode()) {
    const style = getComputedStyle(node.parentElement!);
    context.font = `${style.fontWeight} ${style.fontSize} ${style.fontFamily}`;
    const text = node.textContent!.trim();
    const metrics = context.measureText(style.textTransform === 'uppercase' ? text.toUpperCase() : text);
    const range = document.createRange();
    range.selectNodeContents(node);
    const box = range.getClientRects()[0];
    const baseline = box.top + box.height * metrics.fontBoundingBoxAscent / (metrics.fontBoundingBoxAscent + metrics.fontBoundingBoxDescent);
    lines.push({ top: baseline - metrics.actualBoundingBoxAscent, bottom: baseline + metrics.actualBoundingBoxDescent });
  }
  return lines;
}

async function installInkLines(page: Page): Promise<void> {
  await page.addScriptTag({ content: `window.inkLines = ${inkLines.toString()};` });
}

declare global {
  interface Window {
    inkLines: typeof inkLines;
  }
}

test('header logo has as much visible space above as below', async ({ page }) => {
  await openHome(page);
  const row = await page.locator('.header-row').boundingBox();
  const logo = await page.locator('.header-logo-main-img').boundingBox();
  // The fixed accent stripe covers the top of the header.
  const stripe = await page.evaluate(() => parseFloat(getComputedStyle(document.body, '::before').height));

  const above = logo!.y - row!.y - stripe;
  const below = row!.y + row!.height - (logo!.y + logo!.height);
  expect(Math.abs(above - below), `${above} px above against ${below} px below`).toBeLessThanOrEqual(TOLERANCE);
});

// One page per CMS layout in use. The Gallery is a full-width section, whose
// block row stuck out 20 px on each side before SdWa5Theme 1.2.6. It is 11 MB
// large, and six projects that load it at once need longer than the default 30 s.
for (const path of ['/', '/Gallery/', '/About-SdWa5', '/Hardware/', '/docs/', '/docs/dsp/stack.html']) {
  test(`${path} does not scroll sideways`, async ({ page }) => {
    test.setTimeout(2 * 60_000);
    await page.goto(path);
    await page.waitForLoadState('networkidle');
    const { scroll, client } = await page.evaluate(() => ({
      scroll: document.documentElement.scrollWidth,
      client: document.documentElement.clientWidth,
    }));
    expect(scroll, `page is ${scroll} px wide in a ${client} px viewport`).toBeLessThanOrEqual(client);
  });
}

// Until SdWa5Theme 1.8.0 the header broke into two rows at 320 to 355 px and at 380 to 383 px, a product with its
// account and cart at 320 to 479 px and at 576 to 609 px, and every page with something in the cart below 417 px.
for (const [path, cart] of [
  ['/', 'empty'],
  ['/', 'filled'],
  ['/de/', 'empty'],
  ['/de/', 'filled'],
  ['/Black-Hoodie-with-1-Colour-Print-white/SDWA5-PU-003', 'empty'],
]) {
  test(`the phone header of ${path} takes one row with the cart ${cart}`, async ({ page }, testInfo) => {
    test.skip(!testInfo.project.name.startsWith('phone'), 'one row is no question with more room');
    await page.goto(path);
    await page.evaluate(() => document.fonts.ready);
    if (cart === 'filled') {
      // As the core does it. This suite also runs against the live shop, so it puts nothing into the cart there.
      await page.locator('.header-cart').evaluate((box) =>
        box.insertAdjacentHTML('beforeend', '<span class="badge bg-primary header-cart-badge">1</span>'));
      await expect(page.locator('.header-cart-btn')).toBeVisible();
    }
    for (let width = 320; width < 768; width += width < 400 ? 1 : 20) {
      await page.setViewportSize({ width, height: 844 });
      const seen = await page.locator('.header-row').evaluate((row) => {
        const box = (part: Element) => part.getBoundingClientRect();
        // The speaker of the kick stands at the corner of the logo.
        const left = [...row.querySelectorAll('.header-logo-main :is(img, button)')].map((part) => box(part).right);
        return {
          height: box(row).height,
          logo: box(row.querySelector('.header-logo-main-img')!).height,
          room: box(row.querySelector('.pf-trigger-btn')!).left - Math.max(...left),
          sideways: document.documentElement.scrollWidth - document.documentElement.clientWidth,
        };
      });
      expect.soft(seen.height, `row of ${width} px`).toBeLessThan(2 * seen.logo);
      expect.soft(seen.room, `room between logo and search at ${width} px`).toBeGreaterThan(0);
      expect.soft(seen.sideways, `sideways at ${width} px`).toBe(0);
    }
  });
}

test.describe('desktop header', () => {
  test.beforeEach(({}, testInfo) => {
    test.skip(!testInfo.project.name.startsWith('desktop'), 'the settings column shows from 992 px');
  });

  test('settings share the header row centre', async ({ page }) => {
    await openHome(page);
    const settings = page.locator('.sdwa5-header__settings');

    await expectLevel(settings.locator('xpath=..'), {
      'toggle icon': settings.locator('.dne-storefront-dark-mode-btn .icon:visible svg'),
      'language flag': settings.locator('.top-bar-language .dropdown-toggle .language-flag'),
      'language text': settings.locator('.top-bar-language .dropdown-toggle .top-bar-nav-text'),
      'donate button': page.locator('.sdwa5-donate-btn'),
      'search button': page.locator('.sdwa5-header__search .pf-trigger-btn'),
    });
    await expect(settings).toHaveScreenshot('header-settings.png');
  });

  // The entries are data of the shop. At 992 px the row begins, and there it is narrowest.
  test('the main menu takes one row at 992 px', async ({ page }) => {
    await page.setViewportSize({ width: 992, height: 800 });
    await openHome(page);
    const rows = await page.locator('.main-navigation-link').evaluateAll(entries =>
      [...new Set(entries.map(entry => Math.round(entry.getBoundingClientRect().top)))]);
    expect(rows).toHaveLength(1);
  });

  // The share bar pads the content between 992 and 1400 px, and the hero image
  // stopped 36 px short of the right edge until SdWa5Theme 1.2.7.
  for (const width of [1024, 1280]) {
    test(`hero image spans the viewport at ${width} px`, async ({ page }) => {
      await page.setViewportSize({ width, height: 800 });
      await openHome(page);
      const hero = await page.locator('.cms-section.sdwa5-hero img').first().boundingBox();
      expect(hero!.x, 'hero left edge').toBeLessThanOrEqual(TOLERANCE);
      expect(hero!.x + hero!.width, 'hero right edge').toBeGreaterThanOrEqual(width - TOLERANCE);
    });
  }

  // The tiles of a row are as tall as the one with the longest text, so only that one ends at its padding.
  test('homepage tiles end at their padding', async ({ page }) => {
    await openHome(page);
    const gaps = await page.locator('.cms-section.sdwa5-tiles .cms-block-container').evaluateAll(tiles => tiles.map(tile =>
      tile.getBoundingClientRect().bottom - parseFloat(getComputedStyle(tile).paddingBottom)
        - tile.querySelector('.cms-element-text p:last-child')!.getBoundingClientRect().bottom));

    expect(Math.abs(Math.min(...gaps)), `px between text and padding per tile: ${gaps}`).toBeLessThanOrEqual(TOLERANCE);
  });

  // Only the first two tiles stay, and the class goes onto the second, so the rule is measured on every shop.
  test('a homepage tile with a picture fills the row beside another tile', async ({ page }, testInfo) => {
    await openHome(page);
    const row = await page.locator('.cms-section.sdwa5-tiles > .cms-section-default').evaluate(element => {
      const [first, second, ...others] = element.querySelectorAll('.cms-block');
      others.forEach(tile => tile.remove());
      first.classList.remove('cms-block-image-text');
      second.classList.add('cms-block-image-text');
      const style = getComputedStyle(element);
      const outer = element.getBoundingClientRect();
      const [one, two] = [first.getBoundingClientRect(), second.getBoundingClientRect()];
      return {
        left: one.left - outer.left - parseFloat(style.paddingLeft),
        right: outer.right - parseFloat(style.paddingRight) - two.right,
        top: two.top - one.top,
        below: two.top - one.bottom,
      };
    });

    expect(Math.abs(row.left), `${row.left} px free on the left`).toBeLessThanOrEqual(TOLERANCE);
    expect(Math.abs(row.right), `${row.right} px free on the right`).toBeLessThanOrEqual(TOLERANCE);
    if (testInfo.project.name.startsWith('phone')) {
      expect(row.below, 'stacked on a phone').toBeGreaterThan(0);
    } else {
      expect(Math.abs(row.top), `${row.top} px between their tops`).toBeLessThanOrEqual(TOLERANCE);
    }
  });
});

test.describe('offcanvas menu', () => {
  test.beforeEach(({}, testInfo) => {
    test.skip(testInfo.project.name.startsWith('desktop'), 'the burger menu shows below 992 px');
  });

  test('toggle and language share one centre line', async ({ page }, testInfo) => {
    const actions = (await openOffcanvas(page)).locator('.navigation-offcanvas-actions');
    const language = actions.locator('.top-bar-language .dropdown-toggle');

    const pieces: Record<string, Locator> = {
      'toggle icon': actions.locator('.dne-storefront-dark-mode-btn .icon:visible svg'),
      'language flag': language.locator('.language-flag'),
    };
    // The language name shows from 768 px.
    if (testInfo.project.name.startsWith('tablet')) {
      pieces['language text'] = language.locator('.top-bar-nav-text');
    }

    await expectLevel(language, pieces);
    await expect(actions).toHaveScreenshot('offcanvas-actions.png');
  });

  test('the cross has the colour of its button', async ({ page }) => {
    const close = (await openOffcanvas(page)).locator('.offcanvas-close');

    await expect(close.locator('svg')).toHaveCSS('fill', await close.evaluate(button => getComputedStyle(button).color));
  });

  test('donate heart is level with its text', async ({ page }) => {
    const donate = (await openOffcanvas(page)).locator('.sdwa5-donate-offcanvas');

    await expectLevel(donate.locator('span:not(.icon)'), { heart: donate.locator('.icon svg') });
  });
});

test.describe('footer', () => {
  test.beforeEach(async ({ page }) => {
    await openHome(page);
    // The core footer plugin collapses the columns on mobile once its script has run.
    await page.waitForLoadState('networkidle');
  });

  // Below 768 px the last column's border is the visible edge above the line.
  // From 768 px the columns have no border and end below their text, so the
  // box gap says nothing about what the eye sees there.
  test('donation line has as much space above as below', async ({ page }, testInfo) => {
    test.skip(!testInfo.project.name.startsWith('phone'), 'the columns have a visible edge below 768 px');
    const gaps = await page.evaluate(() => {
      const box = (selector: string) => document.querySelector(selector)!.getBoundingClientRect();
      const columns = document.querySelectorAll('.footer-column');
      const line = box('.sdwa5-donate-line');
      return {
        above: line.top - columns[columns.length - 1].getBoundingClientRect().bottom,
        below: box('.footer-bottom').top - line.bottom,
      };
    });
    expect(Math.abs(gaps.above - gaps.below), `${gaps.above} px above against ${gaps.below} px below`).toBeLessThanOrEqual(TOLERANCE);
  });

  test('column toggles stay hidden from 768 px', async ({ page }, testInfo) => {
    test.skip(testInfo.project.name.startsWith('phone'), 'the columns collapse below 768 px');
    await expect(page.locator('.footer-column-toggle').first()).toBeHidden();
  });

  test.describe('collapsed below 768 px', () => {
    test.beforeEach(({}, testInfo) => {
      test.skip(!testInfo.project.name.startsWith('phone'), 'the columns collapse below 768 px');
    });

    test('columns are equally tall', async ({ page }) => {
      const heights = await page.locator('.footer-column').evaluateAll((columns) => columns.map((c) => c.getBoundingClientRect().height));
      for (const height of heights) {
        expect(Math.abs(height - heights[0]), `heights ${heights.join(', ')}`).toBeLessThanOrEqual(TOLERANCE);
      }
    });

    test('titles and toggles share the headline centre', async ({ page }) => {
      const offsets = await page.locator('.footer-column-headline').evaluateAll((headlines) => headlines.map((headline) => {
        const box = headline.getBoundingClientRect();
        const centre = box.top + box.height / 2;
        // The title is a bare text node, or a link around one, so measure the text itself.
        const walker = document.createTreeWalker(headline, NodeFilter.SHOW_TEXT, { acceptNode: (n) => (n.textContent!.trim() ? NodeFilter.FILTER_ACCEPT : NodeFilter.FILTER_SKIP) });
        const range = document.createRange();
        range.selectNodeContents(walker.nextNode()!);
        const text = range.getBoundingClientRect();
        const icon = headline.querySelector('.footer-column-toggle .icon:not([style*="none"]) svg')!.getBoundingClientRect();
        return { title: headline.textContent!.trim(), text: text.top + text.height / 2 - centre, icon: icon.top + icon.height / 2 - centre };
      }));
      for (const { title, text, icon } of offsets) {
        expect.soft(Math.abs(text), `${title} text off centre`).toBeLessThanOrEqual(TOLERANCE);
        expect.soft(Math.abs(icon), `${title} toggle off centre`).toBeLessThanOrEqual(TOLERANCE);
      }
    });

    test('expanded columns have as much space below their links as under their title', async ({ page }) => {
      for (const toggle of await page.locator('.footer-column-toggle').all()) {
        await toggle.click();
      }
      await expect(page.locator('.footer-column-content.show')).toHaveCount(await page.locator('.footer-column').count());
      await page.waitForFunction(() => document.querySelectorAll('.footer-column-content.collapsing').length === 0);

      await installInkLines(page);
      const gaps = await page.locator('.footer-column').evaluateAll((columns) => {
        const ink = window.inkLines;
        return columns.map((column) => {
          const title = ink(column.querySelector('.footer-column-headline')!)[0];
          const links = ink(column.querySelector('.footer-column-content')!);
          const edge = column.getBoundingClientRect().bottom - parseFloat(getComputedStyle(column).borderBottomWidth);
          return { title: column.querySelector('.footer-column-headline')!.textContent!.trim(), top: links[0].top - title.bottom, bottom: edge - links[links.length - 1].bottom };
        });
      });
      for (const { title, top, bottom } of gaps) {
        expect.soft(Math.abs(bottom - top), `${title}: ${top} px under the title against ${bottom} px below`).toBeLessThanOrEqual(1);
      }
    });
  });

  // The core's link margins and a <br> after a block link spaced the three
  // Contact lines 40 px and 25 px apart until SdWa5Theme 1.2.10.
  test('Contact lines are evenly spaced', async ({ page }, testInfo) => {
    if (testInfo.project.name.startsWith('phone')) {
      await page.locator('.footer-column-toggle').first().click();
      await expect(page.locator('.footer-contact.show')).toBeVisible();
      await page.waitForFunction(() => document.querySelectorAll('.footer-column-content.collapsing').length === 0);
    }
    await installInkLines(page);
    const gaps = await page.locator('.footer-contact-hotline').evaluate((hotline) => {
      const lines = window.inkLines(hotline);
      return lines.slice(1).map((line, i) => line.top - lines[i].bottom);
    });
    expect(gaps.length, 'Contact has three lines').toBe(2);
    expect(Math.abs(gaps[0] - gaps[1]), `gaps ${gaps.join(' and ')} px`).toBeLessThanOrEqual(1);
  });
});
