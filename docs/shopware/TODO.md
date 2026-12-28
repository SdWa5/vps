# Shopware TODO

1. Review the remaining default Shopware email templates. Confirmation and cancellation copy, sender names,
   cancellation subjects and local order times are corrected in EN/DE as documented in
   [content-cms.md](content-cms.md#order-mail-copy-and-verification). Other templates remain to be reviewed.
    1. dont get too fancy (e.g. with corporate or blogging style expressions)
    2. en and de
5. Merch / Products
    1. Make use of variants and other product related shopware features
    2. Add missing product images, remove background / opacity from existing images.
       `tools/shopware/images/shop-images.sh` does the background removal, see [merch.md](merch.md#tools)
    3. Non-binding preorders / interest capture — no native Shopware 6 core feature for this.
       `GET /api/product-notification` → 404 confirms. Options:
        - Contact form (zero effort): link from product/category pages to /Requests-Contact/ — captures interest via
          email, fully manual
        - Plugin (paid): back-in-stock / waitlist plugins on Shopware marketplace (e.g. ACRIS stock notification) —
          adds "notify me" button on out-of-stock products, admin sees subscriber list
    4. Actual preorders — accept binding, paid orders for merch that is not in stock yet, with a
       stated delivery date or window. **The reason is the money, not the feature.** Merch is
       markedly cheaper per piece in bulk, and the association cannot accumulate the capital for a
       bulk order before it has sold anything. A preorder run turns that around, because the
       customers fund the order they are waiting for. That gives the two variants a shared purpose
       and a clear split. 5.3 only counts interest, which sizes the bulk order but pays for nothing.
       This item takes the money up front, which is what actually unlocks the bulk price.
       Check first how far core Shopware carries it. The clearance sale flag, the stock and restock
       time fields and the delivery time of a product are the relevant settings, and a plugin is
       only needed if they are not enough. A run also needs a payment method that takes the money at
       order time and the delivery period in the cart, which are both off
       ([shop-config.md](shop-config.md)). Three decisions belong to this.
        - When the money is taken, at order time or at dispatch. Only "at order time" finances the
          bulk order, so this is the decision the whole item rests on.
        - A minimum quantity below which the run does not happen, and what happens to the money
          then. A refund path has to exist before the first preorder is sold.
        - The legal wording for a binding prepaid sale with a later delivery date, which goes into
          the same AGB pass as item 10. Taking money for goods not yet ordered is the part a
          non-profit should get right on paper.
    5. Print models (`SDWA5-MT-001` SdWa5 Top, `SDWA5-MS-001` SKRAM, `SDWA5-MR-001` rig set, all 1:12) are online.
       The name avoids "Tecnare", which is the maker's trademark. Decided on 2026-10-15:
        - List prices are set, €5,00 for the top and €8,00 for the SKRAM.
        - The rig set `SDWA5-MR-001` holds 5 SKRAM and 3 tops, following Stefan's rule of at least 3 SKRAM and
          2 tops with always more SKRAM than tops. It lists at €45,00 against €19,10 cost and €55,00 for the
          single models. Its image is the rig photo with the upper row of tops erased.
        - The top is orderable since 2026-10-15, at €0 as a donation like the other merch, and print-to-order,
          which means closeout is off and stock stays 0. The SKRAM and the rig set stay closeout until the SKRAM
          licence is answered.
        - Pick-up only at first, at our events and possibly at Egitlweg 6. The shipping method
          `Self Pickup at Event` is the only active shipping method since 2026-10-15 and the default of both
          sales channels. Standard and Express are switched off, not deleted, so shipping comes back by
          activating them. `Payment on Pickup` is the Storefront's default payment method, because the old
          default `Cash on delivery` is inactive and put an error into every cart.

       Open:
        - Whether Egitlweg 6 is a pick-up place.
        - SKRAM licensing. The model is built from Josh Ricci's CAD, and his package states no terms. A mail
          asking him went out through the jwsound.live contact form on 2026-10-15, with a request to
          forward it, and the answer is pending. The same question applies to `meshes/skram.stl`, which
          `SdWa5/3d` keeps out of its repository until then.
        - (proposal) Print the next tops from `self-built-top-2x12` in `SdWa5/3d` instead of `tecnare-m2122`. It is
          our own design and has a model of its own since 0.161.0. Its solid export at 1:12 measures
          41.4 × 80.0 × 43.3 mm, so the product text stays true.
7. SEO — verify the domain `sdwa5.org` in Google Search Console, which needs the association's Google account. The
   TXT record goes next to `sw-domain-hash` in [dnsconfig.js](../../tools/dns/dnsconfig.js). No sitemap has to be
   submitted, because `robots.txt` names those of the shop and of the docs
8. frosh tools system-status
    1. System Health. After the 6.7.17.1 update of 2026-12-24 production shows one warning, as it did after 6.7.16.0,
       `composer-conflicts-repository` with "not configured"
    2. Performance recommendations
9. Content
    1. add images
    2. add "useful links" page
        1. grouped overview
        2. use everything useful from my firefox bookmarks
    3. Artists & Friends
        1. add links to the 6 friends without one
        2. asked in SdWa5 Family Whatsapp group who wants to be featured -> wait for responses
    4. Jami, requested on 2026-11-17, 2026-12-23 and 2026-12-26. The tile on the homepage leads to jami.net until
       this page exists
        1. (proposal) what SdWa5 runs for it ([../jami.md](../jami.md), the public OpenDHT node and the
           always-on peer), how members join with their own Jami app, and the upstream swarm admin contribution. No
           Jami ID or username goes on the page, decided by the owner on 2026-11-17
    5. (proposal) the checkout header shows Shopware's placeholder "Questions regarding your order? 12345-123456789
       Daily from 7:30 am to 10:00 pm", in both languages. Seen on the mirror on 2026-12-24 and 2026-12-26, where the
       template is the same as in 6.7.16.0. The text is the core snippet `header.supportInfo`, so an own snippet with
       the shop's mail address from the footer replaces it, like `footer.serviceHotline`
    6. (proposal) the Music / Mixes page says "More links coming soon." and links only the social channels, seen on
       2026-12-24. Link the mixes and sets themselves, or take the sentence out
10. Apply the legal-page wording fixes from the 2026-07-22 review before editing the live
    Datenschutz, AGB, Impressum and Widerrufsrecht CMS pages. **The review itself lives in Google
    Drive and deliberately not here**, decided 2026-09-13: it is a dated, itemised list of gaps on a
    live Austrian webshop written by its own operator, and in a public repository that is a ready-made
    checklist for anybody minded to send an Abmahnung. Its findings are therefore not restated in this
    file either. One of them is a characterization decision that needs the Obmann or the board rather
    than a wording patch, and that is the item this one waits on (`decision`)
11. **Rehearse the theme rollback on the mirror**. Since SEC-31 the mirror on the production image
    is the preview for theme changes, see [image.md#mirror](image.md#mirror). The rollback from [theme.md](theme.md#rollback)
    was never run live, only the dry run of `set-homepage-sections.sh --revert`, and on 2026-10-06 it was decided not
    to switch the live site back for the test, so the mirror is where to rehearse it
12. **Text wordmark as the header logo**, if the small graffiti logo of the SdWa5Theme does not
    convince. Decided 2026-10-06 to try the graffiti logo first. The wordmark would be "SdWa5" in Space Grotesk in
    `layout_header_logo_image`, which needs no image and stays sharp at every size
13. (proposal) **Labels of the theme settings as snippets**. `theme.json` of SdWa5Theme holds 14 labels, a form that
    Shopware 6.8 removes and that `theme:refresh` warns about at every deploy.
    `bin/console theme:migrate-translations SdWa5Theme --strip` on the mirror writes them into snippet files, which go
    into the theme with a version bump
14. (proposal) **Small versions of the large pictures**. `/Gallery/` transfers 11.0 MB, 10.7 MB of it in 13 pictures of up
    to 2.9 MB, at 1280 px as well as at 390 px width, measured on the mirror on 2026-12-24. All nine media files over
    1 MB have no thumbnail at all, so a phone loads the original. Find out why, presumably a media folder without
    thumbnail sizes, then run `media:generate-thumbnails` on the mirror and measure again. Over a slow line the live
    page took 18 to 34 s on 2026-12-24, longer than the 30 s that a test of `tests/storefront` has. Seen a second time on
    2026-12-25, so it comes before the other proposals. `/Clothing-Merch/` loads the translucent business card as a PNG
    of 7.9 MB, which took 3 to 12 s, and the browser tests took 4.4 minutes on the live site and 1.6 on the mirror
15. (proposal) **Report the readiness check of link entries to Shopware**. `ProductListingReadinessCheck` opens the
    first entry of the main menu whose layout is a product list, the default of a new category. It does so for an entry
    of the type link, too, so a link to another site fails the check and stops a deploy. Seen in 6.7.17.1, and the code
    on `trunk` was the same on 2026-12-24, without a report of it
16. **Take `127.0.0.1` out of `SYMFONY_TRUSTED_PROXIES`** with Shopware 6.7.18.0, whose templates keep the mark of the
    page cache ([shopware#23505](https://github.com/shopware/shopware/pull/23505)). The project `https` of the
    storefront suite has to pass on the mirror without it ([image.md](image.md#proxy-headers))
17. (proposal) **Name the page a word stands for first in the search**. Measured on the live site on 2026-12-25 with 16
    words that each name one page, such as "wiring" and "events": the page came first for 11 of them, and for 14 with
    Pagefind's `termSimilarity` at 5. "wiring" starts with the chapter on wireless microphones today, because both words
    begin alike. The tag `pagefind-config` has no attribute for it, but a module script after it in the header of
    SdWa5Theme can call
    `PagefindComponents.configureInstance('default', { ranking: { termSimilarity: 5 } })`, tried in a browser
19. **Flyers of all past parties in the gallery**, asked for by the owner on 2026-12-25. `/Gallery/` shows 11 pictures
    today.
    1. Collect the flyers with name and date of each party in one folder of the media library, and list the parties
       that have none. Some flyers are only in chats on the owner's phone, and the owner looks for them there
    2. Check each flyer before it goes up: who drew it, and whether it shows a private address or a phone number
    3. Item 14 comes first, because the page loads 11 MB already. New pictures need their small versions
    4. Newest first, with name and date of the party as description, in both languages.
       `tools/shopware/upload-media.sh` uploads them into the folder "Flyer" and prints their ids
20. (decision) **Event calendar that shows past events**, an idea of the owner of 2026-12-25. Whether it comes, and in
    which form. The simplest one is a list by year on the Events pages with date, name and flyer. It needs no extension
    and uses the collection of item 19. A calendar with months pays off once dates ahead are announced, and the Events
    pages announce none today. Also open is whether the place is named. An entry links to the page of the docs with rig
    and measurements where there is one. The entry of SdWa5 in the free tekno calendar of
    [jiripetrak.cz](https://www.jiripetrak.cz/cs/sdwa5-3348/) lists six past events, seen on 2026-12-28
21. **Homepage**, asked for by the owner on 2026-12-26
    1. Later the philosophy of SdWa5 as one more tile, in the owner's words
    2. (proposal) a flatter picture on top, `clamp(12rem, 42vw, 20rem)` in `_hero.scss` of SdWa5Theme. The first row of
       tiles then ends at 957 px instead of 1181 px on a window 1440 px wide, so a full HD screen shows it without
       scrolling. For the next release of the theme
23. **The 5 of the header logo kicks on the homepage**, like the drum of a free tekno set, an idea of the owner of
    2026-12-27
    1. Drafted on 2026-12-28 on a copy of the homepage. A picture of 2.7 KB holds the 5 in green with its dark rim and
       lies above the logo on the same canvas. It jumps up at each kick and falls off until the next one. The pattern is
       a list of 64 sixteenths, so it also holds what a free tekno kick does beside the straight beat: a double kick, an
       early kick, a beat left out and a roll at the end of the fourth bar
    2. Decided by the owner on 2026-12-28: it kicks for three bars when the page opens and again under the pointer. The
       headline swells with each kick and keeps its colours. A speaker beside the logo turns on the sound. Then the
       visitor can change pattern, tempo, pitch, sound and waveform, add distortion or squeeze the kick, and the pattern
       repeats until the speaker is clicked again
    3. It opens with 175 bpm, G#0 (26 Hz) and a square wave, as the owner set it on 2026-12-28. The tempo goes from 120
       to 250 bpm and the pitch from C0 to C4
    4. A roll has more than 3 pulses a second. [WCAG 2.3.1](https://www.w3.org/WAI/WCAG22/Understanding/three-flashes-or-below-threshold.html)
       allows that only on a small area, a quarter of 341 × 256 CSS pixels. The whole logo has 107 × 44, and the headline
       that swells by 6 % changes at most two thirds of that area, measured at 412, 768 and 1440 px
    5. [WCAG 2.2.2](https://www.w3.org/WAI/WCAG22/Understanding/pause-stop-hide.html) asks for a way to stop what moves
       for more than 5 seconds. Three bars with the kick they land on take 4.5 seconds at 175 bpm, so a tempo below 158
       needs a shorter opening. The 5 and the headline stand still with `prefers-reduced-motion`
    6. Later, asked for by the owner on 2026-12-28: "go live" plays a visitor's kick for others, and "listen to others
       currently playing" shows who plays and joins in. (proposal) Only the settings travel, and each browser makes the
       sound itself. The list names tempo and note instead of a text a visitor types, so nobody has to moderate it. The
       shop's image holds the [Mercure](https://frankenphp.dev/docs/mercure/) hub of FrankenPHP, which can pass the
       settings on and is not turned on yet
    7. Later, maybe, an idea of the owner of 2026-12-28: under the pointer the drawing in the middle of the round emblem
       turns into a play button, and a click opens the step sequencer, as the speaker beside the logo does. (proposal)
       Only the stamp on the homepage does it, because the footer shows the emblem on pages without a sequencer. The
       stamp is a background of a `::before` and has to become a button with a name, which also works with the keyboard.
       A touch screen has no pointer, so the play button has to show there from the start
24. **Share bar with Jami first**, asked for by the owner on 2026-12-27. Jami takes the place of Telegram, maybe Instagram
    joins, and the rest goes behind an expandable "More"
    1. No app of Jami opens a link that shares a text, read in their source on 2026-12-28. `jami:` finds a contact on
       Android and on a computer, and the iPhone app takes no link. Both phone apps stand in the share sheet of the phone
       (`navigator.share`). It is also the only way to Instagram, which documents no share link for web pages. On a
       computer the link has to be copied
    2. Draft it on the mirror for the bar and the row, then release it with the theme
    3. (proposal) Its links miss the contrast of WCAG AA over the homepage picture. They reach 4.44 to 4.47:1 in the light
       mode, measured on 2026-12-27 at 1024 px, and small text needs 4.5:1. The bar is half transparent. A less
       transparent `share-bg` in `_tokens.scss` settles it
    4. **Entries of their own for Instagram, maybe Snapchat and Facebook**, asked for by the owner on 2026-12-28 for later.
       All of them fit behind "More" without a script of these companies
       - Snapchat documents a plain link for its website, `https://www.snapchat.com/share?link=` and the encoded address
       - Facebook documents a link only with an app ID. `https://www.facebook.com/sharer/sharer.php?u=` led to its share
         page without one on 2026-12-28
       - Instagram has no link. On a phone the share sheet reaches it, and on a computer an entry can only copy the
         address and open Instagram
25. **The shop on a phone**
    1. (proposal) The open menu carries the core's title "Categories" and leads back with "Show all categories", words of
       a shop. "Menu" would fit a website whose entries are pages
    2. The header breaks into two rows, 104 px high instead of 64 px. The homepage does so from 320 to 355 px and from 380
       to 383 px, the same in Chromium, WebKit and Firefox, measured on 2026-12-28 with SdWa5Theme 1.6.0. The shop pages do
       so at 360 and 390 px as well, because account and cart stand beside search and donation button there, measured on
       2026-12-27
26. (proposal) **A test image never takes the place of the rollback image**. `prune_shop_images` in `tools/shopware/lib.sh`
    keeps the two last tags by `sort -V`, and a tag that begins with a letter, such as `round-logo`, sorts behind every
    version. So `update.sh live` would remove the previous release from the workstation and keep the test image. Seen on
    2026-12-28 and avoided by removing the test image first. Count only tags that begin with a digit, with a case in
    `tests/shopware-update.bats`
