#!/usr/bin/env bash
# Intrusion Prevention watches Link Guard links (#433): the linkguard jail is
# running, reads nginx's access log, matches only rejected /lg/ requests,
# blocks the web ports only, and a ban is enforced and recorded under jail
# 'linkguard'. Before v261214 only Link Guard's per-minute rate limit applied.
# Uses 192.0.2.12 (TEST-NET-1, never routed). Always unbans on exit.
source "$(dirname "$0")/../lib.sh"

IP=192.0.2.12
JAIL=linkguard
F2B="docker exec hermes_fail2ban"

docker ps --format '{{.Names}}' | grep -qx hermes_fail2ban || skip "hermes_fail2ban not running"

[[ "$(db "SELECT COUNT(*) FROM intrusion_prevention_jails WHERE jail_name='$JAIL'")" == "1" ]] \
    && pass "linkguard jail defined in the database" \
    || fail "linkguard jail missing from intrusion_prevention_jails"

status="$($F2B fail2ban-client status $JAIL 2>&1)"
if grep -q '/remotelogs/nginx/nginx/hermes_access.log' <<<"$status"; then
    pass "linkguard jail running and reading nginx's access log"
else
    fail "linkguard jail not running (jail.local not regenerated, or the nginx log mount is missing)"
    done_check
fi

# Filter: sample lines, 3 rejected /lg/ requests and 4 that must not count.
samples='203.0.113.10 - - [20/Dec/2026:10:00:01 -0500] "GET /lg/v2/AbCdEf123 HTTP/1.1" 400 1834 "-" "Mozilla/5.0"
203.0.113.12 - - [20/Dec/2026:10:00:04 -0500] "GET /lg/nothing/here HTTP/1.1" 404 9 "-" "scanner"
203.0.113.13 - - [20/Dec/2026:10:00:05 -0500] "HEAD /lg/v2/zz HTTP/1.1" 429 0 "-" "bot"
198.51.100.1 - - [20/Dec/2026:10:00:07 -0500] "GET /lg/v2/GoodLink HTTP/1.1" 302 0 "-" "Mozilla/5.0"
198.51.100.3 - - [20/Dec/2026:10:00:09 -0500] "GET /admin/2/index.cfm HTTP/1.1" 400 10 "-" "Mozilla/5.0"
198.51.100.5 - - [20/Dec/2026:10:00:11 -0500] "GET /x?r=/lg/v2/a HTTP/1.1" 400 10 "-" "\"GET /lg/a HTTP/1.1\" 400 "
198.51.100.6 - - [20/Dec/2026:10:00:12 -0500] "GET /lg/v2/abc HTTP/1.1" 4000 10 "-" "odd"'
regex_out="$(docker exec -i hermes_fail2ban sh -c 'cat > /tmp/lg-sample.log && fail2ban-regex /tmp/lg-sample.log /config/fail2ban/filter.d/hermes-linkguard.conf; rm -f /tmp/lg-sample.log' <<<"$samples" 2>&1)"
grep -q 'Lines: 7 lines, 0 ignored, 3 matched, 4 missed' <<<"$regex_out" \
    && pass "filter matches the 3 rejected /lg/ requests and none of the other 4 lines" \
    || fail "filter result unexpected: $(grep '^Lines:' <<<"$regex_out")"

backend="$($F2B sed -n 's/^iptables *= *//p' /config/fail2ban/action.d/hermes-iptables-$JAIL.local 2>/dev/null | tr -d '\r')"
[[ -n "$backend" ]] || { fail "no iptables backend chosen (hermes-iptables-$JAIL.local missing)"; done_check; }

trap '$F2B fail2ban-client set $JAIL unbanip $IP >/dev/null 2>&1' EXIT
$F2B fail2ban-client set $JAIL unbanip $IP >/dev/null 2>&1   # clean start

rule_present() { $F2B "$backend" -L "f2b-$JAIL" -n 2>/dev/null | grep -q "$IP"; }
row_count()    { db "SELECT COUNT(*) FROM fail2ban_ips WHERE ip='$IP' AND jail='$JAIL'"; }
row_present()  { [[ "$(row_count)" == "1" ]]; }
row_absent()   { [[ "$(row_count)" == "0" ]]; }

$F2B fail2ban-client set $JAIL banip $IP >/dev/null 2>&1

wait_for 15 rule_present \
    && pass "ban: $IP rejected in f2b-$JAIL" \
    || fail "ban: no rule for $IP in f2b-$JAIL"

# Web ports only: the jump into f2b-linkguard is limited to 80 and 443.
# fail2ban creates the chain and this jump at the jail's first ban, so this
# is checked after the test ban.
jump="$($F2B "$backend" -S DOCKER-USER 2>/dev/null | grep -- "-j f2b-$JAIL")"
if grep -q -- '--dports 80,443' <<<"$jump"; then
    pass "ban applies to the web ports only (80,443)"
else
    fail "f2b-$JAIL jump is not limited to 80,443: ${jump:-no jump rule}"
fi

check_db=0
if [[ "$(db "SELECT setting_value FROM intrusion_prevention_settings WHERE setting_name='enabled'")" == "1" ]]; then
    check_db=1
    wait_for 15 row_present \
        && pass "ban: $IP recorded under jail '$JAIL'" \
        || fail "ban: $IP not recorded under jail '$JAIL' (see config/fail2ban/scripts/api-notify.log)"
    [[ "$(db "SELECT ban_source FROM fail2ban_ips WHERE ip='$IP' AND jail='$JAIL' LIMIT 1")" == "LINKGUARD" ]] \
        && pass "ban: recorded with source LINKGUARD" \
        || fail "ban: source is not LINKGUARD"
else
    echo "  NOTE  Intrusion Prevention disabled in settings; database recording not checked"
fi

$F2B fail2ban-client set $JAIL unbanip $IP >/dev/null 2>&1
trap - EXIT

wait_for 15 bash -c "! docker exec hermes_fail2ban $backend -L f2b-$JAIL -n 2>/dev/null | grep -q '$IP'" \
    && pass "unban: rule for $IP removed" \
    || fail "unban: rule for $IP still present"

if (( check_db )); then
    wait_for 15 row_absent \
        && pass "unban: $IP removed from fail2ban_ips" \
        || fail "unban: $IP still in fail2ban_ips"
fi

done_check
