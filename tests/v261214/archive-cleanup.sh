#!/usr/bin/env bash
# Mail archive cleanup: measures the archive disk, deletes the oldest files
# first, honours the minimum age. File checks use a scratch folder; the real
# archive is only measured.
source "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"

cb() { docker exec hermes_commandbox "$@"; }
script=/opt/hermes/scripts/archive_cleanup.sh

[[ "$(cb sh -c 'df --output=pcent /mnt/data/amavis | tail -1 | tr -dc 0-9')" == "$(cb $script usage | sed 's/usage=//')" ]] \
    && pass "the check measures the archive disk" || fail "the check does not measure the archive disk"

out=$(cb bash -c '
    d=$(mktemp -d /mnt/data/amavis/.cleanup-test.XXXXXX) || exit 1
    export HERMES_ARCHIVE_DIR="$d"
    touch -d "100 days ago" "$d/old"; touch -d "50 days ago" "$d/mid"; touch "$d/new"
    '$script' delete "$(date -d "60 days ago" +%s)" | head -1
    ls "$d" | sort | tr "\n" " "; echo
    echo x > "$d/mid"; touch -d "50 days ago" "$d/mid"
    '$script' plan 1 70 | grep ^files=
    rm -f "${d:?}/old" "${d:?}/mid" "${d:?}/new"; rmdir "${d:?}"')
[[ "$(sed -n 1p <<<"$out")" == "files=1" && "$(sed -n 2p <<<"$out")" == "mid new " ]] \
    && pass "only files before the cutoff are deleted" || fail "wrong files deleted: $out"
[[ "$(sed -n 3p <<<"$out")" == "files=0" ]] \
    && pass "files newer than the minimum age are never planned" || fail "minimum age ignored: $out"

[[ "$(db "SELECT COUNT(*) FROM ofelia_jobs WHERE job_name LIKE '%hermes-archive-cleanup%' AND active = 1")" == 1 ]] \
    && pass "the hourly job exists once" || fail "the hourly job is missing or duplicated"
[[ "$(db "SELECT COUNT(*) FROM system_settings WHERE parameter LIKE 'archive_cleanup_%'")" == 3 ]] \
    && pass "the three settings exist" || fail "the settings are missing"
cb grep -q hermes-archive-cleanup /etc/ofelia/config.ini \
    && pass "the scheduler has the job" || fail "the scheduler config does not have the job"
cb sh -c '! grep -q disk_space_alert /var/www/html/schedule/message_cleanup.cfm' \
    && pass "the old cleanup is gone" || fail "the old cleanup is still in message_cleanup.cfm"
done_check
