import { expect, type APIRequestContext } from '@playwright/test';
import { gunzipSync } from 'node:zlib';

const SITEMAPS = ['/sitemap.xml', '/de/sitemap.xml'];
const DOCS = '/docs/sitemap.xml';

// The mirror of tools/shopware/dev-instance.sh serves production's sitemap
// files, whose entries name sdwa5.org, so only their paths count.
function locations(xml: string): string[] {
  return [...xml.matchAll(/<loc>([^<]+)<\/loc>/g)].map((match) => {
    const url = new URL(match[1].replace(/&amp;/g, '&'));
    return url.pathname + url.search;
  });
}

// The path of every page in the sitemaps of both languages and in that of the docs.
export async function sitemapPages(request: APIRequestContext): Promise<string[]> {
  const pages: string[] = [];
  const parts = [DOCS];
  for (const index of SITEMAPS) {
    const response = await request.get(index);
    expect(response.ok(), `${index} answers ${response.status()}`).toBe(true);
    parts.push(...locations(await response.text()));
  }
  for (const part of parts) {
    const response = await request.get(part);
    expect(response.ok(), `${part} answers ${response.status()}`).toBe(true);
    const body = await response.body();
    // Shopware serves the parts as application/x-gzip without a Content-Encoding.
    const xml = body[0] === 0x1f && body[1] === 0x8b ? gunzipSync(body) : body;
    pages.push(...locations(xml.toString('utf8')));
  }
  return pages;
}
