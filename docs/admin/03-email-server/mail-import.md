# Mail Import

Admin path: **Email Server > Mail Import**
(`view_mail_import.cfm`, `inc/mail_import_actions.cfm`,
`inc/mail_import_validate.cfm`, `inc/mail_import_test.cfm`,
`inc/calendar_contacts_import.cfm`,
`schedule/mail_import.cfm`, `scripts/mail_import_run.sh` in `hermes_dovecot`,
`/opt/hermes/scripts/dav_import_run.sh` and `dav_import.php` in
`hermes_nextcloud`).

This page copies mail from another IMAP server into a Hermes mailbox, including
folders and subscriptions. Use it when you move a mailbox to Hermes.

- The source server is only read. Nothing on it changes.
- Mail already in the Hermes mailbox is kept.
- Running an import again copies only what is new.
- Each import fills one mailbox. To move several, add one import for each.

Calendars and contacts can be copied too, from the source's CalDAV and
CardDAV server into the mailbox's Nextcloud account. See
[Import calendars and contacts](#import-calendars-and-contacts). Calendar and
contact files, and published calendar links, are imported separately; see
[Import a calendar or contacts file](#import-a-calendar-or-contacts-file).
Sieve rules are not imported.

## Before you start

1. Create the mailbox under **Email Server > Mailboxes**.
2. Check that its quota can hold the source account. An import that would not
   fit stops before copying anything.
3. Get the source server's IMAP host, port and encryption, plus the username and
   password. Gmail and similar providers need an app password.
4. To copy calendars and contacts too, turn on Nextcloud for the mailbox under
   **Email Server > Mailboxes**, and get the source's CalDAV / CardDAV address.

**Important:** Microsoft 365 no longer accepts passwords over IMAP, so it cannot
be imported from this page.

## Add an import

1. Go to **Email Server > Mail Import**.
2. Click **Add Import**.
3. In **Hermes Mailbox**, select the mailbox to fill.
4. Enter the **Source Host**.
5. Select the **Encryption**, then check the **Port**. The usual pairs are
   **SSL/TLS** on 993 and **STARTTLS** on 143.
6. Leave **Verify the server certificate** on unless the source server uses a
   self-signed certificate.
7. Enter the **Source Username** and **Source Password**.
8. In **Mode**, select one of these:
   - **Once** copies the mail one time, then deletes the source password.
   - **Keep syncing until stopped** repeats at the **Sync Interval**, so mail
     that arrives before your cutover is copied too.
9. Check **Exclude Folders**, with one folder per line. The Gmail folders listed
   by default hold copies of mail in other folders. The list can be up to 4000
   characters, with no tabs or other control characters.
10. To copy calendars and contacts as well, tick **Also import calendars &
    contacts** and fill in the fields below it. See
    [Import calendars and contacts](#import-calendars-and-contacts).
11. Click **Test Connection**. See [Test the connection](#test-the-connection).
12. Click **Add Import**.

The import starts within a minute. Progress and results are under **Recent
Runs**. If an import fails, the administrator receives an e-mail.

**Important:** with **Encryption** set to **None**, the password and all mail
cross the network in clear text.

## Test the connection

**Test Connection** in the **Add Import** and **Edit Import** windows logs in
to the source with what is in the form and copies nothing. It takes up to 45
seconds. On an edit, blank password fields use the stored passwords.

| Result | Meaning |
|---|---|
| **Mail: Logged in. N folders, M messages.** | The login works and every folder answered |
| **Mail** in yellow, naming folders | The login works, but the source server did not report on those folders within 30 seconds. The import waits longer (the **Timeout** option), so it may still copy them. If the import then fails on them, add them to **Exclude Folders** |
| **Mail** in red, login refused | Check the **Source Username** and **Source Password** |
| **Mail** in red, any other error | Check the host, port and encryption, and that Hermes can reach the source (see Troubleshooting below) |
| **Calendars and contacts: Logged in. Found ...** | Followed by the list of calendars and address books. Tick the ones to import |
| **Calendars and contacts** in red | The reason is shown: a refused login, nothing found at the **DAV Server URL**, no Nextcloud account for the mailbox, or one of the refusals in [Which servers the import connects to](#which-servers-the-import-connects-to) |

Changing a field clears the result. Ticking a calendar or address book does
not.

## Import calendars and contacts

Calendars and contacts are copied into the mailbox's Nextcloud account after
the mail, in the same run. They use the source username and password unless a
**DAV Username** is set.

1. Make sure the Hermes mailbox has Nextcloud enabled. The option is greyed out
   otherwise.
2. Enter the **DAV Server URL** of the source server. The server's address
   alone, for example `https://mail.domain.tld`, is usually enough: Hermes finds
   the calendars and address books on its own. If not, use the full DAV path,
   for example `https://mail.domain.tld/SOGo/dav/` for mailcow and SOGo or
   `https://cloud.domain.tld/remote.php/dav/` for Nextcloud.
3. Enter **Contacts URL (if different)** only if the provider serves contacts
   from another address. Leave it blank otherwise.
4. Leave **DAV Username** and **DAV Password** blank to use the source username
   and password. Fill them in if the provider needs a different login for
   calendars and contacts, for example an app password limited to them.

What is copied:

- The calendars and address books ticked in the list that **Test Connection**
  shows. By default everything is ticked except calendars the account can
  only read (shared by someone else) and directory address books such as
  SOGo's "GAL" (the organisation's address list, which would go stale as a
  copy). Untick or tick any of them before you save. Without a test, the
  defaults apply, and on **Keep syncing until stopped** a calendar added on
  the source later is imported by default.
- Collections the source server generates for itself, such as Nextcloud's
  birthday calendar, are never listed or imported.
- A source calendar or address book with the default name goes into the
  user's default one in Nextcloud. Others are created with the same name.
- An event or contact already in Nextcloud is not copied again, so repeated
  runs only add what is new.

## Import a calendar or contacts file

Added v261214 (#389). Use it when the old provider can export calendars and
contacts to files but has no CalDAV / CardDAV access with a password, for
example Google or Microsoft 365, or when a calendar is published as a link.
It imports straight away; it is not an import job.

1. Make sure the Hermes mailbox has Nextcloud on (**Email Server >
   Mailboxes**). Only those mailboxes are listed.
2. Click **Import Calendar or Contacts**.
3. Choose the **Mailbox**.
4. Under **Import**, choose one of:
   - **Calendar file (.ics)**: an iCalendar export, up to 20 MB.
   - **Calendar link**: a published calendar address (`https://`, `http://`
     or `webcal://`). It is read once; later changes on the source are not
     followed unless you import again.
   - **Contacts file (.vcf)**: a vCard export, up to 20 MB. One file can hold
     many contacts.
5. Under **Into**, choose the default calendar or address book, or enter a
   name. A calendar or address book with that name is created if the user does
   not have one yet.
6. Click **Import** and keep the window open. The result shows how many items
   were imported, how many were skipped because they are already there, and
   how many could not be read.

Importing the same file or link again does not create duplicates: an event or
contact whose UID is already in that calendar or address book is skipped.
Items without a UID get one made from their content, so they are recognised
too. Deleting something on the source does not delete it in Nextcloud.
Each contact in a `.vcf` file is read on its own, so one contact that cannot be
read is counted as failed and the rest are still imported. A value that runs
over two lines in the export (Google writes some names this way) is joined back
into one line.

### Google Calendar links

A link copied from the Google Calendar page, or a sharing link
(`https://calendar.google.com/calendar/u/0?cid=...`), opens a web page, not
the calendar, and the import says so. Use the calendar's iCal address:

1. In Google Calendar on the web, open **Settings** (gear icon) > **Settings
   for my calendars** and choose the calendar.
2. Under **Integrate calendar**, copy **Secret address in iCal format**. It
   works for a private calendar and always includes the event details.
   **Public address in iCal format** works only for a public calendar.
3. Paste it into **Calendar link**.

**Important:** Anyone with the secret address can read the calendar. Treat it
like a password, and reset it in the same place after the import if it was
shared to do the import.

- **Events come in as "Busy".** The calendar is public with **See only
  free/busy (hide details)**, so Google's public address hides every title.
  Choose **See all event details** next to **Make available to public**, or use
  the secret address. Delete the "Busy" events in Nextcloud before importing
  again: an event that is already there is skipped, not updated.
- **A calendar someone else shared with you** has no secret address for you.
  Ask the owner for it, or for an export (the calendar's settings >
  **Export calendar**), and import the `.ics` file.

A link is fetched by `hermes_nextcloud` without a login. It may redirect to
another server, but no hop may go to this server's own containers, loopback or
link-local addresses (such as cloud metadata). Addresses on your own LAN are
allowed, for on-premises servers. The uploaded file is deleted as soon as the
import ends.

**Important:** Users can also import `.ics` and `.vcf` files themselves in the
Nextcloud Calendar and Contacts apps. This dialog is for importing on their
behalf, for example during a migration.

### Which servers the import connects to

The import only connects to the server in **DAV Server URL** and, if set,
**Contacts URL (if different)**. The login is sent only there.

- A `/.well-known/caldav` or `/.well-known/carddav` address may send the
  import on to another server, as the standard allows. That server is then
  used too.
- Any other redirect, or a link in the source server's answers, that points
  at a different server stops the import with **The DAV server sent the
  import to another server**. Enter the address of the server that actually
  holds the calendars, for example the full DAV path.
- Addresses on the Hermes server itself (its containers and loopback) and
  link-local addresses are refused with **... an address the import does
  not connect to**. Servers on your own network (private addresses) are
  fine.
- A single answer from the source larger than 64 MB is refused. When that
  answer holds a whole calendar or address book at once, the import falls
  back to fetching its entries one by one.

The **Calendars & Contacts** column under **Recent Runs** shows how many
events and contacts were added, were already there or failed. If the mail was
copied but the calendars or contacts were not, the run fails with the reason
and the copied mail is kept.

**Important:** Google and Microsoft 365 do not accept passwords for calendars
and contacts, so they cannot be imported from this page. Export them from the
source as `.ics` and `.vcf` files and import those in Nextcloud instead.

## Advanced Options

| Option | Use |
|---|---|
| **Skip Mail Older Than (days)** | Copy only recent mail. 0 copies everything |
| **Skip Mail Larger Than (MB)** | Leave out very large messages. 0 copies everything |
| **Timeout (seconds)** | How long to wait for a stalled server |
| **Folder Prefix** | Use if the source keeps all folders under a prefix such as `INBOX.` |
| **Compatibility Switches** | Leave off unless an import fails against a specific server |

## Finish a cutover

1. Point your MX records at Hermes.
2. Wait until mail stops arriving at the old server.
3. On the import, click **Actions > Run Now** for a final sync.
4. When the run ends, click **Actions > Stop**. This deletes the source password.

## Follow a running import

While an import runs, **Status** shows how many messages have been copied and
about how many the source account holds. The status updates by itself every
30 seconds and the counts change once a minute. Mail already in the Hermes mailbox
is not copied again, so the two numbers do not have to meet.

With calendars and contacts turned on, **Status** shows **Mail done.
Importing calendars and contacts.** once the mail part has finished.

## Actions

| Action | Result |
|---|---|
| **Edit** | Changes the import and runs it within a minute. Leave the password (and **DAV Password**) blank to keep the stored one. A finished or stopped import no longer has one, so enter it again. **Test Connection** works here too. Not available while the import is running |
| **Run Now** | Runs a queued or failed import within a minute |
| **Stop** | Ends the import and deletes the source password. Copied mail is kept |
| **Delete** | Removes the import and its history. Copied mail is kept |

Two imports run at a time. Others wait their turn. A failed import keeps its
source password so that **Run Now** can retry it, until you stop or delete it.

If the source server refuses the login during a run, for example because the
source password was changed, the run fails before anything is copied and
**Recent Runs** shows the server's error, such as `Authentication failed`.
Enter the new password with **Edit** and the import runs again.

## See imported folders in Nextcloud Mail

Nextcloud Mail picks up new folders on its own, usually within 15 minutes for
someone who has used it in the last day, and within a few hours otherwise.

To do it now, go to **Email Server > Mailboxes** and click **Actions > Sync
Nextcloud Mail** on the mailbox. It runs in the background, so reload Nextcloud
Mail after a few minutes.

## How the source password is handled

The password, and the DAV Password if one is set, is stored encrypted and
deleted when an import finishes or is stopped. It is passed to Dovecot, and to
Nextcloud for calendars and contacts, over standard input and a temporary file
that only root can read, never on a command line. That file is deleted when the
run or the connection test ends.

## Troubleshooting

Expand **Troubleshooting Commands** on the Mail Import page for the full list.
The most useful:

| Command | Shows |
|---|---|
| `docker exec hermes_dovecot sh -c 'tail -n 50 /logs/mail_import/*.log'` | doveadm output of a running mail import |
| `docker exec hermes_nextcloud sh -c 'tail -n 50 /opt/hermes/tmp/dav_import/*.log'` | Output of a running calendar and contact import |
| `docker exec -u www-data hermes_nextcloud php occ dav:list-calendars user@domain.tld` | The user's calendars, to check where a file import went |
| `docker exec -u www-data hermes_nextcloud php /opt/hermes/scripts/dav_import.php selftest user@domain.tld` | Whether calendar and contact import works for that mailbox's Nextcloud account. It imports one event and one contact into a temporary calendar and address book, then deletes them. Prints `SELFTEST_OK` on success |

In the selftest command, replace `user@domain.tld` with the Hermes mailbox
address.
