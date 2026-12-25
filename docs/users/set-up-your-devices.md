# Set Up Your Devices

This page walks you through connecting your phone, tablet, or desktop email program to your Hermes mailbox — so that messages, calendar events, and contacts all show up in the apps you already use.

## The short version

Setting up a device means telling Mail, Calendar, and Contacts on that device where your server is and giving them a credential they can use to sign in. The Set Up Your Devices wizard turns that into a pick-list: you choose what kind of device you have, and it gives you exactly the right instructions for it.

There are seven options on the picker:

- **iPhone, iPad, or Mac (Apple apps)** — generates a downloadable profile that sets up Mail, Calendar, and Contacts in one tap. The wizard mints the app password for you automatically.
- **Android** — install two apps (DAVx5 for calendar/contacts, K-9 Mail or Thunderbird for Android for mail), then sign in with one app password.
- **Thunderbird (Windows / Mac / Linux)** — Thunderbird auto-discovers everything from your email address; you just paste the app password.
- **Microsoft Outlook (Windows)**: classic Outlook, guided. Manual IMAP setup for mail (so nothing goes through the Microsoft cloud), and the free CalDAV Synchronizer add-in for calendar and contacts.
- **Microsoft Outlook (Mac)** — Outlook handles mail only; the built-in macOS Calendar and Contacts apps handle the rest (Outlook for Mac has no calendar/contacts sync of its own).
- **Linux desktop** — a reference card with server, port, and encryption settings for Evolution, KMail, Geary, Claws, or any other Linux client.
- **Web only** — skip device setup entirely and use webmail in your browser. No app password needed.

Whichever you pick, the goal is the same: one **app password** per device, used for mail, calendar, and contacts together. If you've never heard of app passwords before, see *My App Passwords* — but for the Apple path you don't have to think about it; the wizard handles it for you.

## Before you start

**Important:** The password you use to sign in to the user portal and webmail
will **not** work in Outlook, Apple Mail, your phone's mail app or any other
email app. Each device needs its own app password, which this wizard creates
for you. Until you have one, the Dashboard shows a red reminder.

A few things go more smoothly if you have them ready:

- **Your full email address.** This is your username for every device.
- **The device you're setting up, ideally within reach.** For the Apple path, you'll scan a QR code with the device's camera; for the other paths you'll paste an app password into the device.
- **A label in mind for this device** — something like *iPhone*, *Work laptop*, *Sarah's iPad*. It only has to make sense to you; it shows up later in *My App Passwords* so you can revoke that device's access by name.
- **Two-factor authentication already set up on your account** (recommended). Device setup itself doesn't depend on it, but if you don't have 2FA on yet, doing it before you set up devices avoids backtracking. See *Account Settings*.

## Setting up iPhone or iPad (and Mac with Apple Mail)

This is the smoothest path on Hermes: one downloadable profile sets up Mail, Calendar, and Contacts together, and the wizard mints and embeds the app password for you so you never see it.

1. On the device picker, click **iPhone, iPad, or Mac (Apple apps)**.
2. Fill in the form:
   - **Device label** — a name you'll recognize (the default is *iPhone*; change it if needed). This shows up in *My App Passwords* later.
   - **Display name** *(optional)* — how the account appears inside Mail/Calendar/Contacts on the device. Defaults to your email address if left blank.
3. Click **Generate Setup Profile**. Hermes mints a fresh app password for this device, builds and signs a `.mobileconfig` profile containing the IMAP, SMTP, CalDAV, and CardDAV settings, and then opens the result page.
4. The result page shows two ways to get the profile onto your device. **Pick one, not both** — the link works exactly once and expires after 30 minutes.

   - **Scan with your phone or iPad** — if you ran the wizard on a desktop computer, point your phone's camera at the QR code on screen. Tap the link that pops up to open it in your phone's browser. You may be asked to sign in (use your normal email and password as you would for this portal). The profile downloads automatically.
   - **Install on this device** — if you're already on the iPhone, iPad, or Mac you want to set up, just click the **Download profile** button.
5. **On the device, install the profile.**
   - **iPhone or iPad:** Open **Settings**, then **General**, then **VPN & Device Management**. Tap the *Hermes* profile and tap **Install**. iOS will ask for your iPhone passcode to confirm — this is iOS protecting itself, not a Hermes password. Tap **Install** again to confirm.
   - **macOS:** Open **System Settings**, then **Privacy & Security**, then **Profiles**. Double-click the profile and click **Install**.
6. Within a minute or two, the Mail, Calendar, and Contacts apps on the device will show your new account. You don't need to enter any other passwords — the profile carries them.

If you accidentally close the result page, miss the install prompt, or burn the link by clicking the wrong option, just go back to the wizard and generate a fresh profile. There's no penalty for redoing it.

## Setting up Android

Android needs two apps: **DAVx5** for calendar and contacts, plus a mail app for email. Both work with the same app password.

1. On the device picker, click **Android**.
2. **Mint an app password first.** Open *My App Passwords* in the sidebar, click **Create App Password**, label it for this device (e.g. *Pixel 8*), and copy the password it shows you. You'll paste this into both apps below. Keep the password handy; it's only shown to you once.
3. Install **DAVx5** from F-Droid or Google Play.
4. Install **K-9 Mail** or **Thunderbird for Android** (these are the same app — Thunderbird for Android is K-9 rebranded — so just pick whichever name you prefer).
5. **Set up email.** Open the mail app, choose *Add account*, enter your full email address and the app password. The app autodiscovers IMAP and SMTP. Tap *Done*.
6. **Set up calendar and contacts.** Open DAVx5, tap the **+** button, choose **Login with URL and username**, and fill in:
   - **Base URL** — shown on the wizard page for you (it's `https://your-mail-server/nc/remote.php/dav/`).
   - **Username** — your full email address.
   - **Password** — the same app password from step 2.

   Tap *Login*. DAVx5 discovers your calendars and address books. On the next screen, enable Calendar and Contacts sync and grant DAVx5 the permissions Android asks for — that's how the synced data shows up in Android's built-in Calendar and Contacts apps.

## Setting up Thunderbird (Windows / Mac / Linux)

Thunderbird is the easiest desktop path: it auto-discovers mail, calendar, and contacts. You won't type a single server name.

1. On the device picker, click **Thunderbird (Windows/Mac/Linux)**.
2. **Mint an app password** for this computer in *My App Passwords*, label it (e.g. *Work laptop*), and copy the password.
3. In Thunderbird, choose **File** → **New** → **Existing Mail Account** (or use the first-run setup on a fresh install).
4. Enter your name (how you want messages to be signed), your email address, and paste the app password. Click *Continue*. Thunderbird discovers IMAP and SMTP automatically.
5. After mail finishes, Thunderbird usually shows a **"Connect your linked services"** page listing Calendar and Address Book. Click *Connect* on each; paste the same app password if asked.

If "Connect your linked services" doesn't appear (some Thunderbird versions skip it), the wizard page tells you exactly how to add Calendar and Address Book manually — the URL is shown on screen.

## Setting up Microsoft Outlook (Windows)

> **Consider a different mail app.** Outlook is built mainly for Microsoft's own services. Standard email (IMAP), calendars and contacts are second-class in it: email has to be set up by hand to keep it out of the Microsoft cloud, and calendars and contacts need a separate add-in with one profile for each calendar and address book. **Thunderbird** is free and sets up email, calendar and contacts by itself from your email address (see [Setting up Thunderbird](#setting-up-thunderbird-windows--mac--linux)). If you want to use Outlook anyway, follow the steps below.

Outlook gets your email over IMAP, set up by hand. For your calendar, contacts and tasks it needs the free **CalDAV Synchronizer** add-in, which only runs in **classic** Outlook. The wizard guides you through it.

> **Important: only Outlook (classic) is supported.** Windows has two different Outlook apps, each with its own icon:
>
> - Open the Windows **Start** menu, search for *Outlook* and open **Outlook (classic)**. The app called just **Outlook** is the new Outlook (on older Office versions, classic Outlook may also show as just **Outlook**).
> - If the window has a **New Outlook** switch at the top right, it is the new Outlook. Do not add this account there: it runs no add-ins, so your calendar and contacts cannot sync, and it syncs your email through the Microsoft cloud.
> - No Outlook (classic) on this computer? It comes with the Microsoft 365 desktop apps; ask whoever looks after your computer. Otherwise use Thunderbird, or webmail in the browser.

> **Important: do not let Outlook sync this account to the Microsoft cloud.**
> If Outlook shows **Sync your IMAP account**, or says your email will be synced or saved to the **Microsoft Cloud**, click **Cancel**. The new Outlook always does this, and Outlook's automatic account setup can too. Syncing to the Microsoft cloud means:
>
> - a copy of your email, calendar and contacts is kept in Microsoft's data centers, outside this server;
> - Microsoft's servers, not your computer, sign in to this server with your app password, so Microsoft holds that password;
> - your mail is also subject to Microsoft's terms and privacy policy, and may break your organization's rules on where its mail may be stored.
>
> Already clicked Continue? Remove the account in Outlook and choose **Remove from all devices** (that also removes Microsoft's copy), revoke the app password in My App Passwords, and start again.

1. On the device picker, click **Microsoft Outlook (Windows)**.
2. Enter a name for this computer and click **Create app password and continue**.
3. **Copy the app password** at the top of the next page. It is shown only once; if you leave or refresh the page, revoke it in My App Passwords and start again.
4. **Email, set up by hand** (Outlook's automatic setup can hand the account to the Microsoft cloud):
   1. Outlook shows **Add account** by itself the first time it starts; otherwise **File** > **Add Account**.
   2. Enter your email address, click **Advanced options**, tick **Let me set up my account manually**, and click **Connect**.
   3. Choose **IMAP**. Enter the server name shown in the wizard, incoming port **993** with **SSL/TLS**, outgoing port **587** with **STARTTLS** (or 465 with SSL/TLS). Leave **Secure Password Authentication (SPA)** unticked. Click **Next**, then paste the app password.
   4. **Large mailbox:** Outlook copies the whole mailbox to the computer and gets slow and unreliable when it is very large. In **File** > **Account Settings** > **Account Settings**, double-click the account and set **Keep mail offline for** to 12 months or less. Older mail stays on the server and in webmail.
5. **Install CalDAV Synchronizer:** close Outlook, download it from caldavsynchronizer.org (the wizard links to it), unzip it and run the installer, then open Outlook again. The ribbon now has a **Caldav Synchronizer** section.
6. The wizard lists **your calendars, task lists and address books**, including ones shared with you, and tells you how many profiles to add. CalDAV Synchronizer syncs one of them per profile.
7. **Add the profiles.** Quickest is to import them all at once:
   1. Create the new folders the wizard lists, named exactly as shown (right-click your account's Calendar, Contacts or Tasks folder > **New Folder**).
   2. Click **Download profiles file** on the wizard page (`hermes-outlook-profiles.cdsp`; it holds no password).
   3. In the **Caldav Synchronizer** ribbon: **Synchronization Profiles** > **Import profiles**, and choose the file.
   4. Check each imported profile (names start with **Hermes:**) shows its **Outlook Folder**; pick the one the wizard names if it is empty (this happens when Outlook is not in English, because folders are found by name). Click **OK**, then **Synchronize now**. If a profile reports *Unauthorized* or *Username or password was incorrect*, close and reopen Outlook and click **Synchronize now** again: the add-in reads the saved mail password when Outlook starts.

   The imported profiles use the password Outlook saved for your email account (the same app password), so you do not type it again. Read-only items are set to **Outlook <- Server (Merge)**.

   Or add each profile by hand: For each line: **Synchronization Profiles** > **Add new profile** > **Nextcloud** > **OK**. Paste the **DAV URL**, **Username** and app password from the wizard (each has a copy button), click **Test or discover settings**, pick the item, and choose the **Outlook Folder** the wizard names for that line: Outlook's own **Calendar (This computer only)**, **Tasks (This computer only)** and **Contacts (This computer only)** for your main calendar (`personal`) and address book (`contacts`); Outlook adds "(This computer only)" to them for IMAP accounts, so new appointments, accepted invitations and reminders use the synced folder; a new folder named after the item for everything else (create it first: right-click your account's Calendar, Contacts or Tasks folder > **New Folder**). If those folders already hold items, back them up first. For an item marked **read only**, set the synchronization mode to **Outlook <- Server (Merge)**.

## Setting up Microsoft Outlook (Mac)

> **Consider a different mail app.** Outlook is built mainly for Microsoft's own services. Standard email (IMAP) is second-class in it: it has to be set up by hand to keep it out of the Microsoft cloud, and on a Mac Outlook does not do calendars and contacts for this server at all. On a Mac you have two solid options that set up email, calendar and contacts together: **iPhone, iPad, or Mac (Apple apps)**, where one downloadable profile sets up Apple Mail, Calendar and Contacts at once (see [Setting up iPhone or iPad](#setting-up-iphone-or-ipad-and-mac-with-apple-mail)), and **Thunderbird**, which is free and sets up all three by itself (see [Setting up Thunderbird](#setting-up-thunderbird-windows--mac--linux)). If you want to use Outlook anyway, follow the steps below.

Outlook for Mac doesn't speak CalDAV or CardDAV at all, so calendar and contacts have to live in macOS's own Calendar and Contacts apps. The wizard page walks you through all three apps in order. If you only use Apple Mail, Calendar, and Contacts on the Mac, the **iPhone, iPad, or Mac (Apple apps)** path is faster — one downloadable profile sets up all three.

Outlook for Mac does not find the server settings by itself, so email is set up by hand. The wizard guides you through it, the same way as for Outlook on Windows.

> **Important: do not let Outlook sync this account to the Microsoft cloud.** After you choose **IMAP**, Outlook asks you to sign in for a better experience with the Microsoft cloud. Choose **Sync directly with IMAP** instead. Syncing to the Microsoft cloud means a copy of your email is kept in Microsoft's data centers, and Microsoft's servers sign in to this server with your app password.

1. On the device picker, click **Microsoft Outlook (Mac)**.
2. Enter a name for this Mac and click **Create app password and continue**.
3. **Copy the app password** at the top of the next page. It is shown only once; if you leave or refresh the page, revoke it in My App Passwords and start again.
4. **Email in Outlook, set up by hand:**
   1. In Outlook, go to **Outlook** > **Settings** > **Accounts** > **+** > **Add Account**.
   2. Enter your email address and click **Continue**.
   3. In **Choose the provider**, click **IMAP**.
   4. When Outlook asks you to sign in for a better experience with the Microsoft cloud, choose **Sync directly with IMAP**.
   5. On the server settings page, enter your email address as the IMAP and SMTP username, the app password as both passwords, and the server name from the wizard for **IMAP Incoming Server** (port 993) and **SMTP Outgoing Server** (port 465), with **Use SSL to connect** ticked for both. Click **Add Account**.
5. **Calendar:** in **Calendar** > **Settings** > **Accounts** > **+**, choose **Other CalDAV Account**, Account Type **Manual**, and enter your email address, the app password and the Server Address from the wizard. Click **Sign In**.
6. **Contacts:** in **Contacts** > **Settings** > **Accounts** > **+**, choose **Other Contacts Account**, Account Type **CardDAV**, and enter the same three values. Click **Sign In**.

## Setting up a Linux desktop

The wizard's Linux page is a settings reference card — server name, ports, encryption type — that works for any Linux mail or PIM client (Evolution, KMail, Geary, Claws, and so on). Mint an app password from *My App Passwords*, then plug the values shown on the wizard page into your client's account setup. For Thunderbird on Linux, use the dedicated Thunderbird walkthrough — it auto-discovers everything.

## Just using the webmail

If you don't want to set up any apps at all, pick **Web only** on the device picker. The wizard gives you a single button that opens webmail in your browser. **No app password is needed for webmail** — it uses your normal login. Webmail is fully responsive and works on phones and tablets too, so you can use it from anywhere with a browser.

## Sending from an alias

If your administrator has given you permission to send from another address, a
team address like `sales@yourdomain.tld` for example, that permission is set on
the server. Your mail app still has to be told the address exists before it will
offer it to you.

This catches nearly everybody out: the permission is granted, nothing appears to
change, and it looks like it did not work. It did. The app simply does not know
about it yet, because there is no way for the server to tell it.

If you were given **Send As** for another person's mailbox as their
delegate, the steps are the same: add their address as an alias. See
[Working in someone else's mailbox](mailbox-delegates.md) for where your
sent copy goes and how to reply from their address.

**In webmail (Nextcloud Mail)**

1. Open **Mail**, then the **settings gear** beside your account, or go to
   **Account settings**.
2. Find **Aliases** and click **Add alias**.
3. Enter the address, and the name you want on messages sent from it.
4. Compose a new message. The **From** field is now a dropdown.

**In Thunderbird**

1. **Account Settings**, select your account, then **Manage Identities** and **Add**.
2. Enter the alias address and the display name. Leave the outgoing server as it is.
3. The **From** dropdown appears in the compose window once there is more than one
   identity.

**In Apple Mail, Outlook and others**

Same idea, different menu. Look for a second email address, an alternate identity,
or an alias in the account's settings.

### If it is refused when you send

You will get a message like:

```
Sender address rejected: not owned by user you@yourdomain.tld
```

That means the address was added in your app but the permission has not been
granted on the server, or has been removed. Nothing you can change in the app will
fix it. Ask your administrator to grant Send As for that address.

The check is deliberate. It is what stops anyone sending mail as one of your
colleagues.

## What gets created behind the scenes

For the Apple path, the wizard mints a brand-new app password for that device and embeds it in the downloadable profile. You never see the password — it lives inside the profile, which iOS or macOS hands directly to the Mail, Calendar, and Contacts apps. The new app password also shows up as a row in *My App Passwords* under the label you chose.

For every other path, **you** create the app password manually in *My App Passwords* before plugging it into the device. Either way, the result is the same: one app password per device, identified by its label, listed in *My App Passwords*, and revocable in a single click.

## Removing a device's setup

To stop a device from being able to fetch mail, calendars, or contacts:

1. Open *My App Passwords* in the sidebar.
2. Find the row matching the device's label.
3. Click **Revoke** and confirm.

Within seconds, the device is locked out. Your other devices and your portal login are completely unaffected. If you want to re-add that device later, just run the setup wizard again with a fresh label.

## Common scenarios

**First-time phone setup.**
Pick the path for your phone (iPhone/iPad or Android). The wizard does everything in one go for Apple devices; for Android you'll create an app password first and then plug it into two apps.

**You got a new phone and want to move setup over.**
Run the wizard fresh for the new phone — pick a new label like *iPhone (new)*. Confirm mail, calendar, and contacts all work on the new device, then go to *My App Passwords* and revoke the old device's row. Old phone is now locked out; new phone keeps working.

**You want to add a tablet that uses the same mailbox.**
Run the wizard separately for the tablet, with its own label (*iPad*). One app password per device is the cleanest model.

**The QR code didn't scan.**
Try moving the phone closer or farther, or use better lighting. If it still won't scan, click the **Download profile** button instead. If you're not on the same device, you can save the file, then AirDrop or email it to the phone. The token still has to be used within 30 minutes either way.

**The 30-minute link expired before you got to install.**
Run the Apple wizard again — it'll generate a fresh profile and a fresh link. The old app password row will still be in *My App Passwords*; if you don't want it cluttering the list, revoke it.

## Frequently asked questions

**What is a configuration profile? Is it safe?**
A configuration profile is a small file that tells iOS or macOS exactly how to set up an account. The one Hermes generates only configures Mail, Calendar, and Contacts to talk to your mailbox — it doesn't install software, change settings outside of those three apps, or send anything outside your network. The profile is digitally signed by Hermes, so iOS will identify it as coming from your mail server rather than as an unknown profile.

**Why does iPhone ask for my passcode when I install the profile?**
That's iOS confirming that you — the person physically holding the phone — are the one installing it. It's an iOS protection that applies to every configuration profile, regardless of where it came from. The passcode you enter is your iPhone unlock code; Hermes never sees it.

**Can I set up Apple Mail without scanning the QR code?**
Yes. Click **Install on this device** instead of scanning. That downloads the `.mobileconfig` file directly. If you're already on the iPhone, iPad, or Mac you want to set up, that's the quickest path. The QR exists for the case where the wizard is open on your desktop and you need the profile on a different device.

**What if I lose my phone?**
Go to *My App Passwords*, find the lost device's row, and click **Revoke**. The lost phone is locked out within seconds. Your other devices and your main login are unaffected. When you get a new phone, run the setup wizard again for it.

**Do I have to redo this every time I get a new phone?**
Yes — each device gets its own app password tied to its own label, so a new phone needs a new run through the wizard. It only takes a minute or two for the Apple path.

**Why am I being asked for a "password" on the device when the profile is supposed to contain it?**
For the Apple path, the profile contains the password and the device shouldn't ask. If iOS does ask, it's usually safe to tap **Skip** — iOS will pull the password out of the profile automatically. If skip isn't offered, paste the password from the profile note. (For non-Apple devices, the password is the app password you just minted in *My App Passwords*.)

**I see two rows in My App Passwords for the same device. Why?**
You probably ran the wizard twice. Each run mints a fresh app password whether or not the old one is still working. The newest one is in use; you can safely revoke the older row once you've confirmed the device is happy.

**Can my administrator see the app password the wizard created?**
No. Even the system itself doesn't store the actual password — only a scrambled fingerprint of it, which is enough to check sign-ins but not enough to reveal the password. For the Apple path the plaintext lives only inside the signed profile file that gets handed to the device.

**My device says my password is wrong even though I just set it up.**
For non-Apple paths, the most common cause is a copy-paste mistake — a stray space or a missed character. Revoke that row in *My App Passwords*, mint a fresh one, and try again. For the Apple path, generate a fresh profile and reinstall — the old app password can be revoked afterward.

**Will setting up a new device disconnect my old ones?**
No. Each device has its own independent app password. Setting up a new one doesn't affect anything that's already working.

## Where to next

- *My App Passwords* — manage the per-device credentials created by this wizard, see when each device last connected, and revoke any device's access in one click.
- *Account Settings* — set up two-factor authentication, change your password, set a recovery email. Ideally done before setting up devices.
- *Vacation Auto-Reply* — set an out-of-office message that runs on the server, so it works whether or not your devices are online.
