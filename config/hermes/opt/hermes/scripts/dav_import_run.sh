#!/bin/bash
#
# Hermes SEG - calendar and contact import runner (GitHub #418)
#
# Runs inside hermes_nextcloud as www-data. schedule/mail_import.cfm calls it
# through `docker exec -i -u www-data`, after the mail part of an import run
# has finished; nothing here is meant to be run by hand.
#
#   dav_import_run.sh start <token>   read a job from stdin, start it detached
#   dav_import_run.sh alive <token>   print "alive" or "gone"
#   dav_import_run.sh stop  <token>   kill a running import and clean up
#   dav_import_run.sh test  <token>   read a job from stdin, log in and list
#                                     the calendars and address books, print
#                                     the result (Test Connection; copies nothing)
#
# SELECT lines ("+<path>" import, "-<path>" skip) are the calendars and
# address books the administrator ticked or unticked on the form.
#
# The same pattern as config/dovecot-2.4/scripts/mail_import_run.sh: the job
# arrives on stdin (the source password never on a command line), the worker
# runs in its own session, and its result lands in $STATE/<token>.status,
# which the scheduler reads through the shared /opt/hermes volume. The job
# directory holding the password lives in this container's /tmp and is
# removed when the worker exits.

set -u

BASE=/tmp/hermes_dav_import
STATE=/opt/hermes/tmp/dav_import
HERE=/opt/hermes/scripts

cmd="${1:-}"
token="${2:-}"

if [[ ! "$token" =~ ^[a-z0-9]{32}$ ]]; then
    echo "invalid token"
    exit 64
fi

dir="$BASE/$token"
pidfile="$STATE/$token.pid"

need() {
    if [[ ! "$2" =~ $3 ]]; then
        echo "invalid value for $1"
        rm -rf "$dir"
        exit 65
    fi
}

# Read the job from stdin into $dir. Shared by start and test.
prepare_job() {
    local caldav="" carddav="" verify="yes" target="" line key val

    umask 077
    mkdir -p "$BASE"
    mkdir -p "$STATE" 2> /dev/null
    if [[ ! -w "$STATE" ]]; then
        echo "state directory $STATE is not writable"
        exit 65
    fi
    mkdir "$dir" || exit 65
    : > "$dir/selection"

    while IFS= read -r line || [[ -n "$line" ]]; do
        key="${line%%=*}"
        val="${line#*=}"
        case "$key" in
            CALDAV)  caldav="$val" ;;
            CARDDAV) carddav="$val" ;;
            VERIFY)  verify="$val" ;;
            TARGET)  target="$val" ;;
            USER)    printf '%s' "$val" > "$dir/user" ;;
            PASS)    printf '%s' "$val" > "$dir/pw" ;;
            SELECT)  need SELECT "$val" '^[+-]/[A-Za-z0-9._~%/-]{0,500}$'
                     printf '%s\n' "$val" >> "$dir/selection" ;;
        esac
    done

    need CALDAV "$caldav" '^https?://[A-Za-z0-9._~:/?#@!$&()*+,;=%-]+$'
    if [[ -n "$carddav" ]]; then
        need CARDDAV "$carddav" '^https?://[A-Za-z0-9._~:/?#@!$&()*+,;=%-]+$'
    fi
    need VERIFY "$verify" '^(yes|no)$'
    need TARGET "$target" '^[^[:space:]]+@[^[:space:]]+$'

    if [[ ! -s "$dir/user" || ! -s "$dir/pw" ]]; then
        echo "missing credentials"
        rm -rf "$dir"
        exit 65
    fi

    printf '%s' "$caldav" > "$dir/caldav_url"
    printf '%s' "$carddav" > "$dir/carddav_url"
    printf '%s' "$verify" > "$dir/verify"
    printf '%s' "$target" > "$dir/target"
}

start_job() {
    prepare_job
    setsid nohup /bin/bash "$0" work "$token" > /dev/null 2>&1 < /dev/null &
    echo "started"
}

work_job() {
    local log="$STATE/$token.log"
    trap 'rm -rf "$dir"; rm -f "$pidfile"' EXIT
    echo $$ > "$pidfile"
    chmod 644 "$pidfile"
    : > "$log"
    chmod 644 "$log"
    php -d memory_limit=1G "$HERE/dav_import.php" run "$dir" "$STATE/$token.status" >> "$log" 2>&1
    if [[ ! -f "$STATE/$token.status" ]]; then
        printf 'exit=1\nreason=The calendar and contact importer stopped without a result. See %s.\n' "$log" \
            > "$STATE/$token.status"
        chmod 644 "$STATE/$token.status"
    fi
}

is_alive() {
    local pid
    if [[ -f "$pidfile" ]]; then
        pid=$(< "$pidfile")
        if [[ "$pid" =~ ^[0-9]+$ ]] && kill -0 "$pid" 2> /dev/null; then
            return 0
        fi
    fi
    return 1
}

case "$cmd" in
    start)
        start_job
        ;;
    work)
        work_job
        ;;
    test)
        prepare_job
        timeout 45 php "$HERE/dav_import.php" probe "$dir" 2>&1 | grep -E '^[a-z_]+='
        rm -rf "$dir"
        ;;
    alive)
        if is_alive; then
            echo "alive"
        else
            rm -rf "$dir"
            rm -f "$pidfile"
            echo "gone"
        fi
        ;;
    stop)
        if is_alive; then
            kill -TERM -- "-$(< "$pidfile")" 2> /dev/null
            sleep 2
        fi
        rm -rf "$dir"
        rm -f "$pidfile"
        echo "stopped"
        ;;
    *)
        echo "usage: $0 start|alive|stop|test <token>"
        exit 64
        ;;
esac
