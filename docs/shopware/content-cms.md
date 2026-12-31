# Content & CMS

## CMS slot types

- `text` — richtext, goes through HTML sanitizer (strips iframes, scripts)
- `html` — raw HTML via `|raw`, **no sanitizer** — use for iframes/embeds
- `visibility: {"mobile": true, "tablet": true, "desktop": true}` required on blocks or they won't render
- New blocks created via API default `visibility: null` — must be patched explicitly
- Sanitizer allows `class` attribute on `table`/`div` (verified 2026-07-02, PATCH via Admin API then
  render-check on storefront) — Bootstrap utility classes below work in `text` slots, no need to fall
  back to `html` slots just to style a table.

## CMS table styling convention

Tables inside `text` slots (e.g. Hardware page spec tables) use the theme's existing Bootstrap table
CSS — no custom CSS needed:

```html

<div class="table-responsive">
    <table class="table table-bordered table-striped">...</table>
</div>
```

- `table-responsive` wrapper: horizontal scroll on narrow viewports instead of overflow/squash.
- `table table-bordered table-striped`: cell borders + row striping (theme ships full Bootstrap
  table CSS already; a bare `<table>` with no class renders borderless with browser-default zero
  cell padding).
- **Units go in the column header, not repeated in every cell** — e.g. `<th>Freq Range (Hz)</th>`
  with cell values `38–200`, not `<td>38–200 Hz</td>` repeated per row. Applies to any column where
  every cell shares the same unit.
- **Equipment identity: separate `Model` + `Brand` columns**, not combined free text (e.g. not
  `<td>Pioneer XDJ-RR</td>`). Column order is `Model` then `Brand` (matches the original
  Enclosures/Amplifiers tables — kept consistent across Hardware page, 2026-07-02 rework).

## Editing text slots

Text in a `text` slot is changed with `tools/shopware/edit-slots.sh` and an edits file, rather than by
hand-written PATCH calls. Each edit names the slot, the language, the exact old text and the new text. The old
text has to occur exactly once, and every edit is checked before the first write, so a typo leaves the page
untouched. A slot's config is one JSON column, so the script writes the whole config back with only the content
string changed. The edits that were run stay in `tools/shopware/slot-edits/` as a record and as examples. An edit
whose old text should not be published runs from a file outside this public repository. An empty `new` removes the
old text.

```bash
tools/shopware/edit-slots.sh tools/shopware/slot-edits/hardware-m2122.json            # what would change
tools/shopware/edit-slots.sh tools/shopware/slot-edits/hardware-m2122.json --apply    # write it
```

The same tool edits mail templates. An edit with `"target": "mail-template"` names the template id in
`template` and the field in `field`, `contentHtml`, `contentPlain`, `subject` or `senderName`, instead of a slot. All edits to one
template and language go out in one PATCH under that language. An insertion keeps its anchor in the new text,
and the tool counts it as current once the new text is there, so a second run does not insert it twice.
`order-mail-donation.json` adds the voluntary donation note to the order confirmation mail in English and
German, wrapped in a Twig condition that prints it only when the order holds a donation item.

```bash
tools/shopware/edit-slots.sh tools/shopware/slot-edits/order-mail-donation.json --apply
```

### Order mail copy and verification

`order-mail-copy.json` corrects the confirmation and cancellation templates in EN and DE, in HTML and
plain text. Both use the sender name SdWa5 and a single greeting. Confirmation mails show payment
instructions only when `order.amountTotal > 0`; a free order keeps the donation-at-pickup note without
asking for payment or offering an additional payment. Cancellation subjects name the cancellation and
order number, and the body names SdWa5. Both templates format order dates in `Europe/Vienna` explicitly,
so an event rendered with a UTC context still shows local time, including daylight saving time.

```bash
tools/shopware/edit-slots.sh tools/shopware/slot-edits/order-mail-copy.json
tools/shopware/edit-slots.sh tools/shopware/slot-edits/order-mail-copy.json --apply
tools/shopware/check-order-mail.sh ORDER_ID
```

The last command only renders. It does not send mail or modify an order. It checks the persisted templates
in strict mode against the selected order, checks both payment branches with synthetic totals, and checks
winter and summer time conversion. It requires the same API credentials as the editing tool. Its synthetic
checks use the no-send build endpoint provided by the project's pinned Shopware 6.7.

On 2026-10-15 guest test order 10000 contained two top models at a payable total of €0 and a suggested
donation of €10. The guest checkout completed, the owner confirmed receipt of the confirmation and
cancellation emails, and the order state was verified as cancelled. The copy corrections above were then
verified with strict no-send previews in both languages and formats, including the same 09:15 local order
time while the input context used UTC. Inbox delivery of another corrected email has not been checked.

Slot ids come from a read-only search on `cms-slot-translation`, filtered by a word of the old text. Mail
template ids come from one on `mail-template-translation`.
`set-address.sh` predates the tool and keeps its own slot logic, because it also writes the system config and
the document templates.

### Links in the texts

A link to a page of the shop is written as `124c71d524604ccbad6042edce3ac799/navigation/<category id>#`. Shopware
turns it into the address in the visitor's language, in CMS texts and in snippets. A plain path such as `/Events/`
always leads to the English page, so the German texts carry none.

### Pictures in the texts

A picture goes into the media library first. `upload-media.sh` prints its id, and a text names it as
`124c71d524604ccbad6042edce3ac799/mediaId/<media id>#`, which Shopware turns into its address. A picture whose file
name the library holds is not uploaded again, so a changed picture needs a new name.

```bash
tools/shopware/upload-media.sh "CMS Media" tools/shopware/sync/sdwa5-hardware-skram.webp            # what is missing
tools/shopware/upload-media.sh "CMS Media" tools/shopware/sync/sdwa5-hardware-skram.webp --apply    # upload it
```

A cabinet on the Hardware page shows the two pictures of its page in the docs,
`/docs/build-plans/<cabinet>/preview-closed.webp` and `preview-closed-light.webp`, so a new render appears there with
the next build of the docs.

A picture that comes on a dark and on a light ground stands twice in the text, with the class `dark-only` and with
`light-only`. The theme shows the one that fits the mode, and with `loading="lazy"` the browser loads no other.

## Records and fields

Everything that is no text in a slot, such as a menu entry, a tile, a snippet or the title of a page for search
engines, is written with `tools/shopware/sync.sh`. Its file is the body of Shopware's sync API with the ids of the
records, so a second run changes nothing and a new id creates the record. The files that were run stay in
`tools/shopware/sync/`. A value stands in only one of them, so a change goes into the file that has it.

```bash
tools/shopware/sync.sh tools/shopware/sync/docs-and-search.json            # what would change
tools/shopware/sync.sh tools/shopware/sync/docs-and-search.json --apply    # write it
```

`--undo OLD.json` also saves what the shop holds before the write, as a file for the same script that takes the change
back. Records the change created are deleted by it. It is the only copy of the old values, so it is never overwritten.

```bash
tools/shopware/sync.sh FILE.json --undo OLD.json --apply    # write it and keep the way back
tools/shopware/sync.sh OLD.json --apply                     # take it back
```

The title and description of a page for search engines are `metaTitle` and `metaDescription` of its category. Those
of the homepage are `homeMetaTitle` and `homeMetaDescription` of the sales channel. A new page needs both in both
languages.

The category indexer writes the addresses of the pages. A page that has only `/de/navigation/<id>` in German gets
its address when it is saved again, or for all pages at once:

```bash
source tools/shopware/lib.sh
sw_auth
sw_api POST /_action/indexing/category.indexer '{"offset":0}'
```

## Navigation & CMS pages

Main nav root: "SdWa5" category (homepage → Homepage CMS page)

Top-level order (Clothing & Merch deliberately **last** — non-commercial intent):

| Category           | URL                      | CMS page                                                  |
|--------------------|--------------------------|-----------------------------------------------------------|
| About SdWa5        | /About-SdWa5/            | About SdWa5                                               |
| ↳ Membership       | /About-SdWa5/Membership/ | Membership info + contact form (bilingual)                |
| ↳ Statutes         | /docs/association/statutes/ | none, a link into the docs                             |
| Docs               | /docs/                   | none, a link to the [docs](../docs-site.md)               |
| ↳ All docs, the sections of their index | /docs/… | none, links into the docs                             |
| Hardware           | /Hardware/               | Speakers, amps, DSP, DJ gear, lighting (bilingual)        |
| ↳ Speaker Simulator 5 | https://3d.sdwa5.org/ | none, a link to the [3D builder](../docs-site.md#speaker-simulator-5) |
| ↳ Speaker plans, Enclosure types | /docs/build-plans/… | none, links into the docs             |
| Events             | /Events/                 | Events, with a link to the free tekno calendar of Jiří Petrák (bilingual) |
| ↳ Event Inquiry    | /Events/Event-Inquiry/   | Contact form + what-to-include checklist (bilingual)      |
| Music / Mixes      | /Music-Mixes/            | SoundCloud embed (click-to-load facade, consent-gated) + Genre Overview + yt-dlp link (biling.) |
| ↳ Artists & Friends | /Music-Mixes/Artists-Friends/ | DJs (MEQ1) + 13 Friends in alphabetical order, each with links to their pages where known (bilingual) |
| Gallery            | /Gallery/                | Galerie (11 Flyer images, image-gallery block)            |
| Requests & Contact | /Requests-Contact/       | Booking & Contact                                         |
| Clothing & Merch   | /Clothing-Merch/         | → Clothing, Stickers, Accessories, Buttons (last)         |

The order and the place of an entry are data in
[`tools/shopware/sync/main-menu.json`](../../tools/shopware/sync/main-menu.json), a chain of `afterCategoryId`. The
file also turns off the core's entry "Home", because the logo leads there. The address of a page follows its place, and
Shopware redirects the old one. In English the eight entries fill the row at 992 px, its narrowest width, but for 13 px.

CMS page names carry no "page" suffix (renamed "Music / Mixes page" → "Music / Mixes", "Booking & Contact page" →
"Booking & Contact"). Homepage has link tiles: Docs & Build Plans, Speaker Simulator 5, Jami, XDJ-RR Modding, About,
Events, Merch, Music / Mixes and Hardware. Their order is the position of their blocks in
[`tools/shopware/sync/docs-and-search.json`](../../tools/shopware/sync/docs-and-search.json). The first two are the
core's block `image-text`, a picture beside a text, and [the theme](theme.md#homepage-hero-and-tiles) gives each of them
half a row. The alternative texts of their pictures stand in the same file.

"Docs" is a category of the type link, which cannot open by itself on a desktop, because the pointer opens its flyout
and a flyout names its own category only for pages. So "All docs" leads to the index. The other entries cover the
sections of the index in its order, with the handbook and the acoustics page for "Learn", and
`tests/storefront/run.sh --project docs` fails when a section has no entry or the order differs. The links are data
in [`tools/shopware/sync/docs-and-search.json`](../../tools/shopware/sync/docs-and-search.json). "Docs" names a page
layout although it shows none, because the readiness check of a [deploy](image.md#deploy) opens the first entry of
the main menu whose layout is a product list, the default of a new category.

**The Hardware page is an overview, and every fact has one home.** It names what the system consists of and how many
of each there are. Settings, delays, gains, routing and what drives what change with an event, so they stand only in
the [docs](https://sdwa5.org/docs/dsp/stack.html), which the page links. Its texts are in
[`tools/shopware/sync/hardware.json`](../../tools/shopware/sync/hardware.json).

**The power of the system is a sum of that page.** The speakers add up to 37 kW RMS from the number and the power of
each enclosure. The amplifiers add up to 66 kW from the RMS power that sellers state at 2 Ω, where the TIP10000q takes
the figure of the FP10000Q. The M60D and the spare EP4000 are not in that sum. The figures stand on the homepage, on
About SdWa5, on the Hardware page and in two descriptions for search engines, in both languages. A new speaker or
amplifier changes them in
[`tools/shopware/slot-edits/power-figures.json`](../../tools/shopware/slot-edits/power-figures.json) and the two files
in `tools/shopware/sync/`.

**The homepage sections carry the classes the theme styles, and they have to stay.** The hero image section
(position 0) is `full_width` with the class `sdwa5-hero`, the hero text section (position 1) has
`sdwa5-hero-text`, and the tiles section (position 2) has `sdwa5-tiles`. Without them the hero is no longer
cropped and the tiles lose their card grid. A rebuilt homepage needs them set again, and its new section ids
pinned in `tools/shopware/set-homepage-sections.sh`. See [theme.md](theme.md#homepage-hero-and-tiles).

### Form pages (Event Inquiry / Membership)

Each page = compact text block (form-critical info only) + Shopware native `form` block (`type: contact`, posts to
`/form/contact`). Crosslinked from Events, About SdWa5, and Requests & Contact slots (EN+DE).

- Both forms send to info@sdwa5.org, set with [`form-receivers.json`](../../tools/shopware/sync/form-receivers.json).
  A form without a receiver sends to `core.basicInformation.email`, which is shop@sdwa5.org.
- Form slot config must carry full `{type, mailReceiver, confirmationText}` — if you pass partial `config` via
  `translations`, it **overwrites** the base config and drops `type: contact`, leaving an empty/broken form. Set the
  full config in both the base `config` and each language translation.
- Native contact-form element has **no field for instructional text inside the form** — only fixed fields + post-submit
  `confirmationText`. Injecting text into the form body would require overriding `cms-element-form.html.twig` or
  `contact.*` snippets, both site-wide (affects Requests & Contact too) = core change, avoided. Instructional text kept
  as a minimal CMS text block above the form instead.

## Legal pages

"Rechtliches" is the sales channel's **Footer service navigation** root (`serviceCategoryId`) —
renders as a flat link row in the footer-bottom bar, not a footer column. Old `/Rechtliches/*/`
URLs 301-redirect to the new ones (Shopware kept the superseded SEO URLs as redirects).
System configs wired: imprintPage, privacyPage, tosPage, revocationPage, shippingPaymentInfoPage,
contactPage. **2026-07-20:** removed SC-scoped `{"_value": uuid}`-corrupted duplicate rows of these
(from the 2026-06-29 footer-nav write) that caused `/page/cms/Array` links — storefront now uses the
correct bare-UUID null-scope defaults. See [cookie-consent.md](cookie-consent.md).

| Page               | URL              | Content                                                       |
|--------------------|------------------|---------------------------------------------------------------|
| Impressum          | /Impressum/      | §5 ECG — name, Sitz, address, ZVR, purpose, Kleinunternehmer  |
| Datenschutz        | /Datenschutz/    | DSGVO — Art. 6, rights Art. 15–22, DSB contact, BAO retention |
| AGB                | /AGB/            | Bilingual — German AGB + English T&C, donation model, no VAT  |
| Widerrufsrecht     | /Widerrufsrecht/ | §11 FAGG Widerrufsbelehrung + Muster-Formular                 |
| Payment / Shipping | see below        | Voluntary donation, pickup at events                          |

The payment and shipping page has no address of its own and no entry in the navigation. It opens from the link
"shipping costs" in the footer, as `/page/cms/<id>` with the id in `shippingPaymentInfoPage`. Its text is slot
`019c36d78f2871c7bae74d2fc42d55f1`, German in the German translation and bilingual in the English one.

## Footer

- **Footer navigation** (`footerCategoryId`, rendered as columns): **Explore** (Speaker Simulator 5, Docs, Build plans,
  Handbook, Vault vault.sdwa5.org, ERP erp.sdwa5.org), **Follow Us** (YouTube, Instagram, Facebook). The names, the
  addresses and the order of the first one are in
  [`tools/shopware/sync/footer.json`](../../tools/shopware/sync/footer.json). Each column takes a third of the width
  beside the contact column, so one more would start a second row
- **Footer service navigation** (`serviceCategoryId`, rendered as a flat bottom-bar link row):
  Rechtliches — Impressum, Datenschutz, AGB, Widerrufsrecht
- **Contact column**: info@sdwa5.org + link to /Requests-Contact/, in German to /de/Booking-Kontakt/ (via
  `footer.serviceHotline*` snippets — default "Service hotline" block repurposed)

`tools/shopware/footer-link.sh` adds an external link to the end of a column. It shows what it would do until it gets
`--apply`:

```bash
tools/shopware/footer-link.sh Explore ERP https://erp.sdwa5.org            # what would change
tools/shopware/footer-link.sh Explore ERP https://erp.sdwa5.org --apply    # write it
```
