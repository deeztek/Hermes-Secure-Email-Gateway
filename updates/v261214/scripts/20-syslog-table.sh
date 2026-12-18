#!/usr/bin/env bash
# FRESH-INSTALL: covered-by config/database/syslog_schema.sql  creates both tables as InnoDB utf8mb4 with the indexes
#
# v261214 -- System Logs table: InnoDB, utf8mb4 and two indexes (#184).
#
# Up to v261130 Syslog.SystemEvents was MyISAM latin1 and, on upgraded installs,
# had no index on ReceivedAt, so every System Logs search read the whole table.
# latin1 also made MariaDB reject any log line with a character outside
# Latin-1, and rsyslog dropped those lines. Existing Latin-1 text converts
# without loss.
#
# The conversion rebuilds the table, so it needs free space for a full copy.
# It runs only when the database disk has at least twice the table size free;
# otherwise it is skipped and says how to run it later. MariaDB 11.2 and later
# copy the table online, so logging continues while it runs (tested on 11.4:
# 3 million rows in 40 seconds, every line logged meanwhile was kept).
#
# Never fails the upgrade. Idempotent: a converted table is left alone.
# Run by hand later, from the install folder:
#   sudo bash updates/v261214/scripts/20-syslog-table.sh

set -uo pipefail

DB_CONTAINER="${HERMES_DB_CONTAINER:-hermes_db_server}"   # overridden by the tests only

# Root access as the upgrade itself does it: socket, then the image's client
# config, then the mounted root password secret.
db() {
    docker exec "$DB_CONTAINER" mysql -u root -N -s -e "$1" 2>/dev/null && return 0
    docker exec "$DB_CONTAINER" mysql -N -s -e "$1" 2>/dev/null && return 0
    docker exec "$DB_CONTAINER" sh -c 'MYSQL_PWD=$(cat /run/secrets/MYSQL_ROOT_PASSWORD 2>/dev/null); export MYSQL_PWD; exec mysql -u root -N -s -e "$1"' _ "$1" 2>/dev/null
}
# Same, but keeps the error text for the report.
db_report() {
    local out
    out=$(docker exec "$DB_CONTAINER" mysql -u root -N -s -e "$1" 2>&1) && { printf '%s' "$out"; return 0; }
    out=$(docker exec "$DB_CONTAINER" mysql -N -s -e "$1" 2>&1) && { printf '%s' "$out"; return 0; }
    docker exec "$DB_CONTAINER" sh -c 'MYSQL_PWD=$(cat /run/secrets/MYSQL_ROOT_PASSWORD 2>/dev/null); export MYSQL_PWD; exec mysql -u root -N -s -e "$1"' _ "$1" 2>&1
}

if ! db "SELECT 1" >/dev/null; then
    echo "  Could not log in to the database; System Logs table not converted."
    echo "  Run later, from the install folder: sudo bash updates/v261214/scripts/20-syslog-table.sh"
    exit 0
fi

info=$(db "SELECT ENGINE, TABLE_COLLATION, DATA_LENGTH + INDEX_LENGTH, TABLE_ROWS FROM information_schema.TABLES
           WHERE TABLE_SCHEMA = 'Syslog' AND TABLE_NAME = 'SystemEvents'")
if [[ -z "$info" ]]; then
    echo "  No Syslog.SystemEvents table on this install; nothing to convert."
    exit 0
fi
read -r engine collation size rows <<< "$info"
indexes=$(db "SELECT COUNT(DISTINCT INDEX_NAME) FROM information_schema.STATISTICS
              WHERE TABLE_SCHEMA = 'Syslog' AND TABLE_NAME = 'SystemEvents'
              AND INDEX_NAME IN ('idx_systemevents_receivedat', 'idx_systemevents_tag_receivedat')")
props=$(db "SELECT ENGINE FROM information_schema.TABLES WHERE TABLE_SCHEMA = 'Syslog' AND TABLE_NAME = 'SystemEventsProperties'")

if [[ "$engine" == "InnoDB" && "$collation" == utf8mb4* && "$indexes" == "2" && ( -z "$props" || "$props" == "InnoDB" ) ]]; then
    echo "  System Logs table already converted."
    exit 0
fi

# Free space on the disk holding the database files.
datadir=$(db "SELECT @@datadir")
free_kb=$(docker exec "$DB_CONTAINER" df -Pk "${datadir:-/}" 2>/dev/null | awk 'NR == 2 {print $4}')
free_kb="${HERMES_TEST_FREE_KB:-$free_kb}"   # set by the tests only
if ! [[ "$size" =~ ^[0-9]+$ && "$free_kb" =~ ^[0-9]+$ ]]; then
    echo "  Could not measure the table or the free space; System Logs table not converted."
    echo "  Run later, from the install folder: sudo bash updates/v261214/scripts/20-syslog-table.sh"
    exit 0
fi
need_kb=$(( size * 2 / 1024 + 1 ))
gb() { awk -v k="$1" 'BEGIN { if (k >= 1048576) printf "%.1f GB", k / 1048576; else printf "%d MB", k / 1024 + 0.5 }'; }

if (( free_kb < need_kb )); then
    echo "  System Logs table NOT converted: it needs $(gb "$need_kb") free on the database disk,"
    echo "  $(gb "$free_kb") is free. System Logs keeps working, but searches stay slow and log"
    echo "  lines with non-Latin-1 characters are still dropped. Free space (or lower Log"
    echo "  Retention under System Logs and wait for the next nightly cleanup), then run:"
    echo "    sudo bash updates/v261214/scripts/20-syslog-table.sh   (from the install folder)"
    exit 0
fi

echo "  Converting the System Logs table (about ${rows} rows, $(gb $(( size / 1024 )))); logging"
echo "  continues meanwhile. Expect roughly 15 seconds per million rows."
start=$(date +%s)
out=$(db_report "ALTER TABLE Syslog.SystemEvents ENGINE = InnoDB,
        CONVERT TO CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_520_ci,
        ADD INDEX IF NOT EXISTS idx_systemevents_receivedat (ReceivedAt),
        ADD INDEX IF NOT EXISTS idx_systemevents_tag_receivedat (SysLogTag, ReceivedAt)")
rc=$?
if (( rc != 0 )); then
    echo "  System Logs table NOT converted. The database said:"
    printf '%s\n' "$out" | grep -v 'Deprecated program name' | sed 's/^/    /'
    echo "  Run later, from the install folder: sudo bash updates/v261214/scripts/20-syslog-table.sh"
    exit 0
fi
if [[ -n "$props" && "$props" != "InnoDB" ]]; then
    db "ALTER TABLE Syslog.SystemEventsProperties ENGINE = InnoDB, CONVERT TO CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_520_ci" >/dev/null \
        || echo "  Note: the unused SystemEventsProperties table was not converted."
fi
echo "  System Logs table converted in $(( $(date +%s) - start )) seconds."
exit 0
