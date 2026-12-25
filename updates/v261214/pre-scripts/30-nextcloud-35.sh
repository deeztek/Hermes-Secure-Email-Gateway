#!/usr/bin/env bash
# FRESH-INSTALL: n/a  .env.template ships NCVERSION=35.0.4
#
# v261214 -- Nextcloud 34 -> 35.0.4.
#
# .env is per-install and untracked, so a new NCVERSION in .env.template does
# not reach existing installs on its own. Raise NCVERSION in .env to 35.0.4.
# The update orchestrator then pulls that image, detects the version change
# and runs occ upgrade (#264).
#
# Nextcloud upgrades one major at a time. The decision is made on the version
# Nextcloud is RUNNING (pre-scripts run while the old containers are still
# up), not on .env: an install still on 33 that skips releases has its .env
# raised to 34 by the v261102 and v261123 pre-scripts earlier in this same
# run, and raising it again to 35 would put it two majors ahead. So:
#
#   running 34.x, or 35.x older than 35.0.4  -> NCVERSION=35.0.4
#   running anything else (33, unknown)      -> left alone; 33 goes to 34 in
#                                               this upgrade, 35 in a later one
#   Nextcloud not reachable                  -> left alone, with the manual step
#
# Idempotent.

set -euo pipefail

TARGET="35.0.4"

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
if [[ -z "${HERMES_ROOT:-}" ]]; then
    HERMES_ROOT="$SCRIPT_DIR"
    while [[ "$HERMES_ROOT" != "/" ]]; do
        [[ -f "$HERMES_ROOT/docker-compose.yml" ]] && break
        HERMES_ROOT="$(dirname "$HERMES_ROOT")"
    done
    if [[ "$HERMES_ROOT" == "/" ]]; then
        echo "  Could not locate docker-compose.yml walking up from $SCRIPT_DIR; skipping." >&2
        exit 0
    fi
fi

ENV_FILE="${HERMES_ROOT}/.env"
[[ -f "$ENV_FILE" ]] || { echo "  No .env; nothing to change."; exit 0; }
current="$(sed -n 's/^NCVERSION=//p' "$ENV_FILE" | tr -d '\r' | head -1)"
if [[ -z "$current" ]]; then
    echo "  No NCVERSION in .env; nothing to change."
    exit 0
fi
if [[ "$(printf '%s\n%s\n' "$current" "$TARGET" | sort -V | tail -1)" == "$current" ]]; then
    echo "  NCVERSION=$current is already $TARGET or newer."
    exit 0
fi

# The version the Nextcloud data is at (config.php 'version', e.g. 34.0.6.2).
running="$(docker exec -u www-data hermes_nextcloud php /var/www/html/occ config:system:get version 2>/dev/null | tr -d '\r[:space:]' || true)"
if [[ ! "$running" =~ ^[0-9]+\. ]]; then
    echo "  Nextcloud is not reachable, so its running version is unknown; NCVERSION left at $current."
    echo "  After the upgrade, if Nextcloud runs 34.x: set NCVERSION=$TARGET in .env, then run"
    echo "  docker compose up -d hermes_nextcloud and docker exec -u www-data hermes_nextcloud php occ upgrade"
    exit 0
fi
case "${running%%.*}" in
    34|35) ;;
    *)  echo "  Nextcloud runs $running; it must reach 34 first. NCVERSION left at $current (35 comes with a later release)."
        exit 0 ;;
esac

cp -p "$ENV_FILE" "${ENV_FILE}.pre-v261214"
sed -i "s/^NCVERSION=.*/NCVERSION=${TARGET}/" "$ENV_FILE"
echo "  NCVERSION $current -> $TARGET (Nextcloud runs $running; backup: .env.pre-v261214)."
