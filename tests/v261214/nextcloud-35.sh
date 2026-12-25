#!/usr/bin/env bash
# Nextcloud runs 35.0.4 or newer (v261214 bump), the upgrade finished (no
# "needs upgrade"), and the apps Hermes relies on are enabled. Floors, not
# pins: later releases ship newer Nextcloud. Read-only.
source "$(dirname "$0")/../lib.sh"

docker ps --format '{{.Names}}' | grep -qx hermes_nextcloud || skip "hermes_nextcloud not running"

occ() { docker exec -u www-data hermes_nextcloud php /var/www/html/occ "$@" 2>/dev/null; }

status="$(occ status --output=json)"
nc="$(sed -n 's/.*"versionstring":"\([^"]*\)".*/\1/p' <<<"$status")"
if [[ -n "$nc" && "$(printf '%s\n%s\n' 35.0.4 "$nc" | sort -V | head -1)" == "35.0.4" ]]; then
    pass "Nextcloud $nc (35.0.4 or newer)"
else
    fail "Nextcloud runs '$nc', expected 35.0.4 or newer"
fi

if grep -q '"needsDbUpgrade":false' <<<"$status"; then
    pass "Nextcloud upgrade complete (needsDbUpgrade false)"
else
    fail "Nextcloud reports a pending upgrade: run occ upgrade"
fi

enabled="$(occ app:list --enabled --output=json)"
for app in user_oidc mail calendar contacts external twofactor_totp twofactor_backupcodes; do
    if grep -q "\"$app\":" <<<"$enabled"; then
        pass "app $app enabled"
    else
        fail "app $app not enabled after the upgrade"
    fi
done
