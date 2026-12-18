#!/usr/bin/env bash
# hermes_syslog (#432): running; container output, log files and masking reach
# the System Logs database. Adds one test line to the nginx error log and two
# rows to the table, and deletes the rows again.
source "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"

[[ "$(docker inspect -f '{{.State.Running}}' hermes_syslog 2>/dev/null)" == true ]] \
    || { fail "hermes_syslog is not running"; done_check; }
pass "hermes_syslog is running"
[[ -n "$(db 'SELECT 1')" ]] || skip "no database access"

n=0
for c in hermes_linkguard hermes_body_milter hermes_ciphermail hermes_unbound hermes_db_server hermes_ofelia hermes_commandbox hermes_fail2ban; do
    [[ "$(docker inspect -f '{{.HostConfig.LogConfig.Type}}' "$c" 2>/dev/null)" == syslog ]] && n=$((n + 1))
done
[[ $n == 8 ]] && pass "the 8 containers send their output to hermes_syslog" \
    || fail "$n of 8 containers use the syslog logging driver (run docker compose up -d)"
docker logs --tail 1 hermes_ofelia >/dev/null 2>&1 \
    && pass "docker logs still works with the syslog driver" || fail "docker logs fails for hermes_ofelia"

mark="hermes-test-432-$$-$(date +%s)"
# Container-output route, with a token that must be masked
docker exec hermes_syslog bash -c \
    "echo '<14>$(date '+%b %e %H:%M:%S') test hermes-test: $mark GET /lg/?t=SECRETabc123def456 HTTP/1.1' > /dev/udp/127.0.0.1/514"
# File route
docker exec hermes_nginx sh -c "echo '$(date '+%Y/%m/%d %H:%M:%S') [notice] $mark file route test' >> /var/log/nginx/hermes_error.log"

found=""
for _ in $(seq 20); do
    found=$(db "SELECT COUNT(*) FROM Syslog.SystemEvents WHERE Message LIKE '%$mark%'")
    [[ "$found" == 2 ]] && break
    read -t 1 </dev/zero 2>/dev/null || true
done
[[ "$(db "SELECT COUNT(*) FROM Syslog.SystemEvents WHERE SysLogTag LIKE 'hermes-test%' AND Message LIKE '%$mark%'")" == 1 ]] \
    && pass "container output is stored" || fail "a line sent to hermes_syslog was not stored"
[[ "$(db "SELECT COUNT(*) FROM Syslog.SystemEvents WHERE SysLogTag = 'nginx:' AND Message LIKE '%$mark file route%'")" == 1 ]] \
    && pass "log file lines are stored" || fail "a line added to the nginx error log was not stored"
msg=$(db "SELECT Message FROM Syslog.SystemEvents WHERE Message LIKE '%$mark GET%' LIMIT 1")
[[ "$msg" == *"t=****f456"* && "$msg" != *SECRETabc* ]] \
    && pass "tokens in addresses are masked" || fail "token not masked: $msg"
db "DELETE FROM Syslog.SystemEvents WHERE Message LIKE '%$mark%'" >/dev/null
done_check
