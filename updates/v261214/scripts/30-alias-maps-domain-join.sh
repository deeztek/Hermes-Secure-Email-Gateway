#!/usr/bin/env bash
#
# v261214 -- alias lookups only answer for domains that still exist (#320)
#
# The three Postfix maps that read mailbox_aliases (mysql-virtual.cf,
# mysql-discard-recipients.cf, mysql-internal-only-recipients.cf) looked an
# alias up by its address alone. An alias left behind by a deleted domain
# stayed live in the lookup, and re-adding the domain brought it back. The
# templates now also require the alias's domain to be in `domains`.
#
# The installer renders the maps once, so an upgrade has to bring the new
# query to existing installs. This replaces ONLY the `query =` line of each
# live map with the template's. The user and password lines are never read
# or rewritten, so the map keeps whatever credentials Postfix uses now,
# including after a credential rotation. The file is rewritten in place, so
# its owner and mode are kept.
#
# Postfix picks the new query up when post_upgrade.cfm regenerates main.cf
# and reloads Postfix (Phase 5). A map that is not there is skipped: that
# feature was never set up on this install, and the installer renders it
# from the updated template.
#
# Idempotent: a second run writes the same line again.
#
# FRESH-INSTALL: covered-by scripts/install_hermes_docker.sh  generate_postfix_configs (renders every mysql-*.HERMES)

set -euo pipefail

log()  { echo "[v261214] $*"; }
warn() { echo "[v261214] WARNING: $*" >&2; }

# Locate the repo root by walking up for docker-compose.yml, rather than a
# dirname chain that breaks if this file ever moves.
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
root="$here"
while [[ "$root" != "/" && ! -f "$root/docker-compose.yml" ]]; do
    root="$(dirname "$root")"
done
if [[ ! -f "$root/docker-compose.yml" ]]; then
    warn "Could not locate the Hermes root; skipping the alias map update."
    exit 0
fi

templates="$root/config/hermes/opt/hermes/conf_files"
maps="$root/config/postfix-dkim/etc/postfix"

for name in mysql-virtual mysql-discard-recipients mysql-internal-only-recipients; do
    template="$templates/$name.HERMES"
    target="$maps/$name.cf"

    if [[ ! -f "$target" ]]; then
        log "$name.cf not present; skipped."
        continue
    fi
    if [[ ! -f "$template" ]]; then
        warn "Template missing: $template; $name.cf left as it is."
        continue
    fi

    newq=$(grep -m1 -E '^query[[:space:]]*=' "$template" || true)
    if [[ -z "$newq" ]]; then
        warn "No query line in $template; $name.cf left as it is."
        continue
    fi
    if ! grep -q -E '^query[[:space:]]*=' "$target"; then
        warn "No query line in $name.cf; left as it is."
        continue
    fi

    tmp=$(mktemp)
    # The new line is passed through the environment, not as awk code or a
    # sed replacement, so its quotes, % and & are taken literally.
    NEWQ="$newq" awk '/^query[[:space:]]*=/ { print ENVIRON["NEWQ"]; next } { print }' "$target" > "$tmp"
    cat "$tmp" > "$target"
    rm -f "$tmp"
    log "Updated the alias lookup in $name.cf"
done

exit 0
