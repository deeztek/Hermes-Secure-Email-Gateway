#!/usr/bin/env bash
# #389: Mail Import's Import Calendar or Contacts dialog. Runs the importer's
# file mode inside hermes_nextcloud against one Nextcloud-enabled mailbox: an
# .ics with and without UIDs and a .vcf (one card with a raw line break in its
# name, as Google exports write) are imported twice into a throwaway
# calendar and address book named hermes-file-selftest (first created, second
# all skipped), a wrong file type and a link to this server's own containers
# are refused. The throwaway calendar and address book are deleted afterwards.
source "$(dirname "$0")/../lib.sh"

docker ps --format '{{.Names}}' | grep -qx hermes_db_server || skip "hermes_db_server is not running"
docker ps --format '{{.Names}}' | grep -qx hermes_nextcloud || skip "hermes_nextcloud is not running (Nextcloud is optional)"

f=config/hermes/var/www/html/admin/2/inc/calendar_contacts_import.cfm
[[ -f "$f" ]] && pass "$f present" || fail "$f missing"
grep -q '^function fileJob' config/hermes/opt/hermes/scripts/dav_import.php \
    && pass "dav_import.php has the file import mode" \
    || fail "dav_import.php has no file import mode"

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

ics=$'BEGIN:VCALENDAR\r\nVERSION:2.0\r\nPRODID:-//Hermes//Test//EN\r\n'
ics+=$'BEGIN:VEVENT\r\nUID:hermes-file-selftest-1\r\nDTSTAMP:20260101T000000Z\r\nDTSTART:20270105T100000Z\r\nDTEND:20270105T110000Z\r\nSUMMARY:With UID\r\nEND:VEVENT\r\n'
ics+=$'BEGIN:VEVENT\r\nDTSTAMP:20260101T000000Z\r\nDTSTART:20270106T100000Z\r\nDTEND:20270106T110000Z\r\nSUMMARY:No UID A\r\nEND:VEVENT\r\n'
ics+=$'BEGIN:VEVENT\r\nDTSTAMP:20260101T000000Z\r\nDTSTART:20270107T100000Z\r\nDTEND:20270107T110000Z\r\nSUMMARY:No UID B\r\nEND:VEVENT\r\nEND:VCALENDAR\r\n'
vcf=$'BEGIN:VCARD\r\nVERSION:3.0\r\nUID:hermes-file-selftest-1\r\nFN:Selftest One\r\nEMAIL:one@domain.tld\r\nEND:VCARD\r\n'
vcf+=$'BEGIN:VCARD\r\nVERSION:3.0\r\nFN:Selftest No UID\r\nEMAIL:two@domain.tld\r\nEND:VCARD\r\n'
# A raw line break inside a value, as Google's export writes a two-line name:
# the parser refuses the card unless the importer joins the line back.
vcf+=$'BEGIN:VCARD\nVERSION:3.0\nFN:Selftest, Two Line\nand Name\nN:Selftest;Two Line\\nand;Name;;\nEND:VCARD\n'

job() {  # kind body [url]
    { printf 'KIND=%s\nTARGET=%s\nCOLL=hermes-file-selftest\nURL=%s\n\n' "$1" "$user" "${3:-}"; printf '%s' "$2"; } \
        | docker exec -i -u www-data hermes_nextcloud php -d memory_limit=1G /opt/hermes/scripts/dav_import.php file 2>&1
}
expect() {  # label output want-exit want-created want-skipped
    local got="exit=$(sed -n 's/^exit=//p' <<< "$2") created=$(sed -n 's/^created=//p' <<< "$2") skipped=$(sed -n 's/^skipped=//p' <<< "$2")"
    if [[ "$got" == "exit=$3 created=$4 skipped=$5" ]]; then
        pass "$1 ($got)"
    else
        fail "$1: got $got, wanted exit=$3 created=$4 skipped=$5"
        sed 's/^/        /' <<< "$2"
    fi
}

docker exec -u www-data hermes_nextcloud php /opt/hermes/scripts/dav_import.php dropselftest "$user" >/dev/null 2>&1

expect "calendar file, first import" "$(job calendar "$ics")" 0 3 0
expect "calendar file, same file again" "$(job calendar "$ics")" 0 0 3
expect "contacts file incl. a two-line name, first import" "$(job contacts "$vcf")" 0 3 0
expect "contacts file, same file again" "$(job contacts "$vcf")" 0 0 3

out="$(job calendar "$vcf")"
grep -q 'not an iCalendar' <<< "$out" && pass "a vCard sent as a calendar is refused" || { fail "a vCard sent as a calendar was not refused:"; sed 's/^/        /' <<< "$out"; }

out="$(job calendar "" "http://hermes_commandbox:8888/x.ics")"
grep -q 'does not connect to' <<< "$out" && pass "a link to Hermes' own containers is refused" || { fail "a link to hermes_commandbox was not refused:"; sed 's/^/        /' <<< "$out"; }

docker exec -u www-data hermes_nextcloud php /opt/hermes/scripts/dav_import.php dropselftest "$user" 2>&1 | grep -q DROPPED \
    && pass "throwaway calendar and address book deleted" \
    || fail "could not delete the hermes-file-selftest calendar and address book of $user"
done_check
