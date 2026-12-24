# Shop configuration

## Shop identity

- Display name: Scheiß die Wand an 5 (SdWa5)
- Legal name: Musikverein Schmeiß die Wand an 5
- Address: Egitlweg 6, 5322 Hof bei Salzburg, Österreich (since 2026-09-14)
- ZVR: 1115343752
- The storefront Impressum, Datenschutz, AGB and Widerrufsrecht pages live in the Shopware database, not here.
  The AGB still name Ostermiething as the place of jurisdiction, and that is correct until the
  seat moves: the registered Sitz is still Ostermiething and only the postal address changed.
  See the parent repo's
  [`docs/organization.md`](https://github.com/SdWa5/docs/blob/main/docs/organization.md).
- Email: info@sdwa5.org is the main contact on every page. shop@sdwa5.org is only for orders: the order mails come
  from it and the Widerrufsrecht page names it
- Language: English primary, German enabled in storefront SC
- Single domain sdwa5.org with language switcher (no separate de.sdwa5.org)

## Changing the postal address

Five places in the live shop hold it and none of them is in this repository: the Impressum,
Datenschutz, AGB and Widerrufsrecht CMS pages, and `core.basicInformation.address`.
The four document templates hold the sender block invoices carry.

[`tools/shopware/set-address.sh`](../../tools/shopware/set-address.sh) rolls a change
through all of them. It is **dry-run by default** and a human starts it, because writes against the
live shop are production mutations and Claude Code's auto-mode classifier blocks them.

```bash
tools/shopware/set-address.sh            # what would change
tools/shopware/set-address.sh --apply    # write it
docker exec shopware bin/console cache:pool:clear cache.http   # on the VPS, afterwards
```

Every target is read first and skipped when it already carries the new value, so a second run is a
no-op and a half-finished run can simply be repeated. Slot and language ids are pinned in the script
and were read on 2026-09-14, the Widerrufsrecht slot on 2026-12-24; rebuilding a page means
re-reading them.

The **place of jurisdiction** is deliberately untouched. It follows the Sitz, not the postal
address, and the registered Sitz is still Ostermiething. The Impressum gives the Sitz and the
Zustellanschrift in lines of their own
([`impressum-address-label.json`](../../tools/shopware/slot-edits/impressum-address-label.json)),
because § 25 of the Mediengesetz asks for the Sitz. When the Sitz moves, that line and the
jurisdiction clause have to follow.

Measured on 2026-09-14, before the first run: all four document templates still carried Shopware's
stock `companyName: "Example Company"` with an empty `companyAddress`. The shop has **zero orders and
zero generated documents**, so nothing wrong was ever printed, but the first invoice would have
carried it. The script fixes that in the same pass.

## Languages & domains

Two languages on the Storefront Sales Channel, subpath domain structure (set up 2026-07):

| Domain                 | Language | Snippet set   | Currency | Units  |
|------------------------|----------|---------------|----------|--------|
| `https://sdwa5.org`    | English (default) | BASE en-GB | Euro | Metric |
| `https://sdwa5.org/de` | Deutsch  | BASE de-DE    | Euro     | Metric |

- Built-in language switcher in storefront header: purely **URL-based** (no cookie), toggles
  `sdwa5.org` ↔ `sdwa5.org/de`
- Hreflang: "Localisation according to language" → plain `de`/`en` tags (not `en-GB` etc.), because the
  channel serves multiple countries (DE, AT, GR, UK, IE, IS) under one English domain — region codes
  would be inaccurate
- Browser-language auto-redirect: done at **Caddy level**, not in Shopware (no solid free plugin exists;
  paid options are all subscription). German-language browsers hitting `/` get a one-time 302 to `/de`;
  a `lang_redirect` cookie marks "already redirected", so a manual switch back to English sticks. The
  redirect is answered by Caddy directly and never reaches Shopware, so it can't poison the HTTP cache.
  Config + test commands: see [caddy.md](../caddy.md)
- `en_US`: deliberately **not** configured. US browsers send `Accept-Language: en-US`, don't match the
  `^de` redirect, and land on the English root anyway; hreflang `en` covers US searchers. Activating
  en_US (inheriting en_GB) would add a third domain and snippet maintenance for zero gain — revisit only
  if US-specific content or USD pricing is ever wanted
- `http://` domain entries were removed from the Sales Channel; Caddy redirects http→https itself

## SMTP

- Host: smtp-relay.gmail.com:587, STARTTLS, the Workspace relay described in
  [monitoring.md](../monitoring.md)
- Auth: none; the relay admits the host by its IP address. Set in the Shopware admin under Settings,
  System, Mailer
- Sender: shop@sdwa5.org / "Scheiß die Wand an 5"

## Tax / Payment / Shipping

- Tax: Kleinunternehmer §6 Abs. 1 Z 27 UStG — no VAT on any product or invoice
- Payment: `Payment on Pickup` is the only active method since 2026-12-24. `Paid in advance` is switched off, not
  deleted
- Shipping: `Self Pickup at Event` is the only active method since 2026-10-15
- Price note: the texts `footer.includeVatTextPage` and `general.grossTaxInformation` say that there is no VAT and
  no shipping cost. They show in the footer, on product and category pages and in the cart
- Cart: `core.cart.showDeliveryTime` is off, so no line shows a delivery period
- Payment, price note and cart are set by `tools/shopware/sync/pickup-only.json`, see
  [content-cms.md](content-cms.md#records-and-fields). They follow when shipping comes back
- All items distributed as voluntary donations, no commercial sale. The [payment and shipping
  page](content-cms.md#legal-pages) tells visitors the same, so it follows when a method changes
