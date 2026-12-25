<?php declare(strict_types=1);

namespace SdWa5Theme\Controller;

use Shopware\Core\PlatformRequest;
use Shopware\Core\System\SalesChannel\SalesChannelContext;
use Shopware\Storefront\Controller\StorefrontController;
use Shopware\Storefront\Framework\Routing\StorefrontRouteScope;
use Shopware\Storefront\Page\GenericPageLoaderInterface;
use Symfony\Component\HttpFoundation\Request;
use Symfony\Component\HttpFoundation\Response;
use Symfony\Component\Routing\Attribute\Route;

/**
 * The docs in the frame of the shop.
 *
 * SdWa5/docs and SdWa5/dsp build the pages, the server keeps them in a folder (docs/docs-site.md). Caddy sends their
 * files, so only addresses of pages arrive here.
 */
#[Route(defaults: [PlatformRequest::ATTRIBUTE_ROUTE_SCOPE => [StorefrontRouteScope::ID]])]
final class DocsController extends StorefrontController
{
    /** The menu entry "Docs", which the shop marks as the current one. */
    private const MENU_ENTRY = '11163699ef604bcc9c8484c416aebc84';

    public function __construct(
        private readonly GenericPageLoaderInterface $pageLoader,
        private readonly string $folder,
    ) {
    }

    /**
     * The address of a page has no dot but the one of .html, so it cannot leave the folder. Shopware takes the last
     * slash off an address before it looks for the route.
     */
    #[Route(
        path: '/docs/{path}',
        name: 'frontend.sdwa5.docs',
        requirements: ['path' => '[\w/-]*(\.html)?'],
        defaults: ['path' => '', 'navigationId' => self::MENU_ENTRY],
        methods: [Request::METHOD_GET],
    )]
    public function show(string $path, Request $request, SalesChannelContext $context): Response
    {
        $address = str_ends_with($path, '.html') ? $path : ltrim(rtrim($path, '/').'/', '/');
        $file = $this->folder.$address.(str_ends_with($path, '.html') ? '' : 'index.html');
        if (!is_file($file)) {
            throw $this->createNotFoundException();
        }

        [$head, $body] = explode('<body', (string) file_get_contents($file), 2);
        preg_match('~<title>(.*?)</title>~', $head, $title);
        preg_match('~<meta name="description" content="([^"]*)"~', $head, $description);
        preg_match('~<meta property="og:image" content="([^"]*)"~', $head, $picture);
        preg_match_all('~<link rel="stylesheet"[^>]*>|<style>.*?</style>~s', $head, $styles);

        $page = $this->pageLoader->load($request, $context);
        $meta = $page->getMetaInformation();
        $meta?->setMetaTitle(html_entity_decode($title[1] ?? ''));
        $meta?->setMetaDescription(html_entity_decode($description[1] ?? ''));
        $meta?->setCanonical($request->getSchemeAndHttpHost().'/docs/'.$address);
        if (str_contains($head, 'content="noindex"')) {
            $meta?->setRobots('noindex');
        }

        return $this->renderStorefront('@SdWa5Theme/storefront/page/docs/index.html.twig', [
            'page' => $page,
            'docsPicture' => $picture[1] ?? '',
            'docsStyles' => implode("\n", $styles[0]),
            'docsBody' => '<div'.substr($body, 0, (int) strrpos($body, '</body>')).'</div>',
        ]);
    }
}
