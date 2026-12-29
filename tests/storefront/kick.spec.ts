import { expect, test, type Page } from '@playwright/test';

// The green 5 of the homepage, see "The kicking 5" in docs/shopware/theme.md. Where the rhythm matters, the page runs
// on a clock that the test moves on, because a busy computer lets the real one stumble.
const PATTERN = 'X...X...X...X...X...X...X...X.X.X...X..XX...X...X...X.......XXXX';
const SIXTEENTH = 15000 / 175;
const LINK = '.header-logo-main-link';
const SPEAKER = '.sdwa5-kick-switch';

declare global {
  interface Window {
    kicks: number[];
    swells: number[];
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

    await page.mouse.move(640, 700);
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
  const box = page.locator('.sdwa5-kick-box');
  await expect(box).toBeHidden();

  await speaker.click();
  await expect(speaker).toHaveAttribute('aria-pressed', 'true');
  await expect(box).toBeVisible();
  await page.getByLabel('Tempo').fill('250');
  await expect(page.locator('output[name="bpm"]')).toHaveText('250 bpm');
  await forget(page);
  await expect.poll(async () => (await kicks(page)).length, { timeout: 15_000 }).toBeGreaterThan(marks(PATTERN).length);

  await speaker.click();
  await expect(speaker).toHaveAttribute('aria-pressed', 'false');
  await expect(box).toBeHidden();
  await forget(page);
  await page.waitForTimeout(1000);
  expect(await kicks(page)).toEqual([]);
});

test('the box shows our kick and brings it back', async ({ page }) => {
  await open(page);
  await page.locator(SPEAKER).click();
  const shown = () => page.locator('.sdwa5-kick-box').evaluate((box: HTMLFormElement) => {
    const steps = [...box.querySelectorAll<HTMLInputElement>('[type="checkbox"]')];
    return [
      steps.map((step) => (step.checked ? 'X' : '.')).join(''),
      ...[...box.querySelectorAll('output')].map((output) => output.value),
      ...['way', 'kick', 'wave'].map((name) => (box.elements.namedItem(name) as RadioNodeList).value),
    ];
  });
  const ours = [PATTERN, '175 bpm', 'G#0 · 26 Hz', '0 %', '0 %', 'pump', 'deep', 'square'];
  expect(await shown()).toEqual(ours);

  await page.getByLabel('Bar 1, step 3', { exact: true }).check();
  await page.getByRole('radio', { name: 'Hard' }).check();
  await page.getByRole('radio', { name: 'Sine' }).check();
  await page.getByRole('radio', { name: 'Press' }).check();
  expect(await shown())
    .toEqual([`X.X.${PATTERN.slice(4)}`, '175 bpm', 'B1 · 62 Hz', '0 %', '70 %', 'press', 'hard', 'sine']);

  await page.getByRole('button', { name: 'Reset' }).click();
  await expect.poll(shown).toEqual(ours);
});

// The header is one cached answer for all pages, so the parts come with the homepage.
test('no other page has the kick', async ({ page }) => {
  await page.goto('/About-SdWa5');
  await expect(page.locator(`${LINK} img`)).toHaveCount(1);
  await expect(page.locator(`#sdwa5-kick, ${SPEAKER}, script[src*="/kick.js"]`)).toHaveCount(0);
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
      const box = page.locator('.sdwa5-kick-box');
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
