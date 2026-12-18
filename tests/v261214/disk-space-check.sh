#!/usr/bin/env bash
# Disk Space Health Check: measures every storage area that is installed and
# runs every 15 minutes. Both health checks (disk, mail queue) run whether or
# not Pushover is used; their switches only control the Pushover alert. Read-only
# apart from one check run, which may send a real warning if a disk is full.
source "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"

cb() { docker exec hermes_commandbox "$@"; }
script=/opt/hermes/scripts/disk_space_check.sh

out=$(cb "$script")
grep -q '^system|' <<<"$out" && grep -q '^data|' <<<"$out" && grep -q '^archive|' <<<"$out" \
    && pass "the system, Data and Archive disks are measured" || fail "a storage area is missing: $out"
if cb test -d /mnt/data/vmail; then
    grep -q '^vmail|' <<<"$out" && pass "Vmail is measured" || fail "Vmail is not measured: $out"
fi
if cb test -d /mnt/data/nextcloud; then
    grep -q '^nextcloud|' <<<"$out" && pass "Nextcloud is measured" || fail "Nextcloud is not measured: $out"
fi
[[ "$(grep '^archive|' <<<"$out" | cut -d'|' -f3)" == "$(cb sh -c 'df --output=pcent /mnt/data/amavis | tail -1 | tr -dc 0-9')" ]] \
    && pass "the archive figure is the archive disk" || fail "the archive figure is wrong: $out"

run=$(cb curl -s http://localhost:8888/schedule/health_check_disk.cfm)
[[ "$run" =~ DISK_CHECK_(OK|FULL) ]] && pass "the check runs: $run" || fail "the check failed: $run"

[[ "$(db "SELECT COUNT(*) FROM ofelia_jobs WHERE job_name LIKE '%hermes-health-check-disk%' AND active = 1 AND type = 'hermes'")" == 1 ]] \
    && pass "the 15-minute job exists once and does not depend on Pushover" || fail "the job is missing, duplicated or a Pushover job"
[[ "$(db "SELECT COUNT(*) FROM pushover_notifications WHERE name = 'disk_space_check' AND ofelia_job_name = ''")" == 1 ]] \
    && pass "the Pushover switch exists" || fail "the Pushover switch is missing or bound to a job"
[[ "$(db "SELECT COUNT(*) FROM system_settings WHERE parameter IN ('disk_alert_threshold', 'mailqueue_alert_threshold')")" == 2 ]] \
    && pass "both warning levels exist" || fail "a warning level setting is missing"
q=$(cb /opt/hermes/schedule/health_check_mailqueue.sh)
[[ "$q" =~ ^[0-9]+$ ]] && pass "the mail queue is counted: $q" || fail "the mail queue count failed: $q"
[[ "$(db "SELECT COUNT(*) FROM ofelia_jobs WHERE job_name LIKE '%hermes-health-check-mailqueue%' AND active = 1 AND type = 'hermes'")" == 1 ]] \
    && pass "the mail queue check runs without Pushover" || fail "the mail queue check is off or still a Pushover job"
[[ "$(db "SELECT COUNT(*) FROM pushover_notifications WHERE name = 'mailqueue_check' AND ofelia_job_name = ''")" == 1 ]] \
    && pass "the mail queue switch controls Pushover only" || fail "the mail queue switch is still bound to its job"
cb grep -q hermes-health-check-mailqueue /etc/ofelia/config.ini \
    && pass "the scheduler has the mail queue job" || fail "the scheduler config does not have the mail queue job"
cb grep -q hermes-health-check-disk /etc/ofelia/config.ini \
    && pass "the scheduler has the job" || fail "the scheduler config does not have the job"
done_check
