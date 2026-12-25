# Sizing Large Deployments

Hermes SEG ships with defaults sized for small and mid-size installs. This page covers how to size the host for larger installs (roughly 1,000 mailboxes and up) and which limits to raise.

The figures below are planning estimates, not load-test results. Start with them, then adjust from what the host actually uses in the first weeks (see [Check what the host is using](#check-what-the-host-is-using)).

## Host sizing

All containers run on one host. These figures assume the full stack: mail filtering, mailboxes, and Nextcloud (webmail, calendars, contacts, files).

| Mailboxes | vCPU | RAM | Notes |
| --- | --- | --- | --- |
| Up to 250 | 4 | 8 to 16 GB | The minimum in the [README requirements](../../README.md#requirements) |
| 250 to 1,000 | 8 | 16 to 24 GB | |
| 1,000 to 3,000 | 12 | 32 GB | Plan for SSD or NVMe on the Data tier, and preferably on Vmail |

Two things move these numbers more than the mailbox count:

- **Webmail share.** Nextcloud runs every webmail request in PHP and syncs every webmail account in the background. An install where most users are on webmail needs noticeably more CPU and RAM than one where most use a desktop client over IMAP.
- **Mail volume.** Spam and virus scanning scale with messages per day, not with mailboxes.

### Where the memory goes (1,000 to 3,000 mailboxes)

| Component | RAM | vCPU | Why |
| --- | --- | --- | --- |
| Nextcloud | 10 to 12 GB | 4 to 6 | Webmail, CalDAV, CardDAV and background mail sync |
| MariaDB | 6 to 8 GB | 1 to 2 | Nextcloud Mail caches message data for every webmail account, so its tables grow large |
| Mail filter (Amavis, SpamAssassin, ClamAV) | 4 to 5 GB | 2 to 3 | ClamAV alone holds about 1.5 GB of signatures, and briefly about twice that while reloading them |
| Dovecot | 2 to 3 GB | 1 | One process per open IMAP connection |
| Everything else | 4 to 5 GB | 1 to 2 | CipherMail, console, LDAP, Authelia, nginx, Postfix, Link Guard, Redis |

### Storage

The Data tier (databases, logs, mail queue) is the usual bottleneck on large installs, ahead of CPU. Put it on SSD or NVMe. With more than about 1,000 users, put Vmail on SSD as well: IMAP searches and the first webmail sync of each mailbox read a lot of small files. See [Storage topology](storage-topology.md) for the tier layout.

## Limits

Since v261214, Hermes sets most of these for you, on new installs and on every upgrade:

| Setting | Hermes value | How it is set |
| --- | --- | --- |
| Dovecot IMAP `process_limit` | 4096 (Dovecot's own default is 1024) | Dovecot config template |
| MariaDB `max_connections` | 500 | `custom.cnf` on the Data tier |
| MariaDB `innodb_buffer_pool_size` | About 20% of host RAM, in whole GB, 1G to 16G (for example 6G on a 32 GB host). Hosts under about 5 GB of RAM keep the image default of 256M. | `custom.cnf` on the Data tier |
| Nextcloud PHP memory (`NC_PHP_MEMORY_LIMIT`) | 2G per request | Compose default, override in `.env` |
| Login Service Client Limit | 100 on a new install | Console: **Email Server Settings**, **Protocols & Connections**, **Connection Limits**. Raise to 1000 on large installs. |

The connection, process and PHP memory values are upper limits. They cost nothing until they are used. The buffer pool is memory MariaDB keeps, which is why it follows the host's RAM.

The install and the updater change the two MariaDB values only while they are still a default (256M, and 100 or 300). If you set your own value in `custom.cnf`, it is kept. To change the buffer pool by hand:

1. Edit `custom.cnf` in the database folder on the Data tier. `/mnt/data` is the Data mount you chose at install time:

   ```bash
   nano /mnt/data/dbase/custom.cnf
   ```

2. Set the value (the line already exists in the file):

   ```text
   innodb_buffer_pool_size = 8G
   ```

3. Restart the database. Mail delivery and the console pause for a few seconds while it starts, so do this in a quiet period:

   ```bash
   docker restart hermes_db_server
   ```

4. Check it. Enter the MariaDB root password when asked (on hosts where root logs in through the socket, just press Enter):

   ```bash
   docker exec -it hermes_db_server mysql -u root -p -e "SELECT @@innodb_buffer_pool_size/1024/1024/1024 AS pool_gb, @@max_connections;"
   ```

Two settings still need attention on large installs: the Amavis children (below) and, rarely, the Nextcloud Apache workers.

### Amavis children

Amavis scans one message per child process, and runs 2 children by default. Postfix is set to hand Amavis at most 2 messages at a time to match. With heavy mail volume, mail queues up in front of the filter. Raise both to the same number: 4 for 250 to 1,000 mailboxes, 6 to 8 for 1,000 to 3,000, more if the queue still builds up. Each child uses roughly 100 to 150 MB of RAM all the time, which is why Hermes does not raise this on its own.

**Important:** these edits are kept across upgrades. The upgrade carries your changes to `master.cf` and `50-user.HERMES` over to the new release, together with any changes the release makes to other lines. If a release changes the same line, the release version wins and the upgrade log lists the file. In that case, apply the edit again. A console setting for this is planned (#445).

Run these on the Docker host as root, in the folder you installed Hermes in (for example `/opt/Hermes-Secure-Email-Gateway`):

1. In `config/hermes/opt/hermes/conf_files/50-user.HERMES` (the template the console rebuilds the live file from), add this line above the final `1;` line:

   ```text
   $max_servers = 8;
   ```

2. Add the same line to the live file, `config/mail_filter/etc/amavis/conf.d/50-user`.
3. In `config/postfix-dkim/etc/postfix/master.cf`, change the `2` on the `amavis` line to the same number:

   ```text
   amavis unix - - - - 8 smtp
   ```

4. Apply both:

   ```bash
   docker restart hermes_mail_filter
   docker exec hermes_postfix_dkim postfix reload
   ```

**Important:** keep the two numbers equal. If Postfix sends more messages at once than Amavis has children, the extra deliveries wait and time out.

### Nextcloud Apache workers

The Nextcloud image handles up to 150 web requests at once. A concurrent user is not a concurrent request: webmail requests are short, and 150 is normally enough for several hundred users at once. Leave it as is unless the Nextcloud log shows the limit being reached:

```bash
docker logs hermes_nextcloud 2>&1 | grep -i MaxRequestWorkers
```

If that returns lines, the host needs more Nextcloud capacity. Contact support before changing it, because the setting lives inside the Nextcloud image.

## Desktop clients (Outlook)

With classic Outlook and CalDAV Synchronizer (see [Set Up Devices](../users/set-up-your-devices.md)), every calendar, task list and address book is its own sync profile, and each profile polls Nextcloud on its own schedule. A few hundred users with three or four profiles each add up quickly. Keep the sync interval at 15 to 30 minutes, not 1 to 5.

## Check what the host is using

Run these over the first weeks, at busy times:

| What | Command | What to look for |
| --- | --- | --- |
| Memory and CPU per container | `docker stats --no-stream` | Nextcloud, MariaDB and the mail filter are the ones to watch |
| Host memory | `free -h` | Swap in use means the host needs more RAM |
| Disk wait | `iostat -x 5` (package `sysstat`) | High `%util` or `await` on the Data or Vmail disk |
| Open IMAP connections | `docker exec hermes_dovecot doveadm who \| wc -l` | Compare with the IMAP `process_limit` |
| Mail queue | `docker exec hermes_postfix_dkim mailq \| tail -1` | A queue that keeps growing at busy times points at the Amavis children |
