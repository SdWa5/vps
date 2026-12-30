# Theme / Design

The Storefront sales channel runs **`SdWa5Theme`**, a theme plugin that lives in this repository at
[`shopware-html-data/custom/static-plugins/SdWa5Theme/`](../../shopware-html-data/custom/static-plugins/SdWa5Theme/).
It is a port of the Chimo Diazz theme (`ChimodiazzTheme` 1.16.3 in `chimodiazz/website`) with the SdWa5
colours, a small graffiti logo, low-key voluntary donation links and a full-width homepage hero. It
replaces the Shopware default Storefront theme, whose stored config stays as the rollback target.

`tests/shopware-theme.bats` guards the parts that fail silently, see [What the tests guard](#what-the-tests-guard).

## Layout of the plugin

| Path under `src/Resources/` | Content |
|---|---|
| `theme.json` | views `[@Storefront, @Plugins, @SdWa5Theme]`, the `sw-*` colours and fonts, `sdwa5-donation-url` |
| `app/storefront/src/scss/base.scss` | entry point, imports the partials below |
| `…/_tokens.scss` | **every colour literal of the theme**, as light and dark token maps |
| `…/_ink.scss` | mixins for frames, masks and ink lines, see [The hand-drawn look](#the-hand-drawn-look) |
| `…/_fonts.scss`, `_base-elements.scss` | fonts, body, headings, links, buttons, badges, tables, offcanvas |
| `…/_header.scss` | sticky glass header, logo, donation button, shop context |
| `…/_hero.scss` | homepage hero crop, hero text, link tiles |
| `…/_footer.scss` | footer, donation line |
| `…/_share.scss`, `_kick.scss` | [share links](#share-links), [the kicking 5](#the-kicking-5) |
| `…/_donation.scss` | donation price box on the product page, card line, cart note |
| `…/_pages.scss`, `_docs.scss` | cards of the listing, thumbnails of a product, error and maintenance page; cards and headings of the docs |
| `app/storefront/src/assets/` | fonts with their OFL licence, the logos in `logo/`, the scripts in `js/`, the drawings in `art/` and `illustration/` |
| `views/storefront/` | Twig overrides, each block calls `parent()` unless it replaces it on purpose |
| `views/storefront/layout/share/`, `layout/kick/` | the markup of the share links and of the kicking 5 |
| `views/storefront/component/product/card/` | listing cards without empty boxes, see [Product cards](#product-cards) |
| `views/storefront/component/sdwa5/` | the donation price and the donation note, see [Merch as a donation](#merch-as-a-donation) |
| `views/storefront/page/docs/`, `config/` | the frame of the docs, with `src/Controller/DocsController.php`, see [Docs](#docs) |
| `snippet/{en_GB,de_DE}/` | every text the theme adds, under `sdwa5.*` |

The scripts in `js/` are modules, which the templates load with `asset('assets/js/….js', 'theme')`. The theme adds
nothing to the bundle of the storefront.

The theme config merges in this order, measured in Shopware's `DatabaseConfigLoader`: the Storefront
theme's `theme.json` and its stored admin values, then this theme's `theme.json` and its stored values.
So the colours in our `theme.json` win over what was saved for Storefront in the admin, while the
favicon and the share image, which this theme does not set, still come from Storefront's stored config.

## Colours and the dark mode plugin

Dark mode comes from the **Dark Mode Storefront** plugin (`DneStorefrontDarkMode` 4.0.0), which applies
to every theme. It does not use a dark palette. It rewrites the compiled CSS and appends, for every rule
that holds a colour, a dark copy under `:root[data-theme="dark"]` and under
`@media (prefers-color-scheme: dark){:root:not([data-theme="light"])}`. Read in its
`ThemeCompileSubscriber` on 2026-10-06, the rewrite works like this:

- A colour whose natural saturation `max(S − |L − 50|, 0)` is at most the threshold (65) gets the
  lightness `L' = min(100 − L + L · 8 / 100, 100)` with hue and saturation kept. A more saturated colour
  stays as it is.
- Every colour with an alpha channel is converted, and so are named colours such as `white`.
- `box-shadow` is skipped, and so is **every property whose name ends in `-immutable`**.

The theme uses that last rule. Its own components read custom properties named `--sdwa5-*-immutable`,
which DNE never touches, and `_tokens.scss` writes the dark values for them itself, under the same
selector pair DNE uses. Core Shopware and Bootstrap read the `sw-*` values from `theme.json` instead.
DNE puts each of them into a variable named after the light value, such as `--color-e1e1e9`, and computes
its dark value. For text and headings the result equals the token. For lines and surfaces it does not, so a
rule on `body` in `_base-elements.scss` gives those two variables the tokens.

| Token | Light | Dark | Used for |
|---|---|---|---|
| `bg` | `#f5f5f8` | `#08080c` | page background |
| `surface` | `#fcfcfd` | `#0e0e16` | cards, header, also `sw-background-color` |
| `text` | `#101018` | `#e8e8f0` | body text, also `sw-text-color` |
| `headline` | `#0a0a0f` | `#f0f0f5` | headings, also `sw-headline-color` |
| `muted` | `#55556a` | `#9d9db0` | secondary text, VAT line, copyright |
| `border` | `#e1e1e9` | `#7e7567` | lines, also `sw-border-color` |
| `fill` | `#e1e1e9` | `#1e1e28` | quiet ground of code in the [docs](../docs-site.md) |
| `hover` | `#eeeeee` | `#1e1e28` | ground of key hints and of a search result that is hovered or selected |
| `green` | `#1fe51f` | `#1fe51f` | fills only, also `sw-color-brand-primary` |
| `green-text` | `#0a7d0a` | `#1fe51f` | titles, green text, focus ring, link hover |
| `red` | `#e5231f` | `#e5231f` | fills and the gradient, also `sw-color-brand-secondary` and `sw-color-buy-button` |
| `red-text` | `#c41c18` | `#ff4f4a` | links, tile and share links, outline buttons, paging, hero slogan |
| `on-green` / `on-red` | `#0a0a0f` / `#ffffff` | the same | text on a green or red fill |
| `glass`, `share-bg`, `logo-shadow` | alpha colours | alpha colours | sticky header, share bar, logo halo |
| `backdrop`, `five-glow` | alpha colours | alpha colours | page behind the opened "More" on a phone, halo of the green 5 |
| `close-filter` | `none` | `invert(1)` | the cross of the core's close buttons, which is a black picture |
| `dark-only`, `light-only` | `none`, `block` | `block`, `none` | which of [two pictures](content-cms.md#pictures-in-the-texts) shows |
| `ink` | `#0a0a0f` | `#cfc8ba` | uneven lines below the header, above the footer |
| `paper` | `#d9d3c6` | the same | torn edge of the homepage picture |
| `frame-a`, `frame-b`, `frame-hover` | drawings | drawings | frames of cards, buttons and thumbnails |

DNE's formula turns `#101018` into `#e8e8f0` and `#0a0a0f` into `#f0f0f5`, the dark values of `text` and
`headline`. `#1fe51f` and `#e5231f` stay unchanged. Until 1.3.0 the dark lines and surfaces were DNE's, too,
`#252532` and `#12121b`. Those lines had a contrast of 1.31:1 on the background, now it is 4.41:1, and WCAG
1.4.11 asks 3:1 for the frame of a form field. Text on the green or red fill is always set from `on-green`
or `on-red`. Before the theme, DNE turned the text on `.btn-primary` white in dark mode and the text on
`.badge` white in light mode, which put white on `#1fe51f` at a contrast of about 1.7:1. The measured WCAG
contrasts now are 11.56:1 for `#0a0a0f` on green, 4.57:1 for white on red and 4.88:1 for `green-text` on the
light background. **The brand red fails as small text**, at 4.20:1 on the light and 4.37:1 on the dark
background, so links use `red-text` at 5.47:1 (light) and 6.16:1 (dark). Links were the Chimo Diazz cyan
until 1.1.0, which made the site read green and cyan rather than green and red.

Three rules keep this working, and the tests enforce the first two.

1. **A colour literal appears only in `_tokens.scss`.** Anywhere else DNE would invert it, and it would
   no longer match its token in dark mode.
2. **The dark blocks hold nothing but the token mixin and `color-scheme`.** A literal there would be
   inverted a second time.
3. **An alpha colour is a token**, because DNE converts every alpha colour regardless of saturation.

The core also uses `$primary` and `$secondary` as plain text colours, for example for the current
breadcrumb and the offcanvas headline, and those compile to the literal green and red. `_base-elements.scss`
repeats each of those selectors with a readable token. The list was collected on 2026-10-06 from the
compiled CSS of Shopware 6.7.11.1. The scan of 6.7.15.1 on the mirror on 2026-10-16 found two new rules,
`.account-guest-conversion__subtitle` and `.product-detail-garan-label-show-link`, which SdWa5Theme 1.2.1
overrides, and `.header-minimal-contact a` was gone from the core's list. Since 2026-11-04 the storefront
test `tests/storefront/theme-colours.spec.ts` replaces that manual scan, because a new core rule with green
text would be back at 1.5:1 on the light background. It reads the compiled CSS and fails, naming the
selectors, when a rule outside `data-theme` sets the literal green or red as text colour and no later rule
gives the same selector another colour. The tabs of a product take the green through variables, which it does not
read. Its `COVERED_ELSEWHERE` list holds the four exceptions:
`.header-cart-total`, which `_header.scss` hides, and three secondary icons, for which WCAG 1.4.11 asks 3:1
and the red reaches 4.20:1. The cores 6.7.16.0 and 6.7.17.1 added no such rule. After a Shopware update it
runs with the suite against the mirror. The other tests open pages. In both modes every text of ten pages and of the
search window has to reach the contrast of WCAG AA, and one of two pictures has to show. In the dark mode a form
field of the core has to show the line and the ground of the theme. All of them alone:

```bash
SDWA5_STOREFRONT_URL=http://localhost:8090 tests/storefront/run.sh --project theme-colours
```

`TcinnCopyrightCustom` prints its copyright line with an inline `color:#fff`. The footer overrides it
with the `muted` token.

Below 768 px the footer columns collapse into rows. `_footer.scss` takes the core's `pb-4` off the
Contact column, which made it 24 px taller than the others while collapsed. It also centres the
title and the toggle icon in each row and hides the empty `.footer-logos` strip, so the donation line
has the same space above and below. An expanded column has as much space below its last link as
under its title.
The three Contact lines are evenly spaced, because the links get even margins and the `<br>`
after a link is hidden.

## The hand-drawn look

Since 1.6.0 the theme has a touch of a comic: ink frames with a hatched shadow, a hand-cut headline font, a torn
picture on the homepage, and a masked figure on the error page. Every drawing is our
own and nothing in it is traced or copied.

- **The drawings come from a script**, `tools/shopware/theme-art/art.py`, which computes them from numbers with
  fixed seeds. A change goes into the script, and a test compares its output with the files.
- **A frame is a `border-image`**, because that paints outside the box and moves nothing. It carries its colour in
  the file, so each mode has its own. Lines, brush stroke and torn edge are masks over a token, so one
  file serves both modes.
- **The address of a drawing in a custom property resolves in the style sheet that uses it**, not in the one that
  sets it. So the frames of the docs stand in `_docs.scss` and not in the style sheet of `SdWa5/docs`. That one
  comes later, and the `body` in front of our selectors decides.
- **The headline font** "SdWa5 Headline" is Londrina Solid Black, cut down to Latin by
  `tools/shopware/theme-art/headline-font.sh`. Its licence reserves the original name. `!` reads as an I, `×` is an
  empty box, `§` and `¦` are blank, so these four come from Space Grotesk, the next font of the list.
- **The figure** wears a respirator with speaker cones, a level meter over the eyes and an unplugged cable. It lies
  under the names of two core pictures, `illustration/404_error.svg` and `maintenance_mode.svg`. A theme file of the
  same name wins, so no template changes. Shopware shows the two pages itself, as long as Basic information assigns
  no layout to them. The figure stands only where nobody has to read or buy.
- **The title of a page**, its `h1`, is green with a second print in red. It takes `green-text`, because the brand
  green is unreadable on the light ground. The smaller headings keep `headline`.
- **The round emblem** of the association stands as a stamp on the torn edge of the homepage picture, and in the
  footer as a column between Contact and the next menu. Below 1200 px Contact gets a third of the width, because its
  lines would break in a quarter. Below 768 px the menus are a folded list, so the emblem stands above them. Both are backgrounds of a `::before` from the mixin `sdwa5-emblem`, so no template changes and screen
  readers pass over it. `assets/logo/sdwa5-emblem.webp` has 432×432 px, three times its largest size, and comes
  from the medium `03_SocialMedia_SdWa5_FreeTeknoSoundSystem_1080x1080px.png` of the shop with
  `magick … -resize 432x432 -strip -quality 90 -define webp:alpha-quality=95 -define webp:method=6`.
- **`clamp()` needs `calc()` around a sum.** The scssphp of the server otherwise adds the units itself and stops with
  "Incompatible units".

## Header, logo and navigation

- **A sticky glass bar with two rows on desktop.** The first row holds the logo, search, the account
  menu, the settings column with the DNE toggle, language and currency, the cart and the donation
  button. The second row is the main navigation in monospaced caps. A 3 px gradient from green to
  red runs above the page. The Storefront top bar is emptied, because its contents moved into the
  first row. Each settings button is a centred flex row there, and the core's baseline nudges (top bar
  padding, the DNE icon's `top:.25em`, the flag margin, the caret's `vertical-align`) are reset, so
  icon, flag, text and caret share the row's centre line. The logo link is a block, so no descender
  space pushes the logo up, and the row's top padding adds the 3 px of the accent stripe that lies
  over it. The offcanvas copy of the toggle and the
  language dropdown below 992 px shares that alignment and keeps the core typography.
- **Below 992 px** the row holds the burger, the logo, the donation button and the cart, and search
  is the icon alone. The settings column is hidden, because DNE injects its toggle into
  the offcanvas menu there and language and currency are in the offcanvas as well. The navigation row
  is hidden too, because below 992 px it holds only the collapsed navbar's padding and border, and the
  burger opens the offcanvas menu instead.
- **On a phone the header keeps one row**, from a width of 320 px on. Below 390 px the logo shrinks to 87×36 px, and
  below 356 px the donation button loses its heart. Beside a cart the button is only its heart below 610 px, and beside
  account and cart it is gone below 358 px. The offcanvas menu and the footer still have the link.
- **The navigation flyout** spaces its rows of categories with a row gap. The core uses a bottom margin
  on each column, which left 30 px of empty space below the last row.
- **The logo** is `assets/logo/sdwa5-logo.webp`, 213×88 px shown at 107×44 px, built from the live
  `Graffiti_Banner_cut.png` in Drive. It is read through `asset('…', 'theme')`, so the logo media stored
  in Storefront's config is ignored by this theme. A faint light halo keeps it legible in dark mode. To
  rebuild it:

  ```bash
  docker run --rm -v "$PWD:/w" -w /w alpine:3.20 sh -c 'apk add --no-cache imagemagick imagemagick-webp;
    magick Graffiti_Banner_cut.png -trim +repage -resize 213x88 -strip -quality 90 \
      -define webp:alpha-quality=95 -define webp:method=6 sdwa5-logo.webp'
  ```

  If the graffiti logo does not convince at this size, a text wordmark is the fallback, filed in
  [TODO.md](TODO.md).

  `sdwa5-logo-five.webp` is the green 5 that lies on the logo [while it kicks](#the-kicking-5). It is cut out of the
  finished logo, so a new logo needs a new one. The script needs NumPy, Pillow and SciPy:

  ```bash
  tools/shopware/theme-art/five.py sdwa5-logo.webp five.png
  magick five.png -strip -quality 90 -define webp:alpha-quality=95 -define webp:method=6 sdwa5-logo-five.webp
  ```

### Shop context

sdwa5.org is primarily the association's homepage, so the shop chrome shows only where it is needed.
`views/storefront/base.html.twig` adds the body class `sdwa5-shop-context` on product pages, search
results, the wishlist, checkout and account pages, and on every CMS page of the type `product_list`,
which covers the merch categories. Without that class the header hides the account menu and the
currency switcher, and it hides the cart unless the cart holds something.

The class sits on `<body>` rather than in the header template, because the header is rendered as an
ESI sub-request and cannot see which page it belongs to. It depends only on the URL, so the HTTP cache
stays correct. "The cart holds something" is `.header-cart:has(.header-cart-badge)`, because Shopware
adds the badge client-side when the cart widget loads. The header cart total is hidden everywhere,
because every merch price is €0.

### Search

The button in the header opens the search of the [docs](../docs-site.md#search), which covers the landing pages and the
products too. It comes from Pagefind, whose files the site has below `/docs/pagefind/`. The core's search field knows
products only and is gone from the header. Its result page `/search` stays reachable.

## Docs

`DocsController` answers `/docs/` and `/de/docs/` with the pages that `SdWa5/docs` and `SdWa5/dsp` build. It takes the
title, the description, the preview picture and the styles from the head of the page and shows its body as the content.
Such a page is `<body class="sdwa5-docs">` or `<body class="sdwa5-rig">`, and its styles name that class in every rule,
so they do not reach the frame. The other way round, core styles reach the texts, and the style sheets of both
repositories set what differs. Only the [hand-drawn look](#the-hand-drawn-look) of cards and headings comes from the
theme. Nothing is cached, because the rig pages change every five minutes.

## Voluntary donation

Three links lead to `https://paypal.me/SdWa5`, which is the association's only channel because it has
no bank account. One is an outline button with a heart in the header, one is an entry in the offcanvas
menu, and one is a line above the footer bottom. The button and the offcanvas entry reset the core's
`.icon>svg{top:.25em}`, so the heart stays level with the text. All three open in a new tab with
`rel="noopener noreferrer"`.

The URL is the theme config field **`sdwa5-donation-url`**, editable under Admin → Themes → SdWa5Theme,
with the PayPal page as its default. It is `scss: false`, so changing it needs no theme compile.

The copy says "Voluntary Donation" and "Freiwillige Spende". It never calls the association
gemeinnützig or charitable and never promises a tax benefit, because the association is registered
only as not aimed at profit. A test fails on any of those words in the donation snippets.

Until 2026-10-15 the copy also never tied a donation to merch, because that legal question was open and
still waits on the Obmann or the board (item 10 of [TODO.md](TODO.md)). On 2026-10-15 Stefan decided to
show merch as a voluntary donation anyway, see the next section.

## Merch as a donation

All merch sells at €0, and the list price holds the suggested donation. Without the theme the buy box read
"€0.00 · Regular price €5.00 (100% saved)", which looks like a discount. The theme shows it as a donation
instead, on every product and line item whose unit price is 0 and which has a list price. Every override
falls back to `parent()` for anything else.

| Where | What the theme shows | Template |
|---|---|---|
| Product page | "Voluntary donation", one sentence on donating at pick-up, the suggested donation and the production cost as an estimate | `component/buy-widget/buy-widget-price.html.twig` |
| Listing card | "Voluntary donation · suggested €X" instead of the struck-through price | `component/product/card/price-unit.html.twig` |
| Badge | no discount badge on donation items | `component/product/card/badges.html.twig` |
| Cart and confirm page | one info alert with the suggested donation in total | `page/checkout/{cart,confirm}/index.html.twig` |

The shared markup lives in `component/sdwa5/donation-price.html.twig` and `donation-note.html.twig`. The
production cost comes from the product custom field `sdwa5_production_cost`, because the Store API leaves
purchase prices out. `tools/shopware/sync-production-cost.sh` copies the purchase price into it, see
[merch.md](merch.md#donation-display), and the line is left out when the field is empty. The order
confirmation mail carries the same note. It is not a theme template but an edit of the live mail template,
see [content-cms.md](content-cms.md#editing-text-slots).

## Share links

Every page except checkout and account carries links to share it. Jami, WhatsApp and e-mail stand open. "More" holds
Telegram and "Copy link", and on a phone also "Instagram and other apps". WhatsApp, Telegram and e-mail are plain links,
and no script of another company loads.

No app of Jami opens a link that shares a text, read in their source on 2026-12-28, and Instagram documents none for web
pages. On a phone both stand in the share sheet (`navigator.share`), so their entries open it. No share sheet of a
computer lists Jami. There a click copies the address, and a note says where to paste it and where to get Jami. A browser
that lets no page copy shows the address in a dialog instead. The entries that need `assets/js/share.js` are hidden until
it has run. "More" and the note are popovers, which open without a script. A browser without them, such as Firefox before
125, shows only the open entries.

From 992 px the links form a vertical bar fixed at the right edge of the screen. It lies over the homepage picture, so its
ground lets only 8 % through. Its links reach a contrast of at least 4.87:1 on the whole homepage in both modes, measured
on 2026-12-29. Below 992 px they form a row at the end of the main content. The row hangs on the block `base_main`,
because the pages of the CMS, the products and the docs replace `base_main_inner` with their own content.

Between 992 and 1400 px the content and the footer get right padding, because the
container runs edge to edge there and the bar covered up to 18 px of it. The homepage hero image is
exempt and runs to the edge under the bar, as it does from 1400 px.

They are deliberately not in the offcanvas menu, where Chimo Diazz has them. The offcanvas is part of
the ESI header, so a link built there always shares the site root. Measured on 2026-10-06 on a Chimo
Diazz subpage, where the aside shared the subpage and the offcanvas shared the root. That bug is filed
in the root [TODO.md](../../TODO.md).

## Product cards

The core prints four wrappers on every listing card whether they have content or not, each with a
fixed height or margin so the cards of a row line up: `.product-variant-characteristics`,
`.product-description`, `.product-price-unit` and `.product-cheapest-price`. No sdwa5 product fills
them, and on 2026-10-06 they took ca. 250 px of empty space per card. The overrides in
`component/product/card/box-standard.html.twig` and `price-unit.html.twig` render each core block into a
variable and print it only when it holds text. The core conditions stay in charge, so a product that
gets a description, variants or a reference price shows the box again. Cards in a row then line up
only as far as their content matches.

## Homepage hero and tiles

The theme styles two homepage sections by CSS class, and the classes live in the database:

| Section | Position | Setting | Effect |
|---|---|---|---|
| Hero image | 0 | `sizingMode: full_width`, class `sdwa5-hero` | the image spans the screen, cropped top and bottom to `clamp(14rem, 42vw, 34rem)` |
| Hero text | 1 | class `sdwa5-hero-text` | caps headline, the paragraph after it as the green subtitle, monospaced stats line, slogan in red |
| Link tiles | 2 | class `sdwa5-tiles` | the tiles become cards, at most three per row with a centred last row, stacked below 768 px, and the last paragraph has no bottom margin so a card ends at its 1.75rem padding. A block `image-text`, a picture beside a text, takes half a row, with the picture above the text below 992 px |

[`tools/shopware/set-homepage-sections.sh`](../../tools/shopware/set-homepage-sections.sh) sets
positions 0 and 2, dry run by default. The crop keeps the point `--sdwa5-hero-focus` (default
`50% 30%`, in `_tokens.scss`, which keeps the banner in the photo whole at 1440 px) in view. **Removing a class or the full-width mode in the admin breaks the
layout**, see [content-cms.md](content-cms.md).

Every section sized full width, the Gallery page's included, loses core's side padding while its
block row keeps the -20 px gutter margins. `_base-elements.scss` zeroes those margins and pulls the
gallery's thumbnail arrows inside their column, because otherwise the page scrolls sideways on phones
and tablets.

## The kicking 5

The 5 of the header logo kicks like the bass drum of a free tekno set. A green 5 lies exactly above the red one and
shows only while it kicks. On the homepage the headline swells by 6 % with it.

- **It kicks for three bars** when the homepage opens, and on every page as long as the mouse rests on the logo. With
  `prefers-reduced-motion` both stand still.
- **The speaker beside the logo** opens and closes a box below the header. In it a visitor changes the pattern of 64
  sixteenths, the tempo from 120 to 250 bpm, the pitch from C0 to C4, the sound and the wave, adds distortion or squeezes
  the kick. It starts with the kick the owner set on 2026-12-29, a deep sine wave on G#0 (26 Hz) at 175 bpm with 15 %
  distortion and 70 % pump.
- **Opening the box turns the sound on**, and the pattern repeats until the button in the box stops it, also while the box
  is closed. Speaker and button are green while there is sound. A browser may hold it back on a page that has just
  loaded, and a phone may take it away for a call. Then both are grey, and the next tap or key brings it back.
- **In a window below 992 px** the box covers half of the page. A link, a click beside the box and the way back close it
  there, and scrolling does not.
- **The sound goes on from page to page.** A new page would end it, and Firefox often keeps the next one silent until a
  click. So `assets/js/stay.js` exchanges the content of the page instead, through the
  [Navigation API](https://developer.mozilla.org/en-US/docs/Web/API/Navigation_API) of the browser, and header, box and
  sound stay. With the sound off every page loads as usual. The browser takes exchanged pages for one document, so the
  script also changes them on the way back, even once the sound is off. It works on a real Android phone (2026-12-30) and
  is not tried on a real iPhone yet.
- **Some pages still load** while the sound is on: the cart, the checkout and the account, which have no speaker, a page
  in another language, and every page in a browser without the Navigation API. The next page with a speaker goes on with
  the sound, and from 992 px on it opens the box again.
- **The tab keeps pattern and faders**, and whether box and sound are on, in `sessionStorage` (`sdwa5-kick`) for these
  pages, only for a visitor who opened the box and only until the tab closes. A visitor who never opens it has nothing
  stored.
- **What `stay.js` needs from Shopware** are the facts about a page that its `<head>` writes into `window`,
  `window.focusHandler`, and three private functions of the menu, `_clearDebounce`, `_closeAllDropdowns` and
  `_setCurrentPage`. When one of them is gone, each page loads as usual. The kick spec shows that before an update goes
  live, because it compares exchanged pages with loaded ones.
- **The parts come with each page** in a `<template>`, and `assets/js/kick.js` puts them into the header. The header is
  one cached answer for all pages and does not know on which one it stands.
- **The browser makes the sound itself**, so no file loads. While it is on, its clock leads the picture, because a timer is
  not exact enough for a rhythm.
- **Flashing.** A roll has more than three kicks a second.
  [WCAG 2.3.1](https://www.w3.org/WAI/WCAG22/Understanding/three-flashes-or-below-threshold.html) allows that only on a
  small area, a quarter of 341 × 256 CSS pixels. The whole logo has 107 × 44, and the swelling headline changes at most two
  thirds of that area, measured at 412, 768 and 1440 px.
- **Moving.** [WCAG 2.2.2](https://www.w3.org/WAI/WCAG22/Understanding/pause-stop-hide.html) asks for a way to stop what
  moves for more than five seconds. Three bars and the kick they land on take 4.5 seconds at 175 bpm, so a tempo below 158
  as the default needs a shorter opening.
- **The headline is as wide as its box**, and the core lets a text scroll that gets wider than its box. `_hero.scss` lets
  the box show what sticks out and cuts it off at the section, so the page does not get wider either.

## Not ported from Chimo Diazz

These parts of `ChimodiazzTheme` are Chimo Diazz content rather than design, so they stayed behind:

- **The anchor navigation.** Chimo Diazz is a one-page site with an empty category tree, and its navbar
  links hard-coded `#booking` and `#kooperation` sections. sdwa5 has nine real categories, which take
  that place in the same styling. The `scroll-margin-top` for the sticky header came along.
- **The booking cards' copy.** Club-Set, Festival-Show and Corporate/Event are CMS content in the Chimo
  Diazz database. The card styling came along and styles the homepage tiles.
- **The booking button in the header.** Its slot holds the donation button.
- **The meta and title fallbacks.** sdwa5 keeps its own SEO settings.
- **Hiding the buy button and the price on product pages.** sdwa5 is a shop.
- **Blanking the footer hotline.** sdwa5 uses the hotline snippets for its Contact column.
- **The vertical rhythm rules** `.cms-section + .cms-section` and `.cms-block + .cms-block`. They would
  break the tiles grid, and sdwa5's CMS blocks carry their own spacing.

The wording of the footer VAT line is a text in the shop's database, see
[shop-config.md](shop-config.md). The theme overrides neither of its snippets, and only its look changed.

## Deploy

The theme is a composer path package. `shopware-html-data/composer.json` requires
`sdwa5/sdwa5-theme` at its exact version, and `composer install` symlinks it into `vendor/` from
`custom/static-plugins/SdWa5Theme`, see [plugins.md](plugins.md). Since SEC-31 the theme ships inside
the shop image. A change needs a version bump in the places the tests compare. Once it is on `main`,
`tools/shopware/update.sh prepare --rebuild` builds it and shows it on the mirror, and `live` deploys it,
see [image.md#updates](image.md#updates). While the theme is still being written,
[`tools/shopware/dev-instance.sh theme`](image.md#mirror) shows it on a running mirror within seconds and without a new
image. The deployment helper runs `plugin:update` for the raised version and compiles the theme synchronously, so
no manual `theme:compile` or FPM reload is left. The deploy marker `<meta name="sdwa5:theme" content="…">`
in every page head shows which version is live. Afterwards `tests/storefront/run.sh` checks the
rendered header, offcanvas and tile layout against the live shop, see the Tests section of the
[README](../../README.md#tests).

The first install on 2026-10 ran on dockware with `composer install`, `plugin:install --activate
SdWa5Theme`, `theme:change … --sync`, `cache:clear` and an FPM reload under the worker lock, followed by
`tools/shopware/set-homepage-sections.sh`. `theme:compile` takes `--active-only`, and `--only-active`
aborts the command.

## Rollback

About one minute. The sections go first, because the Storefront theme would otherwise show the uncropped
4:3 hero across the full width.

```bash
tools/shopware/set-homepage-sections.sh --revert --apply           # from a workstation
flock /run/lock/shopware-worker.lock sh -c 'docker exec shopware bin/console theme:change Storefront --sales-channel 019c36d914f7706bbebf391b033a74d0 --sync && docker exec shopware bin/console cache:clear'
```

The Storefront theme's stored config was never touched, so the old look returns exactly. It holds
primary `#1fe51f`, buy button `#e5231f`, border `#c2c2c2`, text `#595959`, headline `#141414` and the
graffiti banner as logo. The plugin can stay installed.

## Known bug in the dark mode plugin: admin save rejects grey colours

Saving any low-saturation colour under Admin → Themes → edit theme config fails with a false
"SCSS Value … is not valid for type color". It affects every colour under the saturation threshold,
which includes the theme's background, text, headline and border colours.

The cause is that the plugin decorates core's `ScssPhpCompiler` globally (`services.xml`:
`decorates="Shopware\Storefront\Theme\ScssPhpCompiler"`). Shopware's save-time validator
`SCSSValidator::validateTypeColor` compiles a one-line snippet through that decorated service, the
plugin's rewrite adds its `:root` and `@media` blocks to the snippet, and the validator's greedy
unanchored regex then fails. Saturated colours pass, because the plugin skips them. This is not a real
compile problem, because `bin/console theme:compile` succeeds with the same value.

The colours of `SdWa5Theme` come from `theme.json`, so the bug matters only when one is overridden in
the admin. The workaround then is:

1. `bin/console plugin:deactivate DneStorefrontDarkMode` and `cache:clear`
2. save the colour in the admin
3. `bin/console plugin:activate DneStorefrontDarkMode` and `cache:clear`

4.0.0 is the latest version of the plugin, so no upstream fix exists. The bug is worth reporting to the
plugin author, for the global decoration, or to Shopware, for the fragile validator regex.

## What the tests guard

`tests/shopware-theme.bats`:

- every JSON file parses, and the English and German snippets have the same keys
- every `sdwa5.*` snippet a template uses exists in both languages
- the plugin version, the root require, the lock and the meta marker agree
- the views order, the fonts with their licence, and the logo file
- every script a template loads ships, the green 5 has the canvas of the logo, and the pattern of the kick has four bars
- every drawing a rule names ships, is the one its script draws and refers to nothing outside itself
- colour literals only in `_tokens.scss`, equal light and dark token sets, dark blocks with tokens only
- the donation copy, its label, its default URL and `rel` on every external link
- merch shows as a donation in both languages, every donation template keys on price 0 with a list price,
  and the production cost comes from the field the sync script writes
- the VAT wording is untouched, and every override calls `parent()` unless it replaces a block on purpose

`tests/storefront/theme-colours.spec.ts` checks the compiled CSS for core rules with a brand colour as text
colour and no override, and the contrast of every text, see [Colours](#colours-and-the-dark-mode-plugin).

`tests/storefront/look.spec.ts` checks in the browser that drawings and headline font arrive, that the docs get the
frames and that the error page shows the figure.

`tests/storefront/share.spec.ts` asks each kind of page for its share links and presses the entries that need a script, as
a computer, as a phone and without JavaScript.

`tests/storefront/kick.spec.ts` reads the rhythm of the 5 and of the headline on a clock that it moves on itself, works
the box with speaker, faders and buttons, and follows links while the sound is on, as a computer and as a phone. An
exchanged page has to equal the loaded one.

`tests/storefront/layout.spec.ts` measures the header at every width of a phone from 320 px on, with an empty and a filled
cart.

`tests/shopware-homepage-sections.bats` covers the sections script, including that the classes it sets
are the ones `_hero.scss` styles.
