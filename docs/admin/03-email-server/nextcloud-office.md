# Nextcloud Office

> **Important: licensing.** By default Nextcloud Office runs **Collabora
> Online Development Edition (CODE)**, Collabora's free edition, which is
> **not intended for production use**. The Collabora licence is yours, not
> Hermes SEG's: Hermes SEG does not ship, rebuild or support Collabora. For
> production use, buy a [Collabora subscription](https://www.collaboraoffice.com/)
> and point Hermes at the image Collabora gives you (see
> [Use a Collabora subscription build](#use-a-collabora-subscription-build)).

Nextcloud Office lets users open and edit documents, spreadsheets and
presentations in the browser, from Nextcloud Files. It runs on Collabora
Online, in a `hermes_collabora` container next to Nextcloud. It is available
on Community and Pro, and it is **off** by default.

Documents stay in Nextcloud. Collabora keeps no copies, so turning Office off
loses no files.

## Before you turn it on

| Item | What to know |
|---|---|
| Licence | See **Important: licensing** above. Hermes uses Collabora's own image, `collabora/code`, and does not rebuild or redistribute it. |
| Memory | About 500 MB idle. Plan for 1 to 2 GB more under use, since each open document adds memory. |
| Download | The first start downloads the Collabora image, about 1 GB. |
| Console certificate | Collabora connects back to Nextcloud on the console host and checks its certificate. The console must use a valid certificate, such as Let's Encrypt. |
| Host | The Linux kernel must have Landlock enabled (Ubuntu 22.04 and 24.04 do). Collabora runs with no privileges and uses Landlock to keep each document separate. |
| Address | Office is served on the console host, at the same address as webmail. It adds the paths `/browser`, `/hosting/discovery`, `/hosting/capabilities` and `/cool/`. |

## Turn Office on

The install folder is the folder Hermes was installed in, for example
`/opt/Hermes-Secure-Email-Gateway`.

1. SSH into the Docker host and go to the Hermes install folder.
2. Run:

   ```bash
   sudo ./scripts/office.sh enable
   ```

3. Read the licence notice and type `accept`, then confirm with `y`. The
   `-y` option does not skip the notice. For an unattended run, add
   `--accept-code-licence`.
4. Wait for **Done**. The script:
   - turns on the `office` profile in `.env`
   - starts `hermes_collabora`
   - adds the Office paths to nginx
   - installs and sets up the Nextcloud Office app (`richdocuments`)
5. In Nextcloud Files, click a document, or click **New** and choose **New document**, to check it opens.

Run `sudo ./scripts/office.sh` with no option for a menu.

## Check the state

```bash
sudo ./scripts/office.sh status
```

| Line | Expected when on |
|---|---|
| Turned on in .env | yes |
| Collabora container | running, with the image tag |
| Edition | `CODE (not intended for production use)` when the image is `collabora/code`; absent for a subscription image |
| nginx Office paths | present |
| Nextcloud Office app | enabled |
| public_wopi_url | `https://<console host>` |
| Discovery via nginx | HTTP 200 |
| Admin console via nginx | HTTP 403 |

## After changing the console host

Collabora only accepts documents from the console host it was set up for.
After you change the console host in **Console Settings**, run:

```bash
sudo ./scripts/office.sh reconfigure
```

## Turn Office off

```bash
sudo ./scripts/office.sh disable
```

This disables the Nextcloud Office app, removes the Office paths from nginx,
removes the `hermes_collabora` container and turns off the `office` profile.
Documents stay in Nextcloud and open again when Office is turned back on.

## Upgrades

When Office is on, `scripts/system_update_docker.sh` pulls the Collabora image
pinned for the release and runs `office.sh reconfigure`, which also turns the
Office app back on if a Nextcloud upgrade turned it off. If that step fails,
the upgrade continues, because mail does not depend on Office. Fix the problem,
then run `sudo ./scripts/office.sh reconfigure`.

With CODE, each Hermes release pins a tested `collabora/code` tag.

## Use a Collabora subscription build

1. Get the image name and tag from Collabora with your subscription. If the
   image is in a private registry, log in to it on the Docker host with
   `docker login` as Collabora describes.
2. In `.env` in the Hermes install folder, set:

   ```bash
   COLLABORAIMAGE=<image name from Collabora>
   COLLABORAVERSION=<tag from Collabora>
   ```

3. Run `sudo ./scripts/office.sh reconfigure`.
4. Run `sudo ./scripts/office.sh status`. The **Edition** line no longer shows CODE.

Hermes upgrades keep these settings. Raise `COLLABORAVERSION` yourself when
Collabora releases updates.

## Shared templates

New blank documents use the Office app's built-in empty templates. To give all
users your own templates, such as a letterhead, upload them in Nextcloud under
**Administration settings**, **Office**, **Global templates**. You need the
Nextcloud admin login for this (see **Nextcloud Maintenance Mode** in
[Email Server Settings](settings.md)).

## Security

- Collabora runs with no Linux capabilities, `no-new-privileges` and no host ports. Only nginx reaches it.
- Collabora's admin console (`/browser/dist/admin`, `/cool/adminws`) and its metrics page (`/cool/getMetrics`) are refused from outside with HTTP 403.
- Collabora opens a document only for the console host it was set up for, using an access token Nextcloud issues for that session. The Office paths are not behind the Hermes sign-in page, because Nextcloud already checked the user.
- Nextcloud accepts Office (WOPI) requests only from the Hermes container network.

## Troubleshooting

| Problem | Check |
|---|---|
| Document shows a blank page or "Failed to load" | `sudo ./scripts/office.sh status`. Discovery must be HTTP 200 and `public_wopi_url` must be the console address. |
| "Unauthorized WOPI host" | The console host changed. Run `sudo ./scripts/office.sh reconfigure`. |
| Collabora does not start | `docker logs hermes_collabora` |
| Collabora cannot reach Nextcloud | The console certificate must be valid, and the Docker host must accept connections to its own address on port 443. |
