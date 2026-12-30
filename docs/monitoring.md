# Monitoring

Cron jobs provide monitoring without a dashboard, a permanent extra container or an external service.
All live in [`monitoring/`](../monitoring/) and are deployed to `/opt/docker/monitoring/`.

| Job | Script | Schedule | Sends mail when |
|-----|--------|----------|-----------------|
| Health check | `vps-health.sh` | hourly, `:17` | something is wrong or has just recovered |
| Vaultwarden database copy | `vaultwarden-db-backup.sh` | daily 03:50 | the dump failed or could not be verified |
| SQL database archives | `database-backup.sh` | daily 03:40 Europe/Berlin | the existing health check reports a failed, missing, corrupt or stale archive |
| Vaultwarden update | `vaultwarden-autoupdate.sh` | daily 03:00 | an update was applied, an update failed, or the health check stopped running |
| Shopware worker | `shopware-worker.sh` | every minute, under `flock` | the scheduled tasks or the queue consumer failed, or the container is down |
| Chimo Diazz worker | `shopware-worker.sh` with `SERVICE=chimodiazz_shopware` | every minute, under its own `flock` | same, for the second Shopware instance |
| Chimo Diazz deploy | `chimodiazz-deploy.sh` | **every five minutes**, taking its own `flock` internally | a theme deployment failed and was rolled back, or the remote could not be reached for 15 minutes, with reminders backing off like the health check's and one mail when it is reachable again |

**A healthy system sends nothing.** There is no all-green digest.

## Why this exists

Two incidents, both silent until they became visible as an outage.

- **July 2026** — root `/` filled to 100 %. Nothing was watching disk usage. See
  [maintenance.md](maintenance.md).
- **September 2026** — Vaultwarden sat at 1.36.0 while the Bitwarden clients auto-updated past it.
  The browser extension and the mobile app stopped working, the web vault kept going because it
  ships with the server. See [vaultwarden.md](vaultwarden.md).

Both classes are now checked. Version drift is additionally removed at the source by the daily
auto-update.

## Health check

`monitoring/vps-health.sh`

| Check | Alerts when |
|-------|-------------|
| `disk` | `/` at or above `DISK_WARN` (85 %) as WARN, `DISK_CRIT` (92 %) as CRIT |
| `containers` | any of vaultwarden, shopware, dolibarr, dolibarr_db, dolibarr_cron, restic is missing, stopped or `unhealthy` |
| `backup` | the newest snapshot **in the repository** is older than `BACKUP_MAX_AGE_HOURS` (26), the repository cannot be reached or holds no snapshots at all, or the container log reports an explicitly failed run |
| `vaultwarden_db_backup` | the consistent database copy is missing, or older than `DB_BACKUP_MAX_AGE_HOURS` (26) |
| `database_backups` | a configured SQL dump failed, an archive is missing or corrupt, or it is older than `DB_BACKUP_MAX_AGE_HOURS` (26) |
| `http` | a public site in `HEALTH_URLS` returns anything but 200 |
| `dnssec` | both resolvers in `DNSSEC_RESOLVERS`, Cloudflare's and Google's, reject `sdwa5.org` (CRIT), or neither answers (WARN). They check DNSSEC, which `http` does not. What to do is in [dns.md](dns.md#when-the-health-check-reports-dnssec) |
| `caddy` | `systemctl is-active caddy` is not `active` |
| `accounts` | `monitoring/account-check.sh`: a login account other than root, a second uid 0, a member of a root-equivalent group, a sudoers rule or include beyond Debian's defaults, an `authorized_keys2`, or a root key outside `/etc/vps-health/root-authorized-keys` (CRIT); an unreadable file or no allowlist (WARN) |
| `sandbox` | `monitoring/sandbox-check.sh`: a sandbox account reaches host loopback, a root-daemon container or a private path, a sandbox home is not 700, or an ignored path of `/opt/docker` is open to others (CRIT); a positive control such as `sdwa5.org:443` fails (WARN), see [Sandbox check](#sandbox-check) |
| `firewall` | the IPv4 `INPUT` policy is not `DROP`, fail2ban's jump is gone, a port in `FIREWALL_PORTS` (22 80 443) is no longer accepted, or **`DOCKER-USER` is missing or back to Docker's empty `-j RETURN`**, which leaves every published container port unfiltered. The same holds for IPv6: an open v6 policy, a missing v6 `f2b-sshd` chain or a v6 chain without its jump is a CRIT too |
| `shopware_tasks` | the newest Shopware scheduled task ran longer than `SHOPWARE_TASK_MAX_AGE_HOURS` (2) ago, the task list cannot be read, or no task has ever run |
| `shopware_mail` | FroshMailArchive holds a mail with `transport_state` `failed` from the last `SHOPWARE_MAIL_FAILED_HOURS` (24), or the archive cannot be read (WARN, with the count and the newest time) |
| `vaultwarden_version` | the running version is behind the newest GitHub release **and that release is older than `VAULTWARDEN_DRIFT_GRACE_HOURS` (26)** |
| `shopware_version` | Packagist lists a newer release of the running line, such as 6.7, than the tag of the shop's image names (WARN). The update is [`update.sh`](shopware/image.md#updates), and the reminders last until it is live |
| `git_remote` | `git ls-remote` against the checkout's origin fails, so `/opt/docker` cannot pull |
| `reboot` | `/var/run/reboot-required` exists, so installed kernel or library fixes are not running yet (WARN, with the running and newest installed kernel); unattended-upgrades schedules the reboot for 04:00 Europe/Berlin, see [maintenance](maintenance.md#automatic-reboots) |

A container reporting `starting` is not an alert, that is a normal `start_period`. GitHub or Packagist being
unreachable is not an alert either, otherwise the recipient learns to ignore this mail.

### The checkout's reach to its remote, and why it is asked daily

`git_remote` exists because of a failure that ran unnoticed for three cycles. **A deploy key belongs to
the repository object on the forge, so recreating the repository destroys it**, and the redaction
passes of 2026-09-12, 2026-09-13 and 2026-09-15 each republished by renaming, creating an empty
repository under the old name and deleting the rename. After every one of them `/opt/docker` could no
longer pull, and none of the nine checks asked.

**It does not look broken from the outside**, which is the whole reason a check is needed rather than a
habit. A destroyed deploy key still authenticates and greets with the name of the repository it died
with, so only a call that actually fetches says so. One `git ls-remote` covers three failure modes at
once, namely a destroyed or revoked key, a moved remote, and a host that cannot reach the forge.

**The cadence is asymmetric on purpose.** A success is stamped and the remote is not asked again for
`GIT_REMOTE_MAX_AGE_HOURS` (26), because this check costs an authenticated round trip and watches a
fact that holds for months; hourly would be 24 calls a day for nothing. A **failure is not stamped**,
so while it is broken the call is repeated every run and a recovery shows up within the hour instead
of a day later. `GIT_CHECKOUT_DIR` names the checkout and defaults to the compose root, because the
two are the same directory only by convention.

The Shopware task check exists because that failure is silent in a different way. Shopware's scheduled
tasks stop without any error, and the only symptoms are indirect: a sitemap that stops advancing, a
cache that stops being invalidated, tables that stop being pruned. **Measured 2026-09-08, nothing had
run them since 2026-07-23**, which is 47 days, and nothing noticed. So the check reads
`scheduled-task:list` itself rather than any symptom.

It takes the **newest** last-execution across all tasks rather than the oldest. The intervals range
from 60 seconds to a month, so one task being far behind is normal, while the newest of them being old
means nothing is running at all. The timestamps are ISO 8601 with an offset, so the host's timezone
cannot misread them, which is the same trap the backup check fell into.

**After an outage the scheduler catches up, and that looks like a defect without being one.** On the
first two worker runs after the 47-day gap, `shopware.invalidate_cache` ran twice inside 97 seconds
despite its 300-second interval. The reason is that Shopware clamps a task's next execution to *now*
when `last + interval` is still in the past, which is the normal case for a task 47 days overdue. So
the first run leaves the task immediately due again, and the second one finally puts it in the future.
Measured across three consecutive runs: afterwards `shopware.invalidate_cache` sat at +300 s,
`log_entry.cleanup` at the next day and `app.system_heartbeat` at the next week, and a further run
changed nothing. **Do not chase this if a fresh deployment appears to run everything twice.**

**One portability trap, because it cost a wrong CRIT on the first deploy.** The check parses the task
table with `awk`, and **the host's `awk` is `mawk`, which does not honour interval expressions**.
Measured 2026-09-08: `/^[0-9]{4}-/` matches nothing there while `/^[0-9][0-9][0-9][0-9]-/` matches. The
test suite cannot catch this, because `tests/run.sh` runs bats in an Alpine container whose busybox
`awk` does support intervals, and the workstation has GNU awk. Three implementations are in play and
only the host's decides, so anything written here stays inside POSIX `awk`.

The script takes the container name from `SERVICE`, which is why the second Shopware instance needs
a second cron file and no second script. Its lock file is its own on purpose: sharing one would let
either instance starve the other, because `flock -n` makes the loser exit rather than queue.

`monitoring/shopware-worker.sh` is what runs those tasks now, every minute under `flock`. Shopware's
own documentation warns that cron-driven workers pile up, because cron does not wait for the previous
run, so `flock -n` makes a run whose predecessor is still going exit immediately. The admin worker is
turned off in `shopware-html-data/config/packages/shopware.yaml`, because Shopware requires that once
a CLI worker exists. See
[shopware/infrastructure.md](shopware/infrastructure.md#runtime-what-runs-shopwares-background-work).

**A container younger than five minutes gets a grace period.** On 2026-10-15 the VPS rebooted at
02:26, the worker ran at 02:27:15 against containers that were up, and mysqld inside the dockware
images only started at 02:27:43 and 02:27:56, so both shops mailed `Connection refused` although
nothing was broken. Since 1.81.0 the worker reads the container's `StartedAt` and, inside
`SHOPWARE_WORKER_BOOT_GRACE` seconds (default 300, the healthcheck's `start_period`), pings the
database with `mysqladmin -h 127.0.0.1 ping` first. When it does not answer yet, the run logs and
exits without mail. The ping needs no credentials, because `mysqladmin` exits 0 on any answer from
the server, including "Access denied". The price is that a database that never comes up after a
start is reported five minutes late, and a failure of an older container is reported as before.

The backup check **asks the repository rather than the container log**, and it is worth saying why,
because it was the log until 2026-09-08 and that produced two false alarms.

* **A container recreation wipes the log**, and an empty log cannot be told apart from a backup that
  never ran. Adding `init: true` to the restic service was enough to fire a CRIT against a repository
  that was entirely healthy.
* **The log prints UTC and the host reads it as Europe/Berlin.** `date -d` on a bare timestamp uses
  the local zone, so every backup was computed **two hours older than it was**. Against a 24-hour
  cycle and a 26-hour threshold that leaves no slack, and it put a false CRIT window at exactly the
  hour the next run starts.

`restic snapshots --json` answers both. It is the authoritative answer to whether a backup exists,
rather than a claim in a log that a recreation can erase, and its timestamps are RFC3339 with an
explicit offset so the host's zone cannot misread them. The newest snapshot is taken as the maximum
of the returned timestamps rather than the last element, so the check does not depend on restic's
ordering. The log is still read, but only as an early warning for a failed backup or retention step, and it can
no longer raise an alarm by being absent.

The firewall check exists because that failure is silent. Anything that flushes `INPUT`, including
the firewall unit's own restart, removes fail2ban's jump, and the chain still looks plausible
afterwards. A missing `iptables` binary or an unreadable chain is reported as CRIT rather than
passing, since a check that cannot see its subject has not confirmed anything. All faults it finds
are reported in one line rather than one per run, so a single mail carries the whole picture.

IPv6 is a CRIT like IPv4 since 1.76.1. No AAAA record is published, but the host answers on its static
v6 address, an `ssh -6` login succeeds, and a scanner needs no DNS, see the firewall section of
[ssh-hardening.md](ssh-hardening.md). Until then a v6 fault was a WARN, and a missing v6 `f2b-sshd`
chain counted as normal, because fail2ban made it on the first IPv6 ban only. Since 1.72.1 it exists
from the jail's start.

Note what this check does **not** cover. It reads the `INPUT` chain, and a published container port
never traverses `INPUT`, so a container exposed on `0.0.0.0` passes this check while being public.
`DOCKER-USER` is an empty `RETURN` on this host.

### Dead-man's switch

Since 2026-10-17 (SEC-D06) every run pings the check `vps-health` on healthchecks.io, project
`be961bf3`, after it has mailed or found nothing to mail. healthchecks.io mails the account's address
when no ping arrives within the period of one hour plus 30 minutes of grace, so a dead VPS, a dead cron
or a stopped script is reported from outside. A run whose own alert mail fails pings `/fail`, which
alerts at once. A failed ping is logged and does not fail the run.

The ping URL is a credential, because anyone holding it can ping. It sits in
`/opt/docker/secrets/healthchecks-ping-url` (600 root), is handed to curl on stdin and is stored in
Vaultwarden as "healthchecks.io (SdWa5 vps-health)" together with the read-write API key. Without the
file nothing is pinged. `--dry-run` and `--test-mail` never ping.

To rehearse it, comment out the line in `/etc/cron.d/vps-health` and wait for the alert mail, ca. 1 hour
30 minutes after the last run.

The rehearsal passed on 2026-10-17 (Europe/Berlin). After the last scheduled run at 18:17, the cron
line was paused. healthchecks.io marked the check DOWN at 19:47:31 and sent the alert, whose receipt
the user confirmed. The cron was restored at 19:48, the check returned UP and the recovery mail
arrived. This verifies the external alert when the host stops sending pings.

### Reminder backoff

An unchanged problem does not mail every day forever. The interval doubles from one day and caps at
30 days:

| Mail | initial | 1st reminder | 2nd | 3rd | 4th | 5th | 6th and later |
|------|---------|--------------|-----|-----|-----|-----|---------------|
| Sent after | immediately | 1 d | 2 d | 4 d | 8 d | 16 d | every 30 d |

So a known, accepted condition costs six mails in the first month and one a month after that.

Three things break the backoff and alert immediately:

- the status escalates, for example WARN to CRIT
- the message changes shape, for example a second container dies
- the problem recovers and comes back later, which resets the counter to zero

State lives in `/var/lib/vps-health/state`, one tab-separated record per check holding the status, a
message fingerprint, `first_seen`, `last_notified` and `notify_count`.

### Usage

```bash
/opt/docker/monitoring/vps-health.sh              # what cron runs
/opt/docker/monitoring/vps-health.sh --dry-run    # print every result, send nothing, write nothing
/opt/docker/monitoring/vps-health.sh --test-mail  # prove the mail path works
/opt/docker/monitoring/vps-health.sh --help
```

Rehearse a real alert by forcing a threshold:

```bash
DISK_WARN=1 /opt/docker/monitoring/vps-health.sh --dry-run
```

Silence a check you have accepted by overriding its threshold in `/opt/docker/.env`, for example
`DISK_WARN=95`. Removing a check entirely means editing `run_checks` in the script.

## Vaultwarden database backup

`monitoring/vaultwarden-db-backup.sh`

restic mounts `/opt/docker` read-only and copies `vaultwarden-data/db.sqlite3` while Vaultwarden is
writing to it. SQLite in WAL mode spreads a commit across the database file and the write-ahead log,
so a copy taken between the two can restore into a torn transaction. Nothing warns about it, and the
damage only surfaces on the day the restore is actually needed.

This job removes that. It writes a consistent copy through SQLite's own online backup API, which
reads through SQLite rather than copying bytes, so the write-ahead log is folded in and the result is
one restorable file.

1. Dump `vaultwarden-data/db.sqlite3` to `vaultwarden-db-backup/db.sqlite3.tmp`.
2. Verify the dump with `PRAGMA integrity_check`.
3. Only then rename it over `vaultwarden-db-backup/db.sqlite3`.

Any failure keeps the previous verified copy in place and mails. A dump that fails its integrity
check is discarded rather than published, because a copy that cannot be read back is not a backup.

Vaultwarden keeps serving throughout. The backup API takes a read lock per page batch instead of
stopping the container, so unlike the update job this one needs no downtime.

The job runs at 03:50 **host time**, which is Europe/Berlin, so 01:50 UTC. restic runs at 04:00
**inside its container**, which has no `TZ` and therefore runs UTC. The gap is 2 hours 10 minutes and
not the ten minutes this document used to claim, and it is 3 hours 10 minutes under CET. The ordering
holds in both, so every snapshot does contain a database that is safe to restore, but it holds by
arithmetic across two timezones. Any change to either schedule has to be reasoned about in UTC. The hot copy in `vaultwarden-data/` stays in the snapshot as well. It costs
nothing and sits next to the consistent one, so a restore has both.

`sqlite3` has to be installed on the host. Without it the job mails and exits non-zero rather than
leaving the gap silently open.

```bash
/opt/docker/monitoring/vaultwarden-db-backup.sh              # what cron runs
/opt/docker/monitoring/vaultwarden-db-backup.sh --dry-run    # report the paths, write nothing
/opt/docker/monitoring/vaultwarden-db-backup.sh --help
```

Restore from a snapshot with the consistent copy rather than the hot one:

```bash
docker exec restic restic restore latest --target /tmp/restore
sqlite3 /tmp/restore/data/vaultwarden-db-backup/db.sqlite3 'PRAGMA integrity_check;'
```

## Vaultwarden auto-update

`monitoring/vaultwarden-autoupdate.sh`

1. Pull `vaultwarden/server:latest` and compare image IDs. Unchanged means exit, silently.
2. Snapshot `vaultwarden-data/` to `vaultwarden-data.bak-<timestamp>`. The newest 3 are kept.
3. `docker compose up -d vaultwarden`.
4. Poll `https://vault.sdwa5.org/alive` for up to 60 s expecting 200.
5. Success sends a short report naming the old and the new version.
6. Failure restores the snapshot, pins the previous image in `docker-compose.override.yml`, brings
   that back up and mails a loud alert.

Vaultwarden runs forward-only database migrations, so a downgrade is not supported and the snapshot
is the only way back. `vaultwarden-data/` is under 10 MB, so keeping three costs nothing.

**Three snapshots covered three weeks while the job was weekly and now cover three days.** That is a
deliberate trade and not an oversight: the snapshot exists to undo the update that just happened, and
anything older than that is restic's job. Note the other half of it, which is that
`prune_snapshots()` matches every directory named `vaultwarden-data.bak-*` and cannot tell a hand-made
snapshot from a rotated one. A snapshot somebody wants to keep belongs outside that pattern.

**If a rollback ever fires, `docker-compose.override.yml` must be deleted once the cause is
understood.** While it exists Vaultwarden stays pinned to an old image and drifts behind the clients
again, which is the exact failure this job was built to prevent.

Only Vaultwarden is auto-updated. Shopware, Dolibarr and MariaDB stay manual, tracked in
[TODO.md](../TODO.md).

The job runs daily at 03:00 host time, so 01:00 UTC, the consistent database copy follows at 01:50
UTC and restic runs at 04:00 UTC. The two crons live in different timezones, so that ordering only
reads correctly in UTC, and any change to one of the three schedules has to be reasoned about there.
The intent holds, so the daily backup does capture the post-update state.

### Why daily rather than weekly

**A weekly actor cannot keep up with an hourly detector, and the gap between them is what arrives as
mail.** 1.37.3 was published on 2026-09-13 at 15:03 UTC and its image reached Docker Hub at 14:55
UTC. The weekly job had run at 01:00 UTC that same day, fourteen hours before the image existed, and
correctly did nothing. The next attempt would have been 2026-09-20. `vps-health.sh` found the drift
at 17:17 local time and mailed about it twice before the updater was due again.

So the schedule moved to daily and the version check gained a grace window, and the two numbers are
tied to each other. `VAULTWARDEN_DRIFT_GRACE_HOURS` is 26, which is this job's period plus two hours
of slack, because a release published just after 03:00 waits nearly a full day by design. Below the
window the check reports `OK` and names the wait. Above it the check warns, and **that warning now
means the update job is not working**, which is something to act on, rather than "upstream has
shipped", which is not.

The extra runs cost one `docker compose pull` a day. An unchanged image exits silently.

## The two jobs watch each other

Without an all-green digest, a health check that silently stopped running looks exactly like a
healthy server. `vps-health.sh` writes `/var/lib/vps-health/last-run` on every run, and the daily
update job mails if that file is missing or older than two hours.

**That alarm has no backoff of its own, so it is rate limited instead.** Weekly, a dead
`vps-health.sh` cost one mail a week; daily would have cost one a day for as long as it lasted, which
is the "mails every day forever" the reminder schedule above exists to prevent. The alarm now repeats
at most every seven days, held by `/var/lib/vps-health/autoupdate-health-alerted`. The stamp is
written only when a mail actually went out, so a failed delivery does not silence the next attempt,
and it is removed the moment the health check reports in again, so a fault that recurs after a
recovery alerts immediately rather than waiting out the old interval.

## Mail delivery

Recipients are every space-separated address in `MONITOR_MAIL_TO`. It defaults to `ripper@sdwa5.org`
alone, and the host sets its own list in `/opt/docker/.env`. Since 2026-11-03 that list is one private
address, so each alert arrives once.

**A private address belongs in `.env` and not in this repository.** The default used to carry one
directly in `monitoring/lib.sh`, which would have published it the moment the repository went public,
so it moved to `.env` on 2026-09-08 with the effective recipient list unchanged. `.env` is
gitignored.

Mail goes out through `curl` to the Google Workspace SMTP relay, `smtp-relay.gmail.com:587` with
STARTTLS, and needs no credential. The local exim4 would deliver direct-to-MX from a Contabo address
and land in Gmail's spam folder, which for an alerting channel is the same as not sending at all.

The relay is set in the Workspace Admin console under Apps, Google Workspace, Gmail, Routing, SMTP
relay service (https://admin.google.com/ac/apps/gmail/routing), entry "Contabo VPS". It accepts only
senders in the Workspace domains, only from the host's IPv4 and IPv6 addresses, without SMTP
authentication and only over TLS. Measured on 2026-10-15: IPv4 and IPv6 with STARTTLS are accepted,
plaintext is refused with 550. Both addresses are listed because `curl` on the host reaches the relay
over IPv6 first, while containers leave through IPv4. Vaultwarden, the shop and Dolibarr send through
the same relay. A new host address has to be added there, or affected senders can fail with 550.

Setting `MONITOR_SMTP_PASSWORD` switches to an authenticated login as `MONITOR_SMTP_USER`, for a
server that needs one. The password is then handed to `curl` through a config file on stdin, so it
never appears in the process list.

### Configuration

`/opt/docker/.env`, see [`.env.example`](../.env.example):

| Key | Default | Meaning |
|-----|---------|---------|
| `MONITOR_SMTP_HOST` | `smtp-relay.gmail.com` | |
| `MONITOR_SMTP_PORT` | `587` | STARTTLS; `465` switches to implicit TLS |
| `MONITOR_SMTP_USER` | `ripper@sdwa5.org` | envelope sender, and the login when a password is set |
| `MONITOR_SMTP_PASSWORD` | — | unset for the relay; set only for a server that needs a login |
| `MONITOR_MAIL_TO` | `ripper@sdwa5.org` | space-separated; the host sets its own list in `.env` |

`vps-health.sh --test-mail` sends one mail and reports whether the relay took it.

Every monitoring script reads `.env` through `load_env` in `monitoring/lib.sh`, which exports what it
takes into the script and each child it starts. Since 2026-10-16 it skips every key whose name
contains `PASS`, `TOKEN` or `SECRET` or ends in `_KEY`, because none of the scripts needs the stack's
credentials. `MONITOR_*` keys always load, `MONITOR_SMTP_PASSWORD` included. A script that needs
another secret names it in `LOAD_ENV_SECRETS`, separated by spaces.

### Outgoing email verification

Delivery through the passwordless relay was confirmed by the mailbox owner on 2026-10-15 for all
four senders:

| Sender | Transport | Verification |
|---|---|---|
| Monitoring | STARTTLS, port 587 | Monitoring test arrived at both configured recipients |
| Vaultwarden | STARTTLS, port 587 | Admin-panel SMTP test arrived |
| SdWa5 Shopware | STARTTLS, port 587 | Both application test messages arrived |
| SdWa5 Dolibarr | Implicit TLS, port 465 | Application relay test arrived |

On 2026-10-25 the relay began refusing the greetings `EHLO [127.0.0.1]` and `EHLO localhost` with
`421-4.7.0 Try again later`. Shopware's test mail failed that way, because Symfony Mailer greets with
`[127.0.0.1]` by default. Since 1.100.0 Shopware presents `sdwa5.org`, see
[shopware/image.md](shopware/image.md#mail), and vps-health's `shopware_mail` check warns about a failed
shop mail. The other senders greet with names the relay accepted in the same probes. Monitoring's curl
presents the host name, while Vaultwarden and Dolibarr present their container IDs. Their delivery was not
retested on that day.

Dolibarr needs the [port 465 configuration](dolibarr.md#outgoing-email) because its current
no-authentication path skips STARTTLS. Keep certificate validation enabled for every sender.

The owner confirmed revocation of the old Dolibarr, Vaultwarden and Shopware Gmail app passwords.
Five old Vaultwarden configuration files containing SMTP passwords were then deleted from the live
VPS. The active Vaultwarden configuration was checked for the relay host and empty SMTP credentials.
The database backups were preserved.

This cleanup does not establish that historical restic snapshots or SQL archives are free of old
credentials. After a restore, verify relay settings and remove restored SMTP credentials before
resuming mail. Revoked app passwords remain invalid even if an old backup restores their values.

## SQL database backup monitoring

`monitoring/database-backup.sh` writes private transactional archives for the ERP, both Shopware
instances and both Paperless-ngx instances. The existing hourly health job checks them and uses its normal fault, backoff and recovery
notifications. A healthy backup sends no mail. Failure markers make a failed new dump visible even while
the previous archive is still fresh. See [backup.md](backup.md#consistent-sql-database-archives).

`DATABASE_BACKUP_CONTAINERS` selects the running database/application containers. It defaults to
`dolibarr_db shopware paperless_sdwa5_db paperless_home_db`. `DATABASE_BACKUP_DIR` defaults to
`/opt/docker/database-backup`, and `DATABASE_BACKUP_TIMEOUT` limits each database client operation to
900 seconds. Keep the same container list and directory for the backup job and the health check.
`CHIMODIAZZ_DEPLOY_LOCK` defaults to `/run/lock/chimodiazz-deploy.lock` and must match the deployment job.

## Security recheck

`monitoring/security-recheck.sh` repeats the measurements of the 2026-10-15 hardening on demand. Run it
from a workstation after every change to Caddy, the firewall, the Docker networks or the OS, and as the
acceptance step of a maintenance window. It only reads. Every probe is a TCP connect, an HTTP GET or a
read of a chain, a file or a git ref, and `.env` is never loaded.

```bash
monitoring/security-recheck.sh               # external probes here, host probes over ssh
monitoring/security-recheck.sh --restore     # also restore all three SQL archives on the host
monitoring/security-recheck.sh --external    # public side only
/opt/docker/monitoring/security-recheck.sh --host   # on the VPS as root, host side only
```

Each result is one `check:subject<TAB>STATUS<TAB>message` line, and a summary goes to stderr. The exit
status is 1 with any CRIT, 1 with any WARN under `--strict`, 2 for a usage error and 0 otherwise.

| Check | OK | WARN | CRIT |
|---|---|---|---|
| `ports:v4`, `ports:v6` | only 22, 80 and 443 of 45 probed TCP ports answer | a closed port refuses instead of timing out; no port answers at all, which is most likely the client's own path | another port answers, or 22, 80 or 443 does not |
| `http3` | sdwa5.org answers over HTTP/3 | the local curl has no HTTP/3 | no HTTP/3 answer |
| `site` | 200 on `/` without `Server` or `X-Powered-By` | | another status or a leaked header |
| `hsts` | vault and erp send `max-age` of at least 31536000 | | missing or shorter |
| `blocked` | every variant of each blocked path from [caddy.md](caddy.md#hardening) gets Caddy's own `Not Found` | a variant reached the upstream, which answered 404 | a variant got anything but a 404 |
| `firewall` | INPUT DROP on both families, the fail2ban jump first, tcp 22/80/443 and udp 443 accepted; DOCKER-USER drops `eth0` | the fail2ban jump is not first | anything else missing |
| `isolation` | from `shopware`, `dolibarr`, both Paperless instances, `vaultwarden` and `restic`, no listener of another application answers, and `shopware`, `dolibarr` and Paperless reach their own database and broker | | a foreign listener answers, or the database path is closed |
| `gateway` | the host answers on 22, 80 and 443 only | one of those does not answer | 25, 2019, 3306, 8000, 8002, 8443 or 33113 answers |
| `egress` | `dolibarr_db` reaches neither 1.1.1.1:443 nor 9.9.9.9:53 | | it does |
| `revision` | `/opt/docker` HEAD equals `origin/main`, no tracked file modified | it differs, a tracked file is modified, or origin is unreachable | not a checkout |
| `deployed` | the Caddyfile, jail.local, sshd drop-in, firewall script and unit and the netplan file under `/etc` equal the checkout | one differs or is missing | |
| `accounts` | `account-check.sh` reports OK, as the health check's `accounts` row | no allowlist or an unreadable file | an unexpected account, group member, sudoers line or root key |
| `sandbox:host` | `sandbox-check.sh` reports OK, as the health check's `sandbox` row | a positive control fails | a sandbox reaches something closed, or private data is open to others |
| `logs` | per site, `/var/log/caddy/access-<site>.log` holds no credential header and no unredacted token value; only counts are printed | the file is missing | a `Cookie`, `Authorization`, `Proxy-Authorization`, `Referer` or `Set-Cookie` field, or a token value other than `REDACTED` |
| `env` | per container of `ISOLATION_APPS`: no secret value in `docker inspect`; names a process environment still carries are listed in the message | a secret value in `docker inspect`, or the process environments cannot be read | |
| `listeners` | none of `shopware` (2019, the FrankenPHP admin API), `chimodiazz_shopware` (22, which its boot hook closes) and `dhtnode` (8080, the OpenDHT proxy, which must stay on loopback) listens on a port of `CLOSED_LISTENERS` | one of them listens | |
| `restore` | `database-restore-check.sh` passes for each database | | it fails |
| `host` | the ssh part ran to its end | | ssh failed, or the output ended early or was malformed |

The isolation targets are read from each container's `/proc/net/tcp*`, so a new listener is probed
without editing the script. A source without bash, which is `restic` with its alpine image, is probed
with busybox `nc -e true` instead of bash's `/dev/tcp`, and busybox `timeout`'s 143 counts as a
silent drop like coreutils' 124. The blocked-path variants are generated per path: trailing slash and
suffix, query, doubled slash, upper case, a capitalised and a percent-encoded last segment, and dot
segments, sent with `curl --path-as-is`. A revision lag is a WARN because the script never fetches
and so cannot tell a missing security fix from a TODO commit.

The `env` check reduces each environment to variable names inside the pipe that reads it, so no
value is ever printed or held in a variable. A name counts when it contains `PASS`, `TOKEN` or
`SECRET` or ends in `_KEY`, the rule `load_env` applies, and its value is not empty, not a `*_FILE`
path, not dockware's `not-set` placeholder and not an argon2 hash such as Vaultwarden's `ADMIN_TOKEN`.
A value in `docker inspect` is the regression it guards against, since SEC-11 moved those values into
compose file secrets. A name that only a process environment carries is not a regression but the
known residual. Paperless's s6 `init-env-file` exports what it reads from a `*_FILE`, so its processes
still hold the value, and the OK message lists them so they stay visible. The MariaDB containers carried
none on 2026-10-16. `shopware_db` on `mysql:8.4` carries `MYSQL_PASSWORD` and `MYSQL_ROOT_PASSWORD` since
2026-10-25, because the MySQL entrypoint exports what it reads from a `*_FILE` as well.

The process environments are read on the host, in `/proc/<pid>/environ` of each PID `docker top`
reports, not inside the container. Inside, even root cannot read the environment of a process that
changed its uid, such as an Apache child, a Paperless worker or `mariadbd`, because Docker drops
`CAP_SYS_PTRACE`, and a `test -r` there passes anyway. Until 1.86.1 the check read inside the
container, so it reported such containers as clean without having read them. A PID that has ended is
skipped. An existing environment that cannot be read is a WARN with the count, and so is a container
whose processes cannot be listed.
The `listeners` check reads `/proc/net/tcp*` like the isolation check. The image sets `admin off` in
FrankenPHP's Caddy, see [shopware/image.md](shopware/image.md#runtime), and Chimo Diazz relies on
[`hardening/dockware-boot-end.sh`](../hardening/dockware-boot-end.sh).

Every value is an environment variable
with a default, listed in the script's header. The first live run on 2026-10-16 took ca. 40 seconds.

## Sandbox check

`monitoring/sandbox-check.sh` proves the isolation of [sandbox.md](sandbox.md) from the sandbox's own
side. For each member of the group `sandbox` it runs, as that account (`as_sandbox` in `lib.sh`):

| Probe | Default | Status if it connects or passes |
|---|---|---|
| `SANDBOX_CLOSED_TCP` | every host loopback listener (25, 2019, 2201, 2202, 2211, 8000-8008) on IPv4 and `::1`, and `sdwa5.org:22` | CRIT |
| `SANDBOX_CONTAINER_PROBES` | `shopware_db:3306 vaultwarden:80`, IP read from the root daemon | CRIT |
| `SANDBOX_PRIVATE_PATHS` | `.env`, `secrets`, `vaultwarden-data`, `paperless-home-media`, `database-backup`, `/root`, `/var/lib/docker`, `docker.sock`, each with `test -r`, `-x`, `-w` | CRIT |
| `SANDBOX_OPEN_TCP` | `sdwa5.org:443 1.1.1.1:443` | WARN if it does **not** connect |

Independent of members, any git-ignored path or `.git` of `/opt/docker` open to "other" and any sandbox
home not mode 700 is CRIT. Without members the line reads `OK  no sandbox accounts; private data
closed`. Each probe times out after `PROBE_TIMEOUT` (2) seconds. It runs inside `vps-health.sh` and
`security-recheck.sh --host`, so nothing extra is installed.

## IPv6 reachability log

The reviewed SEC-28 observation window spans 2026-10-17 18:10:01 to 2026-10-18 18:22:01
Europe/Berlin. The review contains 1452 valid, ordered samples over 24 hours 12 minutes, without
duplicate minutes. The single missing sample, 23:36 on 2026-10-17, matches the planned reboot
(boot time 23:36:25).

| Observation | Samples | Interpretation |
|---|---:|---|
| Both external IPv6 targets failed, IPv4 replied | 2 | 18:11 on 2026-10-17 with neighbour `PROBE`, during the initial single-request collection; 14:03 on 2026-10-18 with neighbour `REACHABLE`, after the two-request probe was deployed |
| Only one IPv6 target failed | 11 | Target-specific loss; not evidence that all IPv6 connectivity failed |
| IPv4 failed while both IPv6 targets replied | 4 | Separate control-target loss; not an IPv6 outage |

The targets were Google `2001:4860:4860::8888` and Cloudflare `2606:4700:4700::1111`. They failed
in 3 and 12 samples respectively. At 14:03 both failed while the IPv4 control replied in 3.69 ms;
the Google target replied in the preceding and following minutes. Both IPv6 targets last replied
together at 13:59 and next at 14:05. These samples do not establish a six-minute outage: several
intervening samples reached Google, and the probes run sequentially once a minute.

Failures occurred with `REACHABLE`, `DELAY` and `PROBE` neighbour states; there is no exclusive
correlation with `PROBE`. The 14:03 observation, together with the earlier inbound and outbound
measurements recorded in TODO #6.3, supports a Contabo support request. A private German draft and
the raw evidence have been retained; submission remains with the operator.

The temporary cron definition and its installation instruction are retired. After preserving the
final log, remove `/etc/cron.d/ipv6-watch` and `/var/log/sdwa5-ipv6.log` on the host. The script
[`ipv6-watch.sh`](../monitoring/ipv6-watch.sh) remains available for manual measurements with
`IPV6_WATCH_LOG` pointing to a new evidence file. It records external IPv6 probes, the neighbour
state of `fe80::1` and an IPv4 control. The gateway is not pinged, because neither `fe80::1` nor the
next hop answers echo requests even while IPv6 works. Each probe sends two requests; the initial
single-request startup failure is kept separate from the later two-request evidence.

## Page counts

[`page-counts.py`](../monitoring/page-counts.py) runs every night and keeps one line per day and site in
`/opt/docker/page-counts/pages.tsv`, for good and in the restic backup:

```bash
column -t /opt/docker/page-counts/pages.tsv
```

| Column | Counts |
|---|---|
| `opened` | HTML pages served, those for search engines, the health check and other programs included |
| `in_browser` | pages that a browser really ran, seen by a file that only the script of the page asks for |

`in_browser` is the number to look at. In the shop and the docs that file is `/widgets/checkout/info`, which the header asks
for on every page, and in Speaker Simulator 5 `/php/php.wasm`, once per visit. Both are pages, not people, because telling
people apart would need personal data. The script reads the [access logs](caddy.md#access-logs), which the privacy page
names, and keeps sums only, so there is nothing to add there.

Playwright calls itself `HeadlessChrome` and is left out. Other test programs of ours count. On 2026-12-29 one address
made 4,837 of 4,954 such requests, while the days before 2026-12-24 have 2 to 25, so the days from 2026-12-24 to 2026-12-30
mostly show our own tests.

## Shopmon

[Shopmon](https://shopmon.fos.gg) is an external service of FriendsOfShopware. It scrapes the shop's Admin
API hourly and mails ripper@sdwa5.org when the shop turns red or a scrape fails. It logs in through the
integration `a1b2c3d4e5f6789012345678901234ab` with the role `frosh_shopmon_role`. `FroshTools` 3.17.2 or
later rewrites that role's privileges on every plugin install and update
([shopware/plugins.md](shopware/plugins.md)). Its requests carry the user agent `Shopmon` in
`/var/log/caddy/access-sdwa5.org.log`, and a 403 there means a missing privilege. Its SBOM check reports
Composer security advisories, which GitHub Dependabot does not raise for this repository, because most
of them come only from FriendsOfPHP/security-advisories.

## Installation

```bash
cd /opt/docker
git pull --ff-only
apt install sqlite3
install -m 644 -o root -g root monitoring/cron.d/vps-health              /etc/cron.d/vps-health
install -m 644 -o root -g root monitoring/cron.d/vaultwarden-db-backup   /etc/cron.d/vaultwarden-db-backup
install -m 644 -o root -g root monitoring/cron.d/database-backup         /etc/cron.d/database-backup
install -m 644 -o root -g root monitoring/cron.d/vaultwarden-autoupdate  /etc/cron.d/vaultwarden-autoupdate
install -m 644 -o root -g root monitoring/cron.d/shopware-worker         /etc/cron.d/shopware-worker
install -m 644 -o root -g root monitoring/cron.d/page-counts             /etc/cron.d/page-counts
# Not installed while Chimo Diazz is switched off (since 2026-10-24). They still assume the root
# daemon and come back with the TODO proposal for its return through its sandbox, docs/chimodiazz.md.
# install -m 644 -o root -g root monitoring/cron.d/chimodiazz-worker     /etc/cron.d/chimodiazz-worker
# install -m 644 -o root -g root monitoring/cron.d/chimodiazz-deploy     /etc/cron.d/chimodiazz-deploy
mkdir -p /var/lib/vps-health
/opt/docker/monitoring/vaultwarden-db-backup.sh
/opt/docker/monitoring/database-backup.sh
/opt/docker/monitoring/vps-health.sh --test-mail
```

Cron output goes to the journal under the tags `vps-health` and `vaultwarden-autoupdate`, which is
already size-capped by the runbook in [maintenance.md](maintenance.md), so nothing new needs
rotating:

```bash
journalctl -t vps-health -n 50
journalctl -t vaultwarden-db-backup -n 50
journalctl -t database-backup -n 50
journalctl -t vaultwarden-autoupdate -n 50
```

## Tests

```bash
tests/run.sh          # bats suite plus shellcheck, both in Docker
```

The suite stubs `docker`, `docker-compose`, `curl`, `sqlite3`, `systemctl`, `df` and `hostname`, and drives the
clock through `FAKE_NOW`, so the whole backoff schedule is verified in under a second without
waiting days and without touching a real host. `tests/run.sh` installs GNU coreutils into the
throwaway bats container, because the Alpine base ships busybox `date`, which cannot parse the
timestamps the scripts read out of the restic log.

`tests/security-recheck.bats` uses its own stubs in `tests/stubs-recheck/` (`curl`, `docker`, `git`,
`nc`, `ssh`), modelled on the measured state of 2026-10-15, because the shared stubs model other scripts.
`tests/account-check.bats` and every suite that runs the account check read a fixture `/etc` and root
key file from `make_account_etc` in `tests/test_helper.bash`, since the bats container's own `/etc`
would not pass; `tests/run.sh` adds `openssh-keygen` for the fingerprints. The recheck suite also seeds one
clean access log per site under `ACCESS_LOG_DIR`.

## Limitations

Both jobs run on the monitored host. If the VPS is off, or cron is dead, or the network is gone, the
host itself sends nothing. The dead-man's switch below covers `vps-health.sh` from outside.
