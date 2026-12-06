#!/usr/bin/env bash
# #424: the System mailbox rule "Move spam to Spam folder" has its condition
# (X-Spam-Flag is "YES")
# and action in sieve_rule_conditions / sieve_rule_actions (the only place the
# UI and generator read), and the live global Sieve script contains it.
# Read-only.
source "$(dirname "$0")/../lib.sh"

docker ps --format '{{.Names}}' | grep -qx hermes_db_server || skip "hermes_db_server is not running"

rid="$(db "SELECT id FROM sieve_rules WHERE is_system=1 AND scope='global' AND rule_name='Move spam to Spam folder' LIMIT 1")"
[[ -n "$rid" ]] || { fail "System rule 'Move spam to Spam folder' not found"; done_check; }

n="$(db "SELECT COUNT(*) FROM sieve_rule_conditions WHERE rule_id=$rid AND condition_field='header' AND condition_type='is' AND condition_value='X-Spam-Flag: YES'")"
[[ "$n" == 1 ]] && pass "System rule has its X-Spam-Flag condition" \
    || fail "System rule condition rows: ${n:-none} (expected 1)"
n="$(db "SELECT COUNT(*) FROM sieve_rule_actions WHERE rule_id=$rid AND action_type='fileinto' AND action_value='Spam'")"
[[ "$n" == 1 ]] && pass "System rule has its fileinto Spam action" \
    || fail "System rule action rows: ${n:-none} (expected 1)"

enabled="$(db "SELECT enabled FROM sieve_rules WHERE id=$rid")"
docker ps --format '{{.Names}}' | grep -qx hermes_dovecot || { fail "hermes_dovecot is not running"; done_check; }
script="$(docker exec hermes_dovecot cat /srv/sieve/global/before.sieve 2>/dev/null)"
if [[ "$enabled" != 1 ]]; then
    pass "System rule is disabled by the admin; not expected in before.sieve"
elif grep -q 'header :is "X-Spam-Flag" "YES"' <<< "$script" && grep -q 'fileinto "Spam";' <<< "$script"; then
    pass "before.sieve files X-Spam-Flag: YES mail into Spam"
else
    fail "before.sieve has no X-Spam-Flag rule (run schedule/regen_sieve_global.cfm)"
fi
done_check
