#!/usr/bin/env bash
# #425: Postfix no longer runs MariaDB out of connections.
#   - MariaDB allows 300 connections (live and in the image's custom.cnf)
#   - Postfix reads every MySQL table through proxymap (proxy:mysql:)
#   - no stale inet:127.0.0.1:54321 OpenDMARC milter
#   - the DB health check has settled on one login method
# Read-only.
source "$(dirname "$0")/../lib.sh"

for c in hermes_db_server hermes_postfix_dkim; do
    docker ps --format '{{.Names}}' | grep -qx "$c" || skip "$c is not running"
done

live="$(db "SELECT @@GLOBAL.max_connections")"
[[ -n "$live" && "$live" -ge 300 ]] && pass "MariaDB max_connections is $live" \
    || fail "MariaDB max_connections is ${live:-unknown} (expected 300 or more)"
cnf="$(docker exec hermes_db_server sh -c "sed -n -E 's/^[[:space:]]*max_connections[[:space:]]*=[[:space:]]*([0-9]+)[[:space:]]*$/\1/p' /config/custom.cnf" 2>/dev/null | head -1)"
[[ "$cnf" != "100" ]] && pass "custom.cnf max_connections is ${cnf:-not set} (survives a restart)" \
    || fail "custom.cnf still sets max_connections = 100; a restart drops the limit back"

bare="$(docker exec hermes_postfix_dkim sh -c "grep -vE '^[[:space:]]*#' /etc/postfix/main.cf | grep -cE '(^|[ ,=])mysql:/etc/postfix'")"
proxied="$(docker exec hermes_postfix_dkim sh -c "grep -vE '^[[:space:]]*#' /etc/postfix/main.cf | grep -oE 'proxy:mysql:[^ ,]+' | wc -l")"
[[ "$bare" == 0 && "$proxied" -gt 0 ]] && pass "Postfix reads $proxied MySQL table references through proxymap" \
    || fail "main.cf has $bare MySQL tables not going through proxymap"

milters="$(docker exec hermes_postfix_dkim postconf -h smtpd_milters non_smtpd_milters 2>/dev/null)"
grep -q '127\.0\.0\.1:54321' <<< "$milters" && fail "main.cf still lists the stale inet:127.0.0.1:54321 milter" \
    || pass "no stale 127.0.0.1:54321 milter"
n="$(db "SELECT COUNT(*) FROM parameters WHERE parameter='inet:127.0.0.1:54321'")"
[[ "$n" == 0 ]] && pass "no stale 127.0.0.1:54321 row in parameters" \
    || fail "parameters still has $n stale inet:127.0.0.1:54321 row(s)"

mode="$(docker exec hermes_db_server cat /tmp/.hermes_hc_auth 2>/dev/null)"
[[ "$mode" == sock || "$mode" == pw ]] && pass "DB health check logs in by ${mode/pw/password}" \
    || fail "DB health check has not settled on a login method (cache: ${mode:-none})"
done_check
