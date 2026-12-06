#!/usr/bin/env bash
# Funding and investment spam rules: the 15 HSEG_FIN_* Message Rules exist
# once each, and the local.cf that hermes_mail_filter actually loads contains
# every one of them (post_upgrade.cfm re-renders it and restarts the filter).
# A host where an admin set a rule's score to 0 still passes: the rule is
# present, just not scoring. Read-only.
source "$(dirname "$0")/../lib.sh"

docker ps --format '{{.Names}}' | grep -qx hermes_db_server || skip "hermes_db_server is not running"

rules=(
    HSEG_FIN_PREAPPROVED_AMOUNT HSEG_FIN_FAST_FUNDING HSEG_FIN_RATE_TEASER
    HSEG_FIN_UNSECURED_FUNDING HSEG_FIN_MCA HSEG_FIN_NO_COLLATERAL
    HSEG_FIN_LOAN_RANGE HSEG_FIN_FINANCING_PROGRAMS HSEG_FIN_FOLLOWUP_PRIOR
    HSEG_FIN_SOFT_LOAN_TERMS HSEG_FIN_PROJECT_FUNDING HSEG_FIN_CAPITAL_SEEK
    HSEG_FIN_CAPITAL_REFI HSEG_FIN_INVEST_GUARANTEE HSEG_FIN_INVEST_HIGH_YIELD
)

bad=""
for r in "${rules[@]}"; do
    n="$(db "SELECT COUNT(*) FROM message_rules WHERE rule_name='$r'")"
    [[ "$n" == 1 ]] || bad+=" $r($n)"
done
[[ -z "$bad" ]] && pass "All 15 funding spam rules are in message_rules once each" \
    || fail "Funding spam rules missing or duplicated (name(count)):$bad"

docker ps --format '{{.Names}}' | grep -qx hermes_mail_filter || { fail "hermes_mail_filter is not running"; done_check; }
cf="$(docker exec hermes_mail_filter cat /etc/spamassassin/local.cf 2>/dev/null)"
bad=""
for r in "${rules[@]}"; do
    grep -qE "^body $r /" <<< "$cf" || bad+=" $r"
done
[[ -z "$bad" ]] && pass "local.cf in hermes_mail_filter contains all 15 funding spam rules" \
    || fail "Not in the mail filter's local.cf (run post_upgrade.cfm or Apply under Message Rules):$bad"

done_check
