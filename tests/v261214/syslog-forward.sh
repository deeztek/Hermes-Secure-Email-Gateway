#!/usr/bin/env bash
# Mail log via hermes_syslog and Remote Syslog (#435): the four mail-side
# containers send to hermes_syslog over TCP with no database login in their
# config, a mail log line reaches the System Logs database, and the remote
# syslog config (if any) passes rsyslog's check. Adds one row and deletes it.
source "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"

[[ "$(docker inspect -f '{{.State.Running}}' hermes_syslog 2>/dev/null)" == true ]] \
    || { fail "hermes_syslog is not running"; done_check; }

for c in hermes_postfix_dkim hermes_mail_filter hermes_dmarc hermes_ldap; do
    conf=$(docker exec "$c" cat /etc/rsyslog.d/mysql.conf 2>/dev/null)
    if [[ "$conf" == *'target="hermes_syslog"'* && "$conf" != *ommysql* ]]; then
        pass "$c sends its log to hermes_syslog"
    else
        fail "$c: /etc/rsyslog.d/mysql.conf does not forward to hermes_syslog (re-run updates/v261214/pre-scripts/20-mail-log-via-hermes-syslog.sh)"
    fi
done

docker exec hermes_syslog bash -c 'rsyslogd -N1 -f /etc/rsyslog-hermes/rsyslog.conf >/dev/null 2>&1' \
    && pass "hermes_syslog config (with forward.conf, if set up) passes rsyslog's check" \
    || fail "hermes_syslog config fails rsyslogd -N1"
if docker exec hermes_syslog grep -q omfwd /etc/rsyslog-hermes/forward.conf 2>/dev/null; then
    pass "remote syslog forwarding is on"
else
    pass "remote syslog forwarding is off"
fi

[[ -n "$(db 'SELECT 1')" ]] || skip "no database access"
mark="hermes-test-435-$$-$(date +%s)"
docker exec hermes_postfix_dkim logger -p mail.info -t hermes-test "$mark mail route"
found=""
for _ in $(seq 20); do
    found=$(db "SELECT COUNT(*) FROM Syslog.SystemEvents WHERE Message LIKE '%$mark%'")
    [[ "$found" == 1 ]] && break
    read -t 1 </dev/zero 2>/dev/null || true
done
[[ "$found" == 1 ]] && pass "a Postfix container mail log line is stored via hermes_syslog" \
    || fail "a mail log line from hermes_postfix_dkim was not stored"
db "DELETE FROM Syslog.SystemEvents WHERE Message LIKE '%$mark%'" >/dev/null
done_check
