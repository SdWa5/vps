<?php

declare(strict_types=1);

use SdWa5Theme\Controller\DocsController;
use Shopware\Storefront\Page\GenericPageLoader;
use Symfony\Component\DependencyInjection\Loader\Configurator\ContainerConfigurator;

use function Symfony\Component\DependencyInjection\Loader\Configurator\service;

return static function (ContainerConfigurator $container): void {
    $container->services()
        ->set(DocsController::class)
        ->public()
        ->args([service(GenericPageLoader::class), '/var/www/docs/web/public/'])
        ->call('setContainer', [service('service_container')]);
};
