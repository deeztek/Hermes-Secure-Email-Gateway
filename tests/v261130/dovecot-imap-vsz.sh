#!/usr/bin/env bash
# IMAP processes may map index caches larger than the 256M default:
# the live Dovecot config gives service imap a 1G vsz_limit. Read-only.
source "$(dirname "$0")/../lib.sh"

docker ps --format '{{.Names}}' | grep -qx hermes_dovecot || skip "hermes_dovecot is not running"

got="$(docker exec hermes_dovecot doveconf -h service/imap/vsz_limit 2>&1)"
[[ "$got" == "1G" || "$got" == "1 G" || "$got" == "1024M" || "$got" == "1024 M" ]] \
    && pass "Dovecot service imap vsz_limit is 1G" \
    || fail "Dovecot service imap vsz_limit is '${got:-unset}' (expected 1G; regenerate dovecot.conf)"

done_check
