#!/usr/bin/env bash
# #414: Mailbox Rules > Redirects and Forwards. Runs the list query shipped in
# inc/get_redirects_forwards.cfm against a temporary, DISABLED user mail
# filter rule (one Redirect action, no Keep) on one mailbox: the rule must be
# listed as a Mail Filter redirect with no copy kept. The rule is disabled and
# no Sieve script is regenerated, so mail is not affected; it is deleted at
# the end.
source "$(dirname "$0")/../lib.sh"

docker ps --format '{{.Names}}' | grep -qx hermes_db_server || skip "hermes_db_server is not running"

inc=config/hermes/var/www/html/admin/2/inc
for f in "$inc/get_redirects_forwards.cfm" "$inc/redirect_forward_actions.cfm"; do
    [[ -f "$f" ]] && pass "$f present" || fail "$f missing"
done
grep -q 'get_redirects_forwards.cfm' config/hermes/var/www/html/admin/2/view_sieve_rules.cfm \
    && pass "Mailbox Rules page includes the list" \
    || fail "view_sieve_rules.cfm does not include get_redirects_forwards.cfm"

query="$(sed -n '/<cfquery name="rfRows"/,/<\/cfquery>/p' "$inc/get_redirects_forwards.cfm" | sed '1d;$d')"
[[ -n "$query" ]] || { fail "could not read the rfRows query"; done_check; }

box="$(db "SELECT username FROM mailboxes WHERE mailbox_type = 'user' AND active = 1 ORDER BY id LIMIT 1")"
[[ -n "$box" ]] || skip "no active mailbox to test with"

name="hermes-414-selftest"
db "DELETE FROM sieve_rules WHERE scope = 'user' AND rule_name = '$name'" >/dev/null
db "INSERT INTO sieve_rules (scope, username, rule_name, rule_order, enabled) VALUES ('user', '$box', '$name', 9999, 0)" >/dev/null
id="$(db "SELECT id FROM sieve_rules WHERE scope = 'user' AND rule_name = '$name' AND username = '$box'")"
if [[ -z "$id" ]]; then
    fail "could not create the temporary rule"
    done_check
fi
db "INSERT INTO sieve_rule_actions (rule_id, action_type, action_value, action_order) VALUES ($id, 'redirect', '$box', 0)" >/dev/null

row="$(db "SELECT CONCAT_WS('|', src, mailbox, destination, copy_kept, enabled, dest_has_mailbox) FROM ($query) x WHERE rule_id = $id")"
want="rule|$box|$box|0|0|1"
[[ "$row" == "$want" ]] && pass "temporary redirect listed as Mail Filter, no copy kept, disabled ($row)" \
    || fail "list row for the temporary rule: got '$row', wanted '$want'"

db "INSERT INTO sieve_rule_actions (rule_id, action_type, action_value, action_order) VALUES ($id, 'keep', NULL, 1)" >/dev/null
copy="$(db "SELECT copy_kept FROM ($query) x WHERE rule_id = $id")"
[[ "$copy" == 1 ]] && pass "with a Keep action the copy is reported as kept" || fail "copy_kept with a Keep action: got '$copy', wanted 1"

db "DELETE FROM sieve_rules WHERE id = $id" >/dev/null
left="$(db "SELECT COUNT(*) FROM sieve_rule_actions WHERE rule_id = $id")"
[[ "$left" == 0 ]] && pass "temporary rule and its actions removed" || fail "temporary rule actions left behind (rule $id)"
done_check
