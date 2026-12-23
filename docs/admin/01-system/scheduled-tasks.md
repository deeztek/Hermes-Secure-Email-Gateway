# Scheduled Tasks

Admin path: **System > Scheduled Tasks** (`view_scheduled_tasks.cfm`,
`inc/ofelia_generate_config.cfm`, `inc/run_scheduled_task_action.cfm`,
`inc/toggle_ofelia_job_action.cfm`, `inc/restart_ofelia.cfm`).

This page is the admin surface over **Ofelia**, Hermes's cron runner.
Ofelia (`mcuadros/ofelia:latest`) sits next to the application
containers, mounts the Docker socket, and on a schedule does `docker
exec <container> <command>` for each configured job. The page lists
every job in the `ofelia_jobs` table, displays its humanized schedule
and last manual-run timestamp, and exposes per-row **Enable/Disable**
and **Run Now** controls.

Hermes does not use the host's crond. Every recurring task — certificate
renewal, the daily update check, quarantine notifications,
mail-queue health checks, DMARC report processing, malware-feed refresh,
log rotation — runs through this single Ofelia container and is
manageable from this page.

## Why Ofelia and not host cron

A traditional host crontab does not fit Hermes's deployment model:

| Requirement | Host cron problem | Ofelia behavior |
|---|---|---|
| Run a command inside `hermes_commandbox` or `hermes_dmarc` on a schedule | Host cron has to `docker exec` from outside; failure modes (missing container, wrong user) surface in syslog, not in the admin UI | Ofelia speaks Docker natively; jobs are `job-exec` blocks against a named container |
| Notify the admin when a job fails | Cron emails the local UNIX user; meaningless inside a container deployment | Ofelia has a built-in SMTP notifier that emails `admin_email` via `hermes_postfix_dkim:10026` (the auto-DKIM-signing re-injection port) when `mail-only-on-error = true` |
| Survive a host reboot the same way every other Hermes service does | Cron units have to be packaged separately | `hermes_ofelia` is just another container in [`docker-compose.yml`](../../../docker-compose.yml); `restart: unless-stopped` covers it |
| Be inspectable and runnable on demand from the web UI | Out-of-band; admin would need shell access | This page reads the same table Ofelia reads and can re-fire any job synchronously |

The trade-off is that `config.ini` is regenerated from the database — so
direct hand-edits to `/etc/ofelia/config.ini` are **overwritten on every
save**. The DB is the source of truth.

## How a scheduled job flows through the stack

```
+-----------------------+
| ofelia_jobs (MariaDB) |    <-- canonical source of truth
+-----------+-----------+
            |
            | Save / Toggle / install --apply-schema
            v
+-----------------------------------------------------+
| inc/ofelia_generate_config.cfm                      |
|   1. SELECT * FROM ofelia_jobs WHERE active = '1'   |
|   2. Render /opt/hermes/tmp/<tok>_ofelia_jobs       |
|   3. dos2unix (CRLF safety)                         |
|   4. Read /opt/hermes/conf_files/ofelia_config.ini  |
|        (template with POSTMASTER_EMAIL,             |
|         ADMIN_EMAIL, OFELIA_JOBS_GO_HERE markers)   |
|   5. REReplace each marker with live values         |
|   6. Move final file to /etc/ofelia/config.ini      |
|   7. cfinclude restart_ofelia.cfm                   |
+-----------------------------+-----------------------+
                              |
                              v
+-----------------------------------------------------+
| hermes_ofelia container                             |
|   reads /etc/ofelia/config.ini on start             |
|   fires `docker exec <container> <command>` on      |
|   each job's schedule, capturing stdout/stderr      |
|   on failure: emails admin_email via 10026          |
+-----------------------------------------------------+
```

## Configuration storage

| Table | Role |
|---|---|
| `ofelia_jobs` | One row per scheduled job |
| `scheduled_job_runs` | Append-only history of **manual** Run Now invocations from this page; Ofelia's own scheduled executions are not recorded here |

`ofelia_jobs` schema (relevant columns):

| Column | Type | Notes |
|---|---|---|
| `job_name` | `varchar(255)` | The **full bracketed header** as Ofelia consumes it, e.g. `[job-exec "hermes-quarantine-notify"]`. The display-friendly name shown in the table is the text between the quotes (the page extracts it with a regex). |
| `schedule` | `varchar(255)` | Ofelia format — either 6-field cron (`sec min hr dom mon dow`), 5-field cron, or `@every <duration>` (e.g. `@every 60s`, `@every 10m`, `@every 1h`) |
| `command` | `varchar(255)` | The shell command Ofelia runs inside the container |
| `container` | `varchar(255)` | Target container — `hermes_commandbox` for most jobs, `hermes_dmarc` for DMARC report processing, `hermes_mail_filter` for fangfrisch |
| `active` | `int(11)` | **`1` = enabled, `2` = disabled.** Disabled jobs stay in the DB but are filtered out of the generated `config.ini`. |
| `no_overlap` | `tinyint(3)` | When `1`, Ofelia emits `no-overlap = true` so a still-running invocation prevents the next tick from firing. Used for short-interval jobs (`@every 60s` cert-queue, quarantine-notify). |
| `type` | `varchar(255)` | Category tag for grouping (`certbot`, `hermes`, `dmarc`, `pushover`, `malware_feeds`, `system`) |

## The seeded job set

A fresh install (`hermes_install.sql`) seeds these jobs. All start
enabled.

| Job | Schedule | Container | What it does |
|---|---|---|---|
| `renew-acme-certificate` | Daily 12:05 | `hermes_commandbox` | Runs certbot renew across all ACME-issued certs; reloads dependent services on success |
| `hermes-message-cleanup` | Daily 01:30 | `hermes_commandbox` | Deletes System Logs entries older than the Log Retention setting |
| `hermes-archive-cleanup` | Hourly at :15, `no-overlap` | `hermes_commandbox` | Deletes the oldest archived mail when the archive disk reaches the level set under [System Settings, Mail Archive Cleanup](system-settings.md#mail-archive-cleanup). Added v261214 |
| `hermes-update-check` | Daily 04:30 | `hermes_commandbox` | Polls GitHub Releases; writes the cache file the dashboard reads. See [System Update § Daily update check](system-update.md#daily-update-check). |
| `acme-validate-ip` | Every 30 min | `hermes_commandbox` | Refreshes mailbox-domain SAN cert state when the gateway's public IP changes |
| `hermes-health-check-disk` | Every 15 min, `no-overlap` | `hermes_commandbox` | E-mails the administrator, and sends Pushover when it is set up, when a disk reaches the threshold set under [System Notifications, Disk Space Health Check](system-notifications.md#disk-space-health-check-card). Added v261214 |
| `hermes-health-check-mailqueue` | Every 15 min | `hermes_commandbox` | E-mails the administrator, and sends Pushover when it is set up and switched on under [System Notifications](system-notifications.md), when the mail queue holds more messages than the warning level set there (default 20). Runs whether or not Pushover is used (since v261214) |
| `hermes-dmarc-report` | Daily 02:30 | `hermes_dmarc` | Fetches DMARC RUA reports, parses them into the `opendmarc` DB |
| `hermes-quarantine-notify` | Every 60s, `no-overlap` | `hermes_commandbox` | Issues quarantine-release emails to recipients with pending messages |
| `hermes-process-cert-queue` | Every 60s, `no-overlap` | `hermes_commandbox` | Drains the encryption cert lookup queue for outbound S/MIME / PGP recipients |
| `hermes-fangfrisch-refresh` | Every 10 min | `hermes_mail_filter` | Refreshes third-party ClamAV signature feeds (SecuriteInfo, Sanesecurity, etc.) |
| `hermes-refresh-network-aliases` | Daily 03:30 | `hermes_commandbox` | Re-resolves enabled SPF-backed [network aliases](network-aliases.md), applies the pages that reference any alias whose ranges moved, and emails a record of what changed. Added v260912 |
| `hermes-directory-sync` | Every 15 min, `no-overlap` | `hermes_commandbox` | Enumerates every enabled directory connection and stages what it finds. Connections with auto-apply also get their recipients created here. Added v260918, interval shortened from 6h in v260929 |
| `hermes-service-log-rotate` | Daily 02:00, `no-overlap` | `hermes_commandbox` | Rotates and compresses all eight service log volumes plus `nextcloud.log`, keeping as many days as the Log Retention setting. Added v260929, replacing the separate Authelia and Dovecot tasks |
| `hermes-nextcloud-cron` | Every 5 min, `no-overlap` | `hermes_nextcloud` | Runs Nextcloud's background job queue as `www-data`. Added v260929; before it, Nextcloud ran jobs in AJAX mode and they barely ran |

### Why log rotation is one task and not eight

No Hermes container image runs cron or systemd. The `logrotate` config
files that Ubuntu's own packages install are therefore present in the
images and never executed, so every log file written to disk grows
forever unless a scheduled task bounds it explicitly.

There are eight log volumes, and each is mounted at `/var/log` or
`/logs` inside its own service, so they cannot share a path in one
container. `docker-compose.yml` mounts all eight into
`hermes_commandbox` under `/servicelogs/<name>` instead, which is what
makes a single task enough.

The alternative, one task per container, would mean the same script
placed inside eight images, eight entries to keep in step, and no
database access to read the retention period from. That last point is
not hypothetical: the Dovecot task this replaced had to hardcode 30
days for exactly that reason, so the Log Retention setting did not
apply to it.

Retention now comes from one place, with one deliberate exception:

| Log | Retention |
|---|---|
| Authelia | its own setting, on [Authentication Settings](authentication-settings.md) |
| The other seven | **Log Retention** on [System Logs](system-logs.md) |

Authelia keeps its own because that control already exists in the
console. Folding it into the global value would have left a dropdown
that silently did nothing.

Nextcloud's log is covered too, by explicit path rather than by
scanning its data directory, which would be slow and would rotate any
file a user uploaded with a `.log` extension. Nextcloud's own rotation
is switched off, because it is one of the background jobs that
`hermes-nextcloud-cron` now runs, and keeping two rotators on one file
would split it unpredictably. Containers that log only to their own
output are capped by Docker instead.

### Nextcloud's background jobs

`hermes-nextcloud-cron` is the only task that runs as a user other than
`root`. Ofelia's `job-exec` defaults to root, and Nextcloud's cron run
as root leaves root-owned files in the data directory that the web
server then cannot read, so the job sets `user = www-data`.

Before v260929 nothing ran this at all, and Nextcloud fell back to
**AJAX mode**, where one queued job fires per page load. On a gateway
whose Nextcloud is opened occasionally that means the queue barely
turns over, and on one that nobody opens, never. The queue carries
trash and file version expiry, preview generation, notification
delivery, token cleanup and app repair, so none of those could be
assumed to be running.

New jobs added by later features (signature-map regen for the body
milter, the post-upgrade hook caller, etc.) appear here automatically as
they are seeded into `ofelia_jobs`. The page renders whatever is in the
table — there is no hardcoded job list in the CFML.

> **A seeded job must also be in `config/ofelia/config.ini`.** That file
> is bind-mounted straight onto `/etc/ofelia` and is what the scheduler
> runs until something re-renders it, and what an upgrade restores over
> the live schedule. `scripts/check_ofelia_seed_drift.sh` guards the pair
> and runs from the pre-commit hook when either file is staged.
>
> `hermes-directory-sync` was seeded in v260918 and missing from that
> file, because the check only understood the single-line
> `INSERT IGNORE .. VALUES` form and this job uses
> `INSERT .. SELECT .. WHERE NOT EXISTS`, which is what you use when
> there is no unique key to dedupe on. Both fixed in v260929; the check
> is statement-based now and reads either form.

## The page columns

The DataTable renders one row per `ofelia_jobs` row.

| Column | What it shows |
|---|---|
| **Name** | The display-friendly name (text between the quotes in `job_name`) |
| **Purpose** | `ofelia_jobs.description`, what the job is for, written for someone deciding whether to touch it. An operator-added job with no description reads *No description recorded*. Added v260929 |
| **Type** | The `type` category tag |
| **Schedule** | Humanized form — `@every 60s` becomes "Every 60 seconds", `0 30 04 * * *` becomes "Daily at 04:30", `0 0 02 * * *` becomes "Daily at 02:00", and so on. Hover for the raw cron expression (commit `8e954d1d`). Anything the humanizer can't cleanly parse falls through to the raw string. The edit button next to it changes the schedule (see [Edit schedule](#edit-schedule)) |
| **Container** | Target container (`hermes_commandbox`, `hermes_dmarc`, `hermes_mail_filter`, ...) |
| **Command** | The literal command Ofelia runs |
| **Status** | Bootstrap-switch toggle (Enabled / Disabled), AJAX-driven |
| **Last Run (manual)** | Most recent **Run Now** click from this page; Ofelia's own scheduled fires do not write here |
| **Actions** | The **Run Now** button |

## Enable / Disable toggle

The switch posts to `inc/toggle_ofelia_job_action.cfm` with the
`job_name` and `new_state` (`1` or `2`). The handler:

1. Looks up the row; rejects if not found.
2. `UPDATE ofelia_jobs SET active = ?`.
3. Re-runs `ofelia_generate_config.cfm`, which writes a fresh
   `config.ini` containing only the enabled rows.
4. Restarts `hermes_ofelia` via `restart_ofelia.cfm`.
5. On any failure during step 3 or 4, **rolls the `active` flag back**
   and returns the error in JSON. The UI reverts the switch and
   surfaces the error.

The transactional behavior matters — a half-applied state where the DB
says "disabled" but Ofelia is still running the job is exactly the
confusing situation an admin would not be able to diagnose from this
page.

The JS layer surfaces a confirm prompt before disabling jobs on a
**critical list**: `renew-acme-certificate`, `hermes-update-check`,
`hermes-process-cert-queue`, `hermes-quarantine-notify`,
`hermes-message-cleanup`, `hermes-archive-cleanup`,
`hermes-health-check-disk`, `hermes-health-check-mailqueue` and
`hermes-service-log-rotate`. The two health checks are the only warning
that a disk is filling or that mail has stopped leaving.

Each carries its own reason, so the prompt says what will actually
happen rather than reciting the same four consequences whatever you
clicked. The backend trusts the request. Admins with web access already have the means to
disable everything via direct SQL if they want to. The prompt is a
guard against an accidental click, not an authorization gate.

## Edit schedule

Added v261214 (#343). The button next to a schedule opens a dialog with
three choices, the only shapes Hermes ships:

| Choice | Stored as | Example |
|---|---|---|
| **Every** a number of seconds, minutes or hours | `@every <n><s, m or h>` | `@every 15m` |
| **Daily at** a time (HH:MM, server time) | `0 <MM> <HH> * * *` | `0 30 02 * * *` |
| **Hourly at minute** | `0 <MM> * * * *` | `0 15 * * * *` |

There is no free-text field. The browser sends the choice and the
numbers, and `inc/save_ofelia_schedule_action.cfm` builds the schedule
string itself, so nothing typed in the dialog reaches `config.ini`
except digits it has checked. A save then goes through the same path as
the toggle: it updates `ofelia_jobs.schedule`, re-renders `config.ini`,
restarts `hermes_ofelia` and puts the old schedule back if the render
fails. Saving an unchanged schedule does nothing.

Limits, enforced on the server:

| Limit | Value |
|---|---|
| Shortest interval | 60 seconds; 5 minutes for `hermes-directory-sync` and `hermes-nextcloud-cron` |
| Longest interval | 24 hours (use **Daily at** for once a day) |
| Hour, minute | 0 to 23, 0 to 59 |

Some rows cannot be edited here:

- `hermes-fangfrisch-refresh` shows a link to **Malware Feeds**, which
  owns that schedule (it also stores it in `parameters2.refresh_interval`).
- A schedule in any other form, for example a weekly cron entered in
  the database by hand, shows its raw value and *Set outside the
  console; not editable here*. Change it the way it was set.

Changing the schedule of a job on the critical list (see the toggle
above) asks for confirmation first, with the same reason.

Some seed rows store their cron schedule with a leading space
(`' 0 30 01 * * *'`). A daily or hourly edit keeps it, so the row looks
the same as before apart from the time.

**Upgrades keep your schedule.** A release that changes a shipped
schedule updates a row only while it still holds the shipped value; a
schedule you changed is left alone.

## Apply Schedule

Ofelia reads `/etc/ofelia/config.ini`, which is rendered from
`ofelia_jobs`. **Changing that table does nothing until the render
runs.** Before v260929 the only ways to trigger it from the console were
side effects of unrelated work, toggling a job off and on again, or
saving SPF, DMARC, ACME or malware-feed settings, and outside the
console it meant:

```bash
docker exec hermes_commandbox curl -s http://localhost:8888/schedule/regen_ofelia_config.cfm
```

**Saving Email Server Settings does not do it.** That regenerates
Dovecot's configuration, which is easy to assume and wrong.

The **Apply Schedule** button in the card header posts to
`inc/regen_ofelia_schedule_action.cfm`, which runs the same
`ofelia_generate_config.cfm` the toggle uses, so there is one render path
rather than two. It reports how many jobs are active afterwards.

## Run Now

The button posts to `inc/run_scheduled_task_action.cfm`, which executes
the job's `command` synchronously and returns JSON with status,
duration, exit code, and output (capped at 2048 bytes for the DB
history, full body in the response). The result is displayed in a modal
with a spinner-then-summary view.

Three execution strategies, picked from the command shape:

| Command shape | Strategy |
|---|---|
| `/usr/bin/curl --silent http://localhost:8888/schedule/<name>.cfm` | Routed via `cfhttp` for clean body capture. This is the majority of Hermes jobs — the actual work is implemented as a CFML schedule script and Ofelia is just a trigger. |
| `container != hermes_commandbox` | Proxied via `cfexecute docker exec <container> <command>`. Used for `hermes-dmarc-report` (targets `hermes_dmarc`) and `hermes-fangfrisch-refresh` (targets `hermes_mail_filter`). |
| Anything else inside `hermes_commandbox` | `cfexecute` directly — the page itself runs inside `hermes_commandbox`, so this is equivalent to what Ofelia would do. |

Hard cap on the manual-trigger path is **300 seconds**. Ofelia's own
scheduled runs have no such cap; if a job legitimately needs to run
longer, scheduled execution is fine but Run Now will time out.

Every Run Now invocation appends a row to `scheduled_job_runs` —
including failures, including runs of disabled jobs (the page allows
firing a disabled job on demand without re-enabling it). The Last Run
column reads from this table.

> **By design.** Run Now and the schedule run independently. Firing a
> job manually does **not** reset Ofelia's next-scheduled-fire clock.
> If you Run Now a job that is also scheduled to fire in 30 seconds, it
> will fire again 30 seconds later — for the `no-overlap` jobs, Ofelia
> will skip the scheduled fire if the manual run is still in progress;
> for the others, both runs will happen.

## The config.ini template

`config/hermes/opt/hermes/conf_files/ofelia_config.ini` is a small
placeholder file:

```ini
[global]
smtp-host = hermes_postfix_dkim
smtp-port = 10026
email-to = ADMIN_EMAIL
email-from = POSTMASTER_EMAIL
mail-only-on-error = true

OFELIA_JOBS_GO_HERE
```

`ofelia_generate_config.cfm` does three `REReplace` passes against this
template — `ADMIN_EMAIL` and `POSTMASTER_EMAIL` from `system_settings`,
`OFELIA_JOBS_GO_HERE` from the rendered `[job-exec ...]` blocks — and
writes the result to `/etc/ofelia/config.ini`. The intermediate work
happens under `/opt/hermes/tmp/<customtrans3>_*` with a final atomic
`move` into place, which is also why a partial regen does not leave the
live file half-written.

## When direct edits to config.ini are appropriate

There are exactly two situations where editing `/etc/ofelia/config.ini`
directly makes sense:

1. **Debugging Ofelia itself** — flipping `mail-only-on-error` to
   `false` so every successful run notifies, or adding `verbose = true`
   to the global block to flood `docker logs hermes_ofelia` with detail.
2. **Adding a one-shot job that you don't want in the DB** — e.g., a
   migration script that should run once at the next scheduled time.

In both cases, the change survives until the next save on this page or
the next install-script run. If you need a persistent custom job, add
it to `ofelia_jobs` directly via SQL and the regen will pick it up.

## Failure semantics

| What breaks | What happens |
|---|---|
| `ofelia_jobs` is empty | The page shows a warning callout; Ofelia generates no jobs and idles. Re-run `install_hermes_docker.sh --apply-schema` to re-seed. |
| Toggle handler fails mid-regen | `active` flag rolled back to its previous value; switch reverts in the UI; error surfaced. Live `config.ini` is unchanged. |
| `restart_ofelia.cfm` fails (container missing, Docker socket gone) | Toggle response carries the error message; live `config.ini` is the new one but Ofelia hasn't reread it yet. Manual `docker compose restart hermes_ofelia` recovers. |
| Run Now times out (>300s) | `cfexecute` raises; the JSON response is `success: false` with an exception; `scheduled_job_runs` still gets the failure row. |
| Run Now command exits non-zero | Modal shows the stderr in the output pane; the row still inserts into `scheduled_job_runs` with `exit_code` set to whatever the process returned. |
| Ofelia's own scheduled run fails | Ofelia emails `admin_email` via 10026 (auto-DKIM-signed). **Not** reflected in the Last Run column on this page — that column is manual-only. |
| `dos2unix` not installed inside `hermes_commandbox` | Regen aborts with `error.cfm` traceback. The shipped image has it; only relevant for custom builds. |

## Files and containers touched

| Path | Owner | Role |
|---|---|---|
| `config/hermes/var/www/html/admin/2/view_scheduled_tasks.cfm` | `hermes_commandbox` | The page (renders the table, hosts the toggle + Run Now JS) |
| `config/hermes/var/www/html/admin/2/inc/run_scheduled_task_action.cfm` | `hermes_commandbox` | Run Now AJAX endpoint |
| `config/hermes/var/www/html/admin/2/inc/toggle_ofelia_job_action.cfm` | `hermes_commandbox` | Enable/Disable AJAX endpoint |
| `config/hermes/var/www/html/admin/2/inc/ofelia_generate_config.cfm` | `hermes_commandbox` | Config regenerator — reads `ofelia_jobs`, writes `config.ini` |
| `config/hermes/var/www/html/admin/2/inc/restart_ofelia.cfm` | `hermes_commandbox` | `docker container restart hermes_ofelia` wrapper |
| `config/hermes/opt/hermes/conf_files/ofelia_config.ini` | `hermes_commandbox` | Template with `ADMIN_EMAIL` / `POSTMASTER_EMAIL` / `OFELIA_JOBS_GO_HERE` markers |
| `config/ofelia/config.ini` | `hermes_ofelia` (live) | Regen target |
| `ofelia_jobs` table | `hermes_db_server` (`hermes` DB) | Canonical job list |
| `scheduled_job_runs` table | `hermes_db_server` (`hermes` DB) | Manual-run history |
| `/var/run/docker.sock` (host mount → `hermes_ofelia`) | host filesystem | How Ofelia issues `docker exec` against other containers |

## Future work

- **Command editing and new jobs**: schedules are editable here since
  v261214; commands and adding a job are not.
- **External job triggers via API** — issues #222 (Hermes Internal API)
  and #223 (API tokens) will eventually let external systems POST to
  `/api/scheduled-tasks/<name>/run` with a token, replacing the
  web-UI-only Run Now flow. Not yet built.
- **Surface Ofelia's scheduled-run history** — `scheduled_job_runs`
  records manual runs only because that is what the page writes.
  Ofelia's own per-run history sits in `docker logs hermes_ofelia` and
  is not currently tabled. A future enhancement could parse Ofelia's
  stdout into a similar history table.

## Related

- [System Update](system-update.md) — the `hermes-update-check` job is the daily GitHub Releases poll that drives the dashboard's update-available cell
- [DNS Resolver](dns-resolver.md) — most scheduled jobs depend on outbound DNS resolution flowing through `hermes_unbound`
- [System Certificates](system-certificates.md) — the `renew-acme-certificate` job is what actually keeps Let's Encrypt certs current; the page only registers and binds them
- [System Settings](system-settings.md) — `admin_email` (Ofelia failure notification target) and `postmaster` (sender) are both read from here at config regen
- [System Status](system-status.md) — dashboard cells reflect outputs that several of these jobs produce (mail queue, update status)
- [Storage Topology](../../install/storage-topology.md) — `hermes_ofelia` is stateless; its config lives in the Config tier (`config/ofelia/`)

