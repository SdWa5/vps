# SdWa5 docs site

Caddy serves [docs.sdwa5.org](https://docs.sdwa5.org/) as static files since 2026-12-23.

| Path            | Content                                                                    | Source                         |
|-----------------|----------------------------------------------------------------------------|--------------------------------|
| `/dsp/`         | the sound system                                                           | `SdWa5/dsp`, `docs/` on `main` |
| everything else | index, search, handbook, build plans, software manuals, statutes, 404 page | `SdWa5/docs`, branch `web`     |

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
`@repository` matcher of the `Caddyfile`.

Nobody reads the built pages before they are online, so their
`Content-Security-Policy` lets them load nothing from elsewhere and run no inline
script. The pages below `/dsp/` have inline scripts and get no policy.

## Search engines

Search engines may list every page that does not ask them not to. The hall and
home pages of `SdWa5/dsp` do, with a `noindex` that `src/Docs/PageHead.php` writes
there. `robots.txt` names the sitemap, and `SdWa5/docs` builds both.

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
space back, delete that folder and run the script at once, because the site is
gone until it is done.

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

These steps set the site up on a new host. Its name has to resolve to that host
first ([DNS records](dns.md#change-a-record)), so Caddy can get a certificate.

On the VPS as root, update the checkout, prepare the document root and run
the first pull of every source. The ignored `docs-src/` directory grants access to the
`caddy` group while keeping “other” bits clear for the sandbox check.

```bash
cd /opt/docker
git pull --ff-only
install -d -m 0750 -o root -g caddy /opt/docker/docs-src
/opt/docker/monitoring/docs-deploy.sh
runuser -u caddy -- test -r /opt/docker/docs-src/dsp/docs/overview.html
runuser -u caddy -- test -r /opt/docker/docs-src/web/public/index.html
```

Validate as the service user so the new access log has the correct owner.
Install the config before reloading because `/etc/caddy/Caddyfile` is a copy.
See [Caddy](caddy.md#caddyfile).

```bash
runuser -u caddy -- caddy validate --adapter caddyfile --config /opt/docker/Caddyfile
install -m 644 -o root -g root /opt/docker/Caddyfile /etc/caddy/Caddyfile
systemctl reload caddy
install -m 644 -o root -g root monitoring/cron.d/docs-deploy /etc/cron.d/docs-deploy
```

Check the certificate, the 308 redirect from `/dsp`, the search and that an
unknown address answers 404 with the site's own page. This command follows every
link of the site and names the broken ones:

```bash
cd "$(mktemp -d)"
LC_ALL=C wget --spider --recursive --level=inf --no-verbose https://docs.sdwa5.org/ 2>&1 | grep -A20 'broken link'
```

`Found no broken links.` counts only with a `Downloaded:` line below it, because `wget` prints it as well
when it does not reach the site.
