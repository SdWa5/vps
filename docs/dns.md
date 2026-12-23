# DNS of sdwa5.org

The records are code in [`tools/dns/dnsconfig.js`](../tools/dns/dnsconfig.js).
[DNSControl](https://docs.dnscontrol.org/) writes them to [deSEC](https://desec.io/), a DNS host
that a non-profit association in Berlin runs on open-source software. The domain stays registered at
Squarespace, whose DNS has no API.

Until the [move](#move-from-squarespace) is done, Squarespace still answers for the domain and a
change here has no effect. A record added at Squarespace before the switch belongs into the file too,
otherwise it is gone after the switch.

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

## Move from Squarespace

1. Create the account, then the [token](#api-token). Run `tools/dns/sync.sh`, then
   `tools/dns/sync.sh --apply`, which also creates the domain. deSEC's name servers know a new domain
   after about a minute.
2. Compare `dnsconfig.js` with the DNS page at Squarespace. A zone cannot be listed over DNS, so only
   that page shows a record nobody thought of. `_domainconnect` stays behind, because it belongs to
   Squarespace's own automation.
3. Ask both sides for every record. The answers have to be equal. `dig` is in Debian's `bind9-dnsutils`.

   ```bash
   dig +short @ns-cloud-c1.googledomains.com sdwa5.org MX
   dig +short @ns1.desec.io sdwa5.org MX
   ```

4. At Squarespace open "DNS", "Domain Nameservers", "Use Custom Nameservers" and enter `ns1.desec.io`
   and `ns2.desec.org`. The switch takes up to 48 hours, and both sides give the same answers
   meanwhile.
5. Wait until every resolver asks deSEC, at least a day after the switch. Then copy the DS values from
   deSEC's setup instructions to Squarespace, under "DNS", "DNSSEC", "Add record". A wrong value makes
   the domain unreachable for everybody whose resolver checks DNSSEC. Press "Re-check delegation" at
   deSEC, which has to report "Secure".

**Way back.** Before step 5, choose "Use Squarespace nameservers" at Squarespace. After step 5, delete
the DNSSEC entry first and wait a day, because a resolver that still knows it rejects unsigned
answers. Then switch the name servers.
