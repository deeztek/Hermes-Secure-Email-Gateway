#!/usr/bin/env bash
#
# tune_mariadb.sh -- MariaDB connection limit and buffer pool
#
# Sourced by scripts/install_hermes_docker.sh and scripts/system_update_docker.sh;
# not run directly. Runs on every install and every upgrade.
#
# The linuxserver/mariadb image's /config/custom.cnf (on the Data tier, so it
# survives upgrades) is read after Hermes' hermes.cnf, so these two values can
# only be set there:
#
#   max_connections          100 (image) or 300 (Hermes before v261214) -> 500.
#                            100 ran out under a burst of mail (#425). A
#                            ceiling: memory is used per open connection only.
#   innodb_buffer_pool_size  256M (image) -> about 20% of host RAM, in whole GB,
#                            1G to 16G. Left at 256M below about 5 GB of RAM.
#                            Nextcloud Mail keeps a row per webmail message, so
#                            256M is far too small on any real install.
#
# Each value is changed only while it is still one of those defaults, so an
# operator's own value is never touched. Both are also applied to the running
# server (both are dynamic), so no database restart is needed. The file is
# rewritten in place (not sed -i) so it keeps its owner and mode for the
# image's non-root mariadbd.
#
# Never fails: both callers run under set -e, and a tuning problem must not
# stop an install or upgrade. Problems are reported through <warn_fn>.
#
# Usage: tune_mariadb <query_fn> <log_fn> <warn_fn>
#   query_fn "SQL"  runs SQL as MariaDB root and prints the result (-N -s).

# Prints the buffer pool size for this host ("6G"), or nothing to keep 256M.
hermes_db_pool_target() {
    local kb gb
    kb=$(awk '/^MemTotal:/ {print $2}' /proc/meminfo 2>/dev/null)
    [[ "$kb" =~ ^[0-9]+$ ]] || return 0
    gb=$(( kb * 20 / 100 / 1024 / 1024 ))
    (( gb < 1 )) && return 0
    (( gb > 16 )) && gb=16
    echo "${gb}G"
}

# Current value of <key> in custom.cnf, or nothing.
_tune_cnf_get() {
    docker exec hermes_db_server sh -c \
        "sed -n -E 's/^[[:space:]]*$1[[:space:]]*=[[:space:]]*([^[:space:]#]+)[[:space:]]*$/\\1/p' /config/custom.cnf" \
        2>/dev/null | head -1 || true
}

# Rewrite <key> = <old> to <key> = <new> in custom.cnf.
_tune_cnf_set() {
    docker exec hermes_db_server sh -c \
        "new=\$(sed -E 's/^([[:space:]]*$1[[:space:]]*=[[:space:]]*)$2([[:space:]]*)\$/\\1$3\\2/' /config/custom.cnf) && printf '%s\\n' \"\$new\" > /config/custom.cnf"
}

tune_mariadb() {
    local q="$1" log="$2" warn="$3"
    local cur live target bytes

    # ---- max_connections ----
    cur=$(_tune_cnf_get max_connections) || cur=""
    if [[ "$cur" == "100" || "$cur" == "300" ]]; then
        if _tune_cnf_set max_connections "$cur" 500; then
            "$log" "  MariaDB max_connections ${cur} -> 500 in custom.cnf"
        else
            "$warn" "Could not set max_connections in custom.cnf (still ${cur})."
        fi
    elif [[ -n "$cur" ]]; then
        "$log" "  MariaDB max_connections is ${cur} in custom.cnf; left as is"
    fi
    live=$("$q" "SELECT @@GLOBAL.max_connections;") || live=""
    if [[ "$live" == "100" || "$live" == "300" ]]; then
        if "$q" "SET GLOBAL max_connections = 500;" >/dev/null; then
            "$log" "  MariaDB max_connections raised to 500 on the running server"
        else
            "$warn" "max_connections not raised live; 500 applies at the next database restart."
        fi
    fi

    # ---- innodb_buffer_pool_size ----
    target=$(hermes_db_pool_target) || target=""
    if [[ -z "$target" ]]; then
        "$log" "  MariaDB buffer pool left at the default (host has under about 5 GB of RAM)"
        return 0
    fi
    cur=$(_tune_cnf_get innodb_buffer_pool_size) || cur=""
    if [[ "$cur" == "256M" ]]; then
        if _tune_cnf_set innodb_buffer_pool_size 256M "$target"; then
            "$log" "  MariaDB innodb_buffer_pool_size 256M -> ${target} in custom.cnf (20% of host RAM)"
        else
            "$warn" "Could not set innodb_buffer_pool_size in custom.cnf (still 256M)."
            return 0
        fi
        bytes=$(( ${target%G} * 1024 * 1024 * 1024 ))
        live=$("$q" "SELECT @@GLOBAL.innodb_buffer_pool_size;") || live=""
        if [[ "$live" =~ ^[0-9]+$ ]] && (( live < bytes )); then
            if "$q" "SET GLOBAL innodb_buffer_pool_size = ${bytes};" >/dev/null; then
                "$log" "  MariaDB buffer pool resized to ${target} on the running server"
            else
                "$warn" "Buffer pool not resized live; ${target} applies at the next database restart."
            fi
        fi
    elif [[ -n "$cur" ]]; then
        "$log" "  MariaDB innodb_buffer_pool_size is ${cur} in custom.cnf; left as is"
    fi
    return 0
}
