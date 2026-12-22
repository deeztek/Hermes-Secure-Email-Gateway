# Mailboxes

Admin path: **Email Server > Mailboxes** (`view_mailboxes.cfm`,
`add_mailbox.cfm`, `inc/add_mailbox_action.cfm`, `inc/edit_mailbox_action.cfm`,
`inc/edit_mailbox_encryption_action.cfm`, `inc/edit_mailbox_access_control_action.cfm`,
`inc/delete_mailbox_action.cfm`, `inc/get_mailbox_json.cfm`,
`inc/ldap_add_user_mailbox.cfm`, `inc/ldap_add_user_mailbox_remoteauth.cfm`,
`inc/ldap_add_user_groups_mailbox.cfm`, `inc/ldap_delete_user_mailbox.cfm`,
`inc/nextcloud_provision_user.cfm`, `inc/signature_regen_map.cfm`,
`inc/send_mailbox_welcome_email.cfm`, `inc/send_mailbox_welcome_email_remoteauth.cfm`,
`inc/admin_resend_mobile_setup_action.cfm`, `inc/rotate_nc_password_action.cfm`).

This page manages **individual mailboxes** inside the mail-server
topology — one row per address in the `mailboxes` table, joined to a
`recipients` row that carries the per-recipient policy stack (SVF
policy, encryption flags, S/MIME certs, PGP keyrings, 2FA enforcement,
auth type). A mailbox is the local-delivery counterpart to a Relay
Recipient — same `recipients` row shape, different `recipient_type`
column value (`'mailbox'` vs `'relay'`) and a sibling row in
`mailboxes` that gives Dovecot a userdb entry.

This is the **per-mailbox** half of the mail-server topology. Pairs
with [Domains](domains.md) (the domains those mailboxes live under
and inherit defaults from), [Settings](settings.md) (global Dovecot
config and quota warning thresholds), and the per-address feature
pages: [Aliases](aliases.md), [Shared Mailboxes](shared-mailboxes.md),
[Mailbox Rules](mailbox-rules.md), and per-mailbox app passwords.

## Mailbox vs Alias vs Shared Mailbox vs Relay Recipient

Four address concepts share the namespace under a mailbox domain;
keep them straight:

| Concept | Stored in | Has Dovecot mailbox? | Local sign-in? |
|---|---|---|---|
| **Mailbox** (this page) | `mailboxes` (`mailbox_type='user'`) + `recipients` (`recipient_type='mailbox'`) | Yes — Dovecot LMTP delivery to `/mnt/vmail/<domain>/<user>/` | Yes — IMAP/POP3/Submission, web portal, Nextcloud |
| **Alias** | `mailbox_aliases` | No — forwards to one or more mailboxes (or silently discards) | No |
| **Shared Mailbox** | `mailboxes` (`mailbox_type='shared'`) + `shared_mailbox_permissions` | Yes — but accessed via Dovecot ACL from owner mailboxes | No direct login — owners reach it from their own session |
| **Relay Recipient** | `recipients` (`recipient_type='relay'`) | No — forwarded to a downstream MX | Yes for web portal / Submission (via app passwords) |

See [Aliases](aliases.md) and [Shared Mailboxes](shared-mailboxes.md)
for the alias and shared variants, and
[Email Relay > Relay Recipients](../02-email-relay/relay-recipients.md)
for the relay-topology equivalent.

## What a Mailbox row carries

```
mailboxes table  (Dovecot userdb-driving row)
├── id, domain_id          -> joins to domains where type='mailbox'
├── username               full email (e.g. jsmith@company.com)
├── name                   display name
├── quota                  per-mailbox quota in BYTES (DB stores bytes;
│                          UI shows GB)
├── active                 1/0 — Dovecot rejects auth when 0
├── nextcloud_enabled      per-mailbox Nextcloud flag
├── mailbox_type           'user' | 'shared'
└── first_name, last_name, title, phone, mobile, department
                           (Pro Personal Information for signature
                            substitution)

recipients table  (paired row, recipient_type='mailbox')
├── recipient              same as mailboxes.username
├── policy_id              -> spam_policies (SVF policy)
├── auth_type              'local' | 'remote'
├── remoteauth_domain      NULL if local; mapping key if remote
├── enforce_mfa            0 | 1 (admin policy)
├── pdf_enabled / smime_enabled / pgp_enabled / digital_sign
└── (cert + keyring slots populated lazily by cert_generation_queue)
```

Side tables linked at create-time or lazily:

| Table | Role |
|---|---|
| `user_settings` | `report_enabled` (quarantine notifications), `train_bayes`, `download_msg`, `timezone`, `ldap_username` |
| `maddr` | Amavis address index — required for the user portal session machinery |
| `sender_login_maps` | Postfix `smtpd_sender_login_maps` entry — permits the mailbox owner to send AS their own address from Submission |
| `app_passwords` | Per-mailbox application passwords (Argon2-hashed) for IMAP/SMTP/CalDAV/CardDAV/Nextcloud. The Add flow creates an initial `Hermes System` app password used by the Nextcloud Mail auto-profile. |
| `recipient_certificates`, `recipient_keystores` | S/MIME cert + PGP keyring slots (lazy — populated by the queue) |
| `cert_generation_queue` | Async S/MIME + PGP generation jobs |
| `mailbox_aliases` | If any aliases exist pointing at the mailbox |
| `shared_mailbox_permissions` | If the mailbox is granted access to any shared mailbox |

## Add Mailbox — `add_mailbox.cfm`

Single-mailbox page (not a bulk form). The admin selects a target
domain, fills in the address local-part + display name + quota + auth
mode + per-recipient stack (policy, notifications, encryption flags),
and submits. `add_mailbox_action.cfm` then runs the full creation
pipeline:

```
form submit  ──► add_mailbox_action.cfm
                     |
                     |  validate domain + email + auth mode
                     |  duplicate-check against recipients, mailboxes,
                     |     mailbox_aliases, virtual_recipients
                     |
                     |  --- write DB ---
                     |  INSERT recipients   (recipient_type='mailbox', policy,
                     |                       auth_type, remoteauth_domain,
                     |                       enforce_mfa, encryption flags)
                     |  INSERT maddr        (Amavis address index)
                     |  INSERT user_settings(notifications, train_bayes,
                     |                       download_msg, timezone)
                     |  INSERT mailboxes    (domain_id, username, name,
                     |                       quota, active=1, nextcloud_enabled)
                     |  INSERT sender_login_maps (permits send-as)
                     |
                     |  --- LDAP ---
                     |  auth_type=local  : ldap_add_user_mailbox.cfm
                     |                     (random userPassword, will be reset)
                     |  auth_type=remote : ldap_add_user_mailbox_remoteauth.cfm
                     |                     (no userPassword; seeAlso pointer to
                     |                     upstream DN, associatedDomain set to
                     |                     remoteauth_domain)
                     |  ldap_add_user_groups_mailbox.cfm
                     |    -> cn=mailboxes,ou=groups,dc=hermes,dc=local
                     |    -> cn=one_factor OR cn=two_factor (per enforce_mfa)
                     |  if NC enabled:
                     |    -> cn=nextcloud,ou=groups,dc=hermes,dc=local
                     |
                     |  --- Nextcloud (if NC enabled) ---
                     |  nextcloud_provision_user.cfm
                     |    -> occ user:add with RANDOM internal password
                     |       (not the user's real password — they reach NC
                     |        via OIDC; the internal password is defense-in-depth)
                     |    -> occ user:setting to pre-fill email + display name
                     |    -> create initial Hermes System app password
                     |       (used by the Mail app account profile)
                     |    -> create Nextcloud Mail account profile
                     |       (IMAP+SMTP credentials pre-wired)
                     |
                     |  --- lazy cert / keyring queue ---
                     |  if smime_enabled : INSERT cert_generation_queue (smime)
                     |  if pgp_enabled   : INSERT cert_generation_queue (pgp)
                     |
                     |  --- send welcome ---
                     |  local  : send_mailbox_welcome_email.cfm
                     |           (password-reset link, 30-min expiry)
                     |  remote : send_mailbox_welcome_email_remoteauth.cfm
                     |           (sign-in with organization password)
                     |
                     |  --- signature map ---
                     |  if Pro: signature_regen_map.cfm
                     |    -> rebuild body milter signature_by_sender map
                     |    -> rebuild sender_data.json
                     |
                     v
            cflocation -> view_mailboxes.cfm with session.m = 1
```

Dovecot mailbox directories on `/mnt/vmail/<domain>/<user>/` are NOT
pre-created. Dovecot auto-creates the directory tree on first LMTP
delivery or first IMAP login. The mailbox row alone is enough.

### Password handling

Local-auth mailboxes:

- The admin enters a password on the Add form (12-char minimum, no
  special chars, checked against the HIBP "Have I Been Pwned" k-anon
  range API).
- The same password is stored in three places, each hashed by its
  consuming subsystem: OpenLDAP `userPassword` (Argon2id via
  `slappasswd -o module-load=argon2.la -h {ARGON2}`), `app_passwords`
  initial `Hermes System` row (Argon2id), and the Nextcloud internal
  user password (only on the NC side, set by `occ user:add` — but
  immediately replaced with a random value by
  `nextcloud_provision_user.cfm`, see Phase 1 of #197).
- Argon2id hashing uses the canonical
  `docker run --rm authelia/authelia:<version> authelia crypto hash generate argon2 --password <value>`
  pattern. No host-side `argon2` binary required.

RemoteAuth mailboxes (`auth_type='remote'`):

- No password is captured. The local LDAP entry has no
  `userPassword`; bind goes through the OpenLDAP remoteauth overlay
  to the upstream AD/LDAP per the `remoteauth_domain` mapping (see
  [LDAP RemoteAuth](../01-system/ldap-remoteauth.md)).
- `app_passwords` still issues Hermes-side credentials for
  IMAP/SMTP/DAV — these remain Hermes-owned regardless of upstream
  password rotation.

### Telling the user about app passwords

The sign-in password works only in a browser (user portal and webmail).
Outlook, Apple Mail, phone mail apps and every other email app need an app
password. Users miss this all the time, so Hermes says it in three places:

| Where | When the user sees it |
| --- | --- |
| **Handover note** on the Mailboxes page after **Add Mailbox** | Before they try any app, if you send it with the password |
| Red warning at the top of the **Welcome - Mailbox Created** email | Only once they open webmail, because the email goes to the new mailbox |
| Red warning on the user portal **Dashboard** | After they sign in to the portal, until they have created an app password |

After you add a mailbox, the success message on the Mailboxes page shows a
**Send this to the user with their password** box:

1. Click **Copy**.
2. Paste it into the message, text or ticket you use to give the user their
   password, or send it before you give them an organization password.

The note contains the address, the user portal and webmail links, and the
app password warning. It never contains the password. It is shown once;
reloading the page clears it.

The **Dashboard** warning cannot be closed by the user. It checks on every
Dashboard load for an active app password the user created (the internal
**Hermes System** password used by webmail does not count). So it disappears
once they create one, comes back if they revoke them all, and stays for users
who only use webmail. That is intended: the user can safely ignore it.

## The Mailboxes table

Single DataTable with 24 columns and an optional Domain filter
dropdown above (populated only when at least one domain has mailboxes). Eight
columns show in the row: Actions, Email, Display Name, Domain, Mail
Delivery, Quota, Auth and Status. The others are hidden and shown in a
details panel that opens from the chevron next to **Actions**. Hidden
columns still count for search and for the filter row, so filtering on
2FA, Policy or Nextcloud works as before. Per-row columns:

| Column | Source | Notes |
|---|---|---|
| Actions | — | Dropdown: Edit Options, Edit Encryption, **Send As**, Reset 2FA Devices, Manage App Passwords (→ `view_mailbox_app_passwords.cfm`), Send Mobile Setup Profile, Rotate NC Internal Password (only if NC enabled), Delete |
| S/MIME | link to `view_recipient_certificates.cfm?type=1&id=...` | Per-mailbox cert manager |
| PGP | link to `view_recipient_keyrings.cfm?type=1&id=...` | Per-mailbox keyring manager |
| Email | `mailboxes.username` | Full address |
| Display Name | `mailboxes.name` | |
| Send As | correlated subquery on `sender_login_maps` | One chip per granted address. Self-rows are excluded, since every mailbox has one and it is not an alternate identity. See [Send As modal](#send-as-modal) |
| Delegates | correlated subquery on `mailbox_delegates` | One chip per delegate of this mailbox, tagged **FA** (Full Access) and/or **SA** (Send As). Managed in Actions, **Delegates** (#427) |
| Domain | join on `domains.domain` | |
| Quota | `quota2.bytes` and `mailboxes.quota` | Usage, limit and percentage, for example `2.3 GB of 5 GB (47%)`. Red at 90% or more. Sorts by percentage |
| Auth | `recipients.auth_type` | `LOCAL` badge or `REMOTE` badge (tooltip shows `remoteauth_domain`) |
| 2FA | LDAP `cn=two_factor` + `enforce_mfa` | Two independent pills — see [Two-pill 2FA column](#two-pill-2fa-column) |
| Policy | `spam_policies.policy_name` | |
| Notifications, Train Bayes, Download Msgs | `user_settings.*` | `YES` (success) / `NO` (secondary) |
| PDF / S/MIME / PGP Encrypt, Sign All | `recipients.*` | `YES` / `NO` |
| S/MIME Cert, PGP Keyring | join against `recipient_certificates`, `recipient_keystores` | `YES` (green) if a cert/keyring exists; spinner badge if a job is `pending`/`processing` in `cert_generation_queue` |
| Nextcloud | `mailboxes.nextcloud_enabled` | `YES` / `NO` |
| Status | `mailboxes.active` | `Active` (success) / `Inactive` (danger) — Dovecot rejects auth when `active=0` |

The query filters `WHERE m.mailbox_type = 'user'` so shared mailboxes
do not appear here — they have their own page at
[Shared Mailboxes](shared-mailboxes.md).

## Two-pill 2FA column

Same two-orthogonal-states model as
[Email Relay > Relay Recipients § Two-pill 2FA column](../02-email-relay/relay-recipients.md#two-pill-2fa-column).
Admin enforcement (`recipients.enforce_mfa`) and user enrollment
(`cn=two_factor` LDAP membership) are decoupled, so the cell can
show **Enrolled**, **Required**, both, or em-dash.

The page pulls all `cn=two_factor` group members in a single
`ldapsearch` (via `docker exec hermes_ldap ldapsearch -Y EXTERNAL`)
once per render, then each row checks for its DN substring in the
result — avoids an N+1 LDAP roundtrip storm.

## Edit Options modal — AJAX pre-fill

Opens via `loadEditModal(mailboxId)`, hits `inc/get_mailbox_json.cfm`
over AJAX, hydrates every field with the mailbox's current values.
Unlike the Relay Recipients bulk-edit foot-gun, this modal is
**always single-mailbox** — there is no bulk Edit Options on this
page.

Fields:

**Important:** **Display Name**, the **Personal Information** fields, and
the Remote Auth **First Name** / **Last Name** in **Add Mailbox** cannot
contain `<` `>` `"` `` ` `` `$` `\` or line breaks. Saving such a value
shows an error and changes nothing. These values go into Nextcloud, the
directory, signatures and e-mails, where those characters break things.
Apostrophes, ampersands and accented letters are fine, for example
`O'Brien` or `Smith & Co`.

| Section | Notes |
|---|---|
| Email Address | Read-only |
| Display Name | `mailboxes.name` |
| Personal Information _(collapsible, Pro only)_ | `first_name`, `last_name`, `title`, `phone`, `mobile`, `department`. Used by signature placeholder substitution (`{{user.first_name}}`, `{{user.title}}`, etc.) and by department-based signature resolution. Department field uses a typeahead datalist built from the domain's existing departments via `inc/get_dept_options.cfm`. Community inputs are HTML-disabled and the action handler skips the UPDATE on Community so values survive a Pro→Community downgrade. |
| Mailbox Quota (GB) | Per-mailbox override of the domain default |
| Status | `Active` / `Inactive` |
| SVF Policy | Populated from `spam_policies` where `custom='1' OR default_policy='1'` |
| Quarantine Notifications | `user_settings.report_enabled` |
| Train Bayes Filter | `user_settings.train_bayes` — with prominent warning that improperly-trained Bayes affects ALL recipients |
| Download Messages from User Portal | `user_settings.download_msg` — with malware-risk warning |
| Nextcloud Webmail | `mailboxes.nextcloud_enabled`. **Enabling for an existing user requires a new password** (NC needs the password to provision the Mail app profile) — error 51 if the admin enables NC without setting a password. **Disabling** shows a `Keep Nextcloud account data` checkbox that gates whether the NC user account and data are preserved or permanently deleted. |
| Two-Factor Authentication | `recipients.enforce_mfa`. When enabled, the user's web portal access becomes restricted to Account Settings, My App Passwords, Set Up Your Devices, and Webmail & Apps until they enroll. Email/calendar/contacts keep working throughout — only the web portal is gated. The 0→1 transition triggers an LDAP group move from `cn=one_factor` to `cn=two_factor` so Authelia challenges them on next sign-in. |
| Timezone | `user_settings.timezone` (Java `ZoneId` list). Used for the vacation auto-reply schedule and dashboard timestamps. Must be chosen from the list. |
| Authentication Type | Read-only — `local` or `remote` |
| Change Password _(local auth only)_ | Optional. Minimum 12 chars, no special chars, HIBP-checked. Blank keeps the current password. |

## Edit Encryption modal

Per-mailbox encryption flags (`pdf_enabled`, `smime_enabled`,
`digital_sign`, `pgp_enabled`) plus the cert/keyring generation
parameters (CA, validity, key size, algorithm, PGP key length).
Submit queues async cert + keyring generation into
`cert_generation_queue` if a flag flips on and no existing
cert/keyring is present — same lazy-queue pattern as
[Relay Recipients](../02-email-relay/relay-recipients.md#edit-encryption-modal).

## Send As modal

Grants a mailbox permission to put another address in the `From` field.
Reached from **Actions > Send As**.

The grant lives in the `sender_login_maps` table as a
`(sender, login_user)` pair: `sender` is the address being used,
`login_user` is the mailbox allowed to use it. Postfix reads the table
through `smtpd_sender_login_maps`, and `reject_sender_login_mismatch`
on the submission port refuses any message whose `From` is not paired
with the authenticated user.

**This moved here from the alias.** It used to be a Yes/No on each
alias, which worked while an alias had one destination and stopped
making sense once it could have twenty: a single toggle would have
granted send-as to every member of a list at once. Membership and
send-as are now independent. Adding somebody to a list grants them
nothing, and granting send-as does not require them to be a member.
Editing an alias's destination no longer carries the grant with it,
because the grant means "this mailbox may send from this address" and
says nothing about where that address delivers.

### The self-row

Every mailbox owns a row where `sender` and `login_user` are both its
own address, written by `add_mailbox_action.cfm` at creation. That row
is what lets the user send as themselves. Without it the mailbox
receives normally and cannot send at all.

The save handler deletes the existing grant set before writing the new
one, and that delete is scoped `sender <> login_user` so it can never
reach the self-row. A re-assert follows, normally a no-op.

The delete is also scoped to **alias** addresses
(`sender IN (SELECT alias_address FROM mailbox_aliases)`). The same
`login_user` holds rows written elsewhere: Send-As on a
[shared mailbox](shared-mailboxes.md) and Send-As as another mailbox's
[delegate](#delegates). Until v261130 the delete took those too, so
saving this modal, even unchanged, silently revoked them (#427). The
modal still only shows aliases; the column on the table shows every
address the mailbox may send as, whichever screen granted it.

Before that scoping existed, saving this modal took the self-row with
it, and the picker only ever offers aliases so nothing put it back.
Opening the modal and saving with nothing selected and nothing changed
was enough to stop the mailbox sending. **A mailbox left in that state
repairs itself the next time this modal is saved**, changes or not.

### The grant alone is not enough

No mail protocol exposes send-as permissions to a client, so the user
must also add the address as an identity in whatever they read mail
with:

| Client | Where |
| --- | --- |
| Webmail (Nextcloud Mail) | Mail, Account settings, Aliases, Add alias |
| Thunderbird | Account Settings, Manage Identities, Add |
| Outlook | Account Settings, additional email addresses |
| Apple Mail | Account settings, Edit Email Addresses |

Until they do, the `From` field stays a plain label and the address is
nowhere to be found, which looks exactly like the grant not working. In
every client `From` only becomes a dropdown once the account has more
than one identity.

The reverse is a useful check that the grant is real: a client will
happily let a user add an identity they have **not** been granted, and
the message is refused at submission with
`Sender address rejected: not owned by user ...`.

Documented for end users in
[Set up your devices](../../users/set-up-your-devices.md).

## Delegates

Lets other mailboxes work in this one, the way an assistant works in a
manager's mailbox. Reached from **Actions > Delegates** on the **owner's**
row. Granting is admin-only; users see the result read-only on the user
portal's **Shared Folders** page ("Who can access my mailbox" and
"Mailboxes I can access").

A delegate can be any active mailbox, on the owner's domain or on another
mailbox domain on this Hermes (from v261214; before, the owner's domain
only). In the dropdown, mailboxes are grouped by domain, with the owner's
domain first. When the domains belong to different organizations, check
you have the right person before granting access. Each delegate has two
independent rights:

| Right | What it does | Stored as |
|---|---|---|
| **Full Access** | Read, flag, move, delete and add messages (`lrswtie`) in INBOX and every folder. The mailbox appears as `Shared/<owner>` in the delegate's client, already subscribed. Needs **Mailbox Sharing** on under [Settings](settings.md). | `mailbox_delegates.full_access` + `dovecot-acl` files + `dovecot_acl_shared` row |
| **Send As** | Send with the owner's address in `From`. Works with sharing off. | `mailbox_delegates.send_as` + `sender_login_maps (sender = owner, login_user = delegate)` |

Unticking both boxes on a row (or the row's remove button) removes the
delegate on save. Creating folders is not part of Full Access; the
owner does that.

### Setting up a delegation

1. **Email Server > Mailboxes**, find the **owner's** mailbox (the one to
   be accessed), then **Actions > Delegates**.
2. Pick the delegate in the dropdown and click **Add**.
3. Tick **Full Access**, **Send As**, or both, then **Save**.
4. Nextcloud Mail users: on the **delegate's** row, run **Actions > Sync
   Nextcloud Mail** so the mailbox appears right away instead of after
   Nextcloud's next background refresh. Other mail apps pick it up on
   their next folder refresh.
5. Send the delegate the user guide
   [Working in someone else's mailbox](../../users/mailbox-delegates.md).
   Send As needs one step on their side: adding the owner's address as an
   alias in their mail app. Until they do, the app has no way to offer it.

Things users ask about:

- **Sent copies.** Mail the delegate sends as the owner is saved in the
  **delegate's** Sent folder. Nextcloud Mail cannot change that per alias;
  Thunderbird can (identity > **Copies & Folders**). The user guide covers
  both.
- **Sharing off.** With **Mailbox Sharing** off, a new Full Access grant is
  refused and an existing one stays stored but has no effect until sharing
  is turned back on. Send As works either way.
- **"Folder Permissions Not Written".** The delegates were saved, but
  Hermes could not write or check the permission files in the mailbox,
  usually because `hermes_dovecot` was not running. Until they are written,
  a delegate you removed may still have access. Start the container if
  needed, then click **Rebuild Access** in the Delegates modal. The message
  must not come back.
- **Folders missing.** Run **Rebuild Access** in the Delegates modal, then
  **Sync Nextcloud Mail** on the delegate. To check from the Docker host:

  ```bash
  sudo HERMES_TEST_HOST=1 bash tests/v261130/mailbox-delegates.sh
  ```

  Every line for the delegation should be `PASS`. A failing **IMAP LIST**
  line means the folders exist and have permissions but Dovecot's index
  of shared folders is stale; **Rebuild Access** rewrites it.
- **"Sender address rejected: not owned by user".** The delegate added the
  alias but has no Send As for it. Tick **Send As** for them and save.

This is the answer to "share the whole mailbox and let them send as
it" for a person who still uses their own mailbox. A
[shared mailbox](shared-mailboxes.md) does the same for an address
nobody logs in to. An alias cannot stand in for either: an alias with
the same address as a mailbox is refused, and Send-As for a mailbox
address is granted here, not in the Send As modal.

### How the ACL files are kept consistent

Dovecot's vfile driver reads one `dovecot-acl` per folder and does not
inherit, so `inc/sync_mailbox_delegate_acl.cfm` writes the delegate
lines into the maildir root and every `.Folder` beside it, then
subscribes each full-access delegate to `Shared/<owner>` and each
folder.

The same files are written by the owner's own folder shares from the
user portal (`sync_user_folder_acl_file.cfm`, one copy under `admin/2/inc`
and one under `users/2/inc`). Each writer rewrites the whole file, so
each one merges the other's entries:

- the portal include adds the owner's full-access delegates to the
  folder file it writes (a delegate who also has a folder share gets
  only the delegate line, `lrswtie` being a superset);
- the delegate include re-runs the portal include for every folder the
  owner shares, after writing its own files.

With no full-access delegates left, the delegate include removes the
files instead of leaving them empty, and the portal-shared folders get
theirs back. The owner keeps full rights either way: an owner with no
entry in a `dovecot-acl` file still has the default owner rights.

`dovecot_acl_shared (from_user = owner, to_user = delegate)` puts the
mailbox in the delegate's `Shared/` namespace. It is shared with the
portal's folder shares, so removing a delegation deletes it only when
no folder share remains, and revoking a folder share deletes it only
when no full-access delegation remains.

### Nextcloud Mail picks it up late

Thunderbird and most IMAP clients show `Shared/<owner>` on their next
folder refresh, because they follow the subscription list. Nextcloud Mail
refreshes its folder list from a background job (15 minutes to 6 hours).
To make it appear now, run **Actions > Sync Nextcloud Mail** on the
**delegate's** row.

### Folders created later

A folder the owner creates after the grant has no ACL file until the
next sync, the same limitation as shared mailboxes. **Rebuild Access**
in the modal rewrites everything for that owner; **Rebuild ACL Files**
on [Shared Mailboxes](shared-mailboxes.md) does it for every owner with
delegates. Any save in the modal that changes Full Access also
rebuilds.

### When either mailbox is deleted

- **Delegate deleted:** its rows go, and each owner's files are
  rewritten without it. Its Send-As rows go with its other
  `sender_login_maps` rows.
- **Owner deleted:** the delegates' Send-As rows for the owner's address
  go, and full-access delegates are unsubscribed from `Shared/<owner>`
  before the maildir is removed.
- **Owner converted to a shared mailbox:** delegates become members of
  the new shared mailbox. Full Access maps to Read, Write, Delete and
  Insert; Send As carries over as-is. See
  [Convert to a shared mailbox](#convert-to-a-shared-mailbox).

## Edit Mail Delivery

Opens the same page as **Edit Backend** on
[Relay Recipients](../02-email-relay/relay-recipients.md#edit-backend-page),
headed *Edit Mail Delivery* when reached from here. It decides where a
mailbox's mail is delivered, and whether the address should stop being a
mailbox at all.

A mailbox on a hybrid domain can be sent to a different server, or
reverted to a plain relay recipient. **Use Domain Default** is not offered
on a hybrid domain, because the domain default there is the provider and a
mailbox set to it can never receive anything. That state is not something
anyone wants, so the page will not produce it, and a posted attempt is
refused.

### Mail Delivery column

The Mailboxes list says where each mailbox's mail actually goes, which is
not the same as what is configured:

| Badge | Meaning |
|---|---|
| **Local** | Delivered to this mailbox |
| **Local**, with the domain named | Delivered here by an override of its own while the domain relays elsewhere, a converted recipient |
| **Routed** | Sent to another server, naming host and port |
| **Not delivered here** (red) | The domain sends this address elsewhere and the mailbox receives nothing |
| **Unknown** | No `recipients` row at all, which is not the same as delivering locally |

The state is decided once in SQL as `delivery_state`, so the column and
the Delivery filter cannot disagree, and the filter offers only states
that actually occur, disappearing when every mailbox is in the same one.

The red state exists because the column used to read "no override" as
"delivered locally". That is true on a mailbox domain and false on one
that relays, so a dead mailbox showed a healthy green badge.

A hybrid domain is marked **Hybrid** in the Domain column, matching the
badge on [Email Relay > Domains](../02-email-relay/domains.md).

## Reset 2FA Devices modal

Single-purpose modal that clears Authelia TOTP and WebAuthn device
registrations via
`docker exec hermes_authelia authelia storage user totp delete`
and `... webauthn delete --all`. Two modes:

| Mode | What it does |
|---|---|
| **Default** | Deletes TOTP + WebAuthn devices. User stays under 2FA enforcement and re-registers on next sign-in. "User lost their phone" recovery. |
| **Nuclear** _(checkbox)_ | Also moves the user from `cn=two_factor` back to `cn=one_factor`. Admin override; if `enforce_mfa` is still 1 the next Edit Options save will reverse the LDAP move. |

> **Does not affect Duo Push.** Duo enrollments live on Duo's cloud
> servers. Use the Duo Admin Console.

## Send Mobile Setup Profile

Per-mailbox action that emails the user a signed iOS / iPadOS
mobileconfig profile pre-wired with IMAP + Submission + CalDAV +
CardDAV + the appropriate account name and email. The link in the
email expires in 30 minutes and works only once.

Handler is `inc/admin_resend_mobile_setup_action.cfm`. The
mobileconfig generator itself is shared with the user-portal Setup
Your Devices wizard.

## Rotate NC Internal Password

Visible only when `mailboxes.nextcloud_enabled = 1`. Generates a new
random local password for the Nextcloud user via
`docker exec hermes_nextcloud occ user:resetpassword` and the
displayed value is **never shown** — it is purely defense-in-depth.

Background: the Nextcloud internal password was historically set to
the user's real password, which silently allowed CalDAV/CardDAV to
accept the org password and defeat the app-password isolation
boundary (closed in #197 Phase 1). The internal password is now
random and unused by anything user-facing — users reach NC via OIDC,
and DAV/IMAP go through app passwords. This admin action lets the
admin re-randomize on demand without touching the user's actual
credentials.

## Sync Nextcloud Mail

Available when the mailbox has Nextcloud enabled. Click **Actions > Sync
Nextcloud Mail** to refresh the mailbox's folders in Nextcloud Mail now, for
example after a [Mail Import](mail-import.md). It runs in the background and
changes no passwords. Without it, Nextcloud Mail refreshes on its own within 15
minutes to a few hours, depending on how recently the user opened it.

## Delete

Cascading delete that mirrors the create pipeline in reverse, with
the same cleanup discipline as Relay Recipients (the goal is
zero-orphan rows). Per mailbox:

```
For the selected mailbox ID:
1. Read mailboxes row + user_settings (for ldap_username)
2. Remove LDAP from cn=mailboxes  (before delete_internal_recipients
                                    runs ldap_delete_user_relay)
3. (If NC enabled) Remove from cn=nextcloud LDAP group
4. delete_internal_recipients.cfm
     - docker exec hermes_authelia authelia storage user totp delete
     - docker exec hermes_authelia authelia storage user webauthn delete --all
     - LDAP user entry delete
     - cert_generation_queue cancel + recipient_certificates clear
     - recipient_keystores + Ciphermail keystore clear
     - wblist, mailaddr, password_reset_requests cancel
5. DELETE mailboxes WHERE id = <id>
6. DELETE sender_login_maps WHERE login_user = <email>
7. DELETE user_settings (if not already cleared by step 4)
8. Re-sync any shared mailbox vfile ACLs the user was a member of
   (so the deleted user vanishes from sharer lists)
9. DELETE app_passwords WHERE username = <email>
10. (If NC enabled AND admin did NOT check "Keep Nextcloud data")
    docker exec hermes_nextcloud occ user:delete <user>
11. signature_regen_map.cfm (rebuild body milter map without this user)
```

The Nextcloud user/data preservation is opt-in via the `Keep Nextcloud
account data` checkbox surfaced when toggling NC off in Edit Options
— deletion from this page asks the same question.

### Two outcomes, not a checkbox

The dialog asks what should happen to the mailbox, and the two answers
are genuinely different operations:

| Outcome | Result |
|---|---|
| **Delete the mailbox and all its messages** | The pipeline above, plus the maildir, aliases delivering to it and BCC rules referencing it |
| **Convert to a shared mailbox** | The person goes, the mailbox stays at the same address and carries on receiving |

This replaced a checkbox, `Also delete all email messages from the
server`. Unticking it deleted the `mailboxes` row, the LDAP account, the
recipient and `user_settings` while leaving the maildir on disk with
nothing referencing it anywhere, no row, no user, nothing listing it.
Keeping somebody's mail is a reasonable thing to want; leaving it where
nobody can reach it is not.

### Convert to a shared mailbox

The same teardown runs, minus the parts that would take the mailbox or
the address with it:

| Kept | Removed |
|---|---|
| The maildir and every message | LDAP account and the ability to log in |
| `recipients`, so Postfix still accepts the address | Nextcloud account, files, calendars, contacts |
| `user_settings` | Certificates and keyrings |
| Aliases delivering to it | Their `sender_login_maps` login rows |
| BCC rules referencing it | Mail filters |

The `mailboxes` row changes `mailbox_type` to `shared` and gains a
`shared_mailboxes` row. Dovecot's userdb does not filter on
`mailbox_type`, so the address keeps resolving and keeps receiving with
no routing change at all.

**The `recipients` row must survive.** On a hybrid domain it is what
makes Postfix accept the address at RCPT TO and it carries the `lmtp`
override that delivers it locally. Deleting it would silently start
rejecting mail to the shared mailbox. It is kept on a mailbox domain too,
rather than branching on domain type.

That is why `delete_internal_recipients.cfm` takes a `keepRecipientRow`
parameter. It defaults to false, so every other caller is unchanged, and
it skips only the block deleting `recipients`, `recipients_temp`,
`wblist`, `user_settings` and `mailaddr`. The CipherMail, LDAP,
certificate and keyring teardown still runs, because a shared mailbox has
no person behind it.

**Nobody has access until members are assigned** under
[Shared Mailboxes](shared-mailboxes.md), unless the mailbox had
[delegates](#delegates). Those become members automatically with the
access they already had, and the success message says how many instead
of saying nobody has access yet.

## Local-auth vs RemoteAuth — the credential split

Identical model to relay recipients. See
[Email Relay > Relay Recipients § Local-auth vs RemoteAuth](../02-email-relay/relay-recipients.md#local-auth-vs-remoteauth--the-credential-split)
and [Authentication Settings](../01-system/authentication-settings.md)
for the full four-credential architecture.

For mailboxes specifically: app passwords are always Hermes-issued
regardless of `auth_type`. RemoteAuth mailbox users' upstream
directory password is exposed only to the web gate (via the LDAP
overlay's pass-through bind) — never to Dovecot or the Nextcloud
Mail profile.

> **Known forward-looking gap (#102).** RemoteAuth mapping deletion
> validation in `view_remoteauth.cfm` and `edit_remoteauth_mapping.cfm`
> currently only checks `system_users` and `recipients`. When
> RemoteAuth-for-mailboxes activity grows, the validation must add a
> third query against `mailboxes` so an in-use mapping cannot be
> stranded. See
> [LDAP RemoteAuth § Deletion validation](../01-system/ldap-remoteauth.md#deletion-validation).

## Failure semantics

| What breaks | What happens |
|---|---|
| Quota not a positive number | `session.m = 15`, redirect, no DB write |
| Missing required form fields | `session.m = 20`, redirect, no DB write |
| Mailbox not found (Edit/Delete) | `session.m = 21`, redirect, no DB write |
| Password under 12 characters | `session.m = 22`, redirect, no DB write |
| Password found in HIBP breach | `session.m = 99`, redirect, no DB write |
| HIBP API unavailable | `session.m = 100`, warning banner, mailbox still rejected (fail-closed) |
| Enabling NC for existing user without setting a password | `session.m = 51`, redirect, no DB write |
| Mobile setup profile email failed but profile staged | `session.m = 83`, warning banner, link still works |
| Duplicate email (against recipients / mailboxes / aliases / virtual_recipients) | redirect to `add_mailbox.cfm` with appropriate alert |
| LDAP add fails after DB inserts succeed | DB row exists; subsequent IMAP/SMTP login fails until the LDAP entry is created (admin can re-save Edit Options or delete and re-add) |
| Nextcloud `occ user:add` fails | Mailbox creation succeeds; NC toggle effectively becomes a no-op until re-toggled |
| `cert_generation_queue` row stuck in `processing` | Surfaces in the Add Recipient / Add Mailbox alert banner via [Pending S/MIME or PGP generation](../02-email-relay/relay-recipients.md#edit-encryption-modal); retry via the same Retry Failed Jobs button on the Relay page |

## Files and containers touched

| Path | Owner | Role |
|---|---|---|
| `config/hermes/var/www/html/admin/2/view_mailboxes.cfm` | `hermes_commandbox` | Main page + Edit Options / Edit Encryption / Reset 2FA / Delete modals |
| `config/hermes/var/www/html/admin/2/add_mailbox.cfm` | `hermes_commandbox` | Add page (single mailbox, full per-recipient stack) |
| `config/hermes/var/www/html/admin/2/inc/add_mailbox_action.cfm` | `hermes_commandbox` | Add handler — orchestrates DB + LDAP + NC + cert queue + welcome email |
| `config/hermes/var/www/html/admin/2/inc/edit_mailbox_action.cfm` | `hermes_commandbox` | Edit Options handler |
| `config/hermes/var/www/html/admin/2/inc/edit_mailbox_encryption_action.cfm` | `hermes_commandbox` | Edit Encryption handler + cert/keyring queue insertion |
| `config/hermes/var/www/html/admin/2/inc/edit_mailbox_access_control_action.cfm` | `hermes_commandbox` | Reset 2FA Devices handler (TOTP + WebAuthn clear + optional nuclear move) |
| `config/hermes/var/www/html/admin/2/inc/delete_mailbox_action.cfm` | `hermes_commandbox` | Delete cascade |
| `config/hermes/var/www/html/admin/2/inc/get_mailbox_json.cfm` | `hermes_commandbox` | AJAX hydrator for Edit Options |
| `config/hermes/var/www/html/admin/2/inc/get_dept_options.cfm` | `hermes_commandbox` | Per-domain department datalist (typeahead) |
| `config/hermes/var/www/html/admin/2/inc/ldap_add_user_mailbox.cfm` / `ldap_add_user_mailbox_remoteauth.cfm` | `hermes_commandbox` | Local / remote LDAP entry creation |
| `config/hermes/var/www/html/admin/2/inc/ldap_add_user_groups_mailbox.cfm` | `hermes_commandbox` | Group assignment: `cn=mailboxes`, `cn=one_factor` / `cn=two_factor`, `cn=nextcloud` |
| `config/hermes/var/www/html/admin/2/inc/ldap_delete_user_mailbox.cfm` | `hermes_commandbox` | LDAP entry removal on delete |
| `config/hermes/var/www/html/admin/2/inc/nextcloud_provision_user.cfm` | `hermes_commandbox` | NC user creation, random internal password, Mail app profile, initial app password |
| `config/hermes/var/www/html/admin/2/inc/rotate_nc_password_action.cfm` | `hermes_commandbox` | On-demand NC internal password rotation |
| `config/hermes/var/www/html/admin/2/inc/admin_resend_mobile_setup_action.cfm` | `hermes_commandbox` | Mobile setup profile generation + email |
| `config/hermes/var/www/html/admin/2/inc/send_mailbox_welcome_email.cfm` / `send_mailbox_welcome_email_remoteauth.cfm` | `hermes_commandbox` | Welcome email (local: reset link; remote: org-password instructions) |
| `config/hermes/var/www/html/admin/2/inc/mailbox_delegate_actions.cfm` | `hermes_commandbox` | Delegates save + Rebuild Access handler (#427) |
| `config/hermes/var/www/html/admin/2/inc/get_mailbox_delegates_json.cfm` | `hermes_commandbox` | AJAX hydrator for the Delegates modal |
| `config/hermes/var/www/html/admin/2/inc/sync_mailbox_delegate_acl.cfm` | `hermes_commandbox` | Writes delegate `dovecot-acl` lines to every folder, (un)subscribes delegates |
| `config/hermes/var/www/html/admin/2/inc/signature_regen_map.cfm` | `hermes_commandbox` | Body milter `signature_by_sender` map + `sender_data.json` rebuild |
| `mailboxes`, `recipients`, `user_settings`, `maddr`, `sender_login_maps`, `app_passwords`, `recipient_certificates`, `recipient_keystores`, `cert_generation_queue`, `mailbox_aliases`, `mailbox_delegates`, `shared_mailbox_permissions`, `wblist`, `password_reset_requests` | `hermes_db_server` | The mailbox row group |
| `cn=<user>,ou=users,dc=hermes,dc=local` | `hermes_ldap` | Per-mailbox LDAP entry (with `userPassword` Argon2id hash for local-auth or `seeAlso` for remote) |
| `cn=mailboxes`, `cn=one_factor` / `cn=two_factor`, `cn=nextcloud` in `ou=groups` | `hermes_ldap` | Group memberships set at create-time |
| `/mnt/vmail/<domain>/<user>/` | `hermes_dovecot` (mounted) | Mailbox directory tree — auto-created on first LMTP delivery / IMAP login; NOT removed on delete |
| Authelia `totp_configurations` + `webauthn_devices` | `hermes_authelia` storage backend | Cleared on delete + Reset 2FA Devices |
| `hermes_nextcloud` container | — | `occ user:add` / `user:delete` / `user:resetpassword` / `group:add` (the latter from [Domains](domains.md)) |

Every shell-out uses `docker exec ...` per the standard Hermes pattern.

## Related

- [Domains](domains.md) — mailbox-domain registration. A mailbox is
  meaningless without a domain row of `type='mailbox'`. Domain
  defaults (default quota, Nextcloud enabled, 2FA required) pre-fill
  the Add Mailbox form for new mailboxes; toggling the per-domain
  default does NOT cascade to existing mailboxes.
- [Settings](settings.md) — global Dovecot config: TLS profile,
  compression, encryption at rest, quota warning thresholds. The
  warning thresholds measure against the per-mailbox quota set here.
- [Aliases](aliases.md) — alias addresses that resolve to mailboxes
  (with optional silent-discard mode). Add aliases AFTER the target
  mailbox exists.
- [Shared Mailboxes](shared-mailboxes.md) — shared-namespace
  mailboxes with per-user ACLs. Distinct from regular mailboxes —
  they live in the same `mailboxes` table but with
  `mailbox_type='shared'`.
- [Mailbox Rules](mailbox-rules.md) — server-side Sieve rules per
  mailbox. Sieve is always-on at the protocol level via
  [Settings](settings.md).
- [SAN Management](san-management.md) — SAN prefixes that gate
  client auto-discovery for every mailbox domain.
- [Authentication Settings](../01-system/authentication-settings.md)
  — Authelia config, OIDC, the four-credential architecture (web
  vs IMAP/SMTP vs DAV vs Nextcloud) that mailbox app passwords
  slot into.
- [LDAP RemoteAuth](../01-system/ldap-remoteauth.md) — required
  prerequisite for `auth_type='remote'` mailboxes. The Add form
  surfaces only mappings with `enabled=1`.
- [Password Resets](../01-system/password-resets.md) — admin-driven
  password reset for local-auth mailboxes (the user-facing flow
  uses the link in the welcome email).
- [System Users](../01-system/system-users.md) — distinct from
  mailboxes; covers console admins / readers, which use the
  `system_users` table rather than `mailboxes`.
- [Email Relay > Relay Recipients](../02-email-relay/relay-recipients.md)
  — the relay-topology equivalent. Mailbox users are delivered
  locally; relay recipients are forwarded downstream. Don't confuse
  the two.
- [Organizational Signatures](../email-policies/organizational-signatures.md)
  _(Pro)_ — consumer of the Personal Information fields on the
  Edit Options modal (plus the domain's Organization Information
  fields).
