#!/usr/bin/env bash
# FRESH-INSTALL: n/a  the installer no longer creates /opt/hermes on the host
#
# v261214 -- remove the unused /opt/hermes folder on the Docker host (#413).
#
# Older releases mounted single files from it into Dovecot, so the installer
# left empty key files there and Docker left empty creds folders. Nothing uses
# it now. Runs after the containers were recreated with the new mounts.
#
# Removes empty files and empty folders with those exact names only. Anything
# else, such as a real key, is left alone and reported. Never fails the
# upgrade. Idempotent.

set -uo pipefail

OLD="${HERMES_OLD_HOST_DIR:-/opt/hermes}"   # overridden by the tests only
[[ -d "$OLD" ]] || { echo "  No old $OLD folder on this host."; exit 0; }
[[ -f "$OLD/docker-compose.yml" ]] && { echo "  Hermes is installed in $OLD; left alone."; exit 0; }

# With --skip-compose the old container, and its mounts, can still be there.
if ! mounts="$(docker ps -aq | xargs -r docker inspect --format '{{range .Mounts}}{{println .Source}}{{end}}')"; then
    echo "  Could not list container mounts; $OLD left alone."
    exit 0
fi
if grep -qE "^${OLD}(/|$)" <<< "$mounts"; then
    echo "  A container still mounts files from $OLD; left alone."
    exit 0
fi

for f in keys/ecprivkey.pem keys/ecpubkey.pem creds/hermes_username creds/hermes_password; do
    p="${OLD:?}/${f:?}"
    if [[ -L "$p" ]]; then continue
    elif [[ -d "$p" ]]; then rmdir "${p:?}" 2>/dev/null
    elif [[ -f "$p" && ! -s "$p" ]]; then rm -f "${p:?}"
    fi
done
for d in keys creds; do
    if [[ -d "$OLD/$d" ]]; then rmdir "${OLD:?}/${d:?}" 2>/dev/null; fi
done
rmdir "${OLD:?}" 2>/dev/null

if [[ -d "$OLD" ]]; then
    echo "  $OLD is no longer used by Hermes but is not empty, so it was kept:"
    find "$OLD" -type f | sed 's/^/    /'
    if [[ -s "$OLD/keys/ecprivkey.pem" ]]; then
        echo "  The mailbox encryption key is now in config/hermes/opt/hermes/keys/ in the"
        echo "  install folder. Remove the old copy once encrypted mail opens normally."
    fi
else
    echo "  Removed the unused $OLD folder."
fi
exit 0
