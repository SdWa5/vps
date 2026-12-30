# SdWa5 VPS Docker Config

Docker Compose configuration for all services running on the SdWa5 Contabo VPS.

## Requirements

- Docker + Docker Compose v2. The VPS runs docker-ce 29.9.1 with the `docker compose` plugin 5.6.0 from download.docker.com since 2026-10-15, so every command below uses the subcommand form. See [docs/maintenance.md](docs/maintenance.md#docker-packages).
- Caddy (system service, not in Docker)
- A `.env` file in this directory (see `.env.example`) and the compose file secrets in `secrets/`

## Setup

```bash
cp .env.example .env
# Fill in all values in .env
# New random values for every file secret except the restic password, which has to be the
# existing repository's (see docs/backup.md). Names and results only, never a value.
tools/secrets/write-secret-files.sh \
    dolibarr_db_root_password=random dolibarr_db_password=random \
    dolibarr_admin_init_password=random dolibarr_cron_key=random \
    paperless_sdwa5_db_root_password=random paperless_sdwa5_db_password=random paperless_sdwa5_secret_key=random \
    paperless_home_db_root_password=random paperless_home_db_password=random paperless_home_secret_key=random \
    shopware_db_root_password=random shopware_db_password=random
# shopware_env_local carries the existing shop's APP_SECRET, see docs/shopware/image.md#secrets
docker compose up -d
```

## Services

| Service            | URL                           | Compose file                   |
|--------------------|-------------------------------|--------------------------------|
| Shopware (SdWa5)   | https://sdwa5.org             | docker-compose.yml             |
| Vaultwarden        | https://vault.sdwa5.org       | docker-compose.yml             |
| Dolibarr SdWa5     | https://erp.sdwa5.org         | docker-compose.yml             |
| Paperless-ngx Verein | https://paper.sdwa5.org     | docker-compose.yml             |
| Paperless-ngx household | https://paper.ripper.sdwa5.org | docker-compose.yml        |
| Ollama (inactive)  | :11434 (no public domain)     | docker-compose.yml (profile: ollama) |
| Jami Web (always-on Jami peer) | SSH tunnel to 127.0.0.1:8008 (no public domain) | docker-compose.yml |
| OpenDHT node (public Jami DHT node) | udp 4222, IPv4, public | docker-compose.yml |
| Restic backup      | —                             | docker-compose.yml             |
| Chimo Diazz (switched off) | https://chimodiazz.sdwa5.org (placeholder) | projects/chimodiazz/docker-compose.yml (profile: chimodiazz, own [sandbox](docs/sandbox.md)) |
| SdWa5 docs         | https://sdwa5.org/docs/       | — (in the frame of Shopware, [docs/docs-site.md](docs/docs-site.md)) |
| Speaker Simulator 5 | `https://3d.sdwa5.org`       | docker-compose.yml for its lobby (the page is Caddy static, [docs/docs-site.md](docs/docs-site.md#speaker-simulator-5)) |
| Minecraft (inactive) | :25565                      | docker-compose.yml (profile: minecraft) |

## Credentials

Nothing secret is committed. The passwords and keys of Dolibarr, Paperless and restic are compose
file secrets in `secrets/` (700/400 root), which the containers read through `*_FILE` variables, see
[docs/infrastructure.md](docs/infrastructure.md#secrets). Everything else, including Vaultwarden's
argon2 `ADMIN_TOKEN` hash, is in `.env`, see `.env.example`.

## Outgoing email

Monitoring, Vaultwarden, the SdWa5 shop and the SdWa5 ERP send through the Google Workspace relay
without SMTP credentials. Monitoring, Vaultwarden and Shopware use STARTTLS on port 587. Dolibarr
uses implicit TLS on port 465 because its no-authentication path skips STARTTLS. Shopware reads the
relay from `MAILER_DSN` and greets it as `sdwa5.org` ([docs/shopware/image.md](docs/shopware/image.md#mail)). See
[relay configuration and verification](docs/monitoring.md#outgoing-email-verification) and
[Dolibarr email settings](docs/dolibarr.md#outgoing-email).

## Documentation

`docs/` here holds the technical/ops documentation (*how* services run:
Docker, configs, operations). Org-level documentation (*what* they are used
for and *why*) lives in the parent repo's
[`docs/`](https://github.com/SdWa5/docs/tree/main/docs).

See `docs/` for per-service documentation:

- [Infrastructure overview](docs/infrastructure.md)
- [Shopware](docs/shopware/README.md)
- [Shopware plugins](docs/shopware/plugins.md)
- [Dolibarr](docs/dolibarr.md)
- [Vaultwarden](docs/vaultwarden.md)
- [Paperless-ngx (two instances)](docs/paperless.md)
- [Jami (always-on peer and OpenDHT node)](docs/jami.md)
- [Backup (Restic + rclone)](docs/backup.md)
- [Caddy](docs/caddy.md)
- [DNS of sdwa5.org (records as code, deSEC)](docs/dns.md)
- [SdWa5 docs site](docs/docs-site.md)
- [Ollama](docs/ollama.md)
- [Minecraft](docs/minecraft.md)
- [Chimo Diazz](docs/chimodiazz.md)
- [Sandboxes for third-party projects (rootless Docker per account)](docs/sandbox.md)
- [Maintenance (disk cleanup, log caps)](docs/maintenance.md)
- [Image update proposals (Dependabot, weekly)](docs/maintenance.md#update-proposals)
- [Monitoring (health checks, alerts, Vaultwarden auto-update)](docs/monitoring.md)
- [SSH hardening (key-only access, fail2ban)](docs/ssh-hardening.md)

## Common operations

Required reboots are scheduled automatically for 04:00 Europe/Berlin. The existing health check
checks service recovery afterward. See [automatic reboots](docs/maintenance.md#automatic-reboots).

```bash
# Start all main services
docker compose up -d

# Start a profile-gated service (excluded from default up)
docker compose --profile minecraft up -d
docker compose --profile ollama up -d

# Restart a single service
docker compose restart shopware

# Follow logs
docker compose logs -f

# Reload Caddy config
systemctl reload caddy

# Deploy the shop image that docker-compose.yml names (see docs/shopware/image.md)
/opt/docker/tools/shopware/deploy.sh

# Stop the Chimo Diazz dockware container with a clean MySQL shutdown (dockware ignores SIGTERM),
# as its sandbox account (see docs/sandbox.md)
/opt/docker/tools/sandbox/sandbox.sh run chimodiazz /opt/docker/tools/shopware/stop-dockware.sh chimodiazz_shopware

# Compose or any other command as a sandbox account
/opt/docker/tools/sandbox/sandbox.sh compose chimodiazz ps
/opt/docker/tools/sandbox/sandbox.sh run chimodiazz docker ps -a

# Health check on demand (see docs/monitoring.md)
/opt/docker/monitoring/vps-health.sh --dry-run

# Inspect the scheduled database backup configuration without connecting
/opt/docker/monitoring/database-backup.sh --dry-run

# Restore an SQL archive in an isolated temporary container
/opt/docker/monitoring/database-restore-check.sh dolibarr_db

# Jami Web UI from a workstation, then open http://localhost:8008 (see docs/jami.md)
ssh -N -L 8008:127.0.0.1:8008 root@sdwa5.org

# Security recheck from a workstation: exposure, firewall, isolation (see docs/monitoring.md)
monitoring/security-recheck.sh

# Show the SQL that recreates a schema's foreign keys under MariaDB 12.x (--apply runs it, see docs/backup.md)
/opt/docker/tools/mariadb/recreate-foreign-keys.sh dolibarr_db

# Set a stopped MariaDB service's root password back to its configured value (see docs/backup.md)
/opt/docker/tools/mariadb/reset-root-password.sh dolibarr_db

# Upload a folder tree into Paperless as one user, dry-run by default (see docs/paperless.md)
tools/paperless/upload-tree.sh SPEC USER ROOT...

# Show what tools/dns/dnsconfig.js would change in the DNS of sdwa5.org (--apply writes, see docs/dns.md)
tools/dns/sync.sh

# Read the Dolibarr ERP from a workstation (see docs/dolibarr.md)
tools/dolibarr/doli.sh status

# Show whose Dolibarr password would change (--apply sets the one that is piped in, see docs/dolibarr.md)
tools/dolibarr/set-password.sh LOGIN

# Show what the project, task and ticket backlog would change in the ERP (--apply writes),
# including ticket renames by ref, closing and ticket dictionaries through the PmTools module
tools/dolibarr/sync-pm.sh

# Install or update a Dolibarr custom module at a tag, on the VPS as root (see docs/dolibarr.md)
tools/dolibarr/deploy-module.sh banksync https://github.com/SdWa5/banksync.git v1.0.0

# Enable, disable or report a Dolibarr module through Setup -> Modules, dev mirror by default (see docs/dolibarr.md)
tools/dolibarr/module-setup.sh status PmTools

# Compare or write the Dolibarr cron key against a key file, dev mirror by default (see docs/dolibarr.md#rotating-the-cron-key)
DOLIBARR_CRON_KEY_FILE=cron-key.new tools/dolibarr/cron-key-setup.sh check

# List or change the organisation record in Dolibarr, dev mirror and dry run by default (see docs/dolibarr.md#changing-the-organisation-record)
tools/dolibarr/company-setup.sh mail=info@example.org

# Set up the Dolibarr MCP server and its service user, on the dev mirror by default (see docs/dolibarr.md)
tools/dolibarr/mcp-setup.sh

# Rebuild the local Dolibarr dev mirror from the newest production archive, on a workstation (see docs/dolibarr.md)
tools/dolibarr/dev-instance.sh fetch && tools/dolibarr/dev-instance.sh restore

# Give the mirror's admin a local API key for sync-pm.sh and the REST API
tools/dolibarr/dev-instance.sh api-key

# Update the shop: Shopware, its plugins and the base images. prepare rehearses what is new on the mirror,
# live merges and deploys it (see docs/shopware/image.md#updates)
tools/shopware/update.sh prepare
tools/shopware/update.sh live

# Rebuild the local Shopware mirror from the live shop files and the newest archive, without egress
# (see docs/shopware/image.md#mirror)
tools/shopware/dev-instance.sh fetch && tools/shopware/dev-instance.sh restore
# Show the theme of this checkout on the running mirror within seconds
tools/shopware/dev-instance.sh theme
# Run bin/console on the mirror, and Composer on the shop's lock
tools/shopware/dev-instance.sh console plugin:list
tools/shopware/image.sh composer audit --locked

# Preview the isolated Dolibarr migration rehearsal without changing anything.
bash tools/dolibarr/rehearse-upgrade.sh

# Show which merch products a data file would create in the shop (--apply writes, see docs/shopware/merch.md)
tools/shopware/create-products.sh tools/shopware/products/print-models.json
# Bring the images of existing products in line with the data file
tools/shopware/create-products.sh tools/shopware/products/print-models.json --sync-media

# Copy purchase prices into the production cost field the shop shows (--apply writes, see docs/shopware/merch.md)
tools/shopware/sync-production-cost.sh

# Replace text in CMS slots or mail templates from an edits file (--apply writes, see docs/shopware/content-cms.md)
tools/shopware/edit-slots.sh tools/shopware/slot-edits/hardware-m2122.json

# Upload a picture for a text into the media library (--apply writes, see docs/shopware/content-cms.md)
tools/shopware/upload-media.sh "CMS Media" tools/shopware/sync/sdwa5-hardware-skram.webp

# Correct confirmation/cancellation copy and preview both languages without sending mail
tools/shopware/edit-slots.sh tools/shopware/slot-edits/order-mail-copy.json
tools/shopware/check-order-mail.sh ORDER_ID

# Add an external link to a column of the shop's footer (--apply writes, see docs/shopware/content-cms.md)
tools/shopware/footer-link.sh COLUMN NAME URL

# Turn product photos into cutout, white, light and dark shop images (Docker)
tools/shopware/images/shop-images.sh run tools/shopware/images/print-models.jobs PHOTO_DIR OUT_DIR

# Slice STL models for the Kobra 3 Max and print grams, time and cost per piece (Docker)
tools/shopware/print-cost/print-cost.sh MODEL.stl...
```

The scripts reach Compose through `tools/compose.sh`, which prefers the v2 plugin `docker compose`
and falls back to `docker-compose` v1 where the plugin is missing. See
[docs/maintenance.md](docs/maintenance.md#compose-version).

## Monitoring

The cron jobs watch the box and mail every address in `MONITOR_MAIL_TO` when something is wrong.
It defaults to `ripper@sdwa5.org` alone, and any private address is configured in `.env` on the host
rather than committed here. A healthy system sends nothing. Vaultwarden updates itself daily, because
the Bitwarden clients auto-update and a server left behind stops working with them.

See [docs/monitoring.md](docs/monitoring.md).

The SQL backup job writes consistent ERP and Shopware archives daily at 03:40 Europe/Berlin. Restic
includes them in its later run. The health check alerts when a dump fails or an archive is missing,
corrupt or stale. See [docs/backup.md](docs/backup.md) for the isolated restore drill.

## Host access

SSH is key-only. `PasswordAuthentication no` and `PermitRootLogin prohibit-password`, applied
2026-09-07 after 13,672 failed root logins in 24 hours, with fail2ban behind it. The deployable
config lives in [`hardening/`](hardening/), together with the static IPv6 netplan file. cloud-init is
purged since 2026-10-24, and `monitoring/account-check.sh` alerts hourly on a new login account, sudoers
rule or root key ([docs/ssh-hardening.md](docs/ssh-hardening.md#login-accounts-and-roots-keys)).

The Contabo console remains the fallback and is unaffected by any of it, because it goes through
getty and PAM rather than sshd. See [docs/ssh-hardening.md](docs/ssh-hardening.md).

Every running container runs with `no-new-privileges` and without `NET_RAW`, see
[docs/infrastructure.md](docs/infrastructure.md). The storefront of sdwa5.org enforces a
Content-Security-Policy, see [docs/caddy.md](docs/caddy.md#hardening). Every site writes a JSON access log without
cookies, credentials or token values, kept 14 days, see [docs/caddy.md](docs/caddy.md#access-logs).

## Tests

Production runs Debian 13 since 2026-10-15. The compose files pin Dolibarr 24.0.2, rolled out through
the [Dolibarr 24.0.1 upgrade](docs/maintenance.md#dolibarr-2401-upgrade) steps, which 24.0.2 repeats.
Shopware and Dolibarr run PHP 8.5 since 2026-10-24, rehearsed on both dev mirrors, see
[PHP 8.5](docs/maintenance.md#php-85).
The 2026-10-18 production acceptance includes the admin login, all nine BankSync pages and confirmed
SMTP test delivery; the live record is in the same maintenance section.
The inactive project definitions are updated without starting those services.

```bash
tests/run.sh
```

Runs the bats suite for the monitoring scripts and `tools/`, shellcheck, the PHP database-client
checks, the Python tool checks, APT configuration parser checks and the CI installer regression tests inside Docker. Test images use
exact tags and immutable digests. Nothing has to be installed on the host beyond Docker. See
[CI dependency maintenance](docs/maintenance.md#ci-dependencies) for the recorded versions and updates.

[`.github/workflows/tests.yml`](.github/workflows/tests.yml) runs the same script on every push, so
CI and a local run are the same thing, and adds a secret scan over the working tree and the full
history:

```bash
gitleaks dir . --redact --config .gitleaks.toml
gitleaks git . --redact --config .gitleaks.toml
```

The workflow grants `contents: read`, pins checkout to an upstream commit and does not retain
checkout credentials. The gitleaks 8.30.1 archive must match its committed SHA-256 before extraction
or installation. Regression tests reject corrupted archives and failed downloads before extraction,
preserve an existing installation on failure, and cover both flat and nested release archives.

The tree scan flags `minecraft-data/server.properties` when you run it on a deploy checkout. That is
correct and expected: the live file holds a generated `rcon.password`, which is exactly why it is not
tracked. CI never sees it, because an untracked file is not in the clone.

The storefront suite checks the rendered SdWa5Theme, its colours and the
Content-Security-Policy with Playwright inside Docker:

```bash
tests/storefront/run.sh                       # against https://sdwa5.org
SDWA5_STOREFRONT_URL=http://localhost:8090 tests/storefront/run.sh   # against the dev mirror
tests/storefront/run.sh --project csp         # only the Content-Security-Policy check
tests/storefront/run.sh --project theme-colours   # only the colours of the theme
tests/storefront/run.sh --project look        # only the drawings and the headline font
tests/storefront/run.sh --project share       # only the share links
tests/storefront/run.sh --project kick        # only the kicking 5 and its box
tests/storefront/run.sh --project checkout    # only the guest order, on the dev mirror
tests/storefront/run.sh --update-snapshots    # after an intended design change
```

The layout spec asserts that the header settings, the offcanvas settings and the offcanvas donate link share one centre
line, that the header of a phone keeps one row, that the homepage tiles end at their padding and that one with a picture
has a row of its own. It also compares two element screenshots against the baselines in
`tests/storefront/layout.spec.ts-snapshots/`, at three widths in light and dark mode. The CSP spec enforces the
storefront policy of the `Caddyfile` on every page of both sitemaps, the cart, the account pages, a search and the
SoundCloud player, and fails on any violation, so it checks a policy change before its deploy. The theme-colours spec
fails when the core CSS sets the brand green or red as text colour for a selector that the theme does not override, when
a text of ten pages or of the search window misses the contrast of WCAG AA in light or dark mode, or when a form field
shows a colour of the core in dark mode. The look spec fails when a drawing or the headline font does not arrive, and
when the error page lacks its figure. The share spec presses the share links as a computer and as a phone, and the kick
spec reads the rhythm of the 5 in the logo and follows links while its sound is on. The https spec fails when the
administration or `robots.txt` names the shop with http. The checkout spec places a guest order with invented data and
runs only against `localhost`. The suite needs a running Shopware, so it is not part of `tests/run.sh` or CI. Run it
after a theme or policy deploy, or against the mirror before one.

On a slow line, pass `--workers=1 --timeout=120000`, because the Gallery is 11 MB large. Start and stop no
container during a run against the mirror, which needs the network of the host. Chromium then aborts open requests with
`ERR_NETWORK_CHANGED`, and a page without its stylesheet fails its test.

## Licence

Two licences, because this repository is part tooling and part writing.

- **MIT** ([LICENSE](LICENSE)) for the code and configuration: `monitoring/`, `hardening/`, `minecraft/`, `shopware/`, `tools/`, `tests/`, `.github/`, `Caddyfile`,
  `docker-compose*.yml`, `.env.example` and the theme code in `shopware-html-data/custom/static-plugins/SdWa5Theme/`.
- **CC BY-SA 4.0** ([LICENSE-docs](LICENSE-docs)) for the prose and data: `docs/`, `README.md`, `CHANGELOG.md` and `TODO.md`.

Attribute as "Musikverein Schmeiß die Wand an 5 (SdWa5)" with a link to the repository. Share-alike applies to the prose, so a
derivative of the documentation stays under the same licence. The code carries no such condition.

**Not ours to license**: `minecraft-data/`, which is server and mod configuration produced by the image
and its mods, including 27 LuckPerms translation files. It carries its vendors' own terms. No third-party
Shopware plugin source is tracked since 2026-10-01, because every plugin installs through composer.

The theme carries two exceptions to the MIT grant. Its fonts DM Sans, Space Grotesk and JetBrains Mono are
under the SIL Open Font License 1.1, see the theme's `assets/fonts/LICENSE.md`. The SdWa5 logos in
`assets/logo/` are the association's marks and are not licensed at all.
