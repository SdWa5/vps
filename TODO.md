Items marked `(internal)` are tracked outside this repository.

1. automatic provisioning and deployment

    today only the vaultwarden **image** updates itself, daily, via
    [monitoring/vaultwarden-autoupdate.sh](monitoring/vaultwarden-autoupdate.sh). everything in this
    repo, so compose files, monitoring scripts and cron entries, reaches the vps only when someone
    runs `git pull` in `/opt/docker` by hand. a merged commit therefore does nothing until deployed
    manually, which is the same silent-drift class the monitoring work removed for image versions.

    decided on 2026-09-03: push-based github action. a pull-based self-update cron job on the vps was
    the cheaper alternative and was considered and rejected, because the action gives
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
       see [docs/shopware/image.md](docs/shopware/image.md#deploy). `tools/shopware/update.sh live` already
       does both from the workstation
2. connect google drive <-> [docs/dolibarr.md](docs/dolibarr.md) <-> shopware if possible
    1. **the dolibarr half now has a read path.** [tools/dolibarr/doli.sh](tools/dolibarr/doli.sh)
       reads the rest api with a dedicated api user, see
       [docs/dolibarr.md](docs/dolibarr.md#api-access). shopware's read side is already documented in
       [docs/shopware/admin-api.md](docs/shopware/admin-api.md). what is missing is the drive side and
       a decision on what should actually flow between the three, because "if possible" was never
       turned into a list of records (`decision`)
    2. **the write path exists now for person records**, see
       [tools/dolibarr/set-address.sh](tools/dolibarr/set-address.sh). the organisation record goes through
       [tools/dolibarr/company-setup.sh](tools/dolibarr/company-setup.sh), until item 16.1 gives it a route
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
       makes the next `git pull` on the host delete them, so it is not free
    3. `ops.json` and `whitelist.json` are tracked and hold **five** distinct Minecraft usernames with
       their UUIDs, not four. counted on 2026-09-13: `bestcodename`, `Boehmb0Ss`, `DCXI`, `Emirgfk`
       and `NABI`, several of them appearing twice with an offline and an online uuid. the same names
       are already in `docker-compose.yml` under `OPS` and `WHITELIST`, which is where the image reads
       them from, so untracking the two json files alone would change nothing. these are pseudonyms
       rather than real names and no credential, so it is a disclosure decision for the owner and not
       a leak. **one of the five reads like a surname with digits in it**, which is the only one worth
       a second look before this is settled (`decision`)
    4. (proposal) a server that runs around the clock (owner, 2026-12-26). this VPS cannot carry it: 5.8 GiB
       of memory, 2.6 GiB of it available, and the server is set to 5 GiB. (decision) host: proposed is a
       small one of its own, such as the CX33 named in item 12, because mods are foreign code and the shop
       and the vault run here. with 12 GB, the Cloud VPS 6 of item 12 has room for this or for GitLab, not
       for both. after that: copy the world, start with the list file for the first time
       ([docs/minecraft.md](docs/minecraft.md)), back up outside the host, add a monitor
    5. (proposal) ParCool in the default list (owner, 2026-12-26). it has builds for Forge and NeoForge only
       and the server runs Fabric, so it stands commented in `minecraft/modrinth-mods.txt`. a change to
       NeoForge 1.21.4 brings ParCool 3.4.3.3 and keeps seven of the 15 mods. `fabric-api` is not needed there.
       `c2me-fabric`, `carpet`, `carpet-extra`, `inventory-sorting`, `scalablelux`, `servux` and
       `textile_backup` have no build for it, so backups need another way. every player installs ParCool too.
       closest on Fabric 1.21.4 is `enhanced-movement` (MIT) with double jump, dash and a nudge over ledges
6. security follow-ups from the 2026-09-07 ssh hardening ([docs/ssh-hardening.md](docs/ssh-hardening.md))
    1. (internal)
    2. (internal)
    3. ipv6 drops out for minutes at a time and recovers on its own. the first time was 2026-09-08 and
       the second was 2026-10-15, from at least 01:43 to 01:52 Berlin time. measured during the second:
       the host kept its address and its static default route via `fe80::1`, echo requests and tcp syns
       left `eth0` with the right source, and the gateway answered neighbour discovery from ca. 01:47,
       yet tcpdump saw no reply or icmp error come back. the next hop `2a02:c206::1eaf` did not answer
       either. from outside, two independent lines both failed while their own ipv6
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
       [measurement result](docs/monitoring.md#ipv6-reachability-log)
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
       deploy key in mid-December; if it is accepted then, this was the cause (`decision`)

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
       deploy key test in 6.4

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
       snapshotted first
    2. store-bought plugins. These come from `packages.shopware.com` through composer, which
       `sdwa5.org` does since 2026-10-01 with its own shop token in an untracked `auth.json`, see
       [docs/shopware/plugins.md](docs/shopware/plugins.md). Chimo Diazz would need the composer
       token of its own shop, and installing it on deploy is then the same question as half 1. What
       is still wanted is a check that alerts when a plugin lands in `custom/plugins/` through the
       admin's plugin manager instead, because that one is locked as a path and not reproducible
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
       one such account
    2. **a status file that the deploy script writes and Caddy serves.** Each run would record the
       branch, the commit, the timestamp, the outcome and, on a failure, the tail of the command that
       failed, as JSON somewhere under `/opt/docker`, and a `handle` in the `chimodiazz.sdwa5.org`
       block would serve that one path behind a bearer token. It reads nothing outside this instance,
       it opens no port and no account, and an agent can poll it. What it needs deciding first is
       whether commit hashes and build error output are fit to sit behind a single static token on a
       public name, and whether a failing `theme:compile` may quote plugin source. The state file is
       worth building either way, because proposal 1 wants the same data to print
    3. **the same result written back to `chimodiazz/website` as a commit status**, which is where he
       is looking anyway and where an agent reads it without any new endpoint. It costs a token with
       write access to a repository this host does not own, which inverts the read-only direction that
       the pull deployment was chosen for in the first place. That is the reason to expect this one to
       be rejected rather than a detail to solve
    4. **a second recipient for this script alone**, by setting `MONITOR_MAIL_TO` in
       `/etc/cron.d/chimodiazz-deploy` rather than in `.env`, so the deploy mails reach him and the
       rest of the host's monitoring does not. It is the cheapest of the four and it closes the human
       half only, because a mailbox is not something his session reads
9. **Paperless-ngx follow-ups** ([docs/paperless.md](docs/paperless.md)). Two instances, one for the
    Verein and one for the household, live on prod since 2026-10-16
    0. (internal)
    1. maybe fork paperless-ngx into the SdWa5 organization rather than running the upstream image
       unchanged. Nothing asks for a code change yet, so a fork is worth it only once one does,
       because every upstream release then has to be merged by hand (`decision`)
    2. make the fork public. Paperless-ngx is GPL-3.0, and publishing the modified source keeps the
       fork in line with it and with the plan to take all sdwa5 repositories public
    3. photograph all paper documents and upload them, Verein papers to paper.sdwa5.org and household papers
       to paper.ripper.sdwa5.org. A Paperless mobile app uploads straight from the phone, and the uploader
       becomes the owner. Household papers may go in, because the Contabo panel login, which reaches both
       instances, has 2FA enabled. The pile is not counted yet.
       Files already on disk go in with `tools/paperless/upload-tree.sh`
10. **BankSync follow-ups** ([docs/dolibarr.md](docs/dolibarr.md#custom-modules)). Live since 2026-10-05,
    at v1.4.0 since 2026-10-26 and still in dry run, account 4 mapped, daily job at 06:00 UTC, queue mail
    to mail@sdwa5.org. The first shop purchase is booked with its Beleg, and the
    PayPal account matches PayPal's balance. Module work is in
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
    `sw-original-request-uri` instead
12. also host gitlab myself (priority high since 2026-11-08, in a sandbox, [docs/sandbox.md](docs/sandbox.md)) and email (priority medium to low)
    Sizing basis measured 2026-11-17 with 2343 MB available before: an idle rootless daemon costs ca. 111 MiB
    (`user-1001.slice` `MemoryCurrent`), the running dockware shop ca. 575 MiB anonymous plus 63 MiB shmem;
    the slice's 1536M cap filled with reclaimable page cache without an OOM kill.
    Headroom measured 2026-11-17 18:43: 2.4 GiB RAM available of 5.8 GiB, 45 GB disk free of 99 GB, load 0.5 on
    4 cores. GitLab needs more RAM than that, Forgejo or Gitea fits. GitLab's docs ask for 16 GB, for at least 8 GB, and
    for 2.5 GB only in the small-memory setup. The current VPS 1 NVMe has 4 cores, 6 GB and 100 GB NVMe. Contabo's
    larger plans, read on 2026-12-22: Cloud VPS 6 with 6 cores, 12 GB and either 200 GB SSD or 100 GB NVMe; Cloud VPS
    Plus 4 with 4 cores, 8 GB and 150 GB NVMe; Storage VPS 30 with 6 cores, 18 GB and 1 TB SSD, without snapshots and
    Auto Backup. An upgrade in place keeps the IP address and takes up to 48 hours. Live migration keeps the data only
    while the disk type stays NVMe, so an upgrade to an SSD plan wipes the server
    ([Contabo](https://help.contabo.com/en/support/solutions/articles/103000269700-how-to-make-changes-to-your-vps-or-vds-plan)).
    Downgrades are impossible.
    - **GitLab CE**, decided on 2026-11-21 over Forgejo. Measured the same day: 2178 MiB available,
      so GitLab's memory-constrained minimum (2.5 GB) does not fit without more RAM. Consequences for the plan: pull mirroring is a Premium feature, so GitLab becomes the
      primary and push-mirrors to GitHub; 10 private repos have 18 GitHub workflows to port or keep on the GitHub
      mirror; upgrades must pass the required stops x.2, x.5, x.8 and x.11
    - (decision) **Host**, open since 2026-11-21. Options: an own Hetzner Cloud CX33 (4 vCPU, 8 GB, 80 GB, billed
      hourly, separate from Vaultwarden); this VPS upgraded in place to Cloud VPS 6 NVMe (data kept, irreversible); or a
      new Cloud VPS 6 SSD that replaces this VPS (200 GB, new IP address, so the A records change; this server stays as
      fallback until the new one is checked). On the last two GitLab runs in a rootless sandbox next to Vaultwarden,
      omnibus rootless untested. Amounts (internal). The plan follows the choice
    - (proposal) Take the new Cloud VPS 6 SSD and order it on the day its move starts. Until GitLab comes this server
      is enough: ca. 2 GB RAM available, swap unused and 44 GB disk free on 2026-12-22. Order sooner once less than
      1 GB RAM or 20 GB disk stays free. Sequence: written move plan; order; move, with the new address
      in `tools/dns/dnsconfig.js`, and check; cancel this server; GitLab
13. **host the DNS of sdwa5.org ourselves later** ([docs/dns.md](docs/dns.md)) (priority medium). The move to deSEC
    is finished since 2026-12-24.
    1. (internal)
    2. self-hosting stays the later goal: an authoritative server with an API on the VPS such as PowerDNS, which
       DNSControl can write to as well. It needs a secondary name server off the VPS, because otherwise a dead VPS also
       takes down the MX lookup for the Google Workspace mail. Port 53 over udp and tcp opens on the firewall, and the
       server answers authoritatively only and with response rate limiting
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
    1. check Dolistore and GitHub for an existing module first
    2. build, test against the 23.0 image and publish
16. **migrate the remaining Dolibarr workarounds into module endpoints**
    ([docs/dolibarr.md](docs/dolibarr.md#custom-modules)). The rule is to extend Dolibarr through its
    own module mechanism, never around it, and to migrate each workaround when its area is touched.
    Three remain
    1. the organisation record. `/setup/company` is `GET` only, in 24.0.2 and in Dolibarr's development
       version of 2026-12-24. [tools/dolibarr/company-setup.sh](tools/dolibarr/company-setup.sh) writes it
       through the setup page meanwhile, which takes the admin's password. (proposal) a PmTools route
       `PUT company` takes the API key instead
        1. only the fields named in the body change, an unknown field answers 400, and the route has a right
           of its own, as the ticket dictionaries have
        2. an MCP tool on the same service method
        3. [tools/dolibarr/set-address.sh](tools/dolibarr/set-address.sh) then writes the organisation record
           with the person records in one run, and `company-setup.sh` goes
        4. offer the route to Dolibarr core, so that PmTools can drop it one day
    2. the `sdwa5-inventur` tools that pipe PHP through `docker exec`, namely the auslagen import, the
       kassenbuch and subscription dumps and the PayPal history. each becomes a module endpoint or a
       BankSync feature
    3. editing a membership subscription, which today is a recipe around `Subscription::update()`
       because the ui refuses reconciled lines and rewrites bank line dates. a module endpoint would
       wrap that call with its checks
17. (internal)
18. **Paperless AI features with a local model** ([docs/paperless.md](docs/paperless.md)).
    Paperless-ngx 3.x offers AI suggestions and a document chat behind `PAPERLESS_AI_ENABLED`, with Ollama
    as one of its backends, and both instances run with it off. `docker-compose.yml` already holds an
    `ollama` service as the inactive profile `ollama`, loopback-only on a network of its own. Paperless
    would need a network path to it, and document text would then never leave the VPS. RAM is the open
    question, because a model next to two shops and two Paperless instances on 5.9 GB needs measuring
    before it is switched on
19. **the Chimo Diazz shop never delivers a mail** ([docs/chimodiazz.md](docs/chimodiazz.md#dockwares-bundled-tools-were-public-and-are-not-any-more)).
    Measured 2026-10-16: its `core.mailerSettings.emailAgent` is empty, so
    Shopware falls back to `.env`'s `MAILER_DSN=smtp://127.0.0.1`, which is dockware's MailCatcher. Order
    confirmations and password resets land there. Give it the main shop's relay settings, check that the
    Workspace relay accepts its sender address, send a test mail, then set `SDWA5_STOP_MAILCATCHER=1` for
    it in `projects/chimodiazz/docker-compose.yml` and adjust `CLOSED_LISTENERS` in `monitoring/security-recheck.sh`
    With #35 the relay settings become a step of Chimo's return, and the MailCatcher fallback disappears.
20. **a shared org IT mailbox it@sdwa5.org as the only monitoring recipient** ([docs/monitoring.md](docs/monitoring.md))
    (priority medium). Since 2026-11-03 `MONITOR_MAIL_TO` in the vps `.env` lists the private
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
       `main.js` verifies it
22. **redirect `d.sdwa5.org` and `donate.sdwa5.org` to the PayPal donation page** ([docs/caddy.md](docs/caddy.md))
    (priority high). The donation links on sdwa5.org point to `https://paypal.me/SdWa5`
    (measured 2026-10-16). Neither name has a DNS record yet
    1. two A records `d` and `donate` in `tools/dns/dnsconfig.js` ([steps](docs/dns.md#change-a-record))
    2. one Caddy block for both names with `redir https://paypal.me/SdWa5 302`, deployed only once the records
       resolve, because Caddy retries ACME forever on a name without DNS
    3. the two names in `security-recheck.sh` (HSTS and TLS) and `docs/caddy.md`. `RECHECK_SITES` expects a
       200, so the check has to accept the redirect to PayPal there
23. **change Dolibarr passwords through the MCP server** ([docs/dolibarr.md](docs/dolibarr.md#mcp-server)).
    [tools/dolibarr/set-password.sh](tools/dolibarr/set-password.sh) does it through the REST API. An MCP tool for the
    same call would use the `addMcpTools` hook of PmTools. Decide first whether an MCP client may change passwords at
    all, because the `mcp` user would need the password right for it
24. **a new UI for Dolibarr that talks to it only over REST**.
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
    [docs/dolibarr.md](docs/dolibarr.md#custom-modules)). It started with the ticket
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
27. (internal)
28. (proposal) **state the server-log retention on the Datenschutz page**. Its section
    "Speicherdauer" names no period for the IP address, browser and access times it lists under server logs.
    The Caddy access logs `/var/log/caddy/access-*.log` keep 14 days since 1.97.0, so the page would say
    "14 Tage".
29. (internal)
30. (internal)
31. (proposal) **a package integrity check** ([docs/monitoring.md](docs/monitoring.md)). `dpkg --verify` finds no
    changed file outside the config files today (measured 2026-10-24). A run in `vps-health.sh` that is CRIT on
    a changed package file would catch a replaced `sshd`, `sudo` or library, which no check covers now. Root can
    rewrite dpkg's checksums too, so it catches careless or partial tampering, not a full root compromise. Its
    run time decides between a daily and an hourly run
32. (internal)
33. (proposal) **one site list for the access-log probe** ([tests/caddyfile.bats](tests/caddyfile.bats)). The
    sites live in the Caddyfile's `import access_log` lines and again in `ACCESS_LOG_SITES` of
    `security-recheck.sh`, so a new site without the second edit gets no `logs:` probe, and nothing says so. A
    bats test that compares the two lists would fail CI instead
34. (internal)

35. (proposal) **Chimo Diazz onto the production image when it returns** ([docs/shopware/image.md](docs/shopware/image.md)).
    SEC-31 moved sdwa5.org off dockware, and Chimo Diazz stays on it while switched off. The same build with
    the shop's own Composer project and theme from `chimodiazz/website` would settle #7, #17 and #19, end the
    root/root login and setuid `sudo` there, and give it a clean database stop. A move off this host (#26) would
    take the image along. The image is built in or loaded into the `chimodiazz` sandbox, and the
    return starts with the proposal "Chimo Diazz's return through its sandbox" at the end of this file. Dependabot PR #4 (dockware 6.7.11.1 to 6.7.15.1) belongs here and #17,
    and closes once neither needs dockware
36. (proposal) **retire the dockware data of sdwa5.org after the rollback window**. Tag a restic
    snapshot `sdwa5-archive` holding `shopware-html-data/`'s untracked docroot and `shopware-mysql-data/`, then
    delete both together with `shopware-legacy-data-20260327/`, the unused MySQL datadir of 2026-03-27 that sat in
    `shopware-data/`, and move the tracked shop sources from `shopware-html-data/` into `shopware/`
37. (proposal) **a vps-health WARN for a pending `docker-ce` or `containerd.io` update**, including
    `docker-ce-rootless-extras`, which is upgraded to the same version as `docker-ce`. Both
    come from download.docker.com and restart every container, so they are held for a window rather than
    applied unattended, and nothing reports that one is waiting
38. (proposal) **SEC-33: check the running shop image and its writes**. Compare the image ID of
    `shopware` with the one `docker-compose.yml` names, and report `docker diff shopware` outside `var/cache`
    and `/tmp`, since a write to the code is what a compromise of the shop would leave
39. (proposal) **a vps-health WARN when the running shop image is older than 45 days**. The image
    is only as patched as its last build, so its build date is the patch cadence of the shop
40. (proposal) **`read_only: true` for the shop container**. Measure `docker diff` first, then give
    tmpfs to what it shows, such as `/config`, `/data` and `/tmp`, with the code owned by root and only `var/`
    writable by 82. Shopware's reference Dockerfile copies the shop with `--chown=82`, so the measurement
    comes first
41. (proposal) **a retention for the shop's error log**. Monolog's `nested` handler keeps every
    daily file. `max_files: 14` in a `config/packages/prod/monolog.yaml` would cap it, after measuring that the
    override merges with Shopware's handler
42. (proposal) **keep the database passwords out of `mysqld`'s environment in `shopware_db`**. The `mysql:8.4` entrypoint exports `MYSQL_PASSWORD` and `MYSQL_ROOT_PASSWORD` from their
    `*_FILE`, so the server process carries both, as the security recheck lists. Measure whether a wrapper that
    unsets them before `exec mysqld` keeps the first-start initialisation working, since that needs them
43. (proposal) **remove FroshShopmon** ([docs/shopware/plugins.md](docs/shopware/plugins.md)). It is deprecated, and FroshTools 3.17.2 or later serves Shopmon through the same integration. Its
    uninstall deletes that integration, so run `plugin:uninstall FroshShopmon --keep-user-data` in the running
    container first, then `composer remove frosh/shopmon`, drop its `staging.yaml` entry and the
    `dev-instance.sh` assertion, and rehearse it on the mirror. A separate release keeps the rollback simple
44. (proposal) **Paperless-ngx 3.3.2 to 3.4.1** ([docs/paperless.md](docs/paperless.md)), Dependabot PR #5.
    Read the release notes, merge, deploy and run the restore drill's checks
46. (proposal) **close the Dolibarr tasks that tickets replaced on 2026-10-15**
    ([docs/dolibarr.md](docs/dolibarr.md#projects-tasks-and-tickets)). On 2026-12-23, 11 of the 15 open tasks
    from 2026-09 stand next to an open ticket for the same work, such as TK2609-0009 next to TS2610-0042, so
    `todo-sync` lists each of them twice. Set those 11 to 100 % through a small `sync-pm.sh` spec, with a note that
    names the replacing ticket. TK2609-0006 waits, because a first test found no damage after a probable overload in
    summer 2026, so measuring each Achenbach driver on its own goes into TS2509-0015. TK2609-0021 to TK2609-0023
    have no ticket and become tickets or close
47. (proposal) **public `jami.sdwa5.org` once someone besides the owner keeps an account on the Jami peer**
    ([docs/jami.md](docs/jami.md#access)). Until then the UI stays on an SSH tunnel. The steps:
    - an A record `jami` in `tools/dns/dnsconfig.js` ([steps](docs/dns.md#change-a-record))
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
48. (proposal) **The Jami peer as the call host of a group** ([docs/jami.md](docs/jami.md#known-limits)).
    A Jami group can name one device as its call host, so group calls run on the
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
49. (proposal) **IPv6 for the OpenDHT node** ([docs/jami.md](docs/jami.md#opendht-node)). The node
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
    - ask SFL in the Jami forum whether community proxies are wanted in the proxy list
    - the proxy behind Caddy with an A record `dht` in `tools/dns/dnsconfig.js`, including a
      fail2ban jail on `/var/log/caddy/access-dht.sdwa5.org.log`, `sdwa5-firewall.sh` restoring the jump of
      every `f2b-*` chain rather than only `f2b-sshd`, a Caddy body-size cap, `/node/stats` blocked, a
      measurement whether Jami needs `/node/pingPush`, which would otherwise be an open push relay, and the
      recheck site lists with their tests
    - optionally a self-hosted ntfy at `ntfy.sdwa5.org` as the UnifiedPush distributor
51. (proposal) **Chimo Diazz's return through its sandbox** ([docs/sandbox.md](docs/sandbox.md)).
    Its container runs in the sandbox daemon since 2026-11-17, so the root-daemon container lists miss it.
    Reference it as `sandbox:name` in `vps-health.sh` `EXPECTED_CONTAINERS`, in `database-backup.sh` (its lock
    block at lines 171-177 then opens a root-owned lock read-only, because `fs.protected_regular=2` blocks root
    from opening the account's file in `/run/lock`), in `security-recheck.sh` `CLOSED_LISTENERS` and
    `ISOLATION_APPS` (today they see no root-daemon container and report "not running" as OK,
    `security-recheck.sh:681`) and in its restore check. Install the deploy and worker cron as the account,
    with `SRC_DIR` and `STATE_DIR` in the home and `MONITOR_MAIL_TO` in the cron file
52. (proposal) **Caddy admin API on a private unix socket** ([docs/caddy.md](docs/caddy.md)).
    `admin unix//run/caddy/admin.sock` with `RuntimeDirectory=caddy` and mode 0700. The sandbox firewall
    already rejects 127.0.0.1:2019 for sandbox uids; this closes it for every other local uid as well
53. (internal)
54. (internal)
55. (proposal) **disk quota per sandbox**. A sandbox shares `/` and only vps-health's disk check
    sees it fill; a project quota on `/opt/docker/sandbox/<name>` or a size-limited filesystem would cap it
57. (proposal) **own DNS resolver with ad blocking**. AdGuard Home as a container, used by the
    household's devices, because it serves DNS-over-TLS and DNS-over-HTTPS itself and tells clients apart by a
    ClientID in the DoT hostname or DoH path; Pi-hole has no DoT or DoH server. Publish tcp 853 and DoH behind
    Caddy, never plain port 53, which would be an open UDP resolver. Allow only known ClientIDs. No VPN, since it
    needs a client on every phone and clashes with Mullvad on the desktop, while Android Private DNS and iOS
    profiles speak DoT and DoH directly. Distinct from #13, which is the authoritative zone of sdwa5.org
    - the DoT hostname with a ClientID takes a wildcard certificate, and Let's Encrypt issues those over DNS-01
      only (AdGuard Home wiki and Let's Encrypt docs, 2026-12-22). Debian's `lego` speaks deSEC
    - VPN variant (owner, 2026-12-22): WireGuard with the same AdGuard Home as its DNS server. It needs one udp
      port and no certificate. Only DNS goes through the tunnel by default, and a second profile sends all
      traffic for foreign networks. It can also reach UIs that sit behind an SSH tunnel today, such as Jami Web.
      The cost is the client on every device and the clash with Mullvad named above
    - neither way blocks ads that come from the content's own servers, such as those of YouTube
58. (internal)
59. (proposal) **a Tor relay, and every public service as an onion service too** (priority low).
    Onion services come first. A `tor` container gets one `HiddenServicePort` per Caddy site, Caddy also answers
    the onion host names, and the clearnet sites send an `Onion-Location` header. They need no inbound port, since
    tor connects out. A relay needs an ORPort in `sdwa5-firewall`, and its address then sits in the public Tor
    consensus. Some blocklists list every relay, not only exits, so a relay on the shop's address may hurt its
    payments and the IP-authorised `smtp-relay.gmail.com`. An unlisted obfs4 bridge or a Snowflake proxy avoids
    that, and an exit is out, since its abuse complaints would hit sdwa5.org. Check Contabo's terms on Tor first,
    and size the relay's bandwidth and memory against item 14, since the host has 5.8 GiB RAM
    1. look for similar decentralised, community-run FOSS projects the host can serve. The
       OpenDHT node for Jami already runs ([docs/jami.md](docs/jami.md#opendht-node)). Candidates are the NTP
       Pool, a Syncthing relay, a RIPE Atlas software probe, an I2P router, a Matrix or fediverse server and a
       Nostr relay; compare memory, traffic and abuse exposure per candidate

60. (proposal) **`sync-pm.sh` and the MCP tools set the ticket statuses assigned and waiting**.
    The spec's `status` knows only `open`, `closed` and `canceled`, and PmTools only closes, cancels and reopens.
    On 2026-11-20 TS2610-0036, -0041 and -0055 moved from waiting (5) to assigned (2) by hand through the core
    `PUT tickets/{id}` with `{"status": 2, "fk_statut": 2}`, which answered 200 and read back as status 2. Reuse
    that core route in `sync-pm.sh` for `assigned` and `waiting`, add a `pm_ticket_update` status field in PmTools
    for the MCP side, and test both
61. (proposal) **single sign-on for every SdWa5 application** (priority medium).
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

62. (proposal) **Evaluate Peekaping for local service monitoring on the Contabo VPS**.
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

64. (internal)
65. (proposal) **`sync-pm.sh --pull REF…` writes the live tickets into a small spec**
    ([docs/dolibarr.md](docs/dolibarr.md#projects-tasks-and-tickets)). On 2026-12-23 seven tickets were changed
    with specs that a one-off script had built from the live messages.
    1. `--pull` writes the named tickets as plain text into the file of `DOLIBARR_PM_SPEC`, under their projects'
       titles and with each ticket's `date_modification`, and stops when the file exists
    2. a run refuses a ticket whose live `date_modification` differs from the one in the spec, so an edit made in the
       UI meanwhile is not overwritten
    3. tests for both in `tests/dolibarr-sync-pm.bats`
    4. delete the full `pm-spec.json` in the working tree that still holds one, since small specs replace it
66. (proposal) **Dependabot names an assignee for every proposal**, through `assignees` in all five entries of
    [.github/dependabot.yml](.github/dependabot.yml). GitHub notifies those who watch the repository or take part in
    a pull request, and an assignee takes part
67. (proposal) **`vps-health.sh` backs off for alerts that name an age**
    ([docs/monitoring.md](docs/monitoring.md#health-check)). `fingerprint` hashes the whole message, so "snapshot is
    30h old" is a new problem an hour later and mails every hour instead of after 1, 2, 4, 8, 16 and 30 days. This
    concerns `backup`, `vaultwarden_db_backup`, `shopware_tasks` and `vaultwarden_version`. Measured on 2026-12-24
    with the test stubs: three hourly runs with an old Vaultwarden sent three mails
    1. hash the message without its ages, such as `30h`
    2. a test with two hourly runs of a stale backup
68. (proposal) **`tests/run.sh` runs its parts side by side and checks relative links**. It runs all test files one after
    another, and GitHub's `Tests` job needed 264 to 359 s on 2026-12-24. Split into groups that run at the same time,
    with the two slowest files cut into three and four groups, the whole suite took ca. 2 minutes on a workstation
    1. `bats --jobs`, which needs GNU `parallel` in the image
    2. a check that every relative link in a tracked Markdown file has a target, as `docs.yml` of `SdWa5/docs` has one
69. **host the browser builder of `SdWa5/3d`** (owner, 2026-12-24), SCN-14 in the
    [TODO of sdwa5-3d](https://github.com/SdWa5/3d/blob/main/TODO.md). It waits for the builder's first
    version. (proposal) It needs here:
    1. `3d.sdwa5.org` as the address, with its record in `tools/dns/dnsconfig.js`
    2. pages and models as static files, pulled like the docs ([docs/docs-site.md](docs/docs-site.md)). Blender never
       runs on this host
    3. one small PHP container for the stability and overlap checks. Measure its memory first, because about 2 GB are
       available (item 12)
70. (proposal) **leave the raw files of the other running databases out of restic**. `shopware-db-data/`,
    `paperless-home-mariadb-data/` and `paperless-sdwa5-mariadb-data/` hold 1.2 GiB (measured 2026-12-25), which restic
    copies while the servers write. The ERP's raw files are left out already ([docs/backup.md](docs/backup.md))
    1. a restore check of each archive from restic with `monitoring/database-restore-check.sh`
    2. the three paths as `--exclude` in `RESTIC_JOB_ARGS`
