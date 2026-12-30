# Caddy

Reverse proxy handling TLS termination for all public-facing services.

- Systemd service (NOT in Docker): `systemctl status caddy`
- Config: `/etc/caddy/Caddyfile`
- TLS: Let's Encrypt automatic, email `ripper@sdwa5.org`, ZeroSSL over ACME as fallback
- Package: `caddy` from the official Caddy apt repository, 2.11.7 since 2026-10-15

## Package and updates

Caddy comes from the official repository at `dl.cloudsmith.io/public/caddy/stable`, not from
Debian. Debian 12 ships 2.6.2-5, built in April 2023 with Go 1.19.8 and never rebuilt, so it lacks
the Go HTTP/2 fixes since then (Rapid Reset, CVE-2023-39325, and the CONTINUATION flood,
CVE-2023-45288). Debian's release notes give Go packages only limited security support.

The key is stored armored as `/usr/share/keyrings/caddy-stable-archive-keyring.asc`, because the
host has no `gpg` to dearmor it. `/etc/apt/sources.list.d/caddy-stable.list` is the upstream
`debian.deb.txt` with its `signed-by` path pointed at that file.

```bash
k=/usr/share/keyrings/caddy-stable-archive-keyring.asc
curl -1sLf https://dl.cloudsmith.io/public/caddy/stable/gpg.key > $k
curl -1sLf https://dl.cloudsmith.io/public/caddy/stable/debian.deb.txt \
  | sed "s#/usr/share/keyrings/caddy-stable-archive-keyring.gpg#$k#" \
  > /etc/apt/sources.list.d/caddy-stable.list
apt-get update
apt-get install -o Dpkg::Options::=--force-confold caddy
```

`--force-confold` keeps the deployed `/etc/caddy/Caddyfile`, which the package lists as a conffile.
Unattended upgrades cover only Debian origins, so a new Caddy release is installed by hand with
`apt-get install caddy`. The upgrade restarts Caddy, which took ca. 5 seconds on 2026-10-15.

**Before an upgrade, check the shops against the new binary.** 2.11 sends the upstream address as
`Host` to an HTTPS upstream, where 2.6.2 passed the client's `Host` through. Shopware picks its
sales channel by `Host`, so both shops answered `400 Sales Channel Not Found` for ca. 45 seconds on
2026-10-15 until the rollback. Both shop blocks now set `header_up Host {host}`. A test instance on
another port does not catch this, because the port in `Host` fails the sales channel lookup on
every version.

Rollback to Debian's package:

```bash
rm /etc/apt/sources.list.d/caddy-stable.list
apt-get update
apt-get download caddy=2.6.2-5
apt-get install --allow-downgrades -o Dpkg::Options::=--force-confold ./caddy_2.6.2-5_amd64.deb
```

## Routing

| Domain                    | Upstream            | Notes                              |
|---------------------------|---------------------|------------------------------------|
| sdwa5.org                 | http://127.0.0.1:8001 | `lb_try_duration 15s` bridges a container switch; de-browser 302→/de (see below) |
| admin.sdwa5.org           | http://127.0.0.1:8001 | Shopware's administration, see [Hardening](#hardening); sdwa5.org/admin leads here |
| vault.sdwa5.org           | http://127.0.0.1:8000 | sets `X-Real-IP` for Vaultwarden; `/admin` 404, HSTS |
| erp.sdwa5.org             | http://127.0.0.1:8002 | API explorer and cron URL 404, HSTS |
| paper.sdwa5.org           | http://127.0.0.1:8006 | `paperless` snippet: `/admin` 404, basic auth 403, HSTS |
| paper.ripper.sdwa5.org    | http://127.0.0.1:8007 | same snippet as paper.sdwa5.org |
| chimodiazz.sdwa5.org      | https://127.0.0.1:8444 | TLS skip verify, same shape as sdwa5.org |
| sdwa5.org/docs/           | http://127.0.0.1:8001, files from disk | plain pages from disk while the shop is away, see [docs-site.md](docs-site.md) |
| docs.sdwa5.org            | none                  | 301 to sdwa5.org/docs/, HSTS |
| 3d.sdwa5.org              | static files, `/live` at http://127.0.0.1:8009 | HSTS, CSP, see [docs-site.md](docs-site.md#speaker-simulator-5) |
| www.sdwa5.org             | none                  | 301 to sdwa5.org, HSTS |

## Caddyfile

The config is [`Caddyfile`](../Caddyfile) in the repository root, and `/etc/caddy/Caddyfile` is a
copy of it, not a link. Deploy after `git pull` in `/opt/docker`:

```bash
caddy validate --adapter caddyfile --config /opt/docker/Caddyfile
install -m 644 -o root -g root /opt/docker/Caddyfile /etc/caddy/Caddyfile
systemctl reload caddy
```

An upstream is named `127.0.0.1`, the address its container publishes on. Its port also belongs into the
`SocketBindDeny=` lines of `tools/sandbox/sandbox.sh`, see [sandbox.md](sandbox.md); `tests/caddyfile.bats`
checks both.

`caddy validate` warns that the input is not formatted. That is the file's space indentation and
is harmless.

**A config with a new `log` file is validated as the caddy user.** Run as root, `caddy validate` opens
that file and creates it as root:root 600, so the reload that follows cannot open it and fails while the
old config keeps running. That happened on 2026-10-17 at 23:44 with `/var/log/caddy/sdwa5-csp-report.log`,
and removing the empty file let the reload through. For such a change, use
`runuser -u caddy -- caddy validate --adapter caddyfile --config /opt/docker/Caddyfile`, which passed on
2026-10-18 without touching the existing log.

## Hardening

Each blocked path answers a flat `404` from Caddy and never reaches the container.

| Site | Blocked | Why |
|---|---|---|
| sdwa5.org, chimodiazz.sdwa5.org | `/adminer`, `/mailcatcher`, `/logs` | dockware's development tools, public until 2026-09-15 |
| sdwa5.org, chimodiazz.sdwa5.org | `/messages`, `/assets` | dockware's proxy to mailcatcher, whose `/messages` lists every caught mail as JSON; blocked since 2026-10-24 |
| vault.sdwa5.org | `/admin` | Admin panel, reached through an SSH tunnel instead, see [vaultwarden.md](vaultwarden.md) |
| paper.sdwa5.org, paper.ripper.sdwa5.org | `/admin` | Django admin of Paperless-ngx, used by no client. Any request with HTTP basic auth answers `403`, because basic auth is an unthrottled password oracle there, see [paperless.md](paperless.md#access) |
| erp.sdwa5.org | `/api/index.php/explorer`, `/public/cron` | Dolibarr's API explorer listed every endpoint. `/public/cron` runs the scheduled jobs for anyone holding the cron key, which `dolibarr_cron` uses from the command line instead, see [dolibarr.md](dolibarr.md#rotating-the-cron-key). The REST API itself stays public |

`hide_server_headers` strips `Server` and `X-Powered-By` from every live site. Before 2026-10-15
each response carried Caddy's own `Server` header plus the upstream's, for example
`Apache/2.4.58 (Ubuntu)` or `Rocket`.

Shopware's administration answers under admin.sdwa5.org only, because it keeps its login in a cookie that scripts
can read. No page of the shop or of the [docs](docs-site.md) runs under that name, and Shopware answers every page of
the storefront there with a `400`. The Admin API stays at `https://sdwa5.org/api`, because its clients send their
token themselves.

sdwa5.org sends an enforcing `Content-Security-Policy` header on every storefront path, so outside `/api`,
`/store-api` and `/csp-report`. Shopware's storefront template sends no policy of its own, while the
administration sends Shopware's enforcing one, which Caddy leaves alone. The policy allows the site itself, `data:` for
images and fonts, and frames from `https://w.soundcloud.com` for the player that the Music/Mixes page loads
after a click ([cookie consent](shopware/cookie-consent.md)). `'wasm-unsafe-eval'` lets the search of the
[docs](docs-site.md#search) run, which is WebAssembly. `'unsafe-inline'` stays for scripts and styles,
because each page carries inline scripts without a nonce, so its gain is `object-src`, `base-uri`,
`form-action`, `frame-ancestors` and foreign script and frame hosts, not inline XSS.

The policy ran as `Content-Security-Policy-Report-Only` from 2026-10-18 and is enforced since 2026-10-25. That
week brought one report from a browser. `tests/storefront/csp.spec.ts` then found the SoundCloud player as the
only source the policy blocked on 76 pages, so `frame-src` was added before the switch. The spec enforces the
policy line of the Caddyfile on every page of the shop's sitemaps and of the docs, on the cart, the login, the registration and a
search, and on the player behind its facade. `tests/storefront/run.sh --project csp` therefore checks a policy
change before its deploy, and a new embed in a CMS page needs its host in the policy first.

Browsers report violations to `POST /csp-report`, which Caddy answers itself with `204` and logs through the
named logger `csp_report` (`log_name`) to `/var/log/caddy/sdwa5-csp-report.log` without the client address and
cookies. These requests do not reach the site's access log. The report body is not logged, so a report shows
that a violation happened and in which browser, not which page or source. The log also holds the plain-HTTP
requests that Caddy redirects to HTTPS, mostly from scanners, which made up 551 of its 554 lines on 2026-10-25.
Count only the reports, which arrive as `application/csp-report` or `application/reports+json`:

```bash
grep -cE '"Content-Type":\["application/(csp-report|reports\+json)"' /var/log/caddy/sdwa5-csp-report.log
```

HSTS is set by Caddy for vault, erp, docs, 3d and both Paperless sites with `max-age=31536000`. The two Shopware sites send
`max-age=31536000; includeSubDomains` from the upstream, so Caddy leaves them alone.

`monitoring/security-recheck.sh --external` checks the blocked paths with their bypass variants, the
headers and HSTS, see [monitoring.md](monitoring.md#security-recheck).

## Access logs

Every site writes a JSON access log through the `access_log` snippet, to
`/var/log/caddy/access-<site>.log` for `sdwa5.org`, `admin.sdwa5.org`, `vault.sdwa5.org`, `erp.sdwa5.org`, `paper.sdwa5.org`,
`paper.ripper.sdwa5.org`, `chimodiazz.sdwa5.org`, `docs.sdwa5.org`, `www.sdwa5.org` and
`3d.sdwa5.org`. Caddy rolls each file daily and
deletes rolled files after 14 days (`roll_keep_for 336h`). The files are mode 600 and owned by `caddy`.

A line keeps the time, client address, method, host, URI, user agent, status, size and duration, because an
incident check needs them to tie a request to a client. Before the line is written, Caddy removes the
`Cookie`, `Authorization`, `Proxy-Authorization`, `Referer`, `Dolapikey` and `Sw-Context-Token` request
headers and the `Set-Cookie` response header. It also replaces Paperless share slugs and the values of token
parameters (`token`, `access_token`, `hash`, `securitykey`, `api_key`, `dolapikey`, `passworduidhash`, `em`)
with `REDACTED`, in the URI and in a `Location` redirect. `security-recheck.sh --host` checks every file for
a leftover credential header or token value as `logs:<site>`.

CSP reports go only to their own log, see [Hardening](#hardening).

The host has no `jq`, so read the files with grep or Python:

```bash
grep -c '"status":5' /var/log/caddy/access-sdwa5.org.log
python3 -c 'import json,sys; [print(j["ts"], j["request"]["client_ip"], j["status"], j["request"]["uri"]) for j in map(json.loads, sys.stdin)]' < /var/log/caddy/access-sdwa5.org.log
```

[`page-counts.py`](monitoring.md#page-counts) keeps sums per day of `sdwa5.org` and `3d.sdwa5.org` for good, without any
personal data.

A new site or a renamed log file is validated as the caddy user before the reload, see
[Caddyfile](#caddyfile).

## Browser-language redirect (Shopware /de)

German-language browsers (`Accept-Language` starting with `de`) requesting `/` get a one-time
`302 → /de`. Details:

- **Root path only** — deep links are never redirected (English SEO URLs have no automatic `/de`
  equivalent)
- **First visit only** — the redirect response sets `lang_redirect=1` (1 year); requests carrying that
  cookie are never redirected again, so a manual switch back to English sticks. Needed because
  Shopware's language switcher is URL-based and sets no cookie of its own
- Redirect is answered by Caddy directly, never reaches Shopware → no full-page-cache interaction
- Gotcha: `redir /de 302` does NOT work — Caddy parses a leading-`/` first argument as a path
  *matcher*, silently making `302` the target. Must be `redir * /de 302`

Verify after changes:

```bash
# German browser, first visit → 302 /de + Set-Cookie lang_redirect
curl -sI https://sdwa5.org -H 'Accept-Language: de-DE,de;q=0.9'
# German browser, cookie set → 200, no redirect
curl -sI https://sdwa5.org -H 'Accept-Language: de-DE' -H 'Cookie: lang_redirect=1'
# English browser → 200, no redirect
curl -sI https://sdwa5.org -H 'Accept-Language: en-GB,en;q=0.9'
```

## Operations

```bash
systemctl reload caddy     # apply Caddyfile changes (no downtime)
systemctl restart caddy    # full restart
journalctl -u caddy -f    # live logs
```
