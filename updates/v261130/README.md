# Hermes SEG v261130

## Synopsis

Administrators can give one mailbox full access to another and let it send
as that mailbox, and Mail Import can now bring calendars and contacts along
with the mail. Link Guard now decides whether to restore original links by
recipient rather than by sender, the built-in mailbox rule that moves spam to
the Spam folder works, and a new user's first webmail sign-in no longer times
out. It also includes security hardening found in the release review.

## Security fixes

Found in the review of this release. None is known to have been exploited.

- **Medium and lower:** hardening of the mail relay trust settings, the user
  console, the admin console and the data Hermes keeps on disk. Form fields
  across the admin console and the user console now check what is entered
  before it is saved; a value with characters the field cannot use is refused
  with a message saying what is allowed.

Upgrading is recommended.

## New features

- **Link Guard restores links by recipient.** Outside recipients of mail sent
  through Hermes always get the original links; local recipients keep the
  protected ones. A message addressed to both is split so each group gets the
  right copy. (#421)
- **Link Guard links stay valid for 90 days by default** (was 14), so links in
  older mail still open. Every click is still checked when it happens. This
  default applies to new installs; existing installs keep their setting and
  can raise **Token TTL (days)** in Admin, Link Guard (up to 180).
- **Funding and investment spam rules.** Fifteen new Message Rules
  (`HSEG_FIN_*`) score the typical wording of unsolicited business-loan,
  cash-advance and investment pitches. Each adds 1 to 3 points, so a single
  phrase does not make a message spam. They appear in Admin, Message Rules,
  where any of them can be rescored or removed. An install that already has
  rules with these names keeps its own.
- **Upgrades now put changed spam rules in force.** When an upgrade changes
  the SpamAssassin configuration, the mail filter is restarted so the change
  applies immediately instead of at the next restart.

- **Mailbox delegates.** An administrator can let one mailbox work in
  another under Admin, Email Server, Mailboxes, Actions, **Delegates**. **Full
  Access** shows the whole mailbox, every folder, under `Shared/` in the
  delegate's mail app. **Send As** lets the delegate send from the owner's
  address. Users see their delegations, read-only, on the user console's
  Shared Folders page. Full Access needs Mailbox Sharing turned on. (#427)
- **Mailboxes list is easier to read.** It shows the main columns only
  (Email, Display Name, Domain, Mail Delivery, Quota, Auth, Status). The
  rest, including Send As and the new Delegates column, open in a details
  panel from the arrow next to **Actions**. The filters work as before.
- **Mail Import copies calendars and contacts.** Tick **Also import
  calendars & contacts** on an import to copy them from the source's CalDAV
  and CardDAV server into the mailbox's Nextcloud account, after the mail and
  with the same login. Works with standard DAV servers such as mailcow, SOGo,
  Nextcloud and Fastmail; Google and Microsoft 365 are not supported. Events
  and contacts already there are not copied again. A separate **DAV
  Username** and **DAV Password** can be set where the provider needs a
  different login. Needs Nextcloud on the mailbox. (#418)
- **Test Connection on Mail Import.** The Add and Edit Import form can now
  log in to the source before saving and show how many folders and messages
  it holds, and lists the calendars and address books it found, each with a
  checkbox, so unwanted ones (a shared directory such as SOGo's GAL is
  unticked by default) are left out. Nothing is copied.

- **Clearer welcome email for new mailboxes.** The "Welcome - Mailbox
  Created" email now opens with a red warning that the password will not work
  in email apps such as Outlook, Apple Mail or phone mail apps, and that each
  app needs an app password, with a button to create one in the user portal.
  (#428)
- **App password reminders where users look first.** After **Add Mailbox**,
  the Mailboxes page shows a short note to copy and send to the user with
  their password, saying the password will not work in email apps and how to
  create an app password. The user portal Dashboard also shows a red reminder
  until the user has created an app password.

## Bug fixes

- **Shared folders and shared mailboxes could be missing from Nextcloud
  Mail.** Mail apps that list subscribed folders showed them, but Nextcloud
  Mail, which asks for the full folder list, could show only the top level or
  nothing. Dovecot keeps an index of which folders are shared and Hermes did
  not refresh it after changing access. Hermes now refreshes it on every
  change, and the upgrade refreshes it for every existing mailbox. A new
  mailbox shared or delegated before anyone opened it also gave access to
  its Inbox only; its standard folders are now created first so they are
  included. If a shared mailbox or delegation still lacks some folders after
  the upgrade, run **Rebuild Access** on Shared Mailboxes or save the
  delegation again.

- **Large mail folders logged "Cannot allocate memory" in the Dovecot log.**
  A folder with a lot of mail, typically Trash or Deleted Items, builds an
  index cache larger than the 256 MB an IMAP process was allowed, so the
  cache could not be used and the folder was slower to open. IMAP processes
  may now use up to 1 GB.

- **Saving a mailbox's Send As settings revoked its Send As on shared
  mailboxes**, even when nothing was changed. Only alias grants are now
  replaced by that screen. To restore a lost grant, open the shared
  mailbox's Manage Permissions and save the member again. (#427)
- **Converting a mailbox to a shared mailbox could rebuild the wrong
  shared mailbox's folder permissions** when the person was a member of
  another shared mailbox. (#427)
- **After deleting a shared mailbox, its address could not be added
  again** on a hybrid domain with a catch-all: Add Mailbox reported that it
  already existed. Deleting a shared mailbox now also removes the
  catch-all exemption and any aliases that delivered to it. To free an
  address already affected, delete its `virtual_recipients` row with
  `system = '3'`.

- **Under a burst of mail, messages were deferred with `451 4.3.0 queue file
  write error`** because the database ran out of connections. The database
  now allows 300 connections (was 100), and Postfix shares a few database
  connections through its lookup service instead of opening its own in every
  process. Senders had retried, so mail was delayed, not lost. (#425)
- **The database health check wrote an "Access denied" line to the database
  error log every 10 seconds** on installs where the root account logs in
  through the socket. It now finds the login method that works and keeps
  using it. (#425)
- **Some older installs listed an unreachable DMARC filter** next to the
  working one, which logged a warning on every connection. It is removed.
  DMARC checking itself was not affected. (#425)
- **The System mailbox rule "Move spam to Spam folder" did nothing.** It had
  no condition or action, so spam stayed in the Inbox. The upgrade gives it
  both and rebuilds the mailbox rules script. (#424)
- **A new user's first webmail sign-in could fail with 504 Gateway Timeout**
  while Nextcloud set up the account. The webmail path now allows 360 seconds,
  and the "Connecting to Webmail..." page tells users the first sign-in can
  take a minute or two. (#422)
- **ACME: "not yet due for renewal" was recorded as an error** for a mailbox
  domain's extra names, and the request repeated every 30 minutes. (#419)
- **Saving a signature in the user console reported "the on-disk file
  regeneration failed".** The signature was saved, but the step that puts
  it into outgoing mail could not be found, so a new or changed signature
  could stay unused until something else rebuilt the signature list, such
  as an administrator saving a signature or adding a mailbox. Fixed.
- **Add Mailbox did not say that S/MIME and PGP keys were being
  generated.** The success message now says they are queued for background
  generation, as Edit Mailbox already did.
- **A console host name containing a digit was refused**, for example
  `mail2.domain.tld`: any name with a digit and a dot was checked as an IP
  address. Host names and IP addresses are now told apart correctly.
- **Importing an S/MIME certificate for an external recipient did nothing.**
  The selected .pfx or .p12 file was never uploaded. It now is (up to 1 MB).
- **Importing a PGP key for an external recipient failed** because the
  uploaded file was looked for under a wrong path. Fixed.
- **Creating or importing an internal CA whose name differed from an
  existing CA's only in spaces** (for example "My CA" and "MyCA") wrote into
  the existing CA's folder, overwriting it; a failed import then deleted it.
  Such a name is now refused with a message, and the existing CA is left
  alone.

## Upgrading

Back up first, then run the standard upgrade:

```bash
sudo ./scripts/system_update_docker.sh v261130
```

What changes after the upgrade:

- A script or monitoring check on the Docker host that sends mail through
  Hermes' published port 25 or 587 without logging in is now refused as
  relaying. Have it log in, or send from inside a Hermes container. Mail
  from Hermes' own containers and from your Relay Networks is not affected.
- Mail that the spam filter tags as spam
  (`X-Spam-Flag: YES`) is delivered to each mailbox's **Spam** folder
  instead of the Inbox. To keep it in the Inbox, disable the rule in Admin,
  System, Mailbox Rules.
