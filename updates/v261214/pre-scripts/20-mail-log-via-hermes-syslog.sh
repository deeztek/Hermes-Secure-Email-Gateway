#!/usr/bin/env bash
# FRESH-INSTALL: covered-by scripts/install_hermes_docker.sh  generate_rsyslog_configs renders the same templates
#
# v261214 -- the mail log goes through hermes_syslog (#435).
#
# Postfix, the mail filter, DMARC and LDAP used to write their log to the
# System Logs database themselves, with the Syslog DB password in their
# rendered rsyslog.d/mysql.conf. They now send it to hermes_syslog, which
# writes it to the database and can forward it to a remote syslog server.
# The new templates hold no credentials.
#
# Runs before the containers are recreated, so they start with the new file.
# Writes in place (same file), because each is a single-file bind mount.
# Idempotent.

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
if [[ -z "${HERMES_ROOT:-}" ]]; then
    HERMES_ROOT="$SCRIPT_DIR"
    while [[ "$HERMES_ROOT" != "/" ]]; do
        [[ -f "$HERMES_ROOT/docker-compose.yml" ]] && break
        HERMES_ROOT="$(dirname "$HERMES_ROOT")"
    done
    if [[ "$HERMES_ROOT" == "/" ]]; then
        echo "  Could not locate docker-compose.yml walking up from $SCRIPT_DIR." >&2
        exit 1
    fi
fi

for svc in postfix-dkim opendmarc mail_filter ldap; do
    dir="${HERMES_ROOT}/config/${svc}/etc/rsyslog.d"
    template="${dir}/mysql.conf.template"
    target="${dir}/mysql.conf"
    if [[ ! -f "$template" ]]; then
        echo "  ${svc}: template missing: ${template}" >&2
        exit 1
    fi
    # A missing file at compose time makes Docker create a directory there
    if [[ -d "$target" ]]; then
        rm -rf "${target:?}"
    fi
    if [[ -f "$target" ]] && cmp -s "$template" "$target"; then
        echo "  ${svc}: already sends to hermes_syslog"
        continue
    fi
    cat "$template" > "$target"
    chmod 644 "$target"
    echo "  ${svc}: now sends its log to hermes_syslog"
done
