# Working in someone else's mailbox

Your administrator can give you access to another person's mailbox, for
example when you handle mail for a manager or cover for a colleague. This
page explains where that mailbox shows up and how to send email as that
person.

You keep using your own login. You never need the other person's password.

## What you were given

Your administrator can grant one or both of the following. Open
**Shared Folders** on the user console and look at the **Mailbox
Delegates** card, under **Mailboxes I can access**, to see which.

| Access | What it lets you do |
| --- | --- |
| **Full Access** | Read, flag, move and delete messages in every folder of the mailbox, and file messages into it. You cannot create or delete folders in it. |
| **Send As** | Send email with the other person's address in **From**. |

You cannot change a delegation yourself. Please contact your administrator
to add, change or remove one.

## Find the mailbox in Nextcloud Mail

With **Full Access**, the mailbox appears in your own account's folder
list:

1. Open **Webmail**.
2. In the folder list on the left, scroll down past your own folders.
3. The mailbox is listed under the person's address, for example
   `jane@domain.tld` (other mail apps show it under **Shared**). Expand it
   to see its folders: Sent, Drafts, Trash, Archive and any folders they
   created.

If **Shared** or the mailbox is not there yet:

1. Click the **refresh** button at the top of the folder list. This also
   refreshes the list of folders.
2. If it still does not appear, Nextcloud Mail may need a few minutes to
   catch up. Please ask your administrator to run **Sync Nextcloud Mail**
   on your mailbox, which updates it right away.

You do not need to remove and re-add your account.

## Find the mailbox in other mail apps

The mailbox appears under **Shared** in the folder list, the same as in
webmail. If it does not:

- **Thunderbird:** right-click your account, choose **Subscribe**, click
  **Refresh**, tick the folders under **Shared**, then click **OK**.
- **Outlook (desktop):** right-click your account, choose **IMAP
  Folders**, click **Query**, select the folders under **Shared**, then
  click **Subscribe**.
- **Apple Mail:** pull down to refresh the mailbox list.

## Send as the other person

**Send As** is granted on the server, but your mail app does not know
about the address until you add it. This step is needed once per app.

### In Nextcloud Mail

1. Open **Webmail**.
2. Open the menu next to your account in the folder list and choose
   **Account settings**.
3. Under **Aliases**, click **Add alias**.
4. Enter the other person's address and the name that should appear on
   messages, for example `Jane Doe` and `jane@domain.tld`, and save.
5. Compose a message. Click the **From** field and pick the address.

### In Thunderbird

1. Open **Account Settings**, select your account and click **Manage
   Identities**.
2. Click **Add**, enter the name and the other person's address, and
   click **OK**. Leave the outgoing server as it is.
3. Compose a message and pick the address in **From**.

### In Apple Mail, Outlook and others

Look for a second email address, an alternate identity or an alias in
the account's settings, and add the other person's address there.

## Replying to mail in the other person's mailbox

When you reply to a message in their mailbox, your app uses **your**
address in **From** unless you change it. Pick their address in **From**
before you send if the reply should come from them.

**Important:** Check the **From** field before sending. A reply sent from
your own address tells the recipient that you, not the other person,
answered.

## Where your sent copy goes

A message you send as the other person is saved in **your own Sent**
folder, not in theirs. They will not see it in their Sent folder.

- **Nextcloud Mail:** this cannot be changed per address. If the other
  person needs a copy, move the message from your Sent folder into
  **Shared** > their address > **Sent**, or add them in **Bcc**.
- **Thunderbird:** you can save it in their Sent folder. In **Manage
  Identities**, edit their address, open **Copies & Folders**, choose
  **Place a copy in** > **Other**, and pick **Shared** > their address >
  **Sent**.

## If sending is refused

You will get a message like:

```text
Sender address rejected: not owned by user you@domain.tld
```

The address is set up in your app, but you do not have **Send As** for it,
or it was removed. Nothing in your app will fix this. Please ask your
administrator to grant **Send As** for that mailbox.

## When access is removed

When your administrator removes the delegation, the mailbox disappears
from **Shared** the next time your mail app refreshes. Remove the alias
from your app as well, because sending from it will be refused.
