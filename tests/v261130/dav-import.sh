#!/usr/bin/env bash
# #418: Mail Import also copies calendars and contacts (CalDAV/CardDAV) into
# the mailbox's Nextcloud account. Checks the new columns, that the importer
# is visible inside hermes_nextcloud, and runs its self-test against one
# Nextcloud-enabled mailbox: an event and a contact are imported twice
# (created, then skipped as already there) into a temporary calendar and
# address book, which are deleted afterwards. Nothing else is changed.
source "$(dirname "$0")/../lib.sh"

docker ps --format '{{.Names}}' | grep -qx hermes_db_server || skip "hermes_db_server is not running"

for col in mail_import_jobs.dav_enabled mail_import_jobs.dav_url mail_import_jobs.carddav_url \
           mail_import_jobs.dav_username mail_import_jobs.dav_password mail_import_jobs.dav_selection \
           mail_import_runs.phase mail_import_runs.dav_token mail_import_runs.events_created \
           mail_import_runs.contacts_created; do
    n="$(db "SELECT COUNT(*) FROM information_schema.columns WHERE table_schema=DATABASE() AND table_name='${col%.*}' AND column_name='${col#*.}'")"
    [[ "$n" == 1 ]] && pass "column $col exists" || fail "column $col missing (schema_updates.sql not applied)"
done

docker ps --format '{{.Names}}' | grep -qx hermes_nextcloud || skip "hermes_nextcloud is not running (Nextcloud is optional)"

grep -q '^    test)' config/dovecot-2.4/scripts/mail_import_run.sh \
    && pass "mail import runner has the Test Connection mode" \
    || fail "config/dovecot-2.4/scripts/mail_import_run.sh has no test mode"

for f in dav_import.php dav_import_run.sh; do
    docker exec hermes_nextcloud test -r "/opt/hermes/scripts/$f" \
        && pass "hermes_nextcloud sees /opt/hermes/scripts/$f" \
        || fail "/opt/hermes/scripts/$f missing in hermes_nextcloud"
done

user=""
while read -r cand; do
    [[ -n "$cand" ]] || continue
    if docker exec -u www-data hermes_nextcloud php occ user:info "$cand" >/dev/null 2>&1; then
        user="$cand"; break
    fi
done < <(db "SELECT username FROM mailboxes WHERE nextcloud_enabled = 1 AND active = 1 AND mailbox_type = 'user' ORDER BY id")
# A fresh install has no mailboxes yet: nothing to test with is a skip, not a
# failure (the checks above already ran).
[[ -n "$user" ]] || { echo "  SKIP  no Nextcloud-enabled mailbox has a Nextcloud account to test with"; done_check; }

# The importer must not connect to Hermes' own containers, whatever URL it is
# given or sent to: a source server could otherwise point it at internal
# pages. Test Connection against hermes_commandbox has to be refused before
# any request is made.
# The console creates the state directory as root before every run
# (mail_import_test.cfm, schedule/mail_import.cfm); do the same, since a box
# that has never imported does not have it yet.
docker exec hermes_nextcloud sh -c 'mkdir -p /opt/hermes/tmp/dav_import && chown www-data:www-data /opt/hermes/tmp/dav_import && chmod 755 /opt/hermes/tmp/dav_import'
tok="$(head -c16 /dev/urandom | od -An -tx1 | tr -d ' \n')"
probe="$(printf 'CALDAV=http://hermes_commandbox:8888/\nCARDDAV=\nVERIFY=no\nTARGET=%s\nUSER=probe@domain.tld\nPASS=not-used\n' "$user" \
    | docker exec -i -u www-data hermes_nextcloud /bin/bash /opt/hermes/scripts/dav_import_run.sh test "$tok" 2>&1)"
if grep -q 'does not connect to' <<< "$probe"; then
    pass "importer refuses a URL on Hermes' own network (hermes_commandbox)"
else
    fail "importer did not refuse http://hermes_commandbox:8888/:"
    sed 's/^/        /' <<< "$probe"
fi

out="$(docker exec -u www-data hermes_nextcloud php /opt/hermes/scripts/dav_import.php selftest "$user" 2>&1)"
if grep -q SELFTEST_OK <<< "$out"; then
    pass "calendar and contact import self-test passed for $user"
else
    fail "calendar and contact import self-test failed for $user:"
    sed 's/^/        /' <<< "$out"
fi
done_check
