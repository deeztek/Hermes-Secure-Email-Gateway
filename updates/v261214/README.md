# Hermes SEG v261214

## Synopsis

A large feature release. Nextcloud moves to 35.0.4, with optional Nextcloud
Office; every service now logs to one searchable System Logs page, with
forwarding to a SIEM (Pro); the dashboard gets new cards; and Outlook,
calendar and contact setup is guided. Defaults are sized for larger installs.
It also fixes outbound TLS, mailbox encryption at rest, and webmail memory
for large mailboxes. Upgrade recommended: read Upgrading first, because old
archived mail may be deleted within an hour of the upgrade.

## New features

- **Mail Archive Cleanup settings.** System Settings has a new card for how
  full the archive disk may get before the oldest mail is deleted, where
  deleting stops, and the age below which mail is never deleted. It also shows
  the last cleanup. The administrator is e-mailed when the cleanup cannot free
  enough space or fails.
- **Disk Space Health Check.** Every 15 minutes Hermes checks the system disk
  and the Data, Archive, Vmail and Nextcloud storage, and e-mails the
  administrator when a disk reaches 85% (adjustable under System
  Notifications), repeated once a day, and every 15 minutes from 95%. It
  also sends a Pushover alert when Pushover is set up.
  Before this release nothing warned about a disk filling up.
- **System Notifications reorganized.** Pushover settings come first, then a
  new Health Checks card: both checks with their warning levels, current values, whether
  they are enabled in Scheduled Tasks, and their Pushover switches. It says
  that warnings are always e-mailed and links to Scheduled Tasks for
  turning a check off.
- **Mail queue warning level.** The number of queued messages that
  triggers the Mail Queue Health Check (was fixed at 20) can be set under
  System Notifications.
- **All logs in System Logs.** A new container, `hermes_syslog`, brings
  every service into System Logs: nginx (console, portal, webmail and
  Nextcloud requests and errors), Dovecot, Authelia, OpenARC, ClamAV,
  Nextcloud, Link Guard, the body milter, CipherMail, Unbound, MariaDB, the
  scheduler, the console and Fail2Ban, next to the mail log that was there
  already. Tokens in web addresses (login, reset and share links) are
  stored masked. Requests for images and scripts, Authelia debug lines
  (successful logins are kept) and the Dovecot debug log are left out; the
  log files keep everything. (#432)
- **System Logs search.** A Search field finds text in the log messages,
  such as an address, a queue ID or an IP, across the whole date range on
  the server, not only in the rows shown. When the result reaches the Limit,
  the page says that older matches were not listed. (#184)
- **Remote Syslog (Pro).** System Logs can forward every log line to a SIEM
  or syslog server over UDP, TCP or TLS, in RFC 5424, RFC 3164 or JSON.
  Forwarded lines are masked like the stored ones. With TCP or TLS, lines are
  queued while the server is unreachable. Send test message shows green
  only when Hermes has a working connection to the server; otherwise it
  shows the latest error. With UDP it cannot tell whether the line arrived.
  (#435)

- **Intrusion Prevention jail for Link Guard links (Pro).** An address that
  keeps requesting invalid or expired Link Guard links is banned: 30 rejected
  requests in 10 minutes by default, editable like the other jails. The ban
  blocks the web ports only, so it never affects mail delivery. (#433)

- **Link Guard Activity chart (Pro).** The dashboard has a new card under
  Messages Processed with the same period selector: link clicks over time
  by result (clean, suspicious, malicious, invalid or expired), and how
  many were blocked, warned, and continued after a warning. If Link Guard
  cannot be reached, the card says so. On Community, one line says the
  Link Guard and Intrusion Prevention charts are available in Pro. (#430)

- **Link Guard checks more about a link's destination (Pro).** Better at
  catching phishing links that pass the existing checks. Nothing to
  configure.

- **Link Guard VirusTotal settings (Pro).** Under Link Guard > Settings >
  VirusTotal: **Engines to block** (how many VirusTotal engines must flag a
  link before it is blocked, 1 to 10, default 2) and **Warn on fewer hits**
  (default on: a link flagged by fewer engines than that warns instead of
  passing as clean). Both apply only with a VirusTotal key set.

- **Intrusion Prevention Activity chart (Pro).** A second new dashboard card
  shows bans over time stacked by jail, how many addresses are banned now,
  the top 5 jails, and repeat offenders (addresses banned 3 or more times
  in the period). Hermes now keeps a history of bans, including ended
  ones, for 90 days; before, an unban deleted the record. The history
  starts with this upgrade. (#431)

- **Mailbox delegates from another domain.** A delegate (Full Access, Send
  As) can now be a mailbox on any mailbox domain on this Hermes, not only
  the owner's domain. The Delegates dropdown groups mailboxes by domain,
  with the owner's domain first. (#436)

- **Nextcloud Office (optional).** Users can open and edit documents,
  spreadsheets and presentations in the browser from Nextcloud Files, using
  Collabora Online. Off by default, on Community and Pro; turn it on with
  `sudo ./scripts/office.sh enable`. Hermes uses Collabora's own image, and
  the Collabora licence is yours: the free edition (CODE) is not intended for
  production use. Needs about 1 to 2 GB more memory. See
  [Nextcloud Office](https://github.com/deeztek/Hermes-Secure-Email-Gateway/blob/main/docs/admin/03-email-server/nextcloud-office.md).
  (#423)

- **Processing log for disclaimers, signatures, banners and Link Guard.**
  Every body milter log line now names the message's queue ID and
  Message-ID. In Message History, a message's new **Processing Log** button
  opens System Logs filtered to that message: which disclaimer, signature,
  external banner or Link Guard step applied, was skipped or failed. A new
  **Detailed Message Processing Logging** switch on the System Logs page adds
  why a step did not apply (for example no disclaimer for the sender) and a
  summary per message, for 1, 4 or 24 hours, then turns itself off. Link
  addresses are never logged. (#333)

- **Edit task schedules.** On the Scheduled Tasks page each schedule has an
  edit button: run a task every so many seconds, minutes or hours, daily at a
  time, or hourly at a minute. The change applies straight away. Intervals are
  at least 1 minute (5 minutes for directory sync and Nextcloud background
  jobs) and at most 24 hours. The malware feed refresh is still set on the
  Malware Feeds page. Upgrades keep schedules you changed. See
  [Scheduled Tasks](https://github.com/deeztek/Hermes-Secure-Email-Gateway/blob/main/docs/admin/01-system/scheduled-tasks.md#edit-schedule).
  (#343)

- **Import calendar and contact files.** Mail Import has a new **Import
  Calendar or Contacts** button: import an `.ics` file, a published calendar
  link or a `.vcf` file into a mailbox's Nextcloud calendar or address book,
  the default one or one you name. Importing the same file again creates no
  duplicates. Useful for Google and Microsoft 365, which can export to files
  but cannot be copied with a password. See
  [Mail Import](https://github.com/deeztek/Hermes-Secure-Email-Gateway/blob/main/docs/admin/03-email-server/mail-import.md#import-a-calendar-or-contacts-file).
  (#389)

- **See every redirect and forward.** Mailbox Rules has a new **Redirects
  and Forwards** list: every user's Forwarding, every Redirect in users' Mail
  Filters and in global rules, with the destination, whether a copy is kept,
  and whether it is on. Filter by domain or search; disable or re-enable a
  user's forward or rule from the list (logged in System Logs). See
  [Mailbox Rules](https://github.com/deeztek/Hermes-Secure-Email-Gateway/blob/main/docs/admin/03-email-server/mailbox-rules.md#redirects-and-forwards).
  (#414)

- **Guided Outlook setup (Windows).** Set Up Your Devices supports Outlook
  (classic) only and says so up front, with how to tell it apart from the new
  Outlook (which cannot run the calendar add-in), creates the app password, walks through manual
  IMAP setup with copy buttons, warns prominently against letting Outlook
  sync the account to the Microsoft cloud, and lists the user's calendars, task lists and address books,
  including shared ones, with the Outlook folder for each. A **Download
  profiles file** button creates a CalDAV Synchronizer import file with every
  profile filled in (no password in it: the add-in uses the one Outlook saved
  for the mail account), so the user imports once instead of adding profiles
  one by one. (#417)

- **Guided Outlook setup (Mac).** Outlook for Mac gets the same guided setup
  as Windows: it first suggests the Apple apps or Thunderbird, which handle
  mail, calendars and contacts, and says that Outlook for Mac does not
  support calendars and contacts. It then fills in the computer name, creates
  the app password, and walks through the manual IMAP setup (Choose the
  provider, IMAP, **Sync directly with IMAP**, then the server settings with
  copy buttons), warns against the Microsoft cloud option, and sets up
  calendars and contacts in the macOS Calendar and Contacts apps. (#417)

- **Inbound and outbound on the dashboard.** Messages Processed shows how
  many messages came in from outside and how many your users sent, and a
  **By direction** switch draws the chart as inbound and outbound lines.
  (#437)

- **Top Spam card.** The dashboard lists the 10 senders that sent the most
  spam and the 10 recipients that received the most, for the last hour, 24
  hours, 7 days or 30 days. Spam sent from inside your organization is
  marked, since that usually means a compromised account. (#438)

- **Certificates card.** The dashboard lists every certificate with the days
  left before it expires and what it is used for, yellow under 14 days and
  red under 7. (#439)

- **Nextcloud 35.** Nextcloud moves from 34 to 35.0.4 (PHP 8.5.14). The
  upgrade raises it automatically.

- **Defaults sized for larger installs.** The IMAP process limit is now 4096
  (was 1024), MariaDB allows 500 connections (was 300) and its buffer pool is
  set to about 20% of the host's RAM (was 256 MB), and the Nextcloud PHP
  memory limit is 2 GB. The upgrade applies the MariaDB values without a
  database restart, and only where they are still the old defaults, so values
  you set yourself are kept. New guide: Sizing Large Deployments. The
  upgrade now also keeps hand edits to the Postfix `master.cf` and the
  Amavis `50-user.HERMES` template, so Amavis children tuned per the
  guide survive upgrades. (#445)

## Bug fixes

- **Outlook for Mac setup said the servers are found automatically.** They
  are not; the page now gives the manual steps (see Guided Outlook setup
  (Mac) above).
- **Documentation links opened the old docs.** The Documentation button at
  the top of the Admin Console, the Help button in the User Console, and the
  links on System Settings (telemetry) and Authentication Settings (Storage
  Encryption Key) now open the current Administrator Guide and User Guide.

- **Missing pages showed Lucee's error page** (#317). A missing `.cfm` now
  shows a Hermes "Page not found" page, and a page error outside the Admin
  Console shows a generic error page, instead of Lucee's page with its
  version, file paths and code. The full error is still logged; see System
  Logs, Logs Not Shown Here.
- **Aliases of a deleted domain stayed live** (#320). Postfix's alias
  lookups now answer only for domains that still exist, and the upgrade
  removes aliases left behind by domains deleted before v261012, so a
  re-added domain starts without them.
- **Mail Import: a refused source login finished as ok** (#416). A run whose
  source login fails now fails before copying anything, and Recent Runs shows
  the source server's error (for example `Authentication failed`) instead of
  ok with 0 messages.
- **Add ARC Key, Import ARC Key and Replace ARC Key did nothing.** On
  ARC Settings the buttons now open their dialogs. The same fix applies to
  **Delete Mapping** on a Remote Auth mapping and the Nextcloud Maintenance
  Mode link on Email Server Settings. (#446)
- **Link Guard: Follow redirects hardened.**
- **Remote Syslog ignored DNS Resolver overrides.** `hermes_syslog` now uses
  Unbound, so a SIEM name with a local override resolves to the local
  address. The DNS Resolver buttons are renamed Apply Forwarders & Restart
  Unbound and Apply Overrides & Restart Unbound, so it is clear which one
  writes the overrides.
- **Mail, DMARC or LDAP log lines could stop after a container restart.**
  A restarted container could find its old log process ID in use and not
  start logging at all, until the container was recreated. Logging now
  starts after every restart.
- **System Notifications showed the full Pushover API Token and User Key.**
  Both fields are now empty, show only the last 4 characters of the stored
  value, and keep it when left blank, like the other keys in the console.
- **The Mail Queue Health Check only ran with Pushover set up.** Turning
  Pushover off, or switching the notification off, stopped the check
  itself, so no warning was e-mailed either. Both health checks now always
  run and e-mail the administrator; the System Notifications switches
  control only the Pushover alert.
- **The Mail Queue Health Check counted an empty queue as 1 message.** It
  now counts with postqueue, so an empty queue is 0.

- **The mail archive was never cleaned up.** The cleanup checked how full the
  Docker disk was instead of the archive disk, so the archive kept growing. It
  now checks the right disk, every hour instead of once a day, and deletes only
  as much as needed instead of 30 days at once.

- **Log lines with characters outside Latin-1 were lost.** A check mark, an
  emoji or a non-Western name in a log line made the database refuse it, so
  it never reached System Logs. The table is now `utf8mb4`. (#184)
- **System Logs was slow on upgraded installs**, because the table had no
  indexes there (only fresh installs had them). The upgrade adds them and
  converts the table to InnoDB. The nightly cleanup now deletes old log
  entries in batches, so it no longer holds up logging. (#184)

- **Outbound mail was sent without TLS on installs without a relay host**,
  even with SMTP TLS Mode set to Opportunistic. The page showed the incoming
  setting only; the outbound one was switched off on every install made since
  v260612, and turning a relay host off switched it off too. Servers that
  require TLS deferred such mail with "Connection is not TLS encrypted".
  SMTP TLS Mode now applies to both directions again.
- **Mandatory outbound TLS stopped all mail**, because the hop to
  the internal mail filter was required to use TLS as well. Internal hops are
  now excluded.
- **Turning on mailbox encryption at rest stopped mail delivery to
  mailboxes.** The console wrote the key pair to one folder and Dovecot read
  another, and the private key was in a form Dovecot 2.4 cannot read. The
  keys now have one location, `config/hermes/opt/hermes/keys/` in the install
  folder, which the Hermes system backup already includes. If the keys cannot
  be created, encryption stays off and the page shows why. Restoring a backup
  no longer risks replacing the key of mail that is already encrypted: the
  previous key is kept. (#413)
- **Nextcloud background jobs could run out of memory** with a large mailbox,
  which left its folders empty in webmail. The PHP memory limit is now 2 GB
  (was 512 MB). To use another value, set `NC_PHP_MEMORY_LIMIT` in `.env` and
  run `docker compose up -d`. (#429)
- **System backup and restore failed at once on hosts with BusyBox tools**
  (Alpine Linux), with `mktemp: Invalid argument` and then "Could not read
  build_no from system_settings". The scripts now create their log file in a
  form BusyBox accepts.
- **A fresh install trusted the Docker network's gateway and left out the
  Message Rules** until an admin saved the Postfix settings and applied
  Message Rules. The installer now writes the mail configuration the way every
  upgrade does. Upgraded systems already had both.
- **Security hardening** across the admin console, user portal and Link
  Guard.

## Upgrading

Back up first, then run the standard upgrade:

```bash
sudo ./scripts/system_update_docker.sh v261214
```

What changes after the upgrade:

- **Old archived mail may be deleted within an hour.** If the archive disk
  is at 90% or more, the cleanup permanently deletes the oldest archived mail
  until it is at 85%. Mail newer than 30 days is never deleted, and mailboxes
  are not touched. To keep the older mail, add space to the archive disk or copy
  the archive elsewhere before upgrading. Check with `df -h` on your archive
  path. The levels are under System, System Settings, Mail Archive Cleanup.
- **Outbound TLS is switched on.** On installs without a relay host where it
  was off, the upgrade sets outbound mail to Opportunistic, whatever SMTP TLS
  Mode shows, and applies it to Postfix. Mail is encrypted when the other
  server offers TLS and still delivered when it does not. To use another
  level, choose it under System, SMTP TLS Settings and save; the mode now
  applies to both directions. To require TLS for single domains, keep
  Opportunistic and add them under TLS Policy Domains.
- Installs with a relay host keep their setting. Check that Outbound TLS Mode
  on the Relay Host page is not "Disabled - No TLS".
- **New container `hermes_syslog`** (#432). The upgrade creates it and its
  folder `syslog/state` under the Data path. Lines from before the upgrade
  are not imported; they stay in the log files. More services now write to
  the System Logs database, so it grows faster: check the Log Retention
  period on the System Logs page. `docker logs` keeps working for every
  container.
- **The mail log goes through `hermes_syslog`** (#435). Postfix, the mail
  filter, DMARC and LDAP send their log lines to `hermes_syslog` over TCP
  instead of writing to the database themselves. The upgrade rewrites
  `config/<service>/etc/rsyslog.d/mysql.conf` for the four of them; the new
  files hold no database login. Lines are queued while `hermes_syslog` restarts.
- **Ban history starts now** (#431). A new table, `fail2ban_ban_log`,
  records each ban from the upgrade on. The Intrusion Prevention Activity
  card is empty until the first ban after the upgrade.
- **Leftover aliases are removed** (#320). Aliases whose domain no longer
  exists are deleted, and the three alias lookup files in
  `config/postfix-dkim/etc/postfix/` get the new query (only their `query`
  line changes). To see what will go first, run
  `SELECT alias_address, delivers_to FROM mailbox_aliases a WHERE NOT EXISTS (SELECT 1 FROM domains d WHERE d.domain = SUBSTRING_INDEX(a.alias_address, '@', -1));`
- **New Link Guard jail** (#433). `hermes_fail2ban` now also reads nginx's
  access log; the upgrade recreates the container with that mount and writes
  the new jail into Intrusion Prevention. If Hermes sits behind another
  reverse proxy, add the proxy's address to the Intrusion Prevention IP
  Whitelist, because nginx sees every visitor as coming from the proxy.
- **The System Logs table is converted** (#184). This needs free space on
  the Data disk of at least twice the table size. With less, the upgrade
  skips it, leaves the table as it was and says so; free some space and run
  `sudo bash updates/v261214/scripts/20-syslog-table.sh` from the install
  folder. Logging goes on during the conversion, which takes roughly 15
  seconds per million rows.
- **New index on the message log** (#437). The upgrade adds an index to
  the `msgs` table for the dashboard's inbound and outbound counts. It is
  built while mail keeps flowing; on a large message log it can take a few
  minutes.
- **Nextcloud is upgraded from 34 to 35.0.4**, which adds a few minutes, and
  Nextcloud is unavailable while it runs. If Nextcloud is still on 33, this
  upgrade takes it to 34 only; 35 follows with a later release.
- **Nextcloud Office stays off** (#423). Nothing changes unless you run
  `sudo ./scripts/office.sh enable` afterwards.
- The upgrade shows these notes before it changes anything and again at the end.
- If mailbox encryption was ever enabled, the upgrade moves the key to the new
  location and converts it to the form Dovecot reads. It is the same key, so
  mail that is already encrypted stays readable. The originals are kept.
- The `/opt/hermes` folder on the Docker host is no longer used. The upgrade
  removes it when it holds only empty files and folders. Anything else in it,
  such as a key, is kept and listed in the upgrade output.
