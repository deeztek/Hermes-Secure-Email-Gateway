# System Logs

Admin path: **System > System Logs** (`view_system_logs.cfm`,
`schedule/message_cleanup.cfm`).

This page is a SQL-backed log viewer over **rsyslog's `SystemEvents`
table** in the `Syslog` database. Since v261214 (#432) every Hermes service
logs there, so one search covers mail flow, web access, logins, webmail,
Nextcloud, Link Guard and the rest. The page reads the table with a date
range, optional facility filter, optional search text and a row limit, and
renders the result in a sortable DataTable.

Pairs with [Mail Queue](mail-queue.md): the Mail Queue viewer shows
what Postfix is currently holding; this page shows the historical log
trail (connection negotiation, milter results, content-filter verdicts,
delivery outcomes, bounce generation) that explains *why* a message did
or did not make it through.

## The log pipeline

Three routes lead into the collector, and from there to the table and,
if set up, to a remote syslog server:

```
  mail-side containers
  postfix_dkim, mail_filter,  --> +---------------+       +--------------------+
  dmarc, ldap (TCP :514)          | hermes_syslog | ----> | hermes_db_server   |
                                  |  imtcp :514   |       | Syslog.SystemEvents|
  log files (read-only)           |  imfile       |       +---------+----------+
  nginx, dovecot, authelia,   --> |  imudp :514   |                 |
  openarc, clamav, nextcloud      |  masking      |                 v
                                  +-------+-------+       view_system_logs.cfm
  container output                        |
  linkguard, body_milter,     -->         | (Pro, optional)
  ciphermail, unbound, mariadb,           v
  ofelia, console, fail2ban         remote syslog / SIEM
  (Docker logging driver "syslog", UDP)   UDP, TCP or TLS
```

**Mail-side containers.** Postfix, the mail filter, DMARC and LDAP each run
their own rsyslogd and send their `mail.*` stream (LDAP: `slapd` only) to
`hermes_syslog` over TCP. Each keeps a disk queue (up to 100 MB, in its own
rsyslog work directory) while `hermes_syslog` is unreachable, so a restart of
the collector loses nothing. The config is
`config/<service>/etc/rsyslog.d/mysql.conf`, rendered from
`mysql.conf.template` in the same folder. Until v261214 these containers
wrote to MariaDB themselves with the Syslog DB login in that file; since
v261214 (#435) the file holds no credentials, and the upgrade rewrites it.

**`hermes_syslog`** (image `hermes-syslog`, `${IPV4SUBNET}.122`) collects
everything. Its configuration is `config/syslog/rsyslog.conf`; after a change, run
`docker restart hermes_syslog`.

- *Files.* It mounts the log volumes of nginx, Dovecot, Authelia, OpenARC,
  the mail filter (ClamAV) and Nextcloud read-only and follows the files.
  The services keep writing their files exactly as before. File positions
  are saved in the `syslog_state` volume (`${DATA_MOUNT}/syslog/state`), so a
  restart continues where it stopped, and the nightly rotation (truncate in
  place) is followed. On the very first start each file is read from its
  end: lines from before the upgrade are not imported.
- *Container output.* Eight services use Docker's `syslog` logging driver
  with a tag naming them (`linkguard`, `body_milter`, `ciphermail`,
  `unbound`, `mariadb`, `ofelia`, `console`, `fail2ban`). Docker sends their
  output to `hermes_syslog` over UDP. Output on stderr is stored as error
  priority. `docker logs` still works for these containers, from Docker's
  local copy (`cache-max-size` / `cache-max-file` in `docker-compose.yml`).
- *Masking.* Before a line is stored, tokens in web addresses are replaced
  with `****` plus their last 4 characters: sensitive URL parameters (token,
  code, state, key, secret, password, signature, session, ticket, Link
  Guard's link token), Nextcloud share tokens, and long random-looking path
  segments such as reset links. The files keep the full lines.
- *Credentials.* The Syslog DB login comes from the Docker secrets
  `SYSLOG_DB_USERNAME` / `SYSLOG_DB_PASSWORD`, the same `creds/syslog_*`
  files the console uses. No rendered config file holds them.

> **Operational consequence.** If MariaDB is down, `hermes_syslog` queues
> lines (in memory, spilling to its state volume, up to 200 MB) and writes
> them when the database is back. If `hermes_syslog` itself is down, the
> mail-side containers queue on disk and send when it is back; container output sent
> over UDP during that time is not stored (it is still in `docker logs`),
> and the files are caught up when it starts again.

## Body milter lines and Detailed Message Processing Logging

The body milter (disclaimers, signatures, external banners, Link Guard)
logs under the Facility `body_milter`. Every line it writes while
handling a message ends with a tag naming that message:

```
disclaimer applied: sender=jane@domain.tld option=legal plain=1 html=1 direction=outbound [qid=4ABC12DEF3 msgid=<abc123@domain.tld>]
```

`qid` is the Postfix queue ID and `msgid` the Message-ID header. Mail
that arrives without a Message-ID has only `qid`.

To see one message's lines, open it in **Message History** and click
**Processing Log**. That opens this page filtered to `body_milter`, the
message's Message-ID and the day before to the day after it. You can also
choose the `body_milter` Facility and search for a queue ID or
Message-ID yourself.

By default only what happened is logged: a step that applied, was
skipped (for example signed mail) or failed. To also see why a step
did **not** apply, turn on **Detailed Message Processing Logging** on
this page:

1. Choose a **Duration**: 1, 4 or 24 hours.
2. Click **Turn On**. The status shows the time it turns itself off.
3. Send the message again, then open its **Processing Log**.
4. Click **Turn Off** when you are done, or let it expire.

It takes effect with the next message; nothing restarts. While it is
on, **Restart Timer** sets a new end time, counted from now, for the
duration chosen.

While it is on, each message gets one line per step that did not apply,
with the reason, plus a summary line:

```
disclaimer not applied: no disclaimer set for this sender (sender=jane@domain.tld, direction=outbound) [qid=... msgid=...]
external_banner not applied: outbound mail; external_banner runs on inbound mail (...)
message: direction=outbound trusted=True recipients=2 applied=signature [qid=... msgid=...]
```

That is 3 to 6 extra lines per message, so leave it on only while you
look into a problem. Link Guard reasons stay general on purpose (for
example "Link Guard is off for the recipient domain"); no link addresses
are logged.

The switch is the file
`config/body_milter/etc/hermes/body_milter/detailed_logging` in the
install folder. It holds the time detailed logging ends (Unix time; 0 =
off). The milter checks it with each message, so turning it on or off
needs no restart. It never stays on longer than 7 days, whatever the
file says.

## Remote Syslog (Pro)

The **Remote Syslog** card on this page forwards every line that reaches
System Logs to a remote syslog server or SIEM as it arrives. Pro only: on
Community the card says so and shows no form.

| Field | Values | Notes |
|---|---|---|
| Forward to a remote syslog server | on / off | Off writes a config with no forward action. |
| Server | host name or IP address | Required to turn forwarding on. |
| Port | 1 to 65535 | 514 for UDP/TCP, 6514 for TLS (the page suggests them when you switch). |
| Protocol | UDP, TCP, TLS | Use TCP or TLS where the server accepts them. UDP does not queue: lines sent while the server is down are lost. TLS is TCP with certificate checking. |
| Format | RFC 5424 (default), RFC 3164, JSON | JSON: one object per line with `timestamp`, `host`, `program`, `pid`, `facility`, `severity`, `message`. |
| CA certificate | PEM, TLS only | The CA that issued the server's certificate. Leave blank to keep the current one; "Current" shows its subject and expiry. Private keys are refused. |
| Certificate check | Must match the server name (default), Must be valid, any name | TLS only. |

To set it up:

1. Go to **System > System Logs** and expand **Remote Syslog**. The card is
   collapsed; its header shows **On** with the server, port and protocol, or
   **Off**. It opens on its own after Save or Send test message.
2. Turn on **Forward to a remote syslog server**.
3. Enter **Server**, **Port**, **Protocol** and **Format**. For TLS, paste the
   **CA certificate** and choose the **Certificate check**.
4. Click **Save**. Hermes checks the new configuration and restarts
   `hermes_syslog`. A configuration that fails the check is not applied and
   the page shows rsyslog's error.
5. Click **Send test message** and look for "Hermes SEG test message for
   remote syslog" in your SIEM. With TCP and TLS the result is green only when
   `hermes_syslog` has a working connection to the server. Otherwise it is red,
   with the latest error if there is one, after up to 20 seconds. With UDP
   Hermes cannot tell whether the message arrived.

What is sent:

- **The masked lines**, the same as stored in the database (see *Masking*
  above). The log files on the containers keep the full lines.
- **Every line**, from all services, after the filters described under
  [What is left out on purpose](#what-is-left-out-on-purpose).
- **Host name**: the server name (Postfix `myhostname`), shown on the card.
- **Queueing** (TCP or TLS, not UDP): up to 500 MB on the `syslog_state` volume while the remote
  server is unreachable; sent in order when it is back. Sending never
  delays the database copy.
  Queueing starts when the connection fails. Syslog has no acknowledgement,
  so lines sent while the connection still looks open, but the server no
  longer reads them, can be lost. With UDP nothing is queued and no
  error is shown. The System Logs database has every line either way.
- **While forwarding is off**: nothing is queued. Lines logged in that time
  stay in System Logs and are not sent when forwarding is turned on again.

Files: the console writes `config/syslog/forward.conf` and, for TLS,
`config/syslog/forward-ca.pem` (both per host, not in git).
`config/syslog/rsyslog.conf` includes `forward.conf` and holds the three
formats. Settings are the `syslog_forward_*` rows in `system_settings`.

**Server name on a private network.** If the server's name leads to a public
address from Hermes, add a Local DNS Override with its private address under
[DNS Resolver](dns-resolver.md). The name can then stay in **Server**, which
the "Must match the server name" check needs. Click **Send test message**
afterwards and check that it arrives.

**Licence.** Forwarding needs an active Pro licence. The settings are kept if the
licence lapses, and forwarding resumes after a renewal.

## What lands in `SystemEvents`

| Facility | Source | Route |
|---|---|---|
| `postfix/*`, `opendkim` | Postfix, OpenDKIM | mail-side rsyslogd |
| `amavis` | Content filter verdicts | mail-side rsyslogd |
| `opendmarc` | DMARC verdicts | mail-side rsyslogd |
| `slapd` | LDAP (uses the `mail` facility, see [LDAP & RemoteAuth](ldap-remoteauth.md)) | mail-side rsyslogd |
| `nginx-access` | Console, portal, webmail and Nextcloud requests | file |
| `nginx` | Nginx errors, TLS handshake failures | file |
| `dovecot` | IMAP and POP sessions, LMTP delivery, quota | file (`dovecot.log` + `dovecot-info.log`) |
| `authelia` | Console logins, MFA, lockouts | file |
| `openarc` | ARC sealing and verification | file |
| `clamav` | Signature loads and failures | file |
| `nextcloud` | Nextcloud log (JSON, one line per entry) | file |
| `linkguard` | Link rewriting and click verdicts | container output |
| `body_milter` | Disclaimers, banners, signatures | container output |
| `ciphermail` | S/MIME and PGP | container output |
| `unbound` | DNS, DNSSEC, DNSBL lookups | container output |
| `mariadb` | Database errors and startup | container output |
| `ofelia` | Scheduled task runs | container output |
| `console` | The admin console server (CommandBox/Lucee) | container output |
| `fail2ban` | Bans and the rules that triggered them | container output |

## What is left out on purpose

These are many and rarely needed. The console lists them under **Logs Not
Shown Here**, with the commands below. Run them on the Hermes host over SSH.

| Not stored | How to read it |
|---|---|
| Dovecot debug log | `docker exec hermes_dovecot tail -n 200 /logs/dovecot-debug.log` |
| Authelia `debug` and `trace` lines, except successful logins | `docker exec hermes_authelia tail -n 200 /logs/authelia.log` |
| Nginx requests for images, scripts, stylesheets and fonts | `docker exec hermes_nginx tail -n 200 /var/log/nginx/hermes_access.log` |
| Lucee errors (the console's own page errors) | `docker exec hermes_commandbox tail -n 200 /serverhome/WEB-INF/lucee-server/context/logs/exception.log` |

A page that does not exist shows a Hermes "Page not found" page (404). A page
error shows Lucee's detailed error in the Admin Console only. Everywhere else,
including the User Console and the password reset pages, it shows a generic
"Something went wrong" page (500), so visitors never see file paths or code.
The full error is always in `exception.log` above.

The full, unmasked lines stay in the files. Dovecot's and Authelia's logs are
also mounted into `hermes_fail2ban` at `/remotelogs/...`; that is a
read-only view for fail2ban, not where to read them.

### Older entries are in an archive

The log files are rotated nightly and compressed, keeping as many days as
the Log Retention period set on this page. Lines from before the upgrade to
v261214 are only in the files. `zgrep` reads the compressed ones without
unpacking:

```bash
docker exec hermes_dovecot sh -c "zgrep PATTERN /logs/*.gz"
```

Rotation is one scheduled task, `hermes-service-log-rotate`, covering all eight
log volumes. Retention comes from the Log Retention setting on this page, with
one exception: Authelia keeps its own value from
[Authentication Settings](authentication-settings.md), because that control
already exists and folding it into the global value would have left a dropdown
that silently did nothing.

Nextcloud is in the task too, by explicit path rather than by scanning its
data directory. Its own rotation is switched off, because that rotation is a
Nextcloud background job and nothing schedules Nextcloud's cron, so it
effectively did not run: one install had 580 MB of live log and a six month old
496 MB archive. That wider problem is tracked separately; the log itself is
bounded here regardless.

MariaDB and the containers that log only to their own output are capped by
Docker rather than rotated.

Leave the task enabled. Nothing else bounds these files, because no Hermes
image runs cron and so the `logrotate` configuration inside those images never
executes. A full Data volume makes Postfix defer every message with
`452 4.3.1 Insufficient system storage`, which reads as a mail problem and is
not one.

## The `SystemEvents` schema

`config/database/syslog_schema.sql` defines the table: rsyslog's
standard columns, InnoDB, `utf8mb4` (since v261214, #184). Before that it
was MyISAM `latin1`, rsyslog's original schema. With `latin1`, MariaDB
refused every log line containing a character outside Latin-1 (a check
mark, an emoji, most non-Western names) and rsyslog dropped the line, so
those lines were missing from the page. The v261214 upgrade converts the
table (`updates/v261214/scripts/20-syslog-table.sh`); see
[Converting an existing table](#converting-an-existing-table). The viewer
touches only four columns:

| Column | Type | Used for |
|---|---|---|
| `ReceivedAt` | `datetime` | Date-range filter, sort order, displayed timestamp |
| `Message` | `text` | The log line body; the Search field |
| `SysLogTag` | `varchar(60)` | Facility filter; rendered as a badge per row. Format is typically `<program>[<pid>]:` (e.g. `postfix/smtpd[12345]:`) |
| `Facility` | `smallint` | Present but not read by the viewer |

Two indexes:

```sql
KEY `idx_systemevents_receivedat` (`ReceivedAt`),
KEY `idx_systemevents_tag_receivedat` (`SysLogTag`, `ReceivedAt`)
```

The composite covers both the bare date-range query and the
facility-filtered date-range query (which uses `SysLogTag LIKE
'<facility>%'` and an `ORDER BY ReceivedAt DESC`). Until v261214 they
existed only on fresh installs; the v261214 conversion adds them to
existing tables.

### Converting an existing table

The upgrade runs the conversion once. It needs free space on the Data
disk of at least twice the table size, because MariaDB copies the table.
With less, it skips the conversion, leaves the table as it was and prints
the sizes; free some space and run it from the install folder:

```bash
sudo bash updates/v261214/scripts/20-syslog-table.sh
```

Logging goes on while it runs. Expect roughly 15 seconds per million
rows. Running it again on a converted table changes nothing.

The Facility dropdown is populated by a separate query that pulls
distinct values of `SUBSTRING_INDEX(SysLogTag, '[', 1)` over the
current date range — so the available facilities reflect what actually
logged during the window, not a static enum.

## Fields on the page

### Log Retention

Stored in `parameters2` with `parameter = 'system_log_retention'` and
`module = 'systemlog'`. The dropdown offers 7 / 15 / 30 / 60 / 90 / 120
/ 180 days; the seed value is 30. Saving the form just updates the row
— it does not run the cleanup immediately.

The actual deletion runs in `schedule/message_cleanup.cfm`, scheduled
by Ofelia (the in-stack cron container) once per night. The cleanup
job reads the retention value, computes `today - N days`, and deletes
older rows in batches of 10,000:

```sql
DELETE FROM SystemEvents WHERE ReceivedAt < ? LIMIT 10000   -- repeated
```

One DELETE of millions of rows held the table for minutes; batches keep
each step short so logging goes on in between. A run stops after 20
million rows and the next night continues. A retention value in the table
that is not a number from 1 to 3650 is treated as 30. The form accepts
only the values in the dropdown.

This is the same cleanup job that prunes the Amavis quarantine on the
data tier — log retention and quarantine retention share the schedule
but have independent thresholds. See [Scheduled
Tasks](scheduled-tasks.md) for the full Ofelia job list and how to run
the cleanup on demand.

> **Operational consequence.** Changing the retention value does not
> shrink the table until the next nightly cleanup runs. To force an
> immediate prune after dialing the value down, trigger the cleanup
> job from the Scheduled Tasks page.

### Start Date / Time and End Date / Time

Tempus Dominus datetime pickers with second-level resolution. Defaults
are the last 24 hours (midnight-to-midnight on today rounded back).
Both go into the query as `cf_sql_timestamp` parameters via
`cfqueryparam` — there is no string concatenation in the SQL.

### Facility

A Tom Select multi-select. Empty (no chips) means "all facilities".
Each chip matches the tag exactly, with or without a process ID
(`<facility>[pid]:` or `<facility>:`), so `nginx` does not also bring in
`nginx-access`, and `postfix/smtp` does not bring in `postfix/smtpd`.
Chips are OR'd together. The facility list is recomputed every time the
page loads against the current date range; there is no cached enum.

**Which service is which?** next to the label opens a short list of each
facility and the service it comes from, the same as
[What lands in `SystemEvents`](#what-lands-in-systemevents).

### Search

Text to look for in the log message, for example an e-mail address, a
queue ID or an IP address. The database searches every message in the
date range (and selected facilities), not only the rows on the page, so a
match from early in a busy day is found even when the Limit would have cut
it off. Not case-sensitive; `%` and `_` are matched as they are, not as
wildcards. At most 200 characters, no line breaks or tabs; longer text is
refused with a message and not used.

The DataTable's own search box above the table only filters the rows
already shown.

### Limit

One of `1000 / 1500 / 2500 / 5000 / 10000 / 15000`. The viewer
validates against this exact list and falls back to `1000` if an
out-of-range value is passed. A yellow callout appears when the
selected limit is 10000 or higher, and another when the result reached
the limit, because older matches in the range are then not listed.

> **Why the cap and not unlimited.** The DataTable widget needs to
> render every row into the DOM up front (it does not use
> server-side pagination). A 10,000-row table is already heavy in the
> browser; an unbounded fetch on a multi-month-deep `SystemEvents`
> table would lock the page.

## Long messages

Messages longer than 500 characters, such as Nextcloud's JSON entries with
stack traces, show about 5 lines. Click the message to show all of it, and
again to collapse it. Copy, CSV, Excel, PDF and Print always export the full
text.

## Reading the badges

The Facility badge contains the raw `SysLogTag` value, which Postfix
and friends format as `<program>[<pid>]:`. A few high-frequency tags
worth recognising:

| Tag | Meaning |
|---|---|
| `postfix/smtpd` | Inbound SMTP — connection, EHLO, helo, rcpt, milter results |
| `postfix/cleanup` | Header normalisation, header_checks, milter signing |
| `postfix/qmgr` | Queue manager — message scheduling, expiry |
| `postfix/smtp` | Outbound delivery to remote MX |
| `postfix/lmtp` | Local delivery to Dovecot |
| `postfix/bounce` | Bounce message generation |
| `amavis` | Content-filter verdicts (`Passed CLEAN`, `Blocked SPAM`, virus names) |
| `opendkim` | DKIM signing on outbound, verifying on inbound |
| `opendmarc` | DMARC alignment verdicts |
| `openarc` | ARC seal verdicts (if enabled) |
| `slapd` | LDAP — bind / search / modify operations |

The badge shows the full tag. Selecting `postfix/smtpd` in the Facility
dropdown matches `postfix/smtpd[12345]`, `postfix/smtpd[12346]`, and so on.
The services added in v261214 are listed under
[What lands in `SystemEvents`](#what-lands-in-systemevents).

## Performance notes

With the two baseline indexes the common query shapes are O(log n) on
`ReceivedAt`:

- Last-24-hour, all facilities, limit 1000 — fast on any table size.
- Last-24-hour, one facility, limit 1000 — covered by the composite
  index, also fast.
- Multi-month window, all facilities, limit 10000 — slow on large
  tables; the index narrows the range but 10000 rows of `text` data is
  the bottleneck. Pull a tighter window.
- Search text: the date range is narrowed by the index, then each
  message in it is scanned. A day is quick; a month on a busy gateway
  takes longer. Add a facility to narrow it further.
- `SELECT DISTINCT SUBSTRING_INDEX(SysLogTag, '[', 1)` for the
  facility dropdown — fast on a 24-hour window, noticeably slower on
  weeks-deep windows because the index does not help with the
  expression.

If the table has grown into the tens of millions of rows because
retention was left at 180 days on a high-traffic gateway, dial
retention down and let the next nightly cleanup prune, or run the
cleanup job manually from [Scheduled Tasks](scheduled-tasks.md).

## Related pages

- [Mail Queue](mail-queue.md) — live view of what Postfix is holding;
  pair with this page to trace a stuck message from queue to log.
- [Scheduled Tasks](scheduled-tasks.md) — the Ofelia job that runs the
  retention cleanup.
- [LDAP & RemoteAuth](ldap-remoteauth.md): context on why slapd
  appears in `mail.*` (it is configured to use the `mail` facility).
- [Intrusion Prevention](intrusion-prevention.md) and
  [Admin Console Firewall](admin-console-firewall.md) — auth-side and
  HTTP-side log surfaces that do not land in `SystemEvents`.
- [Authentication Settings](authentication-settings.md) — Authelia
  log location and what auth events look like on disk.
