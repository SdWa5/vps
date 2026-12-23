# SdWa5 docs site

Caddy serves the index for [docs.sdwa5.org](https://docs.sdwa5.org/) from
`/opt/docker/docs-site/index.html`. It serves `/dsp/` from the generated pages in
`/opt/docker/docs-src/dsp/docs`. The site's `X-Robots-Tag: noindex, nofollow`
asks crawlers to leave the pages out of search results while the owner decides
whether to index them.

## Source updates

[`docs-deploy.sh`](../monitoring/docs-deploy.sh) pulls the public `SdWa5/dsp`
repository over HTTPS. On the first run it creates a sparse checkout of
`docs/` from `main`. On later runs it fetches `main` and resets the checkout
only when the revision changes. Cron runs as root every five minutes. Manual
runs take the same lock as cron. Treat the checkout as disposable.

```bash
/opt/docker/monitoring/docs-deploy.sh --dry-run
journalctl -t docs-deploy -n 50
```

Local failures send one alert per fault. Remote failures use the monitoring
backoff schedule, with a 900-second grace period for an unreachable remote.
Alert recipients come from the usual [monitoring configuration](monitoring.md).

To add another repository, give it its own checkout under `docs-src/` and
configure its pull job with a separate cron entry, lock and state files. Add a
Caddy route for its generated directory and a relative link in
`docs-site/index.html`.

## Installation

First add a `docs` CNAME for `sdwa5.org` to the
[DNS records](dns.md#change-a-record). Wait for that record to resolve before
enabling the site so Caddy can issue its certificate.

On the VPS as root, update the checkout, prepare the document root and run
the first pull. The ignored `docs-src/` directory grants access to the
`caddy` group while keeping “other” bits clear for the sandbox check.

```bash
cd /opt/docker
git pull --ff-only
install -d -m 0750 -o root -g caddy /opt/docker/docs-src
/opt/docker/monitoring/docs-deploy.sh
runuser -u caddy -- test -r /opt/docker/docs-site/index.html
runuser -u caddy -- test -r /opt/docker/docs-src/dsp/docs/home-rig.html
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

Check HTTPS and the certificate for both `/` and `/dsp/`, the 308 redirect
from `/dsp`, and the robots header. Run a broken-link scan across the HTML,
CSS and routing diagrams, then link the site from the `SdWa5/dsp` README.
