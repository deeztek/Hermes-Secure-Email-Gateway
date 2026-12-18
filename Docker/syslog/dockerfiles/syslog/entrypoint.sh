#!/bin/bash
# Hermes SEG - hermes_syslog entrypoint (#432).
#
# Writes the database action with the Syslog DB login from the Docker
# secrets, so the login is never stored in a config file in the install
# folder, then runs rsyslog in the foreground.
set -euo pipefail

user_file=/run/secrets/SYSLOG_DB_USERNAME
pass_file=/run/secrets/SYSLOG_DB_PASSWORD
for f in "$user_file" "$pass_file"; do
    if [[ ! -s "$f" ]]; then
        echo "hermes_syslog: $f is missing or empty; nothing can be written to the System Logs database." >&2
        exit 1
    fi
done

# Strip line endings; escape \ and " for a RainerScript string.
esc() { tr -d '\r\n' < "$1" | sed -e 's/\\/\\\\/g' -e 's/"/\\"/g'; }

umask 077
mkdir -p /run/rsyslog
cat > /run/rsyslog/db.conf <<EOF
# Generated at container start by entrypoint.sh. Do not edit.
ruleset(name="todb"
        queue.type="LinkedList" queue.size="100000"
        queue.filename="todb" queue.maxDiskSpace="200m" queue.saveOnShutdown="on") {
    action(type="ommysql" server="${SYSLOG_DB_HOST:-hermes_db_server}" db="Syslog"
           uid="$(esc "$user_file")" pwd="$(esc "$pass_file")"
           action.resumeRetryCount="-1" action.resumeInterval="10")
}
EOF

mkdir -p /var/spool/rsyslog

# A file truncated by the nightly rotation while this container was stopped
# is shorter than the position saved for it, and imfile would skip it until it
# grows past that point. Start such files from the beginning instead.
shopt -s nullglob
for st in /var/spool/rsyslog/imfile-state:*; do
    file=$(sed -n 's/.*"filename": *"\([^"]*\)".*/\1/p' "$st" | sed 's#\\/#/#g')
    offs=$(sed -n 's/.*"curr_offs": *\([0-9]*\).*/\1/p' "$st")
    [[ -n "$file" && -n "$offs" && -f "$file" ]] || continue
    size=$(stat -c %s "$file")
    if (( size < offs )); then
        sed -i -e 's/"curr_offs": *[0-9]*/"curr_offs": 0/' -e 's/"strt_offs": *[0-9]*/"strt_offs": 0/' "$st"
        echo "hermes_syslog: $file was truncated while stopped; reading it from the start"
    fi
done
shopt -u nullglob

rm -f /run/rsyslogd.pid
exec /usr/sbin/rsyslogd -n -f /etc/rsyslog-hermes/rsyslog.conf -i /run/rsyslogd.pid
