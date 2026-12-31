# SdWa5 docs site

The docs are a part of the shop's website, [sdwa5.org/docs/](https://sdwa5.org/docs/), with its menu, footer and
light or dark look. Their texts stay in Git.

| Path below `/docs/` | Content                                                          | Source                         |
|---------------------|------------------------------------------------------------------|--------------------------------|
| `dsp/`              | the sound system                                                 | `SdWa5/dsp`, `docs/` on `main` |
| everything else     | index, search, handbook, build plans, software manuals, statutes | `SdWa5/docs`, branch `web`     |

`DocsController` of the [SdWa5Theme](shopware/theme.md#docs) reads a page from disk and puts the shop's frame around
it, in the language of the address: `/docs/` in English, `/de/docs/` in German. The texts are the same in both. Caddy
serves pictures, downloads and the search index itself, and it answers with the plain page while the shop is away or in
maintenance, so the settings of the rig stay readable at an event. Its rules are the snippet `docs` of the
[`Caddyfile`](../Caddyfile). `docs.sdwa5.org`, the address until December 2026, redirects.

The pages of `SdWa5/dsp` are committed there, so a new rig setting is online
within five minutes. All others are built by
[`site.yml`](https://github.com/SdWa5/docs/blob/main/.github/workflows/site.yml)
of `SdWa5/docs` from the Markdown files of the public repositories. It runs when
`SdWa5/docs` changes, and once a day for the other repositories. This brings a
change of theirs at once:

```bash
gh workflow run site.yml --repo SdWa5/docs
```

GitHub switches the daily run off when a repository sees no activity for 60 days,
and `gh workflow enable site.yml --repo SdWa5/docs` switches it on again.

The pages of `SdWa5/dsp` are also read from a local checkout, so their links stay
relative. On the site, Caddy redirects the ones that name a Markdown file or
leave `docs/` to GitHub, except for the two manuals that have a page here. A link
into a folder besides `files/` and `tools/` needs that folder in the
`@docs_repository` matcher of the `Caddyfile`.

## Search

One search covers the docs, the pages of the shop and its products, from the
button in the header of every page. `SdWa5/docs` builds its index and reads the
pages of the shop from the sitemaps, so a new product or a changed text is found
after the next daily run.

The title and the description of a page weigh most, so they name it in the words
a visitor types. The docs are English, and the German search finds their main
pages by the sentences in `german` of `scripts/site/catalog.mjs`.

## Speaker Simulator 5

[`web.yml`](https://github.com/SdWa5/3d/blob/main/.github/workflows/web.yml) of
`SdWa5/3d` builds the 3D builder at `3d.sdwa5.org` on each change of its code, devices or
scenes and puts it on that repository's branch `web`, which the job below pulls. The
project's PHP runs in the visitor's browser, so this host only serves files and runs the
lobbies. How the page works is in the
[README of `SdWa5/3d`](https://github.com/SdWa5/3d#speaker-simulator-5).

The open and the private lobbies are the container `sim5_lobby`, built from `lobby/` of
`SdWa5/3d`. Caddy passes `/live` on to it. It keeps the walls and the addresses of the
connected visitors in memory only, writes no log about them, and starts empty after a
restart. A private lobby is back as soon as its owner is. Its key comes in a message and
never in an address, so no log of Caddy holds one. A page that somebody looks at asks it
twice a minute how many people are in the open lobby. Without the container the page still
works for one person and says that the lobby does not answer.

`docker-compose.yml` names the commit it is built from. A change of `lobby/`, or a new base
image, needs that commit and the tag raised here, and then on the host:

```bash
cd /opt/docker && git pull --ff-only && docker compose build sim5_lobby && docker compose up -d sim5_lobby
docker inspect --format '{{.State.Health.Status}}' sim5_lobby    # healthy after a minute
```

The checkout in `docs-src/3d` follows the current web commit. Check its size
with `du -sh /opt/docker/docs-src/3d` during maintenance.

The menu of the shop links the page below Hardware ([content-cms.md](shopware/content-cms.md#navigation--cms-pages)), and
so does the tile on its home page.

## Search engines

Search engines may list every page that does not ask them not to. The hall and
home pages of `SdWa5/dsp` do, with a `noindex` that `src/Docs/PageHead.php` writes
there. The shop's `robots.txt` names the sitemap, which `SdWa5/docs` builds. The
German address of a page names the English one as the original, because the text
is the same.

An address stays once search engines know it. A page that moves needs a redirect
in the `Caddyfile`.

## Source updates

[`docs-deploy.sh`](../monitoring/docs-deploy.sh) pulls the public repositories in
its list `SOURCES` over HTTPS. On the first run it creates a sparse checkout of
the one folder each source needs. On later runs it fetches the branch and resets
the checkout only when the revision changes, so a branch may also be replaced by
an unrelated commit, as `web` is on each change. Cron runs as root every five
minutes. Manual runs take the same lock as cron.

Treat the checkouts as disposable. Git keeps the files of replaced builds in
`docs-src/web`, up to 2 MB for each, and `git gc` does not free them. To get the
space back, delete that folder, run the script and restart the shop at once. The
docs are gone until then, because the shop's container still holds the old folder.

```bash
/opt/docker/monitoring/docs-deploy.sh --dry-run
journalctl -t docs-deploy -n 50
```

Each source has its own alerts, and one that fails does not hold up the others.
Local failures send one alert per fault. Remote failures use the monitoring
backoff schedule, with a 900-second grace period for an unreachable remote.
Alert recipients come from the usual [monitoring configuration](monitoring.md).

A new page is an entry in
[`catalog.mjs`](https://github.com/SdWa5/docs/blob/main/scripts/site/catalog.mjs)
of `SdWa5/docs`. Only a repository that brings finished pages, as `SdWa5/dsp`
does, needs a line in `SOURCES` and a Caddy route.

## Installation

These steps set the docs up on a new host, before the shop's container starts there
for the first time. Docker would create the folders it mounts and the first pull
would refuse them.

On the VPS as root, update the checkout, prepare the document root and run
the first pull of every source. The ignored `docs-src/` directory grants access to the
`caddy` group while keeping “other” bits clear for the sandbox check. The container
gets the three folders in it, which everyone may read.

```bash
cd /opt/docker
git pull --ff-only
install -d -m 0750 -o root -g caddy /opt/docker/docs-src
/opt/docker/monitoring/docs-deploy.sh
runuser -u caddy -- test -r /opt/docker/docs-src/dsp/docs/overview.html
runuser -u caddy -- test -r /opt/docker/docs-src/web/public/index.html
runuser -u caddy -- test -r /opt/docker/docs-src/3d/public/index.html
```

Install the [Caddyfile](caddy.md#caddyfile), and the job that pulls every five minutes:

```bash
install -m 644 -o root -g root monitoring/cron.d/docs-deploy /etc/cron.d/docs-deploy
```

`tests/storefront/run.sh --project docs` checks the frame, the menu and the search
([theme.md](shopware/theme.md#what-the-tests-guard)). This command follows every link of the docs and names the broken ones:

```bash
cd "$(mktemp -d)"
LC_ALL=C wget --spider --recursive --no-parent --level=inf --no-verbose https://sdwa5.org/docs/ 2>&1 | grep -A20 'broken link'
```

`Found no broken links.` counts only with a `Downloaded:` line below it, because `wget` prints it as well
when it does not reach the site.
