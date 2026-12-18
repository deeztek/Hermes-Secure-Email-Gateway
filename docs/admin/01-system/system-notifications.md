# System Notifications

Admin path: **System > System Notifications** (`view_system_notifications.cfm`,
`schedule/health_check_mailqueue.cfm`, `schedule/health_check_disk.cfm`).

This page configures **how the gateway tells the operator that
something needs attention** when no admin is at the console. There are
two delivery channels (Pushover and e-mail) and a per-event toggle
list that decides which scheduled checks fire alerts on which channel.

Both health checks (mail queue and disk space) always run and always
e-mail the **Admin E-mail Address**. This page sets up Pushover, switches
the Pushover copy of each check on or off, and sets the disk space
threshold. Nothing on this page turns a check itself off; that is done
under [Scheduled Tasks](scheduled-tasks.md), which asks for confirmation
first. Up to v261130 the Pushover settings turned the mail queue check on
and off, so installs without Pushover got no mail queue warning at all.

## What this page is — and isn't

| Is | Isn't |
|---|---|
| The configuration page for **outbound** operator alerts: Pushover push notifications + e-mail to `admin_email` | The **on-screen** dashboard alerts under the navbar (those come from `inc/system_alerts.cfm` and render at every page load — they are not configurable here) |
| A toggle list of which health checks also send a Pushover alert | A free-form "send me this event" rule builder. The set of supported events is fixed and lives in the `pushover_notifications` table. |
| The owner of the Pushover API token + user/group key for the whole install | A per-user setting. There is one Pushover endpoint per gateway; use a **Pushover Group Key** if you need to fan out to multiple admins. |

> **Dashboard alerts vs. notifications.** The yellow / red callout
> banners that appear under the top navbar (license expiring, mail
> queue backed up, certificate near expiry, etc.) are rendered by
> `inc/system_alerts.cfm` and are not configurable. They fire whenever
> their underlying condition is true, every page load, no matter
> who is logged in. This page is for **emailed / pushed** alerts when
> nobody is looking at the console. Both systems can fire on the same
> underlying event (a mail queue spike will show as a callout AND
> trigger a Pushover push) but they are independent code paths.

## Where the values live

| Setting | Table.column | Default |
|---|---|---|
| Pushover master toggle | `system_settings.pushover_enabled` | `0` |
| Pushover API token (Application Token) | `system_settings.pushover_api_token` | empty |
| Pushover user / group key | `system_settings.pushover_user_key` | empty |
| Pushover copy of each check | `pushover_notifications.enabled` | `1` (on); `2` = off |
| Mail queue warning level | `system_settings.mailqueue_alert_threshold` | `20` |
| Disk warning level | `system_settings.disk_alert_threshold` | `85` |
| Admin destination address | `system_settings.admin_email` | `someone@otherdomain.tld` |
| Notification `From:` envelope | `system_settings.postmaster` | `postmaster@domain.tld` |

The last two rows live on the [System Settings](system-settings.md)
page, not here. This page **reads** them but does not write them — set
those first, then come back here.

`pushover_notifications` lists the checks that can send Pushover alerts,
one row per check. Each row is only the Pushover switch for its check. The current seed has two
rows:

| `name` | `display_name` | `category` |
|---|---|---|
| `mailqueue_check` | Mail Queue Health Check | `health` |
| `disk_space_check` | Disk Space Health Check | `health` |

`ofelia_job_name` is an empty string on both and is no longer used.

## Layout

The page has two cards: **Pushover** first (how warnings can be delivered besides e-mail), then **Health Checks**.

## Health Checks card

A box at the top says how warnings are sent:

- Both checks run every 15 minutes and **always e-mail** the Admin E-mail
  Address (shown in the box; set under [System Settings](system-settings.md)),
  whether or not Pushover is used.
- When Pushover is set up, a check whose Pushover switch is on also sends a
  push alert.
- The switches on this page never stop a check. To turn a check off
  completely, disable it under [Scheduled Tasks](scheduled-tasks.md).

Below it, one row per check:

| Column | Shows |
|---|---|
| **Check** | Mail Queue or Disk Space, and how often it repeats |
| **Warn when** | The warning level (editable) |
| **Now** | Messages queued now (red above the level); for disks, see the table below |
| **Scheduled Task** | **Enabled**, or a red **Disabled: no warnings** badge linking to Scheduled Tasks |
| **Pushover** | The check's Pushover switch. Greyed out with "Set up Pushover above" until Pushover is enabled with a token and key |

| Field | Default | Allowed | Setting |
|---|---|---|---|
| Mail Queue: **more than N messages** | 20 | 1 to 100000 | `system_settings.mailqueue_alert_threshold` |
| Disk Space: **a disk is N% full** | 85 | 50 to 98 | `system_settings.disk_alert_threshold` |

**Save Limits** saves both. A value outside the range is refused and
nothing is saved.

### Mail queue

The queue is counted with `postqueue -j` in `hermes_postfix_dkim`. Up to
v261130 the count took every `mailq` line starting with a letter or
digit, so an empty queue counted as 1. If the queue cannot be read, a
"Mailqueue Check Error" mail is sent. While the queue is above the level,
the warning repeats every 15 minutes.

### Disks

The **Disks** table lists each disk with the storage areas on it (system
disk, Data, Archive, Vmail, Nextcloud), how full it is, the free space
and the level it warns at. Areas that share a disk are shown and
reported once. Storage areas that are not installed (for example
Nextcloud when it is turned off) are left out.

How often a full disk is reported again:

| Disk usage | Repeats |
|---|---|
| Warning level to 94% | Once a day, sooner if it has grown 5 points since the last warning |
| 95% and above | Every 15 minutes, like the mail queue check: mail is about to be deferred |

If the warning level is 95 or higher, the every-15-minutes level is the
warning level itself. Once a disk is back under it, the next crossing is
reported straight away. If the disks cannot be measured, a "Disk Space
Check Failed" warning is sent, at most once a day.

The disk holding the mail archive is kept below the **Start at** level of
[Mail Archive Cleanup](system-settings.md#mail-archive-cleanup), which
warns on its own when it cannot keep up. For that disk this check warns
only from 2 points above Start at (92% with the defaults), so the normal
climb to Start at between two hourly cleanups does not raise an alarm.
A higher warning level applies if set. Such a disk is marked `*`.

## Pushover card

Sets the per-install Pushover endpoint. Three fields:

| Field | Validation in `save_pushover` |
|---|---|
| Pushover Notifications (Enabled / Disabled) | Must be `0` or `1` |
| API Token (Application Token) | Required when enabled (typed now or stored before); a typed value must match `^[a-zA-Z0-9]{30}$` |
| User / Group Key | Same as the API Token |

The stored token and key are never put into the page. Both fields are
empty password fields; under each, **Current** shows asterisks and the
last 4 characters. Leave a field blank to keep the stored value, or type
a new one to replace it.

Get the values from [pushover.net](https://pushover.net): create an
**Application** to mint the API Token, and either use your own User
Key or create a **Group** to fan out to multiple admins.

After a successful save the form re-displays with a **Send Test
Notification** button that POSTs `action = test_pushover`. The test
sends a real Pushover message at priority `0` (default sound `pushover`)
and surfaces the HTTP status — anything non-200 reports the
`fileContent` as the error detail. Use this to confirm the token + key
pair is good before relying on the channel for real alerts.

## Save flow

`action = save_pushover` validates the fields above, writes the three
`pushover_*` rows in `system_settings` and redirects back with
`session.m = 1`. It does not touch any scheduled task.

## Pushover switches

Clicking a check's switch in the Pushover column POSTs
`form_action = toggle_notification` with its `pushover_notifications`
row ID. The handler flips `enabled` between `1` and `2` and redirects
back with `session.m = 9`. The check keeps running and e-mailing either
way.

## How each check sends

Both checks are Ofelia jobs in `hermes_commandbox` (`type = 'hermes'`),
every 15 minutes, listed under [Scheduled Tasks](scheduled-tasks.md):

| Job | Worker | Warns when |
|---|---|---|
| `hermes-health-check-mailqueue` | `schedule/health_check_mailqueue.cfm` | More messages in the Postfix queue than the warning level (default 20); repeats every run while it lasts |
| `hermes-health-check-disk` | `schedule/health_check_disk.cfm` | A disk reaches the threshold; once a day, every run from 95% |

Each worker e-mails `admin_email` and, when Pushover is set up and the
check's switch is on, also sends a Pushover alert. The Pushover call is
wrapped in `<cftry>`, so a Pushover outage does not stop the e-mail.

## E-mail delivery path

Notification e-mails are sent via `<cfmail server="hermes_postfix_dkim"
port="10026">`. Port `10026` is Postfix's **post-Amavis re-injection**
listener, which means:

| Property | Behaviour |
|---|---|
| `From:` | `system_settings.postmaster` |
| `To:` | `system_settings.admin_email` |
| Content filtering | **Skipped.** 10026 is post-Amavis — these messages never go through SpamAssassin or ClamAV. |
| DKIM signing | Applied normally (OpenDKIM milter on the post-Amavis path) |
| Transport | Normal SMTP from `hermes_postfix_dkim` to the destination MX |

Skipping content filtering is by design — if Amavis itself is the
thing that's broken, the notification still has to reach the admin.
The trade-off is that a hostile actor with write access to the
gateway could in principle use this same path to inject mail; the
mitigation is that only the gateway's own CFML scheduled jobs target
this port (it is not exposed to the world).

## Adding a new notification type

1. Add the worker CFM under `config/hermes/var/www/html/schedule/`. It
   always e-mails, and sends Pushover only when Pushover is set up and its
   `pushover_notifications` row has `enabled = 1`.
2. Add its job to `ofelia_jobs` (`type = 'hermes'`) in both
   `hermes_install.sql` and the release's `schema_updates.sql`, and to
   `config/ofelia/config.ini`.
3. Add a `pushover_notifications` row (`ofelia_job_name = ''`) so it gets
   a Pushover switch on this page.

## Pro-vs-Community

System Notifications is a **Community-tier** page. The Pushover
integration, e-mail alerts, and toggle list all work on Community
installs. The Pro license check on the page header (the small comment
block in the include's CFML preamble) is part of the file-fingerprint
manifest — it doesn't gate functionality, only proves the file is
unmodified.

## Failure semantics

| What breaks | What happens |
|---|---|
| Pushover credentials wrong | Save succeeds (no live validation), but Test Notification returns non-200; `session.m = 8` surfaces the API response in the error banner |
| API Token / User Key format wrong (not 30 alphanumeric chars) | Save rejected (`session.m = 4` / `5`); no DB write |
| Master Pushover toggle off | No Pushover alerts; both checks keep running and e-mailing |
| `admin_email` empty | `cfmail` will accept an empty `to=` and produce an undeliverable message in the queue; set `admin_email` on [System Settings](system-settings.md) first |
| `pushover.net` unreachable | `health_check_mailqueue.cfm` falls through to e-mail; admin still gets the alert |
| `hermes_postfix_dkim:10026` listener down | E-mail path fails too. The on-screen dashboard alerts (from `inc/system_alerts.cfm`) are the last line of defence — they need no transport. |

## Files and tables touched

| Path / table | Role |
|---|---|
| `system_settings` (rows `pushover_enabled`, `pushover_api_token`, `pushover_user_key`, `admin_email`, `postmaster`) | Channel config + addresses |
| `pushover_notifications` | The Pushover switch of each check |
| `config/hermes/var/www/html/admin/2/view_system_notifications.cfm` | Page |
| `config/hermes/var/www/html/schedule/health_check_mailqueue.cfm` | The mail queue worker; reads Pushover creds, sends push + e-mail |
| `config/hermes/var/www/html/schedule/health_check_disk.cfm` | The disk space worker; measuring in `config/hermes/opt/hermes/scripts/disk_space_check.sh` |
| `system_settings.disk_alert_threshold`, `mailqueue_alert_threshold` | The two warning levels |
| `config/hermes/var/www/html/admin/2/inc/get_health_check_settings.cfm` | Reads both levels, with defaults, for the page and the checks |
| `config/hermes/opt/hermes/schedule/health_check_mailqueue.sh` | Counts the queue (`postqueue -j`) |
| `disk_space_alerts` | One row per disk currently reported as full, so a warning is not repeated every 15 minutes |
| `https://api.pushover.net/1/messages.json` | Outbound HTTPS endpoint for every Pushover send (Test + live alerts) |

## Related

- [System Settings](system-settings.md) — sets `admin_email` and `postmaster` (the addresses this page delivers to / from)
- [System Status](system-status.md) — the dashboard-callout side of the alert system (`inc/system_alerts.cfm`)
- [Scheduled Tasks](scheduled-tasks.md): where the checks themselves can be turned off
- [Mail Queue](mail-queue.md) — the page the mail queue alert is asking you to look at when it fires
