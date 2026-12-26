import { test, expect, type Page } from '@playwright/test';

// Shopware's core CSS sets the theme's brand colours, the primary green and the
// secondary red, as literal text colours, which fail contrast on the light
// background. _base-elements.scss repeats each of those selectors later with a
// readable colour (docs/shopware/theme.md#colours-and-the-dark-mode-plugin).
// A core update can add such rules, so this test reads the compiled theme CSS
// and asks for an override for every selector that sets a literal brand colour
// as text colour. Rules scoped to data-theme belong to the dark mode plugin and
// are left out.
const LITERAL = /(?:^|;)color:#(?:1fe51f|e5231f)(?:;|!|$)/i;
const COLOUR = /(?:^|;)color:/i;

// Covered elsewhere, measured on 2026-11-04.
const COVERED_ELSEWHERE = new Map([
  ['.header-cart-total', 'hidden by _header.scss'],
  ['.alert-secondary .icon', 'icon: WCAG 1.4.11 asks 3:1, the red measures 4.20:1'],
  ['.icon-secondary', 'icon, as above'],
  ['.line-item-container .line-item-icon .icon', 'icon, as above'],
]);

// Splits a selector list at top-level commas, so :is(a, b) stays whole.
function selectors(list: string): string[] {
  const out: string[] = [];
  let depth = 0;
  let current = '';
  for (const ch of list) {
    if (ch === '(') depth++;
    if (ch === ')') depth--;
    if (ch === ',' && depth === 0) {
      out.push(current.trim());
      current = '';
    } else {
      current += ch;
    }
  }
  out.push(current.trim());
  return out;
}

test('every literal brand text colour of the core CSS has a readable override', async ({ request, baseURL }) => {
  const html = await (await request.get('/')).text();
  const href = html.match(/[^"'\s]*\/theme\/[^"'\s]*all\.css[^"'\s]*/)?.[0];
  expect(href, 'no theme CSS link on /').toBeTruthy();
  const css = await (await request.get(new URL(href!, baseURL).toString())).text();

  const rules = [...css.matchAll(/([^{}]+)\{([^{}]*)\}/g)].map((m) => ({
    at: m.index!,
    selectors: selectors(m[1].trim()),
    body: m[2],
  }));
  const missing = new Set<string>();
  for (const rule of rules) {
    if (!LITERAL.test(rule.body) || rule.selectors.some((s) => s.includes('data-theme'))) continue;
    for (const s of rule.selectors) {
      const overridden = rules.some(
        (later) => later.at > rule.at && later.selectors.includes(s) && COLOUR.test(later.body) && !LITERAL.test(later.body),
      );
      if (!overridden && !COVERED_ELSEWHERE.has(s)) missing.add(s);
    }
  }
  expect([...missing].sort()).toEqual([]);
});

// A colour token of the theme, written the way toHaveCSS reads colours.
function token(page: Page, name: string): Promise<string> {
  return page.evaluate((name) => {
    const probe = document.body.appendChild(document.createElement('i'));
    probe.style.color = `var(--sdwa5-${name}-immutable)`;
    const { color } = getComputedStyle(probe);
    probe.remove();
    return color;
  }, name);
}

// Names every text of the page below the contrast that WCAG AA asks for, 4.5:1, or 3:1 for a large one. The canvas
// mixes the grounds around a text in their order. Left out is what the styles do not tell, a text in a drawing or on
// a picture, and what only a screen reader or the focus shows.
function weakTexts(): string[] {
  const brush = document.createElement('canvas').getContext('2d', { willReadFrequently: true })!;
  const paint = (colour: string): number => {
    brush.fillStyle = colour;
    brush.fillRect(0, 0, 1, 1);
    const [r, g, b] = [...brush.getImageData(0, 0, 1, 1).data].map((value) =>
      value <= 10 ? value / 255 / 12.92 : ((value / 255 + 0.055) / 1.055) ** 2.4);
    return 0.2126 * r + 0.7152 * g + 0.0722 * b;
  };
  const weak = new Set<string>();
  const texts = document.createTreeWalker(document.body, NodeFilter.SHOW_TEXT);
  while (texts.nextNode()) {
    const text = texts.currentNode.textContent!.trim();
    const element = texts.currentNode.parentElement!;
    if (!text || !element.checkVisibility({ opacityProperty: true, visibilityProperty: true })) continue;
    if (element.closest('svg, .visually-hidden-focusable')) continue;
    if (element.getBoundingClientRect().width < 2) continue;
    const { color, fontSize, fontWeight } = getComputedStyle(element);
    const grounds: CSSStyleDeclaration[] = [];
    for (let node: Element | null = element; node; node = node.parentElement) {
      grounds.unshift(getComputedStyle(node));
      if (grounds[0].backgroundColor.startsWith('rgb(')) break;
    }
    if (grounds.some((style) => style.backgroundImage !== 'none')) continue;
    let ground = paint('white');
    for (const style of grounds) ground = paint(style.backgroundColor);
    const ink = paint(color);
    const contrast = (Math.max(ink, ground) + 0.05) / (Math.min(ink, ground) + 0.05);
    const size = parseFloat(fontSize);
    const large = size >= 24 || (size >= 18.66 && Number(fontWeight) >= 700);
    if (contrast < (large ? 3 : 4.5)) {
      const name = `${element.tagName.toLowerCase()} class="${element.className}"`;
      weak.add(`${contrast.toFixed(2)}:1 <${name}> ${text.slice(0, 40)}`);
    }
  }
  return [...weak];
}

// One page of every kind that a guest sees.
const PAGES = [
  '/',
  '/Hardware/',
  '/Clothing-Merch/',
  '/T-Shirt/SDWA5-TS-001',
  '/checkout/cart',
  '/account/login',
  '/Events/Event-Inquiry/',
  '/docs/',
  '/docs/build-plans/flexy-folded-horn-hybrid/',
  '/docs/dsp/event-runbook.html',
];

for (const colorScheme of ['dark', 'light'] as const) {
  test.describe(`in the ${colorScheme} mode`, () => {
    // Without motion, because a button that is still changing its colour after the page has loaded has a weak one.
    test.use({ colorScheme, contextOptions: { reducedMotion: 'reduce' } });

    test('every text is readable', async ({ context }) => {
      const found = await Promise.all(PAGES.map(async (path) => {
        const page = await context.newPage();
        const response = await page.goto(path);
        return [path, response?.status(), await page.evaluate(weakTexts)];
      }));
      expect(found).toEqual(PAGES.map((path) => [path, 200, []]));
    });

    // Pagefind keeps its light colour for everything the theme does not set, and in the dark mode the title of this
    // result was white on it.
    test('the selected search result is readable', async ({ page }) => {
      await page.goto('/');
      await page.locator('.sdwa5-header__search .pf-trigger-btn').click();
      await page.keyboard.type('flexy');
      await page.locator('dialog a[href]').first().waitFor();
      await page.keyboard.press('ArrowDown');
      await expect(page.locator('.pf-result-card:has([data-pf-selected])'))
        .toHaveCSS('background-color', await token(page, 'hover'));
      expect(await page.evaluate(weakTexts)).toEqual([]);
    });

    test('one of two pictures shows', async ({ page }) => {
      await page.goto('/');
      const pair = '<img class="dark-only"><img class="light-only">';
      await page.evaluate((html) => document.body.insertAdjacentHTML('beforeend', html), pair);
      const [dark, light] = colorScheme === 'dark' ? ['block', 'none'] : ['none', 'block'];
      await expect(page.locator('body > img.dark-only')).toHaveCSS('display', dark);
      await expect(page.locator('body > img.light-only')).toHaveCSS('display', light);
    });
  });
}

test.describe('in the dark mode', () => {
  test.use({ colorScheme: 'dark' });

  // The core reads both colours from variables that the dark mode plugin names and fills, and _base-elements.scss puts
  // the tokens in their place. An update of the plugin that names them otherwise would bring its own colours back.
  test('a form field of the core has the line and the ground of the theme', async ({ page }) => {
    await page.goto('/account/login');
    const field = page.locator('.login-form input[type="email"], .login-form input[name="username"]').first();
    await expect(field).toHaveCSS('border-top-color', await token(page, 'border'));
    await expect(field).toHaveCSS('background-color', await token(page, 'surface'));
  });
});
