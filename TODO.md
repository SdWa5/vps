1. automatic provisioning and deployment (ca. 8 Stunden)

    today only the vaultwarden **image** updates itself, daily, via
    [monitoring/vaultwarden-autoupdate.sh](monitoring/vaultwarden-autoupdate.sh). everything in this
    repo, so compose files, monitoring scripts and cron entries, reaches the vps only when someone
    runs `git pull` in `/opt/docker` by hand. a merged commit therefore does nothing until deployed
    manually, which is the same silent-drift class the monitoring work removed for image versions.

    decided on 2026-09-03: push-based github action. a pull-based self-update cron job on the vps was
    the cheaper alternative at ca. 2 Stunden 30 Minuten and was considered and rejected, because the action gives
    a deployment record per merge and gated deploys. do not re-open that comparison without a reason.

    1. move credentials from vps to [docs/vaultwarden.md](docs/vaultwarden.md)
    2. github action on merge to main:
        1. pull credentials from vaultwarden
        2. provision vps (idempotent), calling the idempotent `tools/sandbox/sandbox.sh prepare-host` and
           `create` for every sandbox ([docs/sandbox.md](docs/sandbox.md))
        3. deploy to vps (upload from within github action to vps)
        4. cd /opt/docker && docker-compose pull && docker-compose up -d
    3. blocked on 1.1, which is circular: the action needs an ssh deploy key or equivalent to reach
       the vps, and the credentials it would read live in the vault it is deploying. break the loop by
       storing the deploy key as a github secret directly, not via vaultwarden
    4. a config deploy touches every service at once, unlike the vaultwarden image update which
       touches one. it needs the same discipline as
       [monitoring/vaultwarden-autoupdate.sh](monitoring/vaultwarden-autoupdate.sh): health-check
       after apply, and on failure `git reset --hard` to the previous commit plus a loud mail
    5. re-check push against pull before planning. a push deploy puts a root-capable ssh key into github
       secrets, and the decision of 2026-09-03 predates SEC-34
    6. the deploy step ships the shop image with `tools/shopware/image.sh ship` (or a registry pull) and runs
       `tools/shopware/deploy.sh` before any unscoped `docker compose up -d`, because only `deploy.sh` runs
       the migrations before the container switch and switches maintenance itself for a new core version,
       see [docs/shopware/image.md](docs/shopware/image.md#deploy)
2. connect google drive <-> [docs/dolibarr.md](docs/dolibarr.md) <-> shopware if possible
    1. **the dolibarr half now has a read path.** [tools/dolibarr/doli.sh](tools/dolibarr/doli.sh)
       reads the rest api with a dedicated api user, see
       [docs/dolibarr.md](docs/dolibarr.md#api-access). shopware's read side is already documented in
       [docs/shopware/admin-api.md](docs/shopware/admin-api.md). what is missing is the drive side and
       a decision on what should actually flow between the three, because "if possible" was never
       turned into a list of records (`decision`, ca. 1 Stunde)
    2. **the write path exists now for person records**, see
       [tools/dolibarr/set-address.sh](tools/dolibarr/set-address.sh). setup values stay a ui job,
       because `/setup/company` is `GET` only, measured against the live instance on 2026-09-14
    3. **the projects, tasks and tickets write path exists too**, see
       [tools/dolibarr/sync-pm.sh](tools/dolibarr/sync-pm.sh) and
       [docs/dolibarr.md](docs/dolibarr.md#projects-tasks-and-tickets). the backlog is a gitignored
       json spec, because the real one names people and links private documents. the script creates
       and updates and never deletes. it closes, cancels and reopens tickets through the PmTools
       module since 1.77.0, while closing a task stays a ui job. every run ends with a read back of
       tickets closed in the ui and tickets the spec does not name, since 1.82.0
3. [docs/shopware/TODO.md](docs/shopware/TODO.md)
4. maybe add nextcloud (docker-compose.yml). It may later take the household's working files and the live Google
   files of the Shared Drive "Ripper privat", while Paperless stays the archive of finished documents
5. [docs/minecraft.md](docs/minecraft.md)
    1. auto-detect minecraft version from the mods in the modlist (the docker minecraft server in use already has
       this functionality, but it had a bug; that should be fixed by now)
    2. 35 of the 63 tracked files under `minecraft-data/config/` are luckperms translation files,
       downloaded artifacts in 27 languages rather than configuration. every file under
       `minecraft-data/` arrived in one commit and none has been edited since, so nothing
       there is hand-maintained. untracking the translations is cleanup with no security value, and it
       makes the next `git pull` on the host delete them, so it is not free (ca. 10 Minuten)
    3. `ops.json` and `whitelist.json` are tracked and hold **five** distinct Minecraft usernames with
       their UUIDs, not four. counted on 2026-09-13: `bestcodename`, `Boehmb0Ss`, `DCXI`, `Emirgfk`
       and `NABI`, several of them appearing twice with an offline and an online uuid. the same names
       are already in `docker-compose.yml` under `OPS` and `WHITELIST`, which is where the image reads
       them from, so untracking the two json files alone would change nothing. these are pseudonyms
       rather than real names and no credential, so it is a disclosure decision for the owner and not
       a leak. **one of the five reads like a surname with digits in it**, which is the only one worth
       a second look before this is settled (`decision`)
6. security follow-ups from the 2026-09-07 ssh hardening ([docs/ssh-hardening.md](docs/ssh-hardening.md))
    1. move the accounts still on pbkdf2 to argon2id. the kdf is per-account and only its holder can
       change it, so this is a message to those people rather than an action here. **which accounts
       they are and what they hold is deliberately not written down**, here or in
       `sdwa5/docs/services.md`, because read beside a reachable `vault.sdwa5.org` it names the soft
       target and prices it. the admin panel has it for anybody who should (ca. 10 Minuten)
    2. finish the emergency access enrolment with the new member, in progress since 2026-09-08, so the
       org has a recovery path that does not depend on one master password. the grantee count is the
       thing to check in the admin panel and is not written down here, for the same reason as 6.1
       (ca. 15 Minuten)
    3. ipv6 drops out for minutes at a time and recovers on its own. the first time was 2026-09-08 and
       the second was 2026-10-15, from at least 01:43 to 01:52 Berlin time. measured during the second:
       the host kept its address and its static default route via `fe80::1`, echo requests and tcp syns
       left `eth0` with the right source, and the gateway answered neighbour discovery from ca. 01:47,
       yet tcpdump saw no reply or icmp error come back. the next hop `2a02:c206::1eaf` did not answer
       either. from outside, the home line and the company vpn exit both failed while their own ipv6
       controls worked. the host firewall is ruled out, because tcpdump reads ingress before netfilter
       and a firewall restart at 01:53 reproduced nothing over three minutes. no aaaa record is
       published, so no site was affected. **it happened a third and a fourth time on 2026-10-16**, around
       03:40 and 15:35 Berlin, each for ca. 25 s: inbound probes and the host's own outbound v6 failed while
       `fe80::1` sat REACHABLE in neighbour discovery, and ipv4 was unaffected. dockerd's `disable_ipv6`
       lines at container starts (02:21-02:46 and 15:14) are not a measured cause. so the trigger for the
       contabo ticket is reached. the 24-hour SEC-28 review on 2026-10-18 has 1452 samples and confirms
       a further both-target failure at 14:03 with ipv4 working and neighbour REACHABLE. the raw evidence
       and a German Contabo draft are retained privately; the temporary cron is retired. the remaining
       action is for the operator to submit the request, then track Contabo's answer. see the
       [measurement result](docs/monitoring.md#ipv6-reachability-log) (ca. 10 Minuten)
    4. **DONE on 2026-09-13.** `/opt/docker` had been unable to pull since the 2026-09-12 move: its
       `origin` still named the deleted personal repository and its `HEAD` was a pre-rewrite commit
       that existed nowhere. Nothing noticed, because deploys are manual. It now tracks
       `git@github.com:SdWa5/vps.git` at 1.32.0, `git pull --ff-only` succeeds unattended, and all six
       containers stayed up throughout, since the change touched only documentation and no compose
       file, monitoring script or hardening config.

       **Two things had to be fixed before the remote worked, and both are worth keeping.**

       **The organization disallowed deploy keys.** `deploy_keys_enabled_for_repositories` was `false`
       on `SdWa5`, which is GitHub's default for a new organization, so no key could be added to any
       repository in it. A personal repository has no such setting, which is why this only appeared
       after the move. It is now `true`. That is an organization-wide loosening and it is the right
       one here, because the alternative is a personal access token in a file on a public-facing host,
       where a deploy key is read-only and reaches exactly one repository.

       **The old deploy key could not be re-registered.** Deleting the personal repository took its
       deploy key with it, and GitHub then refused the same public key everywhere with
       "key is already in use" although it appears on no repository and on no account we can see. A
       fresh keypair `id_ed25519_sdwa5vps` was generated on the host instead and registered read-only,
       and `/root/.ssh/config` points at it. The dead `id_ed25519_deploy` pair was removed from the host on
       2026-09-13, after checking that nothing referenced it and that its public half was not in
       `authorized_keys`, so it granted no inbound access either.

       **The old key is attached to the soft-deleted repository, and that is the whole of "key is
       already in use".** Diagnosed 2026-09-13 from four observations that one explanation fits: on
       2026-09-13 the key still authenticated and GitHub greeted it `Hi bestcodename/sdwa5-vps!`, which
       is the greeting for a deploy key rather than an account key; that repository answers 404; the key
       is on none of the seven repositories this account can admin and on no account key; and GitHub
       refuses to register it anywhere. A deleted repository is restorable for 90 days, so its record
       and its deploy keys survive the delete while the REST API already reports 404.

       It is **not a security problem**. It is a read-only key on a repository that serves nothing, and
       its only private half was removed from this host on 2026-09-13. The registration lapses on its
       own when the retention window closes, around **2026-12-11**. The test that confirms the
       diagnosis is to try adding fingerprint `SHA256:9cc+0NXJEYRo7xyJ2WeTAFQbE94nDbCap3kgNdX39IU` as a
       deploy key in mid-December; if it is accepted then, this was the cause (`decision`, ca. 5 Minuten)

    5. **Six deleted repositories are still restorable, so the pre-rewrite history is unreachable rather
       than destroyed.** This is the one place the go-public work overstated itself, corrected
       2026-09-13. `bestcodename/sdwa5`, `sdwa5-vps` and `sdwa5-3d` were deleted on 2026-09-12, and
       `SdWa5/docs-old`, `vps-old` and `3d-old` on 2026-09-13. GitHub restores a deleted repository
       within 90 days, so every one of them can be brought back until roughly **2026-12-11**, with the
       private email address in 74 commits and the board members' names in theirs.

       **What the verification actually proved.** Fetching a pre-rewrite SHA from each new repository
       returns `not our ref`, with a control fetch proving the test works. That establishes that the
       live repositories do not serve those objects, which is the risk that mattered, because a reader
       holding an old hash cannot pull it. It does not establish destruction, and "cache cleared" was
       written as though it did.

       **It is not a publication blocker.** Restoring needs owner or organization-admin credentials, so
       there is no route to it from outside. What it does change is the honesty of the claim: for an
       exercise about other people's personal data, "GitHub retains a restorable copy until December"
       is a different sentence from "it is gone". Decided on 2026-10-17: the window closes on its own,
       and after 2026-12-12 a check confirms that the six are gone from
       <https://github.com/settings/repositories> and the organization's equivalent, together with the
       deploy key test in 6.4 (ca. 5 Minuten)

       **A history rewrite breaks this again**, because the host's `HEAD` stops existing. The repair is
       `fetch` plus `reset --hard` and never a re-clone, since `/opt/docker` carries the untracked
       runtime state of the whole stack, `minecraft-data` alone being 6.9 GiB. Check the deletions with
       `git diff --name-status HEAD origin/main` first; a tracked file that has since become untracked,
       as `minecraft-data/server.properties` once was, gets removed by the reset whatever `.gitignore`
       says afterwards.
7. **the Chimo Diazz deploy cannot install a plugin that is not already in the checkout**
   ([docs/chimodiazz.md](docs/chimodiazz.md)). `monitoring/chimodiazz-deploy.sh` runs
   `plugin:refresh`, `plugin:update`, `theme:compile` and `cache:clear`, and deliberately no
   `composer install`. A theme change therefore deploys itself, while a plugin that
   `chimodiazz/website` requires through composer, or one bought in the Shopware store, has to be
   installed on the host by hand. That breaks the property the rest of this pipeline has, namely that
   the shop's state follows from the repository. Raised on 2026-09-16, when a dark mode plugin came
   up. Dark mode itself belongs in the theme's own scss rather than here.

   Two halves, and they are separate decisions:

    1. composer requires from the plugin. running `composer install` in the container on every deploy
       is the obvious move and the dangerous one, because it reaches the network from a production
       shop, it can fail halfway, and the rollback would have to undo it as well. A safer shape runs
       it only when `composer.lock` moved, behind the same rollback, with the vendor directory
       snapshotted first (ca. 3 Stunden)
    2. store-bought plugins. These come from `packages.shopware.com` through composer, which
       `sdwa5.org` does since 2026-10-01 with its own shop token in an untracked `auth.json`, see
       [docs/shopware/plugins.md](docs/shopware/plugins.md). Chimo Diazz would need the composer
       token of its own shop, and installing it on deploy is then the same question as half 1. What
       is still wanted is a check that alerts when a plugin lands in `custom/plugins/` through the
       admin's plugin manager instead, because that one is locked as a path and not reproducible
       (ca. 2 Stunden)
   Settled by #35, whose image build runs `composer install` once per release instead of on the
   live shop.
8. **Chimo cannot see what his own deploy did.** Deployment is a pull from this side, so a push into
    `chimodiazz/website` is handed over and then goes quiet. `monitoring/chimodiazz-deploy.sh` runs
    every five minutes, writes no state file and no log that anything off this host can read, and its
    only output is a mail to the monitoring recipient when a run fails. Read in the script on
    2026-09-17, where those seven `send_mail` calls are the whole of it. His cloud Claude Code session
    therefore has no way to learn which commit is checked out, whether the last `theme:compile`
    succeeded, or why a rollback happened, and the admin API and the `Chimo agent MCP` integration
    reach the shop's data while saying nothing about the deploy. Raised on 2026-09-17.

    **The constraint is that whatever is granted reaches this one instance and nothing else.** A shell
    account is what that rules out, because `/opt/docker` carries every service in this repository. It
    does not rule out SSH itself, which is proposal 1 below. A reader on the monitoring mailbox is
    ruled out as well, because `MONITOR_MAIL_TO` is one address for the whole host and receives the
    health, backup and vaultwarden mails too.

    Four proposals, and they are alternatives rather than steps:

    1. **a forced-command SSH key that can only talk to this instance.** Measured on the host on
       2026-09-17, the ground is favourable. sshd has no `AllowUsers`, no `AllowGroups`, no
       `DenyUsers` and not a single `Match` block, `PasswordAuthentication` is already `no`, the
       `docker` group exists with **zero members** because everything here runs as root, and the only
       human uid is `admin` at 1000 with `/usr/sbin/nologin`. The shape is then a fresh account with
       no password and no `sudo` group membership, his own public key in its `authorized_keys` behind
       `restrict,command="…"`, a `Match User` block that repeats `ForceCommand`, `PermitTTY no` and
       `AllowTcpForwarding no` so that an edited `authorized_keys` cannot widen it, and one
       `/etc/sudoers.d` line naming a single root-owned helper with no wildcard in it. Since 1.105.0
       `AllowUsers root relay` and the relay `Match` block exist, so the account joins that list and its
       `Match` block goes next to the relay one at the end of `10-hardening.conf`. Since 2026-11-17 the
       account exists as the sandbox account `chimodiazz` ([docs/sandbox.md](docs/sandbox.md)), so the
       key would go on it.

       **The `docker` group is not the way in and staying out of it is the whole point**, because a
       member of it bind-mounts `/` into a container and is thereby root on this host. The wrapper
       maps a verb out of `SSH_ORIGINAL_COMMAND` onto a fixed `case` and hands the privileged half no
       string it received from the network, and it names `chimodiazz_shopware` and `chimodiazz-src`
       literally, so nothing it can be asked for reaches vaultwarden, dolibarr, minecraft or the
       `sdwa5.org` shop. The verbs worth having are the deploy state, the tail of the last run, a
       `--force` redeploy under the lock the script already takes, and an allowlist of exact
       `bin/console` subcommands.

       This is the only proposal that lets him act rather than only watch, and it opens no new public
       endpoint and puts no token on a public name. What it costs is a shell script parsing a remote
       string, where a quoting bug is root, so it is also the one that has to be written carefully and
       covered by the `tests/` suite. The private half would live wherever his cloud session keeps it,
       which is the weakest part of the arrangement and the reason the scope is drawn this tightly,
       because losing that key should cost the shop and nothing else. Revocation is one line out of
       `authorized_keys`. **Worth doing in the same pass is an `AllowGroups`**, since today any
       account on this host that has a key can log in, and that was acceptable while there was only
       one such account (ca. 3 Stunden)
    2. **a status file that the deploy script writes and Caddy serves.** Each run would record the
       branch, the commit, the timestamp, the outcome and, on a failure, the tail of the command that
       failed, as JSON somewhere under `/opt/docker`, and a `handle` in the `chimodiazz.sdwa5.org`
       block would serve that one path behind a bearer token. It reads nothing outside this instance,
       it opens no port and no account, and an agent can poll it. What it needs deciding first is
       whether commit hashes and build error output are fit to sit behind a single static token on a
       public name, and whether a failing `theme:compile` may quote plugin source. The state file is
       worth building either way, because proposal 1 wants the same data to print (ca. 1 Stunde 30 Minuten)
    3. **the same result written back to `chimodiazz/website` as a commit status**, which is where he
       is looking anyway and where an agent reads it without any new endpoint. It costs a token with
       write access to a repository this host does not own, which inverts the read-only direction that
       the pull deployment was chosen for in the first place. That is the reason to expect this one to
       be rejected rather than a detail to solve (ca. 2 Stunden)
    4. **a second recipient for this script alone**, by setting `MONITOR_MAIL_TO` in
       `/etc/cron.d/chimodiazz-deploy` rather than in `.env`, so the deploy mails reach him and the
       rest of the host's monitoring does not. It is the cheapest of the four and it closes the human
       half only, because a mailbox is not something his session reads (ca. 15 Minuten)
9. **Paperless-ngx follow-ups** ([docs/paperless.md](docs/paperless.md)). Two instances, one for the
    Verein and one for the household, live on prod since 2026-10-16 (ca. 1 Stunde 10 Minuten for what is left)
    0. the second household account logs in to paper.ripper.sdwa5.org once and enrolls TOTP (priority low,
       ca. 5 Minuten). It is a confirmed member of the household Vaultwarden organization since 2026-11-04, which
       holds the household logins. All other logins have TOTP since 2026-10-16
    1. maybe fork paperless-ngx into the SdWa5 organization rather than running the upstream image
       unchanged. Nothing asks for a code change yet, so a fork is worth it only once one does,
       because every upstream release then has to be merged by hand (`decision`)
    2. make the fork public. Paperless-ngx is GPL-3.0, and publishing the modified source keeps the
       fork in line with it and with the plan to take all sdwa5 repositories public
    3. photograph all paper documents and upload them, Verein papers to paper.sdwa5.org and household papers
       to paper.ripper.sdwa5.org. A Paperless mobile app uploads straight from the phone, and the uploader
       becomes the owner. Household papers may go in, because the Contabo panel login, which reaches both
       instances, has 2FA enabled. The effort depends on the size of the pile, which is not counted yet.
       Files already on disk go in with `tools/paperless/upload-tree.sh`
10. **BankSync follow-ups** ([docs/dolibarr.md](docs/dolibarr.md#custom-modules)). Live since 2026-10-05,
    at v1.4.0 since 2026-10-26 and still in dry run, account 4 mapped, daily job at 06:00 UTC, queue mail
    to mail@sdwa5.org. The Thomann purchase of 2026-10-16 is booked as SI2610-0001 with its Beleg, and the
    PayPal account stands at 190.28 € like PayPal. Module work is in
    [sdwa5-banksync/TODO.md](https://github.com/SdWa5/banksync/blob/main/TODO.md)
    1. `BANKSYNC_AUTOPOST_ENABLED` stays off for now, decided 2026-10-27, and may be switched on later. On, then a shop purchase gets its supplier
       invoice with PayPal's reference and is booked the next morning, and it waits in the queue as
       "Beleg missing" until the PDF is uploaded. Left off, it waits for a person, who books it with the
       real invoice number through `POST banksync/transactions/{id}/supplierinvoice`
11. **the share links in the Chimo Diazz offcanvas menu share the site root on every page.** measured on
    2026-10-06 on a subpage of chimodiazz.sdwa5.org, where the share aside linked the subpage and the
    offcanvas linked `https://chimodiazz.sdwa5.org/`. the offcanvas is rendered inside the ESI header
    sub-request, so the request it reads its URL from is the header's own. the SdWa5Theme avoids it with a
    share row in the main content. the fix belongs in `chimodiazz/website`, by moving the offcanvas share
    links into the main content the same way or by dropping them. its aside builds the URL from
    `sw-storefront-url` and `resolved-uri`, which on sdwa5.org gave the technical `/navigation/<id>` path,
    so the aside probably shares the same wrong URL wherever Chimo Diazz has SEO URLs. SdWa5Theme 1.0.4 uses `sw-sales-channel-absolute-base-url` and
    `sw-original-request-uri` instead (ca. 15 Minuten)
12. also host gitlab myself (priority high since 2026-11-08, in a sandbox, [docs/sandbox.md](docs/sandbox.md)) and email (priority medium to low)
    Sizing basis measured 2026-11-17 with 2343 MB available before: an idle rootless daemon costs ca. 111 MiB
    (`user-1001.slice` `MemoryCurrent`), the running dockware shop ca. 575 MiB anonymous plus 63 MiB shmem;
    the slice's 1536M cap filled with reclaimable page cache without an OOM kill.
    Headroom measured 2026-11-17 18:43: 2.4 GiB RAM available of 5.8 GiB, 45 GB disk free of 99 GB, load 0.5 on
    4 cores. GitLab needs more RAM than that, Forgejo or Gitea fits. Contabo upgrades offered the same day (current
    VPS 1 NVMe 4 cores, 6 GB, 100 GB NVMe, €9.64 a month with Auto Backup): Cloud VPS 6 NVMe 6 cores, 12 GB,
    100 GB NVMe for €13.81; Cloud VPS 6 SSD 12 GB, 200 GB SSD for €12.92; Storage VPS 30 6 cores, 18 GB, 1 TB SSD,
    no snapshots for €16.66; Cloud VPS Plus 4 8 GB, 150 GB NVMe for €19.05. Live migration keeps the data and
    takes up to 48 hours. Downgrades are impossible.
    - **GitLab CE**, decided on 2026-11-21 over Forgejo, because the owner knows it from work and its CI dialect
      carries over. Measured the same day: 2178 MiB available, so GitLab's memory-constrained minimum (2.5 GB) does
      not fit without more RAM. Consequences for the plan: pull mirroring is a Premium feature, so GitLab becomes the
      primary and push-mirrors to GitHub; 10 private repos have 18 GitHub workflows to port or keep on the GitHub
      mirror (ca. 3 Stunden); the employer's CI/CD components are licensed `proprietary`, so only the know-how
      carries over; upgrades must pass the required stops x.2, x.5, x.8 and x.11
    - (decision) **Host**, open since 2026-11-21. Options: an own Hetzner Cloud CX33 (4 vCPU, 8 GB, 80 GB, ca.
      €8.49 net plus €0.50 IPv4 a month by third-party listings after Hetzner's 15.06.2026 price change, billed
      hourly, separate from Vaultwarden), or this VPS upgraded to Cloud VPS 6 NVMe (+€4.17 a month, irreversible,
      GitLab in a rootless sandbox next to Vaultwarden, omnibus rootless untested). Employer infrastructure (an old
      Hetzner VPS or a Proxmox VM) is possible but not preferred. The plan follows the choice (ca. 30 Minuten)
13. **host the sdwa5.org dns ourselves** (priority low, ca. 4 Stunden). today the domain and its dns sit
    at squarespace, and squarespace has no dns api. checked on 2026-10-16: it offers commerce apis only,
    its reseller apis are for approved partners, and its dns page drives an undocumented internal
    endpoint. every record is therefore a hand step in the squarespace ui
    1. the goal is an authoritative server with an api on the vps, e.g. powerdns with its http api in
       a container, and the zone as code in this repo behind a dry-run-by-default sync script like
       [tools/dolibarr/sync-pm.sh](tools/dolibarr/sync-pm.sh)
    2. it needs a secondary nameserver off the vps, because otherwise a dead vps also takes down the mx
       lookup for the google workspace mail. port 53 over udp and tcp opens on the firewall, and the
       server answers authoritatively only and with response rate limiting
    3. dnssec is off today (no ds, no dnskey), so the nameserver switch needs no key rollover
    4. a zone cannot be listed over dns, so the squarespace page is the inventory. visible from outside
       on 2026-10-16 were a records for the apex, `vault`, `erp`, `chimodiazz`, `paper` and
       `paper.ripper`, mx `1 smtp.google.com`, the apex txt `sw-domain-hash` and spf, and the
       `google._domainkey` dkim. there is no `www`
    5. deSEC (deSEC e.V., Berlin, free, rest api, tokens scoped per rrset) was considered as an api
       interim and set aside on 2026-10-16, because self-hosting is the goal
    6. side finding. no `_dmarc` record exists
14. optimize memory and swap ([docs/infrastructure.md](docs/infrastructure.md#memory--swap)) (priority medium).
    zram and the swapfile overflow are already set up, and zswap is unavailable because the debian cloud
    kernel is built without it
    1. tune the sysctls for zram first. `vm.swappiness=60` and `vm.page-cluster=3` are still the debian
       defaults, while a zram-first setup usually runs a swappiness of ca. 100 to 180 and
       `page-cluster=0`, because readahead from compressed ram buys nothing. measure swap use and
       latency before and after rather than taking the values on trust
    Measure again after the SEC-31 cutover. On the mirror the image used 227 MiB and `shopware_db` 491 MiB.
15. **FOSS Dolibarr module for ticket dependencies and merges** (priority medium,
    [docs/dolibarr.md](docs/dolibarr.md#projects-tasks-and-tickets)). This becomes phase 3b of the
    PmTools module ([SdWa5/dolibarr-pmtools](https://github.com/SdWa5/dolibarr-pmtools)), live on
    production since 2026-10-16, and targets Dolibarr 24 rather than 23.0. Dolibarr has no
    ticket-to-ticket relation, so "blocks / blocked by" and merges are message lines today. The module
    adds a `blocks` relation with a block on the ticket card and in the list, a merge action that moves
    the message and closes the merged ticket, and REST endpoints so `sync-pm.sh` can write both.
    Publish it as an open-source module, deployed like BankSync via
    [tools/dolibarr/deploy-module.sh](tools/dolibarr/deploy-module.sh)
    1. check Dolistore and GitHub for an existing module first (ca. 15 Minuten)
    2. build, test against the 23.0 image and publish (ca. 12 Stunden)
16. **migrate the remaining Dolibarr workarounds into module endpoints**
    ([docs/dolibarr.md](docs/dolibarr.md#custom-modules)). The rule is to extend Dolibarr through its
    own module mechanism, never around it, and to migrate each workaround when its area is touched.
    Three remain
    1. the company address. `/setup/company` is `GET` only, so the address of the Verein itself is a
       ui job beside [tools/dolibarr/set-address.sh](tools/dolibarr/set-address.sh), which covers
       person records only. a PmTools route or a small module of its own would write it (ca. 1 Stunde 30 Minuten)
    2. the `sdwa5-inventur` tools that pipe PHP through `docker exec`, namely the auslagen import, the
       kassenbuch and subscription dumps and the PayPal history. each becomes a module endpoint or a
       BankSync feature (ca. 8 Stunden)
    3. editing a membership subscription, which today is a recipe around `Subscription::update()`
       because the ui refuses reconciled lines and rewrites bank line dates. a module endpoint would
       wrap that call with its checks (ca. 2 Stunden)
17. **bring the Chimo Diazz shop back on the production image's core version and PHP 8.5** ([docs/chimodiazz.md](docs/chimodiazz.md))
    (ca. 1 Stunde 30 Minuten). It is switched off since 2026-10-24 and still runs 6.7.11.1 on PHP 8.2.31. The way
    back (`PHP_VERSION=8.5`, the mitigation ini mount, the cron files, the monitoring defaults and the
    Caddy proxy) is listed at the top of docs/chimodiazz.md. `composer audit --locked` with the vendored
    Composer reported 24 advisories in 9 packages on 2026-10-16. The procedure is the main shop's in
    [docs/shopware/infrastructure.md](docs/shopware/infrastructure.md#updating-shopware-on-dockware-2026-10-16).
    The mirror runs only the production image since SEC-31, so a dockware rehearsal needs a container of its own. The site comes from
    the private `chimodiazz/website`, so the new lock presumably has to land there and needs Chimo's side
    Superseded by #35 if that lands first; the dockware route stays the fallback. Either way the return
    starts with the proposal "Chimo Diazz's return through its sandbox" at the end of this file.
18. **Paperless AI features with a local model** ([docs/paperless.md](docs/paperless.md)) (ca. 2 Stunden).
    Paperless-ngx 3.x offers AI suggestions and a document chat behind `PAPERLESS_AI_ENABLED`, with Ollama
    as one of its backends, and both instances run with it off. `docker-compose.yml` already holds an
    `ollama` service as the inactive profile `ollama`, loopback-only on a network of its own. Paperless
    would need a network path to it, and document text would then never leave the VPS. RAM is the open
    question, because a model next to two shops and two Paperless instances on 5.9 GB needs measuring
    before it is switched on
19. **the Chimo Diazz shop never delivers a mail** ([docs/chimodiazz.md](docs/chimodiazz.md#dockwares-bundled-tools-were-public-and-are-not-any-more))
    (ca. 45 Minuten). Measured 2026-10-16: its `core.mailerSettings.emailAgent` is empty, so
    Shopware falls back to `.env`'s `MAILER_DSN=smtp://127.0.0.1`, which is dockware's MailCatcher. Order
    confirmations and password resets land there. Give it the main shop's relay settings, check that the
    Workspace relay accepts its sender address, send a test mail, then set `SDWA5_STOP_MAILCATCHER=1` for
    it in `projects/chimodiazz/docker-compose.yml` and adjust `CLOSED_LISTENERS` in `monitoring/security-recheck.sh`
    With #35 the relay settings become a step of Chimo's return, and the MailCatcher fallback disappears.
20. **a shared org IT mailbox it@sdwa5.org as the only monitoring recipient** ([docs/monitoring.md](docs/monitoring.md))
    (priority medium, ca. 25 Minuten). Since 2026-11-03 `MONITOR_MAIL_TO` in the vps `.env` lists the private
    Gmail address alone. Change the default in `monitoring/lib.sh` and `.env.example` to it@sdwa5.org and drop
    the `.env` line. Whether the mailbox exists is unchecked; if not, it gets created first, as a Workspace group
    or shared inbox. Measured 2026-11-03: no file under `/etc/cron.d` sets `MONITOR_MAIL_TO`. Shopmon's
    notification address, ripper@sdwa5.org since 2026-11-03, moves to it@sdwa5.org too
    ([docs/monitoring.md](docs/monitoring.md#shopmon))
21. **share a single image from the Shopware image slider** (SdWa5Theme). The share links in
    `layout/share/share-links.html.twig` share the page only, and the image slider has no share action
    of its own, so one picture cannot be sent by its url or through the browser share sheet
    1. give each slide a url of its own, either the media url or the page url with a fragment that opens
       the slider on that slide. the fragment needs slider javascript to jump to the slide
    2. a share button per slide that calls `navigator.share` with that url, and the WhatsApp, Telegram
       and e-mail links as the fallback. the image build runs `shopware-cli project ci`, which
       builds a theme's storefront javascript, so the js build presumably exists since SEC-31; the theme's first
       `main.js` verifies it (ca. 3 Stunden)
22. **redirect `d.sdwa5.org` and `donate.sdwa5.org` to the PayPal donation page** ([docs/caddy.md](docs/caddy.md))
    (priority high, ca. 30 Minuten). The donation links on sdwa5.org point to `https://paypal.me/SdWa5`
    (measured 2026-10-16). Neither name has a DNS record yet
    1. two A records `d` and `donate` to 158.220.127.232 at Squarespace, entered by hand, since Squarespace
       has no DNS API (TODO #13)
    2. one Caddy block for both names with `redir https://paypal.me/SdWa5 302`, deployed only once the records
       resolve, because Caddy retries ACME forever on a name without DNS
    3. the two names in `security-recheck.sh` (HSTS and TLS) and `docs/caddy.md`. `RECHECK_SITES` expects a
       200, so the check has to accept the redirect to PayPal there
23. **change Dolibarr passwords through the API and the MCP server** ([docs/dolibarr.md](docs/dolibarr.md#mcp-server))
    (ca. 2 Stunden). Dolibarr 24 already accepts `pass` in `PUT /users/{id}`, given the `user > password`
    right or admin (`user/class/api_users.class.php`, read on 2026-10-16). `GET /users/{id}/setPassword`
    only generates a random password and needs `API_ENABLE_LOGIN_API` and `API_ALLOW_PASSWORD_RESET`, so
    it does not fit
    1. a `set-password` command beside [tools/dolibarr/doli.sh](tools/dolibarr/doli.sh) that reads the new
       password from a file or a pipe such as `<(bw get password ID)` and never prints it (ca. 45 Minuten)
    2. an MCP tool for the same call through the `addMcpTools` hook of PmTools. Decide first whether an MCP
       client may change passwords at all, because the `mcp` user would need the password right for it
       (ca. 1 Stunde 15 Minuten)
24. **a new UI for Dolibarr that talks to it only over REST** (ca. 40 Stunden for a first version).
    Dolibarr's own UI hides common actions. The password change is the case found on 2026-10-16. Dolibarr 24
    has no button for it, the new password goes into the Password field of the Modify form
    (`user/card.php?id=<id>&action=edit`), and the **Reinit password** button generates a random one instead
    1. top-down. Layout and functionality are designed from the tasks the users actually do, independently
       of how Dolibarr structures its pages and menus. Dolibarr is the backend behind the REST API and the
       PmTools routes and does not shape the UI
    2. a missing endpoint is added to Dolibarr as a module route, never worked around in the UI (TODO #16).
       The password change uses the call of #23
    3. no change to the Dolibarr core, so the UI survives its upgrades
    4. open are the scope of a first version (which tasks), the stack, the hosting, and how it logs in, by an
       API key per user or through the login API, which is off today
25. **rename the PmTools module, since it becomes the general REST and MCP extension of Dolibarr**
    ([SdWa5/dolibarr-pmtools](https://github.com/SdWa5/dolibarr-pmtools),
    [docs/dolibarr.md](docs/dolibarr.md#custom-modules)) (ca. 3 Stunden). It started with the ticket
    routes and the ten `pm_*` MCP tools, and #16 and #23 add
    endpoints outside project management. The new name is open. A rename touches
    1. the module class `modPmTools`, its `rights_class` `pmtools`, the `MAIN_MODULE_PMTOOLS` constant and the
       `custom/pmtools` directory. The module number 500302 can stay, but Dolibarr keys the constant and the
       rights by name, so on prod the rename is probably an uninstall of the old module and an install of the
       new one, with the user rights granted again
    2. the REST route prefix and the MCP tool names, together with their callers
       [tools/dolibarr/sync-pm.sh](tools/dolibarr/sync-pm.sh) and the `mcp` user
    3. the GitHub repository (GitHub redirects the old url), `docs/dolibarr.md`, the README and #15
    4. decide first between the rename and a second module beside PmTools for the endpoints outside
       project management
26. (proposal) **move the Chimo Diazz shop off the host that runs Vaultwarden** ([docs/chimodiazz.md](docs/chimodiazz.md)).
    the isolation of 2026-10-15 keeps the shop's containers from reaching the vault, which
    `monitoring/security-recheck.sh` measures, but a container escape in a third-party shop would still
    land on the host that holds the vault. the proposal is a separate small vps for the shop, done as its
    own migration. it overlaps with #17 and #35, whose image would move along, and waits while the shop is
    not an active project. Since 2026-11-17 the shop's sandbox ([docs/sandbox.md](docs/sandbox.md)) already
    lands an escape as an unprivileged uid instead of root; a separate vps would also separate the kernel
    (ca. 3 Stunden)
27. **delete the evidence of the 2026-10-24 compromise check after 2026-11-23** (ca. 5 Minuten).
    `/root/forensics-20261024`, the `forensic/*:20261024` images and the Dolibarr 24.0.2 upgrade leftover
    `/var/tmp/archive-verify.calVSV` (94 MB, a copy of Dolibarr documents) on the host
28. (proposal) **state the server-log retention on the Datenschutz page** (ca. 10 Minuten). Its section
    "Speicherdauer" names no period for the IP address, browser and access times it lists under server logs.
    The Caddy access logs `/var/log/caddy/access-*.log` keep 14 days since 1.97.0, so the page would say
    "14 Tage".
29. (proposal) **sshd: an hourly check of the effective settings**
    ([docs/ssh-hardening.md](docs/ssh-hardening.md#login-accounts-and-roots-keys)). `AllowUsers root relay`
    closes every other account since 1.105.0, and the relay account's keys sit in `/etc/ssh/relay_authorized_keys`
    under a `Match` ceiling. The recheck compares only `10-hardening.conf` with the checkout, so a second drop-in
    or an edit to `sshd_config` could still add a key source such as `AuthorizedKeysCommand`, `TrustedUserCAKeys`
    or `AuthorizedPrincipalsFile`. The hourly part would read `sshd -T` and be CRIT on any of those, on password
    or keyboard-interactive login, on a file in `sshd_config.d` other than `10-hardening.conf`, and on a relay key
    line without `restrict` (ca. 1 Stunde)
30. (proposal) **count primary groups in the account check** ([monitoring/account-check.sh](monitoring/account-check.sh)).
    The check reads only the member lists in `/etc/group`, while an account whose `/etc/passwd` group is
    `sudo` or `docker` is just as much a member. The check would compare the group ids too. `admin` (uid
    1000) has a private group of the same name, which is on the list of root-equivalent groups, so `admin`
    would leave that list. Debian's sudoers grants nothing to `%admin`, and a rule for it is already CRIT
    (ca. 25 Minuten)
31. (proposal) **a package integrity check** ([docs/monitoring.md](docs/monitoring.md)). `dpkg --verify` finds no
    changed file outside the config files today (measured 2026-10-24). A run in `vps-health.sh` that is CRIT on
    a changed package file would catch a replaced `sshd`, `sudo` or library, which no check covers now. Root can
    rewrite dpkg's checksums too, so it catches careless or partial tampering, not a full root compromise. Its
    run time decides between a daily and an hourly run (ca. 45 Minuten)
32. (proposal) **review the access-log redaction from 2026-10-31** ([docs/caddy.md](docs/caddy.md#access-logs)).
    In the first hour only scanner parameters appeared, so the redacted names come from the applications' known
    links, not from traffic. The pattern matches exact names, so a name such as `_sw_payment_token` or
    `securekey` would pass unredacted, and so would a token percent-encoded inside a `next=` target. After a
    week, list the query parameter names per site, names and counts only, then add the secret ones to the
    `access_log` snippet and to the `logs:` probe. The log also records request headers such as Shopmon's
    `Shopmon-Shop-Token`, which the snippet should redact too (ca. 40 Minuten)
33. (proposal) **one site list for the access-log probe** ([tests/caddyfile.bats](tests/caddyfile.bats)). The
    sites live in the Caddyfile's `import access_log` lines and again in `ACCESS_LOG_SITES` of
    `security-recheck.sh`, so a new site without the second edit gets no `logs:` probe, and nothing says so. A
    bats test that compares the two lists would fail CI instead (ca. 10 Minuten)
34. (proposal) **test the console login with root's password once**
    ([docs/ssh-hardening.md](docs/ssh-hardening.md#login-accounts-and-roots-keys)). Root has a password
    (`passwd -S` shows `P`), but whether it logs in on the Contabo VNC console is untested, and that console is
    the way back after a lost key. It needs the password from the vault and the Contabo panel (ca. 10 Minuten)

35. (proposal) **Chimo Diazz onto the production image when it returns** ([docs/shopware/image.md](docs/shopware/image.md)).
    SEC-31 moved sdwa5.org off dockware, and Chimo Diazz stays on it while switched off. The same build with
    the shop's own Composer project and theme from `chimodiazz/website` would settle #7, #17 and #19, end the
    root/root login and setuid `sudo` there, and give it a clean database stop. A move off this host (#26) would
    take the image along (ca. 8 Stunden). The image is built in or loaded into the `chimodiazz` sandbox, and the
    return starts with the proposal "Chimo Diazz's return through its sandbox" at the end of this file. Dependabot PR #4 (dockware 6.7.11.1 to 6.7.15.1) belongs here and #17,
    and closes once neither needs dockware
36. (proposal) **retire the dockware data of sdwa5.org after the rollback window** (ca. 30 Minuten). Tag a restic
    snapshot `sdwa5-archive` holding `shopware-html-data/`'s untracked docroot and `shopware-mysql-data/`, then
    delete both together with `shopware-legacy-data-20260327/`, the unused MySQL datadir of 2026-03-27 that sat in
    `shopware-data/`, and move the tracked shop sources from `shopware-html-data/` into `shopware/`
37. (proposal) **a vps-health WARN for a pending `docker-ce` or `containerd.io` update** (ca. 25 Minuten), including
    `docker-ce-rootless-extras`, which is upgraded to the same version as `docker-ce`. Both
    come from download.docker.com and restart every container, so they are held for a window rather than
    applied unattended, and nothing reports that one is waiting
38. (proposal) **SEC-33: check the running shop image and its writes** (ca. 1 Stunde). Compare the image ID of
    `shopware` with the one `docker-compose.yml` names, and report `docker diff shopware` outside `var/cache`
    and `/tmp`, since a write to the code is what a compromise of the shop would leave
39. (proposal) **a vps-health WARN when the running shop image is older than 45 days** (ca. 25 Minuten). The image
    is only as patched as its last build, so its build date is the patch cadence of the shop
40. (proposal) **`read_only: true` for the shop container** (ca. 1 Stunde 30 Minuten). Measure `docker diff` first, then give
    tmpfs to what it shows, such as `/config`, `/data` and `/tmp`, with the code owned by root and only `var/`
    writable by 82. Shopware's reference Dockerfile copies the shop with `--chown=82`, so the measurement
    comes first
41. (proposal) **a retention for the shop's error log** (ca. 25 Minuten). Monolog's `nested` handler keeps every
    daily file. `max_files: 14` in a `config/packages/prod/monolog.yaml` would cap it, after measuring that the
    override merges with Shopware's handler
42. (proposal) **keep the database passwords out of `mysqld`'s environment in `shopware_db`** (ca. 45 Minuten). The `mysql:8.4` entrypoint exports `MYSQL_PASSWORD` and `MYSQL_ROOT_PASSWORD` from their
    `*_FILE`, so the server process carries both, as the security recheck lists. Measure whether a wrapper that
    unsets them before `exec mysqld` keeps the first-start initialisation working, since that needs them
43. (proposal) **remove FroshShopmon** ([docs/shopware/plugins.md](docs/shopware/plugins.md)) (ca. 45 Minuten). It is deprecated, and FroshTools 3.17.2 or later serves Shopmon through the same integration. Its
    uninstall deletes that integration, so run `plugin:uninstall FroshShopmon --keep-user-data` in the running
    container first, then `composer remove frosh/shopmon`, drop its `staging.yaml` entry and the
    `dev-instance.sh` assertion, and rehearse it on the mirror. A separate release keeps the rollback simple
44. (proposal) **Paperless-ngx 3.3.2 to 3.4.1** ([docs/paperless.md](docs/paperless.md)), Dependabot PR #5
    (ca. 25 Minuten). Read the release notes, merge, deploy and run the restore drill's checks
45. (proposal) **two error lines in the deploy log of 2026-11-04** ([tools/shopware/deploy.sh](tools/shopware/deploy.sh))
    (ca. 25 Minuten). FroshTools logged "Could not persist FroshTools security activity" with
    `TableNotFoundException` five times while the helper updated it, and a line "Access denied for user
    'root'@'127.0.0.1' (using password: NO)" appeared, presumably from the `mysqladmin ping`. Neither failed the
    deploy and neither cause is measured. Reproduce both on the mirror with a restore of the 6.7.15.1 image followed
    by the 6.7.16.0 helper, then silence the ping or report the FroshTools order upstream
46. (proposal) **close the Dolibarr tasks that tickets replaced on 2026-10-15**
    ([docs/dolibarr.md](docs/dolibarr.md#projects-tasks-and-tickets)) (ca. 25 Minuten). 14 of the 23 open tasks
    from 2026-09 still stand next to a ticket with the same subject, such as TK2609-0003 next to TS2610-0036, so
    `todo-sync` lists each of them twice. Set those 14 to 100 % with a note that names the replacing ticket. The
    other nine have no ticket. As of 2026-11-05 TK2609-0007 is done, and TK2609-0002 probably arrived with the last
    order and needs a check on site. TK2609-0006 waits, because a first test found no damage after a probable
    overload in summer 2026, so measuring each Achenbach driver on its own goes into TS2509-0015. The other six
    become tickets or close
47. (proposal) **public `jami.sdwa5.org` once someone besides the owner keeps an account on the Jami peer**
    ([docs/jami.md](docs/jami.md#access)) (ca. 1 Stunde 30 Minuten). Until then the UI stays on an SSH tunnel. The steps:
    - an A record `jami` → 158.220.127.232 at Squarespace, entered by hand
    - a Caddy site with `import hide_server_headers`, `import access_log jami.sdwa5.org` and HSTS that answers 404
      for `/api/admin`, `/api/admin/*`, `/api/auth/new-account`, `/api/auth/link-token` and `/api/auth/link/*`,
      deployed only after the name resolves. Caddy forwards WebSocket upgrades on its own
    - `accesstoken` in both access-log redaction regexes, because the websocket passes `?accessToken=`
    - `CORS_ORIGINS=https://jami.sdwa5.org` on `jami_web`
    - `jami.sdwa5.org` in the recheck site lists (`RECHECK_SITES`, `HSTS_SITES`, `ACCESS_LOG_SITES`) and in
      `tests/caddyfile.bats`
    - an upstream issue asking Jami Web for a `trust proxy` setting, because behind Caddy every login shares one
      rate-limit bucket, so anyone's failed logins lock everyone out for five minutes
    - members get accounts only from the admin (`jami-web accounts create`), never by self-signup. Jami Web 0.2.3
      has no setting to turn signup off: `jami-web config` offers only `localAuthEnabled`, which also ends every
      login (measured 2026-11-21), so the Caddy 404 on `/api/auth/new-account`, `/api/auth/link-token` and
      `/api/auth/link/*` is the only lock, because the link flow gives a login to any account a stranger links, and
      `tests/caddyfile.bats` asserts all three. Ask upstream for a signup switch in the same issue as `trust proxy`
      (ca. 5 Minuten)
48. (proposal) **The Jami peer as the call host of a group** ([docs/jami.md](docs/jami.md#known-limits))
    (ca. 45 Minuten). A Jami group can name one device as its call host, so group calls run on the
    always-on peer instead of on whichever member starts them. The daemon in `jami_web` supports it, since its
    `jamid.node` carries the swarm keys `rdvAccount` and `rdvDevice` (measured 2026-11-08). Jami Web 0.2.3 has
    no control for it, so the host is chosen in a group's details on the notebook or the phone. The steps:
    - make the peer the host of a test group, start a group call from the notebook and join from the phone
    - measure `docker stats jami_web` during the call, because the host mixes the media for everyone, and check
      `docker logs jami_web` for TURN, since the firewall accepts no inbound UDP
    - write the result into the known limits of `docs/jami.md`
    The account-wide "Rendezvous point" switch in Jami Web's settings (`Account.rendezVous`) is not the same thing
    and stays off on the owner's account, because it turns the account into a meeting room that answers every
    incoming call into one conference. A permanent meeting room, if one is wanted, is a separate account on the
    peer with that switch on.
49. (proposal) **IPv6 for the OpenDHT node** ([docs/jami.md](docs/jami.md#opendht-node)) (ca. 1 Stunde 30 Minuten). The node
    publishes `udp 4222` on `0.0.0.0` only, because with Docker's userland-proxy an IPv6 publish runs through
    docker-proxy and hides every peer's address. The steps:
    - IPv6 on the `jami` network (a ULA subnet), so Docker DNATs IPv6 natively with the real source addresses
    - the IPv6 half of the WAN filter in `sdwa5-firewall.sh`, written with nft, because `ip6tables` reports the v6
      `DOCKER-USER` chain as incompatible
    - `[::]:4222:4222/udp`, with `tests/compose.bats`, `tests/sdwa5-firewall.bats`, the recheck and the docs
    - a measurement that every other network stays IPv4 only, since this is the host's first IPv6 Docker network
50. (proposal) **a public DHT proxy at `dht.sdwa5.org` with UnifiedPush** ([docs/jami.md](docs/jami.md#known-limits)).
    A proxy lets phones keep their DHT listens on a server and receive pushes instead of staying online. Through
    our proxy, push works only for the F-Droid build of Jami, by UnifiedPush; Google Play and iOS push need SFL's
    own FCM and APNs credentials. Jami's clients list only `dhtproxy1` to `dhtproxy5.jami.net` in
    `config.jami.net/proxyList` (measured 2026-11-12). The UnifiedPush AND_3 fix is OpenDHT PR #804 (merged
    30.11.2025); PR #916 (push platform kept up to date, merged 26.10.2026) is not in v4.4.2.1. The steps:
    - ask SFL in the Jami forum whether community proxies are wanted in the proxy list (ca. 15 Minuten)
    - the proxy behind Caddy with an A record `dht` at Squarespace, entered by hand (ca. 2 Stunden), including a
      fail2ban jail on `/var/log/caddy/access-dht.sdwa5.org.log`, `sdwa5-firewall.sh` restoring the jump of
      every `f2b-*` chain rather than only `f2b-sshd`, a Caddy body-size cap, `/node/stats` blocked, a
      measurement whether Jami needs `/node/pingPush`, which would otherwise be an open push relay, and the
      recheck site lists with their tests
    - optionally a self-hosted ntfy at `ntfy.sdwa5.org` as the UnifiedPush distributor (ca. 1 Stunde 30 Minuten)
51. (proposal) **Chimo Diazz's return through its sandbox** ([docs/sandbox.md](docs/sandbox.md)) (ca. 45 Minuten).
    Its container runs in the sandbox daemon since 2026-11-17, so the root-daemon container lists miss it.
    Reference it as `sandbox:name` in `vps-health.sh` `EXPECTED_CONTAINERS`, in `database-backup.sh` (its lock
    block at lines 171-177 then opens a root-owned lock read-only, because `fs.protected_regular=2` blocks root
    from opening the account's file in `/run/lock`), in `security-recheck.sh` `CLOSED_LISTENERS` and
    `ISOLATION_APPS` (today they see no root-daemon container and report "not running" as OK,
    `security-recheck.sh:681`) and in its restore check. Install the deploy and worker cron as the account,
    with `SRC_DIR` and `STATE_DIR` in the home and `MONITOR_MAIL_TO` in the cron file
52. (proposal) **Caddy admin API on a private unix socket** ([docs/caddy.md](docs/caddy.md)) (ca. 15 Minuten).
    `admin unix//run/caddy/admin.sock` with `RuntimeDirectory=caddy` and mode 0700. The sandbox firewall
    already rejects 127.0.0.1:2019 for sandbox uids; this closes it for every other local uid as well
53. (proposal) **hide other users' processes and `/var/log/cron.log` from sandbox accounts** (ca. 15 Minuten).
    `/proc` with `hidepid=invisible` and a group for root's monitoring; `/var/log/cron.log` is world-readable,
    measured 2026-11-17
54. (proposal) **SMTP relay from sandboxes** (ca. 15 Minuten). `smtp-relay.gmail.com` accepts mail from any process
    on this host by its address, a sandbox included. Reject tcp 25, 465 and 587 in `SANDBOX-POLICY`, or give a
    returning shop its own authenticated sender
55. (proposal) **disk quota per sandbox** (ca. 20 Minuten). A sandbox shares `/` and only vps-health's disk check
    sees it fill; a project quota on `/opt/docker/sandbox/<name>` or a size-limited filesystem would cap it
56. (proposal) **delete `/root/chimodiazz-premove-20261117.tar` after 2026-11-24** (ca. 5 Minuten). The tar of the
    three Chimo Diazz directories before their move into the sandbox, mode 600, the rollback of that move
57. (proposal) **own DNS resolver with ad blocking** (ca. 2 Stunden). AdGuard Home as a container, used by the
    household's devices, because it serves DNS-over-TLS and DNS-over-HTTPS itself and tells clients apart by a
    ClientID in the DoT hostname or DoH path; Pi-hole has no DoT or DoH server. Publish tcp 853 and DoH behind
    Caddy, never plain port 53, which would be an open UDP resolver. Allow only known ClientIDs. No VPN, since it
    needs a client on every phone and clashes with Mullvad on the desktop, while Android Private DNS and iOS
    profiles speak DoT and DoH directly. Distinct from #13, which is the authoritative zone of sdwa5.org
58. (proposal) **new restic repository, since the master key outlived the Drive leak**
    ([docs/backup.md](docs/backup.md#rotating-the-restic-password)) (ca. 2 Stunden). The password rotated on
    2026-11-17 sat in a Google Doc in the owner's My Drive since 2025-12-06, and the Drive audit log was not
    reachable for ripper@sdwa5.org. A key rotation keeps the master key, so whoever copied the old password together
    with a key file before 2026-11-17 keeps it; the old key files themselves are deleted for good.
    `restic init --from-repo … --copy-chunker-params` plus `restic copy` replaces the master key. The estimate is
    the active work; `restic copy` pulls and pushes 109 GiB through the host, and its wall time is unmeasured
59. (proposal) **a Tor relay, and every public service as an onion service too** (priority low, ca. 3 Stunden).
    Onion services come first. A `tor` container gets one `HiddenServicePort` per Caddy site, Caddy also answers
    the onion host names, and the clearnet sites send an `Onion-Location` header. They need no inbound port, since
    tor connects out. A relay needs an ORPort in `sdwa5-firewall`, and its address then sits in the public Tor
    consensus. Some blocklists list every relay, not only exits, so a relay on the shop's address may hurt its
    payments and the IP-authorised `smtp-relay.gmail.com`. An unlisted obfs4 bridge or a Snowflake proxy avoids
    that, and an exit is out, since its abuse complaints would hit sdwa5.org. Check Contabo's terms on Tor first,
    and size the relay's bandwidth and memory against item 14, since the host has 5.8 GiB RAM
    1. look for similar decentralised, community-run FOSS projects the host can serve (ca. 1 Stunde). The
       OpenDHT node for Jami already runs ([docs/jami.md](docs/jami.md#opendht-node)). Candidates are the NTP
       Pool, a Syncthing relay, a RIPE Atlas software probe, an I2P router, a Matrix or fediverse server and a
       Nostr relay; compare memory, traffic and abuse exposure per candidate

60. (proposal) **`sync-pm.sh` and the MCP tools set the ticket statuses assigned and waiting** (ca. 45 Minuten).
    The spec's `status` knows only `open`, `closed` and `canceled`, and PmTools only closes, cancels and reopens.
    On 2026-11-20 TS2610-0036, -0041 and -0055 moved from waiting (5) to assigned (2) by hand through the core
    `PUT tickets/{id}` with `{"status": 2, "fk_statut": 2}`, which answered 200 and read back as status 2. Reuse
    that core route in `sync-pm.sh` for `assigned` and `waiting`, add a `pm_ticket_update` status field in PmTools
    for the MCP side, and test both
61. (proposal) **single sign-on for every SdWa5 application** (priority medium, ca. 40 Minuten for the plan).
    Requested on 2026-11-30. The Caddy sites and containers are Shopware (`sdwa5.org`, shop and admin),
    Vaultwarden (`vault.sdwa5.org`), Dolibarr (`erp.sdwa5.org`), two Paperless-ngx instances (`paper.sdwa5.org`,
    `paper.ripper.sdwa5.org`), Jami Web and `chimodiazz.sdwa5.org`, each with its own accounts today. The Google
    Workspace of `sdwa5.org` already holds every member's identity, so it is the first candidate for the identity
    provider, before a self-hosted Keycloak or Authentik. Check per application what it supports natively:
    Paperless-ngx OIDC through django-allauth, Vaultwarden's SSO (the master password still unlocks the vault),
    Dolibarr's OpenID Connect module, Shopware admin SSO, Jami Web. For any without OIDC, an `oauth2-proxy`
    forward-auth in front of its Caddy site. Include offboarding (a removed Workspace user loses every login),
    the break-glass admin per application, and how item 47's member accounts fit in. Plan first, then build per
    application.

62. (proposal) **Evaluate Peekaping for local service monitoring on the Contabo VPS** (ca. 1 Stunde for a test).
    Keep at least one monitoring system outside Contabo with independent alert delivery.
    Retain the existing [external vps-health heartbeat](docs/monitoring.md#dead-mans-switch).
    Configure an independent HTTPS check for Peekaping itself if the pilot proceeds, because
    Peekaping can fail while the VPS still sends its heartbeat. Additional Contabo VPSs or
    [remote probes](https://docs.peekaping.com/self-hosting/remote-probes/) can add check locations.
    Remote probes still rely on the Peekaping server to receive results and send alerts.
    1. In a test environment, start Peekaping after its runtime, storage and required network
       dependencies are ready. Wait for its health check before starting the monitored application
       stacks. Stop those stacks before Peekaping on orderly shutdown.
    2. Try a [Peekaping maintenance window](https://peekaping.com/) that begins before planned
       shutdown and covers startup until the monitored endpoints are healthy. Check how that fits
       the [automatic reboot policy](docs/maintenance.md#automatic-reboots). Startup and shutdown
       ordering alone can generate alerts while application endpoints are intentionally down.
    3. Verify that a single service failure alerts and recovers, a planned reboot avoids false
       service alerts, and the independent system alerts both when only Peekaping stops
       and when the test host stops sending its heartbeat.
       Keep the existing monitoring active during the trial.

63. (proposal) **The SdWa5 HTML docs at `docs.sdwa5.org` (owner, 2026-12-17)** (ca. 1 Stunde, estimate `1eb9775e`).
    The generated pages of the public repository `SdWa5/dsp` (`docs/*.html` with `docs/routing/`: Home rig, Hall
    rig, Routing, Wiring, Home sessions, Hall sessions, Measurements) are read only on GitHub or locally today.
    Serve them from this host's Caddy as a static site, the sdwa5-dsp pages under `/dsp/` and a small index at `/`
    for further repositories later, such as sdwa5-3d.
    1. the owner adds the DNS record `docs` (CNAME to `sdwa5.org`) at Squarespace, which has no API, before the
       Caddy block goes live, because Caddy retries ACME forever on a name without DNS
    2. generalize `monitoring/chimodiazz-deploy.sh` into a pull deploy that both sites use: fetch, reset, back-off
       and one mail per failure stay as they are; a public repository needs no deploy key, and a static site needs
       no rebuild. The pull decision of that script holds here too: a push deployment would need the SSH key that
       item 1 is still blocked on
    3. cron entry every five minutes like `chimodiazz-deploy`, a sparse checkout of `docs/` only
    4. Caddy site `docs.sdwa5.org` with `file_server`, the shared imports, and `X-Robots-Tag: noindex` until the
       owner decides whether search engines may index the pages, since they name the hall and the gear
    5. bats tests beside `tests/chimodiazz-deploy.bats` and `tests/caddyfile.bats`, `docs/` page, README services
       table; then the link in the README of `SdWa5/dsp`
    6. deploy by `git pull` in `/opt/docker` as usual, then check the site, the certificate and a broken-link scan
    not a wiki: the pages are generated from the repositories and stay there, so `wiki.sdwa5.org` would copy them.

64. (proposal) **Jami Web's npm lockfile carries six open Dependabot alerts** (ca. 25 Minuten, estimate `aea2d7ae`).
    Measured on 2026-12-17 in `jami-web/package-lock.json`, all scope runtime: `ws` below 8.23.0
    (GHSA-37g9-w4hg-h9qr, high), `cross-spawn` below 7.1.1 and 7.1.0 (GHSA-w3gc-668g-rf8f, GHSA-m6qr-m48x-3xhh,
    high), `css-what` below 8.1.0 (three advisories, medium). Jami Web is reached only through an SSH tunnel to
    `127.0.0.1:8008` ([docs/jami.md](docs/jami.md)), which limits who can send it input.
    1. update the lockfile, or `overrides` in `jami-web/package.json` where the parent pins an old major
    2. rebuild the local image with its next build number, as `docker-compose.yml` describes
    3. check that the linked account still connects and a message goes both ways, then close the alerts
