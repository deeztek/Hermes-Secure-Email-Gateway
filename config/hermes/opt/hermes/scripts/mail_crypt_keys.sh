#!/usr/bin/env bash
# Key pair for Dovecot mail encryption at rest (mail_crypt). (#413)
#
#   mail_crypt_keys.sh generate <keydir> <curve>   make a pair if there is none
#   mail_crypt_keys.sh repair   <keydir>           never makes a new key
#
# Both modes first put an existing key in order:
#   - a private key in the old "EC PRIVATE KEY" form is rewritten as PKCS#8.
#     Dovecot 2.4 cannot read the old form. It is the same key, and the
#     original file is kept beside it as ecprivkey.pem.ec-format.
#   - a missing or empty public key is derived from the private key.
# An existing private key is never replaced by a different one: mail encrypted
# with it would become unreadable.
#
# Used by the admin console (inside hermes_commandbox) and by the upgrade (on
# the Docker host). Files are written in place, not replaced, because Dovecot
# has them bind-mounted one by one and would keep seeing the old file.
#
# Last line of output: RESULT=generated|repaired|ok|none, or RESULT=error with
# the reason on the line before. Key contents are never printed.

set -uo pipefail
umask 077

MODE="${1:-}"
KEY_DIR="${2:-}"
CURVE="${3:-}"

die() { echo "$*"; echo "RESULT=error"; exit 1; }

case "$MODE" in generate|repair) ;; *) die "Unknown mode." ;; esac
[[ -n "$KEY_DIR" && -d "$KEY_DIR" ]] || die "Key folder not found."
if [[ "$MODE" == "generate" ]]; then
    case "$CURVE" in prime256v1|secp384r1|secp521r1) ;; *) die "Unsupported curve." ;; esac
fi

PRIV="${KEY_DIR}/ecprivkey.pem"
PUB="${KEY_DIR}/ecpubkey.pem"
for f in "$PRIV" "$PUB"; do
    [[ -d "$f" ]] && die "$f is a folder, not a file. Remove it on the Docker host and restart the containers."
done

TMP="$(mktemp -d)" || die "Could not create a temporary folder."
trap 'rm -f "${TMP:?}/priv" "${TMP:?}/pub" "${TMP:?}/pub_now"; rmdir "${TMP:?}"' EXIT

result=ok
if [[ ! -s "$PRIV" ]]; then
    [[ -s "$PUB" ]] && die "There is a public key but no private key in ${KEY_DIR}. Restore ecprivkey.pem from a backup."
    if [[ "$MODE" == "repair" ]]; then
        echo "RESULT=none"
        exit 0
    fi
    openssl genpkey -algorithm EC -pkeyopt "ec_paramgen_curve:${CURVE}" \
        -pkeyopt ec_param_enc:named_curve -out "$TMP/priv" 2>/dev/null || die "OpenSSL could not generate the private key."
    result=generated
else
    openssl pkey -in "$PRIV" -passin pass: -out "$TMP/priv" 2>/dev/null \
        || die "The private key in ${KEY_DIR} is not a key OpenSSL can read. It was left alone."
    grep -q 'BEGIN PRIVATE KEY' "$PRIV" || result=repaired
fi

openssl pkey -in "$TMP/priv" -pubout -out "$TMP/pub" 2>/dev/null || die "OpenSSL could not derive the public key."
grep -q 'BEGIN PRIVATE KEY' "$TMP/priv" || die "Unexpected private key format."
grep -q 'BEGIN PUBLIC KEY' "$TMP/pub" || die "Unexpected public key format."

if [[ -s "$PUB" ]]; then
    openssl pkey -pubin -in "$PUB" -out "$TMP/pub_now" 2>/dev/null && cmp -s "$TMP/pub" "$TMP/pub_now" \
        || die "The public and private key in ${KEY_DIR} do not belong together. Both were left alone."
    if [[ "$result" == "ok" ]]; then
        echo "RESULT=ok"
        exit 0
    fi
elif [[ "$result" == "ok" ]]; then
    result=repaired
fi

if [[ "$result" == "generated" ]] || ! grep -q 'BEGIN PRIVATE KEY' "$PRIV"; then
    if [[ -s "$PRIV" && ! -e "${PRIV}.ec-format" ]]; then
        cp -p "$PRIV" "${PRIV}.ec-format" || die "Could not keep a copy of the private key. Nothing was changed."
    fi
    cat "$TMP/priv" > "$PRIV" || die "Could not write the private key."
fi
[[ -s "$PUB" ]] || cat "$TMP/pub" > "$PUB" || die "Could not write the public key."
chmod 600 "$PRIV" && chmod 644 "$PUB" || die "Could not set the key file permissions."
echo "RESULT=${result}"
