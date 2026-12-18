#!/usr/bin/env bash
# System Logs table (#184): InnoDB, utf8mb4, both indexes; a line with
# characters outside Latin-1 is stored; old rows are deleted in batches; the
# page searches the message text on the server.
source "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"

t() { db "SELECT $1 FROM information_schema.TABLES WHERE TABLE_SCHEMA = 'Syslog' AND TABLE_NAME = 'SystemEvents'"; }
[[ -n "$(t ENGINE)" ]] || skip "no database access or no Syslog.SystemEvents table"

[[ "$(t ENGINE)" == InnoDB ]] && pass "SystemEvents is InnoDB" \
    || fail "SystemEvents is $(t ENGINE); run updates/v261214/scripts/20-syslog-table.sh"
[[ "$(t TABLE_COLLATION)" == utf8mb4* ]] && pass "SystemEvents is utf8mb4" \
    || fail "SystemEvents collation is $(t TABLE_COLLATION)"
n=$(db "SELECT COUNT(DISTINCT INDEX_NAME) FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = 'Syslog' AND TABLE_NAME = 'SystemEvents' AND INDEX_NAME IN ('idx_systemevents_receivedat','idx_systemevents_tag_receivedat')")
[[ "$n" == 2 ]] && pass "both indexes exist" || fail "$n of 2 indexes exist"

# Insert and remove one row with a check mark, as rsyslog would write it
mark="hermes-test-184-$$-$(date +%s)"
db "INSERT INTO Syslog.SystemEvents (ReceivedAt, Message, SysLogTag) VALUES (NOW(), CONCAT('$mark ', CONVERT(0xE29C93 USING utf8mb4)), 'hermes-test:')" >/dev/null
[[ "$(db "SELECT HEX(SUBSTRING_INDEX(Message, ' ', -1)) FROM Syslog.SystemEvents WHERE Message LIKE '$mark %' LIMIT 1")" == E29C93 ]] \
    && pass "a line with a non-Latin-1 character is stored" || fail "a non-Latin-1 character was not stored"
db "DELETE FROM Syslog.SystemEvents WHERE Message LIKE '$mark%'" >/dev/null

docker exec hermes_commandbox grep -q 'LIMIT 10000' /var/www/html/schedule/message_cleanup.cfm \
    && pass "old System Logs rows are deleted in batches" || fail "message_cleanup.cfm still deletes in one statement"
docker exec hermes_commandbox grep -q 'name="q"' /var/www/html/admin/2/view_system_logs.cfm \
    && pass "the System Logs page has the search field" || fail "the System Logs page has no search field"
done_check
