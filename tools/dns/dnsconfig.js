// The DNS records of sdwa5.org. tools/dns/sync.sh writes them to deSEC, see docs/dns.md.
//
// This file is complete: a record that is missing here is deleted at deSEC on the next `sync.sh --apply`.

var REGISTRAR_NONE = NewRegistrar("none");
var DESEC = NewDnsProvider("desec");

var VPS = "158.220.127.232";

D("sdwa5.org", REGISTRAR_NONE, DnsProvider(DESEC),
    DefaultTTL("1h"),
    NAMESERVER_TTL("1h"),

    // Sites on the VPS. Add a name here before its block goes into the Caddyfile, because Caddy retries
    // the certificate of a name without DNS forever.
    A("@", VPS),
    A("3d", VPS),
    A("admin", VPS),
    A("chimodiazz", VPS),
    A("docs", VPS),
    A("erp", VPS),
    A("paper", VPS),
    A("paper.ripper", VPS),
    A("vault", VPS),
    A("www", VPS),

    // Google Workspace mail: receiving, allowed senders and the public key of the signature
    MX("@", 1, "smtp.google.com."),
    TXT("@", "v=spf1 include:_spf.google.com ~all"),
    TXT(
        "google._domainkey",
        "v=DKIM1; k=rsa; p="
            + "MIIBIjANBgkqhkiG9w0BAQEFAAOCAQ8AMIIBCgKCAQEArtzOXE+AVOhj7VKxVo+Tw1Oc4q6UrS1/39tBSNIeFInpFaMVp5n66FNQ/QLD9NzU"
            + "4CpSM1wfp5hm1K/JM6WlsPgRI9nEzXW+PsjVYj8WwpTJU7aFfQdV1e3oSL/qVNUa+c4jkaDPujgq4xPKL7cO6P1TXdlLbkLHTimGuHB4DeMp"
            + "vB6tjKWRSxdDnc6WYHsVFGJk8JQOu5pIeXfFEwNJEDY8Ox28U0soMyVRVKMMLS2Oy5+Z+2dZc4NaZPjnr/+W10CjAconVQ2vB/SZtgkRyvPo"
            + "rJ5jmncWyq3Ebz/fKIBUor0zTLANH4iltDT5ccfGLi4QgFvw4xJeZk6VkVKZmQIDAQAB"
    ),

    // Proof of ownership for the Shopware account
    TXT("@", "sw-domain-hash=56f35d03c62f1a44ad34f5793f96456a")
);
