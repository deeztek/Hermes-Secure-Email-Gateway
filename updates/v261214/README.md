# Hermes SEG v261214

## Synopsis

In progress. Mailbox encryption at rest works on every install, and webmail
background jobs have enough memory for large mailboxes.

## Bug fixes

- **Turning on mailbox encryption at rest stopped mail delivery to
  mailboxes.** The console wrote the key pair to one folder and Dovecot read
  another, and the private key was in a form Dovecot 2.4 cannot read. The
  keys now have one location, `config/hermes/opt/hermes/keys/` in the install
  folder, which the Hermes system backup already includes. If the keys cannot
  be created, encryption stays off and the page shows why. Restoring a backup
  no longer risks replacing the key of mail that is already encrypted: the
  previous key is kept. (#413)
- **Nextcloud background jobs could run out of memory** with a large mailbox,
  which left its folders empty in webmail. The PHP memory limit is now 1 GB
  (was 512 MB). To use another value, set `NC_PHP_MEMORY_LIMIT` in `.env` and
  run `docker compose up -d`. (#429)

## Upgrading

Back up first, then run the standard upgrade:

```bash
sudo ./scripts/system_update_docker.sh v261214
```

What changes after the upgrade:

- If mailbox encryption was ever enabled, the upgrade moves the key to the new
  location and converts it to the form Dovecot reads. It is the same key, so
  mail that is already encrypted stays readable. The originals are kept.
- The `/opt/hermes` folder on the Docker host is no longer used. The upgrade
  removes it when it holds only empty files and folders. Anything else in it,
  such as a key, is kept and listed in the upgrade output.
