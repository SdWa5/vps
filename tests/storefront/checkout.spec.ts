import { test, expect, type APIRequestContext } from '@playwright/test';
import { sitemapPages } from './sitemap';

// The path of the first product that can be bought.
async function buyableProduct(request: APIRequestContext): Promise<string | undefined> {
  for (const path of await sitemapPages(request)) {
    const html = await (await request.get(path)).text();
    if (html.includes('id="productDetailPageBuyProductForm"') && html.includes('btn-buy')) {
      return path;
    }
  }
  return undefined;
}

// One guest order with invented data, from the product page to the order
// number. An order on the live shop would be a real one, so this runs only on
// the mirror of tools/shopware/dev-instance.sh, which sends no mail and whose
// next restore drops the order.
test('a guest can place an order', async ({ page, request, baseURL }) => {
  test.skip(new URL(baseURL!).hostname !== 'localhost', 'places an order, so it runs on the mirror only');
  test.setTimeout(2 * 60_000);
  const product = await buyableProduct(request);
  test.skip(!product, 'no product can be bought');

  const failures: string[] = [];
  page.on('pageerror', (error) => failures.push(`script error: ${error.message}`));
  page.on('response', (response) => {
    if (response.status() >= 400) {
      failures.push(`${response.status()} ${response.url()}`);
    }
  });

  await page.goto(product!);
  await page.locator('#productDetailPageBuyProductForm .btn-buy').click();
  await expect(page.locator('.offcanvas .line-item').first()).toBeVisible();

  await page.goto('/checkout/register');
  const billing = (field: string) => page.locator(`[name="billingAddress[${field}]"]`);
  await page.locator('[name="email"]').fill('rehearsal@example.org');
  await billing('firstName').fill('Test');
  await billing('lastName').fill('Person');
  await billing('street').fill('Example Street 1');
  await billing('zipcode').fill('1010');
  await billing('city').fill('Vienna');
  if (!(await billing('countryId').inputValue())) {
    await billing('countryId').selectOption({ index: 1 });
  }
  await page.locator('.register-submit button').click();
  await page.waitForURL('**/checkout/confirm**');

  for (const box of await page.locator('.confirm-tos input[type="checkbox"]').all()) {
    await box.check();
  }
  await page.locator('#confirmFormSubmit').click();
  await page.waitForURL('**/checkout/finish**');

  await expect(page.locator('.finish-ordernumber')).toContainText(/\d+/);
  expect(failures).toEqual([]);
});
