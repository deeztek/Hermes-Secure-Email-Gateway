#!/usr/bin/env bash
# #427: mailbox delegates. For every row in mailbox_delegates, the access the
# admin granted is actually in force:
#   full_access -> Shared/ namespace row, "user=<delegate> lrswtie" in the
#                  owner's root and every folder dovecot-acl, Dovecot grants
#                  the delegate read on Shared/<owner>, the delegate is
#                  subscribed to it, and the owner keeps full rights;
#   send_as     -> Postfix's sender login map returns the delegate for the
#                  owner's address.
# Also the Send As modal fix: every shared-mailbox member with Send-As still
# has its sender_login_maps row (saving that modal used to delete them).
#
# Set up on the test host first: Mailboxes > Delegates on one mailbox, one
# delegate with Full Access + Send As. Read-only.
source "$(dirname "$0")/../lib.sh"

docker ps --format '{{.Names}}' | grep -qx hermes_db_server || skip "hermes_db_server is not running"

[[ "$(db "SELECT COUNT(*) FROM information_schema.tables WHERE table_schema=DATABASE() AND table_name='mailbox_delegates'")" == 1 ]] \
    && pass "mailbox_delegates table exists" \
    || { fail "mailbox_delegates table missing (schema_updates.sql not applied)"; done_check; }

checked=0

# ---- Shared-mailbox Send-As rows survive (the Send As modal bug) ----
while IFS=$'\t' read -r shared member; do
    [[ -n "$shared" ]] || continue
    checked=1
    n="$(db "SELECT COUNT(*) FROM sender_login_maps WHERE sender='$shared' AND login_user='$member'")"
    [[ "$n" == 1 ]] && pass "Shared mailbox Send-As intact: $member as $shared" \
        || fail "Shared mailbox Send-As row missing: $member as $shared"
done < <(db "SELECT sm.address, smp.username FROM shared_mailbox_permissions smp JOIN shared_mailboxes sm ON sm.id = smp.shared_mailbox_id WHERE smp.send_as = 1")

# ---- Delegations ----
rows="$(db "SELECT owner_username, delegate_username, full_access, send_as FROM mailbox_delegates ORDER BY owner_username, delegate_username")"
if [[ -z "$rows" ]]; then
    [[ "$checked" == 1 ]] && done_check
    skip "no delegations configured (add one under Email Server > Mailboxes > Delegates)"
fi

docker ps --format '{{.Names}}' | grep -qx hermes_dovecot || { fail "hermes_dovecot is not running"; done_check; }

while IFS=$'\t' read -r owner delegate fa sa; do
    [[ -n "$owner" ]] || continue
    maildir="/srv/mail/${owner#*@}/${owner%@*}"

    if [[ "$fa" == 1 ]]; then
        n="$(db "SELECT COUNT(*) FROM dovecot_acl_shared WHERE from_user='$owner' AND to_user='$delegate'")"
        [[ "$n" == 1 ]] && pass "$delegate sees $owner in its Shared/ namespace" \
            || fail "dovecot_acl_shared row missing for $owner -> $delegate"

        missing="$(docker exec hermes_dovecot sh -c '
            d="$1"; u="$2"
            for f in "$d/dovecot-acl" "$d"/.[A-Za-z]*/dovecot-acl; do
              case "$f" in *"[A-Za-z]*"*) continue ;; esac
              grep -qx "user=$u lrswtie" "$f" 2>/dev/null || echo "$f"
            done
            for dir in "$d"/.[A-Za-z]*/ ; do
              [ -d "$dir" ] && [ ! -f "$dir/dovecot-acl" ] && echo "${dir}dovecot-acl"
            done' _ "$maildir" "$delegate" 2>&1)"
        [[ -z "$missing" ]] && pass "Every folder of $owner grants $delegate lrswtie" \
            || fail "Folders of $owner without the $delegate line (Rebuild Access fixes new folders): $(echo $missing)"

        rights="$(docker exec hermes_dovecot doveadm acl rights -u "$delegate" "Shared/$owner" 2>&1)"
        grep -qw read <<< "$rights" && grep -qw expunge <<< "$rights" \
            && pass "Dovecot gives $delegate read + expunge on Shared/$owner" \
            || fail "Dovecot rights for $delegate on Shared/$owner: ${rights:-none}"

        # IMAP LIST as the delegate, the request Nextcloud Mail makes. It
        # reads the owner's dovecot-acl-list index, not the ACL files, so a
        # stale index hides folders here while LSUB still shows them.
        listed="$(printf 'a LIST "" "*"\r\nb LOGOUT\r\n' \
            | docker exec -i hermes_dovecot doveadm exec imap -u "$delegate" 2>/dev/null \
            | tr -d '\r' | sed -nE 's/^\* LIST \([^)]*\) "\/" //p' | sed -E 's/^"(.*)"$/\1/')"
        hidden=""
        while IFS= read -r f; do
            [[ -n "$f" ]] || continue
            [[ "$f" == INBOX ]] && want="Shared/$owner" || want="Shared/$owner/$f"
            grep -qxF -- "$want" <<< "$listed" || hidden+=" $want"
        done < <(docker exec hermes_dovecot doveadm mailbox list -u "$owner" 2>/dev/null)
        [[ -z "$hidden" ]] && pass "IMAP LIST shows $delegate every folder of $owner" \
            || fail "IMAP LIST hides from $delegate (stale dovecot-acl-list):$hidden"

        subs="$(docker exec hermes_dovecot doveadm mailbox list -s -u "$delegate" "Shared/$owner" 2>/dev/null)"
        grep -qx "Shared/$owner" <<< "$subs" && pass "$delegate is subscribed to Shared/$owner" \
            || fail "$delegate is not subscribed to Shared/$owner"

        own="$(docker exec hermes_dovecot doveadm acl rights -u "$owner" INBOX 2>&1)"
        grep -qw admin <<< "$own" && grep -qw expunge <<< "$own" \
            && pass "$owner keeps full rights on its own INBOX" \
            || fail "$owner lost rights on its own INBOX: ${own:-none}"
    fi

    if [[ "$sa" == 1 ]]; then
        got="$(docker exec hermes_postfix_dkim postmap -q "$owner" mysql:/etc/postfix/mysql-sender-login-maps.cf 2>/dev/null)"
        tr ',' '\n' <<< "$got" | tr -d ' ' | grep -qx "$delegate" \
            && pass "Postfix lets $delegate send as $owner" \
            || fail "sender login map for $owner does not list $delegate (got: ${got:-nothing})"
    fi
done <<< "$rows"

done_check
