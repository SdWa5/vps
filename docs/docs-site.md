# SdWa5 docs site

Caddy serves [docs.sdwa5.org](https://docs.sdwa5.org/) since 2026-12-23. The index is
`/opt/docker/docs-site/index.html`. The site's `X-Robots-Tag: noindex, nofollow`
asks crawlers to leave the pages out of search results while the owner decides
whether to index them.

| Path                    | Content                           | Source                         |
|-------------------------|-----------------------------------|--------------------------------|
| `/dsp/`                 | the sound system                  | `SdWa5/dsp`, `docs/` on `main` |
| `/sound-reinforcement/` | the handbook as pages and one PDF | `SdWa5/docs`, branch `site`    |

The pages of `SdWa5/dsp` are committed there. The handbook's are built by
[`site.yml`](https://github.com/SdWa5/docs/blob/main/.github/workflows/site.yml)
of `SdWa5/docs` whenever a chapter changes.

The pages of `SdWa5/dsp` are also read from a local checkout, so their links stay
relative. On the site, Caddy redirects the ones that name a Markdown file or
leave `docs/` to GitHub. A link into a folder besides `files/` and `tools/` needs
that folder in the `@repository` matcher of the `Caddyfile`.

Nobody reads the handbook's pages between their build and the site, so Caddy
forbids them every script. They have none.

## Source updates

[`docs-deploy.sh`](../monitoring/docs-deploy.sh) pulls the public repositories in
its list `SOURCES` over HTTPS. On the first run it creates a sparse checkout of
the one folder each source needs. On later runs it fetches the branch and resets
the checkout only when the revision changes, so a branch may also be replaced by
an unrelated commit, as `site` is on every build. Cron runs as root every five
minutes. Manual runs take the same lock as cron. Treat the checkouts as
disposable.

```bash
/opt/docker/monitoring/docs-deploy.sh --dry-run
journalctl -t docs-deploy -n 50
```

Each source has its own alerts, and one that fails does not hold up the others.
Local failures send one alert per fault. Remote failures use the monitoring
backoff schedule, with a 900-second grace period for an unreachable remote.
Alert recipients come from the usual [monitoring configuration](monitoring.md).

To add another repository, add its line to `SOURCES`, a Caddy route for its
folder and a relative link in `docs-site/index.html`.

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
runuser -u caddy -- test -r /opt/docker/docs-site/index.html
runuser -u caddy -- test -r /opt/docker/docs-src/dsp/docs/overview.html
runuser -u caddy -- test -r /opt/docker/docs-src/docs/sound-reinforcement/index.html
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

Check the certificate, the 308 redirect from `/dsp` and the robots header. This
command follows every link of the site and names the broken ones:

```bash
cd "$(mktemp -d)"
LC_ALL=C wget --spider --recursive --level=inf --no-verbose https://docs.sdwa5.org/ 2>&1 | grep -A20 'broken link'
```

`Found no broken links.` counts only with a `Downloaded:` line below it, because `wget` prints it as well
when it does not reach the site.
