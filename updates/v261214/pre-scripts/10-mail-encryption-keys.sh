#!/usr/bin/env bash
# FRESH-INSTALL: n/a  install_hermes_docker.sh creates the placeholders
#
# v261214 -- one location for the mailbox encryption keys (#413).
#
# Dovecot used to read them from /opt/hermes/keys on the Docker host, while the
# admin console, the backup and the restore use config/hermes/opt/hermes/keys
# in the install folder. Dovecot now reads the install folder too. Runs before
# the containers are recreated, because the two files must exist by then.
#
#   host key, none in the install folder   copied into the install folder
#   both, the same key                     nothing to do
#   both, different keys                   the host key is used, since it is the
#                                          one Dovecot had; the other pair is
#                                          kept beside it as *.pre-v261214
#   no key anywhere                        empty placeholder files
#
# Nothing under /opt/hermes is changed here: the running Dovecot still has it
# mounted. scripts/10-remove-old-host-folder.sh cleans up afterwards. Idempotent.

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
if [[ -z "${HERMES_ROOT:-}" ]]; then
    HERMES_ROOT="$SCRIPT_DIR"
    while [[ "$HERMES_ROOT" != "/" ]]; do
        [[ -f "$HERMES_ROOT/docker-compose.yml" ]] && break
        HERMES_ROOT="$(dirname "$HERMES_ROOT")"
    done
    if [[ "$HERMES_ROOT" == "/" ]]; then
        echo "  Could not locate docker-compose.yml walking up from $SCRIPT_DIR." >&2
        exit 1
    fi
fi

HOST_KEYS="${HERMES_LEGACY_KEY_DIR:-/opt/hermes/keys}"   # overridden by the tests only
KEY_DIR="${HERMES_ROOT}/config/hermes/opt/hermes/keys"
KEY_TOOL="${HERMES_ROOT}/config/hermes/opt/hermes/scripts/mail_crypt_keys.sh"
umask 077
mkdir -p "$KEY_DIR"

has_key() { [[ -f "$1" ]] && grep -q -- '-----BEGIN .*PRIVATE KEY-----' "$1"; }
fingerprint() { openssl pkey -in "$1" -passin pass: -pubout 2>/dev/null | sha256sum; }

for f in ecprivkey.pem ecpubkey.pem; do
    if [[ -d "$KEY_DIR/$f" ]]; then rmdir "${KEY_DIR:?}/${f:?}"; fi
done

if has_key "$HOST_KEYS/ecprivkey.pem" && [[ ! "$HOST_KEYS" -ef "$KEY_DIR" ]]; then
    if ! openssl pkey -in "$HOST_KEYS/ecprivkey.pem" -passin pass: -noout 2>/dev/null; then
        echo "  $HOST_KEYS/ecprivkey.pem is not a private key OpenSSL can read. Nothing was changed." >&2
        exit 1
    fi
    copy=1
    if [[ -s "$KEY_DIR/ecprivkey.pem" ]]; then
        if [[ "$(fingerprint "$HOST_KEYS/ecprivkey.pem")" == "$(fingerprint "$KEY_DIR/ecprivkey.pem")" ]]; then
            copy=0
        elif [[ -e "$KEY_DIR/ecprivkey.pem.pre-v261214" ]]; then
            echo "  $KEY_DIR/ecprivkey.pem.pre-v261214 already exists and the keys still differ. Nothing was changed." >&2
            exit 1
        else
            for f in ecprivkey.pem ecpubkey.pem; do
                if [[ -s "$KEY_DIR/$f" ]]; then cp -p "$KEY_DIR/$f" "$KEY_DIR/$f.pre-v261214"; fi
            done
            echo "  Two different mailbox encryption keys found. Using the one from $HOST_KEYS,"
            echo "  which Dovecot had. The other is kept as $KEY_DIR/ecprivkey.pem.pre-v261214."
        fi
    fi
    if (( copy )); then
        cat "$HOST_KEYS/ecprivkey.pem" > "$KEY_DIR/ecprivkey.pem"
        : > "$KEY_DIR/ecpubkey.pem"    # derived from the private key below
        echo "  Mailbox encryption key copied from $HOST_KEYS to $KEY_DIR."
    fi
fi

# Same key, in the form Dovecot 2.4 can read, with a matching public key.
out="$(bash "$KEY_TOOL" repair "$KEY_DIR")" || { echo "  Mailbox encryption keys: $(head -1 <<< "$out")" >&2; exit 1; }
case "${out##*RESULT=}" in
    repaired) echo "  Mailbox encryption key is in place, in the form Dovecot reads (same key)." ;;
    ok)       echo "  Mailbox encryption key is in place." ;;
    *)        echo "  No mailbox encryption key on this install (encryption was never enabled)." ;;
esac

for f in ecprivkey.pem ecpubkey.pem; do
    if [[ ! -e "$KEY_DIR/$f" ]]; then : > "$KEY_DIR/$f"; fi
done
chmod 600 "$KEY_DIR/ecprivkey.pem"
chmod 644 "$KEY_DIR/ecpubkey.pem"
