// A new page ends the sound of the old one. So while the kick is on, a link exchanges the content of the page instead,
// and the header stays with the box in it. All pages of a language have the same header and footer. Everything else
// loads as usual: with the sound off, in another language, in the checkout and the account, and in a browser without
// the Navigation API.

const speaker = document.querySelector('.sdwa5-kick-switch');
const box = document.querySelector('.sdwa5-kick-box');
const wide = matchMedia('(min-width: 992px)');
const links = page => [...page.querySelectorAll('.sdwa5-share a')];
// How far down a page was when its content was exchanged.
const place = entry => entry.getState()?.place;

// Pages that were exchanged count as one document. So on the way back between them the content has to change, too, even
// if the sound is off by then. Shopware's list of products changes its address by itself and stays the same page.
function concerns({ canIntercept, destination, downloadRequest, formData, hashChange, navigationType }) {
  const { pathname } = new URL(destination.url);
  if (!canIntercept || hashChange || navigationType === 'reload') return false;
  if (navigationType === 'traverse') {
    return pathname !== location.pathname || place(window.navigation.entries()[destination.index]) !== undefined;
  }
  // Checkout and account do not have this script, so nothing there would lead back out of them.
  const isOther = /\/(account|checkout)(\/|$)|\.(?!html$)\w+$/.test(pathname);

  return box.dataset.on === 'true' && !destination.sameDocument && !isOther && downloadRequest === null && !formData;
}

async function read(address, signal) {
  const answer = await fetch(address, { signal });
  const page = new DOMParser().parseFromString(await answer.text(), 'text/html');
  const isAlike = page.documentElement.lang === document.documentElement.lang && page.querySelector('#sdwa5-kick');
  if (answer.redirected || !isAlike) throw new Error('This page has to load as usual.');

  return page;
}

// A page of the docs brings a stylesheet of its own. It is there before the page is.
function dress(page) {
  const here = [...document.styleSheets].map(sheet => sheet.href);
  const missing = [...page.querySelectorAll('head link[rel="stylesheet"]')].filter(link => !here.includes(link.href));

  return Promise.all(missing.map(({ href }) => new Promise(done => {
    const link = document.createElement('link');
    document.head.append(Object.assign(link, { rel: 'stylesheet', href, onload: done, onerror: done }));
  })));
}

// A script that comes from a parsed page never runs, its copy does.
function start(script) {
  const copy = document.createElement('script');
  [...script.attributes].forEach(({ name, value }) => copy.setAttribute(name, value));
  copy.textContent = script.textContent;
  script.replaceWith(copy);
}

function show(page) {
  document.title = page.title;
  document.body.className = page.body.className;
  links(page).forEach((link, at) => { links(document)[at].href = link.href; });
  // A list of products has a link of its own for the keyboard, above the header.
  ['.skip-to-content', 'main'].forEach(part => document.querySelector(part).replaceWith(page.querySelector(part)));
  const main = document.querySelector('main');
  main.querySelectorAll('script').forEach(start);

  // Shopware tells its scripts here which page this is. The menu marks it, and the form for the language leads to it.
  const facts = [...page.scripts].find(script => script.textContent.includes('window.activeRoute ='));
  document.head.append(facts);
  start(facts);
  const [menu] = window.PluginManager.getPluginInstances('Navbar');
  menu.el.querySelectorAll('.active').forEach(link => {
    link.classList.remove('active');
    link.removeAttribute('aria-current');
  });
  menu._clearDebounce(); // the mouse may have come so shortly before that its menu is still to open
  menu._closeAllDropdowns();
  menu._setCurrentPage();
  window.PluginManager.getPluginInstances('FormAddDynamicRedirect').forEach(({ options }) => {
    options.redirectTo = window.activeRoute;
    options.redirectParameter = window.activeRouteParameters;
  });
  window.PluginManager.initializePluginsInParentElement(main);
  // Bootstrap prepares the tabs of a product when a page loads.
  main.querySelectorAll('[data-bs-toggle="tab"]').forEach(tab => window.bootstrap.Tab.getOrCreateInstance(tab));

  // An open menu or cart belongs to the page that is gone. It would give the focus back to its button.
  document.querySelectorAll('.offcanvas.show').forEach(panel => window.bootstrap.Offcanvas.getInstance(panel).hide());
  window.focusHandler.saveFocusState('offcanvas', null);
  // In a narrow window the box would cover half of the page. A link has closed it already, the way back has not.
  if (!wide.matches && !box.hidden) speaker.click();

  // A screen reader reads out a page that loads, and here the headline with the focus on it.
  const headline = main.querySelector('h1') ?? main;
  headline.tabIndex = -1;
  headline.focus({ preventScroll: true });
}

// Scrolls to where the page was left, to the heading in its address, or to its top. The place counts only once, because
// the way back also closes the menu of a phone, and then the page has to stay where it is.
function settle(address) {
  const top = place(window.navigation.currentEntry);
  const heading = document.getElementById(decodeURIComponent(new URL(address).hash.slice(1)));
  if (top === undefined && heading) heading.scrollIntoView({ behavior: 'instant' });
  else scrollTo({ top: top ?? 0, behavior: 'instant' });
  window.navigation.updateCurrentEntry({ state: null });
}

window.navigation?.addEventListener('navigate', event => {
  if (!concerns(event)) return;
  window.navigation.updateCurrentEntry({ state: { place: scrollY } });
  // On the way back a browser would scroll before the page is there, and the list of products would look for its own.
  history.scrollRestoration = 'manual';
  window.onpopstate = null;
  event.intercept({
    scroll: 'manual',
    async handler() {
      try {
        const page = await read(event.destination.url, event.signal);
        await dress(page);
        show(page);
        settle(event.destination.url);
        history.scrollRestoration = 'auto';
      } catch {
        // The address has changed already, so this loads the new page.
        if (!event.signal.aborted) location.reload();
      }
    },
  });
});
