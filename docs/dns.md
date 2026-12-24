# DNS of sdwa5.org

The records are code in [`tools/dns/dnsconfig.js`](../tools/dns/dnsconfig.js).
[DNSControl](https://docs.dnscontrol.org/) writes them to [deSEC](https://desec.io/), a DNS host
that a non-profit association in Berlin runs on open-source software. The domain stays registered at
Squarespace, whose DNS has no API. deSEC's name servers `ns1.desec.io` and `ns2.desec.org` answer for
it since 2026-12-23, so a record entered at Squarespace has no effect.

## Change a record

1. Edit `tools/dns/dnsconfig.js` in a feature branch. `tools/dns/sync.sh --check` validates it.
2. `tools/dns/sync.sh` lists what would change at deSEC and writes nothing.
3. `tools/dns/sync.sh --apply` writes it.

A record that is not in the file is deleted on `--apply`, including one entered by hand at deSEC.
Every record is valid for one hour, so a change has reached everybody after that. deSEC accepts 15
minutes as the shortest time.

## API token

Create it at deSEC under [Token Management](https://desec.io/tokens) with only "Can create
domains" on, so `sync.sh` can create the domain itself. The token can then neither delete a domain
nor manage tokens. deSEC shows it once. Store it in `~/.config/sdwa5-desec-token` with mode 600.

## What deSEC requires

These points come from its [terms](https://desec.io/terms/).

- **DNSSEC.** A domain without a DNSSEC entry at its registrar may be deleted there, after a warning
  and four weeks.
- **A mailbox that somebody reads.** deSEC may disable an account that does not react to its mail.
  The address has to be outside `sdwa5.org`, so it works while the domain does not.

## DNSSEC entry at Squarespace

The entry (DS record) names the key that deSEC signs with. The registry has it since 2026-12-24. A
wrong one makes the domain unreachable for everybody whose resolver checks DNSSEC.

To enter it again, for example after deSEC changed its key:

1. After a change of name servers wait at least a day, until every resolver asks deSEC.
2. Copy the DS values from deSEC's setup instructions to Squarespace, under "DNS", "DNSSEC", "Add
   record". The value with digest type 2 is enough.
3. Compare what the registry received. Its name servers publish it some minutes later.

   ```bash
   curl -s https://rdap.publicinterestregistry.org/rdap/domain/sdwa5.org | jq .secureDNS
   ```

4. deSEC checks the entry once a day and then reports "Secure". Its button "Re-check delegation"
   does it at once.

## When the health check reports `dnssec`

[`vps-health.sh`](monitoring.md#health-check) asks Cloudflare's and Google's resolvers every hour. If both
reject the domain, everybody behind a resolver that checks DNSSEC loses the sites and the mail.

1. Compare the entry at Squarespace with the DS values in deSEC's setup instructions, and correct it if
   they differ.
2. If they are equal, the fault is at deSEC. Delete the entry at Squarespace until it is repaired.
   Resolvers accept the domain without DNSSEC after at most an hour, as long as deSEC's name servers
   answer.

## Back to Squarespace's name servers

1. Delete the DNSSEC entry and wait a day, because a resolver that still knows it rejects unsigned
   answers.
2. Compare the records at Squarespace with `dnsconfig.js`. Changes since 2026-12-23 are only in the
   file.
3. Choose "Use Squarespace nameservers" under "DNS", "Domain Nameservers".
