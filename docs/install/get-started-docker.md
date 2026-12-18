# Get Started (Docker)

This page is the **minimum config needed to get mail flowing** on a fresh Hermes SEG Docker install. The install script (`scripts/install_hermes_docker.sh`) does most of the heavy lifting; this page covers the handful of admin-UI steps that still need a human.

Skip these and Postfix will silently bounce or reject mail. The admin dashboard also surfaces two universal nudges (placeholder hostname, self-signed cert) until those are addressed (see [Dashboard nudges](#dashboard-nudges) at the bottom).

## Which steps apply to you?

Hermes supports three deployment topologies. **Step 0 (First login), Step 1 (System Identity), and the Optional/DNS sections apply to everyone**, and **Step 2 (Console FQDN and a real certificate) is required for anything that uses Nextcloud**. The middle of this guide then splits into a **Relay** path and a **Mail server** path. Follow only the one(s) for your topology:

| Topology | What it is | Follow |
| --- | --- | --- |
| **Relay-only** | Hermes filters mail and forwards it to a downstream mail server (MX) | Step 0 → Step 1 → **Relay configuration** |
| **Mail-server-only** | Hermes hosts the mailboxes itself (Dovecot + webmail) | Step 0 → Step 1 → **Step 2** → **Mail server configuration** |
| **Hybrid** | Both: some domains relay out, others have local mailboxes | Step 0 → Step 1 → **Step 2** → **Relay configuration** → **Mail server configuration** |

> **Legacy reference**: this page replaces the [pre-Docker 16-step page](https://docs.deeztek.com/books/hermes-seg-administrator-guide/page/getting-started). The Docker install script absorbs ~6 of those steps, so the list below is shorter.

---

## What the install script already did

You don't need to redo any of this; `install_hermes_docker.sh` handled it during the install run:

| Component | Result |
| --- | --- |
| Containers | All Hermes containers running (`docker compose ps`) |
| Bootstrap admin | LDAP user in `cn=admins` + `cn=one_factor`, password in `INSTALL_SUMMARY` |
| TLS | Self-signed bootstrap cert in System Certificates, bound to Console / SMTP / Webmail roles |
| Databases | MariaDB schemas (hermes, djigzo, opendmarc, syslog, authelia, nextcloud) created + seeded |
| Console settings | `parameters2.console.host` set to the **host IP**, not your FQDN. See the note below |
| Postfix identity | `myhostname` / `myorigin` set from the install-time mail-hostname prompt |
| Authelia | LDAP backend wired up; 2FA enrollment available on first login |
| Mail filtering | Amavis, SpamAssassin and ClamAV running. Network checks and Bayes still need setup. See [Antispam Settings](#antispam-settings-pyzor--razor--bayes-all-topologies) |

> **Why the console address is an IP.** At install time there is usually no DNS record yet for the FQDN you intend to use, so the installer deliberately points the console, Nginx, Authelia and Nextcloud at the host IP. That way you can log in immediately. Once DNS resolves, save **System → Console Settings** with your FQDN and Hermes re-renders the whole web stack. Do this before handing the console to anyone else.

So **after the install you can log in, but mail won't actually flow** until you complete the steps below.

---

## Step 0: First login (do these before anything else)

Five minutes, and they gate everything after. Two of them are security items that
nothing in Hermes will ever remind you about.

| # | What | Where |
| --- | --- | --- |
| 1 | Log in as the bootstrap admin | `https://<host-ip>/admin/2/` |
| 2 | Point the admin account at a real mailbox | System → System Users |
| 3 | Change the admin password (optional) | System → System Users |
| 4 | Require MFA on the admin account | System → System Users |
| 5 | Change the CipherMail console password | `/ciphermail` |

### 0a. Log in

The install printed the bootstrap admin username and password in `INSTALL_SUMMARY`.
The console answers on the **host IP** at this point, not on your FQDN. That is
deliberate, and Step 2 fixes it.

### 0b. Point the admin account at a real mailbox

**Page**: System → System Users (edit the admin user), or the **My Profile** link at the top of the sidebar

The install created the account with a generated address of the form
`<admin-username>@<your-mail-domain>`, for example `apologise4567@example.com`. That
address is where Hermes sends **admin notifications and password-reset mail**.

Do this before the password change below, not after. If you lock yourself out later
the reset goes to whatever address is on the account, and an address nobody reads is
the same as no reset at all.

### 0c. Change the admin password

**Page**: System → System Users

**Optional, and genuinely optional.** The installer generated this password randomly
and printed it once, so unlike a stock default there is nothing weak about it. Change
it if you would rather have one your team's password manager holds. Keep it if you are
happy with the generated one. Either is a defensible choice.

### 0d. Require MFA on the admin account

**Page**: System → System Users, edit the admin user, set the authentication level to **Two Factor**

New accounts land in `one_factor`, which is password only. Moving the account to Two
Factor makes Authelia prompt for enrolment (TOTP, WebAuthn or Duo Push) at the next
login.

Do this before the console becomes reachable from anywhere but your own network,
which in practice means before Step 2 gives it a public FQDN.

### 0e. Change the CipherMail console password

**Page**: the CipherMail console at `/ciphermail`

CipherMail has its **own** administrator account, separate from the Hermes login. The
installer creates it with a random password:

| Username | Password |
| --- | --- |
| `admin` | shown at the end of the install, and in `INSTALL_SUMMARY.txt` under **CIPHERMAIL CONSOLE** |

The password is also kept in `config/hermes/opt/hermes/creds/ciphermail_admin_password`
in the Hermes install directory. Authelia gates the `/ciphermail` path, so the console is
not reachable from the internet, but nothing in Hermes manages this account afterwards.
Sign in and change the password to one of your own.

**Installed before v261012?** Those installs created no CipherMail admin account at all,
so no login worked (the `admin` / `admin` this guide used to give never existed).
Upgrading to v261012 creates the account and saves its password to the file above.

---

## Step 1: System Identity (all topologies)

Two pages, because these settings do not live together.

### 1a. Hostname

**Page**: System → Server Setup

The install script sets `myhostname` from what you typed at the FQDN prompt, but you should double-check it matches your DNS A / MX records.

> **Dashboard nudge**: an orange callout `Placeholder hostname` fires (any topology) if `myhostname` still equals the seed default `hermes.domain.tld` or `console.host` equals `smtp.domain.tld`. Both should never appear on a Docker install (the install script overrides them), but if they do, this is the page to fix.

### 1b. Notification addresses and time zone

**Page**: System → System Settings

- **Postmaster address**: where bounce messages and admin notifications go
- **Admin email**: where alerts (license, system events) get delivered, including notification of a failed scheduled job
- **Time zone**: affects log timestamps and report scheduling
- **Telemetry**: enabled by default. Once a day Hermes sends a short usage report (a unique system ID, counts of recipients, domains and messages, version, build, time zone, edition and certificate type; never addresses, domain names or message content). Set it to **Disable** here if you prefer not to send it.

---

## Step 2: Console FQDN and a real certificate

**Required for mail server and hybrid. Optional for relay-only.**

**Pages**: System → Console Settings, then System → System Certificates

The installer leaves you with a console reachable at the host IP, secured by a self-signed
bootstrap certificate whose common name is `localhost`. That is deliberate, and it is enough
to log into the admin console and enough for mail to flow.

**It is not enough for Nextcloud.** Until you finish both parts of this step,
`https://<console-host>/nc/` login fails for every user, including the administrator. Webmail,
the Nextcloud Mail client, and file access are all unreachable until it is done.

### Why it fails

Nextcloud signs users in through OIDC. That is not a browser-only flow: the Nextcloud
container makes its own server-side HTTPS call back to the console address to reach the
identity provider. On a fresh install that call is refused, because the bootstrap certificate
is self-signed and its common name is `localhost`, which matches neither the host IP nor the
FQDN you intend to use.

Importing the bootstrap certificate into Nextcloud's trust store **does not fix this**. Trust
and name are two separate checks, and the name still does not match. The only fix is a
certificate issued for the console's real name.

### Part 1: point the console at an FQDN

Create a DNS A record for the name you want (for example `mail.example.tld`) pointing at this
host, and wait for it to resolve. Then open **System → Console Settings**, enter that FQDN,
and save. Hermes re-renders Nginx, Authelia and Nextcloud, and restarts the web stack.

The save is gated on DNS: if the name does not resolve to this host, Hermes keeps the current
address rather than locking you out.

### Part 2: install a real certificate for that FQDN

Go to **System → System Certificates** and issue or import a certificate covering the FQDN you
just set. The three paths are described under
[Real TLS Certificate](#real-tls-certificate-all-topologies) below.

The certificate must cover the **console address specifically**. A certificate valid for your
mail domain but not for the console name leaves Nextcloud login broken in exactly the same
way.

### Confirm it worked

Open `https://<your-fqdn>/nc/` and log in as any mailbox user. A successful sign-in means the
OIDC round trip completed, which is the thing that was failing.

If you see "Could not reach the OpenID Connect provider", one of the two parts is incomplete:
either the console is still on an IP, or the certificate does not cover the name in use.

### Part 3: bind the certificate to SMTP as well

**This is a separate setting and it is the one people miss.** Setting the Console Certificate
does **not** configure Postfix. They are two independent bindings:

| Role | Page | Serves |
| --- | --- | --- |
| Console Certificate | System → Console Settings | nginx on 443: `/admin`, `/users`, `/nc` |
| SMTP TLS certificate | **System → SMTP TLS Settings** | Postfix on 587 and 465 |

Go to **System → SMTP TLS Settings**, select the same certificate you bound to the console,
and save.

Skip this and the console looks perfect in a browser while **every mail client gets a
certificate error**, because Postfix is still serving the install-time bootstrap certificate
with common name `localhost`. Thunderbird, Outlook and phones either refuse the connection or
train the user to click through a warning every time.

It has to be the certificate covering the **console host**, because that is the name clients
are told to use: `autoconfig.cfm` reads `console.host` and hands it out as both the IMAP and
the SMTP server, and the SRV records on the Mailbox Domains page point at the same host.

Confirm it took:

```bash
docker exec hermes_postfix_dkim postconf -n | grep smtpd_tls_cert_file
```

It should name your real certificate. If it still says `bootstrap_hermes.pem`, the setting was
not saved. A browser check cannot tell you this, because the browser never connects to
Postfix.

> **Relay-only deployments** do not use Nextcloud, so the Nextcloud half of this step is not
> blocking. The certificate still matters if your users connect any mail client. Do it before
> handing the console to anyone else either way, so administrators are not training themselves
> to click through certificate warnings.

---

## Relay configuration

*For **relay-only** and **hybrid** deployments. If Hermes hosts your mailboxes and never forwards to a downstream MX, skip this whole section and follow **Mail server configuration** below.*

### A. Relay Domains

**Page**: Email Relay → Domains

Add **at least one domain** so Hermes knows what mail to accept on the SMTP port. Without this, every inbound message gets rejected with `Relay access denied`.

For each domain you'll choose:

| Field | What it controls |
| --- | --- |
| Domain | The recipient domain (e.g. `example.com`) |
| Recipient delivery mode | Where validated mail goes next: **relay** forwards to a downstream MX (the usual relay-topology choice) |
| Destination address / port | The downstream MX host + port that accepts the forwarded mail |
| Policy | Encryption policy applied to outbound mail for this domain (Pro only) |

### B. Relay Networks

**Page**: Email Relay → Relay Networks

Add the IP addresses or CIDR blocks of any **upstream MTA** (your customer's mail server, an application server that sends notification mail, etc.) that should be allowed to relay outbound mail through Hermes.

By default Hermes only trusts `127.0.0.1` and the Docker bridge subnet (`172.16.32.0/24`). Anything else needs to be added here.

### C. Relay Recipients

**Page**: Email Relay → Relay Recipients

Add the individual recipients (or wildcards) that Hermes should accept mail for. Validated mail is then forwarded to the destination set on the domain row in step A. Without at least one recipient, mail for the domain is rejected as unknown.

> **You may not have to type these.** If your recipients live in a directory,
> **Email Relay → Auto-Provisioning** reads the list on a schedule instead:
> LDAP / Active Directory, Google Workspace (any edition) or Microsoft 365. It stages
> what it finds for review before creating anything, and it never deletes a recipient.
> See [Auto-Provisioning](../admin/02-email-relay/auto-provisioning.md).

---

## Mail server configuration

*For **mail-server-only** and **hybrid** deployments. If Hermes only relays to a downstream MX and hosts no mailboxes, skip this whole section.*

### A. Mailbox Domains

**Page**: Email Server → Domains

Add **at least one mailbox domain**, the domain Hermes will host mailboxes for. This is a *different* page from Email Relay → Domains: it provisions the local-delivery side (Dovecot, autoconfig/autodiscover, webmail), not relay forwarding.

When you add a mailbox domain Hermes sets up the per-domain mail-client autoconfiguration. For TLS, mailbox domains need a certificate that also covers `autoconfig.<domain>` and `autodiscover.<domain>`. See **Real TLS Certificate** below.

### B. Mailboxes

**Page**: Email Server → Mailboxes

Create the individual mailboxes under your mailbox domain(s). Each mailbox row creates an LDAP user, a Dovecot maildir, and (optionally) a Nextcloud account for webmail/file access. Users log in to webmail via Authelia SSO at `https://<console-host>/nc/`.

---

## Optional but recommended

### Relay Host (Outbound Smarthost) *(relay / hybrid)*
**Page**: Email Relay → Relay Host

If outbound mail should route through an upstream provider (Gmail, Microsoft 365, SendGrid, etc.) instead of being sent directly to recipient MXes, configure the smarthost here. Authentication credentials are encrypted at rest using the Hermes install's key material.

### Pro License Activation *(all topologies)*
**Page**: System → Server Setup → License section

Enter your serial number to unlock Pro features (organizational signatures, encrypted mail, ARC sealing, Link Guard, etc.). Validation hits `validate.hermesseg.io` over HTTPS; the result is cached locally so Pro stays available during brief network outages.

### Real TLS Certificate *(all topologies)*
**Page**: System → System Certificates

Replace the bootstrap self-signed certificate with a real one before going live. On mail
server and hybrid installs this is **not optional**: Nextcloud login cannot work until the
console has an FQDN and a certificate issued for it. See
[Step 2](#step-2-console-fqdn-and-a-real-certificate). Three paths:

| Path | Tier | Workflow |
| --- | --- | --- |
| **Request ACME** | Both tiers | Click → enter domain → Let's Encrypt issues automatically, auto-renews |
| **Import Certificate** | Both tiers | Paste cert + key + chain from any CA you already have |
| **Generate CSR** | Both tiers | Generate signing request → submit to CA → import the result via the **Import Certificate** path |

For mailbox-hosting domains, see the in-app "Choosing the Right Certificate Type" panel on the System Certificates page; mailbox certs need SAN coverage for `autoconfig.<domain>` and `autodiscover.<domain>`.

> **Dashboard nudge**: blue informational callout `Self-signed cert` fires when the only row in `system_certificates` is the install-generated bootstrap (no real cert has been imported yet). Mail flows on the bootstrap certificate and clients get a TLS warning, but on mail server and hybrid installs the consequence is larger than a warning: **Nextcloud login does not work at all** until a real certificate covering the console FQDN is in place. See [Step 2](#step-2-console-fqdn-and-a-real-certificate).

### DKIM Signing *(all topologies)*
**Page**: Content Checks → DKIM Settings

**A fresh install has no DKIM keys, and that is expected.** Keys are per-domain, so they cannot exist before your domains do. Until you generate one, `KeyTable`, `SigningTable` and the `dkim_sign` table are all empty and `/opt/hermes/dkim/keys` holds nothing. OpenDKIM is running correctly the whole time; it simply has nothing to sign with.

The order matters:

1. **Add the domain first**: Email Relay → Domains, or Email Server → Domains
2. **Generate the key**: Content Checks → DKIM Settings, select the domain, choose a selector and key size
3. **Publish the TXT record** the page gives you at your DNS provider
4. **Verify**: the page re-checks the published record and reports a match

Repeat per domain. Outbound mail for a domain is not signed until step 3 has propagated.

### DNS for Mail Flow *(all topologies)*
Beyond the gateway itself, DNS is what makes mail actually arrive. The install script does **not** touch DNS; you do this at your registrar. "Your domains" below means relay domains, mailbox domains, or both, whichever you configured above.

| Record | Where it points | Why |
| --- | --- | --- |
| `MX` for each domain | The Hermes mail hostname (e.g. `mail.example.com`) | Inbound mail routing |
| `A` for the mail hostname | Hermes public IP | Resolves the MX target |
| Reverse DNS (PTR) for the IP | The mail hostname | Outbound deliverability; most receivers reject mismatched PTR |
| `SPF` for each sending domain | Includes Hermes IP | Authenticates outbound; reduces spam-folder rate |
| `SPF` for the mail hostname | TXT at the mail hostname: `v=spf1 a -all` | Lets bounce notices reach Gmail and other strict receivers |
| `DKIM` selector → public key | Generated under Content Checks → DKIM Settings | Cryptographic signing of outbound |
| `DMARC` policy | TXT at `_dmarc.example.com` | Defines what receivers do with SPF/DKIM failures |

**Important:** The SPF record on the mail hostname is separate from the SPF record on your domains, and listing the mail hostname in a domain's record does not replace it. A bounce notice has an empty sender, so receivers check the name the server introduces itself with instead of your domain. Without a record on that name, Gmail refuses the bounce with `550 5.7.26` and the sender is never told their message failed. Normal mail is not affected.

To find the mail hostname and check for a record, run the first command on the Hermes host, then run the second with the name it prints in place of `mail.example.com`:

```bash
docker exec hermes_postfix_dkim postconf -h myhostname
dig +short TXT mail.example.com
```

The second command should print `"v=spf1 a -all"`. The `a` allows the IP address in the mail hostname's `A` record, so the hostname needs that `A` record too.

### Antispam Settings (Pyzor / Razor / Bayes) *(all topologies)*
**Page**: Content Checks → **Antispam Settings** (both the on/off switches and the one-time actions)

Spam filtering works out of the box from SpamAssassin's rule set, RBLs, ClamAV and the malware feeds. Three optional components need a deliberate decision from you.

#### Collaborative network checks (Pyzor, Razor, DCC)

These check a message's fingerprint against a shared network of reporters. They are effective, and they **transmit a digest of every message you scan to a third party**. That is a decision for you, not for us.

- **From v260807 they ship disabled.** Enable them under **Antispam Settings** if you want them.
- **On installs predating v260807** they were enabled but never registered, so they contributed nothing. Enabling them properly is the same procedure.

Once enabled:

| Check | What it needs |
| --- | --- |
| **Pyzor** | Nothing. It works as soon as it's enabled (outbound internet required). |
| **Razor** | A one-time registration via **Content Checks → Antispam Settings → Initialize Razor**. Until this runs, Razor returns no result. |
| **DCC** | Not included in the published image for licensing reasons. See [Antispam Settings](../admin/04-content-checks/antispam-settings.md) if you want to add it. |

#### Bayes

The Bayesian classifier learns what *your* mail looks like. It ships **empty** and contributes **no score at all** until it has learned roughly 200 spam and 200 ham messages. That is SpamAssassin's own safety threshold, not a Hermes limitation.

- Train it with **Train as Spam** / **Train as Ham** in Quarantine and Message History. Users can do this from their own portal too.
- **Automatic learning is off by default and we recommend leaving it off.** Autolearn trains on whatever the rule set already decided, so it reinforces the rules' mistakes as readily as their successes, and on a gateway that sees mostly spam it skews badly.
- **Installs predating v260807** carry a Bayes corpus that shipped with Hermes, trained on unrelated mail. The v260807 upgrade clears it once so your gateway learns from your own traffic.

### Barracuda Central Registration *(all topologies)*
Hermes' Postfix `postscreen` DNSBL list includes **`b.barracudacentral.org`**, and Barracuda Central only answers queries from **registered** IPs. Register your gateway's sending IP (free) at the Barracuda Reputation Block List site so those lookups return results instead of being silently ignored.

---

## Before you hand this over

Mail flows once the steps above are done. These are what separate a working gateway
from one you can operate.

### Backups *(all topologies)*
**Page**: System → Backup/Restore

**Nothing here is scheduled for you.** `system_backup.sh` runs from **host cron**, not
from the in-app scheduler, and that is deliberate: a backup that depends on the stack
being healthy is not a backup.

The page documents the flags and the restore side. Two things worth doing in order:

1. Run a backup by hand once and confirm it completes.
2. Verify the e-mail notification path *before* wiring it into cron, so a failure
   actually reaches you instead of failing quietly at 3am.

This is the one item on this page that cannot be fixed after you need it.

### Know how you will notice a full disk *(all topologies)*

**Hermes does not alert you when a disk fills.** Worth stating plainly, because the
first symptom is not a disk warning, it is mail being deferred:

```
452 4.3.1 Insufficient system storage
```

Postfix refuses to accept a message when free space drops below a threshold. Senders
retry so nothing is lost, but delivery stops, and nothing in that message points
anywhere near the disk.

What grows without a ceiling:

| Tier | Holds | Sized by |
| --- | --- | --- |
| **Archive** | Every processed message, not only blocked mail | Total mail volume |
| **Data** | Databases, queues and all service logs | Volume plus log retention |

The **Archive** tier looks after itself: when it reaches **90%**, the oldest archived
mail is permanently deleted until it is down to 85%. Mail newer than 30 days is never
deleted; if that is not enough, the administrator gets an e-mail. Change the three
values under System, System Settings, Mail Archive Cleanup.

Nothing watches the other tiers or the OS disk, so `df -h` on the host belongs in
whatever monitoring you already run.

### Access hardening *(Pro)*
**Pages**: System → IPS, System → Console Firewall

Fail2ban protects **every** install, Community included. The container runs regardless
of edition and bans on the same triggers. What Pro adds is the interface: seeing active
bans, tuning jails, thresholds and durations, and Console Firewall for restricting
which source IPs can reach the admin console at all.

On Community there is nothing to configure here and nothing missing. The protection is
already running.

#### Whitelist your own addresses before someone locks you out

Fail2ban bans by source address. Behind NAT, one person mistyping their webmail
password a few times can ban your whole office's public address, which cuts
**everyone** there off from every service on this host, the admin console
included.

Before handing the gateway over, add the addresses you manage it from (office
public IPs, VPN ranges): **System → IPS → IP Whitelist (Never Ban) → Add
IP/CIDR**, then click **Apply Settings**. The whitelist page is part of Pro.

If an address is already banned, on any edition, unban it from the Docker host.
The first command lists what is banned; in the second, replace `<address>` with
the banned address it shows (for example `192.0.2.10`):

```bash
docker exec hermes_fail2ban fail2ban-client banned
docker exec hermes_fail2ban fail2ban-client unban <address>
```

## Things that look broken but aren't

A fresh install leaves several things deliberately empty. If you go looking under the hood before configuring anything, these are the ones that reliably cause alarm.

| What you see | Why | What to do |
| --- | --- | --- |
| **No DKIM keys.** `KeyTable`, `SigningTable` and `dkim_sign` are empty; `/opt/hermes/dkim/keys` holds nothing | Keys are per-domain and can't precede your domains | [Generate them](#dkim-signing-all-topologies) after adding a domain |
| **MariaDB root has no password.** `docker exec hermes_db_server mariadb -u root` connects with no credentials | `root@localhost` uses the **`unix_socket`** plugin, so it only trusts a process already running as root inside the container. The password in `INSTALL_SUMMARY.txt` belongs to `root@'%'`, the remote entry, and port 3306 is not published to the host | Nothing. This is the intended design |
| **The `migrations` table is empty** | It records one-time upgrade migrations. A fresh install has never upgraded, so there is nothing to record | Nothing |
| **Bayes reports no data / no effect on scores** | It ships empty and stays inert until ~200 spam + 200 ham are learned | [Train it](#antispam-settings-pyzor--razor--bayes-all-topologies) |
| **`ecprivkey.pem` and `ecpubkey.pem` are empty files** | Mailbox encryption is off by default. The placeholder files exist only so Docker doesn't create directories in their place | Enable it under Email Server → Settings, which generates the real key pair. The files are in `config/hermes/opt/hermes/keys/` under the install folder and are part of the Hermes system backup. **Back the keys up**: losing them makes encrypted mail permanently unreadable |

### Nextcloud login needs the console FQDN and a real certificate first

Before anything below matters, the console must be on an FQDN with a certificate issued for
it. On a fresh install neither is true, and `/nc/` login fails for everyone with "Could not
reach the OpenID Connect provider". This is the single most common reason webmail appears
broken on a new deployment. See [Step 2](#step-2-console-fqdn-and-a-real-certificate).

Trusting the bootstrap certificate inside the Nextcloud container does not help, because its
common name is `localhost` and will never match the console address.

### Nextcloud must be enabled when you create the mailbox

**Enable Nextcloud on the Add Mailbox form, not afterwards.** The setting controls three things at once: `/nc` access, the Nextcloud account itself, and the Nextcloud Mail profile that authenticates to Dovecot on the user's behalf.

The default comes from the domain's own Nextcloud setting, which is off unless you turned it on when you added the domain, so it is easy to leave off without noticing.

If Nextcloud Mail shows no account, or reports an authentication failure, that is the cause. **Do not try to add the account by hand with the user's login password**. It will never work, because the login password is not a mail credential. Hermes authenticates IMAP and SMTP only against app passwords, and Nextcloud Mail uses an automatically managed one the user never sees. Thunderbird and phones use app passwords the user generates in the portal under **My App Passwords**.

> Installs predating v260807: enabling Nextcloud *after* a mailbox was created did not provision the Mail profile. The v260807 upgrade repairs affected mailboxes automatically.

---

## Dashboard nudges

The admin dashboard surfaces two universal callout banners under the navbar. These apply regardless of topology:

| Color | Priority | Trigger |
| --- | --- | --- |
| Orange `Placeholder hostname` | 2 | `myhostname` or `console.host` still at the seed placeholder (`hermes.domain.tld` / `smtp.domain.tld`) |
| Blue `Self-signed cert` | 3 | Only the bootstrap cert exists in System Certificates; no real cert imported yet |

Each banner links directly to the page where you'd fix the underlying condition and disappears automatically as soon as the check passes. The topology-specific steps (relay domains, networks, recipients, mailbox domains, mailboxes) intentionally don't have dashboard nudges; they depend on which topology you're using and the guidance above covers them.

---

## After you finish these steps

1. **Inbound test**: send a message from an external account to a recipient on one of your domains. Check Reports → Mail Log to confirm it reached Hermes and was handed off (relay) or delivered to the mailbox (mail server).
2. **Outbound test** *(relay / hybrid)*: send a message from your customer MTA (the one whose IP you added to Relay Networks) to an external recipient. Confirm DKIM/SPF pass on the receiver side.
3. **Webmail test** *(mail server / hybrid)*: log in to `https://<console-host>/nc/` as one of your new mailbox users (Authelia SSO) and confirm send/receive. If this fails with "Could not reach the OpenID Connect provider", [Step 2](#step-2-console-fqdn-and-a-real-certificate) is incomplete: the console is still on an IP, or the certificate does not cover the name in use.
4. Open the **Admin Console** home page and confirm both setup nudges are gone (placeholder hostname + self-signed cert).
5. If you set up Pro features, verify `session.edition` reads "Pro" in the top-right corner of any admin page.
6. **Confirm the security items from Step 0 actually stuck**, since none of them nudge you:
   - Signing out and back in prompts for your second factor
   - You can sign in at `/ciphermail` with the password you set, not the generated one
   - The admin account's e-mail address is one you read
7. **Confirm a backup has run** and that its notification reached you, not just that cron is installed.

You're done. Welcome to Hermes SEG.
